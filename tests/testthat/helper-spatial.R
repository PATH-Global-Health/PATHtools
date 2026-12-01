friction_fixture <- function() {
  r <- terra::rast(nrows = 5, ncols = 5, xmin = 30, xmax = 30.05,
                   ymin = -1.05, ymax = -1, crs = "EPSG:4326")
  terra::values(r) <- seq_len(25) / 1000
  r
}
point_fixture <- function(r = friction_fixture()) {
  xy <- terra::xyFromCell(r, c(7, 19))
  data.frame(id = c("a", "b"), x = xy[, 1], y = xy[, 2])
}
polygon_fixture <- function(r = friction_fixture()) {
  sf::st_as_sf(terra::as.polygons(terra::ext(r), crs = terra::crs(r)))
}
reference_travel <- function(r, p) {
  graph <- gdistance::transition(raster::raster(r), function(x) 1 / mean(x), 8)
  gdistance::accCost(gdistance::geoCorrection(graph), as.matrix(p[, c("x", "y")]))
}
