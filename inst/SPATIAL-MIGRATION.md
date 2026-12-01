# Spatial dependency migration

## Dependency review (December 1, 2026)

The initial checkout was clean at `94f6dfd`. No repository AGENTS.md was present.
The migration is independent of CHIRPS PR #32; `R/rainfall.R` is unchanged.

| Package | Before | After | Support and reason |
| --- | --- | --- | --- |
| rgdal | Imports, readOGR | Removed | Retired, archived October 16, 2023. Replaced by sf::st_read. |
| sp | Imports, CRS/proj4string/spTransform/SpatialPolygons | Transitive only | Maintained, no further development. sf handles vector transformations and bounding boxes. Legacy Spatial inputs are accepted through st_as_sf. |
| raster | Imports, raster I/O/cropping/projection and output | Imports >= 3.6-26, compatibility only | Superseded by terra, still available. Required directly for gdistance's RasterLayer inputs/outputs and the public RasterLayer return option. |
| gdistance | Imports | Imports >= 1.6.4 | Current CRAN 1.6.5. Retained to preserve the least-cost algorithm, not replaced by a superficially similar terra distance function. |
| sf | Imports | Imports >= 1.0-0 | Supported vector API, GDAL/PROJ/GEOS integration. |
| terra | Imports | Imports >= 1.7-29 | Supported raster API; minimum matches the post-retirement raster stack. |
| exactextractr | Imports | Imports >= 0.8.2 | Current CRAN 0.10.1. Supports SpatRaster, but still imports raster. |
| malariaAtlas | Imports, obsolete surface API | Suggests >= 1.6.0 | Current CRAN 1.7.0 uses sf/terra and dataset_id. Optional because only get_friction_surface needs it. |
| fs | Imports, path construction | Removed | Base file.path suffices after migration. |

Hard spatial dependency routes after migration:

```
PATHtools -> sf -> s2, units, classInt, DBI, Rcpp (+ standard R libraries)
PATHtools -> terra -> Rcpp (+ standard R libraries)
PATHtools -> raster -> sp, terra, Rcpp
PATHtools -> gdistance -> raster, sp, terra, igraph, Matrix
PATHtools -> exactextractr -> raster, sf, Rcpp
PATHtools -(optional)-> malariaAtlas -> sf, terra, tidyterra, ows4R, future.apply, ...
```

Thus removing the direct sp import does NOT remove sp from installations.
Neither the hard closure nor the optional malariaAtlas hard closure requires
rgdal, rgeos, or maptools in the reviewed library. Other direct imports remain:
doSNOW, dplyr, foreach, ggplot2, glue, httr, lubridate, parallel, pins, purrr, scales, snow,
stringi, stringr, tibble, tidyr. Parallel travel output still uses foreach,
doSNOW and snow; these are not spatial class dependencies.

