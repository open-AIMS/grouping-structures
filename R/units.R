## Splitting a fit call into the smallest pieces that can be run on their own,
## and running one of them.
##
## A unit is one equation of one model set, on one level where the call fits
## the levels of a `by` column separately (bnec() with `crf(..., by = )` and
## `factorise = TRUE`). That is the finest grain bayesnec supports being reassembled
## at: c.bnecfit() builds a bayesmanecfit out of separately fitted equations, and
## a bayesnecgroupfit is a plain list of per-level fits. The wall clock of the
## whole vignette then becomes the wall clock of its slowest single equation
## rather than the sum of all 189.
##
## A call this cannot decompose -- a joint refit, or a factorised hurdle fit --
## becomes one unit holding the whole call. It is still run in parallel with
## every other call; it simply does not divide any further.

## The candidate set as bnec() will actually fit it.
##
## get_priors() is the oracle rather than models() or a copy of the filtering
## rules, because it runs check_models() on the same formula, family and model
## frame that bnec() runs it on, and returns one element per surviving equation.
## It is exported, so this does not depend on an internal staying where it is.
## Reimplementing the filter here would be a second copy of a decision that
## belongs to the package, and it would be wrong the moment the package changed.
expand_model_set <- function(formula_expr, data, family_expr, prior_type_expr, env) {
  gp <- as.call(list(quote(bayesnec::get_priors), formula_expr, quote(.set_data)))
  names(gp)[2:3] <- c("object", "data")
  if (!is.null(family_expr)) gp$family <- family_expr
  if (!is.null(prior_type_expr)) gp$prior_type <- prior_type_expr
  senv <- new.env(parent = env)
  assign(".set_data", data, envir = senv)
  names(eval(gp, senv))
}

## Rewrite crf()'s model argument to a single equation, wherever crf() sits in
## the formula. The model set is read off the formula by
## get_model_from_formula(), not off a `model =` argument -- that one is
## deprecated -- so this is the only place a single-equation fit can be asked
## for.
set_crf_model <- function(e, model) {
  if (!is.call(e)) return(e)
  if (identical(as.character(e[[1L]])[1L], "crf")) {
    nms <- names(e)
    if (!is.null(nms) && "model" %in% nms) {
      e[["model"]] <- model
    } else {
      # crf(x, model, arg_to_retrieve): the model is the second argument, and
      # every call in the vignette gives it positionally.
      e[[3L]] <- model
    }
    return(e)
  }
  for (i in seq_along(e)) {
    if (!is.null(e[[i]]) && is.call(e[[i]])) e[[i]] <- set_crf_model(e[[i]], model)
  }
  e
}

## Whether a matched bnec() call has `factorise = TRUE`.
is_factorised <- function(cl, env) {
  !is.null(cl$factorise) && isTRUE(eval(cl$factorise, env))
}

## The `by` column a formula expression names in crf(), or NULL. Read as
## bayesnec reads it, from the formula without evaluating the column.
crf_by <- function(formula_expr, env) {
  bayesnec:::get_by_from_formula(
    bayesnec::bayesnecformula(eval(formula_expr, env)))
}

## Whether a matched call fits each level of a `by` column as a separate model,
## which is what this compendium divides into per-level units.
is_factorised_levels <- function(cl, fn_name, env) {
  identical(fn_name, "bnec") && is_factorised(cl, env) &&
    !is.null(crf_by(cl$formula, env))
}

## The formula expression with `by` taken out of crf(): the formula each level
## is fitted with. Works on the unevaluated expression, so that a unit's call is
## the call the vignette wrote less `by`, and for a call written before `by`
## existed, the same call. A positional `by` is found as bayesnec finds it.
strip_crf_by <- function(e) {
  if (!is.call(e)) return(e)
  if (identical(as.character(e[[1L]])[1L], "crf")) {
    positions <- e
    for (i in seq_along(e)[-1L]) positions[[i]] <- i
    at <- match.call(bayesnec:::crf, positions)$by
    return(if (is.null(at)) e else e[-at])
  }
  for (i in seq_along(e)) {
    if (!is.null(e[[i]]) && is.call(e[[i]])) e[[i]] <- strip_crf_by(e[[i]])
  }
  e
}

