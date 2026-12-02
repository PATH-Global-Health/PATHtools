#' Areal rainfall data
#'
#' @param dates A character vector containing the start and end date in "YYYY-MM-DD" format.
#' @param shapefile A sf object containing the areal aggregation polygons.
#' @param output_raster TRUE/FALSE Should output be cropped rasters? Default is FALSE.
#' @param fun A character string containing the aggregation function, default is "mean".
#' @param long TRUE/FALSE Should the output be in "long" format? Default is FALSE.
#' @param verbose TRUE/FALSE Print progress messages?
#' @param pop_weight TRUE/FALSE: weight by population? Default is FALSE.
#' @param population_raster Optional population-count SpatRaster, compatible
#'   RasterLayer, or raster file. Used only with pop_weight = TRUE. When NULL,
#'   download the public WorldPop 2020 1 km mosaic once (about 870 MB) and cache
#'   it in tools::R_user_dir("PATHtools", "cache"). An explicit raster avoids
#'   that download and lets callers select the population product/year.
#' @param version CHIRPS version, either "3" (default) or "2".
#' @param daily_method Daily disaggregation method for version 3: "rnl" (default,
#'   ERA5-based, available from 1981) or "sat" (IMERG-based, available from 1998).
#'   Ignored for version 2.
#' @param access File access mode: "download" (default) downloads and caches
#'   complete native files before terra reads them; "remote" streams through
#'   GDAL /vsicurl/ without using the cache.
#' @param cache_dir Persistent CHIRPS cache directory, defaulting to a chirps
#'   subdirectory of tools::R_user_dir("PATHtools", "cache").
#' @param timeout Positive per-attempt HTTP timeout in seconds (default 120).
#'   Connection establishment is limited to the smaller of 10 seconds and timeout.
#' @param retries Number of additional download attempts (0 to 10; default 3).
#'   Transient HTTP/transport errors, incomplete files and unreadable rasters
#'   use exponential backoff with jitter. Permanent HTTP errors fail immediately.
#'
#' @importFrom dplyr bind_cols contains mutate
#' @importFrom sf st_drop_geometry
#' @importFrom stringr str_remove
#' @importFrom terra rast subst vect crop resample
#' @importFrom tibble as_tibble
#' @importFrom tidyr pivot_longer
#'
#' @details
#' Uses final daily CHIRPS precipitation at 0.05-degree resolution, in mm/day.
#' Version 3 daily values distribute pentadal rainfall totals among days using
#' ERA5 (rnl) or IMERG (sat). These methods can produce different daily timing.
#' Version 3 also changes the underlying rainfall estimates; use `version = "2"`
#' to reproduce analyses based on version 2. Do not mix versions in a time series.
#' See <https://www.chc.ucsb.edu/data/chirps3> for product details.
#'
#' Download mode reuses fully readable cached files without contacting the server.
#' Cache paths distinguish version, interval, region and daily method where
#' applicable. HTTP status and Content-Length (when supplied) are checked, then
#' every raster block is read before atomic cache finalization. Interrupted files
#' are never treated as completed entries. Rerunning resumes at the file level;
#' partial files are restarted, not resumed with byte-range requests.
#' Retry-After seconds and HTTP dates are respected. If the server asks for a
#' delay longer than timeout, the call fails with an instruction to retry later.
#' Download timeouts and retries do not control GDAL in remote mode.
#'
#' Named summaries use exact polygon coverage. Population weighting supports
#'   mean, sum, variance, stdev and frac. Fraction/categorical or multiple summaries
#'   receive date-and-summary column names; long output adds a summary column.
#' @return A tibble containing extracted values along with any columns from 'shapefile'. If output_raster is TRUE then a SpatRaster object is returned.
#' @export
#'
daily_rainfall <- function(dates, shapefile, output_raster = FALSE, fun = "mean", long = FALSE, verbose = TRUE, pop_weight = FALSE, population_raster = NULL, version = "3", daily_method = "rnl", access = c("download", "remote"), cache_dir = file.path(tools::R_user_dir("PATHtools", "cache"), "chirps"), timeout = 120, retries = 3) {
  # Adapted from 'chirps' package
  # https://github.com/ropensci/chirps/blob/master/R/internal_functions.R

  if (length(dates) != 2L) {
    stop("'dates' must contain a start and end date.")
  }
  dates <- as.Date(dates)
  if (anyNA(dates) || dates[2] < dates[1]) {
    stop("'dates' must contain valid dates with the end on or after the start.")
  }
  seqdate <- seq.Date(dates[1], dates[2], by = "day")
  if (is.null(shapefile) && !output_raster) stop("'shapefile' is required for polygon summaries.")
  u1 <- .chirps_daily_paths(seqdate, version, daily_method)
  u1 <- .chirps_access(u1, seqdate, access, cache_dir, timeout, retries, verbose)

  .rainfall_extract(u1, seqdate, shapefile, output_raster, fun, long, verbose,
                    pop_weight, population_raster)
}

