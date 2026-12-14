# Benchmarks

**Everything on this page is simulation or software measurement. No person took part.** The results show how the policy behaves under stated assumptions. They are not evidence that AEGIS helps anyone.

## Summary

- Under the default assumptions, AEGIS retains more than a step-by-step tutorial and the report's original policy in all five simulated populations.
- **That lead rests on one assumption: that doing a step teaches more than watching it.** The default is that watching teaches 60% as much. If watching teaches as much as doing, the lead disappears. If it teaches more, the tutorial wins. Research on retrieval practice supports the assumption in general (Roediger and Karpicke 2006), but nobody has measured it for older adults learning phone tasks.
- It is **not** better than a simple "two in a row" staircase on retention. It ties or is slightly worse. What it gains is steadiness: far fewer reversals of help.
- Giving less help always retains a little more in these simulations, and always costs more errors. AEGIS sits at one point on that trade-off.
- The most harmful design choice tested is counting a helped success as a failure.
- A planner that uses the skill model to choose the next rehearsal did not earn its place. The app uses simple rotation.
- Two parts of the engine, the memorized state and the mixture of parameters, do not improve simulated retention. They are kept for fewer errors and for interpretability.

## Reproduce

```
swift run -c release aegis-bench docs/results/benchmark.json [path to UCI SMSSpamCollection]
python tools/benchmark_tables.py
```

All randomness is seeded. Thresholds were calibrated with `aegis-bench calibrate` on seeds from 0 and two populations only. Results here use different seeds, from 1,000,000, and five populations.

## Simulated people

| Family | Assumption | Same as the engine's model? |
|---|---|---|
| matched | three-state tracing | Yes. Favors AEGIS and is reported for that reason |
| activation | memory strength decays as a power law | No |
| logistic | success is a logistic function of practice counts | No |
| memorizer | mostly learns positions, rarely the idea | No |
| erratic | ability shifts from day to day | No |

Each arm meets the same 1,000 people per family. The main outcome is the chance of doing a step unaided on a layout never seen before, one week after practice. Differences are AEGIS minus the arm with 95% intervals; positive favors AEGIS.

## Main comparison

<!-- table:advantage -->

| AEGIS minus… | matched | activation | logistic | memorizer | erratic |
|---|---|---|---|---|---|
| Original report policy | +0.018 ± 0.004 | +0.044 ± 0.001 | +0.031 ± 0.001 | +0.022 ± 0.001 | +0.033 ± 0.001 |
| Fixed highlight | -0.002 ± 0.004 | +0.015 ± 0.001 | -0.000 ± 0.001 | +0.009 ± 0.001 | +0.008 ± 0.001 |
| Step-by-step tutorial | +0.023 ± 0.005 | +0.064 ± 0.001 | +0.043 ± 0.001 | +0.031 ± 0.001 | +0.048 ± 0.001 |
| Rehearsal without help | -0.008 ± 0.005 | -0.036 ± 0.001 | -0.033 ± 0.001 | -0.022 ± 0.001 | -0.030 ± 0.001 |
| Timetable fading | -0.006 ± 0.004 | -0.018 ± 0.001 | -0.020 ± 0.001 | -0.006 ± 0.000 | -0.017 ± 0.001 |
| Two-in-a-row staircase | -0.002 ± 0.004 | -0.005 ± 0.001 | -0.006 ± 0.001 | +0.001 ± 0.000 | -0.005 ± 0.001 |

<!-- end -->

What each arm costs, as the range across the five families:

<!-- table:costs -->

