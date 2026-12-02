# Evidence synthesis: Bayesian network meta-analysis (with optional meta-regression)
# and leave-one-study-out validation of its predictions.

as_contrasts <- function(contrasts) {
  d <- as.data.frame(contrasts, stringsAsFactors = FALSE)
  need <- c("study", "treatment", "comparator", "estimate")
  miss <- setdiff(need, names(d))
  if (length(miss)) stop(sprintf("contrasts lack columns: %s", paste(miss, collapse = ", ")), call. = FALSE)
  if (is.null(d$se)) {
    if (is.null(d$ci_low) || is.null(d$ci_high)) stop("each contrast needs se or ci_low and ci_high", call. = FALSE)
    lev <- if (is.null(d$ci_level)) rep(0.95, nrow(d)) else ifelse(is.na(d$ci_level), 0.95, as.numeric(d$ci_level))
    d$se <- (as.numeric(d$ci_high) - as.numeric(d$ci_low)) / (2 * qnorm(1 - (1 - lev) / 2))
  }
  d$estimate <- as.numeric(d$estimate); d$se <- as.numeric(d$se)
  if (any(!is.finite(d$se) | d$se <= 0)) stop("every standard error must be positive", call. = FALSE)
  if (any(d$treatment == d$comparator)) stop("a contrast compares a treatment with itself", call. = FALSE)
  key <- paste(d$study, d$treatment, d$comparator, sep = "|")
  if (anyDuplicated(key)) stop(sprintf(
    "a study reports the same comparison twice (%s): keep one estimand per study",
    paste(unique(key[duplicated(key)]), collapse = "; ")), call. = FALSE)
  d
}

# Connected components of the treatment network, by repeated label propagation.
components <- function(d, trts) {
  comp <- setNames(seq_along(trts), trts)
  repeat {
    old <- comp
    for (i in seq_len(nrow(d))) {
      m <- min(comp[d$treatment[i]], comp[d$comparator[i]])
      comp[comp %in% c(comp[d$treatment[i]], comp[d$comparator[i]])] <- m
    }
    if (identical(old, comp)) break
  }
  split(names(comp), comp)
}

# Covariance of contrasts within a study through a shared arm: +var(arm) if the arm is on the
# same side of both contrasts, -var(arm) otherwise. Arm variance is approximated as
# se_i * se_j / 2 (equal arm variances), and random effects add tau^2 / 2 likewise.
shared_sign <- function(a1, b1, a2, b2) {
  (a1 == a2) + (b1 == b2) - (a1 == b2) - (b1 == a2)
}

nma_fit_tau <- function(y, X, d, tau) {
  n <- length(y)
  V <- matrix(0, n, n)
  for (i in seq_len(n)) for (j in seq_len(n)) {
    if (i == j) {
      V[i, j] <- d$se[i]^2 + tau^2
    } else if (d$study[i] == d$study[j]) {
      s <- shared_sign(d$treatment[i], d$comparator[i], d$treatment[j], d$comparator[j])
      V[i, j] <- s * (d$se[i] * d$se[j] + tau^2) / 2
    }
  }
  W <- solve(V)
  P <- t(X) %*% W %*% X
  Pinv <- solve(P)
  b <- Pinv %*% t(X) %*% W %*% y
  r <- y - X %*% b
  ll <- -0.5 * (as.numeric(determinant(V)$modulus) + as.numeric(determinant(P)$modulus) +
                  as.numeric(t(r) %*% W %*% r))
  list(b = drop(b), cov = Pinv, ll = ll, Q = as.numeric(t(r) %*% W %*% r))
}

# Design matrix for basic effects vs `reference`, plus an optional trial-level effect modifier.
# With a covariate x, every active-vs-reference contrast gains beta * x (one beta shared by all
# active treatments), so active-vs-active contrasts are unchanged: the standard "common
# interaction" NMA meta-regression (Dias et al., NICE TSD 3). Effects are those at x = 0.
nma_row <- function(treatment, comparator, basic, reference, x = NULL) {
  r <- setNames(numeric(length(basic)), basic)
  if (treatment != reference) r[treatment] <- 1
  if (comparator != reference) r[comparator] <- r[comparator] - 1
  if (!is.null(x)) r <- c(r, beta = x * ((comparator == reference) - (treatment == reference)))
  r
}

nma_design <- function(d, basic, reference, covariate = NULL) {
  rows <- lapply(seq_len(nrow(d)), function(i)
    nma_row(d$treatment[i], d$comparator[i], basic, reference, if (is.null(covariate)) NULL else d[[covariate]][i]))
  do.call(rbind, rows)
}

