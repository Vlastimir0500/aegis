"""Render the AEGIS engineering report from evidence for the current commit.

Usage: python tools/report.py --output aegis-report.pdf [--native APPLE_DIR] [--diagnostic OLD_APPLE_DIR]
Requires ReportLab, Segoe UI and a clean checkout with matching build/portable.
With --native, the Apple evidence must be complete and for this exact commit.
Without it, the report says plainly that Apple verification is incomplete, and
any pictures come from the named older diagnostic run, labelled as such.
"""
import argparse
import json
from pathlib import Path
from reportlab.lib.colors import HexColor as color
from reportlab.lib.utils import simpleSplit, ImageReader
from reportlab.pdfgen.canvas import Canvas
from reportlab.pdfbase import pdfmetrics as metrics
from reportlab.pdfbase.ttfonts import TTFont
from evidence import ROOT, check, git, manifest, validate, swift_count

TEAL, DARK, GRAY, LIGHT, RUST, SOFT = "#075F62", "#152731", "#425864", "#DBEBE7", "#973E22", "#ECF4F1"
DIAG = "51f7f5eb6b4baac57919164ea4e94160dcf6533e"
URL = "https://github.com/Vlastimir0500/aegis/actions/runs/"
W, H = 595, 842
PAGES = 6


def protection_rows(data):
    rows = []
    for corpus in data["corpora"]:
        name = "UCI" if corpus["source"].startswith("UCI") else "held out" if "held out" in corpus["source"] else None
        if not name:
            continue
        for label in ("smishing", "spam", "ham"):
            r = corpus["labels"].get(label)
            if r:
                rows.append((f"{'UCI' if name == 'UCI' else 'Mishra–Soni held out'}: {'ordinary' if label == 'ham' else label}",
                             r["messages"], r["atLeastWorthChecking"], r["atLeastStrong"]))
    return rows


