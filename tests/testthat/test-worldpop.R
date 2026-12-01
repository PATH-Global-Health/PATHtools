test_that("WorldPop's native download is cached and partial files are cleaned", {
  cache <- tempfile(); dir.create(cache)
  local_mocked_bindings(R_user_dir = function(...) cache, .package = "tools")
  count <- 0L
  local_mocked_bindings(download.file = function(url, destfile, ...) {
    expect_match(url, "/2020/0_Mosaicked/ppp_2020_1km_Aggregated.tif", fixed = TRUE)
    count <<- count + 1L
    r <- terra::rast(nrows = 2, ncols = 2, xmin = 0, xmax = 2, ymin = 0, ymax = 2,
                     vals = c(1, 2, 3, NA), crs = "EPSG:4326")
    terra::writeRaster(r, destfile)
    0L
  }, .package = "utils")
  timeout <- getOption("timeout")
  r <- suppressMessages(.worldpop_raster())
  expect_s4_class(r, "SpatRaster")
  expect_equal(spatial_values(r), c(1, 2, 3, NA))
  expect_s4_class(.worldpop_raster(), "SpatRaster")
  expect_identical(count, 1L)
  expect_identical(getOption("timeout"), timeout)
  expect_identical(list.files(cache), "ppp_2020_1km_Aggregated.tif")
})

test_that("failed WorldPop downloads never leave a published or partial cache", {
  cache <- tempfile(); dir.create(cache)
  local_mocked_bindings(R_user_dir = function(...) cache, .package = "tools")
  local_mocked_bindings(download.file = function(url, destfile, ...) {
    writeLines("partial", destfile)
    1L
  }, .package = "utils")
  timeout <- getOption("timeout")
  expect_error(suppressMessages(.worldpop_raster()), "download failed")
  expect_length(list.files(cache), 0L)
  expect_identical(getOption("timeout"), timeout)
})

test_that("optional full WorldPop download matches the documented 2020 grid", {
  skip_if(Sys.getenv("PATHTOOLS_WORLDPOP_NETWORK_TESTS") != "true",
          "Large WorldPop download is opt-in")
  directory <- tempfile(); dir.create(directory)
  script <- tempfile(fileext = ".R"); log <- tempfile()
  writeLines(c(sprintf('.libPaths(%s)', paste(deparse(.libPaths()), collapse = '')),
    sprintf('Sys.setenv(R_USER_CACHE_DIR = %s)', encodeString(directory, quote = '"')),
    'library(PATHtools)',
    'r <- PATHtools:::.worldpop_raster()',
    'stopifnot(nrow(r) == 18720, ncol(r) == 43200)',
    'stopifnot(isTRUE(all.equal(terra::res(r), rep(1/120, 2), tolerance = 1e-8)))',
    'nairobi <- terra::extract(r, matrix(c(36.82, -1.29), ncol = 2))[[1]]',
    'stopifnot(is.finite(nairobi), nairobi > 0)'), script)
  status <- system2(file.path(R.home("bin"), "Rscript"), shQuote(script),
                    stdout = log, stderr = log, timeout = 300)
  expect_identical(status, 0L, info = paste(utils::tail(readLines(log), 20), collapse = "\n"))
})