| Arm | Errors per step | Help level per step | Direction changes per 100 | Help shown when able | Alone when stuck |
|---|---|---|---|---|---|
| AEGIS adaptive | 0.10 to 0.18 | 1.49 to 1.81 | 1.7 to 2.9 | 0.31 to 0.62 | 0.06 to 0.17 |
| Original report policy | 0.06 to 0.10 | 2.47 to 2.57 | 1.9 to 2.2 | 0.56 to 0.80 | 0.10 to 0.13 |
| Fixed highlight | 0.07 to 0.11 | 2.00 to 2.00 | 0.0 to 0.0 | 1.00 to 1.00 | 0.00 to 0.00 |
| Step-by-step tutorial | 0.03 to 0.04 | 3.00 to 3.00 | 0.0 to 0.0 | 1.00 to 1.00 | 0.00 to 0.00 |
| Rehearsal without help | 0.26 to 0.54 | 0.00 to 0.00 | 0.0 to 0.0 | 0.00 to 0.00 | 1.00 to 1.00 |
| Timetable fading | 0.13 to 0.32 | 1.00 to 1.00 | 0.0 to 0.0 | 0.11 to 0.56 | 0.06 to 0.57 |
| Two-in-a-row staircase | 0.10 to 0.18 | 1.38 to 1.72 | 11.6 to 18.7 | 0.34 to 0.77 | 0.01 to 0.19 |

<!-- end -->

"Help shown when able" is the share of attempts where help was planned for someone who would have managed. AEGIS is cautious, and this is the price.

## Ablations

Each row removes or changes one part. Positive means the full engine is better.

<!-- table:ablation -->

| AEGIS minus… | matched | activation | logistic | memorizer | erratic |
|---|---|---|---|---|---|
| – help counts as failure | +0.023 ± 0.005 | +0.063 ± 0.001 | +0.043 ± 0.001 | +0.031 ± 0.001 | +0.048 ± 0.001 |
| – single parameter set | -0.006 ± 0.004 | -0.016 ± 0.001 | -0.013 ± 0.001 | -0.010 ± 0.000 | -0.013 ± 0.001 |
| – no memorized state | -0.002 ± 0.002 | -0.006 ± 0.000 | -0.004 ± 0.000 | -0.002 ± 0.000 | -0.005 ± 0.000 |
| – no hysteresis or back-off | +0.003 ± 0.002 | +0.004 ± 0.000 | +0.005 ± 0.000 | +0.002 ± 0.000 | +0.004 ± 0.000 |
| – wait never stretches | +0.001 ± 0.001 | +0.002 ± 0.000 | +0.001 ± 0.000 | +0.001 ± 0.000 | +0.001 ± 0.000 |
| – help does not wait | -0.000 ± 0.003 | +0.008 ± 0.001 | +0.002 ± 0.001 | +0.005 ± 0.000 | +0.005 ± 0.000 |

<!-- end -->

<!-- table:ablationcosts -->

| Arm | Errors per step | Help level per step | Direction changes per 100 | Help shown when able | Alone when stuck |
|---|---|---|---|---|---|
| AEGIS adaptive | 0.10 to 0.18 | 1.49 to 1.81 | 1.7 to 2.9 | 0.31 to 0.62 | 0.06 to 0.17 |
| – help counts as failure | 0.03 to 0.04 | 2.99 to 2.99 | 0.0 to 0.0 | 0.98 to 1.00 | 0.00 to 0.00 |
| – single parameter set | 0.13 to 0.25 | 0.98 to 1.33 | 5.8 to 10.2 | 0.13 to 0.41 | 0.12 to 0.27 |
| – no memorized state | 0.11 to 0.19 | 1.32 to 1.68 | 1.3 to 3.0 | 0.20 to 0.55 | 0.06 to 0.23 |
| – no hysteresis or back-off | 0.09 to 0.15 | 1.59 to 1.95 | 4.8 to 7.0 | 0.34 to 0.65 | 0.06 to 0.14 |
| – wait never stretches | 0.09 to 0.16 | 1.55 to 1.87 | 1.6 to 2.9 | 0.33 to 0.66 | 0.04 to 0.14 |
| – help does not wait | 0.08 to 0.14 | 1.76 to 1.98 | 1.7 to 2.8 | 0.57 to 0.84 | 0.01 to 0.05 |

<!-- end -->