def render(portable, native, diagnostic, output):
    sha = git("rev-parse", "HEAD")
    check(not git("status", "--porcelain"), "Use a clean checkout")
    validate(portable, sha, "portable")
    verified = native is not None
    if verified:
        validate(native, sha, "native")
        shots = native
    else:
        check(diagnostic is not None, "Give --native for this commit, or --diagnostic for labelled older pictures")
        record = json.loads((diagnostic / "record.json").read_text(encoding="utf8"))
        check(record["commit"] == DIAG and record["files"] == manifest(diagnostic), "Wrong diagnostic evidence")
        shots = diagnostic
    data = json.loads((portable / "benchmark.json").read_text(encoding="utf8"))
    guard = json.loads((ROOT / "docs/results/protection.json").read_text(encoding="utf8"))
    count = swift_count((portable / "swift-tests.log").read_text(encoding="utf8", errors="replace"))
    rows = protection_rows(guard)
    held = next(r for r in rows if r[0] == "Mishra–Soni held out: smishing")
    calm = next(r for r in rows if r[0] == "Mishra–Soni held out: ordinary")
    for key, file in (("regular", "segoeui"), ("bold", "segoeuib"), ("light", "segoeuil")):
        metrics.registerFont(TTFont(key, "C:/Windows/Fonts/" + file + ".ttf"))
    pdf = Canvas(str(output), pagesize=(W, H))
    pdf.setTitle("AEGIS | Engineering report")
    pdf.setAuthor("AEGIS project | AI-built prototype (Claude Code and OpenAI Codex), see docs/AI_USE.md")

    def label(x, y, s, size=11, face="regular", ink=DARK):
        check(x + metrics.stringWidth(s, face, size) < W - 24, "Text overrun: " + s)
        pdf.setFillColor(color(ink))
        pdf.setFont(face, size)
        pdf.drawString(x, H - y, s)

    def rect(x, y, w, h, ink, r=0):
        pdf.setFillColor(color(ink))
        if r:
            pdf.roundRect(x, H - y - h, w, h, r, stroke=0, fill=1)
        else:
            pdf.rect(x, H - y - h, w, h, stroke=0, fill=1)

    def para(y, text, x=45, width=505, size=12, step=17, ink=GRAY, face="regular"):
        for line in simpleSplit(text, face, size, width):
            label(x, y, line, size, face, ink)
            y += step
        return y

    def find(device, name):
        found = sorted((shots / device).glob(name + "*.jpg"))
        return found[0] if found else None

    def picture(path, x, y, w, h):
        pic = ImageReader(str(path))
        width, height = pic.getSize()
        scale = min(w / width, h / height)
        a, b = width * scale, height * scale
        pdf.drawImage(pic, x + (w - a) / 2, H - y - b, width=a, height=b)

    def header(n, title, section):
        label(45, 41, "AEGIS     /     ENGINEERING REPORT", 10, "bold", TEAL)
        label(430, 41, section, 9, "bold", GRAY)
        rect(45, 54, 505, 1, LIGHT)
        label(45, 101, title, 26, "bold")
        rect(45, 788, 505, 1, LIGHT)
        label(45, 807, "COMMIT  " + sha[:12] + ("     /     APPLE VERIFIED" if verified else "     /     APPLE NOT VERIFIED"), 9, "bold", GRAY)
        label(495, 807, f"{n:02d}  /  {PAGES:02d}", 9, "bold", TEAL)

    def section(y, s):
        label(45, y, s, 15, "bold", TEAL)

    def note(y, heading, content, h=87, ink=TEAL):
        rect(45, y, 505, h, SOFT)
        rect(45, y, 3, h, ink)
        label(60, y + 22, heading, 11, "bold", ink)
        end = para(y + 42, content, 60, 474, 11, 15)
        check(end <= y + h + 5, "Note overflow: " + heading)

    def link(x, y, caption, url):
        label(x, y, caption, 10, "bold", TEAL)
        pdf.linkURL(url, (x, H - y - 3, x + metrics.stringWidth(caption, "bold", 10), H - y + 12), relative=0, thickness=0)

    # 1. Purpose and status
    header(1, "Check before you act", "01    /    SUMMARY")
    para(134, "AEGIS helps older iPhone users with scams. It marks the words in a message that should give pause, shows where each link really goes without opening it, and suggests one next step: ask someone you trust. If something already went wrong, it gives first-aid steps. It also teaches the habit through practice where help steps back.", size=13, step=19)
    cover = find("iphone", "33-check-link") if verified else find("iphone", "02-story-message")
    if cover:
        picture(cover, 45, 236, 186, 404)
    label(260, 260, "APPLE VERIFICATION COMPLETE" if verified else "APPLE VERIFICATION INCOMPLETE", 12, "bold", TEAL if verified else RUST)
    para(290, ("Every native gate passed for this commit: engine, Mac, iOS build, iPhone and iPad, including the accessibility audits."
               if verified else
               "This commit has not passed the native Apple gates. Portable checks passed. The picture comes from the older commit 51f7f5e."),
         260, 280, 11.5, 16)
    stats = [(str(count), "Swift tests passed"),
             (f"{100 * held[2] / held[1]:.1f}%", "of held-out smishing marked for a second look"),
             (f"{100 * calm[2] / calm[1]:.1f}%", "of held-out ordinary texts marked")]
    for j, (number, term) in enumerate(stats):
        y = 420 + 64 * j
        label(260, y, number, 25, "bold", TEAL)
        label(260, y + 19, term, 10.5, "regular")
    note(668, "No verdicts, no uploads", "AEGIS never says a message is safe, because the text alone cannot prove who sent it. Everything runs on the device. No participant study has yet tested whether older adults act on the explanations.", 96)
    pdf.showPage()

    # 2. How a check works
    header(2, "What a check shows", "02    /    PROTECTION")
    para(132, "Each point of concern comes from a sign shown with the words that caused it. Tapping a sign marks those words in the message.")
    section(196, "Four levels, never a pass")
    for j, (name, ink, segs, rule) in enumerate([
            ("No familiar warning signs", TEAL, 0, "score 0. Says this does not prove who sent it"),
            ("Worth a second look", "#8A4B08", 1, "score 1 to 2"),
            ("Strong warning signs", "#A3241C", 2, "score 3 to 5"),
            ("Stop and check first", "#A3241C", 3, "score 6 or more")]):
        y = 222 + 30 * j
        for k in range(3):
            rect(45 + k * 22, y - 9, 18, 7, ink if k < segs else LIGHT, 3)
        label(125, y, name, 11.5, "bold", ink)
        label(300, y, rule, 10.5, "regular", GRAY)
    para(362, "Weights: hurry, link, a number to call, claims of identity and offers of something for nothing count 1. Money, secrecy and threats count 2. Codes or passwords, remote access and a deceptive address count 3. Only the strongest address sign counts.", size=11.2, step=15.5)
    section(448, "Where a link really goes")
    rect(45, 466, 505, 58, "#F1F4F6", 8)
    label(62, 501, "apple.com.", 18, "light", GRAY)
    label(62 + metrics.stringWidth("apple.com.", "light", 18), 501, "account-help.top", 18, "bold", "#A3241C")
    label(330, 501, "/verify", 18, "light", GRAY)
    para(546, "AEGIS splits the address as text. Only the part before the ending decides who runs the site, so it is drawn in bold. It names borrowed and lookalike names, letters from other alphabets, hidden destinations after an @, numeric addresses and shorteners. Nothing is fetched, so no website learns the address was checked.")
    note(660, "What iOS does and does not allow", "Apps cannot read Messages or calls. AEGIS checks what the person pastes or chooses as a screenshot. It explains and links to the iPhone's own Screen Unknown Senders, Filter Spam and call screening instead of shipping a duplicate filter or an invented caller list.", 104)
    pdf.showPage()

    # 3. The screens
    header(3, "The screens" if verified else "The screens, from an older build", "03    /    EXPERIENCE")
    if verified:
        para(132, "Captured by XCTest on the iPhone simulator for this commit. A message with a borrowed parcel-company name in its link, the marked words, and first-aid steps.")
        names = [("33-check-link", "01   Concern and link"), ("34-marked-words", "02   Marked words"), ("35-recovery-steps", "03   First aid")]
    else:
        para(132, "No native screenshot exists yet for this commit. These come from commit 51f7f5e, before the protection features, and show the practice story.")
        names = [("02-story-message", "01   The message"), ("04-phone-1", "02   First phone"), ("06-finale", "03   Help stepped back")]
    for j, (name, caption) in enumerate(names):
        x = 45 + j * 171
        path = find("iphone", name)
        check(path is not None, "Missing screenshot " + name)
        picture(path, x, 190, 160, 348)
        label(x, 562, caption, 10, "bold", TEAL)
    para(600, "Next steps sit under every result: text or call the trusted person with the message attached, hear the result read aloud, open first aid, or practice the matching task. Haptics mark a strong result. Motion is removed when Reduce Motion is on.", size=11.5, step=16)
    pdf.showPage()

    # 4. Outside data
    header(4, "Measured on messages it never saw", "04    /    EVIDENCE")
    para(132, "Two public, labelled SMS corpora (CC BY 4.0). Rules were revised while reading even rows of the Mishra–Soni set only. Its odd rows and the whole UCI set were used only to measure.")
    label(45, 205, "Messages", 10, "bold", GRAY)
    label(330, 205, "Second look or higher", 10, "bold", GRAY)
    label(465, 205, "Strong or higher", 10, "bold", GRAY)
    for j, (name, n, worth, strong) in enumerate(rows):
        y = 232 + 27 * j
        rect(45, y - 15, 505, 1, LIGHT)
        label(45, y, f"{name} ({n:,})", 11, "regular")
        share = worth / n
        rect(330, y - 9, 90 * share, 9, TEAL if "ordinary" not in name else "#8A4B08")
        label(425, y, f"{100 * share:.1f}%", 10.5, "bold")
        label(465, y, f"{100 * strong / n:.1f}%", 10.5, "regular")
    y0 = 232 + 27 * len(rows) + 20
    para(y0, "The six original cues marked 37.5% of UCI spam. Cues for a number to call and offers of something for nothing account for most of the gain. About one ordinary message in 60 is marked worth a second look. The strong level is rare on ordinary texts but also misses most smishing, so a low level must never reassure.", size=11.3, step=15.5)
    note(668, "Limits of this evidence", "Both corpora are old and English. Modern toll and bank texts are under-represented, and address signs fire on at most about 2% of any class. The address checks rest on constructed unit tests. No person has used AEGIS in a study.", 96, RUST)
    pdf.showPage()

    # 5. Practice
    header(5, "Practice until help steps back", "05    /    ENGINE")
    para(132, "Rehearsals separate familiarity from understanding. For each skill, the model divides probability among three states: new, remembering a layout, or understanding the procedure. A new arrangement gives different evidence than a familiar one.")
    rect(45, 216, 505, 62, "#F1F4F6")
    label(60, 243, "posterior(state)  ∝  prior(state) × P(action | state, help, layout)", 13, "bold")
    label(60, 266, "27 combinations of learning, guessing and slipping keep uncertainty visible.", 11, "regular", GRAY)
    section(318, "AEGIS compared with a step-by-step tutorial")
    label(45, 340, "Simulated week-later advantage in percentage points, paired 95% intervals, 1,000 synthetic learners per family", 10, "regular", GRAY)
    tutorial = [r for r in data["main"] if r["arm"] == "Step-by-step tutorial"]
    for j, r in enumerate(tutorial):
        y = 372 + j * 29
        label(45, y, r["family"].capitalize(), 11, "bold")
        d = r["aegisAdvantageWeek"]
        value, ci = d["mean"] * 100, d["ci"] * 100
        rect(153, y - 10, value * 43, 10, TEAL)
        rect(153 + (value - ci) * 43, y - 6, ci * 86, 2, DARK)
        label(460, y, f"+{value:.2f} ± {ci:.2f}", 11, "bold", TEAL)
    yy = 372 + 29 * len(tutorial) + 12
    para(yy, "This assumes watching teaches 60% as much as doing. When both teach equally, the lead disappears. A more complex planner made more errors in all ten comparisons, so the app keeps simple rotation: it suggests the least recently completed practice.", size=11.3, step=15.5)
    note(680, "Simulation, not people", "These results describe software under stated assumptions. They cannot show that AEGIS improves real phone use or protects anyone from a real scam.", 84, RUST)
    pdf.showPage()

    # 6. Verification and authorship
    header(6, "Verification, privacy and authorship", "06    /    DELIVERY")
    section(146, "What ran")
    lines = [("Portable", f"Nine gates passed for this commit: structure, contrast, tooling, Apple syntax, {count} Swift tests, release build, planner, benchmark and replay.")]
    if verified:
        record = json.loads((native / "record.json").read_text(encoding="utf8"))
        run = record.get("run")
        lines.append(("Apple", "Xcode 27 engine tests, Mac, iOS build, iPhone and iPad UI suites passed, with every accessibility audit and no skipped test." + (f" Run {run}." if run else "")))
    else:
        lines.append(("Apple", "Not verified for this commit. Packaging is blocked until a complete native record exists."))
    y = 172
    for name, text in lines:
        label(45, y, name, 11, "bold", TEAL)
        y = para(y, text, 140, 410, 11, 15) + 10
    section(y + 14, "Privacy")
    y = para(y + 40, "Practice, preferences and up to three trusted people stay in one on-device record with CloudKit off. Messages, screenshots and links are examined in memory and cleared on leaving. AEGIS opens no link and contacts nobody. Call and text buttons hand over to the system.", size=11.3, step=15.5)
    section(y + 18, "Authorship and the 2027 Challenge")
    y = para(y + 44, "The owner supplied the idea, brief and research report. Claude Code wrote the original prototype and the protection features. OpenAI Codex revised the engine, interface and tooling. Apple requires individual creation, so this project must not be presented as student-authored.", size=11.3, step=15.5)
    link(45, y + 14, "AI contributions: docs/AI_USE.md", "https://github.com/Vlastimir0500/aegis/blob/main/docs/AI_USE.md")
    link(300, y + 14, "Apple’s 2027 terms", "https://developer.apple.com/swift-student-challenge/policy/")
    label(45, 769, "Commit   " + sha, 9, "regular", GRAY)
    pdf.showPage()
    pdf.save()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--portable", type=Path, default=ROOT / "build/portable")
    parser.add_argument("--native", type=Path)
    parser.add_argument("--diagnostic", type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    render(args.portable, args.native, args.diagnostic, args.output)
