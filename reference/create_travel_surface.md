# Create travel time surface(s)

Create travel time surface(s)

## Usage

``` r
create_travel_surface(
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
  cores = floor(parallel::detectCores()/2),
  check_existing = FALSE,
  overwrite = FALSE,
  output_class = "terra"
)
```

## Arguments

- friction_surface:

  Single-layer SpatRaster, RasterLayer, or raster file. Costs must be
  positive time per meter (MAP friction is minutes per meter). NA cells
  are barriers. Projected inputs are resampled to WGS84 using bilinear
  interpolation; WGS84 grids retain their alignment and values.

- points:

  Data frame or CSV file with coordinates in WGS84 longitude/latitude.

- extent_file:

  Raster, sf/Spatial polygon, or vector/raster file defining the crop
  extent. NA (default) uses the full friction surface.

- id_col:

  Column containing unique identifiers for individual surfaces.

- x_col:

  Column containing longitude (exact name).

- y_col:

  Column containing latitude (exact name).

- clip_flag:

  Use the exact polygon bounding box if TRUE. Otherwise expand x bounds
  by 0.5 percent and y bounds by 1 percent of their absolute values,
  preserving the historical padding. Cropping does not mask to the
  polygon.

- transition_matrix_exists_flag:

  Read HF.T.GC.rds from output_dir. Its grid must match the cropped
  friction. Only reuse with unchanged friction values.

- save_transition_matrix:

  Save HF.T.rds and HF.T.GC.rds in output_dir.

- individual_surfaces:

  Write one TIFF per point instead of a combined raster.

- output_dir:

  Output directory; NA returns a combined surface in memory. Required
  for individual surfaces or transition matrix files.

- parallel:

  Use parallel workers for individual surfaces?

- cores:

  Number of parallel workers.

- check_existing:

  Skip existing individual TIFFs (takes precedence over overwrite).
  Existing combined output is read and returned when TRUE.

- overwrite:

  Allow replacement of this call's output files only.

- output_class:

  "terra" (default) or "raster" for optional RasterLayer compatibility.

## Value

A SpatRaster (or explicitly requested RasterLayer) for a combined
surface, or invisibly NULL for individual surfaces written to disk.
Travel times use the time unit of the friction input (minutes for MAP).
Unreachable cells are Inf; source cells are zero.

## Details

Uses terra neighbors and geodesic distances with an igraph shortest-path
graph, reproducing gdistance's eight-neighbor reciprocal-mean
conductance and geographic correction, including the source-cell
friction contribution. New caches contain portable igraph graphs and
numeric grid metadata; old TransitionLayer caches require optional
gdistance to import. RasterLayer outputs require optional raster. Cached
friction values must be unchanged.
