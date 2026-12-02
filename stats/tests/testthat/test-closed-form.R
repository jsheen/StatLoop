test_that("closed-form assurance matches the simulation for both estimands", {
  for (n in c(150, 600)) {
    sim <- design_assurance(n, prior_mean = -0.37, prior_sd = 0.22, prior_weight = 0.8,
                            hierarchy = c("hba1c_ni", "hba1c_sup"), n_sim = 3000, seed = 11)
    for (e in c("treatment_regimen", "efficacy")) {
      cf <- assurance_closed(n, -0.37, 0.22, 0.8, estimand = e)$assurance
      p <- sim$results[[e]]$hba1c_sup$p
      expect_lt(abs(cf - p), 3 * sqrt(p * (1 - p) / 3000) + 0.01)
    }
  }
})

test_that("with no intercurrent events the closed form is textbook power at a point prior", {
  r <- assurance_closed(200, -0.3, 1e-9, 1, estimand = "efficacy", p_disc = c(0, 0), p_rescue = c(0, 0))
  expect_equal(r$assurance, pnorm(0.3 / (1.1 * sqrt(2 / 200)) - qnorm(0.975)), tolerance = 1e-6)
})

test_that("the ceiling bounds the curve and the lower bound is below the n needed", {
  r <- assurance_closed(c(100, 1e3, 1e5, 1e7), -0.37, 0.22, 0.8, targets = c(0.6, 0.7, 0.8, 0.95))
  expect_true(all(diff(r$assurance) > 0)); expect_true(all(r$assurance < r$ceiling))
  expect_equal(r$assurance[4], r$ceiling, tolerance = 1e-3)
  ok <- is.finite(r$n_needed)
  expect_true(all(r$n_lower_bound[ok] <= r$n_needed[ok]))
  expect_true(is.infinite(r$n_needed[4]))   # 95% is above the ceiling: no n reaches it
  # The ceiling equals the prior probability that the treatment-regimen effect is below 0.
  s <- r$effect_on_analysis_scale
  expect_equal(r$ceiling, 0.8 * pnorm(-(s$intercept + s$slope * -0.37) / (s$slope * 0.22)) +
                 0.2 * pnorm(-(s$intercept) / s$slope), tolerance = 1e-9)
})

test_that("the pooled treatment-regimen estimator works with a single rescued patient", {
  y <- c(rnorm(50), 0.4, rnorm(5)); st <- c(rep("on", 50), "rescued", rep("disc", 5))
  r <- est_regimen(y, st, rep(TRUE, 56))
  expect_true(all(is.finite(r))); expect_gt(r[2], 0)
})
