# Adjust population raster to match values from shapefile

Adjust population raster to match values from shapefile

## Usage

``` r
adjust_pop_by_shp(input_raster, ref_shp, col_name, output_class = "terra")
```

## Arguments

- input_raster:

  A single-layer SpatRaster or RasterLayer of nonnegative population
  counts. NA cells remain NA.

- ref_shp:

  An sf polygon object. Transformed to the raster CRS.

- col_name:

  Name of the numeric target population column; finite, nonnegative
  values are required.

- output_class:

  Either "terra" (default) or "raster" (RasterLayer compatibility).

## Value

A SpatRaster or RasterLayer on the unchanged input grid. Cells outside
the reference polygons are NA. Zero population can only be scaled to
zero.

## Details

Uses exact areal sums and center-cell rasterization of scaling ratios.
Polygons must not overlap. If boundaries sharing raster cells prevent
the adjusted exact sums from matching targets, an error requests a finer
grid or aligned boundaries rather than returning incorrect totals.
