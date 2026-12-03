# Optional module: mechanistic PK/PD model for a weekly incretin (ODEs).
# Not loaded by tools.R. Load it after the core tools:
#   source("R/tools.R"); source("R/optional/pkpd.R")
#
# Per patient, with weekly subcutaneous doses into a depot:
#   dA_d/dt = -ka A_d                                   (absorption depot; + dose at each dose time)
#   dA_c/dt =  ka A_d - ke A_c                          (central amount)
#   C       =  A_c ke tau                               (dose-equivalent concentration: averages the
#                                                        weekly dose at steady state, tau = 7 days)
#   E       =  C / (EC50 + C)                           (Emax, EC50 from the dose-response fits)
#   dG/dt   =  kG (G0 (1 - Imax E) - G)                 (mean glucose, mg/dL; indirect response)
#   dH/dt   =  kH ((G - b) / a - H)                     (HbA1c, %; ADAG: G = a H + b at steady state)
# Everything is linear in Imax once C(t) is fixed, so Imax is calibrated exactly to the
# on-treatment HbA1c change at the effect week. Solved by fixed-step RK4, vectorised over patients.

pkpd_defaults <- function() list(
  arms = list(
    control = list(name = "semaglutide", half_life_days = 7, ka = 1.0, ec50 = 0.25,
                   doses = c(0.25, 0.5, 1), dose_weeks = c(0, 4, 8)),
    new = list(name = "new incretin (tirzepatide-like)", half_life_days = 5, ka = 1.5, ec50 = 1.17,
               doses = c(2.5, 5, 7.5, 10, 12.5, 15), dose_weeks = c(0, 4, 8, 12, 16, 20))),
  baseline_hba1c = 8.28, baseline_sd = 1.03, adag_slope = 28.7, adag_intercept = -46.7,
  glucose_half_life_days = 3, hba1c_half_life_days = 30,
  target_change = c(control = -1.9, new = -2.27), effect_week = 40,
  iiv_cv = c(ke = 0.2, ka = 0.3, ec50 = 0.4, imax = 0.3), dt = 0.1)

pkpd_sources <- list(
  half_life_days = "VERIFIED: labels; semaglutide about 1 week, tirzepatide about 5 days",
  ka = "CALIBRATED: time to peak 1-3 days (semaglutide label) and 8-72 h (tirzepatide label)",
  ec50 = "DERIVED: the longitudinal module's Emax fits to SUSTAIN 7 and SURPASS-2 dose-response",
  dose_schedule = "VERIFIED: SURPASS-2 methods (as in the longitudinal module)",
  adag = "VERIFIED: ADAG study (Nathan et al., Diabetes Care 2008): mean glucose = 28.7 x HbA1c - 46.7 mg/dL",
  glucose_half_life_days = "ASSUMED: mean glucose responds within days",
  hba1c_half_life_days = "ASSUMED: first-order approximation of red-cell glycation; about half of HbA1c reflects the last 30 days",
  target_change = "CALIBRATED: on-treatment week-40 change; control -1.9 (as the longitudinal module), new = control + prior mean -0.37",
  iiv_cv = "ASSUMED: between-patient coefficients of variation (log-normal)")

pkpd_params <- function(a = list()) {
  P <- pkpd_defaults()
  for (k in names(a)) {
    if (!(k %in% names(P))) stop(sprintf("unknown PK/PD parameter '%s'", k), call. = FALSE)
    P[[k]] <- if (k == "arms") modifyList(P$arms, a[[k]]) else a[[k]]
  }
  for (k in c("glucose_half_life_days", "hba1c_half_life_days", "dt", "adag_slope")) check_num(P[[k]], k, 0, lo_open = TRUE)
  for (s in P$arms) {
    if (s$half_life_days <= 0 || s$ka <= log(2) / s$half_life_days) stop("ka must exceed ke (absorption faster than elimination)", call. = FALSE)
    if (length(s$doses) != length(s$dose_weeks) || s$dose_weeks[1] != 0) stop("dose schedule must start at week 0", call. = FALSE)
  }
  if (abs(round(1 / P$dt) - 1 / P$dt) > 1e-9) stop("dt must divide one day", call. = FALSE)
  P
}

