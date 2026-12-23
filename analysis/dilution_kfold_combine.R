## Combines the folds of the leave-dilutions-out comparison (bayesnec #596) and
## writes the object example8 reads: one kfold criterion per metal and term, the
## refit diagnostics, and the dilution SDs of the templates.
##
##   Rscript analysis/dilution_kfold_combine.R <store dir> [metal ...]
##
## The metals default to both. example8 reads only zinc.

suppressPackageStartupMessages(library(bayesnec))
args <- commandArgs(trailingOnly = TRUE)
store <- args[[1L]]
metals <- if (length(args) > 1L) args[-1L] else c("Cu", "Zn")
terms <- c("none", "vertical", "horizontal", "both")
file_term <- c(none = "none", vertical = "height", horizontal = "position",
               both = "both")
criteria <- list()
templates_sd <- list()
templates_rhat <- list()
for (metal in metals) {
  for (term in terms) {
    parts <- lapply(sprintf("dilution-kfold/parts/%s_%s_%02d.rds", metal, term, 1:10),
                    readRDS)
    criteria[[metal]][[term]] <- kfold_combine(parts)
    tmpl <- readRDS(file.path("dilution-kfold/templates",
                              paste0(metal, "_", file_term[[term]], ".rds")))
    templates_sd[[metal]][[term]] <- group_level_sd(tmpl)
    templates_rhat[[metal]][[term]] <- suppressWarnings(max(brms::rhat(tmpl$fit), na.rm = TRUE))
  }
}
# Where the vertical deviations of the fit with both terms lie, by dilution
# step: their mean over plates and the share of plates above the curve.
vertical_by_step <- lapply(stats::setNames(metals, metals), function(metal) {
  tmpl <- readRDS(file.path("dilution-kfold/templates", paste0(metal, "_both.rds")))
  d <- as.data.frame(brms::as_draws_df(tmpl$fit, variable = "^r_conc_group__ogl",
                                       regex = TRUE))
  pm <- colMeans(d[, grep("^r_conc_group__ogl", names(d))])
  step <- as.integer(sub(".*-c([0-9]+),Intercept\\]$", "\\1", names(pm)))
  data.frame(step = sort(unique(step)),
             mean = as.vector(tapply(pm, step, mean)),
             share_above = as.vector(tapply(pm > 0, step, mean)),
             plates = as.vector(tapply(pm, step, length)))
})
out <- list(criteria = criteria, template_sd = templates_sd,
            vertical_by_step = vertical_by_step,
            template_rhat = templates_rhat,
            settings = list(K = 10, iter = 4000, warmup = 2000,
                            bayesnec = as.character(utils::packageVersion("bayesnec"))))
saveRDS(out, "dilution-kfold/dilution-term-kfold.rds")
dir.create(store, showWarnings = FALSE, recursive = TRUE)
saveRDS(out, file.path(store, "dilution-term-kfold.rds"))
for (metal in names(criteria)) {
  cat("\n==", metal, "\n")
  print(loo::loo_compare(criteria[[metal]]))
}
