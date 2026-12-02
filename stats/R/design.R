# --- Design simulation ----------------------------------------------------------------

# Patient-level model, per arm a (0 = control, 1 = new):
#   status: discontinued study drug (prob p_disc[a]); otherwise rescued (p_rescue[a]) or on
#   treatment. Discontinuers keep a fraction `retain` of the on-treatment mean change;
#   rescued patients get the on-treatment change plus the rescue effect.
#   Some discontinuers leave the study (prob p_missing_given_disc): their outcome is missing.
# Estimands:
#   efficacy: on-treatment effect without rescue (analysed in on-treatment, non-rescued patients)
#   treatment_regimen: effect regardless of discontinuation and rescue, estimated by
#   stratifying on status and using retrieved discontinuers for the discontinued stratum.
arm_means <- function(mu, p_disc, p_rescue, retain, rescue_shift) {
  pi_d <- p_disc; pi_r <- (1 - p_disc) * p_rescue; pi_o <- 1 - pi_d - pi_r
  mu * (pi_o + pi_r + pi_d * retain) + rescue_shift * pi_r
}

est_efficacy <- function(y, ok) {
  n <- sum(ok); if (n < 2) return(c(NA, NA))
  c(mean(y[ok]), var(y[ok]) / n)
}

# Strata with few patients (rescue is a few per cent) are common, so the within-stratum
# variance is pooled across strata: one rescued patient still gives a stratum mean.
est_regimen <- function(y, status, observed) {
  n <- length(y); m <- 0; parts <- list(); ss <- 0; df <- 0
  for (s in c("on", "rescued", "disc")) {
    pi_s <- mean(status == s)
    if (pi_s == 0) next
    idx <- status == s & observed
    if (!any(idx)) return(c(NA, NA))
    ys <- y[idx]
    parts[[s]] <- c(pi_s, mean(ys), length(ys))
    m <- m + pi_s * mean(ys)
    ss <- ss + sum((ys - mean(ys))^2); df <- df + length(ys) - 1
  }
  if (df < 1) return(c(NA, NA))
  s2 <- ss / df
  v <- sum(vapply(parts, function(p) p[1]^2 * s2 / p[3] + p[1] * (p[2] - m)^2 / n, 0))
  c(m, v)
}

simulate_trial <- function(n, delta, P) {
  out <- list()
  arm_data <- lapply(0:1, function(a) {
    status <- sample(c("disc", "rescued", "on"), n, replace = TRUE,
                     prob = c(P$p_disc[a + 1], (1 - P$p_disc[a + 1]) * P$p_rescue[a + 1],
                              (1 - P$p_disc[a + 1]) * (1 - P$p_rescue[a + 1])))
    e <- matrix(rnorm(3 * n), n, 3) %*% P$chol
    mu <- c(P$hba1c_control, P$weight_control, P$tir_control) +
      a * c(delta, P$weight_effect, P$tir_effect)
    keep <- ifelse(status == "disc", P$retain, 1)
    resc <- status == "rescued"
    y <- cbind(
      hba1c = mu[1] * keep + resc * P$rescue_hba1c + e[, 1] * P$sd_hba1c,
      weight = mu[2] * keep + e[, 2] * P$sd_weight,
      tir = mu[3] * keep + resc * P$rescue_tir + e[, 3] * P$sd_tir
    )
    observed <- !(status == "disc" & runif(n) < P$p_missing_given_disc)
    cgm <- runif(n) < P$cgm_fraction
    list(status = status, y = y, observed = observed, cgm = cgm)
  })
  for (est in c("efficacy", "treatment_regimen")) {
    res <- list()
    for (ep in c("hba1c", "weight", "tir")) {
      e2 <- lapply(arm_data, function(A) {
        use <- if (ep == "tir") A$cgm else rep(TRUE, length(A$status))
        if (est == "efficacy") est_efficacy(A$y[, ep], use & A$status == "on" & A$observed)
        else est_regimen(A$y[use, ep], A$status[use], A$observed[use])
      })
      res[[ep]] <- c(diff = e2[[2]][1] - e2[[1]][1], se = sqrt(e2[[2]][2] + e2[[1]][2]))
    }
    out[[est]] <- res
  }
  out
}

