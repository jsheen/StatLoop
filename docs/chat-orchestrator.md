# Plan: one chat for every module

[← Back to README](../README.md)

**Status: plan, not built.**

## Goal

One place to ask. The statistician describes a trial or asks a question in a chat. StatLoop
proposes which modules matter and why, runs the ones the statistician confirms, stops for
sign-off where a phase needs it, and finishes with a memo. Every step is in the audit log.

It serves two uses:

- **Audit.** Check a protocol and SAP, or a trial registered on ClinicalTrials.gov, against the
  evidence and the rules: is it sized for the effect the evidence supports, does it control type
  I error, are the estimands consistent?
- **Improvement at least cost.** Propose changes to a design (sample size, duration, sites,
  estimand handling, covariate adjustment, real-world data) and keep those that reach the target
  probability of success for the lowest cost, each scored by registry tools.

What it must keep: the LLM plans and explains, every number that reaches a decision comes from
a registry tool through the gate, and output the gate has not checked (web research, LLM
arithmetic) is labelled as unverified until the statistician approves it.

## What exists

| Piece | Where | State |
|---|---|---|
| Agent that calls registry tools through the gate | `python/statloop/agent/main.py` | Works; one task per run, no chat |
| Phased workflows with sign-off (`memo`, `review`) | `python/statloop/agent/graph.py` | Works; terminal sign-off via LangGraph interrupts |
| Interference audit (five agents, web search) | `python/statloop/interference/` | Works; runs on the host, writes `report.md` |
| PK/PD ODE model | `stats/R/optional/pkpd.R` | R code only; **not a registry tool** |
| Real-world data: transportability (NHANES), real-world dropout | — | Not built |
| ClinicalTrials.gov API v2 client | `data/build_sites.py` | Used for site data; not yet for trial designs |
| DoubleVision research agenda | [`docs/doublevision.md`](doublevision.md) | Markdown only; no code yet |

## Design

```
statistician ⇄ chat agent (Claude)
                  │  tools = modules, not statistics
                  ├─ triage            → proposes a module plan; statistician edits and confirms
                  ├─ run_memo          → graph.py "memo"   → gate → stats   (sign-offs in chat)
                  ├─ run_review        → graph.py "review" → gate → stats   (sign-offs in chat)
                  ├─ run_pkpd_check    → gate → stats      (new registry tool)
                  ├─ run_transportability → gate → stats   (new registry tool, NHANES)
                  ├─ run_rwd_emulation → agents propose, gate checks, stats computes (EmulatRx-style)
                  ├─ audit_registered_trials → ClinicalTrials.gov → gate → stats
                  ├─ propose_improvements    → ideas from agents, each scored for cost and assurance
                  ├─ run_interference_audit → host, web search   [UNVERIFIED until approved]
                  └─ scout_improvements     → reads DoubleVision  [UNVERIFIED, suggestions only]
```

The chat agent never calls a statistics tool directly: it calls modules, and each module runs
its own phased workflow, whose tool calls go through the gate as today. This keeps one rule
true: the gate does not depend on the chat.

### Modules

