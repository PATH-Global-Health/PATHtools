# PATHtools

The goal of `PATHtools` is to provide a common set of miscellanous R
functions and assets that could be used by any R-based analytical work.
This will allow us to share common resources, which will prevent
duplicate coding and version-control issues.

This is a **public repository**, which means that there will never be
private or protected data and/or code contained within this package.

## Installation

The `PATHtools` package is hosted on Github and constantly under
development. You can install the package like so:

``` r

install.packages("devtools")
devtools::install_github("PATH-Global-Health/PATHtools")
```

## Examples

\`\`\`{r} library(PATHtools)

# Shapefiles ——————–

# Check for available shapefiles

available_shapefile(country = “Senegal”) available_shapefile(admin_level
= 2)

# Load shapefile

shp \<- load_shapefile(country = “Nigeria”, admin_level = 1) plot(shp)

# Save GeoJSON file locally

load_shapefile(country = “Nigeria”, admin_level = 1, download = TRUE)


    ### Daily and monthly rainfall

    `rainfall()` reads native CHIRPS daily or monthly surfaces. Monthly requests
    read the existing monthly product directly, without downloading daily data.
    Use `region = "africa"` for the Africa monthly subset or leave the default
    `region = "global"`. Both use a 0.05-degree grid (approximately 5 km).

    ``` r
    # One polygon summary per month; dates must cover complete calendar months.
    monthly <- rainfall(c("2022-01-01", "2024-12-31"), shp,
                        interval = "monthly", region = "africa")

    # Average monthly rainfall depth across each polygon, in mm/month.
    monthly_mean <- rainfall(c("2022-01-01", "2024-12-31"), shp,
                             interval = "monthly", region = "africa",
                             fun = "mean", long = TRUE)

    # Read a complete Africa monthly surface and save it locally.
    africa <- rainfall(c("2022-01-01", "2022-01-31"), interval = "monthly",
                       region = "africa", output_raster = TRUE)
    terra::writeRaster(africa, "africa-2022-01.tif", overwrite = FALSE)

The new
[`rainfall()`](https://path-global-health.github.io/PATHtools/reference/rainfall.md)
function defaults to `fun = "sum"`: an exact-coverage-weighted sum of
cell values **within each polygon**, independently for each day or
month. Use `fun = "mean"` for average rainfall depth over a polygon.
Monthly layers already contain monthly totals in mm/month; `fun` never
sums across dates. Population weighting, multiple summaries, wide/long
tables and raster outputs use the same extraction code for both
intervals. Monthly dates label the first day of each month. NoData
(`-9999`) is excluded.

Monthly requests support `version = "3"` (default) and explicit
`version = "2"`; `daily_method` does not affect monthly data.
Missing/unpublished months cause an error rather than silently omitting
months or switching products. Native monthly v3 TIFFs are listed at
UCSB’s [Africa monthly
endpoint](https://data.chc.ucsb.edu/products/CHIRPS/v3.0/monthly/africa/tifs/).

[`daily_rainfall()`](https://path-global-health.github.io/PATHtools/reference/daily_rainfall.md)
remains compatible with existing calls, including its historical
`fun = "mean"` default. New daily calls can also use
`rainfall(dates, shp, interval = "daily")`, whose default summary is
`sum`.

[`daily_rainfall()`](https://path-global-health.github.io/PATHtools/reference/daily_rainfall.md)
defaults to final CHIRPS v3 at 0.05-degree resolution. The default `rnl`
product uses ERA5 to distribute pentadal totals among days; `sat` uses
IMERG. Both support 2022–2024; `rnl` starts in 1981 and `sat` in 1998.
Values are daily precipitation totals in millimeters.

``` r

dates <- c("2022-01-01", "2022-01-31")
rain <- daily_rainfall(dates, shp)                       # CHIRPS v3 rnl
rain_sat <- daily_rainfall(dates, shp, daily_method = "sat")
rain_v2 <- daily_rainfall(dates, shp, version = "2")     # CHIRPS v2
```

Cropping, polygon summaries, population weighting, long-format tables,
and `output_raster = TRUE` remain available. Version 3 changes the
underlying rainfall estimates, so use one version consistently
throughout an analysis. The v3 daily TIFFs are not cloud-optimized and
may require more remote reading than v2 COGs. See the [CHIRPS v3
documentation](https://www.chc.ucsb.edu/data/chirps3) and [daily product
notes](https://data.chc.ucsb.edu/products/CHIRPS/v3.0/daily/readme.txt).

## Contributing

### Requesting features

You can suggest new ideas or requests for features by [opening an issue
on Github](https://github.com/PATH-Global-Health/PATHtools/issues).
Please provide as much description and examples as possible, and link to
external sources (if possible). We will use Issue to discuss developing
new features, and document progress.

### Providing new functions

Before starting a new contribution, please check the existing issues and
open a new issue if needed. You can add new code to the package by
creating a new fork and submitting a pull request (PR). Please reference
the issue your PR is addressing, and run `devtools::check()` before
submission.
