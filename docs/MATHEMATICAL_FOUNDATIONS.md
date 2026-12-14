# Mathematical foundations

This file states what the engine computes, why, and where it can be wrong. Code references are to `AEGIS/Core/`. Every parameter is a design choice unless a source is given. None was fitted to older adults.

## 1. Skill belief (`SkillBelief.swift`)

### 1.1 Three hidden states

Bayesian Knowledge Tracing (BKT; Corbett and Anderson 1995) gives each skill two hidden states, learned or not. That cannot separate "knows the button is at the bottom" from "knows to compare the name before paying". AEGIS uses three:

| State | Practiced layout | Unfamiliar layout |
|---|---|---|
| N: new | guesses | guesses |
| M: memorized this layout | knows | guesses |
| U: understands the procedure | knows | knows |

The belief is a probability vector (n, m, u) with n + m + u = 1 and prior (0.75, 0.10, 0.15).

- Mastery on a practiced layout: m + u
- Mastery on an unfamiliar layout: u

On a practiced layout M and U predict exactly the same behavior, so **no amount of repetition can separate them**. Only an unfamiliar layout can. This is the mathematical reason for varying the screens.

### 1.2 Help is evidence of a known strength, not a failure

Let g, s be the guess and slip probabilities, and h the help *delivered before the action* (0 to 3).

- g_h = g + (0.97 − g)·λ_h, with λ = (0, 0.45, 0.85, 1)
- s_h = min( s·σ_h, ½(1 − g_h) ), with σ = (1, 0.8, 0.5, 0.3)

A right action has probability 1 − s_h in a knowing state and g_h otherwise. The likelihood ratio of a success is

LR_h = (1 − s_h) / g_h

For g = 0.20 and s = 0.10 this gives 4.50, 1.68, 1.11, and 1.02 for h = 0 to 3. So a success alone is strong evidence, and a success after a demonstration is nearly none. It is never negative evidence.

The cap ½(1 − g_h) guarantees that an error is at least twice as likely without the skill as with it. An earlier version lacked it, and property tests found that errors after heavy help could *raise* the estimate.

### 1.3 Update

For observation o with likelihoods L_N, L_M, L_U:

posterior ∝ (n·L_N, m·L_M, u·L_U)

If a wrong tap on an unfamiliar layout lands where the goal used to be, and no visual help was given, the vector is also multiplied by (0.25, 0.75, 0.25): reaching for the old place suggests M. An error elsewhere is *not* treated as evidence against M. That is a deliberate departure from a full likelihood: using it would let an error raise the estimate of understanding.

Then the learning step, with t_h = t·(1, 0.85, 0.65, 0.45):

- N → M with probability 0.55·t_h, and N → U with probability 0.45·t_h
- M → U with probability 1.2·t_h on an unfamiliar layout and 0.15·t_h on a practiced one
- M, U → N with probability 0.01 (lapse)

t_h falls with help because retrieving an answer teaches more than seeing it (Roediger and Karpicke 2006). The lapse keeps the model able to change its mind: without it, a long run of successes drives n to zero and no later error can matter.

### 1.4 Parameter uncertainty

Individual t, g, and s are unknown, and BKT parameters are only weakly identifiable (Beck and Chang 2007). The engine therefore keeps 27 hypotheses on the grid t ∈ {0.08, 0.18, 0.32}, g ∈ {0.10, 0.20, 0.35}, s ∈ {0.04, 0.10, 0.20}. Each has its own state vector and a weight that is multiplied by the probability it gave each observation. Estimates are weighted means.

**Cautious mastery** is the weighted 20th percentile across hypotheses. After one success it sits well below the mean, and it closes in as evidence accumulates. Withdrawal of help uses the cautious value; restoration uses the mean.

### 1.5 Forgetting

After Δ days without practice, with p₀ the prior and f = min(p, p₀):

p(Δ) = f + (p − f)·2^(−Δ/H)

Properties, all tested: never increases with time; decaying by a then b equals decaying by a + b; a clock set backwards changes nothing. H starts at 7 days for U and is half that for M. After an unaided success, H is multiplied by 1 + min(1, Δ/H), so spaced practice lengthens memory more than cramming, in the direction reported by Cepeda et al. (2006). After an error it is multiplied by 1 − 0.3·min(1, Δ/H). The form follows half-life regression (Settles and Meeder 2016); the constants do not come from any data set.

### 1.6 Two things the model refuses to use

- **Time.** Response time is never an input to the belief. `slownessNeverLowersMastery` checks that the same taps at 1 s and at 300 s per step give identical beliefs.
- **Stopping.** An abandoned step changes nothing, because a doorbell looks the same as difficulty.

## 2. How much help (`ScaffoldingPolicy.swift`)

Let c be cautious mastery and e expected mastery for the layout on screen.