.rainfall_extract <- function(paths, seqdate, shapefile, output_raster, fun, long,
                              verbose, pop_weight, population_raster) {
  if (is.null(shapefile) && !output_raster) {
    stop("'shapefile' is required for polygon summaries.")
  }
  if (verbose) message("Opening rainfall rasters...")
  r <- terra::rast(paths)
  if (!is.null(shapefile)) {
    v <- terra::project(terra::vect(shapefile), terra::crs(r))
    if (verbose) message("Cropping...")
    r <- terra::crop(r, v, mask = TRUE)
  }

  # Set -9999 to NA
  r <- terra::subst(r, -9999, NA)

  # Rename raster layers
  names(r) <- paste("chirps", seqdate, sep = "_")

  # Return either rasters or areal summaries
  if (output_raster == TRUE) {
    return(r)
  } else {
    # Extract areal values
    if (verbose) message("Extracting areal summaries...")
    # vv <- terra::extract(r, v, fun = fun)[,-1]
    if(pop_weight == TRUE) {
      if (verbose) message("Weighting by population...")
      pr <- if (is.null(population_raster)) .worldpop_raster() else population_raster
      if (!inherits(pr, "SpatRaster")) pr <- terra::rast(pr)
      pv <- terra::project(terra::vect(shapefile), terra::crs(pr))
      pr <- terra::crop(pr, pv, mask = TRUE)
      pr <- if (terra::same.crs(pr, r)) terra::resample(pr, r) else terra::project(pr, r)

      vv <- .polygon_summary(r, shapefile, paste("weighted", fun, sep = "_"), weights = pr)

    } else {
      vv <- .polygon_summary(r, shapefile, fun)
      }

    multiple_summaries <- ncol(vv) != length(seqdate) ||
      (is.character(fun) && any(fun %in% c("frac", "weighted_frac")))
    if (multiple_summaries) {
      names(vv) <- vapply(names(vv), function(column) {
        for (day in names(r)) {
          suffix <- paste0(".", day)
          if (endsWith(column, suffix)) {
            return(paste(day, substr(column, 1, nchar(column) - nchar(suffix)), sep = "_"))
          }
        }
        if (length(seqdate) == 1L) return(paste(names(r), column, sep = "_"))
        stop("Custom summaries must identify the rainfall layer in their column names.")
      }, character(1))
    } else names(vv) <- paste("chirps", seqdate, sep = "_")

    # Join and export
    out <- tibble::as_tibble(dplyr::bind_cols(sf::st_drop_geometry(shapefile), vv))

    # Convert to long
    if (long == TRUE && multiple_summaries) {
      out <- tidyr::pivot_longer(out, dplyr::contains("chirps"),
        names_to = c("date", "summary"), names_pattern = "^chirps_([0-9-]{10})_(.*)$",
        values_to = "rainfall")
      out$date <- as.Date(out$date)
    } else if (long == TRUE) {
      out <- tidyr::pivot_longer(
        out,
        dplyr::contains("chirps"),
        names_to = "date",
        values_to = "rainfall"
      )
      out <- dplyr::mutate(out, date = as.Date(stringr::str_remove(date, "chirps_")))
    }
    return(out)
  }
}

.chirps_daily_paths <- function(dates, version = "3", daily_method = "rnl") {
  version <- match.arg(as.character(version), c("3", "2"))
  if (version == "3") {
    daily_method <- match.arg(daily_method, c("rnl", "sat"))
  }
  first_date <- if (version == "3" && daily_method == "sat") "1998-01-01" else "1981-01-01"
  if (any(dates < as.Date(first_date))) {
    stop("The selected CHIRPS product is available from ", first_date, ".")
  }
  base <- "/vsicurl/https://data.chc.ucsb.edu/products/CHIRPS"
  years <- format(dates, "%Y")
  dates <- format(dates, "%Y.%m.%d")
  if (version == "2") {
    return(paste0(base, "/v2.0/global_daily/cogs/p05/", years,
                  "/chirps-v2.0.", dates, ".cog"))
  }
  paste0(base, "/v3.0/daily/final/", daily_method, "/", years,
         "/chirps-v3.0.", daily_method, ".", dates, ".tif")
}
