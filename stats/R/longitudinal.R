# --- Longitudinal design simulation ---------------------------------------------------
# Visit-level simulation of a two-arm T2D trial (new incretin vs semaglutide 1 mg) with
# dose escalation, time-dependent discontinuation, threshold-triggered rescue, drift back
# toward baseline after stopping, and retrieved dropouts; analysed as SURPASS-2 was:
#   efficacy estimand: MMRM on on-treatment, pre-rescue visits (unstructured covariance);
#   treatment-regimen estimand: ANCOVA at the primary visit with multiple imputation from
#   retrieved dropouts; jump-to-reference imputation as a sensitivity analysis.

lng_defaults <- function() list(
  visits = c(0, 4, 8, 12, 16, 20, 24, 40),
  baseline_mean = 8.28, baseline_sd = 1.03,
  control_change = -1.9,
  control_dose_weeks = c(0, 4, 8), control_doses = c(0.25, 0.5, 1), control_ec50 = 0.25,
  new_dose_weeks = c(0, 4, 8, 12, 16, 20), new_doses = c(2.5, 5, 7.5, 10, 12.5, 15), new_ec50 = 1.17,
  tau_on = 6, tau_off = 12, off_retain = 0.3,
  sd_change = 1.1, sd_resid = 0.5, rho_4wk = 0.5, baseline_slope = 0,
  p_disc = c(0.10, 0.12), escalation_hazard_ratio = 3, p_leave = 0.5,
  rescue_threshold = 9.5, rescue_from = 12, rescue_consecutive = 2, rescue_effect = -0.8)

lng_sources <- list(
  visits = "VERIFIED: SURPASS-2 Fig. 1B HbA1c visit weeks",
  baseline_mean = "VERIFIED: SURPASS-2 baseline 8.28 +/- 1.03%", baseline_sd = "VERIFIED: SURPASS-2",
  control_change = "ASSUMED: tool default; SURPASS-2 semaglutide -1.86 (treatment-regimen)",
  control_dose_weeks = "VERIFIED: SURPASS-2 methods (0.25 mg, doubled every 4 weeks to 1 mg)",
  control_doses = "VERIFIED: SURPASS-2 methods",
  control_ec50 = "DERIVED: Emax fit to SUSTAIN 7 (-1.5 at 0.5 mg, -1.8 at 1 mg)",
  new_dose_weeks = "VERIFIED: SURPASS-2 methods (2.5 mg, +2.5 mg every 4 weeks)", new_doses = "VERIFIED: SURPASS-2 methods",
  new_ec50 = "DERIVED: Emax fit to SURPASS-2 (-2.01, -2.24, -2.30 at 5, 10, 15 mg)",
  tau_on = "ASSUMED: response time constant (weeks); plateau by week 24 as in SURPASS-2 Fig. 1B",
  tau_off = "ASSUMED: time constant of the drift after stopping (weeks)",
  off_retain = "ASSUMED: share of the on-treatment effect kept long term after stopping (other therapy); as design_assurance's retain",
  sd_change = "ASSUMED: SD of change at the effect week, as used for SURPASS-2 sizing (1.1)",
  sd_resid = "ASSUMED: visit-level residual SD", rho_4wk = "ASSUMED: residual AR(1) correlation per 4 weeks",
  baseline_slope = "ASSUMED: relative change in effect per 1-point higher baseline (0 = none)",
  p_disc = "ASSUMED: by the last visit (control, new); SURPASS-2 AE discontinuation 4.1% vs 8.5% (15 mg)",
  escalation_hazard_ratio = "ASSUMED: discontinuation hazard during escalation vs after (GI events peak during escalation, SURPASS-2)",
  p_leave = "ASSUMED: share of discontinuers who leave the study (the rest are retrieved dropouts)",
  rescue_threshold = "CALIBRATED: HbA1c (%) at consecutive visits; gives rescue rates near SURPASS-2's 1.3-2.8%",
  rescue_from = "ASSUMED: earliest rescue week", rescue_consecutive = "ASSUMED",
  rescue_effect = "ASSUMED: HbA1c change from rescue therapy")