| Move | Condition |
|---|---|
| 3 → 2 | c ≥ 0.30 |
| 2 → 1 | c ≥ 0.42 |
| 1 → 0 | c ≥ 0.62, or 0.74 for costly steps and unfamiliar layouts |
| 0 → 1 | e < 0.44, or two errors in a row |
| 1 → 2 | e < 0.24, or two errors in a row |
| 2 → 3 | e < 0.14, or two errors in a row |

- One level per attempt, at least one attempt at each level, and no withdrawal right after an error.
- **Back-off:** each withdrawal that had to be undone raises later withdrawal thresholds by 0.03, up to 0.12.
- Practiced and unfamiliar layouts have separate levels, so a new layout never disturbs a familiar one.

The thresholds were calibrated on two simulated families under a rule fixed beforehand: no more errors than a simple staircase, then the best retention. The 0.12 margin for care is *not* supported by calibration. It is a value judgement about real payment errors.

### Timing

Patience P is about the 90th percentile of the person's own unaided response times: P = exp(μ + 1.28σ), from running estimates of the mean and variance of log time, limited to 4 to 60 s and multiplied by the person's setting.

| Level | Wait before help |
|---|---|
| 0 | never; an ignorable offer appears after P |
| 1 | 0.6·P |
| 2 | min(0.25·P, 4 s), stretched |
| 3 | 0.8 s, stretched |

**Stretch:** the wait grows by 0.2·P per success in a row, up to 0.3·P. This is progressive time delay. Without it, heavy help always arrives first and nobody can show that they no longer need it. Someone who chooses "Let me try first" always gets 0.9·P.

## 3. Independence Index (`IndependenceIndex.swift`)

For one attempt with steps i, weight w_i (2 for costly steps, else 1), help h_i, and e_i errors:

S = G · Σ w_i·c_i / Σ w_i,   c_i = credit(h_i)·0.75^(e_i) if finished, else 0

with credit = (1, 0.7, 0.4, 0.1), and gate G = 1 if completed, ½ if stopped, 0 if the result was wrong.

I = 0.45·F + 0.35·V + 0.20·R

F, V, and R are recency-weighted means of S (each older attempt counts 0.6 as much) over practiced layouts, unfamiliar layouts, and attempts at least one day after the previous one.

Tested properties:

- 0 ≤ I ≤ 1; more help or more errors never raises S.
- A stopped attempt scores at most 0.5, and a wrong result scores 0. The original formula, 1 − Σh/(3N), gave a person who stopped at once a perfect 1.
- Perfect repetition of one layout gives I = 0.45, and a perfect first day gives at most 0.80. Independence that has not been tested cannot be claimed.
- An unmeasured part is shown as "not measured", not as zero.

**Limits.** The weights are judgements. The index is ordinal in spirit: 0.6 is not "twice" 0.3. It describes practice inside AEGIS and has not been validated against real phone use.

## 4. Touch (`MotorModel.swift`)

For normally distributed touches, the width holding 96.1% of them is W_e = √(2πe)·σ ≈ 4.133σ (MacKenzie 1992; Soukoreff and MacKenzie 2004). W_e describes spread around the person's *own* mean. If touches also land off center by β, a target of width W_e misses more of them, so AEGIS needs

W = 2|β| + 4.133·σ

- σ comes from the median absolute deviation (×1.4826), blended with a 7-point prior worth six touches, so one stray palm touch cannot resize anything.
- No suggestion before 12 touches, none unless the need exceeds the current size by 4 points, and only sizes 60, 76, or 92.
- The change is a question, asked between rehearsals. Order and position never change.

**Limits.** Only touches that hit a control are measured, so spread is underestimated. Only the vertical axis is used, since the setting controls height. Finger touch also has an absolute precision limit that plain Fitts's law ignores (Bi, Li, and Zhai 2013). Fitts's law itself, MT = a + b·log₂(D/W + 1), is implemented and tested but does not drive any decision in the app.

## 5. Message reading (`ScamAwareness.swift`)

Six kinds of wording are found by fixed rules: hurry, money, codes, claimed identity, links, and secrecy. The output is a list with quotes. There is no score, because a score would be read as a verdict.

Practice is scored with signal detection theory. With hit rate H and false alarm rate F, log-linear corrected (Hautus 1995):

d′ = z(H) − z(F),   c = −½·(z(H) + z(F))

Someone who distrusts every message has perfect hits but d′ = 0. With eight messages the standard deviation of d′ is about 0.7 to 0.8, so AEGIS does not show the number to the person.

## 6. Transfer (`Variation.swift`)

A variation changes layout, wording, step order, and brand: 3⁴ = 81 per scenario. Distance is the weighted count of changed factors (0.35, 0.30, 0.25, 0.10). Controls rotate, so on any screen with three or more choices the goal must move when the layout changes. That guarantee is what gives a tap on the old place its meaning.

A new variation is chosen once average practiced mastery reaches 0.55, at a distance that grows with estimated understanding. Success on one is **near** transfer only (Barnett and Ceci 2002). Nothing here shows transfer to a real banking or parcel app.
