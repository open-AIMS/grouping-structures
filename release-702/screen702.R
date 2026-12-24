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
  for (lev in names(sampling)) {
    tab <- sampling[[lev]]
    cat("\n-- level ", lev, ": ", sum(tab$failed), " of ", nrow(tab),
        " equations fail\n", sep = "")
    print(tab[order(-tab$failed, tab$model),
              intersect(c("model", "failed", "max_rhat", "min_ess",
                          "divergent_ratio"), names(tab))],
          row.names = FALSE)
    w <- fit$fits[[lev]]$mod_stats$wi
    if (!is.null(w)) {
      names(w) <- fit$fits[[lev]]$success_models
      cat("weights: ",
          paste0(names(w), " ", sprintf("%.3f", w), collapse = "  "), "\n")
    }
  }
  screened <- try(screen_models(fit, group_action = "per_level"), silent = TRUE)
  if (!inherits(screened, "try-error")) {
    for (lev in screened$levels) {
      eqs <- screened$fits[[lev]]$success_models
      cat("\nretained for ", lev, " (", length(eqs), "): ",
          paste(eqs, collapse = ", "), "\n", sep = "")
    }
    crossed <- try(crossed_group_weights(screened), silent = TRUE)
    if (!inherits(crossed, "try-error")) {
      cat("\ncrossed weights, largest first:\n")
      flat <- sort(c(as.matrix(crossed)), decreasing = TRUE)
      idx <- which(as.matrix(crossed) >= flat[min(5L, length(flat))],
                   arr.ind = TRUE)
      tab <- data.frame(row = rownames(crossed)[idx[, 1L]],
                        col = colnames(crossed)[idx[, 2L]],
                        weight = as.matrix(crossed)[idx])
      print(tab[order(-tab$weight), ], row.names = FALSE)
    }
  }
}
