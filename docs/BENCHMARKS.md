# Benchmarks

**No participants took part.** The comparisons below are simulations and software measurements. A separate historical check used an external SMS corpus. These results describe software behavior under stated assumptions. They cannot establish that AEGIS improves real phone use.

## Summary

- **The default assumptions favor practice over watching.** With a demonstration worth 60% of an unaided attempt, the week-later advantage over a tutorial was 2.4–6.3 percentage points across five families. At equal learning value the lead disappeared in both families tested. A tutorial won when watching taught more. Retrieval practice research motivated the hypothesis (Roediger and Karpicke 2006). The learning rates remain unmeasured here.
- The simple two-in-a-row staircase matched or slightly exceeded adaptive retention in most families. Adaptive assistance reversed direction 1.1–2.5 times per 100 steps versus 11.6–18.7 for the staircase.
- Under default assumptions, removing all help raised week-later success and raised errors in every family. Treating helped successes as failures kept assistance near its maximum and produced the largest retention loss among the ablations.
- The memorized state and parameter mixture reduced errors at a small retention cost. The added value of adapting half-life was negligible on this short schedule.
- The model-based planner produced inconsistent gains and more errors than rotation. The app retains simple rotation.

## Reproduce

```sh
swift run -c release aegis-bench replay.json
python tools/check_benchmark.py replay.json --reference docs/results/benchmark.json
swift run -c release aegis-bench planner
python tools/touch_sensitivity.py --check
```

To refresh the published tables after reviewing a change, use `docs/results/benchmark.json` as the output and run `python tools/benchmark_tables.py`. Replay checks every experimental condition, finite values, ranges, paired differences and the repeated adaptive baseline. It compares seeded means, interval half-widths and scalar results within an absolute tolerance of 10⁻⁷ or a relative tolerance of 10⁻⁸. Timing, memory, platform and optional external corpus data are excluded from replay.

Threshold exploration (`aegis-bench calibrate`) uses 400 seeds starting at 0 in two families. The primary comparisons start at seed 1,000,000. Each seed generates five independent skill trajectories. Within a family each arm starts with the same skill parameters and streams of response times and action draws. Outcomes and subsequent training can differ. The app shares one pace estimate across skills. These simulations estimate pace separately per skill and hold layout schedules fixed. They isolate assistance decisions from the choice of layout.

The main experiment uses 12 repetitions on days 0, 2 and 5. The first six use layout 0, the next three layout 1 and the final three layout 2. Two of the five simulated steps have high stakes. The outcome is each simulated learner’s mean probability of acting unaided across five skills on an unseen layout seven days later. The simulator supplies the probabilities independently of the app’s estimate. An arm’s paired difference is the mean of the differences Dᵢ for individual synthetic learners. The displayed ± value is 1.96·SD(Dᵢ)/√n, based on their sample standard deviation. These approximate 95% intervals reflect Monte Carlo variability within the chosen model. They do not cover model uncertainty or adjust for multiple comparisons. A printed 0.000 may reflect rounding.

## Simulated people

| Family | Assumption | Same as the engine's model? |
|---|---|---|
| matched | sampled understanding and layout memory | Similar structure, with continuous parameters and different learning transitions |
| activation | memory strength decays as a power law | No |
| logistic | success is a logistic function of practice counts | No |
| memorizer | mostly learns positions, rarely the idea | No |
| erratic | activation memory with brief bursts of inattention | No |

Each arm meets the same 1,000 synthetic learners per family. The five families represent three mechanisms. The memorizer and erratic variants share the activation code. For the week-later comparison positive differences favor AEGIS.

## Main comparison

<!-- table:advantage -->

