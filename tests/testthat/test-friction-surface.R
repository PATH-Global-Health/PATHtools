test_that("MAP uses supported dataset IDs, sf WGS84 input, and native terra output", {
  skip_if_not_installed("malariaAtlas", "1.6.0")
  r <- friction_fixture()
  poly <- polygon_fixture(r)
  calls <- list()
  testthat::local_mocked_bindings(
    getShp = function(country, admin_level) {
      expect_identical(country, "Kenya")
      expect_identical(admin_level, "admin0")
      sf::st_transform(poly, 3857)
    },
    getRaster = function(dataset_id, shp, extent) {
      calls[[length(calls) + 1L]] <<- list(dataset = dataset_id, shp = shp, extent = extent)
      r
    }, .package = "malariaAtlas")
  inputs <- list(sf::st_transform(poly, 3857), "Kenya")
  if (requireNamespace("sp", quietly = TRUE)) inputs <- c(inputs, list(sf::as_Spatial(poly)))
  for (shp in inputs) {
    out <- get_friction_surface(shp)
    expect_s4_class(out, "SpatRaster")
    expect_equal(spatial_values(out), terra::values(r)[, 1])
    call <- calls[[length(calls)]]
    expect_identical(call$dataset, "Explorer__2020_walking_only_friction_surface")
    expect_s3_class(call$shp, "sf")
    expect_true(sf::st_crs(call$shp) == sf::st_crs(4326))
  }
  bounds <- matrix(c(30, -1.05, 30.05, -1), nrow = 2)
  path <- tempfile(fileext = ".tif")
  get_friction_surface(extent = bounds, transport_type = "motorized", export = TRUE, output_dir = path)
  call <- calls[[length(calls)]]
  expect_identical(call$dataset, "Explorer__2020_motorized_friction_surface")
  expect_identical(call$extent, bounds)
  expect_null(call$shp)
  expect_true(terra::compareGeom(terra::rast(path), r))
  expect_error(get_friction_surface(export = TRUE, output_dir = path), "exist")
  expect_error(get_friction_surface(transport_type = "other"), "transport_type")
  expect_error(get_friction_surface(shp = poly, extent = bounds), "either")
  expect_error(get_friction_surface(extent = c(1, 2)), "2 by 2")
})

test_that("optional MAP network smoke test has a hard subprocess timeout", {
  skip_if(Sys.getenv("PATHTOOLS_NETWORK_TESTS") != "true", "Network tests are opt-in")
  skip_if_not_installed("malariaAtlas", "1.6.0")
  # system2 timeout terminates stalled GDAL/HTTP calls as well as R code.
  script <- tempfile(fileext = ".R")
  writeLines(c(sprintf('.libPaths(%s)', paste(deparse(.libPaths()), collapse = '')),
    'library(PATHtools)', 'options(timeout = 20)',
    'Sys.setenv(GDAL_HTTP_TIMEOUT = "20", GDAL_HTTP_MAX_RETRY = "0")',
    'for (mode in c("walking", "motorized")) {',
    'r <- get_friction_surface(extent = matrix(c(36.8, -1.3, 36.81, -1.29), nrow = 2), transport_type = mode)',
    'stopifnot(inherits(r, "SpatRaster"), any(is.finite(terra::values(r))), nzchar(terra::crs(r)))',
    '}'), script)
  log <- tempfile()
  status <- system2(file.path(R.home("bin"), "Rscript"), shQuote(script),
                    stdout = log, stderr = log, timeout = 90)
  expect_identical(status, 0L, info = paste(readLines(log), collapse = "\n"))
})
