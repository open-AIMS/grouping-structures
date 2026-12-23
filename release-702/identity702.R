## Check that the store route reproduces bnec() before the full re-run.
##
##   Rscript release-702/identity702.R <outdir>     (cwd = the study root)
##
## Fits the second level of a small grouped call through run_unit() and
## assemble_level(), and the same call with bnec(..., factorise = TRUE), then
## compares the posterior draws, pred_vals, model weights and weighted draw of
## that level with identical(). Does the same for a small ungrouped seeded set
## through assemble_set(). A different set.seed() precedes each route, so a
## match cannot come from a shared session stream.
##
## Each set is then passed through amend() with a new resolution, which draws
## the average again under the recorded seed, as screen_models() does at the
## render. Exits 1 if anything differs.

suppressPackageStartupMessages({
  library(bayesnec)
  library(digest)
})
for (f in list.files("R", full.names = TRUE)) source(f)
out_dir <- commandArgs(trailingOnly = TRUE)[[1L]]
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)
lib <- dirname(find.package("bayesnec"))
cat("bayesnec", as.character(packageVersion("bayesnec")), "from", lib, "\n")

# As analysis/run_unit.R sets them.
options(brms.backend = Sys.getenv("BAYESNEC_BACKEND", "cmdstanr"))
cache <- Sys.getenv("GRP_STAN_CACHE", "")
if (nzchar(cache)) {
  dir.create(cache, showWarnings = FALSE, recursive = TRUE)
  options(cmdstanr_write_stan_file_dir = cache)
}
options(mc.cores = 2L)

# A censored Gamma response with a variance function and a family held in a
# variable, as in example8's grouped call.
dg <- nec_data
dg$site <- rep(c("a", "b"), length.out = nrow(dg))
dg$yg <- dg$y * 10 + 0.05
dg$censoring <- ifelse(dg$yg < 0.5, "left", "none")
dg$yg[dg$censoring == "left"] <- 0.5
gfam <- Gamma(link = "identity")
env <- new.env(parent = globalenv())
assign("dg", dg, envir = env)
assign("gfam", gfam, envir = env)

results <- list()
compare <- function(what, a, b) {
  same <- identical(a, b)
  cat(sprintf("  %-44s %s\n", what, if (same) "identical" else "DIFFERS"))
  if (!same) {
    ae <- all.equal(a, b, check.environment = FALSE)
    cat(paste0("      ", utils::head(as.character(ae), 4L), collapse = "\n"),
        "\n")
  }
  results[[length(results) + 1L]] <<- data.frame(what = what, identical = same)
  same
}
draws <- function(pf) posterior::as_draws_df(pf$fit)
compare_set <- function(label, a, b) {
  cat("\n", label, "\n", sep = "")
  ok <- compare("equations", a$success_models, b$success_models)
  for (m in intersect(a$success_models, b$success_models)) {
    ok <- compare(paste0(m, ": posterior draws"), draws(a$mod_fits[[m]]),
                  draws(b$mod_fits[[m]])) && ok
    ok <- compare(paste0(m, ": pred_vals"), a$mod_fits[[m]]$pred_vals,
                  b$mod_fits[[m]]$pred_vals) && ok
  }
  ok <- compare("mod_stats (weights)", a$mod_stats, b$mod_stats) && ok
  ok <- compare("w_draw_seed", a$w_draw_seed, b$w_draw_seed) && ok
  ok <- compare("w_draw_index", a$w_draw_index, b$w_draw_index) && ok
  ok <- compare("w_ne_posterior", a$w_ne_posterior, b$w_ne_posterior) && ok
  ok <- compare("w_pred_vals", a$w_pred_vals, b$w_pred_vals) && ok
  ok
}

