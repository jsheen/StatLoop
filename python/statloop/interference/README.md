# interferenceAudit

Clinical trials usually randomize individuals, but many interventions spill over: treating one patient can protect the people they live with, a clinician who learns a new practice applies it to both arms, and participants share information, pills, and habits. Where that happens, an individually randomized trial measures the wrong effect, and treating whole clusters (a household, a ring of contacts, a ward, a village) may deliver larger health gains. Given a free-text description of a trial setting (the condition, the population, the interventions and how they are delivered, and the outcomes), this agentic workflow maps the interference, finds how earlier trials and the causal inference literature handled it, and writes design plans for the most promising cluster-level ideas. A human in the loop is still needed to verify the output, maintaining proper skepticism, since AI will still suggest things that don't make sense operationally, ethically, or even methodologically (it will frequently admit that it made something up). The plans are for discussion with trialists, statisticians, and an ethics committee, not finished protocols.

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

## Usage

```bash
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
.venv/bin/python -m interference_audit.pipeline inputs/mk1406_anchor.md
```

- **Billing:** runs through Claude Code (`claude -p`) on your Claude subscription by default, or the Anthropic API if `ANTHROPIC_API_KEY` is set (`--backend` to choose).
- **Output:** `runs/<timestamp>/`. Read `report.md` first.
- **Resume:** `--run-dir runs/<timestamp>` skips finished steps and reuses that run's recorded input. Delete a step's file to rerun just that step.
- **Your own ideas:** `--ideas my_ideas.md` sends them straight to Agents 4 and 5. Agent 4 scores them like any card and plans them unless they are unsound. To skip the research, copy `01`-`03` from an earlier run into a new `--run-dir`; Agents 4-5 then take about 8-10 minutes.
- **Prompts:** `interference_audit/prompts.py`.
- **LangGraph:** `.venv/bin/python -m interference_audit.graph inputs/mk1406_anchor.md` runs the same workflow as a LangGraph `StateGraph` (`interference_audit/graph.py`), with the same flags, outputs, and resume behavior. Each stage is a node, and the state holds every finished stage's output. `--draw` prints the graph as Mermaid.

## Focus: Merck's MK-1406 (CD388) and the ANCHOR phase III trial

The project is currently aimed at one drug and trial, described in [`inputs/mk1406_anchor.md`](inputs/mk1406_anchor.md) with a source link for each fact. MK-1406 is a long-acting antiviral, not a vaccine: one 450 mg dose is meant to prevent influenza for a whole season. Merck acquired it with Cidara Therapeutics (announced 2025-11-14, about $9.2 billion). The question is whether giving it to whole clusters (a high-risk person's household, or a whole care home including staff) protects more people than giving it to high-risk individuals alone.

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

The earlier version of this project audited subscription products, using The New York Times as the example; that version and its example runs are in git history (commit `c6e6bf5`).
