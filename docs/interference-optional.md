# Optional module: interference audit

[← Back to README](../README.md)

Use it when units may affect each other's outcomes. It is not part of the T2D workflow: an
individually randomised incretin trial has only weak channels (clinicians applying what they
learn to both arms, shared household meals and weight change, CGM habits), so the core tools assume
no interference. The module was a separate project, `interferenceAudit`, merged here with its git
history; the code is `python/statloop/interference/`.

**How it fits StatLoop.** The screen is LLM work with web search, so it runs on the host, outside
the sealed containers (`stats` and `gate` have no internet). Its output is text with citations that
may be wrong. The statistician reviews `report.md`, and only a reviewed copy goes into `data/docs/`,
where the StatLoop agent can read it with `read_document`. Agent 5's sample sizes are LLM
arithmetic, not registry tool results: treat them as rough until they are recomputed. Not built yet
(see [Next steps](#next-steps)): R registry tools for cluster designs and gate rules for them.

Clinical trials usually randomize individuals, but many interventions spill over: treating one patient can protect the people they live with, a clinician who learns a new practice applies it to both arms, and participants share information, pills, and habits. Where that happens, an individually randomized trial measures the wrong effect, and treating whole clusters (a household, a ring of contacts, a ward, a village) may deliver larger health gains. Given a free-text description of a trial setting (the condition, the population, the interventions and how they are delivered, and the outcomes), this workflow maps the interference, finds how earlier trials and the causal inference literature handled it, and writes design plans for the most promising cluster-level ideas. A human in the loop is still needed to verify the output, maintaining proper skepticism, since AI will still suggest things that don't make sense operationally, ethically, or even methodologically (it will frequently admit that it made something up). The plans are for discussion with trialists, statisticians, and an ethics committee, not finished protocols.

It is scoped to **phase III and phase IV** trials: confirmatory, pragmatic, comparative-effectiveness, and post-marketing studies, where the question is what happens when an intervention is rolled out and spillover matters most. Dose and short-term safety are taken as established by earlier phases. If the input describes an earlier-phase trial, the agents frame their ideas as the phase III/IV trial that would follow it.

## When to run it

It is designed for two cases:

- **A user wants to test an idea.** Pass it with `--ideas`. Agents 4 and 5 critique it, score it alongside the generated cards, and write a full plan for it unless it is unsound or unethical. Reusing the research from an earlier run, this takes about 8-10 minutes.
- **Whenever a phase III or IV trial, or a rollout, is being planned.** A new intervention, delivery channel, or population can create new interference. A full run maps the interference channels and searches for how earlier trials and the causal inference literature handle them. It takes about 16 minutes.

## Time and cost

- **Full run:** about 16 minutes on `claude-opus-5-5` at medium effort (measured on the earlier subscription-product version of the prompts; not yet re-measured on the clinical trial version).
- **Idea only (`--ideas`, research reused):** about 8-10 minutes.
- **Cost:** runs through Claude Code use a Claude subscription, so there is no separate per-run charge. The per-token cost on the Anthropic API has not been recorded.

## Workflow

Five agents run in sequence on `claude-opus-5-5` (medium effort), each seeing the description and every earlier agent's output. A short summary comes last.

| Step | Web searches | What it does | Output |
|---|---|---|---|
| 1. Interference mapper | up to 6 | Checks standard of care, the interventions' regulatory status, transmission parameters, registered trials and their phase, and who enrolls and consents; maps units, levers × outcomes, and interference channels, with the bias each causes in an individually randomized trial | `01_interference.md` |
| 2. Researcher | up to 15 | Finds earlier phase III/IV trials that faced each channel, and the relevant causal inference literature; flags unverified citations | `02_research.md` |
| 3. Idea generator | none | Writes 6-10 short idea cards (cluster-level treatment strategies or trial designs) | `03_cards.md` |
| 4. Critic and selector | up to 8 | Spot-checks facts and citations, critiques each card on method, feasibility, ethics, and phase III/IV fit, scores and ranks them, and picks the top 2-3 with a brief for each | `04_critique.md` |
| 5. Plan writer | none | Full plans for the picks only: phase and the decision it informs (label, guideline, rollout), arms, cluster, consent model, design, estimands (direct, indirect, total, overall), endpoints, power math with the design effect shown step by step, sites and timeline, monitoring and stopping rules, decision rule | `05_plans.md` |
| Summary | none | Summarizes each planned idea without ranking or recommending: the idea, phase, which outcomes it promotes, interventions and cluster, why cluster-level, design, consent, size needed, caveats | `report.md` |

```mermaid
flowchart TD
    IN[/"Trial description<br/>data/interference/*.md"/] --> A1
    A1["1. Interference mapper<br/>web: 6"] -->|01_interference.md| A2
    A2["2. Researcher<br/>web: 15"] -->|02_research.md| A3
    A3["3. Idea generator"] -->|03_cards.md| A4
    IDEAS[/"Your ideas (optional)<br/>--ideas"/] -.-> A4
    IDEAS -.-> A5
    IDEAS -.-> S
    A4["4. Critic and selector<br/>web: 8"] -->|04_critique.md<br/>top 2-3 picks| A5
    A5["5. Plan writer"] -->|05_plans.md| S
    S["Summary"] -->|06_summary.md| R[/"report.md"/]
```

Each agent also receives the trial description and every earlier agent's output. In
`python/statloop/interference/graph.py` each box is a LangGraph node; `--draw` prints the graph
LangGraph built.

## Usage

From the repository root, with [uv](https://docs.astral.sh/uv/) (no Docker needed):

```bash
uv run --project python --extra agent python -m statloop.interference.pipeline data/interference/mk1406_anchor.md
```

- **Billing:** runs through Claude Code (`claude -p`) on your Claude subscription by default, or the Anthropic API if `ANTHROPIC_API_KEY` is set (`--backend` to choose).
- **Output:** `runs/interference/<timestamp>/` (gitignored). Read `report.md` first.
- **Resume:** `--run-dir runs/interference/<timestamp>` skips finished steps and reuses that run's recorded input. Delete a step's file to rerun just that step.
- **Your own ideas:** `--ideas my_ideas.md` sends them straight to Agents 4 and 5. Agent 4 scores them like any card and plans them unless they are unsound. To skip the research, copy `01`-`03` from an earlier run into a new `--run-dir`; Agents 4-5 then take about 8-10 minutes.
- **Prompts:** `python/statloop/interference/prompts.py`.
- **LangGraph:** `python -m statloop.interference.graph` runs the same workflow as a LangGraph `StateGraph`, with the same flags, outputs, and resume behavior. Each stage is a node, and the state holds every finished stage's output. `--draw` prints the graph as Mermaid.
- **Hand-off to StatLoop:** after review, copy the parts you rely on (usually `01_interference.md` and `report.md`) into `data/docs/`.

## Focus: Merck's MK-1406 (CD388) and the ANCHOR phase III trial

The project is currently aimed at one drug and trial, described in [`data/interference/mk1406_anchor.md`](../data/interference/mk1406_anchor.md) with a source link for each fact. MK-1406 is a long-acting antiviral, not a vaccine: one 450 mg dose is meant to prevent influenza for a whole season. Merck acquired it with Cidara Therapeutics (announced 2025-11-14, about $9.2 billion). The question is whether giving it to whole clusters (a high-risk person's household, or a whole care home including staff) protects more people than giving it to high-risk individuals alone.

**Status as of 2026-12-03:**

| | |
|---|---|
| Trial | ANCHOR, [NCT07159763](https://clinicaltrials.gov/study/NCT07159763): phase III, randomized, placebo-controlled, quadruple-masked |
| Population | ages 12+ at higher risk of influenza complications: chronic conditions or 65+ (Stratum A), immunocompromised (Stratum B) |
| Primary endpoint | RT-PCR-confirmed influenza-like illness, from 7 days to 24 weeks after the dose |
| Status | Recruiting (registry last updated 2026-11-17); started 2025-09-25 |
| Enrollment | 6,000 reached in the Northern Hemisphere (US, UK) on 2025-11-24; registry now estimates 10,000 |
| Expected readout | January 2027 in Merck's Q4 2025 presentation; primary completion estimated 2027-07-02 |
| Results | None published yet. Phase IIb NAVIGATE met its endpoints; 76% efficacy at 450 mg over 24 weeks is reported but not checked against the primary publication |
| Regulatory | FDA Breakthrough Therapy (Oct 2025) and Fast Track (Jun 2023); one positive phase III is expected to be enough for a BLA |
| Spillover | ANCHOR does not enroll or measure household members or other contacts |

Sources: [ClinicalTrials.gov](https://clinicaltrials.gov/study/NCT07159763), [Merck acquisition release](https://www.merck.com/news/merck-to-acquire-cidara-therapeutics-inc-diversifying-its-portfolio-to-include-late-phase-antiviral-agent/), [Cidara enrollment release](https://www.biospace.com/press-releases/cidara-therapeutics-reaches-target-enrollment-of-phase-3-anchor-trial-evaluating-cd388-for-prevention-of-seasonal-influenza-in-high-risk-populations), [Merck Q4 2025 presentation](https://www.merck.com/wp-content/uploads/sites/124/2026/02/4Q25-Merck-Earnings-Presentation.pdf), [Nature Medicine](https://www.nature.com/articles/s41591-026-04791-y). Re-check before relying on them; the input file marks what is unverified. No example run has been saved yet.

The earlier version of this project audited subscription products, using The New York Times as the example. Its prompts are in git history (commit `c6e6bf5`); its example runs were never committed.

## Next steps

1. **`cluster_sample_size` (EXACT):** design effect 1 + (m̄ − 1)ρ, with an adjustment for unequal
   cluster sizes and a small-sample correction for few clusters, tested against published
   cluster-trial sizing. Agent 5's arithmetic would then be checked by a registry tool.
2. **`interference_assurance` (ESTIMATED):** a simulation of household or ring clusters, with
   two-stage randomisation as an option. It would report the direct, indirect, total and overall
   effects (Hudgens & Halloran 2008) and how far an individually randomised estimate is biased.
3. **Gate rules,** like rules 6 and 7. A cluster power finding needs an ICC with a logged source,
   and it must name its interference estimand; estimands are never mixed silently.
4. **A graph phase,** `memo --interference`: read the reviewed screen → sign-off → cluster design.