check_covariate <- function(d, covariate, reference) {
  if (is.null(covariate)) return(invisible())
  if (!(covariate %in% names(d))) stop(sprintf("contrasts lack the covariate column '%s'", covariate), call. = FALSE)
  x <- suppressWarnings(as.numeric(d[[covariate]]))
  if (any(!is.finite(x) & (d$treatment == reference | d$comparator == reference))) {
    stop(sprintf("covariate '%s' must be numeric for every contrast against the reference", covariate), call. = FALSE)
  }
  if (length(unique(x[is.finite(x)])) < 2) stop(sprintf("covariate '%s' does not vary, so its effect is not identifiable", covariate), call. = FALSE)
  per_study <- tapply(x, d$study, function(v) length(unique(v[is.finite(v)])))
  if (any(per_study > 1)) stop(sprintf("covariate '%s' must be constant within each study", covariate), call. = FALSE)
}

mixture_quantile <- function(p, w, m, s) {
  f <- function(x) sum(w * pnorm(x, m, s)) - p
  lo <- min(m - 10 * s); hi <- max(m + 10 * s)
  uniroot(f, c(lo, hi), tol = 1e-10)$root
}

#' Bayesian random-effects network meta-analysis of contrast-level data (normal likelihood).
#' Flat prior on the basic effects, half-normal prior on tau. Conditional on tau the
#' posterior is Gaussian, so the posterior is a finite mixture over a tau grid: no MCMC.
#' Returns the posterior of `target` = effect(target[1]) - effect(target[2]) and the
#' predictive distribution of that effect in a new trial, which serves as a data-driven prior.
nma_normal <- function(contrasts, reference, target, tau_prior_sd = 0.2, grid_n = 201, level = 0.95,
                       covariate = NULL, covariate_center = 0) {
  d <- as_contrasts(contrasts)
  if (!is.null(covariate)) {
    check_covariate(d, covariate, reference)
    x <- suppressWarnings(as.numeric(d[[covariate]])); x[!is.finite(x)] <- 0  # unused: no arm is the reference
    d[[covariate]] <- x - covariate_center
  }
  check_num(tau_prior_sd, "tau_prior_sd", 0, lo_open = TRUE)
  trts <- sort(unique(c(d$treatment, d$comparator)))
  if (!(reference %in% trts)) stop(sprintf("reference '%s' is not in the network", reference), call. = FALSE)
  if (length(target) != 2 || !all(target %in% trts)) {
    stop(sprintf("target must name two treatments in the network: %s", paste(trts, collapse = ", ")), call. = FALSE)
  }
  comps <- components(d, trts)
  if (length(comps) > 1) {
    stop(sprintf("the network is disconnected: %s",
                 paste(vapply(comps, paste, "", collapse = " + "), collapse = " | ")), call. = FALSE)
  }
  basic <- setdiff(trts, reference)
  X <- nma_design(d, basic, reference, covariate)
  if (qr(X)$rank < ncol(X)) stop("the effects are not identifiable from this network (and covariate)", call. = FALSE)
  y <- d$estimate
  l <- nma_row(target[1], target[2], basic, reference, if (is.null(covariate)) NULL else 0)

  taus <- seq(0, 5 * tau_prior_sd, length.out = grid_n)
  fits <- lapply(taus, function(t) nma_fit_tau(y, X, d, t))
  logpost <- vapply(fits, `[[`, 0, "ll") + dnorm(taus, 0, tau_prior_sd, log = TRUE)
  w <- exp(logpost - max(logpost)); w <- w / sum(w)
  m <- vapply(fits, function(f) sum(l * f$b), 0)
  s <- vapply(fits, function(f) sqrt(drop(t(l) %*% f$cov %*% l)), 0)
  sp <- sqrt(s^2 + taus^2)
  a <- (1 - level) / 2
  summ <- function(sd) {
    mean <- sum(w * m)
    list(mean = mean, sd = sqrt(sum(w * (sd^2 + m^2)) - mean^2),
         lower = mixture_quantile(a, w, m, sd), upper = mixture_quantile(1 - a, w, m, sd))
  }

  fe <- fits[[1]]
  df <- nrow(d) - ncol(X)
  cov_effect <- NULL
  if (!is.null(covariate)) {
    mb <- vapply(fits, function(f) f$b[["beta"]], 0); sb <- vapply(fits, function(f) sqrt(f$cov["beta", "beta"]), 0)
    mean_b <- sum(w * mb)
    cov_effect <- list(covariate = covariate, mean = mean_b, sd = sqrt(sum(w * (sb^2 + mb^2)) - mean_b^2),
                       lower = mixture_quantile(a, w, mb, sb), upper = mixture_quantile(1 - a, w, mb, sb),
                       meaning = sprintf("change in every active-vs-reference effect per unit of the covariate; results are at covariate = %g", covariate_center))
  }
  effects_vs_ref <- lapply(basic, function(k) {
    mk <- vapply(fits, function(f) f$b[k], 0)
    sk <- vapply(fits, function(f) sqrt(f$cov[k, k]), 0)
    mean <- sum(w * mk)
    list(treatment = k, mean = mean, sd = sqrt(sum(w * (sk^2 + mk^2)) - mean^2))
  })

  # Direct vs indirect evidence for the target (fixed effect), when both exist.
  is_direct <- (d$treatment == target[1] & d$comparator == target[2]) |
    (d$treatment == target[2] & d$comparator == target[1])
  split_check <- NULL
  if (any(is_direct) && !all(is_direct)) {
    dd <- d[is_direct, ]
    sgn <- ifelse(dd$treatment == target[1], 1, -1)
    wd <- 1 / dd$se^2
    direct <- list(mean = sum(wd * sgn * dd$estimate) / sum(wd), se = sqrt(1 / sum(wd)))
    rest <- d[!is_direct, ]
    rest_trts <- unique(c(rest$treatment, rest$comparator))
    if (all(target %in% rest_trts) && length(components(rest, rest_trts)) == 1) {
      ref2 <- target[2]; b2 <- setdiff(rest_trts, ref2)
      X2 <- matrix(0, nrow(rest), length(b2), dimnames = list(NULL, b2))
      for (i in seq_len(nrow(rest))) {
        if (rest$treatment[i] != ref2) X2[i, rest$treatment[i]] <- 1
        if (rest$comparator[i] != ref2) X2[i, rest$comparator[i]] <- -1
      }
      f2 <- nma_fit_tau(rest$estimate, X2, rest, 0)
      indirect <- list(mean = unname(f2$b[target[1]]), se = sqrt(f2$cov[target[1], target[1]]))
      z <- (direct$mean - indirect$mean) / sqrt(direct$se^2 + indirect$se^2)
      split_check <- list(direct = direct, indirect = indirect, z = z, p = 2 * pnorm(-abs(z)))
    } else {
      split_check <- list(direct = direct, indirect = NULL,
                          note = "no indirect evidence once the direct studies are removed")
    }
  }

  warnings <- character()
  if (df == 0) warnings <- c(warnings, paste(
    "no comparison has more than one source of evidence (df = 0), so the data say nothing about",
    "heterogeneity: the tau posterior equals its prior and the predictive interval rests on that prior"))
  if (!is.null(split_check$p) && split_check$p < 0.10) warnings <- c(warnings, sprintf(
    "direct and indirect evidence disagree (p = %.3f): check transitivity before using the prior", split_check$p))

  list(
    target = paste(target, collapse = " vs "),
    reference = reference,
    warnings = warnings,
    n_studies = length(unique(d$study)), n_contrasts = nrow(d), treatments = trts,
    posterior = summ(s),
    predictive_new_trial = summ(sp),
    tau = list(mean = sum(w * taus), median = taus[which(cumsum(w) >= 0.5)[1]],
               prior = sprintf("half-normal(sd = %g)", tau_prior_sd)),
    fixed_effect = list(mean = sum(l * fe$b), se = sqrt(drop(t(l) %*% fe$cov %*% l)),
                        Q = fe$Q, df = df, p_heterogeneity = if (df > 0) pchisq(fe$Q, df, lower.tail = FALSE) else NULL),
    effects_vs_reference = effects_vs_ref,
    covariate_effect = cov_effect,
    direct_vs_indirect = split_check,
    method = sprintf("contrast-based normal NMA; posterior over a %d-point tau grid; multi-arm covariance approximated by equal arm variances", grid_n),
    label = "EXACT"
  )
}

