# Areal rainfall data

Areal rainfall data

## Usage

``` r
daily_rainfall(
  dates,
  shapefile,
  output_raster = FALSE,
  fun = "mean",
  long = FALSE,
  verbose = TRUE,
  pop_weight = FALSE,
  population_raster = NULL
)
```

## Arguments

- dates:

  A character vector containing the start and end date in "YYYY-MM-DD"
  format.

- shapefile:

  A sf object containing the areal aggregation polygons.

- output_raster:

  TRUE/FALSE Should output be cropped rasters? Default is FALSE.

- fun:

  A character string containing the aggregation function, default is
  "mean".

- long:

  TRUE/FALSE Should the output be in "long" format? Default is FALSE.

- verbose:

  TRUE/FALSE Print progress messages?

- pop_weight:

  TRUE/FALSE: weight by population? Default is FALSE.

- population_raster:

  Optional population-count SpatRaster, compatible RasterLayer, or
  raster file. Used only with pop_weight = TRUE. When NULL, download the
  public WorldPop 2020 1 km mosaic once (about 870 MB) and cache it in
  tools::R_user_dir("PATHtools", "cache"). An explicit raster avoids
  that download and lets callers select the population product/year.

## Value

A tibble containing extracted values along with any columns from
'shapefile'. If output_raster is TRUE then a SpatRaster object is
returned.

## Details

Named summaries use exact polygon coverage. Population weighting
supports mean, sum, variance, stdev and frac. Fraction/categorical or
multiple summaries receive date-and-summary column names; long output
adds a summary column.
