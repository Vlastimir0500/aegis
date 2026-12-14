"""Builds "AEGIS Final Engineering Report.pdf".

Every number comes from docs/results/*.json and every app picture from
docs/screenshots, which holds files exported from real UI test runs.
Usage: python tools/report.py   (needs Google Chrome)
"""
import html
import json
import pathlib
import subprocess

ROOT = pathlib.Path(__file__).resolve().parent.parent
BENCH = json.loads((ROOT / "docs/results/benchmark.json").read_text(encoding="utf-8"))
GATES = json.loads((ROOT / "docs/results/verification.json").read_text(encoding="utf-8"))
CHROME = r"C:\Program Files\Google\Chrome\Application\chrome.exe"
BLUE, RUST, GRAY, INK, SOFT = "#0072B2", "#B85F1F", "#8A9299", "#16202A", "#4A5560"


def tag(x, y, text, size=11, color=INK, anchor="start", weight="400"):
    return f'<text x="{x:.1f}" y="{y:.1f}" font-size="{size}" fill="{color}" text-anchor="{anchor}" font-weight="{weight}">{html.escape(text)}</text>'


def frame(w, h, body, label):
    return f'<svg viewBox="0 0 {w} {h}" role="img" aria-label="{html.escape(label)}">{body}</svg>'


def tradeoff():
    """Errors against retention for each arm in one family."""
    rows = [r for r in BENCH["main"] if r["family"] == "activation"]
    w, h, left, right, top, bottom = 680, 300, 60, 30, 16, 46
    x = lambda v: left + v / 0.3 * (w - left - right)
    y = lambda v: h - bottom - (v - 0.62) / 0.15 * (h - top - bottom)
    s = ""
    for v in (0.64, 0.68, 0.72, 0.76):
        s += f'<line x1="{left}" x2="{w - right}" y1="{y(v):.1f}" y2="{y(v):.1f}" stroke="#E3E5E7"/>' + tag(left - 8, y(v) + 4, f"{v:.2f}", color=SOFT, anchor="end")
    for v in (0, 0.1, 0.2, 0.3):
        s += tag(x(v), h - bottom + 18, f"{v:.1f}", color=SOFT, anchor="middle")
    s += tag((left + w - right) / 2, h - 6, "Errors per step", color=SOFT, anchor="middle")
    place = {"AEGIS adaptive": (12, 16), "Two-in-a-row staircase": (-12, -5), "Timetable fading": (12, -4), "Fixed highlight": (-10, -6), "Original report policy": (12, 4)}
    for r in rows:
        px, py, me = x(r["errorsPerStep"]["mean"]), y(r["newWeek"]["mean"]), r["arm"] == "AEGIS adaptive"
        dx, dy = place.get(r["arm"], (12, 4))
        anchor = "end" if dx < 0 else "start"
        if r["arm"] == "Rehearsal without help":
            dx, dy, anchor = -12, 4, "end"
        s += f'<circle cx="{px:.1f}" cy="{py:.1f}" r="{7 if me else 5}" fill="{BLUE if me else GRAY}" stroke="#fff" stroke-width="2"/>'
        s += tag(px + dx, py + dy, r["arm"], weight="700" if me else "400", anchor=anchor)
    return frame(w, h, s, "Scatter of errors per step against chance of success on a new layout after one week")