| AEGIS minus… | matched | activation | logistic | memorizer | erratic |
|---|---|---|---|---|---|
| Original report policy | +0.018 ± 0.004 | +0.044 ± 0.001 | +0.031 ± 0.001 | +0.022 ± 0.001 | +0.033 ± 0.001 |
| Fixed highlight | -0.001 ± 0.004 | +0.015 ± 0.001 | -0.001 ± 0.001 | +0.009 ± 0.001 | +0.008 ± 0.001 |
| Step-by-step tutorial | +0.024 ± 0.005 | +0.063 ± 0.001 | +0.043 ± 0.001 | +0.031 ± 0.001 | +0.048 ± 0.001 |
| Rehearsal without help | -0.007 ± 0.005 | -0.036 ± 0.001 | -0.033 ± 0.001 | -0.022 ± 0.001 | -0.031 ± 0.001 |
| Timetable fading | -0.005 ± 0.004 | -0.019 ± 0.001 | -0.020 ± 0.001 | -0.007 ± 0.000 | -0.017 ± 0.001 |
| Two-in-a-row staircase | -0.002 ± 0.004 | -0.005 ± 0.001 | -0.006 ± 0.001 | +0.000 ± 0.000 | -0.005 ± 0.001 |

<!-- end -->

The next table shows the range of costs across families.

<!-- table:costs -->

| Arm | Errors per step | Help level per step | Direction changes per 100 | Help shown when able | Alone when stuck |
|---|---|---|---|---|---|
| AEGIS adaptive | 0.10 to 0.17 | 1.51 to 1.82 | 1.1 to 2.5 | 0.34 to 0.65 | 0.06 to 0.16 |
| Original report policy | 0.06 to 0.10 | 2.47 to 2.57 | 1.9 to 2.2 | 0.56 to 0.80 | 0.10 to 0.13 |
| Fixed highlight | 0.07 to 0.11 | 2.00 to 2.00 | 0.0 to 0.0 | 1.00 to 1.00 | 0.00 to 0.00 |
| Step-by-step tutorial | 0.03 to 0.04 | 3.00 to 3.00 | 0.0 to 0.0 | 1.00 to 1.00 | 0.00 to 0.00 |
| Rehearsal without help | 0.26 to 0.54 | 0.00 to 0.00 | 0.0 to 0.0 | 0.00 to 0.00 | 1.00 to 1.00 |
| Timetable fading | 0.13 to 0.32 | 1.00 to 1.00 | 0.0 to 0.0 | 0.11 to 0.56 | 0.06 to 0.57 |
| Two-in-a-row staircase | 0.10 to 0.18 | 1.38 to 1.72 | 11.6 to 18.7 | 0.34 to 0.77 | 0.01 to 0.19 |

<!-- end -->

“Help shown when able” counts delivered help among steps whose simulated unaided success probability was at least 0.85. “Alone when stuck” counts no delivered help among steps below 0.50. These are probabilities known only to the simulator. Reversals count successive moves in opposite directions in the **planned** level, with separate histories for familiar and unfamiliar layouts.

## Ablations

Each row changes a component. The fixed half-life arm still applies decay but fixes the half-life of understanding at seven days, isolating the effect of adapting it with spacing. The hysteresis ablation also removes back-off and minimum dwell. Positive differences mean higher week-later success for the full engine. Read these alongside errors and help delivered.

<!-- table:ablation -->

| AEGIS minus… | matched | activation | logistic | memorizer | erratic |
|---|---|---|---|---|---|
| – help counts as failure | +0.024 ± 0.005 | +0.063 ± 0.001 | +0.043 ± 0.001 | +0.031 ± 0.001 | +0.048 ± 0.001 |
| – single parameter set | -0.006 ± 0.004 | -0.015 ± 0.001 | -0.012 ± 0.001 | -0.009 ± 0.000 | -0.012 ± 0.001 |
| – no memorized state | -0.003 ± 0.002 | -0.006 ± 0.000 | -0.004 ± 0.000 | -0.002 ± 0.000 | -0.004 ± 0.000 |
| – fixed seven-day half-life | +0.000 ± 0.000 | +0.000 ± 0.000 | -0.000 ± 0.000 | -0.000 ± 0.000 | +0.000 ± 0.000 |
| – no hysteresis or back-off | +0.002 ± 0.002 | +0.005 ± 0.000 | +0.006 ± 0.000 | +0.002 ± 0.000 | +0.004 ± 0.000 |
| – wait never stretches | +0.001 ± 0.001 | +0.002 ± 0.000 | +0.001 ± 0.000 | +0.001 ± 0.000 | +0.001 ± 0.000 |
| – help does not wait | -0.000 ± 0.003 | +0.008 ± 0.001 | +0.002 ± 0.001 | +0.005 ± 0.000 | +0.005 ± 0.000 |

