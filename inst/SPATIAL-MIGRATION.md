# Spatial dependency migration

## Final dependency design

PATHtools now computes spatial results using **sf, terra and igraph**. Its full
recursive Depends/Imports/LinkingTo closure contains none of raster, sp,
gdistance, exactextractr, rgdal, rgeos or maptools in the reviewed library.
Normal installation therefore requires none of those packages. Installation
with `dependencies = TRUE` also installs Suggests, including the optional legacy
compatibility/reference-test packages.

| Package | Original dependency | Final dependency and purpose |
| --- | --- | --- |
| rgdal | Imports, vector reads | Removed completely; sf reads vector files. Retired and archived October 16, 2023. |
| sp | Imports, transformations/classes | Suggests only for optional legacy Spatial input compatibility/tests. Maintained, not developed further. |
| raster | Imports, I/O/transforms/calculation | Suggests only for explicit RasterLayer outputs/inputs and old cache imports. Superseded by terra. |
| gdistance | Imports, transition/geoCorrection/accCost | Suggests only to import old TransitionLayer caches and validate equivalence in tests. Not used to compute new surfaces. |
| exactextractr | Imports, areal summaries | Suggests only as an independent test oracle. No production calls remain. |
| sf | Imports | Vector reads, transformations and CRS comparisons. |
| terra | Imports >= 1.9-50 | Tested API floor for raster I/O, grids, adjacency, geodesic distances and exact weighted polygon summaries. |
| igraph | Previously transitive through gdistance | Imports >= 2.0.0; graph storage and Dijkstra shortest paths. |
| malariaAtlas | Imports, obsolete surface API | Suggests >= 1.6.0, needed only for MAP downloads through dataset_id. |
| fs | Imports, path construction | Direct dependency removed; base file.path suffices. |
| pins | Imports, population input | Removed; the legacy population pin is replaced by the approved public 2020 source and explicit native input. |

Remaining direct hard dependencies are doSNOW, dplyr, foreach, ggplot2, glue,
httr, igraph, lubridate, methods, parallel, purrr, scales, sf, snow,
stringi, stringr, terra, tibble and tidyr. sf/terra continue to require system
GDAL/PROJ/GEOS libraries; the retired R wrappers are not needed to use them.

`spatial-dependency-map.csv` records all hard and optional dependency roots and
their complete recursive hard closures, with installed versions and edges. It
labels transitive hard versus transitive optional packages, and is an audit
snapshot rather than a lockfile or assertion that every installed version is
latest. CI also tests current release packages.

Primary support/API sources:

- https://github.com/r-spatial/evolution
- https://cran.r-project.org/package=raster
- https://cran.r-project.org/package=gdistance
- https://rspatial.github.io/terra/reference/adjacent.html
- https://rspatial.github.io/terra/reference/distance.html
- https://rspatial.github.io/terra/reference/extract.html
- https://rspatial.github.io/terra/reference/zonal.html
- https://r.igraph.org/reference/distances.html

## Public compatibility

The existing argument names, order and defaults are preserved; an optional
`output_class = "terra"` argument is appended to get_friction_surface and
create_travel_surface. Their default return class changes to **SpatRaster**.
Request `output_class = "raster"` to obtain the former RasterLayer return class,
with optional raster installed. adjust_pop_by_shp keeps its existing signature
and supports both output classes. Legacy RasterLayer and Spatial polygon inputs
remain usable when their optional packages are installed. Missing optional output
support produces an installation instruction before computation or file writes.

get_friction_surface uses the supported MAP dataset_id API, transforms polygons
to WGS84, and downloads the same nominal-2019 walking/motorized surfaces:
Explorer__2020_walking_only_friction_surface and
Explorer__2020_motorized_friction_surface. malariaAtlas >= 1.6.0 is optional.

Travel coordinates remain WGS84 longitude/latitude. Projected friction is
resampled to WGS84 using bilinear interpolation; unchanged WGS84 grids retain
their values and alignment. GDAL identifies vector/raster file formats. An omitted
extent uses the full friction grid. Polygon cropping uses its bounding box, with
historical padding for clip_flag = FALSE and exact bounds for TRUE. It is not a
polygon mask. The old undefined clipped extent and zero-boundary padding bugs are
fixed.

## Travel-cost equivalence

The new graph reproduces the existing numerical model rather than substituting
terra::costDist. It uses:

1. Eight-direction terra adjacency, including date-line wrapping on global grids.
2. Reciprocal mean endpoint friction as conductance.
3. Pairwise terra::distance(method = "geo") at cell centers, matching the
   WGS84 point distances used by raster/gdistance in the validated versions.
4. The same reciprocal geographic-correction operations used by
   geoCorrection(type = "c", multpl = FALSE, scl = FALSE).
5. Dijkstra shortest paths from a zero-cost super-source joined to the requested
   origin cells, as in accCost. Individual origins and combined origins use the
   same graph.

