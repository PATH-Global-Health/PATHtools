.chirps_access <- function(paths, dates, access, cache_dir, timeout, retries, verbose) {
  access <- match.arg(access, c("download", "remote"))
  if (length(timeout) != 1L || !is.numeric(timeout) || !is.finite(timeout) || timeout <= 0) {
    stop("'timeout' must be a positive number of seconds.")
  }
  if (length(retries) != 1L || !is.numeric(retries) || !is.finite(retries) ||
      retries < 0 || retries != floor(retries) || retries > 10) {
    stop("'retries' must be an integer between 0 and 10.")
  }
  if (access == "remote") return(paths)
  if (!is.character(cache_dir) || length(cache_dir) != 1L || is.na(cache_dir) || !nzchar(cache_dir)) {
    stop("'cache_dir' must be a nonempty directory path.")
  }
  vapply(seq_along(paths), function(i) {
    # Local fixture/source paths need no HTTP access.
    if (!grepl("^(/vsigzip/)?/vsicurl/", paths[i])) return(paths[i])
    url <- sub("^(/vsigzip/)?/vsicurl/", "", paths[i])
    relative <- sub("^https://data[.]chc[.]ucsb[.]edu/products/CHIRPS/", "", url)
    if (identical(relative, url) || any(strsplit(relative, "/", fixed = TRUE)[[1]] == "..")) {
      stop("Unsupported CHIRPS cache URL: ", url)
    }
    destination <- file.path(path.expand(cache_dir), relative)
    .chirps_download(url, destination, as.character(dates[i]), timeout, retries, verbose)
  }, character(1), USE.NAMES = FALSE)
}

.chirps_raster_path <- function(path) {
  if (endsWith(path, ".gz")) paste0("/vsigzip/", normalizePath(path, winslash = "/", mustWork = FALSE)) else path
}

.chirps_validate <- function(path) {
  if (!file.exists(path) || is.na(file.info(path)$size) || file.info(path)$size == 0) return(FALSE)
  tryCatch(withCallingHandlers({
    r <- terra::rast(.chirps_raster_path(path))
    if (terra::nlyr(r) != 1L || !nzchar(terra::crs(r))) return(FALSE)
    # Read every block: a valid TIFF header alone does not prove a complete file.
    terra::readStart(r)
    on.exit(terra::readStop(r), add = TRUE)
    for (row in seq.int(1L, terra::nrow(r), by = 256L)) {
      n <- min(256L, terra::nrow(r) - row + 1L)
      values <- terra::readValues(r, row = row, nrows = n, mat = FALSE)
      if (length(values) != n * terra::ncol(r)) return(FALSE)
    }
    TRUE
  }, warning = function(w) stop(conditionMessage(w), call. = FALSE)), error = function(e) FALSE)
}

.chirps_get <- function(url, destination, timeout) {
  httr::GET(url, httr::write_disk(destination, overwrite = TRUE),
            httr::config(connecttimeout = min(10, timeout)), httr::timeout(timeout),
            httr::add_headers(`Accept-Encoding` = "identity"),
            httr::user_agent("PATHtools CHIRPS download cache"))
}

.chirps_retry_after <- function(response) {
  if (is.null(response)) return(0)
  value <- httr::headers(response)[["retry-after"]]
  if (is.null(value)) return(0)
  seconds <- suppressWarnings(as.numeric(value))
  if (!is.finite(seconds)) {
    date <- tryCatch(httr::parse_http_date(value), error = function(e) NA)
    seconds <- if (anyNA(date)) NA_real_ else as.numeric(difftime(date, Sys.time(), units = "secs"))
  }
  if (is.finite(seconds)) max(0, seconds) else 0
}

.chirps_sleep <- function(seconds) Sys.sleep(seconds)

.chirps_download <- function(url, destination, label, timeout, retries, verbose) {
  if (.chirps_validate(destination)) return(.chirps_raster_path(destination))
  dir.create(dirname(destination), recursive = TRUE, showWarnings = FALSE)
  temporary <- tempfile(".chirps-", tmpdir = dirname(destination),
                        fileext = if (endsWith(destination, ".gz")) ".part.tif.gz" else ".part.tif")
  on.exit(unlink(temporary), add = TRUE)
  transient <- c(408L, 425L, 429L, 500L, 502L, 503L, 504L)
  for (attempt in seq_len(retries + 1L)) {
    if (verbose) message("Downloading CHIRPS ", label, " (attempt ", attempt, "): ", url)
    response <- NULL
    retry <- TRUE
    problem <- tryCatch({
      response <- .chirps_get(url, temporary, timeout)
      status <- httr::status_code(response)
      if (status != 200L) {
        retry <- status %in% transient
        stop("HTTP ", status, call. = FALSE)
      }
      expected <- suppressWarnings(as.numeric(httr::headers(response)[["content-length"]]))
      if (length(expected) == 1L && is.finite(expected) && file.info(temporary)$size != expected) {
        stop("Incomplete download: received ", file.info(temporary)$size,
             " bytes; expected ", expected, ".", call. = FALSE)
      }
      if (!.chirps_validate(temporary)) stop("Downloaded file is not a readable, complete raster.", call. = FALSE)
      NULL
    }, error = identity)
    if (is.null(problem)) {
      # A concurrent caller may have completed the same cache entry meanwhile.
      if (.chirps_validate(destination)) return(.chirps_raster_path(destination))
      if (file.exists(destination)) unlink(destination)
      if (!file.rename(temporary, destination)) {
        stop("Could not finalize CHIRPS ", label, " cache file for ", url, call. = FALSE)
      }
      return(.chirps_raster_path(destination))
    }
    unlink(temporary)
    if (!retry || attempt > retries) break
    delay <- max(min(30, 2^(attempt - 1L)) + stats::runif(1, 0, 1), .chirps_retry_after(response))
    if (delay > timeout) {
      problem <- simpleError(paste0(conditionMessage(problem),
        "; Retry-After exceeds the timeout budget; retry later."))
      break
    }
    if (verbose) message(conditionMessage(problem), "; retrying in ", round(delay, 1), " seconds.")
    .chirps_sleep(delay)
  }
  stop("CHIRPS download failed for ", label, " (", url, "): ", conditionMessage(problem), call. = FALSE)
}