## Sensitivity

How much people learn by watching, and from their own errors, is unknown. The comparison was repeated over a grid: watching teaches 0.3, 0.6, 1.0, or 1.4 times as much as doing, and an error teaches 0.3, 0.6, or 1.0 times as much as a success. Two families, 300 people each.

**Read this table before quoting any result above.** At 0.3 and 0.6, AEGIS beats the tutorial and the original policy in every cell. At 1.0 it ties or loses in every cell, and at 1.4 it loses in every cell. Against arms that give less help the pattern is broadly reversed.

<!-- table:sensitivity -->

| AEGIS minus… | Worst setting | Best setting | Settings where AEGIS is ahead |
|---|---|---|---|
| Original report policy | -0.044 | +0.137 | 12 of 24 |
| Fixed highlight | -0.023 | +0.041 | 9 of 24 |
| Step-by-step tutorial | -0.074 | +0.202 | 12 of 24 |
| Rehearsal without help | -0.159 | +0.184 | 11 of 24 |
| Timetable fading | -0.082 | +0.056 | 11 of 24 |
| Two-in-a-row staircase | -0.016 | +0.005 | 10 of 24 |

<!-- end -->

Moving the withdrawal thresholds:

<!-- table:thresholds -->

| Family | Setting | New layout, 1 week | Errors per step | Help per step |
|---|---|---|---|---|
| activation | fade thresholds -0.15 | 0.740 | 0.166 | 0.58 |
| activation | fade thresholds -0.08 | 0.733 | 0.144 | 0.84 |
| activation | fade thresholds 0.0 | 0.715 | 0.099 | 1.47 |
| activation | fade thresholds +0.08 | 0.685 | 0.065 | 2.24 |
| activation | fade thresholds +0.15 | 0.671 | 0.057 | 2.49 |
| logistic | fade thresholds -0.15 | 0.531 | 0.298 | 1.06 |
| logistic | fade thresholds -0.08 | 0.526 | 0.252 | 1.30 |
| logistic | fade thresholds 0.0 | 0.512 | 0.178 | 1.82 |
| logistic | fade thresholds +0.08 | 0.491 | 0.109 | 2.41 |
| logistic | fade thresholds +0.15 | 0.481 | 0.091 | 2.63 |

<!-- end -->

## Estimating skill

Error of the predicted chance of unaided success. "Constant" knows the true population average in advance, which no real system could.

<!-- table:estimation -->

| Family | Estimator | RMSE | Bias | AUC |
|---|---|---|---|---|
| matched | AEGIS three-state mixture | 0.308 | -0.007 | 0.67 |
| matched | Classic BKT, help = failure | 0.381 | -0.179 | 0.62 |
| matched | Running average | 0.390 | -0.217 | 0.66 |
| matched | Constant (best possible) | 0.337 | -0.000 | 0.50 |
| activation | AEGIS three-state mixture | 0.243 | -0.148 | 0.59 |
| activation | Classic BKT, help = failure | 0.405 | -0.321 | 0.58 |
| activation | Running average | 0.421 | -0.349 | 0.60 |
| activation | Constant (best possible) | 0.212 | +0.000 | 0.50 |
| logistic | AEGIS three-state mixture | 0.204 | +0.075 | 0.65 |
| logistic | Classic BKT, help = failure | 0.229 | -0.099 | 0.61 |
| logistic | Running average | 0.253 | -0.143 | 0.64 |
| logistic | Constant (best possible) | 0.213 | +0.000 | 0.50 |
| memorizer | AEGIS three-state mixture | 0.218 | -0.051 | 0.58 |
| memorizer | Classic BKT, help = failure | 0.359 | -0.227 | 0.55 |
| memorizer | Running average | 0.366 | -0.262 | 0.56 |
| memorizer | Constant (best possible) | 0.231 | -0.000 | 0.50 |
| erratic | AEGIS three-state mixture | 0.273 | -0.091 | 0.60 |
| erratic | Classic BKT, help = failure | 0.394 | -0.266 | 0.58 |
| erratic | Running average | 0.413 | -0.299 | 0.60 |
| erratic | Constant (best possible) | 0.268 | +0.000 | 0.50 |

