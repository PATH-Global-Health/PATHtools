#' Adjust population raster to match values from shapefile
#'
#' @param input_raster A single-layer SpatRaster or RasterLayer of nonnegative
#'   population counts. NA cells remain NA.
#' @param ref_shp An sf polygon object. Transformed to the raster CRS.
#' @param col_name Name of the numeric target population column; finite,
#'   nonnegative values are required.
#' @param output_class Either "terra" (default) or "raster" (RasterLayer compatibility).
#' @return A SpatRaster or RasterLayer on the unchanged input grid. Cells outside
#'   the reference polygons are NA. Zero population can only be scaled to zero.
#' @details Uses exact areal sums and center-cell rasterization of scaling ratios.
#'   Polygons must not overlap. If boundaries sharing raster cells prevent the
#'   adjusted exact sums from matching targets, an error requests a finer grid
#'   or aligned boundaries rather than returning incorrect totals.
#' @export
adjust_pop_by_shp <- function(input_raster, ref_shp, col_name, output_class = "terra") {
  output_class <- match.arg(output_class, c("terra", "raster"))
  r <- if (inherits(input_raster, "SpatRaster")) input_raster else terra::rast(input_raster)
  if (terra::nlyr(r) != 1L) stop("input_raster must have one layer.")
  if (!nzchar(terra::crs(r))) stop("input_raster must have a CRS.")
  if (!inherits(ref_shp, "sf") || !col_name %in% names(ref_shp)) {
    stop("ref_shp must be sf with the named target column.")
  }
  s <- sf::st_transform(ref_shp[, col_name, drop = FALSE], terra::crs(r))
  targets <- s[[col_name]]
  if (!nrow(s) || !is.numeric(targets) || any(!is.finite(targets) | targets < 0)) {
    stop("Targets must be finite, nonnegative numbers.")
  }
  if (any(!sf::st_is_valid(s)) ||
      any(!sf::st_geometry_type(s) %in% c("POLYGON", "MULTIPOLYGON"))) {
    stop("ref_shp must contain valid polygons.")
  }
  if (any(lengths(sf::st_relate(s, pattern = "T********")) > 1L)) {
    stop("Reference polygon interiors must not overlap.")
  }
  values <- terra::values(r, mat = FALSE)
  if (any(!is.na(values) & (!is.finite(values) | values < 0))) {
    stop("Population counts must be finite and nonnegative or NA.")
  }
  original <- exactextractr::exact_extract(r, s, "sum", progress = FALSE)
  if (any(original == 0 & targets > 0)) stop("Cannot scale zero population to a positive target.")
  s$ratio <- ifelse(original == 0, 0, targets / original)
  out <- r * terra::rasterize(terra::vect(s), r, "ratio")
  totals <- exactextractr::exact_extract(out, s, "sum", progress = FALSE)
  if (any(!is.finite(totals) | abs(totals - targets) > 1e-7 * pmax(1, targets))) {
    stop("Targets cannot be matched on this grid; use a finer grid or aligned polygon boundaries.")
  }
  if (output_class == "raster") out <- raster::raster(out)
  out
}
