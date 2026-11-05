## Rebuild the observed-level display values of a store's fits, once.
##
##   Rscript analysis/rebuild_display.R <store> [<out>]
##
## The shim otherwise rebuilds them at every render, through
## fit_store_rebuild_display() in shim/fit_store_body.R. This script applies the
## same function to each stored fit and writes the result to <out>, so that a
## render against <out> has nothing to rebuild. <out> defaults to <store>.
## Fits that need no rebuild are copied unchanged, with MANIFEST and index.csv.

suppressPackageStartupMessages(library(bayesnec))
source("shim/fit_store.R")

args <- commandArgs(trailingOnly = TRUE)
if (!length(args)) stop("usage: rebuild_display.R <store> [<out>]")
store <- args[[1L]]
out <- if (length(args) > 1L) args[[2L]] else store
dir.create(out, showWarnings = FALSE, recursive = TRUE)

# The same seed for every run, so that a rebuilt store is repeatable.
set.seed(228)
for (path in sort(list.files(store, pattern = "\\.rds$", full.names = TRUE))) {
  target <- file.path(out, basename(path))
  started <- Sys.time()
  obj <- readRDS(path)
  rebuilt <- fit_store_rebuild_display(obj)
  if (!identical(rebuilt, obj)) {
    saveRDS(rebuilt, target)
    message(basename(path), ": rebuilt in ",
            format(round(difftime(Sys.time(), started, units = "mins"), 1)))
  } else if (!identical(normalizePath(out), normalizePath(store))) {
    file.copy(path, target, overwrite = TRUE)
    message(basename(path), ": unchanged, copied")
  } else {
    message(basename(path), ": unchanged")
  }
  rm(obj, rebuilt)
  gc()
}

if (!identical(normalizePath(out), normalizePath(store))) {
  file.copy(file.path(store, c("MANIFEST", "index.csv")), out,
            overwrite = TRUE)
}
cat("display rebuilt: ", format(Sys.time(), "%Y-%m-%d %H:%M:%S"),
    " with bayesnec ", as.character(utils::packageVersion("bayesnec")), "\n",
    sep = "", file = file.path(out, "MANIFEST"), append = TRUE)
