# HTTP layer over R/tools.R. Reachable only from the gate (internal network).
source("/app/R/tools.R")

handle <- function(res, f) {
  tryCatch(f(), error = function(e) {
    res$status <- 400
    list(error = conditionMessage(e))
  })
}

num <- function(x) if (is.null(x)) NULL else as.numeric(x)

#* @get /health
#* @serializer unboxedJSON
function() list(status = "ok", r = R.version.string)

#* Per-arm sample size, two proportions.
#* @post /two_prop_sample_size
#* @serializer unboxedJSON
function(req, res) {
  b <- req$body
  handle(res, function() two_prop_sample_size(
    num(b$p0), num(b$p1),
    alpha = if (is.null(b$alpha)) 0.025 else num(b$alpha),
    power = if (is.null(b$power)) 0.8 else num(b$power)
  ))
}

#* Exact type I error by enumeration.
#* @post /exact_type1_error
#* @serializer unboxedJSON
function(req, res) {
  b <- req$body
  handle(res, function() exact_type1_error(
    num(b$n),
    alpha = if (is.null(b$alpha)) 0.025 else num(b$alpha),
    p = num(b$p)
  ))
}

#* Per-arm sample size, non-inferiority or superiority of means (lower is better).
#* @post /ni_sample_size
#* @serializer unboxedJSON
function(req, res) handle(res, function() do.call(ni_sample_size, req$body))

#* Bayesian network meta-analysis of contrast-level data.
#* @post /nma
#* @serializer unboxedJSON
function(req, res) handle(res, function() do.call(nma_normal, req$body))

#* Power or assurance of a two-arm T2D design under both estimands, with null scenarios.
#* @post /design_assurance
#* @serializer unboxedJSON
function(req, res) handle(res, function() do.call(design_assurance, req$body))

#* Validity and FWER of a graphical multiple-testing procedure.
#* @post /graph_check
#* @serializer unboxedJSON
function(req, res) handle(res, function() do.call(graph_check, req$body))

#* @post /site_selection
#* @serializer unboxedJSON
function(req, res) handle(res, function() do.call(site_selection, req$body))
