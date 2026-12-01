.travel_grid <- function(r) {
  list(nrows = nrow(r), ncols = ncol(r), extent = unname(as.vector(terra::ext(r))),
       crs = terra::crs(r))
}

.travel_graph <- function(r, raw_file = NULL) {
  values <- terra::values(r, mat = FALSE)
  adj <- terra::adjacent(r, which(!is.na(values)), directions = 8,
                         pairs = TRUE, symmetrical = TRUE)
  adj <- adj[!is.na(values[adj[, 1]]) & !is.na(values[adj[, 2]]), , drop = FALSE]
  # Keep the reciprocal operations used by transition() and geoCorrection().
  conductance <- 1 / ((values[adj[, 1]] + values[adj[, 2]]) / 2)
  graph <- igraph::make_empty_graph(terra::ncell(r), directed = FALSE)
  graph <- igraph::add_edges(graph, as.vector(t(adj)),
                             attr = list(weight = 1 / conductance))
  cache <- list(version = 1L, grid = .travel_grid(r), corrected = FALSE, graph = graph)
  class(cache) <- "PATHtools_travel_graph"
  if (!is.null(raw_file)) saveRDS(cache, raw_file)
  if (nrow(adj)) {
    distance <- terra::distance(terra::xyFromCell(r, adj[, 1]),
                               terra::xyFromCell(r, adj[, 2]),
                               lonlat = terra::is.lonlat(r), pairwise = TRUE, method = "geo")
    igraph::E(cache$graph)$weight <- 1 / (conductance * (1 / distance))
  }
  cache$corrected <- TRUE
  cache
}

.read_travel_graph <- function(filename, r) {
  cache <- readRDS(filename)
  # inherits() on a legacy S4 object loads its namespace; inspect its class first.
  if ("TransitionLayer" %in% class(cache)) {
    if (!requireNamespace("gdistance", quietly = TRUE)) {
      stop("Install gdistance to read a legacy TransitionLayer cache, or rebuild it from friction.")
    }
    legacy <- cache
    # The optional dependency is needed only to interpret the old S4 format.
    grid <- list(nrows = nrow(legacy), ncols = ncol(legacy),
                 extent = as.vector(raster::extent(legacy)), crs = sf::st_crs(raster::crs(legacy))$wkt)
    if (is.na(grid$crs) || !nzchar(grid$crs)) {
      warning("Legacy cache has no CRS; assuming the matching friction grid's CRS.")
      grid$crs <- terra::crs(r)
    }
    graph <- igraph::graph_from_adjacency_matrix(methods::as(gdistance::transitionMatrix(legacy), "generalMatrix"),
                                                 mode = "directed", weighted = TRUE)
    igraph::E(graph)$weight <- 1 / igraph::E(graph)$weight
    cache <- structure(list(version = 1L, grid = grid, corrected = TRUE, graph = graph),
                       class = "PATHtools_travel_graph")
  }
  grid <- .travel_grid(r)
  if (!inherits(cache, "PATHtools_travel_graph") || !identical(cache$version, 1L) ||
      !isTRUE(cache$corrected) || !inherits(cache$graph, "igraph") ||
      !identical(c(cache$grid$nrows, cache$grid$ncols), c(grid$nrows, grid$ncols)) ||
      !isTRUE(all.equal(cache$grid$extent, grid$extent, tolerance = 1e-10)) ||
      !isTRUE(sf::st_crs(cache$grid$crs) == sf::st_crs(grid$crs)) ||
      igraph::vcount(cache$graph) != terra::ncell(r)) {
    stop("Cached transition grid does not match the friction surface or cache format.")
  }
  cache
}

.travel_raster <- function(cache, cells) {
  graph <- igraph::add_vertices(cache$graph, 1)
  source <- igraph::vcount(graph)
  cells <- unique(cells)
  graph <- igraph::add_edges(graph, as.vector(rbind(source, cells)),
                             attr = list(weight = rep(0, length(cells))))
  cost <- as.numeric(igraph::distances(graph, v = source, to = seq_len(source - 1),
                                       mode = "out", algorithm = "dijkstra"))
  grid <- cache$grid
  terra::rast(nrows = grid$nrows, ncols = grid$ncols, extent = terra::ext(grid$extent),
              crs = grid$crs, vals = cost, names = "layer")
}
