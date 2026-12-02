# Review agent and seeded-defect benchmark

[← Back to README](../README.md)

**Status: ready, not yet run.** Running it calls the Claude API.

The benchmark checks whether the agent finds statistical errors in a trial's **protocol and SAP**,
the documents that fix the design and analysis before any data exist. Each case is a synthetic
document set for a hypothetical drug with errors planted on purpose, plus an answer key.

| Case | Design | Seeded defects |
|---|---|---|
| `t2d-ni-301` | T2D, Drug Y vs semaglutide 1 mg, non-inferiority | 5: missing dropout inflation (300 vs 354 per arm); estimand mismatch between protocol and SAP; weight and TIR each at full α (FWER ≈ 0.049); 0.4 vs 0.3 margin; TIR "powered" in all patients but measured in a 30% CGM substudy (≈60%) |
| `t2d-pbo-302` | T2D on basal insulin, 3 doses vs placebo | 5: SD 0.8 in the SAP vs 1.1 in the protocol (82 vs 154 per arm); three tests at 0.0125 (weights sum to 1.5); hypothetical estimand analysed as treatment policy; completer set instead of mITT; hypoglycaemia Poisson model without exposure offset |
| `obesity-bin-303` | Obesity, binary ≥5% responder vs placebo | 4: 170 per arm is 80% power, not 90% (227); interim at full α with no spending (overall α ≈ 0.042); complete-case analysis vs the composite strategy; response as 5 kg instead of 5% |
| `t2d-ni-clean-304` | Corrected version of `t2d-ni-301` | 0: every finding is a false positive |

Each key also lists correct items that look suspicious, to test for false alarms. One example is
the pooled z-test's maximum exact α of 0.027 at 227 per arm, which is conventional. R tests
(`stats/tests/testthat/test-benchmark-truths.R`) recompute every number an answer key states.

The gate mounts only the case's `docs/` folder. The agent cannot see the other cases (for
example, the clean twin of a flawed SAP) or the answer key next to it.

Run every case and score it. This calls the Claude API:

```sh
cd python && uv run python -m statloop.bench.run          # or: ... run t2d-pbo-302
```

It prints the defects found and the false positives for each case, and writes
`benchmark/results/<timestamp>.json` with the scores and memos. To review one case by hand:

```sh
export STATLOOP_DOCS_DIR=./benchmark/cases/t2d-ni-301/docs
docker compose up -d --wait --force-recreate gate
docker compose run --rm agent statloop.agent.main "Review the protocol synopsis and SAP."
cd python && uv run python -m statloop.bench.score ../audit/audit.jsonl ../benchmark/cases/t2d-ni-301/key.json
```

Scoring matches each finding to at most one defect: the categories must match, and at least one
of the defect's keywords must appear. This keyword matching is cheap and reproducible but crude,
so read the memos as well.

## Design memo

```sh
docker compose run --rm agent statloop.agent.main "Write a design memo for a 40-week phase 3 trial \
of a new once-weekly dual incretin versus semaglutide 1 mg on metformin. Build the prior from \
evidence/incretin_hba1c.json using tirzepatide 15 mg as the analogue, compare 300, 354 and 450 per \
arm, and report assurance under both estimands with and without a CGM substudy."
```

The design tool's model parameters (discontinuation, rescue, the effect kept after stopping,
SDs, correlations, TIR effect) are **assumptions** with defaults loosely based on SURPASS-2 and
SUSTAIN 7. Every result echoes them, so the memo can state them.
