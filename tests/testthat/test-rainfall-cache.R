cache_fixture <- function() {
  r <- terra::rast(nrows = 2, ncols = 2, xmin = 0, xmax = 2, ymin = 0, ymax = 2,
                   crs = "EPSG:4326")
  terra::values(r) <- c(10, 20, 30, -9999)
  path <- tempfile(fileext = ".tif")
  terra::writeRaster(r, path)
  list(raster = r, path = path, size = file.info(path)$size)
}

cache_response <- function(status = 200L, length = NULL, retry_after = NULL) {
  headers <- list()
  if (!is.null(length)) headers[["content-length"]] <- as.character(length)
  if (!is.null(retry_after)) headers[["retry-after"]] <- as.character(retry_after)
  structure(list(status_code = status, headers = headers), class = "response")
}

test_that("downloads are validated, reused offline and preserve raster outputs", {
  fixture <- cache_fixture()
  directory <- tempfile("chirps-cache-")
  calls <- 0L
  local_mocked_bindings(.chirps_get = function(url, destination, timeout) {
    calls <<- calls + 1L
    file.copy(fixture$path, destination, overwrite = TRUE)
    cache_response(length = fixture$size)
  }, .package = "PATHtools")
  dates <- c("2022-08-01", "2022-08-31")
  arguments <- list(dates = dates, interval = "monthly", region = "africa",
                    cache_dir = directory, output_raster = TRUE, verbose = FALSE)
  downloaded <- do.call(rainfall, arguments)
  expect_equal(calls, 1L)
  cached <- file.path(directory, "v3.0/monthly/africa/tifs/chirps-v3.0.2022.08.tif")
  expect_true(.chirps_validate(cached))
  expect_identical(unname(tools::md5sum(cached)), unname(tools::md5sum(fixture$path)))
  expect_equal(terra::values(downloaded, mat = FALSE), c(10, 20, 30, NA))
  expect_identical(names(downloaded), "chirps_2022-08-01")
  expect_true(terra::compareGeom(downloaded, fixture$raster))
  reused <- do.call(rainfall, arguments)
  expect_equal(calls, 1L)
  expect_equal(terra::values(reused), terra::values(downloaded))
  s <- polygon_fixture(fixture$raster)
  expect_equal(rainfall(dates, s, interval = "monthly", region = "africa",
    cache_dir = directory, verbose = FALSE)[[1]], 60)
  population <- fixture$raster; terra::values(population) <- c(1, 3, NA, 2)
  expect_equal(rainfall(dates, s, interval = "monthly", region = "africa",
    cache_dir = directory, pop_weight = TRUE, fun = "mean",
    population_raster = population, verbose = FALSE)[[1]], 17.5)
  expect_equal(calls, 1L)
  # The streaming option bypasses both HTTP downloading and cache creation.
  stream <- .chirps_monthly_paths(as.Date(dates[1]), region = "africa")
  expect_identical(.chirps_access(stream, as.Date(dates[1]), "remote", directory, 10, 0, FALSE), stream)
  expect_equal(calls, 1L)
})

test_that("cache keys separate products and retain compressed v2 files", {
  fixture <- cache_fixture()
  date <- as.Date("2022-01-01")
  paths <- c(.chirps_monthly_paths(date), .chirps_monthly_paths(date, region = "africa"),
    .chirps_monthly_paths(date, "2"), .chirps_monthly_paths(date, "2", "africa"),
    .chirps_daily_paths(date), .chirps_daily_paths(date, daily_method = "sat"),
    .chirps_daily_paths(date, "2"))
  requested <- character()
  local_mocked_bindings(.chirps_get = function(url, destination, timeout) {
    requested <<- c(requested, url)
    if (endsWith(url, ".gz")) {
      bytes <- readBin(fixture$path, "raw", n = fixture$size)
      connection <- gzfile(destination, "wb")
      writeBin(bytes, connection); close(connection)
    } else file.copy(fixture$path, destination, overwrite = TRUE)
    cache_response(length = file.info(destination)$size)
  }, .package = "PATHtools")
  cached <- .chirps_access(paths, rep(date, length(paths)), "download", tempfile(), 10, 0, FALSE)
  expect_length(unique(cached), length(paths))
  expect_true(all(vapply(sub("^/vsigzip/", "", cached), .chirps_validate, logical(1))))
  expect_true(startsWith(cached[4], "/vsigzip/"))
  expect_true(endsWith(cached[4], ".tif.gz"))
  expect_equal(terra::values(terra::rast(cached[4])), terra::values(fixture$raster))
  expect_false(any(grepl("vsicurl", requested)))
})

