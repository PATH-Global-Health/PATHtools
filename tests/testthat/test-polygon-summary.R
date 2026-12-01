summary_fixture <- function() {
  r <- terra::rast(nrows = 4, ncols = 5, xmin = 0, xmax = 5, ymin = 0, ymax = 4,
                   crs = "EPSG:3857", nlyrs = 2)
  terra::values(r) <- cbind(c(1, 2, 2, NA, 4, 5, 2, 2, 1, 5, NA, 4, 1, 4, 3, 3, 5, 1, 2, NA),
                           c(NA, 8, 8, 6, 1, 9, 2, 3, NA, 1, 8, 3, 8, 1, 3, NA, 2, 1, 8, 2))
  names(r) <- c("first", "second")
  w <- r[[1]]; terra::values(w) <- c(NA, 0, 2, 5, 3, 2, 1, NA, 0, 3, 2, 2, 1, 0, 1, 3, 5, 2, 0, 1)
  geometries <- lapply(list(c(.2, 3.7, .1, 3.8), c(1.1, 4.3, .3, 2.6), c(0, .01, 0, .01)), function(x) {
    sf::st_as_sf(terra::as.polygons(terra::ext(x), crs = terra::crs(r)))
  })
  list(r = r, w = w, s = do.call(rbind, geometries))
}

test_that("native exact sums and weighted means have known values", {
  r <- terra::rast(nrows = 2, ncols = 2, xmin = 0, xmax = 2, ymin = 0, ymax = 2,
                   vals = c(1, 2, NA, 4), crs = "EPSG:3857")
  s <- sf::st_as_sf(terra::as.polygons(terra::ext(.25, 1.75, .25, 1.75), crs = terra::crs(r)))
  w <- r; terra::values(w) <- c(1, 3, 5, NA)
  expect_equal(.polygon_summary(r, s, "sum")[[1]], 7 * .75^2)
  expect_equal(.polygon_summary(r, s, "mean")[[1]], 7 / 3)
  expect_equal(.polygon_summary(r, s, "count")[[1]], 3 * .75^2)
  expect_equal(.polygon_summary(r, s, "weighted_sum", w)[[1]], 7 * .75^2)
  expect_equal(.polygon_summary(r, s, "weighted_mean", w)[[1]], 7 / 4)
  terra::values(w) <- 0
  expect_true(is.nan(.polygon_summary(r, s, "weighted_mean", w)[[1]]))
})

test_that("all exposed named summaries match exactextractr on fractional cells", {
  skip_if_not_installed("exactextractr")
  f <- summary_fixture()
  operations <- c("sum", "mean", "min", "max", "count", "median", "mode", "majority",
                   "minority", "variety", "variance", "stdev", "coefficient_of_variation",
                   "frac", "weighted_frac", "weighted_sum", "weighted_mean",
                   "weighted_variance", "weighted_stdev")
  for (r in list(f$r[[1]], f$r)) for (operation in operations) {
    w <- if (grepl("^weighted", operation)) f$w else NULL
    reference <- exactextractr::exact_extract(r, f$s, operation, weights = w,
                     default_weight = 0, force_df = TRUE, progress = FALSE)
    actual <- .polygon_summary(r, f$s, operation, w)
    if (operation %in% c("frac", "weighted_frac")) {
      expect_identical(names(actual), names(reference))
      actual <- actual[, names(reference), drop = FALSE]
    }
    expect_equal(unname(as.matrix(actual)), unname(as.matrix(reference)), tolerance = 1e-6,
                 info = operation)
  }
})

test_that("empty coverage, all NoData, zero weights, and ties retain their meaning", {
  skip_if_not_installed("exactextractr")
  f <- summary_fixture()
  outside <- sf::st_as_sf(terra::as.polygons(terra::ext(6, 7, 6, 7), crs = terra::crs(f$r)))
  for (r in list(f$r, terra::setValues(f$r, NA))) {
    for (s in list(f$s, outside)) for (op in c("sum", "count", "mean", "min", "max", "median", "mode", "minority", "variety", "variance", "stdev")) {
      reference <- exactextractr::exact_extract(r, s, op, force_df = TRUE, progress = FALSE)
      expect_equal(unname(as.matrix(.polygon_summary(r, s, op))), unname(as.matrix(reference)), tolerance = 1e-6, info = op)
    }
  }
  r <- f$r[[1]]; terra::values(r) <- rep(c(1, 2), 10)
  s <- polygon_fixture(r)
  expect_equal(.polygon_summary(r, s, "mode")[[1]], 2)
  expect_equal(.polygon_summary(r, s, "minority")[[1]], 1)
  custom <- function(values, coverage) data.frame(lapply(values, function(x) sum(x * coverage, na.rm = TRUE)))
  expect_equal(unname(as.matrix(.polygon_summary(f$r, f$s, custom))),
               unname(as.matrix(exactextractr::exact_extract(f$r, f$s, custom, progress = FALSE))), tolerance = 1e-6)
})


test_that("advanced summaries work without a legacy backend", {
  r <- terra::rast(nrows = 2, ncols = 2, xmin = 0, xmax = 2, ymin = 0, ymax = 2,
                   vals = c(1, 2, 2, 5), crs = "EPSG:3857")
  s <- sf::st_as_sf(terra::as.polygons(terra::ext(r), crs = terra::crs(r)))
  expected <- c(median = 2, mode = 2, majority = 2, minority = 1, variety = 3,
                variance = 2.25, stdev = 1.5, coefficient_of_variation = .6)
  for (op in names(expected)) expect_equal(.polygon_summary(r, s, op)[[1]], unname(expected[op]))
  expect_equal(unname(unlist(.polygon_summary(r, s, "frac"))), c(.25, .5, .25))
  w <- r; terra::values(w) <- c(1, 0, NA, 1)
  expect_equal(.polygon_summary(r, s, "weighted_variance", w)[[1]], 4)
  expect_equal(.polygon_summary(r, s, "weighted_stdev", w)[[1]], 2)
})


test_that("categorical near-ties retain the former coverage rounding", {
  r <- terra::rast(nrows = 1, ncols = 2, xmin = 0, xmax = 2, ymin = 0, ymax = 1,
                   vals = c(1, 2), crs = "EPSG:3857")
  s <- sf::st_as_sf(terra::as.polygons(terra::ext(.49999999, 1.5, 0, 1), crs = terra::crs(r)))
  expect_equal(.polygon_summary(r, s, "mode")[[1]], 2)
  expect_equal(.polygon_summary(r, s, "majority")[[1]], 2)
  expect_equal(.polygon_summary(r, s, "minority")[[1]], 1)
  expect_equal(.polygon_summary(r, s, "median")[[1]], 1.5)
  terra::values(r) <- Inf
  expect_equal(.polygon_summary(r, s, "min")[[1]], Inf)
  expect_equal(.polygon_summary(r, s, "max")[[1]], Inf)
})
