# Run directly with Rscript tests/rainfall.R, or as part of R CMD check.
if (file.exists(file.path("R", "rainfall.R"))) {
  source(file.path("R", "polygon-summary.R"))
  source(file.path("R", "rainfall-cache.R"))
  source(file.path("R", "rainfall.R"))
} else {
  library(PATHtools)
  .chirps_daily_paths <- getFromNamespace(".chirps_daily_paths", "PATHtools")
}

expect_error <- function(expr, pattern) {
  error <- tryCatch({ force(expr); NULL }, error = identity)
  stopifnot(inherits(error, "error"), grepl(pattern, conditionMessage(error)))
}

stopifnot(identical(names(formals(daily_rainfall))[1:8],
  c("dates", "shapefile", "output_raster", "fun", "long", "verbose", "pop_weight", "population_raster")))

dates <- as.Date(c("2022-12-31", "2023-01-01"))
stopifnot(identical(formals(daily_rainfall)$version, "3"))
stopifnot(identical(formals(daily_rainfall)$daily_method, "rnl"))
base <- "/vsicurl/https://data.chc.ucsb.edu/products/CHIRPS"
stopifnot(identical(
  .chirps_daily_paths(dates),
  paste0(base, "/v3.0/daily/final/rnl/", c("2022", "2023"),
         "/chirps-v3.0.rnl.", c("2022.12.31", "2023.01.01"), ".tif")
))
stopifnot(identical(
  .chirps_daily_paths(dates, daily_method = "sat"),
  paste0(base, "/v3.0/daily/final/sat/", c("2022", "2023"),
         "/chirps-v3.0.sat.", c("2022.12.31", "2023.01.01"), ".tif")
))
v2 <- .chirps_daily_paths(dates, version = "2")
stopifnot(identical(
  v2,
  paste0(base, "/v2.0/global_daily/cogs/p05/", c("2022", "2023"),
         "/chirps-v2.0.", c("2022.12.31", "2023.01.01"), ".cog")
))
stopifnot(identical(v2, .chirps_daily_paths(dates, version = 2)))
stopifnot(identical(v2, .chirps_daily_paths(dates, version = "2", daily_method = "unused")))
expect_error(.chirps_daily_paths(dates, version = "4"), "arg")
expect_error(.chirps_daily_paths(dates, daily_method = "other"), "arg")
expect_error(.chirps_daily_paths(as.Date("1997-12-31"), daily_method = "sat"), "1998-01-01")
expect_error(.chirps_daily_paths(as.Date("1980-12-31")), "1981-01-01")
expect_error(.chirps_daily_paths(as.Date("1980-12-31"), version = "2"), "1981-01-01")
stopifnot(length(.chirps_daily_paths(as.Date("1998-01-01"), daily_method = "sat")) == 1L)
expect_error(daily_rainfall("2022-01-01", NULL), "start and end")
expect_error(daily_rainfall(c("2022-01-02", "2022-01-01"), NULL), "end on or after")
expect_error(daily_rainfall(c(NA_character_, "2022-01-01"), NULL), "valid dates")

# Use small local rasters to exercise the public function without network access.
local({
  directory <- tempfile("chirps-test-")
  dir.create(directory)
  on.exit(unlink(directory, recursive = TRUE))
  r <- terra::rast(nrows = 2, ncols = 2, xmin = 0, xmax = 2,
                   ymin = 0, ymax = 2, crs = "EPSG:4326", nlyrs = 2)
  terra::values(r) <- cbind(c(1, 2, 3, -9999), c(2, 4, 6, -9999))
  paths <- file.path(directory, paste0("day", 1:2, ".tif"))
  for (i in 1:2) terra::writeRaster(r[[i]], paths[i])
  polygon <- sf::st_as_sf(sf::st_as_sfc(sf::st_bbox(
    c(xmin = 0, ymin = 0, xmax = 2, ymax = 2), crs = sf::st_crs(4326)
  )))
  polygon$id <- "test-area"

  # Replace only URL resolution; cropping, NA handling and extraction stay real.
  rainfall <- daily_rainfall
  fixture_environment <- new.env(parent = environment(rainfall))
  selections <- list()
  fixture_environment$.chirps_daily_paths <- function(dates, version, daily_method) {
    selections[[length(selections) + 1L]] <<- c(version = version, daily_method = daily_method)
    paths[seq_along(dates)]
  }
  environment(rainfall) <- fixture_environment
  range <- c("2022-01-01", "2022-01-02")

  wide <- suppressMessages(rainfall(range, polygon))
  stopifnot(identical(names(wide), c("id", "chirps_2022-01-01", "chirps_2022-01-02")))
  stopifnot(isTRUE(all.equal(wide[[2]], 2)), isTRUE(all.equal(wide[[3]], 4)))
  long <- suppressMessages(rainfall(range, polygon, long = TRUE))
  stopifnot(identical(long$date, as.Date(range)), identical(long$rainfall, c(2, 4)))
  output <- suppressMessages(rainfall(range, polygon, output_raster = TRUE))
  stopifnot(inherits(output, "SpatRaster"), terra::nlyr(output) == 2L)
  stopifnot(sum(is.na(terra::values(output))) == 2L)
  single <- suppressMessages(rainfall(rep(range[1], 2), polygon))
  stopifnot(identical(names(single), c("id", "chirps_2022-01-01")), single[[2]] == 2)
  two_areas <- rbind(polygon, polygon)
  two_areas$id <- c("first", "second")
  single <- suppressMessages(rainfall(rep(range[1], 2), two_areas))
  stopifnot(nrow(single) == 2L, identical(single[[2]], c(2, 2)))
  legacy <- suppressMessages(rainfall(range, polygon, version = "2"))
  stopifnot(identical(legacy, wide))
  stopifnot(identical(tail(selections, 1)[[1]][["version"]], "2"))
  sat <- suppressMessages(rainfall(range, polygon, daily_method = "sat"))
  stopifnot(identical(sat, wide), identical(tail(selections, 1)[[1]][["daily_method"]], "sat"))

  population <- r[[1]]
  terra::values(population) <- c(1, 3, NA, 2)
  # Preserve main's eighth positional argument, population_raster, from PR #33.
  weighted <- suppressMessages(rainfall(range, polygon, FALSE, "mean", FALSE, TRUE, TRUE, population))
  stopifnot(isTRUE(all.equal(weighted[[2]], 1.75)), isTRUE(all.equal(weighted[[3]], 3.5)))
  weighted_v2 <- suppressMessages(rainfall(range, polygon, pop_weight = TRUE,
                           population_raster = population, version = "2"))
  stopifnot(identical(weighted_v2, weighted))
})
