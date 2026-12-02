# --- Multiplicity ---------------------------------------------------------------------

graph_reject <- function(p, w, G, alpha) {
  J <- seq_along(p); rej <- logical(length(p))
  repeat {
    cand <- J[p[J] <= w[J] * alpha]
    if (!length(cand)) break
    j <- cand[1]; rej[j] <- TRUE
    rest <- setdiff(J, j)
    w2 <- w; G2 <- G
    for (l in rest) {
      w2[l] <- w[l] + w[j] * G[j, l]
      for (k in rest) if (l != k) {
        den <- 1 - G[l, j] * G[j, l]
        G2[l, k] <- if (den > 0) (G[l, k] + G[l, j] * G[j, k]) / den else 0
      }
    }
    w <- w2; G <- G2; w[j] <- 0; J <- rest
  }
  rej
}

#' Check a graphical multiple-testing procedure (Bretz et al. 2009). The structure check is
#' exact: a graph with non-negative weights summing to at most 1 and transition rows summing
#' to at most 1 (zero diagonal) controls the familywise error rate in the strong sense.
#' The FWER is also estimated by simulation over every configuration of true nulls, with
#' false hypotheses set far from the null, so an invalid graph shows its actual inflation.
graph_check <- function(hypotheses, weights, transitions, alpha = 0.025, corr = NULL, n_sim = 10000, seed = 1) {
  k <- length(hypotheses)
  as_mat <- function(x) if (is.matrix(x)) matrix(as.numeric(x), nrow(x), ncol(x))
                       else matrix(as.numeric(unlist(x)), length(x), byrow = TRUE)
  w <- as.numeric(weights)
  if (k < 1 || k > 8 || length(w) != k) stop("give 1 to 8 hypotheses, with one weight each", call. = FALSE)
  if (length(unlist(transitions)) != k * k) stop("transitions must be a k x k matrix", call. = FALSE)
  G <- as_mat(transitions)
  check_prob(alpha, "alpha")
  problems <- character()
  if (any(w < 0)) problems <- c(problems, "negative initial weights")
  if (sum(w) > 1 + 1e-9) problems <- c(problems, sprintf("initial weights sum to %.3g > 1", sum(w)))
  if (any(G < 0)) problems <- c(problems, "negative transition weights")
  if (any(abs(diag(G)) > 1e-12)) problems <- c(problems, "a hypothesis passes weight to itself")
  rs <- rowSums(G)
  for (i in which(rs > 1 + 1e-9)) problems <- c(problems, sprintf("%s passes total weight %.3g > 1", hypotheses[i], rs[i]))
  R <- if (is.null(corr)) diag(k) else as_mat(corr)
  set.seed(seed)
  Z <- matrix(rnorm(n_sim * k), n_sim, k) %*% chol(R)
  configs <- as.matrix(expand.grid(rep(list(c(TRUE, FALSE)), k)))[-2^k, , drop = FALSE]  # TRUE = null true
  configs <- configs[rowSums(configs) > 0, , drop = FALSE]
  fwer <- apply(configs, 1, function(true_null) {
    shift <- ifelse(true_null, 0, 10)
    mean(vapply(seq_len(n_sim), function(i) {
      p <- pnorm(Z[i, ] + shift, lower.tail = FALSE)
      any(graph_reject(p, w, G, alpha) & true_null)
    }, logical(1)))
  })
  worst <- which.max(fwer)
  list(
    valid_structure = length(problems) == 0, problems = problems,
    max_fwer = fwer[worst], mc_se = sqrt(fwer[worst] * (1 - fwer[worst]) / n_sim),
    worst_true_nulls = hypotheses[configs[worst, ]],
    controls_fwer = length(problems) == 0,
    alpha = alpha, n_sim = n_sim,
    note = "max_fwer is the largest of several Monte Carlo estimates, so it runs slightly high; the structure check is the guarantee",
    label = if (length(problems)) "ESTIMATED" else "EXACT"
  )
}
