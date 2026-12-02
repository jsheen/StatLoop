# Type 2 diabetes tools: checked against closed forms and published designs.

test_that("NI sample size matches the textbook formula", {
  r <- ni_sample_size(margin = 0.5, sd = 1, alpha = 0.025, power = 0.9)
  expect_equal(r$evaluable_control_exact, 2 * (qnorm(0.975) + qnorm(0.9))^2 / 0.25, tolerance = 1e-10)
  expect_equal(r$evaluable_per_arm$control, 85)
})

test_that("NI sample size reproduces SURPASS-2 (Frias et al. NEJM 2021) within 1%", {
  # Margin 0.3%, SD 1.1%, two-sided alpha 0.025, 90% power, 28% dropout; 1872 patients in 4 arms.
  r <- ni_sample_size(0.3, 1.1, alpha = 0.0125, power = 0.9, dropout = 0.28, stated_n_per_arm = 1872 / 4)
  expect_equal(r$randomized_per_arm$control, 464)
  expect_lt(abs(r$relative_difference), 0.01)
  expect_true(r$stated_is_sufficient)
})

test_that("forgetting the dropout inflation is caught", {
  r <- ni_sample_size(0.3, 1.1, alpha = 0.025, power = 0.9, dropout = 0.2, stated_n_per_arm = 300)
  expect_equal(r$evaluable_per_arm$control, 283)
  expect_equal(r$randomized_per_arm$control, 354)
  expect_false(r$stated_is_sufficient)
})

test_that("superiority is the margin-zero case and needs a true difference", {
  r <- ni_sample_size(margin = 0, sd = 1, true_diff = -0.5, alpha = 0.025, power = 0.9)
  expect_equal(r$evaluable_per_arm$control, 85)
  expect_error(ni_sample_size(margin = 0, sd = 1), "below the margin")
})

ab <- function(...) do.call(rbind, lapply(list(...), as.data.frame))

test_that("one study: the NMA returns its estimate", {
  d <- ab(list(study = "S", treatment = "B", comparator = "A", estimate = -1, se = 0.1))
  r <- nma_normal(d, "A", c("B", "A"), tau_prior_sd = 0.001)
  expect_equal(r$fixed_effect$mean, -1); expect_equal(r$fixed_effect$se, 0.1)
  expect_equal(r$posterior$mean, -1, tolerance = 1e-6)
})

test_that("fixed effect pools two studies by inverse variance", {
  d <- ab(list(study = "S1", treatment = "B", comparator = "A", estimate = -1, se = 0.1),
          list(study = "S2", treatment = "B", comparator = "A", estimate = -0.6, se = 0.2))
  r <- nma_normal(d, "A", c("B", "A"))
  w <- c(100, 25)
  expect_equal(r$fixed_effect$mean, sum(w * c(-1, -0.6)) / sum(w), tolerance = 1e-10)
  expect_equal(r$fixed_effect$se, sqrt(1 / sum(w)), tolerance = 1e-10)
  expect_equal(r$fixed_effect$df, 1)
})

test_that("indirect comparison through a common comparator is the Bucher estimate", {
  d <- ab(list(study = "S1", treatment = "B", comparator = "A", estimate = -1, se = 0.1),
          list(study = "S2", treatment = "C", comparator = "A", estimate = -1.5, se = 0.2))
  r <- nma_normal(d, "A", c("C", "B"))
  expect_equal(r$fixed_effect$mean, -0.5, tolerance = 1e-10)
  expect_equal(r$fixed_effect$se, sqrt(0.1^2 + 0.2^2), tolerance = 1e-10)
  expect_gte(r$predictive_new_trial$sd, r$posterior$sd)
  expect_match(r$warnings, "heterogeneity")
  expect_gte(r$posterior$sd, r$fixed_effect$se)
})

