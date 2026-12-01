#' Negate wrapper for NOT IN
#'
#' @param x Vector of values to check.
#' @param table Vector of values to match against.
#' @importFrom purrr negate
#'
#' @export
#'
`%not_in%` <- purrr::negate(`%in%`)
