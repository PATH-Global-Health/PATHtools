# The old pin contains a machine-local RasterLayer path. Use the same public
# 2020 1 km product as a native raster, with one cached download (about 870 MB).
.worldpop_raster <- function() {
  directory <- tools::R_user_dir("PATHtools", "cache")
  filename <- file.path(directory, "ppp_2020_1km_Aggregated.tif")
  if (!file.exists(filename)) {
    dir.create(directory, recursive = TRUE, showWarnings = FALSE)
    temporary <- tempfile("worldpop-", tmpdir = directory, fileext = ".tif")
    on.exit(unlink(temporary), add = TRUE)
    timeout <- getOption("timeout")
    options(timeout = max(1800, timeout))
    on.exit(options(timeout = timeout), add = TRUE)
    message("Downloading WorldPop 2020 population raster (about 870 MB); subsequent calls use the local cache.")
    status <- utils::download.file(
      "https://data.worldpop.org/GIS/Population/Global_2000_2020/2020/0_Mosaicked/ppp_2020_1km_Aggregated.tif",
      temporary, mode = "wb", method = "libcurl"
    )
    if (status != 0L) stop("WorldPop download failed; the cache was not updated.")
    # Validate before publishing the cache; failed/partial downloads are removed.
    terra::rast(temporary)
    if (!file.rename(temporary, filename)) stop("Cannot save the WorldPop population cache.")
  }
  terra::rast(filename)
}
