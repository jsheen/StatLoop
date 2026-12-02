# Registry tools: validated statistics the agent may parameterize but never write.
# Each function is pure (no I/O) so it can be unit-tested without the API layer.

check_prob <- function(x, name) {
  if (!is.numeric(x) || length(x) != 1 || is.na(x) || x <= 0 || x >= 1) {
    stop(sprintf("%s must be a single number strictly between 0 and 1", name), call. = FALSE)
  }
}

check_n <- function(n) {
  if (!is.numeric(n) || length(n) != 1 || is.na(n) || n < 1 || n != round(n) || n > 2000) {
    stop("n must be a whole number between 1 and 2000", call. = FALSE)
  }
}

#' Per-arm sample size for comparing two proportions.
#' One-sided pooled z-test, normal approximation.
two_prop_sample_size <- function(p0, p1, alpha = 0.025, power = 0.8) {
  check_prob(p0, "p0"); check_prob(p1, "p1")
  check_prob(alpha, "alpha"); check_prob(power, "power")
  if (p1 == p0) stop("p1 must differ from p0", call. = FALSE)
  pbar <- (p0 + p1) / 2
  num <- qnorm(1 - alpha) * sqrt(2 * pbar * (1 - pbar)) +
    qnorm(power) * sqrt(p0 * (1 - p0) + p1 * (1 - p1))
  n <- num^2 / (p1 - p0)^2
  list(
    n_per_arm_exact = n,
    n_per_arm = ceiling(n),
    method = "one-sided pooled z-test, normal approximation",
    label = "EXACT"
  )
}

# Rejection region of the one-sided pooled z-test, as an (n+1) x (n+1) 0/1 matrix
# indexed by [x0 + 1, x1 + 1] (control and treatment responders).
rejection_region <- function(n, alpha) {
  x0 <- matrix(0:n, n + 1, n + 1)
  x1 <- t(x0)
  ph <- (x0 + x1) / (2 * n)
  se <- sqrt(ph * (1 - ph) * 2 / n)
  z <- ifelse(se > 0, (x1 - x0) / n / se, 0)
  (z > qnorm(1 - alpha)) * 1
}

#' Exact type I error of the pooled z-test with n per arm, by enumerating every
#' outcome instead of simulating. Returns alpha at p (if given) and its maximum
#' over a grid of common null response rates.
exact_type1_error <- function(n, alpha = 0.025, p = NULL, grid_step = 0.005) {
  check_n(n); check_prob(alpha, "alpha")
  if (!is.null(p)) check_prob(p, "p")
  R <- rejection_region(n, alpha)
  size_at <- function(q) {
    d <- dbinom(0:n, n, q)
    as.numeric(t(d) %*% R %*% d)
  }
  grid <- seq(grid_step, 1 - grid_step, by = grid_step)
  sizes <- vapply(grid, size_at, numeric(1))
  i <- which.max(sizes)
  list(
    n_per_arm = n,
    nominal_alpha = alpha,
    p = p,
    alpha_at_p = if (is.null(p)) NULL else size_at(p),
    sup_alpha = sizes[i],
    sup_at_p = grid[i],
    controls_alpha = sizes[i] <= alpha,
    grid_step = grid_step,
    label = "EXACT"
  )
}

# ---------------------------------------------------------------------------------------
# Type 2 diabetes use case: non-inferiority sizing, evidence synthesis, design simulation,
# and multiplicity checks. Convention: for HbA1c and body weight, lower is better, and an
# effect is (new - control). For time in range (TIR), higher is better.
# ---------------------------------------------------------------------------------------

check_num <- function(x, name, lo = -Inf, hi = Inf, lo_open = FALSE, hi_open = FALSE) {
  ok <- is.numeric(x) && length(x) == 1 && !is.na(x) &&
    (if (lo_open) x > lo else x >= lo) && (if (hi_open) x < hi else x <= hi)
  if (!ok) stop(sprintf("%s must be a single number in %s%s, %s%s", name,
                        if (lo_open) "(" else "[", lo, hi, if (hi_open) ")" else "]"), call. = FALSE)
}