This retains the source-cell friction contribution, diagonal costs, geographic
correction and time units. MAP friction is MINUTES PER METER, so output is minutes,
not hours. Source cells are zero; disconnected cells, including NA barriers, are
Inf, preserving accCost behavior. Raster CRS is retained in native outputs.

The reference tests compare all cells against the original gdistance pipeline
with tolerance 1e-12, across varying friction, NA barriers, multiple origins,
1x1/1xN/Nx1/non-square grids, latitudes -75/0/60/85 and a global wrapped grid.
They also check physical diagonal distances and minutes/seconds scaling.

New HF.T.rds and HF.T.GC.rds files contain versioned PATHtools_travel_graph
objects: numeric grid metadata, CRS text and an igraph graph, without external
raster pointers or legacy Spatial classes. HF.T stores uncorrected costs;
HF.T.GC stores corrected travel costs. Only the corrected cache is reused.
Cache geometry, version and graph size are checked on reload. Callers must still
ensure friction VALUES are unchanged; the geometry check is not a value checksum.

Old TransitionLayer HF.T.GC.rds files are imported with optional gdistance/raster,
expanding symmetric sparse matrices before building directed costs. Some old
caches lose their CRS; those emit a warning and assume the matching friction
grid's CRS after checking dimensions/extent. Rebuild once with
transition_matrix_exists_flag = FALSE, save_transition_matrix = TRUE and
overwrite = TRUE to write a modern cache and remove the legacy import requirement.
Direct consumers of saved TransitionLayer objects must account for the new format.

Overwrite and skip-existing behavior is consistent for combined and individual
surfaces, serial and parallel. check_existing takes precedence. Only named outputs
can be replaced; unrelated TIFFs and directories at output paths are preserved.
Transition files are protected by overwrite too. Worker cleanup occurs on errors,
and the foreach backend resets to sequential.

## Exact polygon summaries and population

Production code uses terra's exact polygon coverage, not center-only extraction.
Native zonal summaries handle sum, mean, min, max, count and population-weighted
mean/sum. Advanced named summaries process one polygon/layer at a time to avoid
loading a full rainfall time series into R memory. Medians, category distributions
and custom functions still require the covered values in memory; custom functions
receive all requested layers, as with the previous interface.

The supported named summaries are sum, count, mean, min, max, median, mode,
majority, minority, variety, variance, stdev, coefficient_of_variation, frac,
weighted_sum, weighted_mean, weighted_variance, weighted_stdev and weighted_frac.
The tests compare these to exactextractr, including partial cells, distinct
categories across layers, ties, all-NoData/outside polygons, zero/missing weights
and custom functions, using tolerance 1e-6 for polygon-engine floating-point
differences (including a 2.2e-11 absolute difference in a tiny-polygon custom sum).
Advanced summaries retain the former float32 coverage
rounding so categorical near-ties resolve the same way. Named statistics ignore missing values; missing population
weights become zero. Variance is population variance. Mode ties choose the larger
value; minority ties choose the smaller. Median uses the same weighted type-7
interpolation definition. quantile probabilities were never exposed by
daily_rainfall's arguments and are not added here.

The old public global-pop pin serialized a RasterLayer pointing to a machine-local
file named ppp_2020_1km_Aggregated_optim.tif, although its metadata said 2021. The
alternate global-pop-terra pin does not deserialize with current terra. Neither
pin is used by production code now. Existing public board assets are retained for
legacy consumers; they are not runtime dependencies.

At the user's direction, population weighting now defaults to the public WorldPop
2020 1 km mosaic at:
https://data.worldpop.org/GIS/Population/Global_2000_2020/2020/0_Mosaicked/ppp_2020_1km_Aggregated.tif

The first use downloads about 870 MB into tools::R_user_dir("PATHtools", "cache").
Later calls reuse that local file. The server did not support range reads in the
validated environment, so opening it as a remote streaming raster was unsuitable.
Downloads are written to a temporary file, checked before atomic publication, and
cleaned up on errors; nonzero download status is rejected. The download temporarily
allows at least 1800 seconds and restores the caller's timeout afterward.

Call daily_rainfall(..., pop_weight = TRUE, population_raster = my_raster) to use a
SpatRaster, compatible RasterLayer or local file instead, choose another population
product/year, and avoid the default download. All existing positional arguments
are preserved; population_raster is appended and should be passed by name. In the
combined PR #32 checkout it follows version/daily_method, preserving their order.
The existing bilinear resampling onto the rainfall grid is preserved.

The original machine-local optimized file is unavailable, so pixel identity with
that unavailable local copy cannot be established. The default explicitly selects the public
2020 product rather than silently treating the old pin's 2021 label as evidence.

Single-day rainfall summaries now retain their proper tabular shape.
Categorical/multiple summaries get date-and-summary column names; long output
adds a summary field. This fixes the previous missing/ambiguous names for frac.
Regular wide and long mean/sum outputs keep their existing columns and types.
Population weighting and NoData behavior are exercised with local rainfall fixtures.
Only the aggregation implementation changes here: CHIRPS version selection,
URLs and defaults remain the responsibility of separate PR #32.