<!-- end -->

<!-- table:ablationcosts -->

| Arm | Errors per step | Help level per step | Direction changes per 100 | Help shown when able | Alone when stuck |
|---|---|---|---|---|---|
| AEGIS adaptive | 0.10 to 0.17 | 1.51 to 1.82 | 1.1 to 2.5 | 0.34 to 0.65 | 0.06 to 0.16 |
| – help counts as failure | 0.03 to 0.04 | 2.99 to 2.99 | 0.0 to 0.0 | 0.98 to 1.00 | 0.00 to 0.00 |
| – single parameter set | 0.13 to 0.24 | 1.02 to 1.38 | 3.8 to 8.4 | 0.17 to 0.46 | 0.09 to 0.25 |
| – no memorized state | 0.11 to 0.19 | 1.34 to 1.70 | 1.5 to 3.3 | 0.22 to 0.56 | 0.06 to 0.22 |
| – fixed seven-day half-life | 0.10 to 0.17 | 1.51 to 1.82 | 1.1 to 2.6 | 0.34 to 0.65 | 0.06 to 0.16 |
| – no hysteresis or back-off | 0.09 to 0.15 | 1.63 to 2.00 | 5.2 to 8.5 | 0.39 to 0.68 | 0.05 to 0.13 |
| – wait never stretches | 0.09 to 0.16 | 1.57 to 1.88 | 1.0 to 2.6 | 0.37 to 0.68 | 0.03 to 0.13 |
| – help does not wait | 0.08 to 0.14 | 1.80 to 2.00 | 0.5 to 1.6 | 0.63 to 0.89 | 0.00 to 0.03 |

<!-- end -->

## Sensitivity

Across five families, adapting the half-life changed estimated week-later success by less than 0.002 percentage points in absolute value versus fixing it at seven days. This limited effect on a short training schedule offers no evidence for a more complex retention model. The half-life update remains a design hypothesis.

The comparison varies how much a demonstration teaches relative to acting independently (0.3, 0.6, 1.0 or 1.4) and how much an error teaches relative to success (0.3, 0.6 or 1.0). Each condition uses 300 synthetic learners in each of two families.

**Read this table before quoting any result above.** At 0.3 and 0.6, AEGIS beats the tutorial and the original policy in every cell. At 1.0 it ties or loses in every cell, and at 1.4 it loses in every cell. Against arms that give less help the pattern is broadly reversed.

<!-- table:sensitivity -->

| AEGIS minus… | Worst setting | Best setting | Settings where AEGIS is ahead |
|---|---|---|---|
| Original report policy | -0.043 | +0.135 | 12 of 24 |
| Fixed highlight | -0.022 | +0.039 | 9 of 24 |
| Step-by-step tutorial | -0.073 | +0.200 | 12 of 24 |
| Rehearsal without help | -0.160 | +0.185 | 11 of 24 |
| Timetable fading | -0.083 | +0.057 | 11 of 24 |
| Two-in-a-row staircase | -0.017 | +0.006 | 10 of 24 |

<!-- end -->

The threshold sweep shifts both restoration and withdrawal cutoffs in 500 simulations per family. Paired differences in the JSON use the zero-shift policy as the reference.

<!-- table:thresholds -->

| Family | Setting | New layout, 1 week | Errors per step | Help per step |
|---|---|---|---|---|
| activation | fade thresholds -0.15 | 0.739 | 0.165 | 0.59 |
| activation | fade thresholds -0.08 | 0.733 | 0.142 | 0.85 |
| activation | fade thresholds 0.0 | 0.715 | 0.097 | 1.49 |
| activation | fade thresholds +0.08 | 0.685 | 0.065 | 2.24 |
| activation | fade thresholds +0.15 | 0.671 | 0.056 | 2.50 |
| logistic | fade thresholds -0.15 | 0.531 | 0.297 | 1.06 |
| logistic | fade thresholds -0.08 | 0.526 | 0.250 | 1.32 |
| logistic | fade thresholds 0.0 | 0.512 | 0.176 | 1.83 |
| logistic | fade thresholds +0.08 | 0.491 | 0.109 | 2.42 |
| logistic | fade thresholds +0.15 | 0.481 | 0.090 | 2.64 |

