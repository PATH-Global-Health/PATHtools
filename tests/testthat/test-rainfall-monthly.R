test_that("monthly URLs select native products without daily disaggregation", {
  dates <- as.Date(c("2022-12-01", "2023-01-01"))
  base <- "/vsicurl/https://data.chc.ucsb.edu/products/CHIRPS"
  expect_identical(.chirps_monthly_paths(dates, region = "africa"),
    paste0(base, "/v3.0/monthly/africa/tifs/chirps-v3.0.", c("2022.12", "2023.01"), ".tif"))
  expect_identical(.chirps_monthly_paths(dates),
    paste0(base, "/v3.0/monthly/global/tifs/chirps-v3.0.", c("2022.12", "2023.01"), ".tif"))
  expect_identical(.chirps_monthly_paths(dates, 2),
    paste0(base, "/v2.0/global_monthly/cogs/chirps-v2.0.", c("2022.12", "2023.01"), ".cog"))
  expect_identical(.chirps_monthly_paths(dates, "2", "africa"),
    paste0("/vsigzip/", base, "/v2.0/africa_monthly/tifs/chirps-v2.0.", c("2022.12", "2023.01"), ".tif.gz"))
  expect_error(.chirps_monthly_paths(as.Date("1980-12-01")), "1981-01-01")
  expect_error(.chirps_monthly_paths(dates, "4"), "arg")
  expect_error(rainfall(c("2022-01-02", "2022-01-31"), interval = "monthly"), "first day")
  expect_error(rainfall(c("2022-01-01", "2022-01-30"), interval = "monthly"), "last day")
  expect_error(rainfall(c("2023-02-01", "2023-02-28"), interval = "monthly"), "shapefile")
  expect_error(rainfall(c("2022-02-01", NA), interval = "monthly"), "valid dates")
  expect_error(rainfall("2022-02-01", interval = "monthly"), "start and end")
  expect_error(rainfall(c("2022-03-01", "2022-02-28"), interval = "monthly"), "end on or after")
  expect_error(rainfall(c("2022-01-01", "2022-01-02"), region = "africa"), "only for monthly")
})

test_that("native monthly extraction retains totals, shapes, CRS and NoData", {
  r <- terra::rast(nrows = 2, ncols = 2, xmin = 0, xmax = 2, ymin = 0, ymax = 2,
                   crs = "EPSG:4326", nlyrs = 2)
  terra::values(r) <- cbind(c(10, 20, 30, -9999), c(20, 40, 60, -9999))
  paths <- file.path(tempdir(), paste0("PATHtools-month-", 1:2, ".tif"))
  for (i in 1:2) terra::writeRaster(r[[i]], paths[i], overwrite = TRUE)
  requested <- NULL
  local_mocked_bindings(.chirps_monthly_paths = function(dates, version, region) {
    requested <<- dates
    paths[seq_along(dates)]
  }, .package = "PATHtools")
  s <- polygon_fixture(r); s$id <- "area"
  dates <- c("2023-12-01", "2024-01-31")
  total <- rainfall(dates, s, interval = "monthly", verbose = FALSE)
  expect_identical(requested, as.Date(c("2023-12-01", "2024-01-01")))
  expect_identical(names(total), c("id", "chirps_2023-12-01", "chirps_2024-01-01"))
  expect_equal(unlist(total[2:3], use.names = FALSE), c(60, 120))
  expect_identical(rainfall(dates, s, interval = "monthly", daily_method = "sat", verbose = FALSE), total)
  expect_equal(rainfall(dates, sf::st_transform(s, 3857), interval = "monthly", verbose = FALSE), total, tolerance = 1e-10)
  mean <- rainfall(dates, s, interval = "monthly", fun = "mean", long = TRUE, verbose = FALSE)
  expect_identical(mean$date, requested)
  expect_equal(mean$rainfall, c(20, 40))
  population <- r[[1]]; terra::values(population) <- c(1, 3, NA, 2)
  weighted <- rainfall(dates, s, interval = "monthly", pop_weight = TRUE,
                       population_raster = population, long = TRUE, verbose = FALSE)
  expect_equal(weighted$rainfall, c(70, 140))
  weighted_mean <- rainfall(dates, s, interval = "monthly", pop_weight = TRUE, fun = "mean",
                            population_raster = population, long = TRUE, verbose = FALSE)
  expect_equal(weighted_mean$rainfall, c(17.5, 35))
  projected_population <- terra::rast(nrows = 4, ncols = 4, xmin = -100000,
    xmax = 350000, ymin = -100000, ymax = 350000, crs = "EPSG:3857")
  terra::values(projected_population) <- 1
  projected_weighted <- rainfall(dates, s, interval = "monthly", pop_weight = TRUE,
    population_raster = projected_population, verbose = FALSE)
  expect_equal(projected_weighted, total, tolerance = 1e-6)
  # Geographic exact-coverage areas are approximately half a cell here.
  partial <- sf::st_as_sf(sf::st_as_sfc(sf::st_bbox(
    c(xmin = 0, ymin = 1, xmax = 0.5, ymax = 2), crs = sf::st_crs(4326))))
  fractional <- rainfall(dates, partial, interval = "monthly", verbose = FALSE)
  expect_equal(unlist(fractional, use.names = FALSE), c(5, 10), tolerance = 1e-4)
  single <- rainfall(c("2024-02-01", "2024-02-29"), rbind(s, s), interval = "monthly", verbose = FALSE)
  expect_equal(single[[2]], c(60, 60))
  summaries <- rainfall(dates, s, interval = "monthly", fun = c("sum", "mean"), long = TRUE, verbose = FALSE)
  expect_setequal(summaries$summary, c("sum", "mean"))
  expect_setequal(summaries$rainfall, c(60, 120, 20, 40))
  raster <- rainfall(dates, interval = "monthly", region = "africa", output_raster = TRUE, verbose = FALSE)
  expect_s4_class(raster, "SpatRaster")
  expect_equal(sum(is.na(terra::values(raster))), 2)
  expect_true(terra::compareGeom(raster, r))
  expect_equal(unname(terra::values(raster)[1, ]), c(10, 20))
  destination <- tempfile(fileext = ".tif")
  terra::writeRaster(raster, destination)
  expect_error(terra::writeRaster(raster * 2, destination), "exists")
  expect_equal(terra::values(terra::rast(destination)), terra::values(raster))
  terra::writeRaster(raster * 2, destination, overwrite = TRUE)
  expect_equal(terra::values(terra::rast(destination)), terra::values(raster * 2))
  expect_message(rainfall(dates, s, interval = "monthly", verbose = FALSE), NA)
})

