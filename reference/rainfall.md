# Daily or monthly CHIRPS rainfall

Read native daily or monthly CHIRPS surfaces, optionally crop them to
polygons, and return rasters or exact polygon summaries.

## Usage

``` r
rainfall(
  dates,
  shapefile = NULL,
  interval = c("daily", "monthly"),
  output_raster = FALSE,
  fun = "sum",
  long = FALSE,
  verbose = TRUE,
  pop_weight = FALSE,
  population_raster = NULL,
  version = "3",
  daily_method = "rnl",
  region = c("global", "africa"),
  access = c("download", "remote"),
  cache_dir = file.path(tools::R_user_dir("PATHtools", "cache"), "chirps"),
  timeout = 120,
  retries = 3
)
```

## Arguments

- dates:

  Start and end dates in "YYYY-MM-DD" format. Monthly requests must
  start on the first day and end on the last day of a calendar month.

- shapefile:

  An sf polygon object. May be NULL with output_raster = TRUE to return
  the entire selected product domain.

- interval:

  Either "daily" (default) or "monthly".

- output_raster:

  TRUE/FALSE Should output be cropped rasters? Default is FALSE.

- fun:

  Polygon summary, default "sum". This sums cell values, weighted by
  polygon coverage, within each layer. Use "mean" for average rainfall
  depth across a polygon. It does not aggregate across dates.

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

- region:

  Either "global" (default) or "africa". The Africa domain is available
  for monthly requests only.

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

A tibble with one summary per polygon and date (or month), or a
SpatRaster when output_raster = TRUE. Wide columns are named
chirps_YYYY-MM-DD; long output contains date and rainfall columns.

## Details

Monthly requests read UCSB's native final 0.05-degree monthly surfaces,
in mm/month, without downloading or aggregating daily rasters. Daily
values are in mm/day. Version 3 is the default; version 2 remains
available. The daily_method argument applies only to daily requests; it
does not select a different monthly product. Monthly output dates label
the first day of each month, and each layer contains that entire month's
precipitation.

Unlike rainfall(), daily_rainfall() retains its historical fun = "mean"
default. All other extraction and population-weighting options are
shared. A population-weighted sum multiplies rainfall by population
counts and is not an average rainfall depth. NoData values (-9999) are
excluded.

Latest final months may not yet be published. Missing files produce an
error; months are never silently skipped or substituted with another
version. See <https://www.chc.ucsb.edu/data/chirps3>.

The default access = "download" uses a persistent file cache. Each
native raster is downloaded with bounded HTTP timeouts and retries,
checked for completeness and readability, and atomically finalized
before use. Cached files are validated and reused without HTTP requests.
Interrupted files are restarted on the next call; completed months are
retained. Cache keys separate product versions, intervals, regions and
relevant daily methods. Version 2's compressed Africa TIFFs remain
compressed in the cache and are read locally. Use access = "remote" for
the previous GDAL /vsicurl/ behavior; timeout and retries apply only to
downloads. See
[`daily_rainfall()`](https://path-global-health.github.io/PATHtools/reference/daily_rainfall.md)
for retry details.

## Examples

``` r
if (FALSE) { # \dontrun{
monthly <- rainfall(c("2022-01-01", "2024-12-31"), shp,
                    interval = "monthly", region = "africa", fun = "mean")
africa <- rainfall(c("2022-01-01", "2022-01-31"), interval = "monthly",
                   region = "africa", output_raster = TRUE,
                   cache_dir = "~/rainfall-cache")
terra::writeRaster(africa, "africa-2022-01.tif", overwrite = FALSE)
} # }
```