<!-- end -->

## Estimating skill

RMSE and bias compare predicted unaided success to the simulator’s probability on all 60 steps per synthetic learner. The constant baseline uses the exact sample mean of those probabilities. AUC and the JSON Brier score use only steps actually attempted without help. This is a selected subset of the adaptive run. Ranking on that subset cannot be generalized to everyone.

<!-- table:estimation -->

| Family | Estimator | RMSE | Bias | AUC |
|---|---|---|---|---|
| matched | AEGIS three-state mixture | 0.308 | -0.018 | 0.68 |
| matched | Classic BKT, help = failure | 0.385 | -0.186 | 0.62 |
| matched | Running average | 0.394 | -0.222 | 0.66 |
| matched | Constant (best possible) | 0.337 | -0.000 | 0.50 |
| activation | AEGIS three-state mixture | 0.243 | -0.161 | 0.62 |
| activation | Classic BKT, help = failure | 0.413 | -0.331 | 0.56 |
| activation | Running average | 0.429 | -0.357 | 0.58 |
| activation | Constant (best possible) | 0.212 | +0.000 | 0.50 |
| logistic | AEGIS three-state mixture | 0.200 | +0.066 | 0.65 |
| logistic | Classic BKT, help = failure | 0.232 | -0.103 | 0.60 |
| logistic | Running average | 0.257 | -0.146 | 0.63 |
| logistic | Constant (best possible) | 0.212 | +0.000 | 0.50 |
| memorizer | AEGIS three-state mixture | 0.212 | -0.063 | 0.62 |
| memorizer | Classic BKT, help = failure | 0.361 | -0.233 | 0.52 |
| memorizer | Running average | 0.368 | -0.266 | 0.54 |
| memorizer | Constant (best possible) | 0.231 | -0.000 | 0.50 |
| erratic | AEGIS three-state mixture | 0.271 | -0.102 | 0.62 |
| erratic | Classic BKT, help = failure | 0.399 | -0.273 | 0.57 |
| erratic | Running average | 0.417 | -0.305 | 0.59 |
| erratic | Constant (best possible) | 0.268 | +0.000 | 0.50 |

<!-- end -->

AEGIS beats classic tracing and a running average in every family. It does not always beat the constant, and its ranking ability (AUC) is modest. Estimates should be read as rough, which is why the app describes skills in words.

## What to practice next: a negative result

The skill model includes forgetting, so it can ask which rehearsal would leave the most understanding a month from now. That planner was built and compared with simpler choices over 15 sessions in three weeks and 6 sessions in two weeks. Each simulated person had 11 skills, shared between five rehearsals.

**Historical decision.** Revision `1188bf8` documented a rule to ship the planner only if it clearly exceeded rotation at a month in both design families and both schedules. It failed that test. For 15 sessions in the activation family the original design estimate was +0.001 ± 0.003.

**Updated experiment.** Decisions and predictions now use estimates projected to the practice date. The simulation tracks actual last visits to break planner ties. Each session shares one date and its context becomes familiar at completion. On the 400-seed design rerun, the same activation contrast printed as +0.003 ± 0.003 in `docs/results/planner.txt`. Rounding at that precision leaves the sign of the interval's lower bound unresolved.

In the separate 1,000-seed reporting sample, the largest gains over rotation were 0.64 percentage points with 15 sessions and 2.08 points with six. In the matched family both schedules had slightly negative point estimates and intervals spanning zero. The planner incurred more errors than rotation in all ten comparisons. The app continues to rotate rehearsals. The planner remains in `Benchmarks/` for replication.

<!-- table:planning -->

