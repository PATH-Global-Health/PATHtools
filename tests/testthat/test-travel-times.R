test_that("the historical graph is numerically unchanged on aligned grids", {
  r <- friction_fixture()
  terra::values(r)[c(12, 13)] <- NA
  p <- point_fixture(r)
  expected <- reference_travel(r, p)
  for (input in list(r, raster::raster(r))) {
    actual <- create_travel_surface(input, p, extent_file = r, parallel = FALSE)
    expect_s4_class(actual, "RasterLayer")
    expect_true(terra::compareGeom(terra::rast(actual), r))
    expect_equal(raster::values(actual), raster::values(expected), tolerance = 1e-12)
  }
  path <- tempfile(fileext = ".tif")
  terra::writeRaster(r, path, datatype = "FLT8S", NAflag = -9999)
  actual <- create_travel_surface(path, p)
  expect_equal(raster::values(actual), raster::values(expected), tolerance = 1e-12)
})

test_that("eight-neighbor distances, geographic correction, and minutes are retained", {
  for (latitude in c(0, 60)) {
    r <- terra::rast(nrows = 3, ncols = 3, xmin = 30, xmax = 30.03,
                     ymin = latitude, ymax = latitude + .03, crs = "EPSG:4326")
    terra::values(r) <- .01 # minutes per meter
    xy <- terra::xyFromCell(r, c(5, 6, 9))
    p <- data.frame(x = xy[1, 1], y = xy[1, 2])
    out <- create_travel_surface(r, p)
    distances <- raster::pointDistance(xy[1, , drop = FALSE], xy[-1, , drop = FALSE], lonlat = TRUE)
    expect_equal(raster::values(out)[5], 0)
    expect_equal(raster::values(out)[c(6, 9)], as.numeric(distances) * .01, tolerance = 1e-6)
    terra::values(r) <- .6 # same costs expressed as seconds per meter
    seconds <- create_travel_surface(r, p)
    expect_equal(raster::values(seconds), raster::values(out) * 60, tolerance = 1e-10)
  }
})

test_that("NoData cells block travel, including disconnected components", {
  r <- friction_fixture()
  terra::values(r)[11:15] <- NA
  p <- point_fixture(r)[1, ]
  actual <- create_travel_surface(r, p)
  expect_equal(raster::values(actual), raster::values(reference_travel(r, p)))
  expect_true(all(is.infinite(raster::values(actual)[16:25])))
  expect_error(create_travel_surface(r, data.frame(x = 0, y = 0)), "non-NA")
  terra::values(r)[1] <- -1
  expect_error(create_travel_surface(r, p), "positive")
})

test_that("sf handles projected vector extents and terra handles raster reprojection", {
  r <- friction_fixture()
  p <- point_fixture(r)
  poly <- polygon_fixture(r)
  projected <- sf::st_transform(poly, 3857)
  expected <- create_travel_surface(r, p, extent_file = poly, clip_flag = TRUE)
  gpkg <- tempfile(fileext = ".gpkg")
  shp <- tempfile(fileext = ".shp")
  sf::st_write(projected, gpkg, quiet = TRUE)
  sf::st_write(projected, shp, quiet = TRUE)
  for (extent in list(projected, gpkg, shp, sf::as_Spatial(projected))) {
    actual <- create_travel_surface(r, p, extent_file = extent, clip_flag = TRUE)
    expect_equal(raster::values(actual), raster::values(expected), tolerance = 1e-12)
    expect_true(terra::compareGeom(terra::rast(actual), r))
  }
  # Both clip paths work at zero-valued bounds, where the old sign logic failed.
  r0 <- terra::shift(r, dx = -30, dy = 1.05)
  p0 <- point_fixture(r0)
  expect_s4_class(create_travel_surface(r0, p0, polygon_fixture(r0)), "RasterLayer")
  projected_r <- terra::project(r, "EPSG:3857")
  reprojected <- terra::project(projected_r, "EPSG:4326", method = "bilinear")
  actual <- create_travel_surface(projected_r, p)
  expect_equal(raster::values(actual), raster::values(reference_travel(reprojected, p)))
  expect_s4_class(create_travel_surface(r, p, extent_file = projected_r), "RasterLayer")
  terra::crs(r) <- ""
  expect_error(create_travel_surface(r, p), "CRS")
})