#' Per-arm sample size for a non-inferiority (or superiority, margin = 0) comparison of
#' means, lower is better. H0: new - control >= margin. Normal approximation:
#'   n_control = (z_{1-alpha} + z_{power})^2 * sd^2 * (1 + 1/ratio) / (margin - true_diff)^2
#' Randomized n inflates the evaluable n by 1 / (1 - dropout).
ni_sample_size <- function(margin, sd, true_diff = 0, alpha = 0.025, power = 0.9,
                           dropout = 0, ratio = 1, stated_n_per_arm = NULL) {
  check_num(margin, "margin", 0); check_num(sd, "sd", 0, lo_open = TRUE)
  check_num(true_diff, "true_diff"); check_prob(alpha, "alpha"); check_prob(power, "power")
  check_num(dropout, "dropout", 0, 0.9, hi_open = TRUE); check_num(ratio, "ratio", 0, lo_open = TRUE)
  if (true_diff >= margin) stop("true_diff must be below the margin (lower is better)", call. = FALSE)
  z <- qnorm(1 - alpha) + qnorm(power)
  n_c <- z^2 * sd^2 * (1 + 1 / ratio) / (margin - true_diff)^2
  out <- list(
    evaluable_control_exact = n_c,
    evaluable_per_arm = list(control = ceiling(n_c), new = ceiling(ratio * n_c)),
    randomized_per_arm = list(control = ceiling(n_c / (1 - dropout)), new = ceiling(ratio * n_c / (1 - dropout))),
    method = "normal approximation, one-sided test of H0: new - control >= margin",
    label = "EXACT"
  )
  if (!is.null(stated_n_per_arm)) {
    check_num(stated_n_per_arm, "stated_n_per_arm", 1)
    req <- out$randomized_per_arm$control
    out$stated_n_per_arm <- stated_n_per_arm
    out$relative_difference <- (stated_n_per_arm - req) / req
    out$stated_is_sufficient <- stated_n_per_arm >= req * 0.99
  }
  out
}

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

# --- Design simulation ----------------------------------------------------------------

# Patient-level model, per arm a (0 = control, 1 = new):
#   status: discontinued study drug (prob p_disc[a]); otherwise rescued (p_rescue[a]) or on
#   treatment. Discontinuers keep a fraction `retain` of the on-treatment mean change;
#   rescued patients get the on-treatment change plus the rescue effect.
#   Some discontinuers leave the study (prob p_missing_given_disc): their outcome is missing.
# Estimands:
#   efficacy: on-treatment effect without rescue (analysed in on-treatment, non-rescued patients)
#   treatment_regimen: effect regardless of discontinuation and rescue, estimated by
#   stratifying on status and using retrieved discontinuers for the discontinued stratum.
arm_means <- function(mu, p_disc, p_rescue, retain, rescue_shift) {
  pi_d <- p_disc; pi_r <- (1 - p_disc) * p_rescue; pi_o <- 1 - pi_d - pi_r
  mu * (pi_o + pi_r + pi_d * retain) + rescue_shift * pi_r
}

est_efficacy <- function(y, ok) {
  n <- sum(ok); if (n < 2) return(c(NA, NA))
  c(mean(y[ok]), var(y[ok]) / n)
}

est_regimen <- function(y, status, observed) {
  n <- length(y); m <- 0; v <- 0; parts <- list()
  for (s in c("on", "rescued", "disc")) {
    pi_s <- mean(status == s)
    if (pi_s == 0) next
    idx <- status == s & observed
    if (sum(idx) < 2) return(c(NA, NA))
    ys <- y[idx]
    parts[[s]] <- c(pi_s, mean(ys))
    m <- m + pi_s * mean(ys)
    v <- v + pi_s^2 * var(ys) / sum(idx)
  }
  v <- v + sum(vapply(parts, function(p) p[1] * (p[2] - m)^2, 0)) / n
  c(m, v)
}

