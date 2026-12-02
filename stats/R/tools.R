# Registry tools: validated statistics the agent may parameterize but never write.
# Each function is pure (no I/O) so it can be unit-tested without the API layer.
# This file loads the modules; source it from anywhere.
local({
  here <- NULL
  for (i in rev(seq_len(sys.nframe()))) if (!is.null(sys.frame(i)$ofile)) { here <- dirname(sys.frame(i)$ofile); break }
  if (is.null(here)) here <- "R"
  for (f in c("sizing.R", "nma.R", "design.R", "multiplicity.R", "sites.R", "longitudinal.R")) source(file.path(here, f))
})
