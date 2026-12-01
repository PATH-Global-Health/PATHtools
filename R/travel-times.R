#' Download friction surface from Malaria Atlas Project
#'
#' @param shp Area of interest: an sf or legacy Spatial polygon object, or a
#'   country name passed to malariaAtlas. Transformed to WGS84 before download.
#' @param extent Numeric 2 by 2 matrix: x and y rows, minimum and maximum columns,
#'   in WGS84 longitude/latitude. Use either shp or extent.
#' @param transport_type Either "walking" (default) or "motorized".
#' @param export TRUE/FALSE: save the output raster?
#' @param output_dir Output file path (not a directory), when export is TRUE.
#' @param output_class "terra" (default) or "raster" for optional RasterLayer compatibility.
#' @return A SpatRaster, or RasterLayer when explicitly requested. Requires the
#'   optional malariaAtlas package (>= 1.6.0). Downloads the nominal 2019 surface.
#' @export
get_friction_surface <- function(shp = NULL, extent = NULL,
                                 transport_type = "walking", export = FALSE,
                                 output_dir = ".", output_class = "terra") {
  output_class <- .spatial_output_class(output_class)
  if (length(transport_type) != 1L ||
      !transport_type %in% c("walking", "motorized")) {
    stop('transport_type must be either "walking" or "motorized".')
  }
  if (!is.null(shp) && !is.null(extent)) stop("Use either shp or extent.")
  if (!is.null(extent) && (!is.matrix(extent) ||
      !identical(dim(extent), c(2L, 2L)) || !is.numeric(extent) ||
      any(!is.finite(extent)) || any(extent[, 1] >= extent[, 2]))) {
    stop("extent must be a numeric 2 by 2 matrix of WGS84 bounds.")
  }
  if (!requireNamespace("malariaAtlas", quietly = TRUE) ||
      utils::packageVersion("malariaAtlas") < "1.6.0") {
    stop("Install malariaAtlas (>= 1.6.0) to download friction surfaces.")
  }
  if (is.character(shp)) {
    shp <- malariaAtlas::getShp(country = shp, admin_level = "admin0")
  }
  if (!is.null(shp)) shp <- sf::st_transform(sf::st_as_sf(shp), 4326)
  dataset <- if (transport_type == "walking") {
    "Explorer__2020_walking_only_friction_surface"
  } else {
    "Explorer__2020_motorized_friction_surface"
  }
  friction <- malariaAtlas::getRaster(
    dataset_id = dataset, shp = shp, extent = extent
  )
  if (!inherits(friction, "SpatRaster")) friction <- terra::rast(friction)
  if (export) terra::writeRaster(friction, output_dir, overwrite = FALSE)
  .spatial_output(friction, output_class)
}

