#' Daily or monthly CHIRPS rainfall
#'
#' Read native daily or monthly CHIRPS surfaces, optionally crop them to polygons,
#' and return rasters or exact polygon summaries.
#'
#' @inheritParams daily_rainfall
#' @param dates Start and end dates in "YYYY-MM-DD" format. Monthly requests
#'   must start on the first day and end on the last day of a calendar month.
#' @param shapefile An sf polygon object. May be NULL with output_raster = TRUE
#'   to return the entire selected product domain.
#' @param interval Either "daily" (default) or "monthly".
#' @param region Either "global" (default) or "africa". The Africa domain is
#'   available for monthly requests only.
#' @param fun Polygon summary, default "sum". This sums cell values, weighted
#'   by polygon coverage, within each layer. Use "mean" for average rainfall
#'   depth across a polygon. It does not aggregate across dates.
#'
#' @details
#' Monthly requests read UCSB's native final 0.05-degree monthly surfaces,
#' in mm/month, without downloading or aggregating daily rasters. Daily values
#' are in mm/day. Version 3 is the default; version 2 remains available.
#' The daily_method argument applies only to daily requests; it does not select
#' a different monthly product. Monthly output dates label the first day of each
#' month, and each layer contains that entire month's precipitation.
#'
#' Unlike rainfall(), daily_rainfall() retains its historical fun = "mean"
#' default. All other extraction and population-weighting options are shared.
#' A population-weighted sum multiplies rainfall by population counts and is
#' not an average rainfall depth. NoData values (-9999) are excluded.
#'
#' Latest final months may not yet be published. Missing files produce an error;
#' months are never silently skipped or substituted with another version.
#' See <https://www.chc.ucsb.edu/data/chirps3>.
#'
#' The default access = "download" uses a persistent file cache. Each native
#' raster is downloaded with bounded HTTP timeouts and retries, checked for
#' completeness and readability, and atomically finalized before use. Cached
#' files are validated and reused without HTTP requests. Interrupted files are
#' restarted on the next call; completed months are retained. Cache keys separate
#' product versions, intervals, regions and relevant daily methods. Version 2's
#' compressed Africa TIFFs remain compressed in the cache and are read locally.
#' Use access = "remote" for the previous GDAL /vsicurl/ behavior; timeout and
#' retries apply only to downloads. See [daily_rainfall()] for retry details.
#'
#' @return A tibble with one summary per polygon and date (or month), or a
#'   SpatRaster when output_raster = TRUE. Wide columns are named
#'   chirps_YYYY-MM-DD; long output contains date and rainfall columns.
#' @examples
#' \dontrun{
#' monthly <- rainfall(c("2022-01-01", "2024-12-31"), shp,
#'                     interval = "monthly", region = "africa", fun = "mean")
#' africa <- rainfall(c("2022-01-01", "2022-01-31"), interval = "monthly",
#'                    region = "africa", output_raster = TRUE,
#'                    cache_dir = "~/rainfall-cache")
#' terra::writeRaster(africa, "africa-2022-01.tif", overwrite = FALSE)
#' }
#' @export
rainfall <- function(dates, shapefile = NULL, interval = c("daily", "monthly"),
                     output_raster = FALSE, fun = "sum", long = FALSE,
                     verbose = TRUE, pop_weight = FALSE, population_raster = NULL,
                     version = "3", daily_method = "rnl",
                     region = c("global", "africa"),
                     access = c("download", "remote"),
                     cache_dir = file.path(tools::R_user_dir("PATHtools", "cache"), "chirps"),
                     timeout = 120, retries = 3) {
  interval <- match.arg(interval)
  region <- match.arg(region)
  if (interval == "daily") {
    if (region != "global") stop("'region = africa' is supported only for monthly rainfall.")
    return(daily_rainfall(dates, shapefile, output_raster, fun, long, verbose,
                          pop_weight, population_raster, version, daily_method,
                          access, cache_dir, timeout, retries))
  }
  if (length(dates) != 2L) stop("'dates' must contain a start and end date.")
  dates <- as.Date(dates)
  if (anyNA(dates) || dates[2] < dates[1]) {
    stop("'dates' must contain valid dates with the end on or after the start.")
  }
  if (format(dates[1], "%d") != "01" || format(dates[2] + 1, "%d") != "01") {
    stop("Monthly requests must start on the first day and end on the last day of a month.")
  }
  months <- seq.Date(dates[1], dates[2], by = "month")
  if (is.null(shapefile) && !output_raster) stop("'shapefile' is required for polygon summaries.")
  paths <- .chirps_monthly_paths(months, version, region)
  paths <- .chirps_access(paths, months, access, cache_dir, timeout, retries, verbose)
  .rainfall_extract(paths, months, shapefile, output_raster, fun, long, verbose,
                    pop_weight, population_raster)
}

.chirps_monthly_paths <- function(dates, version = "3", region = "global") {
  version <- match.arg(as.character(version), c("3", "2"))
  region <- match.arg(region, c("global", "africa"))
  if (any(dates < as.Date("1981-01-01"))) {
    stop("The selected CHIRPS product is available from 1981-01-01.")
  }
  base <- "/vsicurl/https://data.chc.ucsb.edu/products/CHIRPS"
  months <- format(dates, "%Y.%m")
  if (version == "3") {
    return(paste0(base, "/v3.0/monthly/", region, "/tifs/chirps-v3.0.", months, ".tif"))
  }
  if (region == "global") {
    return(paste0(base, "/v2.0/global_monthly/cogs/chirps-v2.0.", months, ".cog"))
  }
  # UCSB distributes the legacy Africa subset as gzip-compressed GeoTIFFs.
  paste0("/vsigzip/", base, "/v2.0/africa_monthly/tifs/chirps-v2.0.", months, ".tif.gz")
}