test_that("a three-arm trial's within-trial contrast has the shared-arm covariance", {
  # B-A and C-A share arm A, so var(C-B) = se1^2 + se2^2 - se1*se2 under equal arm variances.
  d <- ab(list(study = "T", treatment = "B", comparator = "A", estimate = -1, se = 0.1),
          list(study = "T", treatment = "C", comparator = "A", estimate = -1.3, se = 0.1))
  r <- nma_normal(d, "A", c("C", "B"))
  expect_equal(r$fixed_effect$mean, -0.3, tolerance = 1e-10)
  expect_equal(r$fixed_effect$se, sqrt(0.01 + 0.01 - 0.01), tolerance = 1e-10)
})

test_that("direct and indirect evidence are compared when both exist", {
  d <- ab(list(study = "S1", treatment = "B", comparator = "A", estimate = -1, se = 0.1),
          list(study = "S2", treatment = "C", comparator = "A", estimate = -1.5, se = 0.1),
          list(study = "S3", treatment = "C", comparator = "B", estimate = -0.5, se = 0.1))
  r <- nma_normal(d, "A", c("C", "B"))
  expect_equal(r$direct_vs_indirect$direct$mean, -0.5)
  expect_equal(r$direct_vs_indirect$indirect$mean, -0.5, tolerance = 1e-10)
  expect_equal(r$direct_vs_indirect$z, 0, tolerance = 1e-8)
})

test_that("a disconnected network is refused", {
  d <- ab(list(study = "S1", treatment = "B", comparator = "A", estimate = -1, se = 0.1),
          list(study = "S2", treatment = "D", comparator = "C", estimate = -1, se = 0.1))
  expect_error(nma_normal(d, "A", c("B", "A")), "disconnected")
})

test_that("standard errors can come from 95% confidence intervals", {
  d <- ab(list(study = "S", treatment = "B", comparator = "A", estimate = -0.45, ci_low = -0.57, ci_high = -0.32))
  r <- nma_normal(d, "A", c("B", "A"))
  expect_equal(r$fixed_effect$se, 0.25 / (2 * qnorm(0.975)), tolerance = 1e-10)
})

no_ice <- list(p_disc = c(0, 0), p_rescue = c(0, 0))

test_that("with no intercurrent events, simulated power matches the formula and estimands agree", {
  n <- 283
  a <- do.call(design_assurance, c(list(n_per_arm = n, true_effect = 0, hierarchy = "hba1c_ni",
                                        n_sim = 2000, seed = 7), no_ice))
  pw <- pnorm(0.3 / (1.1 * sqrt(2 / n)) - qnorm(0.975))
  expect_equal(pw, 0.9, tolerance = 0.002)
  for (est in c("efficacy", "treatment_regimen")) {
    expect_lt(abs(a$results[[est]]$hba1c_ni$p - pw), 4 * sqrt(pw * (1 - pw) / 2000))
  }
  expect_equal(a$effect$treatment_regimen, 0)
})

test_that("type I error at the NI boundary is controlled for both estimands", {
  a <- design_assurance(n_per_arm = 300, true_effect = -0.2, n_sim = 2000, seed = 11)
  for (s in a$null_scenarios) {
    expect_lt(s$type1_hba1c_ni, 0.025 + 4 * sqrt(0.025 * 0.975 / 2000))
  }
})

test_that("discontinuation shrinks the treatment-regimen effect toward zero", {
  a <- design_assurance(n_per_arm = 300, true_effect = -0.4, n_sim = 200, p_disc = c(0.2, 0.2),
                        p_rescue = c(0, 0), retain = 0)
  expect_equal(a$effect$treatment_regimen, -0.4 * 0.8, tolerance = 1e-10)
})

test_that("assurance is reported overall and by prior component", {
  a <- design_assurance(n_per_arm = 300, prior_mean = -0.5, prior_sd = 0.2, prior_weight = 0.8,
                        vague_sd = 1, n_sim = 600, seed = 3)
  expect_match(a$quantity, "assurance")
  bc <- a$by_component$efficacy
  expect_gt(bc$informative[["hba1c_ni"]], bc$vague[["hba1c_ni"]])
})