lng_params <- function(a) {
  P <- lng_defaults()
  for (k in names(a)) {
    if (!(k %in% names(P))) stop(sprintf("unknown assumption '%s'", k), call. = FALSE)
    if (!is.null(a[[k]])) P[[k]] <- as.numeric(unlist(a[[k]]))
  }
  if (P$visits[1] != 0 || is.unsorted(P$visits, strictly = TRUE) || length(P$visits) < 3) {
    stop("visits must start at 0 and increase", call. = FALSE)
  }
  for (k in c("p_disc")) if (length(P[[k]]) != 2 || any(P[[k]] < 0 | P[[k]] >= 1)) stop("p_disc must be two probabilities (control, new)", call. = FALSE)
  for (k in c("p_leave", "rho_4wk", "off_retain")) check_num(P[[k]], k, 0, 1)
  for (k in c("tau_on", "tau_off", "sd_change", "sd_resid", "baseline_sd", "escalation_hazard_ratio", "control_ec50", "new_ec50")) check_num(P[[k]], k, 0, lo_open = TRUE)
  for (s in c("control", "new")) {
    w <- P[[paste0(s, "_dose_weeks")]]; d <- P[[paste0(s, "_doses")]]
    if (length(w) != length(d) || w[1] != 0 || is.unsorted(w, strictly = TRUE) || any(d <= 0)) {
      stop(sprintf("%s dose schedule must start at week 0 with positive doses", s), call. = FALSE)
    }
  }
  P$last <- max(P$visits)
  P
}

# Fraction of the maximal on-treatment response at times t, for a dose schedule: first-order
# approach (time constant tau) to the steady state of the current dose, Emax dose-response.
lng_traj <- function(t, weeks, doses, ec50, tau) {
  f <- doses / (ec50 + doses); f <- f / f[length(f)]
  m <- numeric(length(weeks))
  for (k in seq_along(weeks)[-1]) m[k] <- f[k - 1] + (m[k - 1] - f[k - 1]) * exp(-(weeks[k] - weeks[k - 1]) / tau)
  k <- findInterval(t, weeks)
  f[k] + (m[k] - f[k]) * exp(-(t - weeks[k]) / tau)
}

lng_arm <- function(P, a) {
  pre <- if (a == 0) "control" else "new"
  list(weeks = P[[paste0(pre, "_dose_weeks")]], doses = P[[paste0(pre, "_doses")]], ec50 = P[[paste0(pre, "_ec50")]])
}
lng_h <- function(P, a, t) { s <- lng_arm(P, a); lng_traj(t, s$weeks, s$doses, s$ec50, P$tau_on) }

# Maximal responses so that the on-treatment difference at effect_week equals delta.
lng_scales <- function(P, delta, effect_week) {
  e0 <- P$control_change / lng_h(P, 0, effect_week)
  c(e0, (P$control_change + delta) / lng_h(P, 1, effect_week))
}

lng_sigma_u <- function(P) {
  rho <- P$rho_4wk^(P$last / 4)
  v <- P$sd_change^2 - 2 * P$sd_resid^2 * (1 - rho) - (P$control_change * P$baseline_slope * P$baseline_sd)^2
  if (v <= 0) stop("sd_change is too small for sd_resid and baseline_slope", call. = FALSE)
  sqrt(v)
}

# Discontinuation time: piecewise-constant hazard, raised by escalation_hazard_ratio until the
# arm's maintenance dose is reached; total probability p by the last visit.
lng_disc_time <- function(n, p, esc_end, r, last) {
  if (p == 0) return(rep(Inf, n))
  h <- -log(1 - p) / (r * esc_end + (last - esc_end))
  H <- rexp(n)
  t <- ifelse(H <= h * r * esc_end, H / (h * r), esc_end + (H - h * r * esc_end) / h)
  t[t > last] <- Inf
  t
}

