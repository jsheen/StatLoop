# Registry tools: validated statistics the agent may parameterize but never write.
# Each function is pure (no I/O) so it can be unit-tested without the API layer.

check_prob <- function(x, name) {
  if (!is.numeric(x) || length(x) != 1 || is.na(x) || x <= 0 || x >= 1) {
    stop(sprintf("%s must be a single number strictly between 0 and 1", name), call. = FALSE)
  }
}

check_n <- function(n) {
  if (!is.numeric(n) || length(n) != 1 || is.na(n) || n < 1 || n != round(n) || n > 2000) {
    stop("n must be a whole number between 1 and 2000", call. = FALSE)
  }
}

#' Per-arm sample size for comparing two proportions.
#' One-sided pooled z-test, normal approximation.
two_prop_sample_size <- function(p0, p1, alpha = 0.025, power = 0.8) {
  check_prob(p0, "p0"); check_prob(p1, "p1")
  check_prob(alpha, "alpha"); check_prob(power, "power")
  if (p1 == p0) stop("p1 must differ from p0", call. = FALSE)
  pbar <- (p0 + p1) / 2
  num <- qnorm(1 - alpha) * sqrt(2 * pbar * (1 - pbar)) +
    qnorm(power) * sqrt(p0 * (1 - p0) + p1 * (1 - p1))
  n <- num^2 / (p1 - p0)^2
  list(
    n_per_arm_exact = n,
    n_per_arm = ceiling(n),
    method = "one-sided pooled z-test, normal approximation",
    label = "EXACT"
  )
}

# Rejection region of the one-sided pooled z-test, as an (n+1) x (n+1) 0/1 matrix
# indexed by [x0 + 1, x1 + 1] (control and treatment responders).
rejection_region <- function(n, alpha) {
  x0 <- matrix(0:n, n + 1, n + 1)
  x1 <- t(x0)
  ph <- (x0 + x1) / (2 * n)
  se <- sqrt(ph * (1 - ph) * 2 / n)
  z <- ifelse(se > 0, (x1 - x0) / n / se, 0)
  (z > qnorm(1 - alpha)) * 1
}

#' Exact type I error of the pooled z-test with n per arm, by enumerating every
#' outcome instead of simulating. Returns alpha at p (if given) and its maximum
#' over a grid of common null response rates.
exact_type1_error <- function(n, alpha = 0.025, p = NULL, grid_step = 0.005) {
  check_n(n); check_prob(alpha, "alpha")
  if (!is.null(p)) check_prob(p, "p")
  R <- rejection_region(n, alpha)
  size_at <- function(q) {
    d <- dbinom(0:n, n, q)
    as.numeric(t(d) %*% R %*% d)
  }
  grid <- seq(grid_step, 1 - grid_step, by = grid_step)
  sizes <- vapply(grid, size_at, numeric(1))
  i <- which.max(sizes)
  list(
    n_per_arm = n,
    nominal_alpha = alpha,
    p = p,
    alpha_at_p = if (is.null(p)) NULL else size_at(p),
    sup_alpha = sizes[i],
    sup_at_p = grid[i],
    controls_alpha = sizes[i] <= alpha,
    grid_step = grid_step,
    label = "EXACT"
  )
}