simulate_trial <- function(n, delta, P) {
  out <- list()
  arm_data <- lapply(0:1, function(a) {
    status <- sample(c("disc", "rescued", "on"), n, replace = TRUE,
                     prob = c(P$p_disc[a + 1], (1 - P$p_disc[a + 1]) * P$p_rescue[a + 1],
                              (1 - P$p_disc[a + 1]) * (1 - P$p_rescue[a + 1])))
    e <- matrix(rnorm(3 * n), n, 3) %*% P$chol
    mu <- c(P$hba1c_control, P$weight_control, P$tir_control) +
      a * c(delta, P$weight_effect, P$tir_effect)
    keep <- ifelse(status == "disc", P$retain, 1)
    resc <- status == "rescued"
    y <- cbind(
      hba1c = mu[1] * keep + resc * P$rescue_hba1c + e[, 1] * P$sd_hba1c,
      weight = mu[2] * keep + e[, 2] * P$sd_weight,
      tir = mu[3] * keep + resc * P$rescue_tir + e[, 3] * P$sd_tir
    )
    observed <- !(status == "disc" & runif(n) < P$p_missing_given_disc)
    cgm <- runif(n) < P$cgm_fraction
    list(status = status, y = y, observed = observed, cgm = cgm)
  })
  for (est in c("efficacy", "treatment_regimen")) {
    res <- list()
    for (ep in c("hba1c", "weight", "tir")) {
      e2 <- lapply(arm_data, function(A) {
        use <- if (ep == "tir") A$cgm else rep(TRUE, length(A$status))
        if (est == "efficacy") est_efficacy(A$y[, ep], use & A$status == "on" & A$observed)
        else est_regimen(A$y[use, ep], A$status[use], A$observed[use])
      })
      res[[ep]] <- c(diff = e2[[2]][1] - e2[[1]][1], se = sqrt(e2[[2]][2] + e2[[1]][2]))
    }
    out[[est]] <- res
  }
  out
}

test_hierarchy <- function(r, margin, alpha, hierarchy) {
  z <- qnorm(1 - alpha)
  pass <- unname(c(
    (r$hba1c["diff"] - margin) / r$hba1c["se"] < -z,
    r$hba1c["diff"] / r$hba1c["se"] < -z,
    r$weight["diff"] / r$weight["se"] < -z,
    r$tir["diff"] / r$tir["se"] > z
  ))
  names(pass) <- c("hba1c_ni", "hba1c_sup", "weight_sup", "tir_sup")
  pass[is.na(pass)] <- FALSE
  out <- setNames(logical(length(hierarchy)), hierarchy); gate <- TRUE
  for (h in hierarchy) { gate <- gate && pass[[h]]; out[h] <- gate }
  out
}

design_params <- function(a) {
  d <- list(sd_hba1c = 1.1, hba1c_control = -1.9, p_disc = c(0.10, 0.12), p_rescue = c(0.03, 0.02),
            p_missing_given_disc = 0.5, retain = 0.3, rescue_hba1c = -0.5,
            weight_control = -5.7, weight_effect = -3, sd_weight = 5,
            tir_control = 15, tir_effect = 5, sd_tir = 15, rescue_tir = 5, cgm_fraction = 1,
            rho_hba1c_weight = 0.2, rho_hba1c_tir = -0.5)
  for (k in names(a)) if (!is.null(a[[k]])) d[[k]] <- a[[k]]
  for (k in c("p_disc", "p_rescue")) {
    if (length(d[[k]]) != 2 || any(d[[k]] < 0 | d[[k]] >= 1)) stop(sprintf("%s must be two probabilities (control, new)", k), call. = FALSE)
  }
  for (k in c("p_missing_given_disc", "retain", "cgm_fraction")) check_num(d[[k]], k, 0, 1)
  if (d$cgm_fraction == 0) stop("cgm_fraction must be above 0", call. = FALSE)
  R <- diag(3); R[1, 2] <- R[2, 1] <- d$rho_hba1c_weight; R[1, 3] <- R[3, 1] <- d$rho_hba1c_tir
  ev <- eigen(R, symmetric = TRUE, only.values = TRUE)$values
  if (min(ev) <= 0) stop("the correlations do not form a valid correlation matrix", call. = FALSE)
  d$chol <- chol(R)
  d
}