<!-- end -->

AEGIS beats classic tracing and a running average in every family. It does not always beat the constant, and its ranking ability (AUC) is modest. Estimates should be read as rough, which is why the app describes skills in words.

## What to practice next: a negative result

The skill model includes forgetting, so it can ask which rehearsal would leave the most understanding a month from now. That planner was built and compared with simpler choices over 15 sessions in three weeks and 6 sessions in two weeks. Each simulated person had 11 skills, shared between five rehearsals.

**Rule fixed before the first run:** the planner goes into the app only if it clearly beats rotation after a month, in both design families and both schedules. On the design sample (400 people, seeds from 0) it failed: with 15 sessions in the activation family the difference was +0.001 ± 0.003.

On the larger sample below it leads rotation by at most 0.004 over 15 sessions, and by up to 0.017 over 6. It also causes more errors than rotation in every case. The app uses rotation. The planner remains in `Benchmarks/` as a record.

"Weakest first", perhaps the most intuitive choice, was usually the worst.

<!-- table:planning -->

| Schedule | Family | Choice of rehearsal | Planner minus this, after a month | Errors per step |
|---|---|---|---|---|
| 15 sessions in 3 weeks | matched | **Model-based planner** | 0.281 (reference) | 0.110 |
| 15 sessions in 3 weeks | matched | Rotation | -0.001 ± 0.004 | 0.094 |
| 15 sessions in 3 weeks | matched | Random | -0.001 ± 0.004 | 0.102 |
| 15 sessions in 3 weeks | matched | Weakest first | +0.003 ± 0.004 | 0.093 |
| 15 sessions in 3 weeks | matched | One at a time | -0.002 ± 0.003 | 0.091 |
| 15 sessions in 3 weeks | activation | **Model-based planner** | 0.363 (reference) | 0.094 |
| 15 sessions in 3 weeks | activation | Rotation | +0.003 ± 0.002 | 0.088 |
| 15 sessions in 3 weeks | activation | Random | +0.001 ± 0.002 | 0.091 |
| 15 sessions in 3 weeks | activation | Weakest first | +0.017 ± 0.002 | 0.089 |
| 15 sessions in 3 weeks | activation | One at a time | +0.004 ± 0.002 | 0.082 |
| 15 sessions in 3 weeks | logistic | **Model-based planner** | 0.289 (reference) | 0.115 |
| 15 sessions in 3 weeks | logistic | Rotation | +0.002 ± 0.001 | 0.102 |
| 15 sessions in 3 weeks | logistic | Random | +0.001 ± 0.001 | 0.110 |
| 15 sessions in 3 weeks | logistic | Weakest first | +0.006 ± 0.001 | 0.101 |
| 15 sessions in 3 weeks | logistic | One at a time | +0.003 ± 0.001 | 0.101 |
| 15 sessions in 3 weeks | memorizer | **Model-based planner** | 0.229 (reference) | 0.125 |
| 15 sessions in 3 weeks | memorizer | Rotation | +0.004 ± 0.001 | 0.104 |
| 15 sessions in 3 weeks | memorizer | Random | +0.003 ± 0.001 | 0.111 |
| 15 sessions in 3 weeks | memorizer | Weakest first | +0.006 ± 0.001 | 0.102 |
| 15 sessions in 3 weeks | memorizer | One at a time | +0.004 ± 0.001 | 0.100 |
| 15 sessions in 3 weeks | erratic | **Model-based planner** | 0.338 (reference) | 0.105 |
| 15 sessions in 3 weeks | erratic | Rotation | +0.002 ± 0.003 | 0.094 |
| 15 sessions in 3 weeks | erratic | Random | -0.000 ± 0.003 | 0.099 |
| 15 sessions in 3 weeks | erratic | Weakest first | +0.011 ± 0.002 | 0.093 |
| 15 sessions in 3 weeks | erratic | One at a time | +0.003 ± 0.003 | 0.088 |
| 6 sessions in 2 weeks | matched | **Model-based planner** | 0.264 (reference) | 0.091 |
| 6 sessions in 2 weeks | matched | Rotation | -0.000 ± 0.002 | 0.069 |
| 6 sessions in 2 weeks | matched | Random | -0.000 ± 0.002 | 0.075 |
| 6 sessions in 2 weeks | matched | Weakest first | -0.000 ± 0.002 | 0.069 |
| 6 sessions in 2 weeks | matched | One at a time | +0.000 ± 0.002 | 0.066 |
| 6 sessions in 2 weeks | activation | **Model-based planner** | 0.272 (reference) | 0.094 |
| 6 sessions in 2 weeks | activation | Rotation | +0.017 ± 0.001 | 0.069 |
| 6 sessions in 2 weeks | activation | Random | +0.013 ± 0.001 | 0.074 |
| 6 sessions in 2 weeks | activation | Weakest first | +0.023 ± 0.001 | 0.068 |
| 6 sessions in 2 weeks | activation | One at a time | +0.017 ± 0.001 | 0.067 |
| 6 sessions in 2 weeks | logistic | **Model-based planner** | 0.262 (reference) | 0.100 |
| 6 sessions in 2 weeks | logistic | Rotation | +0.002 ± 0.000 | 0.072 |
| 6 sessions in 2 weeks | logistic | Random | +0.002 ± 0.000 | 0.084 |
| 6 sessions in 2 weeks | logistic | Weakest first | +0.004 ± 0.000 | 0.073 |
| 6 sessions in 2 weeks | logistic | One at a time | +0.003 ± 0.000 | 0.071 |
| 6 sessions in 2 weeks | memorizer | **Model-based planner** | 0.215 (reference) | 0.105 |
| 6 sessions in 2 weeks | memorizer | Rotation | +0.002 ± 0.000 | 0.072 |
| 6 sessions in 2 weeks | memorizer | Random | +0.001 ± 0.000 | 0.078 |
| 6 sessions in 2 weeks | memorizer | Weakest first | +0.002 ± 0.000 | 0.070 |
| 6 sessions in 2 weeks | memorizer | One at a time | +0.002 ± 0.000 | 0.069 |
| 6 sessions in 2 weeks | erratic | **Model-based planner** | 0.263 (reference) | 0.097 |
| 6 sessions in 2 weeks | erratic | Rotation | +0.015 ± 0.001 | 0.072 |
| 6 sessions in 2 weeks | erratic | Random | +0.012 ± 0.001 | 0.079 |
| 6 sessions in 2 weeks | erratic | Weakest first | +0.020 ± 0.001 | 0.070 |
| 6 sessions in 2 weeks | erratic | One at a time | +0.015 ± 0.001 | 0.068 |

<!-- end -->

## Button size

Share of simulated touches that miss.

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

The rules were written without looking at the UCI SMS Spam Collection (Almeida, Gómez Hidalgo, and Yamakami 2011), then run on it once.

| | At least one cue | At least two |
|---|---|---|
| Spam (747) | 280 (37.5%) | 41 (5.5%) |
| Ordinary (4,827) | 60 (1.2%) | 0 |

The finder misses most of this spam. Much of it is mid-2000s ringtone and prize promotion rather than modern impersonation, so this is an imperfect test, but the lesson stands: **finding nothing means nothing**. The app says so every time.

## Speed

Linux x86-64 under WSL 2, release build. These are not device measurements.

<!-- table:performance -->

| Operation | Result |
|---|---|
| One belief update and policy decision | 0.86 µs |
| One complete rehearsal | 19 µs |
| Finding cues in one message | 43 µs |
| Saved data after 200 rehearsals | 206 KB |

<!-- end -->
