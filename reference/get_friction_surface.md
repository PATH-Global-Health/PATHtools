# Download friction surface from Malaria Atlas Project

Download friction surface from Malaria Atlas Project

## Usage

``` r
get_friction_surface(
  shp = NULL,
  extent = NULL,
  transport_type = "walking",
  export = FALSE,
  output_dir = ".",
  output_class = "terra"
)
```

## Arguments

- shp:

  Area of interest: an sf or legacy Spatial polygon object, or a country
  name passed to malariaAtlas. Transformed to WGS84 before download.

- extent:

  Numeric 2 by 2 matrix: x and y rows, minimum and maximum columns, in
  WGS84 longitude/latitude. Use either shp or extent.

- transport_type:

  Either "walking" (default) or "motorized".

- export:

  TRUE/FALSE: save the output raster?

- output_dir:

  Output file path (not a directory), when export is TRUE.

- output_class:

  "terra" (default) or "raster" for optional RasterLayer compatibility.

## Value

A SpatRaster, or RasterLayer when explicitly requested. Requires the
optional malariaAtlas package (\>= 1.6.0). Downloads the nominal 2019
surface.
