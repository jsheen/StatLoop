# --- Site selection -------------------------------------------------------------------

haversine_km <- function(lat1, lon1, lat2, lon2) {
  r <- pi / 180
  dlat <- outer(lat1, lat2, "-") * r; dlon <- outer(lon1, lon2, "-") * r
  h <- sin(dlat / 2)^2 + outer(cos(lat1 * r), cos(lat2 * r)) * sin(dlon / 2)^2
  h[h > 1] <- 1
  2 * 6371 * asin(sqrt(h))
}

#' Model shared by every site-selection objective.
#' Patients: P_c = adults_c * diabetes prevalence_c in county c.
#' Attraction of site j for county c: a_jc = exp(-d_jc / catchment_km).
#' Allocation (Huff model with an outside option): a selected site gets the share
#'   a_jc / (1 + sum_{i in S} a_ic + competition_weight * comp_c)
#' of county c's willing patients, where comp_c sums the attraction of sites recruiting for
#' other T2D trials. So nearby selected sites split the same patients (diminishing returns),
#' and areas saturated by competing trials yield less.
#' Site rates are scaled so the median candidate, alone, enrols `site_rate_median` per month.
#' Generalizability: site-level treatment-effect deviations u(s) follow a Gaussian process
#' with covariance effect_sd^2 * exp(-d / effect_range_km). The trial estimates
#' sum_j w_j u(s_j) (w = enrolment shares); the target is the patient-weighted population
#' average sum_c pi_c u(c). Its mean squared error is w'K_SS w - 2 w'K_SC pi + pi'K_CC pi.
site_model <- function(counties, sites, min_trials = 3, catchment_km = 50, competition_weight = 1,
                       effect_range_km = 500, effect_sd = 0.1, site_rate_median = 1) {
  cty <- as.data.frame(counties); st <- as.data.frame(sites)
  for (k in c("lat", "lon", "adults", "diabetes_prev")) if (is.null(cty[[k]])) stop(sprintf("counties lack '%s'", k), call. = FALSE)
  for (k in c("site_id", "lat", "lon", "n_trials")) if (is.null(st[[k]])) stop(sprintf("sites lack '%s'", k), call. = FALSE)
  check_num(catchment_km, "catchment_km", 1, 1000); check_num(effect_range_km, "effect_range_km", 1, 10000)
  check_num(effect_sd, "effect_sd", 0, 2, lo_open = TRUE); check_num(competition_weight, "competition_weight", 0, 10)
  check_num(site_rate_median, "site_rate_median", 0, 100, lo_open = TRUE)
  if (is.null(st$n_recruiting)) st$n_recruiting <- 0
  for (k in c("facility", "city", "state")) if (is.null(st[[k]])) st[[k]] <- NA_character_
  P <- as.numeric(cty$adults) * as.numeric(cty$diabetes_prev)
  if (any(!is.finite(P) | P < 0)) stop("county adults and prevalence must be non-negative numbers", call. = FALSE)
  cand <- st[st$n_trials >= min_trials, ]
  if (nrow(cand) < 2) stop("fewer than two candidate sites meet min_trials", call. = FALSE)
  rec <- st[st$n_recruiting > 0, ]
  A <- exp(-haversine_km(cand$lat, cand$lon, cty$lat, cty$lon) / catchment_km)
  comp <- if (nrow(rec)) colSums(rec$n_recruiting * exp(-haversine_km(rec$lat, rec$lon, cty$lat, cty$lon) / catchment_km)) else rep(0, nrow(cty))
  D0 <- 1 + competition_weight * comp
  alone <- rowSums(sweep(A, 2, P, "*") / (sweep(A, 2, D0, "+")))
  kappa <- site_rate_median / median(alone)
  pi_c <- P / sum(P)
  Dcc <- haversine_km(cty$lat, cty$lon, cty$lat, cty$lon)
  Kcc_pi <- effect_sd^2 * drop(exp(-Dcc / effect_range_km) %*% pi_c)
  rm(Dcc)
  list(counties = cty, cand = cand, P = P, A = A, D0 = D0, kappa = kappa, pi = pi_c,
       Kss = effect_sd^2 * exp(-haversine_km(cand$lat, cand$lon, cand$lat, cand$lon) / effect_range_km),
       b = effect_sd^2 * drop(exp(-haversine_km(cand$lat, cand$lon, cty$lat, cty$lon) / effect_range_km) %*% pi_c),
       c0 = sum(pi_c * Kcc_pi),
       params = list(min_trials = min_trials, catchment_km = catchment_km, competition_weight = competition_weight,
                     effect_range_km = effect_range_km, effect_sd = effect_sd, site_rate_median = site_rate_median))
}