# Weekly dose amounts at weeks 0, 1, ..., n_weeks - 1 from an escalation schedule.
pkpd_doses <- function(arm, n_weeks) {
  w <- seq_len(n_weeks) - 1
  arm$doses[findInterval(w, arm$dose_weeks)]
}

#' Core solver. pars: data.frame with ke, ka, ec50, imax, H0 (one row per patient).
#' dose: matrix n x n_weeks of amounts given at day 7 * (week index). Returns C, G, H at record_days.
pkpd_solve <- function(pars, dose, record_days, P) {
  n <- nrow(pars); dt <- P$dt; steps_per_day <- round(1 / dt)
  kG <- log(2) / P$glucose_half_life_days; kH <- log(2) / P$hba1c_half_life_days
  a <- P$adag_slope; b <- P$adag_intercept
  G0 <- a * pars$H0 + b
  Ad <- numeric(n); Ac <- numeric(n); G <- G0; H <- pars$H0
  f <- function(Ad, Ac, G, H) {
    C <- Ac * pars$ke * 7; E <- C / (pars$ec50 + C)
    list(-pars$ka * Ad, pars$ka * Ad - pars$ke * Ac, kG * (G0 * (1 - pars$imax * E) - G), kH * ((G - b) / a - H))
  }
  last <- max(record_days)
  out <- list(C = matrix(NA, n, length(record_days)), G = matrix(NA, n, length(record_days)), H = matrix(NA, n, length(record_days)))
  rec <- function(day) {
    j <- which(record_days == day)
    if (length(j)) for (jj in j) { out$C[, jj] <<- Ac * pars$ke * 7; out$G[, jj] <<- G; out$H[, jj] <<- H }
  }
  for (day in 0:last) {
    if (day %% 7 == 0 && day / 7 < ncol(dose)) Ad <- Ad + dose[, day / 7 + 1]
    rec(day)
    if (day == last) break
    for (s in seq_len(steps_per_day)) {
      k1 <- f(Ad, Ac, G, H)
      k2 <- f(Ad + dt / 2 * k1[[1]], Ac + dt / 2 * k1[[2]], G + dt / 2 * k1[[3]], H + dt / 2 * k1[[4]])
      k3 <- f(Ad + dt / 2 * k2[[1]], Ac + dt / 2 * k2[[2]], G + dt / 2 * k2[[3]], H + dt / 2 * k2[[4]])
      k4 <- f(Ad + dt * k3[[1]], Ac + dt * k3[[2]], G + dt * k3[[3]], H + dt * k3[[4]])
      Ad <- Ad + dt / 6 * (k1[[1]] + 2 * k2[[1]] + 2 * k3[[1]] + k4[[1]])
      Ac <- Ac + dt / 6 * (k1[[2]] + 2 * k2[[2]] + 2 * k3[[2]] + k4[[2]])
      G <- G + dt / 6 * (k1[[3]] + 2 * k2[[3]] + 2 * k3[[3]] + k4[[3]])
      H <- H + dt / 6 * (k1[[4]] + 2 * k2[[4]] + 2 * k3[[4]] + k4[[4]])
    }
  }
  out
}

# Closed-form PK for checking the solver: superposed Bateman functions.
pkpd_pk_exact <- function(t_days, ke, ka, dose_amounts) {
  td <- 7 * (seq_along(dose_amounts) - 1)
  vapply(t_days, function(t) {
    s <- t >= td
    sum(dose_amounts[s] * ka / (ka - ke) * (exp(-ke * (t - td[s])) - exp(-ka * (t - td[s]))))
  }, 0) * ke * 7
}

pkpd_typical <- function(P, arm, imax = 1, H0 = P$baseline_hba1c) {
  s <- P$arms[[arm]]
  data.frame(ke = log(2) / s$half_life_days, ka = s$ka, ec50 = s$ec50, imax = imax, H0 = H0)
}

# Typical Imax per arm so that the on-treatment change at effect_week equals target_change.
pkpd_calibrate <- function(P) {
  d <- 7 * P$effect_week
  vapply(c("control", "new"), function(arm) {
    nw <- P$effect_week + 1
    u <- pkpd_solve(pkpd_typical(P, arm, 1), matrix(pkpd_doses(P$arms[[arm]], nw), 1), d, P)$H[1, 1] - P$baseline_hba1c
    P$target_change[[arm]] / u
  }, 0)
}