compare_amended <- function(a, b) {
  set.seed(5)
  a2 <- bayesnec::amend(a, resolution = 50)
  set.seed(6)
  b2 <- bayesnec::amend(b, resolution = 50)
  ok <- compare("  mod_stats (weights)", a2$mod_stats, b2$mod_stats)
  ok <- compare("  w_draw_index", a2$w_draw_index, b2$w_draw_index) && ok
  compare("  w_pred_vals", a2$w_pred_vals, b2$w_pred_vals) && ok
}

## A grouped call: the second level, through the store and through bnec().
gcl <- quote(bnec(yg | cens(censoring) ~
                    crf(x, c("nec3param", "ecx4param"), by = site) +
                    disp("power"),
                  data = dg, family = gfam, seed = 694,
                  iter = 300, warmup = 150, chains = 2, refresh = 0,
                  factorise = TRUE))
gm <- match.call(bayesnec::bnec, gcl, expand.dots = TRUE)
plan <- group_plan(gm, dg, env)
lev <- plan$levels[[2L]]
gu <- plan_units(gm, "bnec", dg, env)
models <- gu$model[gu$level == lev]
cat("\ngrouped call, level \"", lev, "\": ", paste(models, collapse = ", "),
    "\n", sep = "")
set.seed(1)
units <- stats::setNames(lapply(models, function(m) {
  run_unit(gm, "bnec", dg, env, level = lev, model = m, plan = plan)
}), models)
subs <- Find(Negate(is.null), lapply(units, function(u) {
  attr(u, "bnec_record")$substitutions
}))
store_level <- assemble_level(units, list(), lev, plan, gm, dg, env,
                              call_args = list(), subs = subs)
set.seed(2)
direct <- eval(gcl, env)
direct_level <- direct$fits[[lev]]
cat("\n")
grouped_ok <- compare("level seeds", plan$level_seeds, direct$level_seeds)
grouped_ok <- compare_set(paste0("level \"", lev, "\""), store_level,
                          direct_level) && grouped_ok
cat("\namend() of level \"", lev, "\" at resolution 50\n", sep = "")
grouped_ok <- compare_amended(store_level, direct_level) && grouped_ok
grouped_ok <- compare("unit seed recorded on the fits",
                      vapply(units, function(u) u$call_args$seed %||% NA_integer_,
                             integer(1)),
                      stats::setNames(rep(level_seed(plan, lev), length(units)),
                                      models)) && grouped_ok

## An ungrouped seeded set.
scl <- quote(bnec(yg | cens(censoring) ~ crf(x, c("nec3param", "ecx4param")) +
                    disp("power"),
                  data = dg, family = gfam, seed = 695,
                  iter = 300, warmup = 150, chains = 2, refresh = 0))
sm <- match.call(bayesnec::bnec, scl, expand.dots = TRUE)
smodels <- plan_units(sm, "bnec", dg, env)$model
set.seed(3)
sunits <- stats::setNames(lapply(smodels, function(m) {
  run_unit(sm, "bnec", dg, env, model = m)
}), smodels)
ssubs <- Find(Negate(is.null), lapply(sunits, function(u) {
  attr(u, "bnec_record")$substitutions
}))
store_set <- assemble_set(sunits, list(), sm, dg, env, call_args = list(),
                          subs = ssubs)
set.seed(4)
direct_set <- eval(scl, env)
ungrouped_ok <- compare_set("ungrouped seeded set", store_set, direct_set)
cat("\namend() of the ungrouped set at resolution 50\n")
ungrouped_ok <- compare_amended(store_set, direct_set) && ungrouped_ok

saveRDS(list(store_level = store_level, direct = direct,
             store_set = store_set, direct_set = direct_set,
             results = do.call(rbind, results)),
        file.path(out_dir, "identity702.rds"))
cat("\ngrouped level:        ", if (grouped_ok) "IDENTICAL" else "DIFFERS",
    "\nungrouped seeded set: ", if (ungrouped_ok) "IDENTICAL" else "DIFFERS",
    "\n", sep = "")
quit(save = "no", status = if (grouped_ok && ungrouped_ok) 0L else 1L)