# Rates and both objectives for a set of candidate indices.
site_eval <- function(M, S) {
  D <- M$D0 + colSums(M$A[S, , drop = FALSE])
  lam <- M$kappa * drop(M$A[S, , drop = FALSE] %*% (M$P / D))
  w <- lam / sum(lam)
  g <- drop(t(w) %*% M$Kss[S, S, drop = FALSE] %*% w) - 2 * sum(w * M$b[S]) + M$c0
  list(rates = lam, total_rate = sum(lam), weights = w, gen_mse = max(g, 0))
}

# Greedy maximisation of (1 - lambda) * rate / rate_ref - lambda * mse / mse_ref, evaluating
# every candidate exactly at every step (vectorised), then one pass of 1-for-1 swaps.
site_greedy <- function(M, k, lambda, rate_ref, mse_ref, swaps = TRUE) {
  m <- nrow(M$A); S <- integer()
  score <- function(r, g) (1 - lambda) * r / rate_ref - lambda * g / mse_ref
  step_scores <- function(S) {
    D <- M$D0 + if (length(S)) colSums(M$A[S, , drop = FALSE]) else 0
    Dn <- sweep(M$A, 2, D, "+")                       # m x C: denominators if j is added
    Q <- t(M$P / t(Dn))                                # P_c / Dn_jc
    lam_j <- M$kappa * rowSums(M$A * Q)                # rate of the added site
    if (length(S)) {
      LS <- M$kappa * (M$A[S, , drop = FALSE] %*% t(Q))  # |S| x m: rates of selected sites
      tot <- colSums(LS) + lam_j
      wS <- sweep(LS, 2, tot, "/"); wj <- lam_j / tot
      quad <- colSums(wS * (M$Kss[S, S, drop = FALSE] %*% wS)) + 2 * wj * colSums(wS * M$Kss[S, , drop = FALSE]) +
        wj^2 * diag(M$Kss)
      lin <- colSums(wS * M$b[S]) + wj * M$b
    } else {
      tot <- lam_j; quad <- diag(M$Kss); lin <- M$b
    }
    g <- pmax(quad - 2 * lin + M$c0, 0)
    s <- score(tot, g); s[S] <- -Inf
    s
  }
  for (i in seq_len(k)) S <- c(S, which.max(step_scores(S)))
  if (swaps) {
    cur <- with(site_eval(M, S), score(total_rate, gen_mse))
    for (pos in seq_along(S)) {
      rest <- S[-pos]; s <- step_scores(rest); s[S] <- -Inf
      j <- which.max(s)
      if (s[j] > cur + 1e-12) { S[pos] <- j; cur <- s[j] }
    }
  }
  S
}

# Time to randomise target_n: Poisson-gamma recruitment (Anisimov & Fedorov 2007). Site j
# enrols at rate lam_j * G_j, G_j ~ Gamma(shape, shape), after an activation delay
# U(0, activation_months). The target_n-th arrival in a Poisson process with cumulative
# intensity m(t) occurs at m^{-1}(E), E ~ Gamma(target_n, 1): exact, no time stepping.
enrolment_time <- function(lam, target_n, shape = 2, activation_months = 3, n_sim = 2000, seed = 1) {
  set.seed(seed)
  vapply(seq_len(n_sim), function(i) {
    r <- lam * rgamma(length(lam), shape, shape); a <- runif(length(lam), 0, activation_months)
    o <- order(a); a <- a[o]; r <- r[o]
    E <- rgamma(1, target_n, 1)
    cr <- cumsum(r); m_at <- c(0, cumsum(cr[-length(cr)] * diff(a)))  # m(t) at each activation
    j <- max(which(m_at <= E))
    a[j] + (E - m_at[j]) / cr[j]
  }, 0)
}

site_summary <- function(M, S, target_n, n_sim, seed, sd_outcome = 1.1, ...) {
  e <- site_eval(M, S)
  t <- enrolment_time(e$rates, target_n, n_sim = n_sim, seed = seed, ...)
  c <- M$cand[S, ]
  dd <- haversine_km(c$lat, c$lon, c$lat, c$lon); diag(dd) <- Inf
  near <- apply(haversine_km(M$counties$lat, M$counties$lon, c$lat, c$lon), 1, min)
  samp <- 4 * sd_outcome^2 / target_n
  list(sites = data.frame(site_id = c$site_id, facility = c$facility, city = c$city, state = c$state,
                          lat = c$lat, lon = c$lon, n_trials = c$n_trials, rate_per_month = e$rates,
                          share = e$weights, stringsAsFactors = FALSE),
       enrolment_rate_per_month = e$total_rate,
       months_to_target = list(median = median(t), p90 = unname(quantile(t, 0.9))),
       generalizability_rmse = sqrt(e$gen_mse),
       total_rmse = sqrt(e$gen_mse + samp), sampling_se = sqrt(samp),
       # Patients a perfectly representative trial would need for the same total error.
       effective_n = round(4 * sd_outcome^2 / (e$gen_mse + samp)),
       n_states = length(unique(na.omit(c$state))),
       median_nearest_site_km = median(apply(dd, 1, min)),
       patients_within_100km = sum(M$P[near <= 100]) / sum(M$P),
       max_site_share = max(e$weights))
}

