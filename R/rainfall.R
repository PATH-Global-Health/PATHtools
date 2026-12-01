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
#'
#' @importFrom dplyr bind_cols contains mutate
#' @importFrom sf st_drop_geometry
#' @importFrom stringr str_remove
#' @importFrom terra rast subst vect crop resample
#' @importFrom tibble as_tibble
#' @importFrom tidyr pivot_longer
#'
#' @details Named summaries use exact polygon coverage. Population weighting supports
#'   mean, sum, variance, stdev and frac. Fraction/categorical or multiple summaries
#'   receive date-and-summary column names; long output adds a summary column.
#' @return A tibble containing extracted values along with any columns from 'shapefile'. If output_raster is TRUE then a SpatRaster object is returned.
#' @export
#'
daily_rainfall <- function(dates, shapefile, output_raster = FALSE, fun = "mean", long = FALSE, verbose = TRUE, pop_weight = FALSE, population_raster = NULL) {
  # Adapted from 'chirps' package
  # https://github.com/ropensci/chirps/blob/master/R/internal_functions.R

  # Convert sf shapefile to SpatVector (faster for terra::crop and extract)
  v <- terra::vect(shapefile)

  # Keep options for future customization
  resolution <- 0.05
  coverage <- "global"
  interval <- "daily"
  format <- "cogs"

  # Create file paths to download based on date sequence
  seqdate <- seq.Date(as.Date(dates[1]), as.Date(dates[2]), by = "day")
  years <- format(seqdate, format = "%Y")
  dates <- gsub("-", "\\.", seqdate)
  fnames <- file.path(years, paste0("chirps-v2.0.", dates, ".cog"))

  resolution <- gsub("p0.", "p", paste0("p", resolution))
  u <- file.path(
    "https://data.chc.ucsb.edu/products/CHIRPS-2.0",
    paste0(coverage, "_", interval),
    format,
    resolution,
    fnames
  )
  u1 <- file.path("/vsicurl", u)

  # Download and crop rasters
  message("Downloading files...")
  r <- terra::rast(u1)

  message("Cropping...")
  r <- terra::crop(r, v, mask = T)

  # Set -9999 to NA
  r <- terra::subst(r, -9999, NA)

  # Rename raster layers
  names(r) <- paste("chirps", seqdate, sep = "_")

  # Return either rasters or areal summaries
  if (output_raster == TRUE) {
    return(r)
  } else {
    # Extract areal values
    message("Extracting areal summaries...")
    # vv <- terra::extract(r, v, fun = fun)[,-1]
    if(pop_weight == TRUE) {
      message("Weighting by population...")
      pr <- if (is.null(population_raster)) .worldpop_raster() else population_raster
      if (!inherits(pr, "SpatRaster")) pr <- terra::rast(pr)
      pr <- terra::resample(terra::crop(pr, v, mask = T), r)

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