test_hierarchy <- function(r, margin, alpha, hierarchy) {
  z <- qnorm(1 - alpha)
  pass <- unname(c(
    (r$hba1c["diff"] - margin) / r$hba1c["se"] < -z,
    r$hba1c["diff"] / r$hba1c["se"] < -z,
    r$weight["diff"] / r$weight["se"] < -z,
    r$tir["diff"] / r$tir["se"] > z
  ))
  names(pass) <- c("hba1c_ni", "hba1c_sup", "weight_sup", "tir_sup")
  pass[is.na(pass)] <- FALSE
  out <- setNames(logical(length(hierarchy)), hierarchy); gate <- TRUE
  for (h in hierarchy) { gate <- gate && pass[[h]]; out[h] <- gate }
  out
}

design_params <- function(a) {
  d <- list(sd_hba1c = 1.1, hba1c_control = -1.9, p_disc = c(0.10, 0.12), p_rescue = c(0.03, 0.02),
            p_missing_given_disc = 0.5, retain = 0.3, rescue_hba1c = -0.5,
            weight_control = -5.7, weight_effect = -3, sd_weight = 5,
            tir_control = 15, tir_effect = 5, sd_tir = 15, rescue_tir = 5, cgm_fraction = 1,
            rho_hba1c_weight = 0.2, rho_hba1c_tir = -0.5)
  for (k in names(a)) if (!is.null(a[[k]])) d[[k]] <- a[[k]]
  for (k in c("p_disc", "p_rescue")) {
    if (length(d[[k]]) != 2 || any(d[[k]] < 0 | d[[k]] >= 1)) stop(sprintf("%s must be two probabilities (control, new)", k), call. = FALSE)
  }
  for (k in c("p_missing_given_disc", "retain", "cgm_fraction")) check_num(d[[k]], k, 0, 1)
  if (d$cgm_fraction == 0) stop("cgm_fraction must be above 0", call. = FALSE)
  R <- diag(3); R[1, 2] <- R[2, 1] <- d$rho_hba1c_weight; R[1, 3] <- R[3, 1] <- d$rho_hba1c_tir
  ev <- eigen(R, symmetric = TRUE, only.values = TRUE)$values
  if (min(ev) <= 0) stop("the correlations do not form a valid correlation matrix", call. = FALSE)
  d$chol <- chol(R)
  d
}

