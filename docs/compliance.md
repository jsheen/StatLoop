# GxP and HIPAA: what StatLoop has and what it lacks

[← Back to README](../README.md)

StatLoop is a prototype and makes **no compliance claim**. This page maps its design onto the
expectations it would have to meet in a regulated setting. The statistical content of the
guidances (estimands, margins, multiplicity) is in the [regulatory map](regulatory-map.md).

## GxP (GAMP 5; 21 CFR Part 11 for electronic records and signatures)

| Expectation | In StatLoop | Gap |
|---|---|---|
| Validated system | 168 R and 36 Python tests against closed forms and published designs, run when each image is built; images pinned by digest | Formal validation package: user requirements, risk assessment, traceability from requirements to tests |
| Audit trail | Every call logged: time, run ID, argument and result hashes, decision, image tag, model, prompt hash. Records are hash-chained, so editing or deleting a line is detected (`statloop.gate.audit.verify`) | Does not record *who* made a call; no secure off-host copy |
| Reproducibility | Fixed seeds, pinned images, a dated package snapshot, version control | Formal change control and release records |
| Electronic signatures | The statistician's sign-off is a workflow step | No signed, attributable sign-off record |
| Access control | Network isolation between containers | No user accounts or roles |
| Use of AI | The LLM never computes a number that reaches a decision (FDA's risk-based credibility framework); every finding cites a logged run | Model version drift; the agent benchmark has not been run |

## HIPAA

StatLoop uses only published trial summaries and public aggregate data (CDC PLACES,
ClinicalTrials.gov), so it holds no protected health information and HIPAA does not apply yet.
Design choices that would carry over:
- the audit log stores hashes, never document text
- the stats and gate containers have no internet access; only the agent reaches the LLM

Before using patient-level real-world data (RWD) it would need:
- de-identification before anything reaches the model
- a business associate agreement with the model provider (for example through Amazon Bedrock)
- access controls and limits on how long data is kept
