# Longitudinal design: each component checked against a closed form, a known property, or
# a direct comparison with a standard method.

test_that("dose-response trajectory: Emax fits reproduce the published dose ratios", {
  f <- function(d, ec50) d / (ec50 + d)
  expect_equal(f(5, 1.17) / f(15, 1.17), 2.01 / 2.30, tolerance = 0.01)   # SURPASS-2
  expect_equal(f(10, 1.17) / f(15, 1.17), 2.24 / 2.30, tolerance = 0.015)
  expect_equal(f(0.5, 0.25) / f(1, 0.25), 1.5 / 1.8, tolerance = 0.01)    # SUSTAIN 7
  P <- lng_params(list())
  h <- lng_h(P, 1, c(0, 20, 200))
  expect_equal(h[1], 0); expect_lt(h[2], 1); expect_equal(h[3], 1, tolerance = 1e-6)
  # A single dose from week 0 is the first-order curve 1 - exp(-t / tau).
  expect_equal(lng_traj(c(3, 10), 0, 1, 1, 6), 1 - exp(-c(3, 10) / 6))
})

test_that("discontinuation hazard gives the stated probability and escalation share", {
  set.seed(1)
  t <- lng_disc_time(2e5, 0.12, 20, 3, 40)
  expect_equal(mean(is.finite(t)), 0.12, tolerance = 0.01)
  h <- -log(0.88) / (3 * 20 + 20)
  expect_equal(mean(t[is.finite(t)] < 20), (1 - exp(-3 * h * 20)) / 0.12, tolerance = 0.01)
})

test_that("MMRM equals per-visit ANCOVA with complete data", {
  set.seed(2); n <- 300
  arm <- rep(0:1, each = n / 2); base <- rnorm(n)
  Y <- cbind(1 + 0.5 * base - 0.3 * arm, 2 + 0.4 * base - 0.6 * arm, 3 + 0.3 * base - 0.9 * arm) +
    matrix(rnorm(3 * n), n) %*% chol(matrix(c(1, .6, .4, .6, 1, .6, .4, .6, 1), 3))
  f <- mmrm_monotone(Y, arm, base)
  a <- lm(Y[, 3] ~ arm + base)
  expect_equal(f$diff, unname(coef(a)["arm"]), tolerance = 1e-8)
  # ML vs unbiased residual variance: SEs agree to within the n / (n - p) factor.
  expect_equal(f$se, summary(a)$coefficients["arm", 2] * sqrt((n - 3) / n), tolerance = 1e-6)
})

test_that("MMRM is unbiased under monotone MAR dropout, unlike completers", {
  set.seed(3); est <- cc <- numeric(200)
  for (s in 1:200) {
    n <- 400; arm <- rep(0:1, each = n / 2); base <- rnorm(n)
    Y <- cbind(-1 - 0.3 * arm, -1.5 - 0.6 * arm, -2 - 0.9 * arm) + base * 0.3 +
      matrix(rnorm(3 * n), n) %*% chol(matrix(c(1, .7, .5, .7, 1, .7, .5, .7, 1), 3))
    drop2 <- Y[, 1] > -0.5 & runif(n) < 0.6          # dropout depends on the observed value
    Y[drop2, 2:3] <- NA
    drop3 <- !drop2 & Y[, 2] > -1 & runif(n) < 0.5
    Y[drop3, 3] <- NA
    est[s] <- mmrm_monotone(Y, arm, base)$diff
    ok <- !is.na(Y[, 3]); cc[s] <- coef(lm(Y[ok, 3] ~ arm[ok] + base[ok]))[2]
  }
  expect_equal(mean(est), -0.9, tolerance = 0.02)
  expect_gt(abs(mean(cc) + 0.9), 3 * abs(mean(est) + 0.9))
})

test_that("mmrm_monotone refuses non-monotone data", {
  Y <- matrix(rnorm(30), 10); Y[1, 2] <- NA
  expect_error(mmrm_monotone(Y, rep(0:1, 5), rnorm(10)), "monotone")
})