`spatial-dependency-map.csv` records every direct dependency and the full recursive
Depends/Imports/LinkingTo closure (including optional malariaAtlas's hard closure),
with versions and edges from the validation library. Standard R packages are
included. It is an audit snapshot, not a lockfile or an assertion that every
package version is the latest release. The tested versions include sf 1.1-3,
terra 1.9-50, raster 3.6-32, sp 2.2-1, gdistance 1.6.5, exactextractr 0.10.1,
and malariaAtlas 1.7.0. Current CRAN terra was 1.9-60 at review; the installed
validation version is explicitly older. sf/terra still need system GDAL, PROJ
and GEOS; no retired R wrapper is needed for these libraries.

Support sources:

- https://github.com/r-spatial/evolution (retirement and sp maintenance status)
- https://cran.r-project.org/package=raster (superseded by terra)
- https://cran.r-project.org/package=gdistance (raster/sp/terra dependency boundary)
- https://cran.r-project.org/package=malariaAtlas (supported API)
- https://cran.r-project.org/package=terra
- https://cran.r-project.org/package=sf
- https://cran.r-project.org/package=exactextractr

## Compatibility and fixes

All public argument names, order and defaults are preserved. Combined travel
surfaces and downloaded friction still return RasterLayer; individual surfaces
still write files. adjust_pop_by_shp defaults to SpatRaster and explicitly
supports RasterLayer inputs and output_class = "raster". The downloader now
requires an optional malariaAtlas installation >= 1.6.0; installation of PATHtools
alone no longer installs malariaAtlas. get_friction_surface uses the confirmed
Explorer__2020_walking_only_friction_surface and
Explorer__2020_motorized_friction_surface catalogue IDs, both nominal year 2019.
It transforms sf/Spatial input to WGS84 instead of converting sf to sp.

Travel inputs now also accept SpatRaster and sf polygons, GDAL-readable vector
formats (including GeoPackage), and an omitted extent uses the friction grid.
File types are identified by GDAL rather than substrings in filenames. All
point coordinates are WGS84 longitude/latitude. Projected friction and raster
extents are transformed with terra; projected friction uses bilinear resampling.
Numerical equivalence is asserted on unchanged WGS84 grids; projected resampling
is an explicit compatibility change and is tested against that documented grid.
The friction crop snaps to the original grid; polygon crops use bounding boxes,
not polygon masks. clip_flag = TRUE now works (previously referenced an undefined
extent_matrix). Historical bounding-box padding is preserved for FALSE, including
zero coordinates that previously divided by zero.

The graph still uses 8 directions, 1 / mean(friction) conductance, geographic
correction type "c" with multpl = FALSE and scl = FALSE, and gdistance::accCost.
No replacement travel-cost algorithm is introduced. Friction is time per meter,
so MAP inputs produce MINUTES, not hours. Sources are zero and disconnected cells
are Inf, preserving accCost behavior (including its treatment of NA barriers).
Output CRS is explicitly restored after accCost, which lost it in the reviewed
stack. Files are written as Float64 to retain numerical precision.

Coordinate columns now use exact names instead of grep matches. Invalid CRS,
nonpositive/infinite friction, points outside traversable cells, and unsafe or
nonunique individual file identifiers fail explicitly. Overwrite applies to both
combined and individual outputs, serial and parallel. check_existing skips existing
outputs and wins over overwrite. Only named outputs are replaced: unrelated TIFFs
are never deleted. Existing transition files are also protected unless overwrite
is requested. Cached graph geometry is validated, but callers must still ensure
the underlying friction VALUES are unchanged; no checksum is added to old RDS
files. Workers are stopped on errors and the foreach backend reset to sequential.

Population rasters retain their grid, CRS, NA cells and nonnegative counts.
Reference polygons are transformed to the input raster CRS. Targets must be finite
and nonnegative; zero source population cannot be scaled to a positive target.
Zero-to-zero scaling is defined as zero. Polygon interiors must not overlap.
The original center-cell ratio rasterization is retained and exact totals are
verified after scaling. If shared/boundary cells make the targets unattainable on
that grid, the function errors rather than silently returning wrong totals.
Use a finer grid or aligned polygon boundaries in that case. Outside reference
polygons remains NA, as before. This validation is stricter than the old function.

## Validation

Small local fixtures cover both input classes and file-backed rasters, projected
vector/raster extents, alignment, NoData/disconnected cells, population sums,
zero targets, invalid inputs, diagonal movement, geographic correction at 0 and
60 degrees latitude, minutes/seconds scaling, serial/parallel equality, transition
reuse and mismatched grids, skip-existing and overwrite protection.
The algorithm is compared numerically to the pre-migration gdistance calls.

Routine tests are offline. Set PATHTOOLS_NETWORK_TESTS=true for an installed-package
MAP download smoke test; it runs in an Rscript subprocess with a hard 90-second
timeout plus 20-second HTTP/GDAL timeouts. MAP mocks cover API arguments offline.
CI checks installation, tests, generated documentation drift and R CMD check on
Linux, Windows and macOS. Live network checks remain opt-in.

Package-check housekeeping also declares the existing lubridate dependency and
imports dplyr's pipe used by the date helper, documents the existing %not_in%
arguments, removes the invalid placeholder ORCID, and declares R >= 4.1.0 to
match native pipes already used by load_shapefile. No date algorithm is changed.
