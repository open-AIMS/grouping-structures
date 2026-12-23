## Putting the units back together into the objects the vignette expects.
##
## Each equation is the one bnec() fits: a unit passes brm() the seed bnec()
## would pass it. The model average is drawn as bnec() draws it, under the
## level's seed for a level of a grouped fit and under the call's seed for any
## other seeded call, both through with_averaging_seed(). Its weights and its
## weighted draw then equal those of the vignette's own call.
##
## ASSEMBLY_SEED is used only for a call without a seed. bnec() then draws from
## the session's stream, which no assembly can reproduce, so the seed makes the
## assembly repeatable without making it equal to a monolithic run.
ASSEMBLY_SEED <- 228L

## The equations are combined through expand_manec(), which is the call bnec()
## itself makes, rather than through the exported c.bnecfit().
##
## c.bnecfit() was the obvious route and it does not work here. It runs
## check_data_equality(), which compares `as.matrix(fit$data)` between fits with
## identical(). brms orders the columns of `fit$data` by the model formula, and
## the hormesis equations put the predictor before the grouping factor where the
## others put it after: on fit_pam the five hormesis equations came back with
## `yield, diuron, chamber` against the others' `yield, chamber, diuron`. Every
## value is the same and every column is the same; only the order differs, and
## identical() is order-sensitive, so the combination was refused. A monolithic
## bnec() never meets that check, because it hands its prebayesnecfit list
## straight to expand_manec(). Reported as a bayesnec issue; doing the same here
## is both the fix and the closer reproduction of what bnec() does.
##
## Folding with Reduce() would be wrong for a second reason: it would run
## expand_manec() once per equation, drawing from the stream each time and doing
## the averaging work eighteen times to keep the last answer. One call does the
## averaging once, which is what bnec() does.
## `seed` is the seed bnec() draws the model average under, or NULL.
assemble_models <- function(fits, call_args = list(), seed = NULL) {
  stopifnot(length(fits) > 0L)
  mod_fits <- unlist(lapply(unname(fits), bayesnec:::recover_prebayesnecfit),
                     recursive = FALSE)
  mod_fits <- mod_fits[!duplicated(names(mod_fits))]
  formulas <- lapply(mod_fits, bayesnec:::extract_formula)
  args <- list(object = mod_fits, formula = formulas)
  # Forwarded from the vignette's own call where it set them, and left to
  # expand_manec()'s defaults where it did not -- which is what bnec() passes
  # when its own defaults are untouched.
  for (a in c("x_range", "resolution", "sig_val", "loo_controls")) {
    if (!is.null(call_args[[a]])) args[[a]] <- call_args[[a]]
  }
  out <- if (is.null(seed) || (length(seed) == 1L && is.na(seed))) {
    set.seed(ASSEMBLY_SEED)
    do.call(bayesnec:::expand_manec, args)
  } else {
    bayesnec:::with_averaging_seed(seed, do.call(bayesnec:::expand_manec, args))
  }
  if (length(out) == 1L) {
    # bnec() takes this branch too: a set that came down to one equation is a
    # bayesnecfit, expanded through expand_nec() rather than left as a
    # one-element model average.
    nec_args <- list(object = out[[1L]], formula = formulas[[1L]],
                     model = names(out))
    for (a in c("x_range", "resolution", "sig_val", "loo_controls")) {
      if (!is.null(call_args[[a]])) nec_args[[a]] <- call_args[[a]]
    }
    out <- do.call(bayesnec:::expand_nec, nec_args)
    class(out) <- c("bayesnecfit", "bnecfit")
  } else {
    class(out) <- c("bayesmanecfit", "bnecfit")
  }
  # expand_manec() does not carry retained_data: bnec() attaches it to the
  # completed object afterwards, so a set reassembled here loses the columns
  # that autoplot() colours by when the variable is not in the fitted formula.
  # The rule is the one c.bnecfit() uses -- carry them where every input agrees,
  # and drop them where they do not, because a set whose members saw different
  # data has no single frame to align observations against.
  retained <- Filter(Negate(is.null),
                     lapply(unname(fits), function(f) f[["retained_data"]]))
  if (length(retained) > 0L &&
      all(vapply(retained[-1], identical, logical(1), retained[[1]]))) {
    out$retained_data <- retained[[1]]
  }
  out
}

