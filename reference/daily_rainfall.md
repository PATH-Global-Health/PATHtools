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
  daily_method = "rnl",
  access = c("download", "remote"),
  cache_dir = file.path(tools::R_user_dir("PATHtools", "cache"), "chirps"),
  timeout = 120,
  retries = 3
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

- access:

  File access mode: "download" (default) downloads and caches complete
  native files before terra reads them; "remote" streams through GDAL
  /vsicurl/ without using the cache.

- cache_dir:

  Persistent CHIRPS cache directory, defaulting to a chirps subdirectory
  of tools::R_user_dir("PATHtools", "cache").

- timeout:

  Positive per-attempt HTTP timeout in seconds (default 120). Connection
  establishment is limited to the smaller of 10 seconds and timeout.

- retries:

  Number of additional download attempts (0 to 10; default 3). Transient
  HTTP/transport errors, incomplete files and unreadable rasters use
  exponential backoff with jitter. Permanent HTTP errors fail
  immediately.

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

Download mode reuses fully readable cached files without contacting the
server. Cache paths distinguish version, interval, region and daily
method where applicable. HTTP status and Content-Length (when supplied)
are checked, then every raster block is read before atomic cache
finalization. Interrupted files are never treated as completed entries.
Rerunning resumes at the file level; partial files are restarted, not
resumed with byte-range requests. Retry-After seconds and HTTP dates are
respected. If the server asks for a delay longer than timeout, the call
fails with an instruction to retry later. Download timeouts and retries
do not control GDAL in remote mode.

Named summaries use exact polygon coverage. Population weighting
supports mean, sum, variance, stdev and frac. Fraction/categorical or
multiple summaries receive date-and-summary column names; long output
adds a summary column.