## The family a factorised fit by level settles on for every level, and the
## level sizes.
##
## bnec() chooses the family once from the whole response and hands the
## same one to every level, so a per-level task that let bnec() choose again
## could get a different family on a level whose response happens to look
## different. These lines mirror R/factorised_levels.R, through the same
## internals it uses. ::: is used deliberately: this is a compendium and not a
## package, R CMD check never reads it, and a parallel implementation of
## set_distribution() would be the wrong answer the moment the package changed.
group_plan <- function(cl, data, env) {
  group_var <- crf_by(cl$formula, env)
  form <- bayesnec::bayesnecformula(eval(strip_crf_by(cl$formula), env))
  grp <- factor(data[[group_var]])
  mod_dat <- stats::model.frame(form, data = data)
  link_source <- bayesnec:::family_link_source(cl$family, env = env)
  fam <- if (is.null(cl$family)) NULL else eval(cl$family, env)
  if (is.null(fam)) {
    y <- bayesnec:::retrieve_var(mod_dat, "y_var", error = TRUE)
    tr <- bayesnec:::retrieve_var(mod_dat, "trials_var")
    fam <- bayesnec:::set_distribution(y, support_integer = TRUE, trials = tr)
  }
  # Two forms of the same family are kept. bnec() hands the marked one to
  # every level's bnec() call -- the mark is what keeps validate_family() idempotent, so
  # passing it is what stops the link being reassigned per level -- and stores
  # the unmarked one on the object it returns. A unit that fitted with the
  # unmarked form would be validated a second time and could differ.
  marked <- bayesnec:::validate_family(fam, link_source = link_source)
  counts <- table(grp)
  list(group_var = group_var, levels = levels(grp),
       family = marked, family_stored = bayesnec:::unmark_family(marked),
       n = as.integer(counts[levels(grp)]), grp = grp,
       weights_method = group_weights_method(cl, env),
       level_seeds = group_seeds(cl, nlevels(grp), env))
}

## The seed of each level, as fit_factorised_levels() derives them from the
## call's `seed`, in the order of levels(). Each level fits its equations and
## draws its model average under its own seed.
##
## Without `seed`, bnec() draws the level seeds from the session's stream, so
## each array task would draw different ones; such a call is refused.
group_seeds <- function(cl, n_levels, env) {
  seed <- if (is.null(cl$seed)) NULL else eval(cl$seed, env)
  if (is.null(seed) || (length(seed) == 1L && is.na(seed))) {
    stop("a call that fits the levels of a `by` column separately needs ",
         "`seed`: without one, bnec() draws each level's seed from the ",
         "session, and no unit could reproduce it.", call. = FALSE)
  }
  bayesnec:::group_level_seeds(n_levels, seed)
}

## The seed one level's units are fitted with.
level_seed <- function(plan, level) {
  i <- match(level, plan$levels)
  if (is.na(i)) stop("no level \"", level, "\" in the plan", call. = FALSE)
  plan$level_seeds[[i]]
}

## The seed a unit's bnec() call passes: the level's seed where the call fits
## the levels of a `by` column separately, and the call's own otherwise.
unit_seed <- function(cl, env, level = NA, plan = NULL) {
  if (!is.null(plan) && !is.na(level)) return(level_seed(plan, level))
  if (is.null(cl$seed)) NULL else eval(cl$seed, env)
}

## pseudobma unless the call asked for something else, which is the rule
## a factorised fit by level applies. Recorded rather than read back off the fits, because
## the attribute expand_manec() stamps on the weight vector does not survive
## row-subsetting and is absent altogether from a level that fitted one equation.
group_weights_method <- function(cl, env) {
  lc <- if (is.null(cl$loo_controls)) NULL else eval(cl$loo_controls, env)
  if (!is.null(lc$weights$method)) lc$weights$method else "pseudobma"
}

## The units one fit call divides into. Returned as a data frame so the manifest
## is one table and an array task is one row of it.
plan_units <- function(cl, fn_name, data, env) {
  if (fn_name %in% FIT_FUNS_ON_FIT) {
    # Not an array task at all. A refit of a fit needs its prerequisite fitted
    # and assembled first, and no task in the units array can depend on another,
    # so it runs after the assembly from analysis/run_joint.R.
    stop(fn_name, "() is not divided into units and does not run in the ",
         "array; see analysis/run_joint.R.", call. = FALSE)
  }
  if (is_factorised_levels(cl, fn_name, env)) {
    plan <- group_plan(cl, data, env)
    # The family is referred to by symbol rather than spliced in as a value, so
    # that bayesnec sees the same kind of expression bnec() gives each level
    # and resolves the link the same way. See family_link_source() and #256.
    penv <- new.env(parent = env)
    assign(".plan_family", plan$family, envir = penv)
    level_formula <- strip_crf_by(cl$formula)
    do.call(rbind, lapply(plan$levels, function(lev) {
      sub <- data[plan$grp == lev, , drop = FALSE]
      data.frame(level = lev,
                 model = expand_model_set(level_formula, sub,
                                          quote(.plan_family), cl$prior_type,
                                          penv),
                 stringsAsFactors = FALSE)
    }))
  } else if (identical(fn_name, "bnec") && !is_factorised(cl, env)) {
    models <- expand_model_set(cl$formula, data, cl$family, cl$prior_type, env)
    data.frame(level = NA_character_, model = models, stringsAsFactors = FALSE)
  } else {
    # Not decomposable: a factorised hurdle fit fits two model sets of its own
    # and has no published route back from their parts. It runs whole, as one
    # task.
    data.frame(level = NA_character_, model = NA_character_,
               stringsAsFactors = FALSE)
  }
}