#' Simulate a two-arm T2D trial (new vs active control) under both estimands.
#' Either `true_effect` (efficacy-estimand HbA1c difference, new - control) gives power, or a
#' prior (normal, optionally mixed with a vague component) gives assurance. A null scenario
#' at the non-inferiority boundary is always run for each estimand.
design_assurance <- function(n_per_arm, margin = 0.3, alpha = 0.025, true_effect = NULL,
                             prior_mean = NULL, prior_sd = NULL, prior_weight = 1, vague_mean = 0, vague_sd = 1,
                             hierarchy = c("hba1c_ni", "hba1c_sup", "weight_sup", "tir_sup"),
                             n_sim = 2000, seed = 1, ...) {
  check_num(n_per_arm, "n_per_arm", 20, 5000); check_num(margin, "margin", 0); check_prob(alpha, "alpha")
  check_num(n_sim, "n_sim", 200, 20000); check_num(prior_weight, "prior_weight", 0, 1)
  allowed <- c("hba1c_ni", "hba1c_sup", "weight_sup", "tir_sup")
  if (!length(hierarchy) || any(!hierarchy %in% allowed) || anyDuplicated(hierarchy)) {
    stop(sprintf("hierarchy must be distinct hypotheses from: %s", paste(allowed, collapse = ", ")), call. = FALSE)
  }
  if (is.null(true_effect) == is.null(prior_mean)) stop("give exactly one of true_effect or a prior", call. = FALSE)
  if (!is.null(prior_mean) && (is.null(prior_sd) || prior_sd <= 0)) stop("a prior needs prior_sd > 0", call. = FALSE)
  P <- design_params(list(...))
  n_per_arm <- round(n_per_arm)
  set.seed(seed)

  # Treatment-regimen effect implied by an efficacy-estimand effect (analytic, from the model).
  tr_effect <- function(delta) {
    m <- function(a, mu) arm_means(mu, P$p_disc[a], P$p_rescue[a], P$retain, P$rescue_hba1c)
    m(2, P$hba1c_control + delta) - m(1, P$hba1c_control)
  }
  slope <- tr_effect(1) - tr_effect(0)
  boundary <- c(efficacy = margin, treatment_regimen = (margin - tr_effect(0)) / slope)

  run <- function(deltas, hier = hierarchy) {
    hits <- list(efficacy = NULL, treatment_regimen = NULL)
    for (b in seq_along(deltas)) {
      r <- simulate_trial(n_per_arm, deltas[b], P)
      for (est in names(hits)) hits[[est]] <- rbind(hits[[est]], test_hierarchy(r[[est]], margin, alpha, hier))
    }
    hits
  }

  if (!is.null(true_effect)) {
    deltas <- rep(true_effect, n_sim); comp <- rep(1L, n_sim)
  } else {
    comp <- ifelse(runif(n_sim) < prior_weight, 1L, 2L)
    deltas <- ifelse(comp == 1L, rnorm(n_sim, prior_mean, prior_sd), rnorm(n_sim, vague_mean, vague_sd))
  }
  hits <- run(deltas)
  mc <- function(p) sqrt(p * (1 - p) / n_sim)
  summarise <- function(h) lapply(setNames(colnames(h), colnames(h)), function(k) list(p = mean(h[, k]), mc_se = mc(mean(h[, k]))))
  results <- lapply(hits, summarise)
  by_component <- NULL
  if (is.null(true_effect)) {
    by_component <- lapply(hits, function(h) list(
      informative = as.list(colMeans(h[comp == 1L, , drop = FALSE])),
      vague = if (any(comp == 2L)) as.list(colMeans(h[comp == 2L, , drop = FALSE])) else NULL))
  }

  # Null scenarios: the true effect sits on the NI boundary of each estimand in turn.
  null <- lapply(names(boundary), function(est) {
    h <- run(rep(boundary[[est]], n_sim), "hba1c_ni")[[est]][, "hba1c_ni"]
    p <- mean(h)
    list(estimand = est, efficacy_effect_at_boundary = boundary[[est]], type1_hba1c_ni = p, mc_se = mc(p),
         controls_alpha = p <= alpha + 3 * mc(p))
  })

  list(
    n_per_arm = n_per_arm, margin = margin, alpha_one_sided = alpha, hierarchy = hierarchy,
    effect = if (!is.null(true_effect)) list(type = "fixed", efficacy = true_effect, treatment_regimen = tr_effect(true_effect))
             else list(type = "prior", prior_mean = prior_mean, prior_sd = prior_sd, prior_weight = prior_weight,
                       vague_mean = vague_mean, vague_sd = vague_sd,
                       treatment_regimen_at_prior_mean = tr_effect(prior_mean)),
    quantity = if (is.null(true_effect)) "assurance (probability of success averaged over the prior)" else "power",
    results = results, by_component = by_component, null_scenarios = null,
    assumptions = P[setdiff(names(P), "chol")],
    n_sim = n_sim, seed = seed,
    label = "ESTIMATED"
  )
}