lng_simulate <- function(n, delta, P, effect_week, primary_week) {
  V <- P$visits; K <- length(V)
  R <- P$rho_4wk^(abs(outer(V, V, "-")) / 4)
  L <- chol(R) * P$sd_resid
  su <- lng_sigma_u(P); S <- lng_scales(P, delta, effect_week)
  arms <- lapply(0:1, function(a) {
    B <- rnorm(n, P$baseline_mean, P$baseline_sd)
    scale <- S[a + 1] * (1 + P$baseline_slope * (B - P$baseline_mean)) + rnorm(n, 0, su)
    sched <- lng_arm(P, a)
    Td <- lng_disc_time(n, P$p_disc[a + 1], max(sched$weeks), P$escalation_hazard_ratio, P$last)
    left <- is.finite(Td) & runif(n) < P$p_leave
    h <- matrix(lng_h(P, a, V), n, K, byrow = TRUE)
    c_on <- scale * h
    hd <- lng_h(P, a, pmin(Td, P$last))
    tt <- matrix(V, n, K, byrow = TRUE)
    after <- tt > Td
    decay <- exp(-pmax(tt - Td, 0) / P$tau_off)
    c_off <- scale * hd * (P$off_retain + (1 - P$off_retain) * decay)
    trt <- ifelse(after, c_off, c_on)
    Y <- B + trt + matrix(rnorm(n * K), n, K) %*% L
    avail <- !(left & after)
    # Rescue: HbA1c at or above the threshold at rescue_consecutive consecutive post-baseline
    # visits from rescue_from on, while in the study.
    run <- rep(0, n); Tr <- rep(Inf, n)
    for (k in 2:K) {
      hit <- avail[, k] & Y[, k] >= P$rescue_threshold
      run <- ifelse(hit, run + 1, 0)
      new <- is.infinite(Tr) & V[k] >= P$rescue_from & run >= P$rescue_consecutive
      Tr[new] <- V[k]
    }
    resc <- tt > Tr
    Y <- Y + ifelse(resc, P$rescue_effect * (1 - exp(-(tt - Tr) / P$tau_on)), 0)
    list(Y = Y, arm = rep(a, n), Td = Td, Tr = Tr, left = left, avail = avail,
         eff_obs = tt <= Td & tt <= Tr, esc_disc = is.finite(Td) & Td < max(sched$weeks))
  })
  cat2 <- function(f) if (is.matrix(arms[[1]][[f]])) rbind(arms[[1]][[f]], arms[[2]][[f]]) else c(arms[[1]][[f]], arms[[2]][[f]])
  out <- setNames(lapply(names(arms[[1]]), cat2), names(arms[[1]]))
  out$kp <- match(primary_week, V); out$primary_week <- primary_week
  out
}

