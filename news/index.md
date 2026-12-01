# Changelog

## PATHtools 0.1.0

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
