# Reference values from the brief (page 5): p0 = .30, p1 = .45, one-sided alpha = .025, power = .8.

test_that("sample size matches the closed-form reference", {
  r <- two_prop_sample_size(0.30, 0.45, alpha = 0.025, power = 0.8)
  expect_equal(r$n_per_arm_exact, 162.3344, tolerance = 1e-4)
  expect_equal(r$n_per_arm, 163)
})

test_that("simulated power at the recomputed n agrees with the formula", {
  set.seed(20261201)
  n <- 163; B <- 20000
  x0 <- rbinom(B, n, 0.30); x1 <- rbinom(B, n, 0.45)
  ph <- (x0 + x1) / (2 * n)
  z <- (x1 - x0) / n / sqrt(ph * (1 - ph) * 2 / n)
  pow <- mean(z > qnorm(0.975))
  expect_lt(abs(pow - 0.80), 3 * sqrt(0.8 * 0.2 / B) + 0.005)
})

test_that("exact type I error at p = 0.30 matches the brief", {
  r <- exact_type1_error(163, alpha = 0.025, p = 0.30)
  expect_equal(r$alpha_at_p, 0.02488, tolerance = 1e-4)
})

test_that("exact type I error reports the supremum, which exceeds nominal alpha", {
  r <- exact_type1_error(163, alpha = 0.025)
  expect_gt(r$sup_alpha, 0.025)
  expect_false(r$controls_alpha)
  expect_equal(r$sup_at_p, 0.5)
})

test_that("enumeration agrees with Monte Carlo", {
  set.seed(1)
  n <- 40; B <- 50000
  x0 <- rbinom(B, n, 0.3); x1 <- rbinom(B, n, 0.3)
  ph <- (x0 + x1) / (2 * n)
  se <- sqrt(ph * (1 - ph) * 2 / n)
  z <- ifelse(se > 0, (x1 - x0) / n / se, 0)
  mc <- mean(z > qnorm(0.975))
  ex <- exact_type1_error(n, 0.025, p = 0.3)$alpha_at_p
  expect_lt(abs(mc - ex), 4 * sqrt(ex * (1 - ex) / B))
})

test_that("invalid inputs are rejected", {
  expect_error(two_prop_sample_size(0.3, 0.3), "differ")
  expect_error(two_prop_sample_size(1.2, 0.3), "between 0 and 1")
  expect_error(exact_type1_error(10.5), "whole number")
})