| Schedule | Family | Choice of rehearsal | Planner minus this, after a month | Errors per step |
|---|---|---|---|---|
| 15 sessions in 3 weeks | matched | **Model-based planner** | 0.281 (reference) | 0.104 |
| 15 sessions in 3 weeks | matched | Rotation | -0.001 ± 0.004 | 0.085 |
| 15 sessions in 3 weeks | matched | Random | -0.001 ± 0.004 | 0.092 |
| 15 sessions in 3 weeks | matched | Weakest first | +0.003 ± 0.004 | 0.083 |
| 15 sessions in 3 weeks | matched | One at a time | -0.001 ± 0.003 | 0.086 |
| 15 sessions in 3 weeks | activation | **Model-based planner** | 0.363 (reference) | 0.090 |
| 15 sessions in 3 weeks | activation | Rotation | +0.006 ± 0.002 | 0.081 |
| 15 sessions in 3 weeks | activation | Random | +0.004 ± 0.002 | 0.084 |
| 15 sessions in 3 weeks | activation | Weakest first | +0.020 ± 0.002 | 0.080 |
| 15 sessions in 3 weeks | activation | One at a time | +0.005 ± 0.002 | 0.079 |
| 15 sessions in 3 weeks | logistic | **Model-based planner** | 0.289 (reference) | 0.109 |
| 15 sessions in 3 weeks | logistic | Rotation | +0.002 ± 0.001 | 0.092 |
| 15 sessions in 3 weeks | logistic | Random | +0.001 ± 0.001 | 0.099 |
| 15 sessions in 3 weeks | logistic | Weakest first | +0.006 ± 0.001 | 0.090 |
| 15 sessions in 3 weeks | logistic | One at a time | +0.003 ± 0.001 | 0.095 |
| 15 sessions in 3 weeks | memorizer | **Model-based planner** | 0.229 (reference) | 0.120 |
| 15 sessions in 3 weeks | memorizer | Rotation | +0.004 ± 0.001 | 0.094 |
| 15 sessions in 3 weeks | memorizer | Random | +0.003 ± 0.001 | 0.100 |
| 15 sessions in 3 weeks | memorizer | Weakest first | +0.006 ± 0.001 | 0.091 |
| 15 sessions in 3 weeks | memorizer | One at a time | +0.004 ± 0.001 | 0.095 |
| 15 sessions in 3 weeks | erratic | **Model-based planner** | 0.339 (reference) | 0.099 |
| 15 sessions in 3 weeks | erratic | Rotation | +0.005 ± 0.003 | 0.085 |
| 15 sessions in 3 weeks | erratic | Random | +0.002 ± 0.003 | 0.090 |
| 15 sessions in 3 weeks | erratic | Weakest first | +0.013 ± 0.003 | 0.084 |
| 15 sessions in 3 weeks | erratic | One at a time | +0.004 ± 0.003 | 0.084 |
| 6 sessions in 2 weeks | matched | **Model-based planner** | 0.264 (reference) | 0.077 |
| 6 sessions in 2 weeks | matched | Rotation | -0.000 ± 0.002 | 0.067 |
| 6 sessions in 2 weeks | matched | Random | -0.000 ± 0.002 | 0.069 |
| 6 sessions in 2 weeks | matched | Weakest first | -0.001 ± 0.002 | 0.067 |
| 6 sessions in 2 weeks | matched | One at a time | -0.000 ± 0.002 | 0.065 |
| 6 sessions in 2 weeks | activation | **Model-based planner** | 0.275 (reference) | 0.077 |
| 6 sessions in 2 weeks | activation | Rotation | +0.021 ± 0.001 | 0.066 |
| 6 sessions in 2 weeks | activation | Random | +0.017 ± 0.001 | 0.070 |
| 6 sessions in 2 weeks | activation | Weakest first | +0.027 ± 0.001 | 0.067 |
| 6 sessions in 2 weeks | activation | One at a time | +0.021 ± 0.001 | 0.066 |
| 6 sessions in 2 weeks | logistic | **Model-based planner** | 0.262 (reference) | 0.084 |
| 6 sessions in 2 weeks | logistic | Rotation | +0.002 ± 0.000 | 0.069 |
| 6 sessions in 2 weeks | logistic | Random | +0.002 ± 0.000 | 0.078 |
| 6 sessions in 2 weeks | logistic | Weakest first | +0.004 ± 0.000 | 0.071 |
| 6 sessions in 2 weeks | logistic | One at a time | +0.003 ± 0.000 | 0.070 |
| 6 sessions in 2 weeks | memorizer | **Model-based planner** | 0.216 (reference) | 0.087 |
| 6 sessions in 2 weeks | memorizer | Rotation | +0.002 ± 0.000 | 0.070 |
| 6 sessions in 2 weeks | memorizer | Random | +0.002 ± 0.000 | 0.073 |
| 6 sessions in 2 weeks | memorizer | Weakest first | +0.003 ± 0.000 | 0.068 |
| 6 sessions in 2 weeks | memorizer | One at a time | +0.002 ± 0.000 | 0.069 |
| 6 sessions in 2 weeks | erratic | **Model-based planner** | 0.266 (reference) | 0.081 |
| 6 sessions in 2 weeks | erratic | Rotation | +0.019 ± 0.001 | 0.069 |
| 6 sessions in 2 weeks | erratic | Random | +0.016 ± 0.001 | 0.074 |
| 6 sessions in 2 weeks | erratic | Weakest first | +0.024 ± 0.001 | 0.068 |
| 6 sessions in 2 weeks | erratic | One at a time | +0.019 ± 0.001 | 0.068 |