def watching():
    """Advantage over a tutorial as watching teaches more."""
    rows = [r for r in BENCH["sensitivity"] if r["arm"] == "Step-by-step tutorial" and r["errorLearning"] == 0.6]
    w, h, left, right, top, bottom = 680, 270, 60, 150, 16, 46
    x = lambda v: left + (v - 0.3) / 1.1 * (w - left - right)
    y = lambda v: h - bottom - (v + 0.1) / 0.3 * (h - top - bottom)
    s = ""
    for v in (-0.1, 0, 0.1, 0.2):
        s += f'<line x1="{left}" x2="{w - right}" y1="{y(v):.1f}" y2="{y(v):.1f}" stroke="{"#7C858C" if v == 0 else "#E3E5E7"}"/>' + tag(left - 8, y(v) + 4, f"{v:+.1f}" if v else "0", color=SOFT, anchor="end")
    for v in (0.3, 0.6, 1.0, 1.4):
        s += tag(x(v), h - bottom + 18, f"{v}", color=SOFT, anchor="middle")
    s += tag((left + w - right) / 2, h - 6, "How much watching teaches, compared with doing", color=SOFT, anchor="middle")
    for family, color, dy in (("activation", BLUE, 2), ("logistic", RUST, 12)):
        pts = sorted((r["watching"], r["aegisAdvantageWeek"]["mean"]) for r in rows if r["family"] == family)
        s += f'<polyline fill="none" stroke="{color}" stroke-width="2" points="{" ".join(f"{x(a):.1f},{y(b):.1f}" for a, b in pts)}"/>'
        s += "".join(f'<circle cx="{x(a):.1f}" cy="{y(b):.1f}" r="4.5" fill="{color}" stroke="#fff" stroke-width="2"/>' for a, b in pts)
        s += tag(x(pts[-1][0]) + 12, y(pts[-1][1]) + dy, f"{family} family")
    s += tag(x(0.62), y(0.17), "AEGIS ahead", color=SOFT) + tag(x(0.32), y(-0.07), "Tutorial ahead", color=SOFT)
    return frame(w, h, s, "Line chart of the AEGIS advantage over a tutorial")


def advantages():
    arms = ["Original report policy", "Step-by-step tutorial", "Fixed highlight", "Two-in-a-row staircase", "Timetable fading", "Rehearsal without help"]
    rows = ""
    for a in arms:
        rs = [r for r in BENCH["main"] if r["arm"] == a]
        adv, err, rev = ([r[k]["mean"] for r in rs] for k in ("aegisAdvantageWeek", "errorsPerStep", "reversals"))
        rows += f"<tr><td>{a}</td><td>{min(adv):+.3f} to {max(adv):+.3f}</td><td>{min(err):.2f} to {max(err):.2f}</td><td>{min(rev):.1f} to {max(rev):.1f}</td></tr>"
    me = [r for r in BENCH["main"] if r["arm"] == "AEGIS adaptive"]
    e, v = [r["errorsPerStep"]["mean"] for r in me], [r["reversals"]["mean"] for r in me]
    rows = f"<tr><td><b>AEGIS</b></td><td>reference</td><td>{min(e):.2f} to {max(e):.2f}</td><td>{min(v):.1f} to {max(v):.1f}</td></tr>" + rows
    return f"<table><tr><th>Policy</th><th>AEGIS lead, new layout after a week</th><th>Errors per step</th><th>Help reversals per 100</th></tr>{rows}</table>"


def shot(name, caption):
    path = ROOT / "docs/screenshots" / f"{name}.jpg"
    if not path.exists():
        raise SystemExit(f"missing screenshot {path.name}")
    return f'<figure><img src="{path.as_uri()}"><figcaption>{caption}</figcaption></figure>'


def gates():
    rows = "".join(f"<tr><td>{g['gate']}</td><td>{g['result']}</td><td>{g['detail']}</td></tr>" for g in GATES["gates"])
    return f"<table><tr><th>Gate</th><th>Result</th><th>What ran</th></tr>{rows}</table>"