# --- Prior validation -----------------------------------------------------------------

#' Leave-one-study-out validation of NMA predictions. Each study is removed in turn, the
#' network is refitted on the rest (keeping the part connected to the reference), and each of
#' the removed study's contrasts is predicted with the predictive distribution for a new trial,
#' widened by the study's own standard error. Scores: z-scores, coverage of the central
#' `level` predictive interval, and the log predictive density, compared with a fixed-effect
#' predictor (heterogeneity ignored) and a vague N(0, vague_sd^2) predictor.
nma_loo <- function(contrasts, reference, tau_prior_sd = 0.2, level = 0.95, vague_sd = 1, grid_n = 101,
                    covariate = NULL, covariate_center = 0) {
  d <- as_contrasts(contrasts)
  if (!is.null(covariate)) {
    check_covariate(d, covariate, reference)
    x <- suppressWarnings(as.numeric(d[[covariate]])); x[!is.finite(x)] <- 0  # unused: no arm is the reference
    d[[covariate]] <- x - covariate_center
  }
  out <- list(); skipped <- list()
  for (s in unique(d$study)) {
    held <- d[d$study == s, ]; rest <- d[d$study != s, ]
    trts <- unique(c(rest$treatment, rest$comparator))
    if (!(reference %in% trts)) { skipped[[s]] <- "reference not in the remaining network"; next }
    comps <- components(rest, trts)
    keep <- comps[[which(vapply(comps, function(cmp) reference %in% cmp, TRUE))]]
    rest <- rest[rest$treatment %in% keep & rest$comparator %in% keep, ]
    for (i in seq_len(nrow(held))) {
      h <- held[i, ]
      if (!(h$treatment %in% keep && h$comparator %in% keep)) {
        skipped[[paste(s, h$treatment, "vs", h$comparator)]] <- "a treatment is not connected without this study"
        next
      }
      # Mixture predictive, computed directly so the density is exact.
      basic <- setdiff(keep, reference)
      cv <- covariate
      if (!is.null(cv) && length(unique(rest[[cv]][rest$treatment == reference | rest$comparator == reference])) < 2) cv <- NULL  # covariate not estimable without this study
      X <- nma_design(rest, basic, reference, cv)
      if (qr(X)$rank < ncol(X)) {
        skipped[[paste(s, h$treatment, "vs", h$comparator)]] <- "effects not identifiable without this study"
        next
      }
      l <- nma_row(h$treatment, h$comparator, basic, reference, if (is.null(cv)) NULL else h[[cv]])
      taus <- seq(0, 5 * tau_prior_sd, length.out = grid_n)
      fits <- lapply(taus, function(t) nma_fit_tau(rest$estimate, X, rest, t))
      lp <- vapply(fits, `[[`, 0, "ll") + dnorm(taus, 0, tau_prior_sd, log = TRUE)
      w <- exp(lp - max(lp)); w <- w / sum(w)
      m <- vapply(fits, function(f) sum(l * f$b), 0)
      v <- vapply(fits, function(f) drop(t(l) %*% f$cov %*% l), 0) + taus^2 + h$se^2
      mean <- sum(w * m); sd <- sqrt(sum(w * (v + m^2)) - mean^2)
      a <- (1 - level) / 2
      lo <- mixture_quantile(a, w, m, sqrt(v)); hi <- mixture_quantile(1 - a, w, m, sqrt(v))
      fe_sd <- sqrt(v[1] - taus[1]^2)
      out[[length(out) + 1]] <- data.frame(
        study = s, treatment = h$treatment, comparator = h$comparator, observed = h$estimate,
        predicted = mean, pred_sd = sd, lower = lo, upper = hi, z = (h$estimate - mean) / sd,
        covered = h$estimate >= lo & h$estimate <= hi,
        logscore_nma = log(sum(w * dnorm(h$estimate, m, sqrt(v)))),
        logscore_fixed = dnorm(h$estimate, m[1], fe_sd, log = TRUE),
        logscore_vague = dnorm(h$estimate, 0, sqrt(vague_sd^2 + h$se^2), log = TRUE),
        stringsAsFactors = FALSE)
    }
  }
  p <- do.call(rbind, out)
  if (is.null(p)) {
    return(list(predictions = data.frame(), summary = list(n_predicted = 0), skipped = skipped, label = "EXACT"))
  }
  list(
    predictions = p,
    summary = list(n_predicted = nrow(p), n_studies = length(unique(p$study)),
                   coverage = mean(p$covered), nominal = level,
                   mean_abs_z = mean(abs(p$z)), rms_z = sqrt(mean(p$z^2)),
                   mean_logscore = list(nma = mean(p$logscore_nma), fixed_effect = mean(p$logscore_fixed),
                                        vague = mean(p$logscore_vague))),
    skipped = skipped,
    covariate = covariate,
    note = "contrasts from the same held-out study are scored separately (their correlation is ignored)",
    label = "EXACT"
  )
}
