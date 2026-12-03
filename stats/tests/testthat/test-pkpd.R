# Optional module: loaded here because tools.R does not load it.
if (!exists("pkpd_solve")) source(file.path(dirname(dirname(getwd())), "R", "optional", "pkpd.R"))

P <- pkpd_params()

test_that("the RK4 PK solution matches the superposed Bateman functions", {
  pr <- pkpd_typical(P, "new"); d <- pkpd_doses(P$arms$new, 30)
  r <- pkpd_solve(pr, matrix(d, 1), 0:200, P)
  ex <- pkpd_pk_exact(0:200, pr$ke, pr$ka, d)
  expect_lt(max(abs(r$C[1, ] - ex)) / max(ex), 1e-5)
})

test_that("dose-equivalent concentration averages the weekly dose at steady state", {
  pr <- pkpd_typical(P, "control")
  fine <- pkpd_pk_exact(seq(7 * 25, 7 * 26, by = 0.01), pr$ke, pr$ka, rep(1, 27))
  expect_equal(mean(fine), 1, tolerance = 0.01)
})

test_that("HbA1c response is linear in Imax, zero without drug effect, and calibrated", {
  d <- matrix(pkpd_doses(P$arms$new, 41), 1)
  ch <- function(im) pkpd_solve(pkpd_typical(P, "new", im), d, 280, P)$H[1, 1] - P$baseline_hba1c
  expect_equal(ch(0.4), 2 * ch(0.2), tolerance = 1e-8)
  expect_equal(ch(0), 0, tolerance = 1e-12)
  im <- pkpd_calibrate(P)
  for (a in c("control", "new")) expect_equal(pkpd_trajectory(P, a, c(0, 40), imax = im[[a]])$change[2], P$target_change[[a]], tolerance = 1e-8)
})

test_that("after stopping, concentration falls by the elimination half-life", {
  tr <- pkpd_trajectory(P, "control", 0:30, stop_week = 9)
  # Weeks 14 -> 15: absorption is long finished, so the ratio is exp(-ke * 7) = 0.5 for a 7-day half-life.
  expect_equal(tr$conc[16] / tr$conc[15], 0.5, tolerance = 1e-3)
})

test_that("steady-state HbA1c follows the ADAG relationship at constant glucose", {
  pr <- pkpd_typical(P, "control", imax = 0)
  r <- pkpd_solve(pr, matrix(0, 1, 1), 300, P)
  expect_equal(P$adag_slope * r$H[1, 1] + P$adag_intercept, r$G[1, 1], tolerance = 1e-8)
})

test_that("RK4 agrees with deSolve's lsoda for the glucose-HbA1c chain", {
  skip_if_not_installed("deSolve")
  pr <- pkpd_typical(P, "new", imax = pkpd_calibrate(P)[["new"]]); d <- pkpd_doses(P$arms$new, 41)
  r <- pkpd_solve(pr, matrix(d, 1), 7 * c(4, 12, 24, 40), P)
  kG <- log(2) / P$glucose_half_life_days; kH <- log(2) / P$hba1c_half_life_days
  G0 <- P$adag_slope * pr$H0 + P$adag_intercept
  rhs <- function(t, y, p) {
    C <- y[2] * pr$ke * 7; E <- C / (pr$ec50 + C)
    list(c(-pr$ka * y[1], pr$ka * y[1] - pr$ke * y[2], kG * (G0 * (1 - pr$imax * E) - y[3]),
           kH * ((y[3] - P$adag_intercept) / P$adag_slope - y[4])))
  }
  ev <- data.frame(var = "Ad", time = 7 * (0:40), value = d, method = "add")
  o <- deSolve::lsoda(c(Ad = 0, Ac = 0, G = G0, H = pr$H0), seq(0, 280, by = 1), rhs, events = list(data = ev), rtol = 1e-9, atol = 1e-11)
  expect_equal(unname(r$H[1, ]), unname(o[match(7 * c(4, 12, 24, 40), o[, 1]), 5]), tolerance = 1e-5)
})

test_that("the implied time constants are close to a first-order shape", {
  tau <- pkpd_implied_tau(P, "new")
  expect_lt(tau$fit_rmse_on, 0.05); expect_gt(tau$tau_on, 3); expect_lt(tau$tau_on, 15)
})

test_that("invalid PK/PD parameters are refused", {
  expect_error(pkpd_params(list(arms = list(new = list(ka = 0.05)))), "ka must exceed ke")
  expect_error(pkpd_params(list(nonsense = 1)), "unknown")
})