| Module tool | Runs | Trust label | Work needed |
|---|---|---|---|
| `run_memo` | containers, through the gate | Checked (registry run IDs) | Wrap `build_graph("memo")`; surface interrupts in chat |
| `run_review` | containers, through the gate | Checked | Wrap `build_graph("review")` |
| `run_pkpd_check` | containers, through the gate | Checked | Register `pkpd.R` as a registry tool with a schema and tests |
| `run_transportability` | containers, through the gate | Checked | New R tool: reweight the trial effect to the NHANES T2D population; NHANES extract under `data/docs/` |
| `run_rwd_emulation` | containers, through the gate | Checked once `emulation_check` passes | See [Real-world data](#real-world-data-and-trial-emulation) |
| `audit_registered_trials` | host fetches the registry; containers compute | Checked (registry fields are data, not instructions) | See [Auditing registered trials](#auditing-registered-trials) |
| `propose_improvements` | host (ideas), containers (scores) | Ideas **unverified**; scores checked | See [Improvement at least cost](#improvement-at-least-cost) |
| `run_interference_audit` | host (needs web) | **Unverified** | Wrap `statloop.interference.graph`; result enters `data/docs/` only after approval |
| `scout_improvements` | host, read-only | **Unverified** | See [DoubleVision](#doublevision-the-improvement-scout) |

### Triage

From the trial description, the chat agent writes a short plan: each module, run or skip, and
one reason. For example: *individually randomised, so interference is weak: skip; HbA1c with
high real-world discontinuation: run the longitudinal design with real-world dropout rates.*
The statistician confirms or edits it before anything runs. The plan and the edits are logged.

### Sign-offs in chat

`graph.py` already pauses with an interrupt carrying the phase summary and its run IDs. The chat
shows that, and the statistician answers approve, revise (with a note) or stop, as at the
terminal now. Sign-offs are written to `audit.jsonl` (today they are only in graph state).

### Trust boundary

Unverified output is shown in a separate block with its label and is never passed into a
statistics tool. It reaches the gated workflow only as a document the statistician approved and
copied into `data/docs/`, the path the interference module already uses.

## Real-world data and trial emulation

Modelled on [EmulatRx](https://www.nature.com/articles/s41467-026-74501-2) (Weill Cornell, Nature
Communications 2026), where five agents (Supervisor, Trialist, Clinician, Informatician,
Statistician) write a protocol, find the cohort in EHR data, emulate the target trial and refine
it, with an expert able to pause and correct them. StatLoop's version keeps the agents for the
protocol and puts the checks in the gate:

1. **Agents propose** the target trial protocol: eligibility, treatment strategies, time zero,
   outcome, follow-up, confounders.
2. **`emulation_check` (gate rule)** blocks the emulation unless the protocol passes a checklist:
   eligibility assessed at time zero, treatment assigned at time zero (no immortal time), no
   post-baseline confounders, a stated estimand. This is DoubleVision's Thread E.
3. **Registry tools compute** the emulated effect, and its use downstream: a discounted
   component of the prior, real-world dropout and adherence for `design_longitudinal`, or the
   target population for transportability.
4. **Benchmark first.** Before an emulation informs a design, it must reproduce a completed trial
   with a known answer (as RCT-DUPLICATE did), and the agreement is reported with the result.

**Data.** EmulatRx used Weill Cornell's EHR. Patient-level EHR and claims data are not public, so
the module runs in three tiers: public summaries now (NHANES for the population, published
real-world discontinuation rates); public synthetic data to build and test the pipeline (CMS
synthetic claims, Synthea); real EHR or claims only where a user has access, inside their
environment.

## Auditing registered trials

`audit_registered_trials` takes an indication (for example type 2 diabetes, Phase 3, HbA1c
primary) and pulls the registered designs from the ClinicalTrials.gov API v2: arms and
comparator, enrolment, primary endpoint and timepoint, duration, start and completion dates, and
posted results where they exist. For each trial StatLoop asks what it would have recommended at
the time, and compares:

| Compared | How |
|---|---|
| Sample size and duration | Registered values vs StatLoop's design for the same question |
| Probability of success | Assurance of the registered design under the evidence-based prior |
| Type I error | At the margin, for both |
| Cost | From an assumed cost model (below) |
| What happened | Where results are posted: did the trial succeed, and was the prior's prediction within its interval? |

**No hindsight.** The prior for auditing a trial may use only evidence available before that
trial started. This becomes a gate rule (*time-sliced evidence*): an audit prior that includes a
trial completed after the audited trial's start date is refused. It reuses the leave-one-trial-out
machinery in [evidence and priors](evidence-and-priors.md), with a date cut-off in place of
leaving one trial out.

**What "better" can mean.** Registered trials meet constraints the registry does not record:
regulatory agreements, the safety database (ICH E1 expects about 1,500 exposed patients for a
chronic-use drug), several endpoints and countries, commercial goals. The audit reports where a
design looks oversized or undersized *for the stated primary question*, and says that this is not
the same as a better trial.

## Improvement at least cost

`propose_improvements` generates candidate changes, as the interference module generates idea
cards, and then scores each one with registry tools, never by LLM arithmetic:

- **Levers:** sample size, duration, allocation ratio, sites (speed vs representativeness),
  estimand and intercurrent-event handling, covariate adjustment (including prognostic scores,
  DoubleVision Thread D), a real-world data or emulation-informed prior.
- **Objective:** lowest cost subject to assurance at or above a target the statistician sets,
  type I error at or below α under every estimand, and the safety exposure floor.
- **Cost model:** per-patient cost, per-site start-up, and per-month running cost, all labelled
  ASSUMED and set by the statistician. Published pivotal-trial cost estimates are a starting
  point, not data.
- **Output:** a short list ranked by cost, each with its run IDs, what it trades away, and the
  assumption it is most sensitive to. The choice stays with the statistician.

## DoubleVision: the improvement scout

The chat draws on the [DoubleVision module](doublevision.md), but today only as a source of
suggestions, because DoubleVision has no code yet.

**Now (suggestions).** `scout_improvements` reads DoubleVision's agenda
(`docs/doublevision/bridging-biology-and-trials.md`, `causal-inference-and-ai.md`). The agent can
read only `data/docs/`, so a reviewed copy goes there, as with the interference report. It
maps the current trial to the threads (genetic priors, mechanistic twins, world models, vision,
emulation checks) and says which could improve this design, what data each would need, and
whether it can run today. Output is labelled unverified and is a to-do list for the
statistician, not an input to the design.

**Later (modules).** As each DoubleVision thread gets code, it becomes a registry tool and a
module, and the scout points at it instead of describing it:

| DoubleVision thread | Becomes | Gate rule |
|---|---|---|
| A. Genetic priors | `mr_prior` (drug-target MR → prior on the effect) | Extend rule 7: a prior may come from `nma` or `mr_prior` in the same session, scored by leave-one-trial-out |
| B. Mechanistic twins | extends `run_pkpd_check` | — |
| E. Emulation checks | `emulation_check` | New rule: a prior or assumption from a trial emulation is blocked unless the emulation passes the checklist |

DoubleVision asks whether pre-trial evidence predicts trial results; the rest of StatLoop is
where the answer is computed and checked.

## Build order

1. **Terminal chat** (`python -m statloop.agent.chat`): a conversation loop whose tools are
   `run_memo` and `run_review`, with sign-offs shown in the chat. Write sign-offs to the audit log.
2. **Triage** step and prompt; log the plan.
3. **Register PK/PD** as a gate tool, then add `run_pkpd_check`.
4. **Wrap the interference audit** with the unverified label and the approval step.
5. **`scout_improvements`** over a reviewed copy of the DoubleVision pages.
6. **Transportability** (NHANES) as a new registry tool and module.
7. **Registered-trial audit** on the T2D trials already in the evidence file (SUSTAIN and
   SURPASS), with the time-sliced evidence rule. These have posted results, so the audit can be
   scored against what happened.
8. **Cost model and `propose_improvements`**, starting with sample size, duration and sites,
   which existing tools already cover.
9. **Real-world data emulation**: the `emulation_check` rule, then a pipeline on synthetic data,
   benchmarked by reproducing a completed trial.
10. Web UI once the flow works in the terminal.

Tests at each step: module tools are fakes in unit tests (as `build_graph` already accepts a
`run` function), and the end-to-end checks run without an LLM.

## What this does and does not claim

A chat in front of statistical tools is not new (PowerGPT, Cytel's assistants), and neither is
agentic trial design on real-world data (EmulatRx). What this adds is checked computation,
gate-enforced rules and a full audit trail behind one entry point, and an audit of registered
trials that uses only the evidence available when each trial started. Whether that makes the agent more reliable than plain Claude is the question the
[review benchmark](review-benchmark.md) ablation answers, and the chat is also the interface a
user study would need.

## Open questions

- Should a sign-off move out of the agent's reach (a channel the agent cannot write to) so the
  gate can require it?
- Which module plan is the default when the description is vague: ask, or run `memo` only?
- Where the web UI runs, given the containers have no internet.