test_that("cropping retains the friction grid and exact coordinate names", {
  r <- friction_fixture()
  p <- point_fixture(r)
  p$x_extra <- 0
  template <- terra::crop(r, terra::ext(30.01, 30.04, -1.04, -1.01))
  actual <- create_travel_surface(r, p, extent_file = template)
  expect_true(terra::compareGeom(terra::rast(actual), template))
  expect_equal(raster::values(actual), raster::values(reference_travel(template, p)))
  path <- tempfile(fileext = ".tif")
  terra::writeRaster(template, path)
  expect_equal(raster::values(create_travel_surface(r, p, path)), raster::values(actual))
})

test_that("combined outputs and transition files respect overwrite", {
  r <- friction_fixture()
  p <- point_fixture(r)
  dir <- tempfile(); dir.create(dir)
  actual <- create_travel_surface(r, p, output_dir = dir, save_transition_matrix = TRUE)
  expect_error(create_travel_surface(r, p, output_dir = dir), "exists")
  expect_equal(raster::values(create_travel_surface(r, p, output_dir = dir, check_existing = TRUE)),
               raster::values(actual))
  reused <- create_travel_surface(r, p, output_dir = dir, overwrite = TRUE,
                                  transition_matrix_exists_flag = TRUE)
  expect_equal(raster::values(reused), raster::values(actual))
  expect_error(create_travel_surface(r, p, output_dir = dir, overwrite = FALSE,
                                    save_transition_matrix = TRUE), "exists")
  r2 <- terra::disagg(r, 2)
  expect_error(create_travel_surface(r2, p, output_dir = dir, overwrite = TRUE,
                                    transition_matrix_exists_flag = TRUE), "grid")
})

test_that("serial and parallel output agree and never remove unrelated TIFFs", {
  r <- friction_fixture(); p <- point_fixture(r)
  serial <- tempfile(); dir.create(serial)
  parallel_dir <- tempfile(); dir.create(parallel_dir)
  run <- function(dir, parallel = FALSE, ...) create_travel_surface(
    r, p, individual_surfaces = TRUE, id_col = "id", output_dir = dir,
    parallel = parallel, cores = 2, ...)
  run(serial)
  run(parallel_dir, TRUE)
  for (id in p$id) {
    a <- terra::rast(file.path(serial, paste0(id, ".tif")))
    b <- terra::rast(file.path(parallel_dir, paste0(id, ".tif")))
    expect_equal(terra::values(a), terra::values(b), tolerance = 1e-12)
    expect_true(terra::compareGeom(a, r))
    expect_true(terra::compareGeom(b, r))
    expect_equal(terra::values(a)[, 1], raster::values(reference_travel(r, p[p$id == id, ])))
  }
  sentinel <- file.path(parallel_dir, "unrelated.tif")
  writeLines("keep", sentinel)
  expect_error(run(serial), "exists")
  expect_error(run(parallel_dir, TRUE), "exists")
  before <- tools::md5sum(file.path(parallel_dir, "a.tif"))
  run(parallel_dir, TRUE, check_existing = TRUE)
  expect_equal(tools::md5sum(file.path(parallel_dir, "a.tif")), before)
  unlink(file.path(parallel_dir, "b.tif"))
  run(parallel_dir, TRUE, check_existing = TRUE, overwrite = TRUE)
  expect_equal(tools::md5sum(file.path(parallel_dir, "a.tif")), before)
  expect_true(file.exists(file.path(parallel_dir, "b.tif")))
  run(parallel_dir, TRUE, overwrite = TRUE)
  expect_equal(readLines(sentinel), "keep")
  expect_equal(foreach::getDoParWorkers(), 1)
  p$id <- c("../escape", "b")
  expect_error(run(serial), "identifiers")
})


test_that("failed parallel writes stop workers and reset the backend", {
  r <- friction_fixture(); p <- point_fixture(r)
  dir <- tempfile(); dir.create(dir)
  p$id[1] <- paste(rep("a", 300), collapse = "") # exceeds filesystem filename limits
  expect_error(suppressWarnings(create_travel_surface(
    r, p, id_col = "id", individual_surfaces = TRUE, output_dir = dir,
    parallel = TRUE, cores = 2, overwrite = TRUE)), "failed|cannot|Cannot|writ")
  expect_equal(foreach::getDoParWorkers(), 1)
})


test_that("overwrite never replaces directories at output paths", {
  r <- friction_fixture(); p <- point_fixture(r)
  dir <- tempfile(); dir.create(dir)
  target <- file.path(dir, "HF_accessibility.tif")
  dir.create(target)
  expect_error(create_travel_surface(r, p, output_dir = dir, overwrite = TRUE), "directories")
  expect_true(dir.exists(target))
})