#' Create travel time surface(s)
#'
#' @param friction_surface Single-layer SpatRaster, RasterLayer, or raster file.
#'   Costs must be positive time per meter (MAP friction is minutes per meter).
#'   NA cells are barriers. Projected inputs are resampled to WGS84 using bilinear
#'   interpolation; WGS84 grids retain their alignment and values.
#' @param points Data frame or CSV file with coordinates in WGS84 longitude/latitude.
#' @param extent_file Raster, sf/Spatial polygon, or vector/raster file defining
#'   the crop extent. NA (default) uses the full friction surface.
#' @param id_col Column containing unique identifiers for individual surfaces.
#' @param x_col Column containing longitude (exact name).
#' @param y_col Column containing latitude (exact name).
#' @param output_dir Output directory; NA returns a combined surface in memory.
#'   Required for individual surfaces or transition matrix files.
#' @param clip_flag Use the exact polygon bounding box if TRUE. Otherwise expand
#'   x bounds by 0.5 percent and y bounds by 1 percent of their absolute values,
#'   preserving the historical padding. Cropping does not mask to the polygon.
#' @param transition_matrix_exists_flag Read HF.T.GC.rds from output_dir. Its grid
#'   must match the cropped friction. Only reuse with unchanged friction values.
#' @param save_transition_matrix Save HF.T.rds and HF.T.GC.rds in output_dir.
#' @param individual_surfaces Write one TIFF per point instead of a combined raster.
#' @param parallel Use parallel workers for individual surfaces?
#' @param cores Number of parallel workers.
#' @param check_existing Skip existing individual TIFFs (takes precedence over
#'   overwrite). Existing combined output is read and returned when TRUE.
#' @param overwrite Allow replacement of this call's output files only.
#' @param output_class "terra" (default) or "raster" for optional RasterLayer compatibility.
#' @return A SpatRaster (or explicitly requested RasterLayer) for a combined surface, or invisibly NULL for individual
#'   surfaces written to disk. Travel times use the time unit of the friction
#'   input (minutes for MAP). Unreachable cells are Inf; source cells are zero.
#' @details Uses terra neighbors and geodesic distances with an igraph shortest-path
#'   graph, reproducing gdistance's eight-neighbor reciprocal-mean conductance and
#'   geographic correction, including the source-cell friction contribution.
#'   New caches contain portable igraph graphs and numeric grid metadata; old
#'   TransitionLayer caches require optional gdistance to import. RasterLayer
#'   outputs require optional raster. Cached friction values must be unchanged.
#' @importFrom foreach %dopar%
#' @export
create_travel_surface <- function(
  friction_surface,
  points,
  extent_file = NA,
  id_col = NA,
  x_col = "x",
  y_col = "y",
  clip_flag = FALSE,
  transition_matrix_exists_flag = FALSE,
  save_transition_matrix = FALSE,
  individual_surfaces = FALSE,
  output_dir = NA,
  parallel = TRUE,
  cores = floor(parallel::detectCores() / 2),
  check_existing = FALSE,
  overwrite = FALSE,
  output_class = "terra"
) {
  output_class <- .spatial_output_class(output_class)
  friction <- if (inherits(friction_surface, "SpatRaster")) friction_surface else terra::rast(friction_surface)
  if (terra::nlyr(friction) != 1L) stop("friction_surface must have one layer.")
  if (!nzchar(terra::crs(friction))) stop("friction_surface must have a CRS.")
  if (!isTRUE(sf::st_crs(terra::crs(friction)) == sf::st_crs(4326))) {
    friction <- terra::project(friction, "EPSG:4326", method = "bilinear")
  }

  if (!(length(extent_file) == 1L && is.atomic(extent_file) && is.na(extent_file))) {
    if (is.character(extent_file)) {
      if (!file.exists(extent_file)) stop("extent_file does not exist.")
      # GDAL identifies formats; do not infer them from substrings in the path.
      vector <- tryCatch(sf::st_read(extent_file, quiet = TRUE),
                         error = function(e) NULL)
      extent_file <- if (is.null(vector)) terra::rast(extent_file) else vector
    }
    if (inherits(extent_file, c("sf", "sfc", "Spatial"))) {
      poly <- sf::st_transform(sf::st_as_sf(extent_file), 4326)
      bounds <- sf::st_bbox(poly)
      if (!clip_flag) {
        bounds <- bounds + c(-1, -1, 1, 1) * abs(bounds) * c(.005, .01, .005, .01)
      }
      crop_extent <- terra::ext(unname(bounds[c(1, 3, 2, 4)]))
    } else {
      template <- if (inherits(extent_file, "SpatRaster")) extent_file else terra::rast(extent_file)
      if (!nzchar(terra::crs(template))) stop("extent_file must have a CRS.")
      if (!isTRUE(sf::st_crs(terra::crs(template)) == sf::st_crs(4326))) {
        template <- terra::project(template, "EPSG:4326")
      }
      crop_extent <- terra::ext(template)
    }
    friction <- terra::crop(friction, crop_extent, snap = "near")
  }
  costs <- terra::values(friction, mat = FALSE)
  if (!any(is.finite(costs)) || any(!is.na(costs) & (!is.finite(costs) | costs <= 0))) {
    stop("Friction must contain positive finite costs or NA barriers.")
  }
  if (is.character(points)) points <- utils::read.csv(points)
  points <- as.data.frame(points)
  if (!all(c(x_col, y_col) %in% names(points)) || !nrow(points)) {
    stop("points must contain rows and the named coordinate columns.")
  }
  xy <- as.matrix(points[, c(x_col, y_col), drop = FALSE])
  if (!is.numeric(xy) || any(!is.finite(xy))) stop("Coordinates must be finite numbers.")
  cells <- terra::cellFromXY(friction, xy)
  if (anyNA(cells) || anyNA(costs[cells])) stop("Points must lie on non-NA friction cells.")
  rm(costs)
  write_output <- length(output_dir) == 1L && !is.na(output_dir)
  if ((individual_surfaces || save_transition_matrix || transition_matrix_exists_flag) &&
      !write_output) stop("output_dir is required for files.")
  if (write_output && !dir.exists(output_dir)) stop("output_dir must be an existing directory.")

  if (individual_surfaces) {
    if (length(id_col) != 1L || is.na(id_col) || !id_col %in% names(points)) {
      stop("id_col must name the identifier column.")
    }
    ids <- as.character(points[[id_col]])
    if (anyNA(ids) || any(!nzchar(ids)) || anyDuplicated(ids) ||
        any(grepl("[/\\\\]", ids)) || any(ids %in% c(".", ".."))) {
      stop("points must have unique, nonempty identifiers without path separators.")
    }
    filenames <- file.path(output_dir, paste0(ids, ".tif"))
  } else {
    filenames <- if (write_output) file.path(output_dir, "HF_accessibility.tif") else character()
  }
  if (any(dir.exists(filenames))) stop("Output paths must be files, not directories.")
  existing <- file.exists(filenames)
  if (check_existing && !individual_surfaces && any(existing)) {
    return(.spatial_output(terra::rast(filenames), output_class))
  }
  if (!overwrite && !check_existing && any(existing)) stop("Output exists; set overwrite = TRUE.")
  indices <- if (individual_surfaces) which(!(check_existing & existing)) else seq_len(nrow(points))
  if (!length(indices)) return(invisible(NULL))
  cache_files <- file.path(output_dir, c("HF.T.rds", "HF.T.GC.rds"))
  if (save_transition_matrix && !transition_matrix_exists_flag &&
      !overwrite && any(file.exists(cache_files))) stop("Transition files exist; set overwrite = TRUE.")
  if (transition_matrix_exists_flag) {
    graph <- .read_travel_graph(cache_files[2], friction)
  } else {
    graph <- .travel_graph(friction, if (save_transition_matrix) cache_files[1] else NULL)
    if (save_transition_matrix) saveRDS(graph, cache_files[2])
  }
  if (!individual_surfaces) {
    result <- .travel_raster(graph, cells)
    if (write_output) terra::writeRaster(result, filenames, overwrite = overwrite,
                                        datatype = "FLT8S")
    return(.spatial_output(result, output_class))
  }
  if (parallel) {
    if (length(cores) != 1L || !is.finite(cores) || cores < 1 || cores != as.integer(cores)) {
      stop("cores must be a positive integer.")
    }
    cl <- snow::makeSOCKcluster(cores)
    on.exit({snow::stopCluster(cl); foreach::registerDoSEQ()}, add = TRUE)
    doSNOW::registerDoSNOW(cl)
    travel_raster <- .travel_raster
    foreach::foreach(i = indices, .packages = c("PATHtools", "terra", "igraph")) %dopar% {
      result <- travel_raster(graph, cells[i])
      terra::writeRaster(result, filenames[i], overwrite = overwrite,
                         datatype = "FLT8S")
      NULL
    }
  } else {
    for (i in indices) {
      result <- .travel_raster(graph, cells[i])
      terra::writeRaster(result, filenames[i], overwrite = overwrite,
                         datatype = "FLT8S")
    }
  }
  invisible(NULL)
}
