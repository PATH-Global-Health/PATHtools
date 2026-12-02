# Changelog

## PATHtools 0.1.0

- [`rainfall()`](https://path-global-health.github.io/PATHtools/reference/rainfall.md)
  and
  [`daily_rainfall()`](https://path-global-health.github.io/PATHtools/reference/daily_rainfall.md)
  now download native CHIRPS files into a persistent cache by default.
  Set `access = "remote"` for GDAL streaming or choose `cache_dir`,
  `timeout`, and `retries`. All previous argument positions and
  extraction behavior are preserved. Complete cached files are reused;
  interrupted transfers restart safely. Downloads check HTTP status,
  available Content-Length, and full raster readability before atomic
  finalization, with bounded retries/backoff and Retry-After support. No
  dependencies are added.

- Add
  [`rainfall()`](https://path-global-health.github.io/PATHtools/reference/rainfall.md)
  for daily and native monthly CHIRPS surfaces, including the Africa
  monthly subset. The new function defaults to polygon `fun = "sum"`;
  [`daily_rainfall()`](https://path-global-health.github.io/PATHtools/reference/daily_rainfall.md)
  preserves its signature and historical mean default. Monthly queries
  require complete months and label outputs by month start. Both
  versions 3 and 2, raster output, population weighting and wide/long
  summaries are supported without additional dependencies.

- Transform rainfall cropping polygons to each raster’s CRS and honor
  `verbose`.

- [`daily_rainfall()`](https://path-global-health.github.io/PATHtools/reference/daily_rainfall.md)
  now defaults to final CHIRPS v3 with ERA5-based daily disaggregation
  (`daily_method = "rnl"`). Use `daily_method = "sat"` for IMERG-based
  disaggregation, or `version = "2"` to retain CHIRPS v2. Existing
  positional arguments and output names are preserved. Version 3 changes
  rainfall estimates, so select a consistent version for each analysis.

- CHIRPS v2 requests use UCSB’s current `/products/CHIRPS/v2.0/` server
  path.

- Retain the native spatial summaries and explicit population-raster
  support merged in PR
  [\#33](https://github.com/PATH-Global-Health/PATHtools/issues/33). The
  CHIRPS options follow all existing arguments.