#' Simulate a two-arm T2D trial (new vs active control) under both estimands.
#' Either `true_effect` (efficacy-estimand HbA1c difference, new - control) gives power, or a
#' prior (normal, optionally mixed with a vague component) gives assurance. A null scenario
#' at the non-inferiority boundary is always run for each estimand.
design_assurance <- function(n_per_arm, margin = 0.3, alpha = 0.025, true_effect = NULL,
                             prior_mean = NULL, prior_sd = NULL, prior_weight = 1, vague_mean = 0, vague_sd = 1,
                             hierarchy = c("hba1c_ni", "hba1c_sup", "weight_sup", "tir_sup"),
                             n_sim = 2000, seed = 1, ...) {
  check_num(n_per_arm, "n_per_arm", 20, 5000); check_num(margin, "margin", 0); check_prob(alpha, "alpha")
  check_num(n_sim, "n_sim", 200, 20000); check_num(prior_weight, "prior_weight", 0, 1)
  allowed <- c("hba1c_ni", "hba1c_sup", "weight_sup", "tir_sup")
  if (!length(hierarchy) || any(!hierarchy %in% allowed) || anyDuplicated(hierarchy)) {
    stop(sprintf("hierarchy must be distinct hypotheses from: %s", paste(allowed, collapse = ", ")), call. = FALSE)
  }
  if (is.null(true_effect) == is.null(prior_mean)) stop("give exactly one of true_effect or a prior", call. = FALSE)
  if (!is.null(prior_mean) && (is.null(prior_sd) || prior_sd <= 0)) stop("a prior needs prior_sd > 0", call. = FALSE)
  P <- design_params(list(...))
  n_per_arm <- round(n_per_arm)
  set.seed(seed)

  # Treatment-regimen effect implied by an efficacy-estimand effect (analytic, from the model).
  tr_effect <- function(delta) {
    m <- function(a, mu) arm_means(mu, P$p_disc[a], P$p_rescue[a], P$retain, P$rescue_hba1c)
    m(2, P$hba1c_control + delta) - m(1, P$hba1c_control)
  }
  slope <- tr_effect(1) - tr_effect(0)
  boundary <- c(efficacy = margin, treatment_regimen = (margin - tr_effect(0)) / slope)

  run <- function(deltas, hier = hierarchy) {
    hits <- list(efficacy = NULL, treatment_regimen = NULL)
    for (b in seq_along(deltas)) {
      r <- simulate_trial(n_per_arm, deltas[b], P)
      for (est in names(hits)) hits[[est]] <- rbind(hits[[est]], test_hierarchy(r[[est]], margin, alpha, hier))
    }
    hits
  }

  if (!is.null(true_effect)) {
    deltas <- rep(true_effect, n_sim); comp <- rep(1L, n_sim)
  } else {
    comp <- ifelse(runif(n_sim) < prior_weight, 1L, 2L)
    deltas <- ifelse(comp == 1L, rnorm(n_sim, prior_mean, prior_sd), rnorm(n_sim, vague_mean, vague_sd))
  }
  hits <- run(deltas)
  mc <- function(p) sqrt(p * (1 - p) / n_sim)
  summarise <- function(h) lapply(setNames(colnames(h), colnames(h)), function(k) list(p = mean(h[, k]), mc_se = mc(mean(h[, k]))))
  results <- lapply(hits, summarise)
  by_component <- NULL
  if (is.null(true_effect)) {
    by_component <- lapply(hits, function(h) list(
      informative = as.list(colMeans(h[comp == 1L, , drop = FALSE])),
      vague = if (any(comp == 2L)) as.list(colMeans(h[comp == 2L, , drop = FALSE])) else NULL))
  }

  # Null scenarios: the true effect sits on the NI boundary of each estimand in turn.
  null <- lapply(names(boundary), function(est) {
    h <- run(rep(boundary[[est]], n_sim), "hba1c_ni")[[est]][, "hba1c_ni"]
    p <- mean(h)
    list(estimand = est, efficacy_effect_at_boundary = boundary[[est]], type1_hba1c_ni = p, mc_se = mc(p),
         controls_alpha = p <= alpha + 3 * mc(p))
  })

  list(
    n_per_arm = n_per_arm, margin = margin, alpha_one_sided = alpha, hierarchy = hierarchy,
    effect = if (!is.null(true_effect)) list(type = "fixed", efficacy = true_effect, treatment_regimen = tr_effect(true_effect))
             else list(type = "prior", prior_mean = prior_mean, prior_sd = prior_sd, prior_weight = prior_weight,
                       vague_mean = vague_mean, vague_sd = vague_sd,
                       treatment_regimen_at_prior_mean = tr_effect(prior_mean)),
    quantity = if (is.null(true_effect)) "assurance (probability of success averaged over the prior)" else "power",
    results = results, by_component = by_component, null_scenarios = null,
    assumptions = P[setdiff(names(P), "chol")],
    n_sim = n_sim, seed = seed,
    label = "ESTIMATED"
  )
}