# MMRM, unstructured covariance, arm x visit and baseline x visit, for monotone missing data.
# Under monotone MAR the likelihood factorises into sequential regressions, which give the ML
# covariance in closed form; GLS with it gives the ML fixed effects and model-based SEs.
mmrm_monotone <- function(Yc, arm, base) {
  n <- nrow(Yc); K <- ncol(Yc)
  obs <- !is.na(Yc)
  last <- rowSums(obs)
  if (any(obs[cbind(seq_len(n), pmax(last, 1))] == FALSE & last > 0) ||
      any(vapply(seq_len(n), function(i) last[i] > 0 && !all(obs[i, seq_len(last[i])]), TRUE))) {
    stop("mmrm_monotone needs monotone missingness", call. = FALSE)
  }
  Z <- cbind(1, arm, base)
  Sig <- matrix(0, K, K)
  for (k in seq_len(K)) {
    rows <- last >= k
    X <- cbind(Z[rows, , drop = FALSE], Yc[rows, seq_len(k - 1), drop = FALSE])
    if (sum(rows) <= ncol(X) + 1) stop(sprintf("too few patients observed at visit %d", k), call. = FALSE)
    f <- .lm.fit(X, Yc[rows, k])
    s2 <- sum(f$residuals^2) / sum(rows)
    if (k == 1) { Sig[1, 1] <- s2; next }
    cc <- f$coefficients[-(1:3)]
    P <- Sig[seq_len(k - 1), seq_len(k - 1), drop = FALSE]
    Sig[k, seq_len(k - 1)] <- Sig[seq_len(k - 1), k] <- drop(cc %*% P)
    Sig[k, k] <- s2 + drop(t(cc) %*% P %*% cc)
  }
  A <- matrix(0, 3 * K, 3 * K); b <- numeric(3 * K)
  for (L in sort(unique(last[last > 0]))) {
    rows <- last == L; idx <- seq_len(3 * L)
    W <- solve(Sig[seq_len(L), seq_len(L), drop = FALSE])
    Zr <- Z[rows, , drop = FALSE]
    A[idx, idx] <- A[idx, idx] + kronecker(W, crossprod(Zr))
    b[idx] <- b[idx] + as.vector(crossprod(Zr, Yc[rows, seq_len(L), drop = FALSE] %*% W))
  }
  Vb <- solve(A); beta <- drop(Vb %*% b)
  list(beta = matrix(beta, 3, K, dimnames = list(c("intercept", "arm", "baseline"), NULL)),
       vcov = Vb, sigma = Sig, diff = beta[3 * (K - 1) + 2], se = sqrt(Vb[3 * (K - 1) + 2, 3 * (K - 1) + 2]))
}

rubin <- function(est, var) {
  M <- length(est); W <- mean(var); B <- var(est); Tv <- W + (1 + 1 / M) * B
  df <- if (B > 0) (M - 1) * (1 + W / ((1 + 1 / M) * B))^2 else Inf
  c(est = mean(est), se = sqrt(Tv), df = df)
}

ancova <- function(y, arm, base) {
  X <- cbind(1, arm, base); f <- .lm.fit(X, y)
  s2 <- sum(f$residuals^2) / (length(y) - 3)
  c(f$coefficients[2], s2 * solve(crossprod(X))[2, 2])
}

# Treatment-regimen analysis: ANCOVA at the primary visit, with patients who left the study
# imputed from retrieved dropouts of the same arm (pooled across arms with an arm term when an
# arm has fewer than min_retrieved).
mi_retrieved <- function(y, arm, base, missing, retrieved, M, min_retrieved = 10) {
  per_arm <- all(vapply(0:1, function(a) sum(retrieved & arm == a & !missing) >= min_retrieved, TRUE))
  groups <- if (per_arm) list(arm == 0, arm == 1) else list(rep(TRUE, length(y)))
  fits <- lapply(groups, function(g) {
    use <- g & retrieved & !missing
    X <- if (per_arm) cbind(1, base[use]) else cbind(1, arm[use], base[use])
    if (sum(use) <= ncol(X) + 1) return(NULL)
    f <- .lm.fit(X, y[use]); df <- sum(use) - ncol(X)
    list(coef = f$coefficients, XtXi = solve(crossprod(X)), s2 = sum(f$residuals^2) / df, df = df, g = g)
  })
  if (any(vapply(fits, is.null, TRUE))) return(c(est = NA, se = NA, df = NA))
  res <- vapply(seq_len(M), function(m) {
    yi <- y
    for (f in fits) {
      s2 <- f$s2 * f$df / rchisq(1, f$df)
      b <- f$coef + drop(t(chol(s2 * f$XtXi)) %*% rnorm(length(f$coef)))
      miss <- f$g & missing
      Xm <- if (per_arm) cbind(1, base[miss]) else cbind(1, arm[miss], base[miss])
      yi[miss] <- drop(Xm %*% b) + rnorm(sum(miss), 0, sqrt(s2))
    }
    ancova(yi, arm, base)
  }, numeric(2))
  rubin(res[1, ], res[2, ])
}

