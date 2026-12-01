population_fixture <- function() {
  r <- terra::rast(nrows = 2, ncols = 4, xmin = 0, xmax = 4,
                   ymin = 0, ymax = 2, crs = "EPSG:3857")
  terra::values(r) <- c(NA, 2, 3, 4, 5, 6, 7, 8)
  polys <- lapply(list(c(0, 2, 0, 2), c(2, 4, 0, 2)), function(e) {
    terra::as.polygons(terra::ext(e), crs = terra::crs(r))
  })
  s <- sf::st_as_sf(rbind(polys[[1]], polys[[2]]))
  s$population <- c(100, 200)
  list(r = r, s = s)
}

test_that("population totals, NoData, alignment, CRS, and legacy return class survive", {
  f <- population_fixture()
  inputs <- list(f$r)
  if (requireNamespace("raster", quietly = TRUE)) inputs <- c(inputs, list(raster::raster(f$r)))
  for (input in inputs) {
    for (polygons in list(f$s, sf::st_transform(f$s, 4326))) {
      out <- adjust_pop_by_shp(input, polygons, "population")
      expect_s4_class(out, "SpatRaster")
      expect_true(terra::compareGeom(out, f$r))
      expect_identical(is.na(terra::values(out)), is.na(terra::values(f$r)))
      expect_equal(.polygon_summary(out, f$s, "sum")[[1]], c(100, 200), tolerance = 1e-6)
    }
  }
})

test_that("explicit RasterLayer output remains available", {
  skip_if_not_installed("raster")
  f <- population_fixture()
  legacy <- adjust_pop_by_shp(f$r, f$s, "population", output_class = "raster")
  expect_s4_class(legacy, "RasterLayer")
  expect_equal(raster::values(legacy), terra::values(adjust_pop_by_shp(f$r, f$s, "population"))[, 1])
})

test_that("impossible or invalid population targets fail explicitly", {
  f <- population_fixture()
  terra::values(f$r) <- 0
  expect_error(adjust_pop_by_shp(f$r, f$s, "population"), "zero population")
  f$s$population <- c(0, 0)
  out <- adjust_pop_by_shp(f$r, f$s, "population")
  expect_true(all(terra::values(out) == 0))
  terra::values(f$r) <- NA
  expect_s4_class(adjust_pop_by_shp(f$r, f$s, "population"), "SpatRaster")
  expect_error(adjust_pop_by_shp(f$r, f$s, "population", "other"), "arg")
  f$s$population[1] <- NA
  expect_error(adjust_pop_by_shp(f$r, f$s, "population"), "finite")
  f <- population_fixture()
  expect_error(adjust_pop_by_shp(f$r, rbind(f$s, f$s), "population"), "overlap")
  f$s <- sf::st_set_geometry(f$s, sf::st_geometry(f$s) + c(.4, 0))
  sf::st_crs(f$s) <- 3857
  expect_error(adjust_pop_by_shp(f$r, f$s, "population"), "cannot be matched")
})