test_that("generic daily calls use sum while legacy daily calls retain mean", {
  r <- terra::rast(nrows = 1, ncols = 2, xmin = 0, xmax = 2, ymin = 0, ymax = 1, crs = "EPSG:4326")
  terra::values(r) <- c(10, 20)
  path <- tempfile(fileext = ".tif")
  terra::writeRaster(r, path)
  local_mocked_bindings(.chirps_daily_paths = function(...) path, .package = "PATHtools")
  s <- polygon_fixture(r)
  dates <- c("2022-01-01", "2022-01-01")
  expect_equal(rainfall(dates, s, verbose = FALSE)[[1]], 30)
  expect_equal(daily_rainfall(dates, s, verbose = FALSE)[[1]], 15)
})

test_that("optional monthly endpoint smoke test has a hard timeout", {
  skip_if(Sys.getenv("PATHTOOLS_NETWORK_TESTS") != "true", "Network tests are opt-in")
  script <- tempfile(fileext = ".R")
  writeLines(c(sprintf('.libPaths(%s)', paste(deparse(.libPaths()), collapse = '')),
    'library(PATHtools)', 'options(timeout = 15)',
    'Sys.setenv(GDAL_HTTP_TIMEOUT = "15", GDAL_HTTP_MAX_RETRY = "0")',
    's <- sf::st_as_sf(sf::st_as_sfc(sf::st_bbox(c(xmin = 30, ymin = -1, xmax = 30.1, ymax = -0.9), crs = sf::st_crs(4326))))',
    'cache <- tempfile("chirps-live-cache-")',
    'for (version in c("3", "2")) for (region in c("africa", "global")) {',
    'r <- rainfall(c("2022-01-01", "2022-01-31"), s, interval = "monthly", region = region, version = version, output_raster = TRUE, verbose = FALSE, cache_dir = cache, timeout = 10, retries = 0)',
    'stopifnot(terra::nlyr(r) == 1L, isTRUE(all.equal(terra::res(r), c(0.05, 0.05), tolerance = 1e-6)), any(is.finite(terra::values(r))))',
    'cached <- rainfall(c("2022-01-01", "2022-01-31"), s, interval = "monthly", region = region, version = version, output_raster = TRUE, verbose = FALSE, cache_dir = cache, timeout = 10, retries = 0)',
    'stopifnot(isTRUE(all.equal(terra::values(r), terra::values(cached))))',
    'cat("Verified CHIRPS", version, region, "monthly download and reuse\\n")',
    '}'), script)
  log <- tempfile()
  status <- system2(file.path(R.home("bin"), "Rscript"), shQuote(script),
                    stdout = log, stderr = log, timeout = 60)
  expect_identical(status, 0L, info = paste(readLines(log), collapse = "\n"))
})