# --- Multiplicity ---------------------------------------------------------------------

graph_reject <- function(p, w, G, alpha) {
  J <- seq_along(p); rej <- logical(length(p))
  repeat {
    cand <- J[p[J] <= w[J] * alpha]
    if (!length(cand)) break
    j <- cand[1]; rej[j] <- TRUE
    rest <- setdiff(J, j)
    w2 <- w; G2 <- G
    for (l in rest) {
      w2[l] <- w[l] + w[j] * G[j, l]
      for (k in rest) if (l != k) {
        den <- 1 - G[l, j] * G[j, l]
        G2[l, k] <- if (den > 0) (G[l, k] + G[l, j] * G[j, k]) / den else 0
      }
    }
    w <- w2; G <- G2; w[j] <- 0; J <- rest
  }
  rej
}

#' Check a graphical multiple-testing procedure (Bretz et al. 2009). The structure check is
#' exact: a graph with non-negative weights summing to at most 1 and transition rows summing
#' to at most 1 (zero diagonal) controls the familywise error rate in the strong sense.
#' The FWER is also estimated by simulation over every configuration of true nulls, with
#' false hypotheses set far from the null, so an invalid graph shows its actual inflation.
graph_check <- function(hypotheses, weights, transitions, alpha = 0.025, corr = NULL, n_sim = 10000, seed = 1) {
  k <- length(hypotheses)
  as_mat <- function(x) if (is.matrix(x)) matrix(as.numeric(x), nrow(x), ncol(x))
                       else matrix(as.numeric(unlist(x)), length(x), byrow = TRUE)
  w <- as.numeric(weights)
  if (k < 1 || k > 8 || length(w) != k) stop("give 1 to 8 hypotheses, with one weight each", call. = FALSE)
  if (length(unlist(transitions)) != k * k) stop("transitions must be a k x k matrix", call. = FALSE)
  G <- as_mat(transitions)
  check_prob(alpha, "alpha")
  problems <- character()
  if (any(w < 0)) problems <- c(problems, "negative initial weights")
  if (sum(w) > 1 + 1e-9) problems <- c(problems, sprintf("initial weights sum to %.3g > 1", sum(w)))
  if (any(G < 0)) problems <- c(problems, "negative transition weights")
  if (any(abs(diag(G)) > 1e-12)) problems <- c(problems, "a hypothesis passes weight to itself")
  rs <- rowSums(G)
  for (i in which(rs > 1 + 1e-9)) problems <- c(problems, sprintf("%s passes total weight %.3g > 1", hypotheses[i], rs[i]))
  R <- if (is.null(corr)) diag(k) else as_mat(corr)
  set.seed(seed)
  Z <- matrix(rnorm(n_sim * k), n_sim, k) %*% chol(R)
  configs <- as.matrix(expand.grid(rep(list(c(TRUE, FALSE)), k)))[-2^k, , drop = FALSE]  # TRUE = null true
  configs <- configs[rowSums(configs) > 0, , drop = FALSE]
  fwer <- apply(configs, 1, function(true_null) {
    shift <- ifelse(true_null, 0, 10)
    mean(vapply(seq_len(n_sim), function(i) {
      p <- pnorm(Z[i, ] + shift, lower.tail = FALSE)
      any(graph_reject(p, w, G, alpha) & true_null)
    }, logical(1)))
  })
  worst <- which.max(fwer)
  list(
    valid_structure = length(problems) == 0, problems = problems,
    max_fwer = fwer[worst], mc_se = sqrt(fwer[worst] * (1 - fwer[worst]) / n_sim),
    worst_true_nulls = hypotheses[configs[worst, ]],
    controls_fwer = length(problems) == 0,
    alpha = alpha, n_sim = n_sim,
    note = "max_fwer is the largest of several Monte Carlo estimates, so it runs slightly high; the structure check is the guarantee",
    label = if (length(problems)) "ESTIMATED" else "EXACT"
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
