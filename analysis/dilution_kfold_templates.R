## Fits the templates of the leave-dilutions-out comparison in example8
## (bayesnec #596): ecxll5 with pgl(plate) on one metal at 15 minutes, with no
## dilution term, the vertical, the horizontal, or both. The file labels
## (none, height, position, both) are the ones dilution_kfold_folds.R reads.
##
##   Rscript analysis/dilution_kfold_templates.R <task>    # 1-8: metal x structure

suppressPackageStartupMessages(library(bayesnec))
cache <- Sys.getenv("GRP_STAN_CACHE", "")
if (nzchar(cache)) {
  dir.create(cache, showWarnings = FALSE, recursive = TRUE)
  options(cmdstanr_write_stan_file_dir = cache)
}
options(mc.cores = as.integer(Sys.getenv("SLURM_CPUS_PER_TASK", "4")))

grid <- expand.grid(metal = c("Cu", "Zn"),
                    structure = c("none", "height", "position", "both"),
                    stringsAsFactors = FALSE)
row <- grid[as.integer(commandArgs(trailingOnly = TRUE)[[1L]]), ]
out <- file.path("dilution-kfold/templates",
                 paste0(row$metal, "_", row$structure, ".rds"))
if (file.exists(out)) quit(save = "no", status = 0L)
# The horizontal term is written as it was run, before hgl() existed. For
# ecxll5 it is the model that example8's hgl(conc_group) builds.
dilution <- switch(row$structure,
  none = NULL,
  height = "ogl(conc_group)",
  position = "(ec50 | conc_group)",
  both = "(ec50 | conc_group) + ogl(conc_group)")
form <- as.formula(paste(
  'rlu_cens | cens(censoring) ~ crf(log(conc), "ecxll5") + pgl(plate) +',
  paste(c(dilution, 'disp("power")'), collapse = " + ")))
data(lum31, package = "bayesnec")
arm <- droplevels(subset(lum31, toxicant == row$metal & minutes == 15))
fit <- bnec(form, data = arm, family = Gamma(link = "identity"),
            seed = 228, refresh = 0, control = list(adapt_delta = 0.99))
dir.create(dirname(out), showWarnings = FALSE, recursive = TRUE)
saveRDS(fit, out)
message(row$metal, " ", row$structure, ": bayesnec ", packageVersion("bayesnec"),
        ", largest R-hat ", sprintf("%.3f", max(brms::rhat(fit$fit), na.rm = TRUE)))