<!-- end -->

## Button size

Each setting uses 400 synthetic touch histories with 30 calibration taps and 50 evaluation taps each. The heavy-tail setting gives 10% of draws 2.5 times the base spread. A miss means either axis falls outside a square button. The simulated calibration includes off-target taps. The iOS app sees vertical offsets only on eligible controls that were actually hit. Real misses and the effect of accepting a larger button remain unknown.

<!-- table:touch -->

| Spread (pt) | Bias (pt) | Stray touches | Fixed 44 pt | Spread-only rule | AEGIS | AEGIS mean size |
|---|---|---|---|---|---|---|
| 5 | 0 | no | 0.0% | 0.0% | 0.0% | 60 |
| 5 | 0 | yes | 1.5% | 1.5% | 0.4% | 60 |
| 5 | 8 | no | 0.2% | 0.2% | 0.0% | 60 |
| 5 | 8 | yes | 2.4% | 2.4% | 0.6% | 60 |
| 9 | 0 | no | 2.7% | 2.2% | 0.1% | 60 |
| 9 | 0 | yes | 8.2% | 6.6% | 3.4% | 60 |
| 9 | 8 | no | 7.2% | 6.0% | 0.7% | 60 |
| 9 | 8 | yes | 12.7% | 10.0% | 4.3% | 61 |
| 13 | 0 | no | 17.1% | 5.5% | 3.2% | 65 |
| 13 | 0 | yes | 23.6% | 8.7% | 7.2% | 69 |
| 13 | 8 | no | 22.6% | 8.0% | 3.8% | 70 |
| 13 | 8 | yes | 28.3% | 10.5% | 7.2% | 75 |
| 17 | 0 | no | 35.0% | 5.9% | 4.4% | 82 |
| 17 | 0 | yes | 40.4% | 8.9% | 8.1% | 87 |
| 17 | 8 | no | 39.1% | 7.3% | 4.1% | 86 |
| 17 | 8 | yes | 43.7% | 10.0% | 8.1% | 89 |

<!-- end -->

### How much does the app miss by observing hits only?

`tools/touch_sensitivity.py` independently models the first offer to enlarge a standard 60 pt key. It considers vertical aiming only and assumes a person accepts every offer. For each condition, 1,000 calibration histories of 30 intended taps use seed 77. The app-like rule sees only taps landing within ±30 pt. A comparison uses all offsets under the engine's 200 pt cutoff. The future miss probability integrates both Normal tails at the chosen height. Stray draws have 2.5 times the base SD. The intervals describe uncertainty across calibration histories.

With 17 pt spread, 8 pt bias and 10% stray taps, missed taps rise from 6.43% with nearly all calibration offsets visible to 10.26% with hits only. Fixed 76 pt keys average fewer misses in this condition, at a cost of 4.3 pt more height than the adaptive mean. This supports preserving manual size choices. Real touch patterns, scrolling costs and preferences would require observation with users.