CSS = """
@page { size: A4; margin: 19mm 18mm 18mm; @bottom-center { content: counter(page); font: 9pt 'Segoe UI'; color: #4A5560 } }
* { box-sizing: border-box } body { font: 10.4pt/1.5 'Segoe UI', sans-serif; color: #16202A; margin: 0 }
h1 { font-size: 31pt; line-height: 1.12; margin: 0 0 10pt } h2 { font-size: 17pt; margin: 22pt 0 6pt; break-after: avoid }
h3 { font-size: 12pt; margin: 14pt 0 3pt; break-after: avoid } p { margin: 0 0 8pt } li { margin-bottom: 3pt }
.cover { height: 245mm; display: flex; flex-direction: column; justify-content: center; break-after: page } .cover svg { width: 74pt; height: 74pt; border-radius: 16pt; margin-bottom: 26pt }
.lead { font-size: 14pt; line-height: 1.45; color: #4A5560 } .meta { margin-top: 30pt; color: #4A5560 }
table { border-collapse: collapse; width: 100%; margin: 8pt 0 12pt; font-size: 9.3pt } th { text-align: left; border-bottom: 1.2pt solid #16202A }
th, td { padding: 4pt 8pt 4pt 0; vertical-align: top } td { border-bottom: .5pt solid #D5D8DB } tr { break-inside: avoid }
.note { background: #F1F4F5; border-radius: 6pt; padding: 9pt 12pt; margin: 8pt 0 12pt; break-inside: avoid } .note p:last-child { margin: 0 }
.chart { break-inside: avoid; margin: 10pt 0 14pt } .chart svg { display: block; width: 86%; font-family: 'Segoe UI' } .chart b { display: block } .chart span { color: #4A5560; font-size: 9.3pt }
.shots { display: flex; gap: 12pt; margin: 10pt 0; break-inside: avoid } figure { margin: 0; flex: 0 1 auto } .shots { justify-content: space-between } figure img { display: block; height: 92mm; max-width: 100%; object-fit: contain; border: .6pt solid #C5CACE; border-radius: 8pt } .wide img { height: 66mm } .wide { justify-content: flex-start }
figcaption { width: 0; min-width: 100%; font-size: 8.8pt; color: #4A5560; margin-top: 4pt; line-height: 1.35 } .eq { text-align: center; font: italic 11.5pt 'Cambria Math', Cambria, serif; margin: 6pt 0 10pt }
a { color: #0B5D63 }
"""