#' Closed-form assurance for the HbA1c superiority test of `design_assurance`'s model.
#' The estimate is treated as normal with a known SE, and the prior on the efficacy effect is
#' a normal mixture. Then the estimate of component k is marginally N(m_k, s_k^2 + SE^2), and
#'   assurance(n) = sum_k w_k Phi((-z SE(n) - m_k) / sqrt(s_k^2 + SE(n)^2)).
#' The treatment-regimen effect is linear in the efficacy effect (tr0 + slope * delta), so it
#' maps the prior onto that estimand. SE(n) = c / sqrt(n): c comes from the analysed numbers
#' (efficacy: on-treatment, non-rescued patients) or from the stratified variance of the
#' treatment-regimen estimator, with its between-stratum term evaluated at the prior mean.
#' Returns the curve, its ceiling (n -> infinity) and a lower bound on n for each target.
#' Success under hierarchy (hba1c_ni, hba1c_sup) is the superiority test, because a margin
#' above 0 makes superiority imply non-inferiority.
assurance_closed <- function(n_per_arm, prior_mean, prior_sd, prior_weight = 1, vague_mean = 0, vague_sd = 1,
                             alpha = 0.025, estimand = c("treatment_regimen", "efficacy"),
                             targets = c(0.6, 0.7, 0.8), ...) {
  estimand <- match.arg(estimand)
  check_num(prior_sd, "prior_sd", 0); check_num(prior_weight, "prior_weight", 0, 1); check_prob(alpha, "alpha")
  P <- design_params(list(...))
  z <- qnorm(1 - alpha); s <- P$sd_hba1c; mu0 <- P$hba1c_control
  m <- function(a, mu) arm_means(mu, P$p_disc[a], P$p_rescue[a], P$retain, P$rescue_hba1c)
  if (estimand == "efficacy") {
    tr0 <- 0; slope <- 1
    c2 <- s^2 * sum(1 / ((1 - P$p_disc) * (1 - P$p_rescue)))
  } else {
    tr0 <- m(2, mu0) - m(1, mu0); slope <- m(2, mu0 + 1) - m(1, mu0) - tr0
    arm_var <- function(a, mu) {                     # n * Var of one arm's stratified mean
      pd <- P$p_disc[a]; pr <- (1 - pd) * P$p_rescue[a]; po <- 1 - pd - pr
      pis <- c(po, pr, pd); obs <- c(1, 1, 1 - P$p_missing_given_disc)
      ms <- c(mu, mu + P$rescue_hba1c, P$retain * mu); mbar <- sum(pis * ms)
      sum(pis[pis > 0] * s^2 / obs[pis > 0]) + sum(pis * (ms - mbar)^2)
    }
    c2 <- arm_var(1, mu0) + arm_var(2, mu0 + prior_mean)
  }
  comps <- data.frame(w = c(prior_weight, 1 - prior_weight), m = tr0 + slope * c(prior_mean, vague_mean),
                      s = abs(slope) * c(prior_sd, vague_sd))
  comps <- comps[comps$w > 0, ]
  A <- function(n) { se <- sqrt(c2 / n); sum(comps$w * pnorm((-z * se - comps$m) / sqrt(comps$s^2 + se^2))) }
  ceiling <- sum(comps$w * ifelse(comps$s > 0, pnorm(-comps$m / pmax(comps$s, 1e-12)), as.numeric(comps$m < 0)))
  # Lower bound on n. Prior spread only lowers assurance when it is above 1/2, and a vague
  # component centred at or above 0 contributes at most 1/2, so reaching target t needs the
  # informative component's point power to reach t' = (t - (1 - w) / 2) / w at least.
  inf <- comps[1, ]
  n_bound <- vapply(targets, function(t) {
    tp <- (t - (1 - prior_weight) / 2) / prior_weight
    if (t >= ceiling) return(Inf)
    if (prior_weight < 1 && vague_mean < 0) return(NA_real_)
    if (tp >= 1 || inf$m >= 0) return(Inf)
    c2 * ((z + qnorm(tp)) / inf$m)^2
  }, 0)
  n_needed <- vapply(targets, function(t) {
    if (t >= ceiling) return(Inf)
    f <- function(n) A(n) - t
    if (f(1e7) < 0) return(Inf)
    uniroot(f, c(2, 1e7), tol = 1e-6)$root
  }, 0)
  list(estimand = estimand, assurance = vapply(n_per_arm, A, 0), n_per_arm = n_per_arm,
       ceiling = ceiling, targets = targets, n_needed = n_needed, n_lower_bound = n_bound,
       effect_on_analysis_scale = list(intercept = tr0, slope = slope), se_constant = sqrt(c2),
       method = "closed form (normal estimate with known SE, normal-mixture prior)", label = "APPROXIMATE")
}
