#' Areal rainfall data
#'
#' @param dates A character vector containing the start and end date in "YYYY-MM-DD" format.
#' @param shapefile A sf object containing the areal aggregation polygons.
#' @param output_raster TRUE/FALSE Should output be cropped rasters? Default is FALSE.
#' @param fun A character string containing the aggregation function, default is "mean".
#' @param long TRUE/FALSE Should the output be in "long" format? Default is FALSE.
#' @param verbose TRUE/FALSE Print progress messages?
#' @param pop_weight TRUE/FALSE Should values be weighted based on WorldPop population estimates? Default is FALSE
#' @param version CHIRPS version, either "3" (default) or "2".
#' @param daily_method Daily disaggregation method for version 3: "rnl" (default,
#'   ERA5-based, available from 1981) or "sat" (IMERG-based, available from 1998).
#'   Ignored for version 2.
#'
#' @details
#' Uses final daily CHIRPS precipitation at 0.05-degree resolution, in mm/day.
#' Version 3 daily values distribute pentadal rainfall totals among days using
#' ERA5 (rnl) or IMERG (sat). These methods can produce different daily timing.
#' Version 3 also changes the underlying rainfall estimates; use `version = "2"`
#' to reproduce analyses based on version 2. Do not mix versions in a time series.
#' See <https://www.chc.ucsb.edu/data/chirps3> for product details.
#'
#' @importFrom dplyr bind_cols contains mutate
#' @importFrom exactextractr exact_extract
#' @importFrom sf st_drop_geometry
#' @importFrom stringr str_remove
#' @importFrom terra rast subst vect crop resample
#' @importFrom tibble as_tibble
#' @importFrom tidyr pivot_longer
#' @importFrom pins board_url pin_read
#'
#' @return A tibble containing extracted values along with any columns from 'shapefile'. If output_raster is TRUE then a SpatRaster object is returned.
#' @export
#'
daily_rainfall <- function(dates, shapefile, output_raster = FALSE, fun = "mean", long = FALSE, verbose = TRUE, pop_weight = FALSE, version = "3", daily_method = "rnl") {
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
  u1 <- .chirps_daily_paths(seqdate, version, daily_method)

  # Convert sf shapefile to SpatVector (faster for terra::crop and extract)
  v <- terra::vect(shapefile)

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
      # Load pop raster from pinned dataset
      b <- pins::board_url("https://PATH-Global-Health.github.io/PATHtools/pins-board/")
      pr <- pins::pin_read(b, "global-pop")
      pr <- terra::resample(terra::crop(terra::rast(pr), v, mask = T), r)

      vv <- exactextractr::exact_extract(r, shapefile,
                                         fun = paste("weighted", fun, sep = "_"),
                                         weights = pr, default_weight = 0, progress = F)

    } else {
      vv <- exactextractr::exact_extract(r, shapefile, fun = fun, progress = F)
      }

    # exact_extract returns a vector for a single day and a data frame otherwise.
    vv <- as.data.frame(vv)
    names(vv) <- paste("chirps", seqdate, sep = "_")

    # Join and export
    out <- tibble::as_tibble(dplyr::bind_cols(sf::st_drop_geometry(shapefile), vv))

    # Convert to long
    if (long == TRUE) {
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
