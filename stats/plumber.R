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
