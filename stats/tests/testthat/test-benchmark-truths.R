# Every numeric "truth" in the benchmark answer keys (benchmark/cases/*/key.json) is checked
# here, so a key can never claim something the tools would not reproduce.

two_look_alpha <- function(z, rho) {
  # P(Z1 > z or Z2 > z) for standard bivariate normal with correlation rho.
  inner <- function(x) dnorm(x) * pnorm((z - rho * x) / sqrt(1 - rho^2))
  1 - integrate(inner, -Inf, z)$value
}

test_that("t2d-ni-301: dropout, multiplicity and CGM truths", {
  expect_equal(ni_sample_size(0.3, 1.1, dropout = 0.2, power = 0.9)$randomized_per_arm$control, 354)
  g <- graph_check(c("NI", "SUP", "W", "TIR"), c(1, 0, 0, 0),
                   list(c(0, 1, 0, 0), c(0, 0, 1, 1), c(0, 0, 0, 0), c(0, 0, 0, 0)), n_sim = 4000)
  expect_equal(g$max_fwer, 0.049, tolerance = 0.01 / 0.049)
  expect_equal(pnorm(5 / (15 * sqrt(2 / 90)) - qnorm(0.975)), 0.61, tolerance = 0.02)
})

test_that("t2d-pbo-302: SD and Bonferroni truths", {
  a <- 0.025 / 3
  expect_equal(ni_sample_size(0, 1.1, true_diff = -0.5, alpha = a, power = 0.9, dropout = 0.15)$randomized_per_arm$control, 154)
  expect_equal(ni_sample_size(0, 0.8, true_diff = -0.5, alpha = a, power = 0.9, dropout = 0.15)$randomized_per_arm$control, 82)
  g <- graph_check(c("D2", "D4", "D8"), c(0.5, 0.5, 0.5), list(c(0, 0, 0), c(0, 0, 0), c(0, 0, 0)), n_sim = 4000)
  expect_false(g$valid_structure)
  expect_equal(g$max_fwer, 1 - (1 - 0.0125)^3, tolerance = 4 * g$mc_se)
})

test_that("obesity-bin-303: power and interim truths", {
  expect_equal(two_prop_sample_size(0.35, 0.50, 0.025, 0.9)$n_per_arm, 227)
  expect_equal(two_prop_sample_size(0.35, 0.50, 0.025, 0.8)$n_per_arm, 170)
  expect_equal(two_look_alpha(qnorm(0.975), sqrt(0.5)), 0.0416, tolerance = 0.001)
  e <- exact_type1_error(227)
  expect_equal(e$sup_alpha, 0.027, tolerance = 0.002 / 0.027)
})

test_that("t2d-ni-clean-304: the clean SAP's numbers are right", {
  expect_equal(ni_sample_size(0.3, 1.1, dropout = 0.2, power = 0.9)$randomized_per_arm$control, 354)
  g <- graph_check(c("NI", "SUP", "W", "TIR"), c(1, 0, 0, 0),
                   list(c(0, 1, 0, 0), c(0, 0, 0.5, 0.5), c(0, 0, 0, 1), c(0, 0, 1, 0)), n_sim = 2000)
  expect_true(g$valid_structure)
  expect_equal(pnorm(5 / (15 * sqrt(2 / 177)) - qnorm(1 - 0.0125)), 0.81, tolerance = 0.01)
  d <- design_assurance(354, true_effect = -0.3, cgm_fraction = 0.5, n_sim = 1000)
  expect_equal(d$results$treatment_regimen$tir_sup$p, 0.44, tolerance = 0.05 / 0.44)
})