Population adjustment retains its input grid, CRS and NoData cells, and transforms
reference polygons to that CRS. Targets must be finite/nonnegative, polygon
interiors must not overlap, and positive targets cannot be obtained by scaling
zero source population. Zero-to-zero is defined as zero. Center-cell ratio
rasterization is retained, and exact totals are verified after scaling. If shared
boundary cells prevent matching targets, the function errors and requests a finer
grid or aligned boundaries rather than silently returning wrong totals. Cells
outside reference polygons remain NA.

## Validation

Routine tests use small local fixtures. Reference comparisons and legacy output/
cache tests run when their optional packages are available. A second CI job
installs hard dependencies plus testthat/rcmdcheck, asserts that all legacy spatial
packages are absent, then runs installed-package checks with optional reference
checks skipped. It also verifies the package works without loading those packages.

The full package-check matrix covers Linux, Windows and macOS. Roxygen2 is pinned
to the recorded 8.0.0 generator for reproducible DESCRIPTION/NAMESPACE/man drift
checks. Package installation, Rd checks and full pkgdown HTML builds are required.
PDF manuals are not built locally because pdflatex is unavailable. The existing
cmc_to_month NSE year NOTE is outside this migration and remains unchanged.

Set PATHTOOLS_NETWORK_TESTS=true for the optional installed-package MAP smoke test.
Both walking/motorized downloads share a hard 90-second Rscript subprocess limit,
with additional 20-second HTTP/GDAL limits. A separate PATHTOOLS_WORLDPOP_NETWORK_TESTS=true smoke test explicitly opts into
the full 870 MB download, with a hard 300-second subprocess limit. It checks the
18720 by 43200 grid, 1/120-degree resolution and a populated Nairobi cell.
Default tests and CI are offline.

Package-check metadata fixes from the first stage declare existing lubridate/pipe
usage, document the existing %not_in% arguments, remove an invalid placeholder
ORCID and declare R >= 4.1.0 to match existing native pipes. No date algorithm is
rewritten. .Rbuildignore excludes linked-worktree .git pointer files.


## Recorded validation (December 1, 2026)

Local validation used R 4.6.0 on macOS arm64. Installed package versions and the
hard/optional dependency edges are recorded in spatial-dependency-map.csv.

| Check | Native migration | With isolated CHIRPS PR #32 |
| --- | --- | --- |
| R CMD INSTALL | PASS | PASS |
| Installed full test suite | 298 passed, 0 failures, 0 warnings, 2 opt-in network skips | Same |
| devtools::check / R CMD check --no-manual | 0 errors, 0 warnings, 1 existing NOTE | 0 errors, 0 warnings, 2 existing NOTEs |
| Roxygen/NAMESPACE/Rd regeneration and checks | PASS | PASS |
| Full pkgdown build/problem checks | PASS | PASS |
| PR #32 rainfall fixture/path tests | Not part of this branch | PASS |

An isolated library containing hard dependencies plus testthat, with raster, sp,
gdistance, exactextractr, rgdal, rgeos, maptools and malariaAtlas absent, passed
R CMD check with **107 assertions, 0 failures, 0 warnings and 9 optional-reference/
compatibility/network skips**. Its only NOTE is the existing cmc_to_month NSE
`year` binding. CI includes a matching native-only job alongside the full
Linux/Windows/macOS matrix; both network flags are explicitly disabled there.

Combined validation used /tmp/PATHtools-native-chirps, a detached worktree with
PR #32 commit f91d804e90275789ece3bf389e9b1fd564071787 applied without merging or
committing it into this branch or main. Aggregation/documentation conflicts were
resolved only in that checkout: retain the native summaries and category naming,
keep PR #32's version/daily_method arguments and URL logic, append population_raster
after those arguments, and regenerate Rd. The existing CHIRPS arguments and the
.chirps_daily_paths function body/formals were independently compared and preserved.
Tests passed for the v3 default, rnl/sat selection and explicit v2 paths/results.
The second combined NOTE is PR #32's NEWS formatting (`No news entries found`).
Neither PR was merged.

The optional live MAP smoke test passed for both walking and motorized surfaces
with its 90-second subprocess bound. The public WorldPop endpoint returned HTTP
200 and advertised the expected 869,715,253-byte TIFF. Its full-download smoke test
did not complete within the hard 300-second limit. Live verification of the complete
WorldPop file is deferred at the user's request; no further bulk download is needed
to complete this migration. Download/cache success, reuse, failed-download cleanup
and timeout restoration are covered with small local TIFF fixtures. The original
machine-local optimized raster is unavailable for pixel-by-pixel comparison.

No PDF manual was built because pdflatex is unavailable. Generated Rd usage,
cross-references and HTML documentation were checked. Existing public argument
names/order/defaults were compared with the previous migration head and preserved;
the newly documented arguments are appended. Default return classes deliberately
change to native SpatRaster, with explicit optional RasterLayer compatibility.
