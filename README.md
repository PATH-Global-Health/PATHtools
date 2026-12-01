# PATHtools

<!-- badges: start -->

<!-- badges: end -->

The goal of `PATHtools` is to provide a common set of miscellanous R functions and assets that could be used by any R-based analytical work. This will allow us to share common resources, which will prevent duplicate coding and version-control issues.

This is a **public repository**, which means that there will never be private or protected data and/or code contained within this package.

## Installation

The `PATHtools` package is hosted on Github and constantly under development. You can install the package like so:

``` r
install.packages("devtools")
devtools::install_github("PATH-Global-Health/PATHtools")
```

## Examples

```{r}
library(PATHtools)

# Shapefiles --------------------
# Check for available shapefiles
available_shapefile(country = "Senegal")
available_shapefile(admin_level = 2)

# Load shapefile
shp <- load_shapefile(country = "Nigeria", admin_level = 1)
plot(shp)

# Save GeoJSON file locally
load_shapefile(country = "Nigeria", admin_level = 1, download = TRUE)
```

### Daily rainfall

`daily_rainfall()` defaults to final CHIRPS v3 at 0.05-degree resolution.
The default `rnl` product uses ERA5 to distribute pentadal totals among days;
`sat` uses IMERG. Both support 2022–2024; `rnl` starts in 1981 and `sat` in 1998.
Values are daily precipitation totals in millimeters.

``` r
dates <- c("2022-01-01", "2022-01-31")
rain <- daily_rainfall(dates, shp)                       # CHIRPS v3 rnl
rain_sat <- daily_rainfall(dates, shp, daily_method = "sat")
rain_v2 <- daily_rainfall(dates, shp, version = "2")     # CHIRPS v2
```

Cropping, polygon summaries, population weighting, long-format tables, and
`output_raster = TRUE` remain available. Version 3 changes the underlying rainfall
estimates, so use one version consistently throughout an analysis. The v3 daily
TIFFs are not cloud-optimized and may require more remote reading than v2 COGs.
See the [CHIRPS v3 documentation](https://www.chc.ucsb.edu/data/chirps3) and
[daily product notes](https://data.chc.ucsb.edu/products/CHIRPS/v3.0/daily/readme.txt).

## Contributing

### Requesting features

You can suggest new ideas or requests for features by [opening an issue on Github](https://github.com/PATH-Global-Health/PATHtools/issues). Please provide as much description and examples as possible, and link to external sources (if possible). We will use Issue to discuss developing new features, and document progress.

### Providing new functions

Before starting a new contribution, please check the existing issues and open a new issue if needed. You can add new code to the package by creating a new fork and submitting a pull request (PR). Please reference the issue your PR is addressing, and run `devtools::check()` before submission.
