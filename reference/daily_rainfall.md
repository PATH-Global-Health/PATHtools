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
  population_raster = NULL,
  version = "3",
  daily_method = "rnl"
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

- version:

  CHIRPS version, either "3" (default) or "2".

- daily_method:

  Daily disaggregation method for version 3: "rnl" (default, ERA5-based,
  available from 1981) or "sat" (IMERG-based, available from 1998).
  Ignored for version 2.

## Value

A tibble containing extracted values along with any columns from
'shapefile'. If output_raster is TRUE then a SpatRaster object is
returned.

## Details

Uses final daily CHIRPS precipitation at 0.05-degree resolution, in
mm/day. Version 3 daily values distribute pentadal rainfall totals among
days using ERA5 (rnl) or IMERG (sat). These methods can produce
different daily timing. Version 3 also changes the underlying rainfall
estimates; use `version = "2"` to reproduce analyses based on version 2.
Do not mix versions in a time series. See
<https://www.chc.ucsb.edu/data/chirps3> for product details.

Named summaries use exact polygon coverage. Population weighting
supports mean, sum, variance, stdev and frac. Fraction/categorical or
multiple summaries receive date-and-summary column names; long output
adds a summary column.