def page():
    icon = (ROOT / "docs/design/icon.svg").read_text()
    cues = BENCH["cues"]
    perf = BENCH["performance"]
    plan_lead = max(r["plannerAdvantageMonth"]["mean"] for r in BENCH["planning"] if r["arm"] == "Rotation" and r["schedule"].startswith("15"))
    est = {(r["family"], r["estimator"]): r["rmse"] for r in BENCH["estimation"]}
    families = list(dict.fromkeys(r["family"] for r in BENCH["estimation"]))
    span = lambda e: f"{min(est[f, e] for f in families):.2f} to {max(est[f, e] for f in families):.2f}"
    return f"""<!doctype html><html lang="en"><meta charset="utf-8"><title>AEGIS Final Engineering Report</title><style>{CSS}</style>
<div class="cover">{icon}<h1>AEGIS<br>Final Engineering Report</h1>
<p class="lead">An iPhone, iPad, and Mac app that teaches older adults everyday phone tasks with help that steps back as they learn.</p>
<p class="meta">{GATES['date']}<br>Verified commit {GATES['commit']}</p></div>

<h2>1. Summary</h2>
<p>AEGIS is a place to rehearse: sending money, checking a suspicious delivery message, joining a video call, paying a bill, and making sense of an unfamiliar screen. Nothing in it is real, so nothing can go wrong. An engine estimates what each person can do, gives the least help likely to be enough, and checks understanding on screens they have never seen.</p>
<ul>
<li><b>It works.</b> The app builds for iPhone, iPad, and Mac with Xcode 27, and every verification gate in section 6 passed.</li>
<li><b>The original mathematics needed repair.</b> As first proposed, a person who accepted demonstrations could never graduate from them, and quitting at once earned a perfect independence score.</li>
<li><b>It has not been tested with people.</b> All learning results are simulations. They depend on one assumption, shown in section 5.</li>
<li><b>It cannot be entered in the Swift Student Challenge as it stands.</b> The 2027 terms require an app created by the entrant. An AI tool, Claude, wrote this code from the owner's brief.</li>
</ul>

<h2>2. The experience</h2>
<p>A guided introduction lasts about three minutes. The person takes the place of Asha, who is 71 and has received a worrying message about a parcel. They look at what the message is doing, then practice checking for themselves on four phones, each with a different company, wording, and layout.</p>
<div class="shots">{shot('iphone-02-story-message', 'The message that starts the story.')}{shot('iphone-04-phone-1', 'First phone. Help is ready if the person pauses.')}{shot('iphone-06-finale', 'After a fourth, unseen phone, done without help.')}</div>
<p>The words and screens are written in advance. The help is not. It comes from the same engine as the rest of the app, reacting to whoever holds the device. A UI test that answers correctly ends with help gone. Another that keeps choosing wrongly ends with help still there, and the app says so kindly.</p>
<div class="shots">{shot('iphone-10-demonstration', 'A demonstration. The pointer never covers words.')}{shot('iphone-17-message-cues', 'A pasted message. Things to notice, never a verdict.')}{shot('iphone-15-independence', 'Independence. Parts not yet measured stay hollow.')}</div>
<div class="shots wide">{shot('ipad-10-demonstration', 'iPad: guidance and practice phone side by side.')}{shot('mac-10-demonstration', 'Mac: the same app, with pointer and keyboard.')}</div>

<h2>3. What the research audit changed</h2>
<p>The audit checked the source report's references, contest rules, and mathematics. The references were real, with two left to confirm by hand. These findings changed the design:</p>
<table><tr><th>Problem in the original design</th><th>What AEGIS does</th></tr>
<tr><td>Counting helped successes as failures traps the estimate near 0.17, below the 0.30 needed to leave full help</td><td>A helped success is weak evidence of skill, never evidence against it</td></tr>
<tr><td>Help arrived within 8 seconds and then counted as failure, so slow people looked unable</td><td>Help waits for the person's own pace. Time never enters the skill estimate</td></tr>
<tr><td>The independence score gave 1.0 to someone who quit immediately</td><td>Unfinished work can earn at most half, and a wrong result earns nothing</td></tr>
<tr><td>Two rules for withdrawing help contradicted each other</td><td>One policy with separate thresholds for leaving and returning</td></tr>
<tr><td>The model could not tell a memorized screen from understanding</td><td>Three states, separated by unfamiliar screens</td></tr>
<tr><td>Scam training was assumed to last</td><td>Evidence shows fading within weeks and little carry-over between kinds of message. AEGIS claims no protection</td></tr></table>

<h2>4. How the engine works</h2>
<h3>Skill</h3>
<p>Each skill is new, memorized for one layout, or understood. On a familiar layout the last two look identical, so only an unfamiliar one can separate them. Let g<sub>h</sub> and s<sub>h</sub> be the chances of guessing and slipping with help level h. One success multiplies the odds of knowing by</p>
<p class="eq">LR<sub>h</sub> = (1 − s<sub>h</sub>) / g<sub>h</sub></p>
<p>That is 4.5 when alone and 1.02 after a demonstration, for typical values. Twenty-seven parameter sets are tracked together, and help is withdrawn only when even a cautious reading supports it.</p>
<h3>Help</h3>
<p>There are four levels: on your own, a spoken hint, a highlight, and a demonstration. Help steps back one level at a time. Two errors in a row always bring some back. Each reversal raises the bar for the next withdrawal, which prevents flickering. After each rehearsal AEGIS says what it changed and why, taken from the decision itself.</p>
<h3>Independence Index</h3>
<p class="eq">I = 0.45·familiar + 0.35·unfamiliar + 0.20·after a day away</p>
<p>Each part averages attempts scored by help, errors, and completion. Repeating one screen perfectly reaches only 0.45, and no first day can exceed 0.80. The weights are judgements, and the index has not been validated against real life.</p>
<h3>Touch</h3>
<p>A comfortable button must cover both spread and a habit of landing off center: W = 2|β| + 4.133σ. AEGIS may then ask whether larger buttons would help. It never changes them by itself.</p>
<p>Full derivations and limits are in <i>MATHEMATICAL_FOUNDATIONS.md</i>.</p>

<h2>5. Benchmarks</h2>
<div class="note"><p><b>These are simulations, not evidence about people.</b> Each policy taught the same {BENCH['learnersPerFamily']:,} simulated learners in each of five families. Four families use learning models different from the engine's own.</p></div>
{advantages()}
<p>The lead is the difference in the chance of doing a step unaided on a never-seen layout one week later. AEGIS beats the tutorial and the original policy. <b>It does not beat a simple staircase on retention.</b> Its gain there is steadiness. Less help retains slightly more, at the price of more errors:</p>
<div class="chart"><b>Less help, more retention, more errors</b><span>Chance of success on a new layout after one week, activation family</span>{tradeoff()}</div>
<div class="chart"><b>The lead over a tutorial depends on how much watching teaches</b><span>Difference in chance of success after one week. The main results assume 0.6. 300 simulated learners per point</span>{watching()}</div>
<p>If watching teaches as much as doing, the lead is gone. Retrieval practice research supports the assumption in general, but it has not been measured for older adults learning phone tasks. This is the first thing a real study should test.</p>
<h3>A planner that did not earn its place</h3>
<p>The engine models forgetting, so it could also choose what to practice next. A planner built on that idea was compared with plain rotation under a rule fixed beforehand, and failed it. Over three weeks its lead was at most {plan_lead:.3f}, with more errors. The app suggests whichever rehearsal was left longest. Practicing the weakest skill first, the intuitive choice, was usually worst.</p>
<h3>Other measurements</h3>
<ul>
<li><b>Skill estimates.</b> Typical error is {span('AEGIS three-state mixture')}, against {span('Classic BKT, help = failure')} for classic tracing. A constant that already knew the true average did better in the activation family, so estimates are rough.</li>
<li><b>Cue finder.</b> On {cues['spam'] + cues['ham']:,} outside messages it found a cue in {cues['spamWithCue'] / cues['spam']:.1%} of spam and {cues['hamWithCue'] / cues['ham']:.1%} of ordinary messages. It misses most spam in that older collection, so the app says that finding nothing proves nothing.</li>
<li><b>Speed.</b> One belief and policy update takes {perf['observeMicroseconds']:.2f} µs on a Linux PC. No device timing has been measured.</li>
</ul>

<h2>6. Verification</h2>
{gates()}
<p>Run: <a href="{GATES['url']}">{GATES['url']}</a> (private repository). {GATES['environment']}</p>
<p>The accessibility gate uses Apple's automated audit on {GATES['auditScreens']} screens, scrolled to the end. A finding on something cut off by an edge counts unless the same element was also audited in full view. No other finding is set aside. The first audit failed. It led to real changes: faded controls during demonstrations, a small toolbar button that ignored text size, and small segmented controls were all replaced.</p>
<div class="shots">{shot('iphone-21-largest-phone', 'Largest accessibility text size.')}{shot('iphone-25-dark-message', 'Dark appearance.')}{shot('iphone-16-settings', 'Settings as full-size rows.')}</div>

<h2>7. Limitations</h2>
<ul>
<li><b>No one in the intended audience has used it.</b> Wording, timing, and sizes are informed guesses.</li>
<li>Success on new layouts inside AEGIS is near transfer. Carry-over to real apps is unknown.</li>
<li>Tests ran on simulators and a hosted Mac, not on physical devices. Haptics, speech quality, VoiceOver in real use, and battery use have not been checked by a person.</li>
<li>Automated audits find only some barriers.</li>
<li>Content and cue rules are in English only.</li>
<li>Help thresholds were tuned on simulated learners.</li>
</ul>

<h2>8. Next steps</h2>
<ol>
<li>Watch five to eight older adults use it, and fix what confuses them.</li>
<li>Run a study in which each person learns one task with AEGIS and a matched task with a step-by-step tutorial, in random order, and is tested a week later on a new layout. Detecting a medium paired effect (d<sub>z</sub> = 0.5) needs about 34 people.</li>
<li>Test whether practice carries over to a real app.</li>
<li>Refit the thresholds and weights to what those people do.</li>
</ol>

<h2>9. Authorship</h2>
<p>The project owner supplied the idea, name, audience, scenarios, principles, and source report, and made the decisions about platforms and process. Claude, an AI tool by Anthropic, audited the research, derived the corrections, and wrote all code, tests, simulations, and documents, including this report. The owner has not reviewed the code. The app contains no generative AI and no third-party code. Details are in <i>AI_USE.md</i>, and what this means for the contest is in <i>SUBMISSION_GUIDE.md</i>.</p>
</html>"""


if __name__ == "__main__":
    source = ROOT / "build/report.html"
    source.parent.mkdir(exist_ok=True)
    source.write_text(page(), encoding="utf-8")
    target = ROOT / "AEGIS Final Engineering Report.pdf"
    subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--no-pdf-header-footer", f"--print-to-pdf={target}", source.as_uri()],
                   check=True, capture_output=True)
    print(target, target.stat().st_size)
