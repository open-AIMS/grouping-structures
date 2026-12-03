## One fold of the leave-dilutions-out comparison in example8 (bayesnec #596):
## kfold_groups() on one template, one fold.
##
##   Rscript analysis/dilution_kfold_folds.R <task>    # 1-80
##
## Tasks 1-60 are the vertical, horizontal and both-term templates; 61-80 the
## templates with no dilution term, which are fitted first. Writes
## dilution-kfold/parts/<metal>_<term>_<fold>.rds. Idempotent.

suppressPackageStartupMessages(library(bayesnec))
cache <- Sys.getenv("GRP_STAN_CACHE", "")
if (nzchar(cache)) {
  dir.create(cache, showWarnings = FALSE, recursive = TRUE)
  options(cmdstanr_write_stan_file_dir = cache)
}
options(mc.cores = as.integer(Sys.getenv("SLURM_CPUS_PER_TASK", "4")))

task <- as.integer(commandArgs(trailingOnly = TRUE)[[1L]])
grid <- rbind(
  expand.grid(fold = 1:10, metal = c("Cu", "Zn"),
              term = c("vertical", "horizontal", "both"),
              stringsAsFactors = FALSE),
  expand.grid(fold = 1:10, metal = c("Cu", "Zn"), term = "none",
              stringsAsFactors = FALSE))
row <- grid[task, ]
# The arm test named its fits by the earlier labels.
file_term <- c(none = "none", vertical = "height", horizontal = "position",
               both = "both")[[row$term]]
out <- sprintf("dilution-kfold/parts/%s_%s_%02d.rds", row$metal, row$term, row$fold)
if (file.exists(out)) quit(save = "no", status = 0L)
template <- readRDS(file.path("dilution-kfold/templates",
                              paste0(row$metal, "_", file_term, ".rds")))
t0 <- Sys.time()
part <- kfold_groups(template, group = "conc_group", K = 10, fold = row$fold,
                     iter = 4000, warmup = 2000)
dir.create(dirname(out), showWarnings = FALSE, recursive = TRUE)
saveRDS(part, out)
d <- part$results[[1]]$diagnostics
message(sprintf("%s %s fold %d: %d dilutions, sum elpd %.1f, R-hat %.3f, %s divergent, %.0f min",
                row$metal, row$term, row$fold, length(part$results[[1]]$elpd),
                sum(part$results[[1]]$elpd), d$max_rhat, format(d$divergent),
                as.numeric(difftime(Sys.time(), t0, units = "mins"))))