test_that("a CGM substudy lowers power for time in range", {
  base <- list(n_per_arm = 300, true_effect = -0.5, hierarchy = "tir_sup", n_sim = 1000, seed = 5)
  full <- do.call(design_assurance, c(base, no_ice, cgm_fraction = 1))
  sub <- do.call(design_assurance, c(base, no_ice, cgm_fraction = 0.3))
  expect_gt(full$results$efficacy$tir_sup$p, 0.95)
  pw_sub <- pnorm(5 / (15 * sqrt(2 / 90)) - qnorm(0.975))
  expect_lt(abs(sub$results$efficacy$tir_sup$p - pw_sub), 0.05)
})

test_that("a fixed-sequence graph is valid and controls the FWER", {
  g <- graph_check(c("H1", "H2", "H3"), c(1, 0, 0), list(c(0, 1, 0), c(0, 0, 1), c(0, 0, 0)), n_sim = 4000)
  expect_true(g$valid_structure)
  expect_lt(g$max_fwer, 0.025 + 4 * g$mc_se + 1e-9)
})

test_that("testing two endpoints at full alpha after a gatekeeper inflates the FWER", {
  g <- graph_check(c("NI", "SUP", "W", "TIR"), c(1, 0, 0, 0),
                   list(c(0, 1, 0, 0), c(0, 0, 1, 1), c(0, 0, 0, 0), c(0, 0, 0, 0)), n_sim = 4000)
  expect_false(g$valid_structure)
  expect_match(g$problems, "SUP passes total weight 2")
  expect_equal(g$max_fwer, 1 - 0.975^2, tolerance = 4 * g$mc_se)
  expect_setequal(g$worst_true_nulls, c("W", "TIR"))
})

test_that("Holm (as a graph) is valid", {
  g <- graph_check(c("A", "B"), c(0.5, 0.5), list(c(0, 1), c(1, 0)), n_sim = 4000)
  expect_true(g$valid_structure)
  expect_lt(g$max_fwer, 0.025 + 4 * g$mc_se)
})

test_that("the published incretin network gives the expected tirzepatide 15 mg vs semaglutide 1 mg effect", {
  path <- Sys.getenv("STATLOOP_EVIDENCE", "../../../data/docs/evidence/incretin_hba1c.json")
  skip_if_not(file.exists(path), "evidence file not in this build context")
  e <- jsonlite::fromJSON(path)$contrasts
  orig <- e[e$study %in% c("SUSTAIN 1", "SURPASS-1", "SUSTAIN 7"), ]
  r <- nma_normal(orig, "placebo", c("tirzepatide_15mg", "semaglutide_1mg"))
  # Indirect through placebo: -2.11 - (-1.53), SE from the two CIs (Bucher).
  expect_equal(r$fixed_effect$mean, -0.58, tolerance = 1e-10)
  expect_equal(r$fixed_effect$se, sqrt(2) * 0.56 / (2 * qnorm(0.975)), tolerance = 1e-10)
  # SURPASS-5 reports both estimands: pooling both rows is refused.
  expect_error(nma_normal(e, "placebo", c("tirzepatide_15mg", "semaglutide_1mg")), "same comparison twice")
  one_each <- e[!(e$study == "SURPASS-5" & e$estimand == "treatment_regimen"), ]
  both <- nma_normal(one_each, "placebo", c("tirzepatide_15mg", "semaglutide_1mg"))
  expect_gt(both$direct_vs_indirect$p, 0.05)
})

