# Site selection: each piece checked against a closed form or a direct simulation.

toy <- function() {
  counties <- data.frame(lat = c(40, 40, 30), lon = c(-100, -99.9, -80), adults = c(1e6, 1e6, 1e6), diabetes_prev = 0.1)
  sites <- data.frame(site_id = c("a1", "a2", "b"), lat = c(40, 40.01, 30), lon = c(-100, -99.9, -80),
                      n_trials = 5, n_recruiting = 0)
  list(counties = counties, sites = sites)
}

test_that("distances match known great-circle values", {
  expect_equal(drop(haversine_km(0, 0, 0, 1)), 111.19, tolerance = 1e-3)
  expect_equal(drop(haversine_km(40, -74, 40, -74)), 0)
  expect_equal(dim(haversine_km(c(1, 2), c(1, 2), 3, 3)), c(2L, 1L))
})

test_that("a lone site next to one county captures half its patients (Huff with outside option)", {
  M <- site_model(data.frame(lat = 0, lon = 0, adults = 1000, diabetes_prev = 0.1),
                  data.frame(site_id = c("x", "y"), lat = 0, lon = c(0, 50), n_trials = 3), site_rate_median = 1)
  e <- site_eval(M, 1)
  expect_equal(e$total_rate / M$kappa, 100 * 1 / 2)
})

test_that("co-located sites split patients, so enrolment-only greedy spreads out", {
  t <- toy()
  M <- site_model(t$counties, t$sites, catchment_km = 30)
  S <- site_greedy(M, 2, 0, 1, 1)
  expect_true(3 %in% S)                          # picks the distant site, not two neighbours
  both_near <- site_eval(M, c(1, 2))$total_rate
  expect_lt(both_near, 2 * site_eval(M, 1)$total_rate)
})

test_that("competing trials reduce a site's rate", {
  t <- toy(); t2 <- t; t2$sites$n_recruiting <- c(0, 0, 5)
  e1 <- site_eval(site_model(t$counties, t$sites, site_rate_median = 1), 3)
  M2 <- site_model(t2$counties, t2$sites, site_rate_median = 1)
  M1 <- site_model(t$counties, t$sites, site_rate_median = 1)
  expect_lt(site_eval(M2, 3)$total_rate / M2$kappa, site_eval(M1, 3)$total_rate / M1$kappa)
})

test_that("generalizability MSE matches a direct Gaussian-process simulation", {
  set.seed(3)
  cty <- data.frame(lat = runif(30, 30, 45), lon = runif(30, -120, -75), adults = runif(30, 1e4, 1e6), diabetes_prev = runif(30, 0.08, 0.16))
  st <- data.frame(site_id = paste0("s", 1:8), lat = runif(8, 30, 45), lon = runif(8, -120, -75), n_trials = 3)
  M <- site_model(cty, st, effect_range_km = 800, effect_sd = 0.2)
  S <- c(1, 4, 6); e <- site_eval(M, S)
  pts <- rbind(st[S, c("lat", "lon")], cty[, c("lat", "lon")])
  K <- 0.2^2 * exp(-haversine_km(pts$lat, pts$lon, pts$lat, pts$lon) / 800)
  U <- matrix(rnorm(20000 * nrow(pts)), 20000) %*% chol(K + diag(1e-10, nrow(pts)))
  err <- U[, 1:3] %*% e$weights - U[, -(1:3)] %*% M$pi
  expect_equal(mean(err^2), e$gen_mse, tolerance = 0.05)
})

test_that("greedy step scores equal exact evaluation of the augmented set", {
  t <- toy(); M <- site_model(t$counties, t$sites)
  ev <- site_eval(M, c(1, 3)); ref <- site_eval(M, 1)
  lam <- 0.4
  # The 2-site greedy with fixed references must score {1, 3} exactly as site_eval does.
  S <- site_greedy(M, 2, lam, ref$total_rate, ref$gen_mse + 1e-6, swaps = FALSE)
  sc <- function(S) with(site_eval(M, S), (1 - lam) * total_rate / ref$total_rate - lam * gen_mse / (ref$gen_mse + 1e-6))
  best <- max(sc(c(1, 2)), sc(c(1, 3)), sc(c(2, 3)))
  expect_equal(sc(S), best)
})

test_that("time to target equals target / rate when rates are certain and sites open at once", {
  t <- enrolment_time(c(10, 30), 800, shape = 1e8, activation_months = 1e-9, n_sim = 400)
  expect_equal(mean(t), 800 / 40, tolerance = 0.01)
  # With staggered activation the mean exceeds the instant-start value.
  expect_gt(mean(enrolment_time(c(10, 30), 800, activation_months = 6, n_sim = 400)), 20)
})

test_that("site_selection returns a Pareto front, baselines and explicit errors", {
  t <- toy()
  expect_error(site_selection(t$counties, t$sites, n_sites = 3), "below the 3 candidate")
  expect_error(site_selection(t$counties, t$sites, n_sites = 2, weights = 2), "weights")
  r <- site_selection(t$counties, t$sites, n_sites = 2, target_n = 100, weights = c(0, 1), n_sim = 200)
  expect_equal(nrow(r$summary), 4)
  expect_true(any(r$summary$pareto))
  expect_true(all(r$summary$effective_n <= 100))
  expect_equal(r$label, "ESTIMATED")
})
