## Report the sampling of an assembled grouped fit, level by level.
##
##   Rscript jobs/screen702.R <key> [<key> ...]
##
## Reads the store rather than fitting. Prints, for each level, the equations
## that fail check_sampling() with the statistic that failed, the model weights,
## and which equations screen_models(group_action = "per_level") retains. The
## crossed weights are printed where every level retains an equation, because
## the joint refit fits the combination they rank first.

suppressPackageStartupMessages(library(bayesnec))
store <- Sys.getenv("GRP_STORE", "store")
keys <- commandArgs(trailingOnly = TRUE)
if (!length(keys)) stop("give one or more store keys", call. = FALSE)

# check_sampling() on a grouped fit returns one data frame with a level column,
# and x$fits is positional, so index both through x$levels.
level_fit <- function(x, i) x$fits[[i]]

level_models <- function(f) {
  if (inherits(f, "bayesmanecfit")) rownames(f$mod_stats) else f$model
}

level_weights <- function(f) {
  if (!inherits(f, "bayesmanecfit") || is.null(f$mod_stats$wi)) {
    return(NULL)
  }
  stats::setNames(f$mod_stats$wi, rownames(f$mod_stats))
}

err_text <- function(e) conditionMessage(attr(e, "condition"))

for (key in keys) {
  path <- file.path(store, paste0(key, ".rds"))
  cat("\n==== ", key, " ====\n", sep = "")
  if (!file.exists(path)) {
    cat("not in the store: ", path, "\n", sep = "")
    next
  }
  fit <- readRDS(path)
  cat(class(fit)[1L], " with levels ", paste(fit$levels, collapse = ", "),
      "\n", sep = "")
  sampling <- check_sampling(fit)
  for (i in seq_along(fit$levels)) {
    lev <- fit$levels[i]
    tab <- sampling[sampling$level == lev, , drop = FALSE]
    cat("\n-- level ", lev, ": ", sum(tab$failed), " of ", nrow(tab),
        " equations fail\n", sep = "")
    print(tab[order(-tab$failed, tab$model),
              intersect(c("model", "failed", "max_rhat", "min_ess",
                          "divergent_ratio"), names(tab))],
          row.names = FALSE)
    w <- level_weights(level_fit(fit, i))
    if (!is.null(w)) {
      cat("weights: ",
          paste0(names(w), " ", sprintf("%.3f", w), collapse = "  "), "\n")
    }
  }
  screened <- try(screen_models(fit, group_action = "per_level"), silent = TRUE)
  if (inherits(screened, "try-error")) {
    cat("\nscreen_models() failed: ", err_text(screened), "\n", sep = "")
    next
  }
  for (i in seq_along(screened$levels)) {
    eqs <- level_models(level_fit(screened, i))
    cat("\nretained for ", screened$levels[i], " (", length(eqs), "): ",
        paste(eqs, collapse = ", "), "\n", sep = "")
  }
  cw <- try(crossed_group_weights(screened), silent = TRUE)
  if (inherits(cw, "try-error")) {
    cat("\ncrossed_group_weights() failed: ", err_text(cw), "\n", sep = "")
    next
  }
  cat("\nbest combination: ",
      paste0(names(cw$best_combination), " ", cw$best_combination,
             collapse = "  "),
      " (crossed weight ", sprintf("%.3f", cw$best_weight), ")\n", sep = "")
  cat("fitted at every level: ", paste(cw$common_models, collapse = ", "),
      "\n", sep = "")
  if (!is.null(cw$diagonal)) {
    cat("rescaled weights of those equations:\n")
    print(round(cw$diagonal, 3))
  }
  # $crossed is an array with one dimension per level, and NULL above a million
  # cells, so only the two-level case prints as a table of pairs.
  m <- cw$crossed
  if (!is.null(m) && length(dim(m)) == 2L) {
    cat("\ncrossed weights, largest first:\n")
    cut_off <- sort(c(m), decreasing = TRUE)[min(5L, length(m))]
    idx <- which(m >= cut_off, arr.ind = TRUE)
    top <- data.frame(row = rownames(m)[idx[, 1L]],
                      col = colnames(m)[idx[, 2L]],
                      weight = m[idx])
    print(top[order(-top$weight), ], row.names = FALSE)
  }
}