test_that("leave-one-out predicts a consistent network well and flags an outlier", {
  mk <- function(st, t, c, e, se = 0.1) list(study = st, treatment = t, comparator = c, estimate = e, se = se)
  d <- ab(mk("S1", "B", "A", -1), mk("S2", "B", "A", -1.05), mk("S3", "C", "B", -0.5),
          mk("S4", "C", "A", -1.5), mk("S5", "C", "A", -1.45))
  r <- nma_loo(d, "A")
  expect_equal(r$summary$n_predicted, 5)
  expect_equal(r$summary$coverage, 1)
  expect_gt(r$summary$mean_logscore$nma, r$summary$mean_logscore$vague)
  bad <- ab(mk("S1", "B", "A", -1), mk("S2", "B", "A", -1.05), mk("S3", "B", "A", 0.8))
  rb <- nma_loo(bad, "A", tau_prior_sd = 0.05)
  expect_false(rb$predictions$covered[rb$predictions$study == "S3"])
})

test_that("leave-one-out skips contrasts that the rest of the network cannot reach", {
  d <- ab(list(study = "S1", treatment = "B", comparator = "A", estimate = -1, se = 0.1),
          list(study = "S2", treatment = "C", comparator = "B", estimate = -0.5, se = 0.1))
  r <- nma_loo(d, "A")
  expect_equal(r$summary$n_predicted, 0 + nrow(r$predictions))
  expect_true(length(r$skipped) >= 1)
})

test_that("97.5% intervals give the right standard error", {
  d <- ab(list(study = "S", treatment = "B", comparator = "A", estimate = -1.53,
               ci_low = -1.80, ci_high = -1.27, ci_level = 0.975))
  r <- nma_normal(d, "A", c("B", "A"))
  expect_equal(r$fixed_effect$se, 0.53 / (2 * qnorm(0.9875)), tolerance = 1e-10)
})

test_that("meta-regression recovers a known shared effect modifier", {
  # Placebo-controlled trials whose effect is -1 + 0.5 * x, plus an active-vs-active trial.
  d <- data.frame(study = c("A", "B", "C", "D", "E", "F"),
                  treatment = c("x", "x", "y", "y", "x", "x"), comparator = c("p", "p", "p", "p", "y", "p"),
                  estimate = c(-1, -0.5, -1.5, -1, -0.5 + 0, -0.75), se = 0.05, cov = c(0, 1, 0, 1, NA, 0.5))
  d$estimate[5] <- 0.5   # x - y at any covariate value: (-1) - (-1.5)
  r <- nma_normal(d, "p", c("x", "y"), tau_prior_sd = 0.01, covariate = "cov")
  expect_equal(r$covariate_effect$mean, 0.5, tolerance = 1e-3)
  expect_equal(r$posterior$mean, 0.5, tolerance = 1e-3)
  expect_equal(r$effects_vs_reference[[1]]$mean, -1, tolerance = 1e-3)
  # Centring shifts the effects vs placebo but not the covariate effect.
  r2 <- nma_normal(d, "p", c("x", "p"), tau_prior_sd = 0.01, covariate = "cov", covariate_center = 1)
  expect_equal(r2$posterior$mean, -0.5, tolerance = 1e-3)
  expect_equal(r2$covariate_effect$mean, 0.5, tolerance = 1e-3)
})

test_that("covariate errors are explicit", {
  d <- data.frame(study = c("A", "B"), treatment = "x", comparator = "p", estimate = c(-1, -1.2), se = 0.1, cov = c(1, 1))
  expect_error(nma_normal(d, "p", c("x", "p"), covariate = "cov"), "does not vary")
  expect_error(nma_normal(d, "p", c("x", "p"), covariate = "nope"), "lack the covariate")
  d$cov <- c(1, NA)
  expect_error(nma_normal(d, "p", c("x", "p"), covariate = "cov"), "against the reference")
})

test_that("covariate LOO on the evidence file runs and drops the covariate when it cannot be estimated", {
  path <- "../../../data/docs/evidence/incretin_hba1c.json"
  skip_if_not(file.exists(path))
  e <- jsonlite::fromJSON(path)$contrasts; e <- e[e$estimand == "efficacy", ]
  L <- nma_loo(e, "placebo", covariate = "baseline_hba1c", covariate_center = 8)
  expect_equal(L$summary$n_predicted, 18)
  expect_true(L$summary$coverage > 0 && L$summary$coverage <= 1)
})
