# Legacy objects are opt-in; normal computations never load raster/sp/gdistance.
.spatial_output_class <- function(output_class) {
  output_class <- match.arg(output_class, c("terra", "raster"))
  if (output_class == "raster" && !requireNamespace("raster", quietly = TRUE)) {
    stop('Install raster to use output_class = "raster"; otherwise use "terra".')
  }
  output_class
}

.spatial_output <- function(x, output_class) {
  if (output_class == "terra") x else raster::raster(x)
}
