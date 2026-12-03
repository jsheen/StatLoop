# Development and tests

[← Back to README](../README.md)

CI (`.github/workflows/ci.yml`) runs on every push and pull request. It runs the R tests, then
the Python tests, then builds both images and runs the end-to-end smoke test. CI makes no Claude
API calls.

```sh
cd stats && Rscript -e 'source("R/tools.R"); testthat::test_dir("tests/testthat")'
cd python && STATLOOP_GATE_AUTOSTART=0 uv run --extra agent pytest
```

The T2D tests check the tools against closed forms (textbook NI formula, Bucher indirect
comparison, inverse-variance pooling, shared-arm covariance) and published designs. The NI formula
gives 464 per arm for SURPASS-2's stated assumptions, against the 468 the paper implies. The tests
also check that the simulation matches the analytic power when there are no intercurrent events,
and that an invalid graph shows its 1 − 0.975² FWER.

Reference values from the brief are checked in the tests: n = 162.3 per arm for
p0 = 0.30, p1 = 0.45, one-sided α = 0.025 and 80% power, and an exact α of 0.0249 at p = 0.30
with 163 per arm. The maximum α over all null rates is 0.0262 at p = 0.5, above the nominal
0.025, and `exact_type1_error` reports this (`controls_alpha: false`).

## Benchmarks (no LLM)

All five run from `stats/` with a fixed seed and write markdown reports to `benchmark/results/`:

| Script | Report | Run time |
|---|---|---|
| `Rscript ../benchmark/quantitative/run.R` | `quantitative.md` (prior validation, design efficiency) | about 2 min |
| `Rscript ../benchmark/quantitative/longitudinal.R` | `longitudinal.md` | about 80 s |
| `Rscript ../benchmark/quantitative/sites.R` | `sites.md`, maps | about 3 min |
| `Rscript ../benchmark/quantitative/propagation.R` | `propagation.md`, assurance curves and sensitivity chart | about 20 s |
| `Rscript ../benchmark/optional/pkpd.R` | `pkpd.md`, trajectories (optional PK/PD module) | about 15 s |