## The order is the order bnec() would have fitted in, which is the order
## check_models() returned and the manifest recorded. It decides the row order of
## mod_stats and so the order weights are reported in, and a table in the
## vignette that named its rows by position would otherwise be silently wrong.
## The elements are in the order fit_factorised_levels() gives them.
assemble_group <- function(level_fits, plan, formula_expr, data, env) {
  out <- list(fits = level_fits,
              group_var = plan$group_var,
              levels = plan$levels,
              formula = bayesnec::bayesnecformula(eval(formula_expr, env)),
              data = data,
              family = plan$family_stored,
              n = plan$n,
              weights_method = plan$weights_method,
              level_seeds = plan$level_seeds)
  class(out) <- c("bayesnecgroupfit", "bnecfit")
  out
}

## One model-averaged set from the units of an ungrouped bnec() call.
##
## `units` holds the fitted units, named by equation, in the order bnec()
## fits them; `failed` the failure records of the equations that did not fit;
## `subs` the response substitutions the units recorded.
assemble_set <- function(units, failed, mcl, data, env, call_args,
                         subs = NULL) {
  rec <- model_set_record(mcl$formula, data, mcl$family, env)
  attach_unit_records(bayesnec:::attach_bnec_record(
    bayesnec:::attach_failed_models(
      assemble_models(units, call_args, seed = unit_seed(mcl, env)),
      failed),
    rec$requested, rec$attempted, rec$excluded, subs), unname(units))
}

## One level of a call that fits the levels of a `by` column separately,
## drawn under the level's seed. Arguments as for assemble_set(), for the
## level's units only.
assemble_level <- function(units, failed, level, plan, mcl, data, env,
                           call_args, subs = NULL) {
  lf <- assemble_models(units, call_args, seed = level_seed(plan, level))
  if (length(failed)) lf <- bayesnec:::attach_failed_models(lf, failed)
  # Per level, because bnec() fits each level with its own bnec() call on
  # its own subset, with the formula without `by`, and check_models() can
  # drop different equations on different levels.
  sub_data <- data[plan$grp == level, , drop = FALSE]
  penv <- new.env(parent = env)
  assign(".plan_family", plan$family, envir = penv)
  rec <- model_set_record(strip_crf_by(mcl$formula), sub_data,
                          quote(.plan_family), penv)
  attach_unit_records(
    bayesnec:::attach_bnec_record(lf, rec$requested, rec$attempted,
                                  rec$excluded, subs),
    unname(units))
}

## Refuse units fitted under a seed other than the one bnec() would use. The
## unit file name does not include the seed, so units left by a run under
## other seeds would otherwise be reused without notice.
check_unit_seeds <- function(records, rows, target, mcl, env, plan = NULL) {
  want <- lapply(seq_len(nrow(rows)), function(i) {
    unit_seed(mcl, env, rows$level[i], plan)
  })
  have <- lapply(records, `[[`, "seed")
  bad <- !mapply(identical, have, want)
  if (any(bad)) {
    seed_text <- function(x) if (is.null(x)) "not recorded" else format(x)
    stop("units of ", target, " were not fitted under the seed bnec() uses:\n",
         paste0("  ", rows$level[bad], " ", rows$model[bad], ": seed ",
                vapply(have[bad], seed_text, ""),
                ", expected ", vapply(want[bad], seed_text, ""),
                collapse = "\n"),
         "\n  Fit them into a new GRP_UNITS directory.", call. = FALSE)
  }
  invisible(TRUE)
}

unit_path <- function(root, key, level, model) {
  bits <- c(key, if (!is.na(level)) gsub("[^A-Za-z0-9]+", "-", level) else NULL,
            if (!is.na(model)) model else NULL)
  file.path(root, paste0(paste(bits, collapse = "__"), ".rds"))
}

store_path <- function(root, key) file.path(root, paste0(key, ".rds"))

## bnec() attaches the version each equation was fitted by and the arguments
## the set was expanded with. A set assembled from units needs both: without
## them summary() names no version, and screen_models() and amend() rebuild the
## set without knowing how its weights were computed.
attach_unit_records <- function(fit, units) {
  units <- Filter(Negate(is.null), units)
  versions <- do.call(rbind, lapply(units, attr, "bnec_version"))
  fit <- bayesnec:::attach_version(fit, versions)
  bayesnec:::attach_expand_args(fit, attr(units[[1L]], "bnec_expand_args"))
}

## The same records for a set a resumed assembly kept, where it has none: each
## level of a grouped fit is given the records of its own units.
add_missing_records <- function(fit, units, levels) {
  if (inherits(fit, "bayesnecgroupfit")) {
    for (i in seq_along(fit$fits)) {
      if (is.null(attr(fit$fits[[i]], "bnec_expand_args"))) {
        fit$fits[[i]] <- attach_unit_records(
          fit$fits[[i]], units[levels == fit$levels[i]])
      }
    }
  } else if (is.null(attr(fit, "bnec_expand_args"))) {
    fit <- attach_unit_records(fit, units)
  }
  fit
}
