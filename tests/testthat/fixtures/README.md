legacy-transition.rds is a synthetic 2x2 WGS84 grid (extent 0,.02,0,.02)
with constant friction 1. It was generated with R 4.6.0, raster 3.6-32,
gdistance 1.6.5, and:

  r <- terra::rast(nrows=2, ncols=2, xmin=0, xmax=.02, ymin=0, ymax=.02,
                   crs="EPSG:4326", vals=1)
  graph <- gdistance::geoCorrection(gdistance::transition(
    raster::raster(r), function(x) 1 / mean(x), 8))
  saveRDS(graph, "legacy-transition.rds")

This fixture deliberately retains the legacy graph's missing CRS and permits
checking its error message in a library where gdistance/raster/sp are absent.