| SD (pt) | Bias (pt) | Stray | Fixed 60 | Fixed 76 | Adaptive, hits only | Mean height (pt) | Adaptive, all taps |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 5 | 0 | 0% | 0.00% | 0.00% | 0.00% ± 0.00% | 60.0 | 0.00% |
| 5 | 0 | 10% | 0.16% | 0.02% | 0.16% ± 0.00% | 60.0 | 0.16% |
| 5 | 8 | 0% | 0.00% | 0.00% | 0.00% ± 0.00% | 60.0 | 0.00% |
| 5 | 8 | 10% | 0.40% | 0.08% | 0.40% ± 0.00% | 60.0 | 0.40% |
| 9 | 0 | 0% | 0.09% | 0.00% | 0.09% ± 0.00% | 60.0 | 0.09% |
| 9 | 0 | 10% | 1.90% | 0.91% | 1.90% ± 0.00% | 60.0 | 1.90% |
| 9 | 8 | 0% | 0.73% | 0.04% | 0.71% ± 0.01% | 60.3 | 0.71% |
| 9 | 8 | 10% | 2.75% | 1.16% | 2.70% ± 0.02% | 60.6 | 2.64% |
| 13 | 0 | 0% | 2.10% | 0.35% | 1.90% ± 0.04% | 62.0 | 1.83% |
| 13 | 0 | 10% | 5.45% | 2.74% | 5.04% ± 0.06% | 62.6 | 4.70% |
| 13 | 8 | 0% | 4.70% | 1.07% | 3.68% ± 0.10% | 65.0 | 3.10% |
| 13 | 8 | 10% | 7.94% | 3.53% | 6.49% ± 0.14% | 65.9 | 5.30% |
| 17 | 0 | 0% | 7.76% | 2.54% | 5.29% ± 0.18% | 68.9 | 4.08% |
| 17 | 0 | 10% | 11.79% | 6.00% | 8.64% ± 0.21% | 70.1 | 6.63% |
| 17 | 8 | 0% | 11.05% | 4.22% | 7.03% ± 0.25% | 71.1 | 4.18% |
| 17 | 8 | 10% | 14.83% | 7.60% | 10.26% ± 0.27% | 71.7 | 6.43% |

## Message practice score

<!-- table:detection -->

| True d′ | Messages | Mean estimate | SD of estimate |
|---|---|---|---|
| 0 | 8 | 0.01 | 0.83 |
| 0 | 16 | 0.00 | 0.61 |
| 0 | 32 | -0.00 | 0.44 |
| 0 | 96 | 0.01 | 0.25 |
| 1 | 8 | 0.92 | 0.79 |
| 1 | 16 | 0.97 | 0.64 |
| 1 | 32 | 0.99 | 0.46 |
| 1 | 96 | 1.00 | 0.27 |
| 2 | 8 | 1.67 | 0.70 |
| 2 | 16 | 1.87 | 0.63 |
| 2 | 32 | 1.96 | 0.51 |
| 2 | 96 | 1.99 | 0.31 |

<!-- end -->

With eight messages the score is too noisy to show anyone, so the app does not.

## Cue finder on outside data

The current message checker, with its new cues and address signs, is measured on this corpus and on a held-out smishing corpus in [protection research](PROTECTION.md). The table below is the historical baseline.

These numbers come from the historical results in Git revision `1188bf8`. They were recorded against the UCI SMS Spam Collection (Almeida, Gómez Hidalgo, and Yamakami 2011). The external corpus is absent from this repository. The standard benchmark does not rerun that check. An optional second argument after the output path accepts the local corpus file.

| | At least one cue | At least two |
|---|---|---|
| Spam (747) | 280 (37.5%) | 41 (5.5%) |
| Ordinary (4,827) | 60 (1.2%) | 0 |

The finder misses most of this spam. Much of it is mid-2000s ringtone and prize promotion rather than modern impersonation, so this is an imperfect test, but the lesson stands: **finding nothing means nothing**. The app says so every time.

## Speed

The exact host description appears in `performance.platform` in the JSON. These are microbenchmarks on the reporting host. They do not measure an iPhone or iPad interface, native accessibility or speech.

<!-- table:performance -->

| Operation | Result |
|---|---|
| One belief update and policy decision | 0.49 µs |
| One complete rehearsal | 17 µs |
| Finding cues in one message | 38 µs |
| Saved data after 200 rehearsals | 207 KB |

<!-- end -->
