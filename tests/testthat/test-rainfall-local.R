test_that("rainfall summaries preserve shape, weighting and local NoData behavior", {
  r <- terra::rast(nrows = 2, ncols = 2, xmin = 0, xmax = 2, ymin = 0, ymax = 2,
                   crs = "EPSG:4326", nlyrs = 2)
  terra::values(r) <- cbind(c(1, 2, 3, -9999), c(2, 4, 6, -9999))
  paths <- file.path(tempdir(), paste0("PATHtools-rain-", seq_len(2), ".tif"))
  for (i in 1:2) terra::writeRaster(r[[i]], paths[i], overwrite = TRUE)
  s <- polygon_fixture(r); s$id <- "area"
  population <- r[[1]]; terra::values(population) <- c(1, 3, NA, 2)
  # The existing downloader builds URLs internally. Replace only raster opening.
  original_rast <- terra::rast
  local_mocked_bindings(rast = function(x, ...) {
    if (is.character(x) && all(startsWith(x, "/vsicurl"))) {
      # The URL format differs between main and the isolated CHIRPS branch.
      return(original_rast(paths[seq_along(x)]))
    }
    original_rast(x, ...)
  }, .package = "terra")
  dates <- c("2022-01-01", "2022-01-02")
  wide <- suppressMessages(daily_rainfall(dates, s, access = "remote"))
  expect_identical(names(wide), c("id", "chirps_2022-01-01", "chirps_2022-01-02"))
  expect_equal(unlist(wide[2:3], use.names = FALSE), c(2, 4))
  single <- suppressMessages(daily_rainfall(rep(dates[1], 2), s, access = "remote"))
  expect_identical(names(single), c("id", "chirps_2022-01-01"))
  weighted <- suppressMessages(daily_rainfall(dates, s, access = "remote", pop_weight = TRUE, population_raster = population))
  expect_equal(unlist(weighted[2:3], use.names = FALSE), c(1.75, 3.5))
  total <- suppressMessages(daily_rainfall(dates, s, access = "remote", pop_weight = TRUE, population_raster = population, fun = "sum"))
  expect_equal(unlist(total[2:3], use.names = FALSE), c(7, 14))
  long <- suppressMessages(daily_rainfall(dates, s, access = "remote", pop_weight = TRUE, population_raster = population, long = TRUE))
  expect_identical(long$date, as.Date(dates))
  expect_equal(long$rainfall, c(1.75, 3.5))
  fractions <- suppressMessages(daily_rainfall(dates, s, access = "remote", fun = "frac"))
  expect_false(anyNA(names(fractions)))
  expect_true("chirps_2022-01-01_frac_1" %in% names(fractions))
  expect_equal(fractions[["chirps_2022-01-01_frac_1"]], 1 / 3)
  expect_equal(fractions[["chirps_2022-01-02_frac_1"]], 0)
  fractional_long <- suppressMessages(daily_rainfall(dates, s, access = "remote", fun = "frac", long = TRUE))
  expect_identical(sort(unique(fractional_long$date)), as.Date(dates))
  expect_true("summary" %in% names(fractional_long))
  native <- suppressMessages(daily_rainfall(dates, s, access = "remote", output_raster = TRUE))
  expect_s4_class(native, "SpatRaster")
  expect_equal(sum(is.na(terra::values(native))), 2)
})