## Run one unit and return the fit.
##
## A joint refit is the third shape this handles. It has no units to divide into
## and no data of its own, so the call is evaluated whole with the fit it refits
## bound in; `prereq` is that fit, loaded from the store by run_joint.R.
##
## Otherwise the call is the vignette's own, with the formula's model set
## narrowed to this unit's equation. Where the call fits the levels of a `by`
## column separately, the data is also narrowed to this unit's level, `by` and
## `factorise` are removed, the family is passed explicitly, and `seed` is
## replaced by the level's seed from group_level_seeds(). That is the call
## fit_factorised_levels() makes for each level. Everything else -- chains,
## iter, warmup, adapt_delta, the priors bayesnec derives -- is left as the
## vignette wrote it.
run_unit <- function(cl, fn_name, data, env, level = NA, model = NA, plan = NULL,
                     prereq = NULL) {
  if (fn_name %in% FIT_FUNS_ON_FIT) {
    # The one substitution a joint refit needs. The call is otherwise the
    # vignette's own, and the object it names is bound to the fit the store
    # holds under the key the manifest recorded as this call's prerequisite --
    # which the vignette's own prefix cannot produce, because the prefix skips
    # every fitting call.
    jcl <- cl
    jcl[[fit_object_arg(fn_name)]] <- quote(.prereq_fit)
    jenv <- new.env(parent = env)
    assign(".prereq_fit", prereq, envir = jenv)
    return(eval(jcl, jenv))
  }
  by_level <- is_factorised_levels(cl, fn_name, env)
  if (!identical(fn_name, "bnec") || (is_factorised(cl, env) && !by_level)) {
    return(eval(cl, env))
  }
  if (by_level) {
    if (is.null(plan)) plan <- group_plan(cl, data, env)
    data <- data[plan$grp == level, , drop = FALSE]
  }
  ucl <- unit_call(cl, model, by_level,
                   seed = if (by_level) level_seed(plan, level))
  uenv <- new.env(parent = env)
  assign(".unit_data", data, envir = uenv)
  if (by_level) {
    assign(".plan_family", plan$family, envir = uenv)
    # fit_factorised_levels() seeds the session with the level's seed before
    # the level's bnec() call.
    set.seed(level_seed(plan, level))
  }
  eval(ucl, uenv)
}

## The bnec() call one unit makes, unevaluated: the vignette's matched call with
## its equation narrowed to `model`, and for a fit by level, `by` and
## `factorise` removed, the family named by symbol and `seed` set to the
## level's seed.
unit_call <- function(cl, model, by_level, seed = NULL) {
  ucl <- cl
  if (by_level) {
    stopifnot(length(seed) == 1L, is.integer(seed))
    ucl$formula <- set_crf_model(strip_crf_by(cl$formula), model)
    ucl$family <- quote(.plan_family)
    ucl$factorise <- NULL
    ucl$seed <- seed
  } else {
    ucl$formula <- set_crf_model(cl$formula, model)
  }
  ucl[[1L]] <- quote(bayesnec::bnec)
  ucl$data <- quote(.unit_data)
  ucl
}

## The candidate set as requested, as attempted, and what was dropped between.
##
## bnec() attaches this to every fit it returns, and bnec_record() is what a
## methods section reads to state the set as requested against the set as fitted.
## An assembled object would otherwise carry the record of whichever unit came
## first, whose request was one equation: a fit whose call said "all" would
## report `requested = "ecxll3"`, which is not approximately right but wrong.
##
## Four internals are used, and they are the ones bnec() itself runs in this
## order. A parallel implementation of check_models() would be the wrong answer
## the moment the package changed, and these fail loudly at assembly rather than
## silently: a rename stops the run.
model_set_record <- function(formula_expr, data, family_expr, env) {
  form <- bayesnec::bayesnecformula(eval(formula_expr, env))
  bdat <- stats::model.frame(form, data = data, run_par_checks = TRUE)
  link_source <- bayesnec:::family_link_source(family_expr, env = env)
  fam_args <- if (is.null(family_expr)) {
    list()
  } else {
    list(family = eval(family_expr, env))
  }
  family <- bayesnec:::retrieve_valid_family(fam_args, bdat,
                                             link_source = link_source)
  requested <- bayesnec:::get_model_from_formula(form)
  attempted <- suppressMessages(
    bayesnec:::check_models(requested, family, bdat, record = TRUE))
  list(requested = as.character(requested),
       attempted = as.character(attempted),
       excluded = attr(attempted, "excluded"))
}