test_that("jump to reference equals MAR when only the reference arm has dropouts", {
  set.seed(4); d1 <- d2 <- numeric(60)
  for (s in 1:60) {
    n <- 400; arm <- rep(0:1, each = n / 2); base <- rnorm(n)
    Y <- cbind(-1 - 0.3 * arm, -2 - 0.8 * arm) + matrix(rnorm(2 * n), n) %*% chol(matrix(c(1, .7, .7, 1), 2))
    miss <- arm == 0 & runif(n) < 0.3
    Ye <- Y; Ye[miss, 2] <- NA
    fit <- mmrm_monotone(Ye, arm, base)
    y <- Y[, 2]; y[miss] <- NA
    d1[s] <- mi_j2r(fit, Ye, y, arm, base, miss, 10)["est"]; d2[s] <- fit$diff
  }
  expect_equal(mean(d1 - d2), 0, tolerance = 0.01)
})

test_that("jump to reference shrinks the effect when the new arm has dropouts", {
  set.seed(5); n <- 2000; arm <- rep(0:1, each = n / 2); base <- rnorm(n)
  Y <- cbind(-1 - 0.3 * arm, -2 - 0.8 * arm) + matrix(rnorm(2 * n), n) %*% chol(matrix(c(1, .7, .7, 1), 2))
  miss <- arm == 1 & runif(n) < 0.3; Ye <- Y; Ye[miss, 2] <- NA
  fit <- mmrm_monotone(Ye, arm, base); y <- Y[, 2]; y[miss] <- NA
  j <- mi_j2r(fit, Ye, y, arm, base, miss, 20)["est"]
  # Expected: 70% keep -0.8; 30% get the reference mean plus their own residual at visit 1
  # carried forward through the covariance: -0.3 * 0.7 of the visit-1 effect remains.
  expect_equal(unname(j), 0.7 * -0.8 + 0.3 * (0.7 * -0.3), tolerance = 0.03)
})

test_that("retrieved-dropout MI recovers the treatment-regimen mean", {
  set.seed(6); n <- 4000; arm <- rep(0:1, each = n / 2); base <- rnorm(n)
  off <- runif(n) < 0.3                                  # stopped treatment
  y <- -1 - 0.8 * arm * (!off) + 0.3 * base + rnorm(n)     # off-treatment: no effect
  left <- off & runif(n) < 0.5
  yo <- y; yo[left] <- NA
  r <- mi_retrieved(yo, arm, base, left, retrieved = off & !left, M = 20)
  full <- ancova(y, arm, base)[1]                          # what complete follow-up would give
  expect_lt(abs(r[["est"]] - full), r[["se"]])
  expect_lt(abs(r[["est"]] + 0.8 * 0.7), 3 * r[["se"]])
})

test_that("without intercurrent events both estimands equal the effect", {
  P <- lng_params(list(p_disc = c(0, 0), rescue_threshold = 99))
  tr <- lng_truth(-0.4, P, 40, 40, n = 5e4)
  expect_equal(tr$efficacy, -0.4, tolerance = 1e-9)
  expect_equal(tr$treatment_regimen, -0.4, tolerance = 0.02)
})

test_that("SEs are calibrated and type I error is controlled at the margin", {
  r <- design_longitudinal(300, true_effect = -0.3, n_sim = 150, n_imputations = 5, seed = 11)
  for (k in c("efficacy", "treatment_regimen", "treatment_regimen_j2r")) {
    e <- r$estimates[[k]]
    expect_equal(e$mean_se, e$sd_estimate, tolerance = 0.25)  # within MC error for 150 trials
  }
  expect_equal(r$estimates$efficacy$mean_estimate, -0.3, tolerance = 0.03)
  for (z in r$null_scenarios[1:2]) expect_lt(z$type1_hba1c_ni, 0.025 + 3 * sqrt(0.025 * 0.975 / 150))
  expect_true(r$intercurrent_events$rescue_control < 0.06)
})

test_that("design_longitudinal validates its inputs", {
  expect_error(design_longitudinal(300, true_effect = -0.3, primary_week = 30, n_sim = 50), "post-baseline visit")
  expect_error(design_longitudinal(300, n_sim = 50), "exactly one")
  expect_error(design_longitudinal(300, true_effect = -0.3, n_sim = 50, nonsense = 1), "unknown assumption")
})
