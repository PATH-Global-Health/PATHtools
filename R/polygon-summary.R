# Exact polygon coverage from terra, with the summaries exposed by daily_rainfall.
.polygon_summary <- function(r, polygons, fun, weights = NULL) {
  polygons <- terra::vect(sf::st_transform(sf::st_as_sf(polygons), terra::crs(r)))
  if (!is.null(weights)) {
    terra::compareGeom(r, weights)
    weights <- terra::ifel(is.na(weights), 0, weights)
  }
  # Native summaries avoid bringing large country/day stacks into R memory.
  fast <- c("sum", "mean", "min", "max", "count", "weighted_sum", "weighted_mean")
  if (is.character(fun) && length(fun) == 1L && fun %in% fast) {
    x <- r
    operation <- fun
    w <- NULL
    if (fun == "count") { x <- !is.na(r); operation <- "sum" }
    if (grepl("^weighted_", fun)) {
      if (is.null(weights)) stop("Weighted summaries require a weight raster.")
      operation <- sub("weighted_", "", fun)
      if (operation == "sum") x <- r * weights else w <- weights
    }
    out <- terra::zonal(x, polygons, fun = operation, exact = TRUE, na.rm = TRUE, w = w)
    if (operation == "sum") out[] <- lapply(out, function(x) replace(x, is.na(x), 0))
    return(out)
  }
  supported <- c("sum", "count", "mean", "min", "max", "median", "mode", "majority",
                 "minority", "variety", "variance", "stdev", "coefficient_of_variation",
                 "frac", "weighted_frac", "weighted_sum", "weighted_mean",
                 "weighted_variance", "weighted_stdev")
  if (!is.function(fun) && (!is.character(fun) || !length(fun) || any(!fun %in% supported))) {
    stop("Unsupported polygon summary. quantile requires probabilities, which daily_rainfall does not expose.")
  }
  if (is.character(fun) && any(grepl("^weighted_", fun)) && is.null(weights)) {
    stop("Weighted summaries require a weight raster.")
  }
  # Advanced named summaries read one polygon/layer at a time, not an entire year.
  rows <- lapply(seq_len(nrow(polygons)), function(i) {
    if (is.function(fun)) {
      x <- terra::extract(r, polygons[i, ], exact = TRUE, cells = TRUE)
      x$fraction <- .coverage_fraction(x$fraction)
      x <- x[!is.na(x$fraction) & x$fraction > 0, , drop = FALSE]
      values <- x[, seq_len(terra::nlyr(r)) + 1L, drop = FALSE]
      if (ncol(values) == 1L) values <- values[[1]]
      w <- if (is.null(weights)) NULL else if (!nrow(x)) numeric() else terra::extract(weights, x$cell)[, 1]
      return(if (is.null(w)) fun(values, x$fraction) else fun(values, x$fraction, w))
    }
    result <- list()
    for (layer in seq_len(terra::nlyr(r))) {
      x <- terra::extract(r[[layer]], polygons[i, ], exact = TRUE, cells = TRUE)
      x$fraction <- .coverage_fraction(x$fraction)
      valid <- !is.na(x[[2]]) & !is.na(x$fraction) & x$fraction > 0
      v <- x[[2]][valid]; coverage <- x$fraction[valid]
      w <- if (is.null(weights)) NULL else if (!any(valid)) numeric() else terra::extract(weights, x$cell[valid])[, 1]
      for (op in fun) {
        effective <- if (grepl("^weighted_", op)) coverage * w else coverage
        value <- .coverage_stat(v, effective, sub("^weighted_", "", op))
        if (!length(value)) next
        label <- if (length(value) > 1L || op %in% c("frac", "weighted_frac")) {
          paste(op, names(value), sep = "_")
        } else op
        if (terra::nlyr(r) > 1L) label <- paste(label, names(r)[layer], sep = ".")
        result[label] <- as.list(value)
      }
    }
    if (!length(result)) data.frame(row.names = 1L) else as.data.frame(result, check.names = FALSE)
  })
  if (is.function(fun)) return(as.data.frame(do.call(rbind, rows)))
  # Different polygons may contain different categories; absent categories are zero.
  columns <- unique(unlist(lapply(rows, names)))
  ordered <- character()
  for (op in fun) {
    if (op %in% c("frac", "weighted_frac")) {
      labels <- columns[startsWith(columns, paste0(op, "_"))]
      if (terra::nlyr(r) > 1L) {
        labels <- unlist(lapply(names(r), function(layer) {
          suffix <- paste0(".", layer)
          x <- labels[endsWith(labels, suffix)]
          substr(x, 1, nchar(x) - nchar(suffix))
        }))
      }
      categories <- sort(unique(as.numeric(sub(paste0(op, "_"), "", labels, fixed = TRUE))))
      labels <- paste(op, categories, sep = "_")
      if (terra::nlyr(r) > 1L) labels <- as.vector(t(outer(labels, names(r), paste, sep = ".")))
    } else labels <- if (terra::nlyr(r) == 1L) op else paste(op, names(r), sep = ".")
    ordered <- c(ordered, if (op %in% c("frac", "weighted_frac")) labels else labels[labels %in% columns])
  }
  columns <- ordered
  rows <- lapply(rows, function(row) {
    for (column in setdiff(columns, names(row))) row[[column]] <- 0
    row[, columns, drop = FALSE]
  })
  do.call(rbind, rows)
}

.coverage_stat <- function(values, weights, operation) {
  count <- sum(weights)
  if (operation == "count") return(count)
  if (operation == "sum") return(sum(values * weights))
  if (operation == "variety") return(length(unique(values)))
  if (!length(values) && operation == "frac") return(numeric())
  if (!length(values)) return(if (operation %in% c("mean", "variance", "stdev", "coefficient_of_variation")) NaN else NA_real_)
  if (operation == "min") return(min(values))
  if (operation == "max") return(max(values))
  mean <- sum(values * weights) / count
  if (operation == "mean") return(mean)
  if (operation %in% c("variance", "stdev", "coefficient_of_variation")) {
    variance <- sum(weights * (values - mean)^2) / count
    return(switch(operation, variance = variance, stdev = sqrt(variance),
                  coefficient_of_variation = sqrt(variance) / mean))
  }
  categories <- sort(unique(values))
  frequency <- vapply(categories, function(x) sum(weights[values == x]), numeric(1))
  if (operation == "frac") return(stats::setNames(frequency / count, categories))
  if (operation %in% c("mode", "majority")) {
    return(max(categories[abs(frequency - max(frequency)) < 1e-12]))
  }
  if (operation == "minority") return(min(categories[abs(frequency - min(frequency)) < 1e-12]))
  if (length(categories) == 1L) return(categories)
  # Weighted type-7 interpolation, as used for exactextractr's median.
  # See https://stats.stackexchange.com/a/13223 for the quantile definition.
  n <- length(categories)
  positions <- ((seq_len(n) - 1) * frequency + (n - 1) * c(0, utils::head(cumsum(frequency), -1))) /
    ((n - 1) * count)
  stats::approx(positions, categories, xout = .5, ties = "ordered")$y
}


# Match exactextractr's float32 coverage, including how near-ties are resolved.
.coverage_fraction <- function(x) {
  readBin(writeBin(as.double(x), raw(), size = 4L), what = "double", n = length(x), size = 4L)
}
