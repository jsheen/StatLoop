# HTTP layer over R/tools.R. Reachable only from the gate (internal network).
# Each tool is POST /<name>; the JSON body is passed as the function's arguments.
source("/app/R/tools.R")

TOOLS <- list(
  two_prop_sample_size = two_prop_sample_size, exact_type1_error = exact_type1_error,
  ni_sample_size = ni_sample_size, nma = nma_normal, design_assurance = design_assurance,
  graph_check = graph_check, design_longitudinal = design_longitudinal, site_selection = site_selection)

endpoint <- function(f) {
  force(f)
  function(req, res) tryCatch(do.call(f, req$body), error = function(e) {
    res$status <- 400
    list(error = conditionMessage(e))
  })
}

json <- plumber::serializer_unboxed_json()
router <- plumber::pr_get(plumber::pr(), "/health", function() list(status = "ok", r = R.version.string), serializer = json)
for (name in names(TOOLS)) router <- plumber::pr_post(router, paste0("/", name), endpoint(TOOLS[[name]]), serializer = json)
plumber::pr_run(router, host = "0.0.0.0", port = 8000, docs = FALSE)
