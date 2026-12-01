test_that("native graph matches gdistance across varied grids, barriers and origins", {
  skip_if_not_installed("gdistance")
  set.seed(104)
  for (latitude in c(-75, 0, 60, 85)) {
    for (size in list(c(1, 1), c(1, 7), c(7, 1), c(9, 13))) {
      r <- terra::rast(nrows = size[1], ncols = size[2], xmin = 30, xmax = 30.4,
                       ymin = latitude, ymax = latitude + .2, crs = "EPSG:4326")
      v <- runif(terra::ncell(r), .001, .1)
      if (length(v) > 3) v[sample(seq_along(v), floor(length(v) / 5))] <- NA
      terra::values(r) <- v
      origins <- unique(c(which(!is.na(v))[1], tail(which(!is.na(v)), 1)))
      xy <- terra::xyFromCell(r, origins)
      p <- data.frame(x = xy[, 1], y = xy[, 2])
      actual <- create_travel_surface(r, p)
      expect_equal(spatial_values(actual), spatial_values(reference_travel(r, p)), tolerance = 1e-12)
      for (i in seq_len(nrow(p))) expect_travel_reference(create_travel_surface(r, p[i, ]), r, p[i, ])
    }
  }
  # Global adjacency must wrap across the date line just as gdistance does.
  r <- terra::rast(nrows = 4, ncols = 12, xmin = -180, xmax = 180,
                   ymin = -60, ymax = 60, crs = "EPSG:4326", vals = runif(48, .01, .1))
  p <- data.frame(x = 165, y = 15)
  expect_travel_reference(create_travel_surface(r, p), r, p)
})

test_that("old transition caches and explicit RasterLayer results remain usable", {
  skip_if_not_installed("gdistance")
  r <- friction_fixture(); p <- point_fixture(r)
  graph <- gdistance::geoCorrection(gdistance::transition(raster::raster(r), function(x) 1 / mean(x), 8))
  dir <- tempfile(); dir.create(dir)
  raster::crs(graph) <- terra::crs(r)
  saveRDS(graph, file.path(dir, "HF.T.GC.rds"))
  run <- function() create_travel_surface(r, p, output_dir = dir,
                         transition_matrix_exists_flag = TRUE, output_class = "raster")
  if (is.na(sf::st_crs(raster::crs(graph))$wkt)) {
    expect_warning(actual <- run(), "no CRS")
  } else actual <- run()
  expect_s4_class(actual, "RasterLayer")
  expect_travel_reference(actual, r, p)
  # Rebuilding writes the new format, with no external pointers or Spatial classes.
  create_travel_surface(r, p, output_dir = dir, save_transition_matrix = TRUE, overwrite = TRUE)
  cache <- readRDS(file.path(dir, "HF.T.GC.rds"))
  expect_s3_class(cache, "PATHtools_travel_graph")
  expect_s3_class(cache$graph, "igraph")
  expect_false(any(vapply(cache$grid, inherits, logical(1), "SpatRaster")))
  expect_travel_reference(create_travel_surface(r, p, output_dir = dir, overwrite = TRUE,
                                               transition_matrix_exists_flag = TRUE), r, p)
})

test_that("a saved legacy fixture gives a useful message without gdistance", {
  r <- terra::rast(nrows = 2, ncols = 2, xmin = 0, xmax = .02, ymin = 0,
                   ymax = .02, crs = "EPSG:4326", vals = 1)
  path <- test_path("fixtures", "legacy-transition.rds")
  if (!requireNamespace("gdistance", quietly = TRUE)) {
    expect_error(suppressMessages(.read_travel_graph(path, r)), "Install gdistance")
  } else {
    expect_warning(graph <- .read_travel_graph(path, r), "no CRS")
    xy <- terra::xyFromCell(r, 1)
    expect_travel_reference(.travel_raster(graph, 1), r, data.frame(x = xy[, 1], y = xy[, 2]))
  }
})