test_that("interrupted, invalid and truncated transfers cannot become cache entries", {
  fixture <- cache_fixture()
  destination <- file.path(tempfile(), "month.tif")
  dir.create(dirname(destination))
  writeLines("invalid existing cache", destination)
  local_mocked_bindings(.chirps_get = function(url, destination, timeout) {
    writeLines("partial transfer", destination)
    stop("connection interrupted")
  }, .package = "PATHtools")
  expect_error(.chirps_download("https://example.test/month.tif", destination,
    "2022-08", 10, 0, FALSE), "2022-08.*https://example.test/month.tif.*connection interrupted")
  expect_false(.chirps_validate(destination))
  expect_length(list.files(dirname(destination), pattern = "part", all.files = TRUE), 0)
  local_mocked_bindings(.chirps_get = function(url, destination, timeout) {
    writeLines("<html>not a TIFF</html>", destination)
    cache_response(length = file.info(destination)$size)
  }, .package = "PATHtools")
  expect_error(.chirps_download("https://example.test/month.tif", destination,
    "2022-08", 10, 0, FALSE), "complete raster")
  local_mocked_bindings(.chirps_get = function(url, destination, timeout) {
    file.copy(fixture$path, destination, overwrite = TRUE)
    cache_response(length = fixture$size + 10)
  }, .package = "PATHtools")
  expect_error(.chirps_download("https://example.test/month.tif", destination,
    "2022-08", 10, 0, FALSE), "Incomplete download")
  expect_false(.chirps_validate(destination))
  expect_length(list.files(dirname(destination), pattern = "part", all.files = TRUE), 0)
  # Replace the bad cache entry only after a fully validated replacement exists.
  local_mocked_bindings(.chirps_get = function(url, destination, timeout) {
    file.copy(fixture$path, destination, overwrite = TRUE)
    cache_response()
  }, .package = "PATHtools")
  expect_identical(.chirps_download("https://example.test/month.tif", destination,
    "2022-08", 10, 0, FALSE), destination)
  expect_true(.chirps_validate(destination))
  # Header-only TIFFs must fail the full-band read, not just metadata opening.
  truncated <- tempfile(fileext = ".tif")
  writeBin(readBin(fixture$path, "raw", n = floor(fixture$size / 2)), truncated)
  expect_false(.chirps_validate(truncated))
})

test_that("transient failures retry with backoff and Retry-After; 404 does not", {
  fixture <- cache_fixture()
  calls <- 0L; waits <- numeric()
  local_mocked_bindings(.chirps_sleep = function(seconds) waits <<- c(waits, seconds),
    .chirps_get = function(url, destination, timeout) {
      calls <<- calls + 1L
      if (calls == 1L) stop("connection reset")
      if (calls == 2L) return(cache_response(503L, retry_after = 7))
      file.copy(fixture$path, destination, overwrite = TRUE)
      cache_response(length = fixture$size)
    }, .package = "PATHtools")
  destination <- file.path(tempfile(), "month.tif")
  .chirps_download("https://example.test/month.tif", destination, "2022-08", 10, 2, FALSE)
  expect_equal(calls, 3L)
  expect_true(waits[1] >= 1 && waits[1] <= 2)
  expect_equal(waits[2], 7)
  expect_true(.chirps_validate(destination))
  calls <- 0L; waits <- numeric()
  local_mocked_bindings(.chirps_get = function(...) {
    calls <<- calls + 1L
    cache_response(404L)
  }, .package = "PATHtools")
  missing <- file.path(tempfile(), "missing.tif")
  expect_error(.chirps_download("https://example.test/missing.tif", missing,
    "2022-09", 10, 3, FALSE), "2022-09.*https://example.test/missing.tif.*HTTP 404")
  expect_equal(calls, 1L)
  expect_length(waits, 0)
  expect_false(file.exists(missing))
  calls <- 0L
  local_mocked_bindings(.chirps_get = function(...) {
    calls <<- calls + 1L
    cache_response(429L, retry_after = 1000)
  }, .package = "PATHtools")
  expect_error(.chirps_download("https://example.test/month.tif", missing,
    "2022-09", 10, 3, FALSE), "Retry-After.*retry later")
  expect_equal(calls, 1L)
  calls <- 0L
  local_mocked_bindings(.chirps_get = function(...) {
    calls <<- calls + 1L
    cache_response(503L)
  }, .package = "PATHtools")
  expect_error(.chirps_download("https://example.test/month.tif", missing,
    "2022-09", 10, 2, FALSE), "HTTP 503")
  expect_equal(calls, 3L)
  expect_false(file.exists(missing))
  future <- format(Sys.time() + 60, "%a, %d %b %Y %H:%M:%S GMT", tz = "GMT", usetz = FALSE)
  expect_true(.chirps_retry_after(cache_response(503L, retry_after = future)) > 55)
  expect_equal(.chirps_retry_after(cache_response(503L, retry_after = "invalid")), 0)
})

test_that("download arguments and original positional arguments are checked", {
  expect_identical(names(formals(rainfall))[1:12], c("dates", "shapefile", "interval",
    "output_raster", "fun", "long", "verbose", "pop_weight", "population_raster",
    "version", "daily_method", "region"))
  expect_identical(names(formals(daily_rainfall))[1:10], c("dates", "shapefile", "output_raster",
    "fun", "long", "verbose", "pop_weight", "population_raster", "version", "daily_method"))
  expect_error(.chirps_access(character(), as.Date(character()), "download", "x", NA, 1, FALSE), "timeout")
  expect_error(.chirps_access(character(), as.Date(character()), "download", "x", 1, -1, FALSE), "retries")
  expect_error(.chirps_access(character(), as.Date(character()), "download", "", 1, 1, FALSE), "cache_dir")
})