# Jump to reference (Carpenter, Roger & Kenward 2013): after the last on-treatment visit, a
# patient who left follows the control arm's mean, conditioned on their own observed visits
# through the MMRM covariance. Fixed effects are redrawn per imputation.
mi_j2r <- function(fit, Yc_eff, y, arm, base, missing, M) {
  K <- ncol(Yc_eff); last <- rowSums(!is.na(Yc_eff)); Sig <- fit$sigma
  res <- vapply(seq_len(M), function(m) {
    bd <- matrix(as.vector(fit$beta) + drop(t(chol(fit$vcov)) %*% rnorm(length(fit$beta))), 3, K)
    yi <- y
    for (L in unique(last[missing])) {
      rows <- missing & last == L
      Zr <- cbind(1, arm[rows], base[rows]); Zref <- cbind(1, 0, base[rows])
      mK <- drop(Zref %*% bd[, K])
      if (L == 0) { mu <- mK; v <- Sig[K, K] } else {
        o <- seq_len(L)
        G <- Sig[K, o, drop = FALSE] %*% solve(Sig[o, o, drop = FALSE])
        own <- Zr %*% bd[, o, drop = FALSE]
        mu <- mK + drop((Yc_eff[rows, o, drop = FALSE] - own) %*% t(G))
        v <- Sig[K, K] - drop(G %*% Sig[o, K])
      }
      yi[rows] <- mu + rnorm(sum(rows), 0, sqrt(max(v, 0)))
    }
    ancova(yi, arm, base)
  }, numeric(2))
  rubin(res[1, ], res[2, ])
}

lng_analyse <- function(d, margin, alpha, M, which = c("efficacy", "treatment_regimen", "j2r")) {
  kp <- d$kp; base0 <- d$Y[, 1]; bc <- base0 - mean(base0)
  ch <- d$Y[, 2:kp, drop = FALSE] - base0
  eff <- ch; eff[!d$eff_obs[, 2:kp, drop = FALSE]] <- NA
  out <- list()
  test <- function(est, se, df = Inf) {
    q <- if (is.finite(df)) qt(1 - alpha, df) else qnorm(1 - alpha)
    ni <- isTRUE((est - margin) / se < -q); sup <- ni && isTRUE(est / se < -q)
    c(hba1c_ni = ni, hba1c_sup = sup, est = est, se = se)
  }
  fit <- NULL
  if (any(c("efficacy", "j2r") %in% which)) {
    fit <- tryCatch(mmrm_monotone(eff, d$arm, bc), error = function(e) NULL)
    if ("efficacy" %in% which) out$efficacy <- if (is.null(fit)) c(hba1c_ni = FALSE, hba1c_sup = FALSE, est = NA, se = NA) else test(fit$diff, fit$se)
  }
  y <- ch[, ncol(ch)]; missing <- !d$avail[, kp]; y[missing] <- NA
  if ("treatment_regimen" %in% which) {
    r <- tryCatch(mi_retrieved(y, d$arm, bc, missing, retrieved = d$Td <= d$primary_week & !d$left, M),
                  error = function(e) c(est = NA, se = NA, df = NA))  # e.g. retrieved dropouts in one arm only
    out$treatment_regimen <- if (is.na(r["est"])) c(hba1c_ni = FALSE, hba1c_sup = FALSE, est = NA, se = NA) else test(r["est"], r["se"], r["df"])
  }
  if ("j2r" %in% which) {
    out$treatment_regimen_j2r <- if (is.null(fit)) c(hba1c_ni = FALSE, hba1c_sup = FALSE, est = NA, se = NA) else {
      r <- mi_j2r(fit, eff, y, d$arm, bc, missing, M); test(r["est"], r["se"], r["df"]) }
  }
  out
}