#' Mean (typical-patient) HbA1c change by week. stop_week: last dose before stopping;
#' p_miss: each dose missed independently with this probability (averaged over n_rep patients).
pkpd_trajectory <- function(P, arm, weeks, schedule = NULL, stop_week = Inf, p_miss = 0, n_rep = 1, seed = 1,
                            imax = pkpd_calibrate(P)[[arm]]) {
  s <- P$arms[[arm]]; if (!is.null(schedule)) s[names(schedule)] <- schedule
  nw <- max(weeks) + 1
  d <- pkpd_doses(s, nw); d[seq_len(nw) - 1 > stop_week] <- 0
  set.seed(seed)
  D <- matrix(d, n_rep, nw, byrow = TRUE)
  if (p_miss > 0) D <- D * (matrix(runif(n_rep * nw), n_rep) >= p_miss)
  pars <- pkpd_typical(P, arm, imax)[rep(1, n_rep), ]
  pars$ke <- log(2) / s$half_life_days; pars$ka <- s$ka; pars$ec50 <- s$ec50
  r <- pkpd_solve(pars, D, 7 * weeks, P)
  list(weeks = weeks, change = colMeans(r$H) - P$baseline_hba1c, conc = colMeans(r$C), glucose = colMeans(r$G))
}

#' Patient-level simulation with between-patient variability (log-normal) and baseline HbA1c.
pkpd_population <- function(P, arm, weeks, n = 2000, seed = 1, maintenance = NULL) {
  set.seed(seed)
  s <- P$arms[[arm]]
  if (!is.null(maintenance)) { keep <- s$doses <= maintenance; s$doses <- s$doses[keep]; s$dose_weeks <- s$dose_weeks[keep] }
  imax <- pkpd_calibrate(P)[[arm]]
  ln <- function(m, cv) m * exp(rnorm(n, -log1p(cv^2) / 2, sqrt(log1p(cv^2))))
  cv <- P$iiv_cv
  pars <- data.frame(ke = ln(log(2) / s$half_life_days, cv[["ke"]]), ka = ln(s$ka, cv[["ka"]]),
                     ec50 = ln(s$ec50, cv[["ec50"]]), imax = ln(imax, cv[["imax"]]),
                     H0 = rnorm(n, P$baseline_hba1c, P$baseline_sd))
  pars$ka <- pmax(pars$ka, pars$ke * 1.05)
  D <- matrix(pkpd_doses(s, max(weeks) + 1), n, max(weeks) + 1, byrow = TRUE)
  r <- pkpd_solve(pars, D, 7 * weeks, P)
  list(weeks = weeks, H = r$H, H0 = pars$H0, change = r$H - pars$H0)
}

# First-order time constants that best match the mechanistic mean trajectory: tau_on under the
# escalation schedule (the longitudinal module's lng_traj shape), tau_off after stopping at the
# effect week. These can replace the longitudinal module's ASSUMED tau_on and tau_off.
pkpd_implied_tau <- function(P, arm) {
  s <- P$arms[[arm]]; ew <- P$effect_week
  on <- pkpd_trajectory(P, arm, 0:ew)
  shape <- on$change / on$change[ew + 1]
  sse_on <- function(tau) sum((lng_traj(0:ew, s$dose_weeks, s$doses, s$ec50, tau) /
                                 lng_traj(ew, s$dose_weeks, s$doses, s$ec50, tau) - shape)^2)
  tau_on <- optimize(sse_on, c(0.5, 30))$minimum
  off <- pkpd_trajectory(P, arm, 0:(ew + 30), stop_week = ew - 1)
  rel <- off$change[(ew + 1):(ew + 31)] / off$change[ew + 1]
  tau_off <- optimize(function(tau) sum((exp(-(0:30) / tau) - rel)^2), c(0.5, 60))$minimum
  list(tau_on = tau_on, tau_off = tau_off,
       fit_rmse_on = sqrt(sse_on(tau_on) / (ew + 1)),
       weeks_to_half_washout = which(rel <= 0.5)[1] - 1)
}
