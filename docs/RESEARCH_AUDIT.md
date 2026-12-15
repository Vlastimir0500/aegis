# Research audit

What was checked in the AEGIS Research Report (22 pages), what held up, what did not, and what AEGIS does about it.

Labels used throughout: **finding** (supported by a checked source), **hypothesis** (plausible, untested here), **design choice** (a decision with reasons, not evidence).

## 1. Official rules

Read from Apple's 2027 eligibility and policy pages on 13 December 2026. Read them again before submitting.

| Rule | Status |
|---|---|
| Submissions 8 to 28 February 2027 | Confirmed |
| An Xcode app or an app playground; Xcode 27 or Swift Playground 4.7 or later | Confirmed. Command line tools and packages are **not** eligible, so AEGIS is an app project |
| ZIP of 500 MB or less, works offline, experienced within three minutes, in English | Confirmed |
| "Your app must be created entirely by you as an individual" | **Missed by the report** |
| AI tools "may be used to assist with specific tasks", "fully disclosed", with "significant individual contributions and technical understanding" | **Missed by the report** |
| Written answers must be "written by you" | **Missed by the report** |

The last three matter more than any technical question. See `SUBMISSION_GUIDE.md`.

The terms do not say which devices judges use, whether app extensions are acceptable, or how to disclose AI use.

## 2. References

The report's academic references were looked up in Crossref and, where needed, on publisher or PubMed Central pages. Titles, authors, and years matched, with two exceptions that the lookup did not confirm and that should be checked by hand before being cited: [36] Kalyuga et al. 2003 and [51] Hart and Staveland 1988. AEGIS relies on neither.

Claims that needed correcting or narrowing:

| Claim in the report | What the source supports |
|---|---|
| Brief training improves scam detection | **Finding, with limits.** In Robb and Wendel's experiments the benefit had shrunk after two weeks and was not significant at four. It did not carry over from email to letters or text messages. So AEGIS repeats practice, says in the app that the effect fades, and claims no protection |
| No shipped product does this | **Too strong.** Scam practice apps exist, including Deepcover and, from its store description, SafeOnMobile. What was not found is a product that adapts help per skill, tests on unseen layouts, and withdraws. That is absence of evidence from a limited search |
| Brain training transfers poorly | **Finding** (Simons et al. 2016). It is the reason AEGIS practices the actual task and claims near transfer only |
| US adults over 60 lost about $4.9 billion to reported fraud in 2024 | **Finding**, from secondary reports of the FBI figures. These are reported losses |

A role-play simulation with 144 adults over 50 in China (arXiv 2601.12324) likewise found an immediate benefit and no group difference after about a month. This supports caution, not confidence.

## 3. Errors in the proposed mathematics

Each was reproduced in code before being replaced.

1. **Help counted as failure creates a trap.** With every helped success treated as wrong, the estimate settles near 0.17. The proposed threshold for leaving full help is 0.30. Someone who waits for demonstrations can therefore never leave them, however often they succeed. The benchmark's ablation confirms this is the most damaging choice of all those tested.
2. **It penalizes slowness.** Help came after at most 8 seconds, and help counted as failure. So a slow, correct person looked like a failing one, against the project's own principle.
3. **The Independence Index rewarded quitting.** 1 − Σh/(3N) is 1.0 for someone who stops immediately or sends money to the wrong person unaided.
4. **Two withdrawal rules contradicted each other.** A threshold rule and "two successes lower the level" could disagree on the same attempt, and nothing prevented switching back and forth.
5. **Two-state tracing cannot tell memory of a layout from understanding**, which was the report's central claim.
6. **Effective width ignores bias.** W_e = 4.133σ describes spread around a person's own average touch, so it is too small for someone who consistently touches low.
7. **d′ from 12 messages** is infinite at perfect scores and very noisy otherwise.
8. **The logistic scam score had no coefficients** and no data from which to get them. A probability would also read as a verdict.
9. **The simulation was circular.** The learners came from the same model the engine used to estimate them.

Checked and correct: the decision matrix arithmetic, and the sample size estimates. The claim that the winning concept leads under "every weighting we tried" is weak evidence, because another concept wins if novelty and differentiation are ignored.

The follow-up review inspected all four figures on pages 11, 13 and 19. Figure 1 shows the original threshold staircase. Its short delay and conflicting withdrawal rules were superseded. Figures 2 and 3 describe a proposed pipeline including optional services and a two-state update. The shipped design uses local recognition and an assistance-conditioned mixture, and omits the caregiver pack, sharing extension and generative wording. Figure 4 proposes a timed, multi-task storyboard. The app instead rehearses one parcel check across four layouts, so a change in layout can be examined without switching tasks. The figure's times are design targets.

## 4. What changed

| Report | AEGIS |
|---|---|
| Two-state tracing, help = failure | Three states; each level of help has its own evidence value |
| One parameter set | 27 hypotheses, and caution when they disagree |
| Conflicting rules | One policy with hysteresis, back-off, and a two-error rule |
| Fixed delays | Delays from the person's own unaided pace |
| Index from help alone | Completion gate, errors, unseen layouts, and return after a day |
| Spread-only button width | Spread plus bias, robust to stray touches, always a question |
| Scam probability | A list of things to notice. Never a verdict |
| Matched simulated learners | Five families, four of them built on different assumptions |
| Foundation Models for wording | **Left out.** The fixed text is already plain, generated text could change safety advice, and the app behaves the same on every device |
| Share extension | **Left out.** It needs an App Group and signing setup, and the terms are silent on extensions. Choosing a screenshot or pasting does the same job |

## 5. Still only hypotheses

- Older adults learn phone tasks better with fading help than with fixed help.
- Practicing on varied fictional layouts carries over to real apps.
- The Independence Index relates to real independence.
- The wording, timing, and sizes suit the intended people.

None of these has been tested with anyone. Simulation cannot settle them.