# True estimands at a given effect, from a large simulated population with no missing data.
lng_truth <- function(delta, P, effect_week, primary_week, n = 1e5, seed = 99) {
  old <- if (exists(".Random.seed", globalenv())) get(".Random.seed", globalenv()) else NULL
  set.seed(seed); d <- lng_simulate(n, delta, P, effect_week, primary_week)
  if (!is.null(old)) assign(".Random.seed", old, globalenv())
  ch <- d$Y[, d$kp] - d$Y[, 1]
  eff <- diff(lng_scales(P, delta, effect_week) * c(lng_h(P, 0, primary_week), lng_h(P, 1, primary_week)))
  list(efficacy = eff, treatment_regimen = mean(ch[d$arm == 1]) - mean(ch[d$arm == 0]))
}

#' Longitudinal assurance or power for HbA1c non-inferiority then superiority, at
#' primary_week, under both estimands, with null scenarios at the margin for each.
design_longitudinal <- function(n_per_arm, margin = 0.3, alpha = 0.025, true_effect = NULL,
                                prior_mean = NULL, prior_sd = NULL, prior_weight = 1, vague_mean = 0, vague_sd = 1,
                                primary_week = 40, effect_week = 40, n_imputations = 10, n_sim = 1000, seed = 1,
                                null_scenarios = TRUE, ...) {
  check_num(n_per_arm, "n_per_arm", 20, 5000); check_num(margin, "margin", 0); check_prob(alpha, "alpha")
  check_num(n_sim, "n_sim", 50, 20000); check_num(n_imputations, "n_imputations", 2, 100); check_num(prior_weight, "prior_weight", 0, 1)
  if (is.null(true_effect) == is.null(prior_mean)) stop("give exactly one of true_effect or a prior", call. = FALSE)
  if (!is.null(prior_mean) && (is.null(prior_sd) || prior_sd <= 0)) stop("a prior needs prior_sd > 0", call. = FALSE)
  P <- lng_params(list(...))
  if (!(primary_week %in% P$visits[-1])) stop(sprintf("primary_week must be a post-baseline visit: %s", paste(P$visits[-1], collapse = ", ")), call. = FALSE)
  check_num(effect_week, "effect_week", 0, lo_open = TRUE)
  n <- round(n_per_arm); M <- round(n_imputations)
  set.seed(seed)
  deltas <- if (!is.null(true_effect)) rep(true_effect, n_sim) else
    ifelse(runif(n_sim) < prior_weight, rnorm(n_sim, prior_mean, prior_sd), rnorm(n_sim, vague_mean, vague_sd))
  events <- matrix(0, n_sim, 8, dimnames = list(NULL, c("disc_control", "disc_new", "esc_share_new", "rescue_control",
                                                       "rescue_new", "left_study", "retrieved", "missing_primary")))
  hits <- list(efficacy = NULL, treatment_regimen = NULL, treatment_regimen_j2r = NULL); ests <- hits
  for (s in seq_len(n_sim)) {
    d <- lng_simulate(n, deltas[s], P, effect_week, primary_week)
    a <- lng_analyse(d, margin, alpha, M)
    for (k in names(a)) { hits[[k]] <- rbind(hits[[k]], a[[k]][1:2]); ests[[k]] <- rbind(ests[[k]], a[[k]][3:4]) }
    pw <- d$Td <= primary_week
    events[s, ] <- c(mean(pw[d$arm == 0]), mean(pw[d$arm == 1]),
                     sum(d$esc_disc & pw & d$arm == 1) / max(1, sum(pw & d$arm == 1)),
                     mean(d$Tr[d$arm == 0] <= primary_week), mean(d$Tr[d$arm == 1] <= primary_week),
                     mean(d$left & pw), mean(!d$left & pw), mean(!d$avail[, d$kp]))
  }
  mc <- function(p) sqrt(p * (1 - p) / n_sim)
  summ <- function(h) lapply(setNames(colnames(h), colnames(h)), function(k) list(p = mean(h[, k]), mc_se = mc(mean(h[, k]))))
  results <- lapply(hits, summ)
  not_estimable <- lapply(ests, function(e) mean(is.na(e[, 1])))  # counted as failures to show success
  mean_delta <- if (is.null(true_effect)) prior_weight * prior_mean + (1 - prior_weight) * vague_mean else true_effect
  truth <- lng_truth(mean_delta, P, effect_week, primary_week)
  bias <- lapply(ests, function(e) if (is.null(true_effect)) NULL else list(mean_estimate = mean(e[, 1], na.rm = TRUE),
                                                                      mean_se = mean(e[, 2], na.rm = TRUE), sd_estimate = sd(e[, 1], na.rm = TRUE)))

  null <- NULL
  if (null_scenarios) {
    # Efficacy: on-treatment difference at primary_week equals the margin (linear in delta).
    h0 <- lng_h(P, 0, primary_week); h1 <- lng_h(P, 1, primary_week)
    S0 <- lng_scales(P, 0, effect_week)
    d_eff <- (margin - (S0[2] * h1 - S0[1] * h0)) / (h1 / lng_h(P, 1, effect_week))
    d_tr <- uniroot(function(x) lng_truth(x, P, effect_week, primary_week, n = 5e4)$treatment_regimen - margin,
                    c(margin - 1, margin + 3), tol = 1e-4)$root
    run_null <- function(delta, which) {
      h <- NULL
      for (s in seq_len(n_sim)) {
        a <- lng_analyse(lng_simulate(n, delta, P, effect_week, primary_week), margin, alpha, M, which)
        h <- rbind(h, vapply(a, function(x) x[["hba1c_ni"]] == 1, TRUE))
      }
      colMeans(h)
    }
    ne <- run_null(d_eff, "efficacy"); nt <- run_null(d_tr, c("treatment_regimen", "j2r"))
    mk <- function(est, analysis, delta, p) list(estimand = est, analysis = analysis, efficacy_effect = delta,
                                                 type1_hba1c_ni = unname(p), mc_se = mc(p), controls_alpha = unname(p <= alpha + 3 * mc(p)))
    null <- list(mk("efficacy", "MMRM", d_eff, ne["efficacy"]),
                 mk("treatment_regimen", "MI from retrieved dropouts", d_tr, nt["treatment_regimen"]),
                 mk("treatment_regimen", "jump to reference (sensitivity)", d_tr, nt["treatment_regimen_j2r"]))
  }
  list(n_per_arm = n, margin = margin, alpha_one_sided = alpha, primary_week = primary_week, effect_week = effect_week,
       quantity = if (is.null(true_effect)) "assurance (probability of success averaged over the prior)" else "power",
       effect = if (is.null(true_effect)) list(type = "prior", prior_mean = prior_mean, prior_sd = prior_sd, prior_weight = prior_weight)
                else list(type = "fixed", efficacy_at_effect_week = true_effect),
       true_estimands_at_mean_effect = truth,
       results = results, estimates = bias, not_estimable = not_estimable,
       intercurrent_events = as.list(colMeans(events)),
       null_scenarios = null,
       assumptions = P[setdiff(names(P), "last")], sources = lng_sources,
       analyses = c(efficacy = "MMRM, unstructured covariance, arm x visit, baseline x visit; on-treatment visits before rescue",
                    treatment_regimen = "ANCOVA at the primary visit; patients who left imputed from retrieved dropouts of the same arm (Rubin's rules)",
                    treatment_regimen_j2r = "ANCOVA with jump-to-reference imputation from the MMRM (sensitivity)"),
       n_sim = n_sim, n_imputations = M, seed = seed, label = "ESTIMATED")
}