#' Choose k trial sites trading off enrolment speed against how well the sites represent the
#' patient population. Runs the scalarised greedy over `weights` (0 = enrolment only,
#' 1 = representativeness only), and reports the Pareto front plus two common baselines:
#' the k most experienced sites, and the k sites in the highest-prevalence counties.
site_selection <- function(counties, sites, n_sites = 40, target_n = 800, weights = c(0, 0.25, 0.5, 0.75, 1),
                           min_trials = 3, catchment_km = 50, competition_weight = 1, effect_range_km = 500,
                           effect_sd = 0.1, site_rate_median = 1, activation_months = 3, n_sim = 2000, seed = 1) {
  check_num(n_sites, "n_sites", 2, 300); check_num(target_n, "target_n", 10, 20000)
  weights <- as.numeric(weights)
  if (!length(weights) || any(weights < 0 | weights > 1)) stop("weights must lie in [0, 1]", call. = FALSE)
  M <- site_model(counties, sites, min_trials, catchment_km, competition_weight, effect_range_km, effect_sd, site_rate_median)
  if (n_sites >= nrow(M$cand)) stop(sprintf("n_sites must be below the %d candidate sites", nrow(M$cand)), call. = FALSE)
  n_sites <- round(n_sites)
  # Reference points for scaling: each objective optimised alone.
  S_rate <- site_greedy(M, n_sites, 0, 1, 1)
  S_rep <- site_greedy(M, n_sites, 1, 1, 1)
  ref <- site_eval(M, S_rate); rep_ <- site_eval(M, S_rep)
  rate_ref <- ref$total_rate; mse_ref <- max(ref$gen_mse, 1e-12)
  designs <- lapply(weights, function(l) {
    S <- if (l == 0) S_rate else if (l == 1) S_rep else site_greedy(M, n_sites, l, rate_ref, mse_ref)
    c(list(design = sprintf("optimised (weight on representativeness %.2f)", l), weight = l),
      site_summary(M, S, target_n, n_sim, seed, activation_months = activation_months))
  })
  # Baselines.
  S_exp <- order(-M$cand$n_trials, M$cand$site_id)[seq_len(n_sites)]
  cty_of <- apply(haversine_km(M$cand$lat, M$cand$lon, M$counties$lat, M$counties$lon), 1, which.min)
  S_prev <- order(-M$counties$diabetes_prev[cty_of], -M$cand$n_trials)[seq_len(n_sites)]
  base <- list(
    c(list(design = "baseline: most experienced sites", weight = NA), site_summary(M, S_exp, target_n, n_sim, seed, activation_months = activation_months)),
    c(list(design = "baseline: highest-prevalence counties", weight = NA), site_summary(M, S_prev, target_n, n_sim, seed, activation_months = activation_months)))
  all <- c(designs, base)
  tab <- data.frame(design = vapply(all, `[[`, "", "design"),
                    rate = vapply(all, `[[`, 0, "enrolment_rate_per_month"),
                    months_median = vapply(all, function(d) d$months_to_target$median, 0),
                    months_p90 = vapply(all, function(d) d$months_to_target$p90, 0),
                    gen_rmse = vapply(all, `[[`, 0, "generalizability_rmse"),
                    total_rmse = vapply(all, `[[`, 0, "total_rmse"),
                    effective_n = vapply(all, `[[`, 0, "effective_n"),
                    n_states = vapply(all, `[[`, 0, "n_states"),
                    within_100km = vapply(all, `[[`, 0, "patients_within_100km"), stringsAsFactors = FALSE)
  dominated <- vapply(seq_len(nrow(tab)), function(i) any(tab$rate >= tab$rate[i] & tab$gen_rmse <= tab$gen_rmse[i] &
                                                            (tab$rate > tab$rate[i] | tab$gen_rmse < tab$gen_rmse[i])), TRUE)
  tab$pareto <- !dominated
  list(summary = tab, designs = all, n_candidates = nrow(M$cand), n_counties = nrow(M$counties),
       target_n = target_n, n_sites = n_sites, params = c(M$params, list(activation_months = activation_months)),
       assumptions = c(
         "site rates are relative: scaled so the median candidate alone enrols site_rate_median per month",
         "site-level effect deviations are a spatial Gaussian process (effect_sd, effect_range_km)",
         "patients are allocated to nearby sites by a Huff model with an outside option and competing trials"),
       method = "scalarised greedy with exact objective evaluation and one 1-for-1 swap pass; Pareto front over the weights",
       label = "ESTIMATED")
}
