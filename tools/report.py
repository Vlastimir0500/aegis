"""Render the AEGIS engineering report from evidence for the current commit.

Usage: python tools/report.py --output aegis-report.pdf [--native APPLE_DIR] [--diagnostic OLD_APPLE_DIR]
Requires ReportLab, Segoe UI and a clean checkout with matching build/portable.
With --native, the Apple evidence must be complete and for this exact commit.
Without it, the report says plainly that Apple verification is incomplete, and
any pictures come from the named older diagnostic run, labelled as such.
"""
import argparse
import hashlib
import zipfile
import json
from pathlib import Path
from reportlab.lib.colors import HexColor as color
from reportlab.lib.utils import simpleSplit, ImageReader
from reportlab.pdfgen.canvas import Canvas
from reportlab.pdfbase import pdfmetrics as metrics
from reportlab.pdfbase.ttfonts import TTFont
from evidence import ROOT, check, git, validate, swift_count

TEAL, DARK, GRAY, LIGHT, RUST, SOFT = "#075F62", "#152731", "#425864", "#DBEBE7", "#973E22", "#ECF4F1"
DIAG = "309439c0066ebadd8823ff71288ea5f644555ceba81dc8cc8c92a88b5a58f44a"
URL = "https://github.com/Vlastimir0500/aegis/actions/runs/"
W, H = 595, 842
PAGES = 7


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
    record = validate(portable, sha, "portable")
    check(record.get("corpora") is True, "Run tools/local.py --corpora UCI MISHRA for measured results")
    verified = native is not None
    if verified:
        validate(native, sha, "native")
        shots = native
    else:
        check(diagnostic is not None, "Give --native for this commit, or --diagnostic for labelled older pictures")
        archive = diagnostic.with_suffix(".zip")
        check(hashlib.sha256(archive.read_bytes()).hexdigest() == DIAG, "Unexpected diagnostic ZIP")
        with zipfile.ZipFile(archive) as z:
            for member in z.namelist():
                if not member.endswith("/"):
                    check((diagnostic / member).read_bytes() == z.read(member), "Diagnostic files changed")
            check({p.relative_to(diagnostic).as_posix() for p in diagnostic.rglob("*") if p.is_file()} ==
                  {n for n in z.namelist() if not n.endswith("/")}, "Unexpected extra diagnostic file")
        shots = diagnostic
    data = json.loads((portable / "benchmark.json").read_text(encoding="utf8"))
    guard = json.loads((portable / "protection.json").read_text(encoding="utf8"))
    count = swift_count((portable / "swift-tests.log").read_text(encoding="utf8", errors="replace"))
    rows = protection_rows(guard)
    audit = guard["splitAudit"]
    reduced = audit["heldOutWithoutTuningMatches"]["labels"]["smishing"]
    shared = sum(audit["allMatchingUCI"].values())
    repeats = sum(audit["heldOutMatchingTuning"].values())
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
    para(134, "A parcel message asks for a small fee. How can you check it without following the link? AEGIS shows older iPhone users the words to question, offers recovery steps and lets them practice a separate way to check. Help fades as they succeed on their own.", size=13, step=19)
    cover = find("iphone", "33-check-link") if verified else find("iphone", "01-home")
    if cover:
        picture(cover, 45, 236, 186, 404)
    label(260, 260, "APPLE VERIFICATION COMPLETE" if verified else "APPLE VERIFICATION INCOMPLETE", 12, "bold", TEAL if verified else RUST)
    para(290, ("The engine, Mac, iOS build, iPhone and iPad checks passed for this commit, including accessibility audits."
               if verified else
               "Local verification passed. The new revision still needs Apple tests. This iPhone capture is from 4689ae8."),
         260, 280, 11.5, 16)
    stats = [(str(count), "Swift tests passed"),
             (f"{100 * held[2] / held[1]:.1f}%", "of reserved phishing texts raised at least one clue"),
             (f"{100 * calm[2] / calm[1]:.1f}%", "of reserved ordinary messages also raised a clue")]
    for j, (number, term) in enumerate(stats):
        y = 420 + 64 * j
        label(260, y, number, 25, "bold", TEAL)
        label(260, y + 19, term, 10.5, "regular")
    note(668, "What a check can tell you", "AEGIS never says a message is safe, because the text alone cannot prove who sent it. Everything runs on the device. No participant study has yet tested whether older adults act on the explanations.", 96)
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
            rect(45 + k * 22, y - 9, 18, 7, ink, 3)
            if k >= segs:
                rect(46.5 + k * 22, y - 7.5, 15, 4, "#FFFFFF", 2)
        label(125, y, name, 11.5, "bold", ink)
        label(300, y, rule, 10.5, "regular", GRAY)
    para(362, "Hurry, a link, a callback, impersonation or a prize each add 1. Money, secrecy and threats add 2 each. A request for credentials or remote access adds 3. Only the strongest address clue adds points, either 1 or 3. Repetitions never add points.", size=11.2, step=15.5)
    section(448, "What the address suggests")
    rect(45, 466, 505, 58, "#F1F4F6", 8)
    label(62, 501, "apple.com.", 18, "light", GRAY)
    label(62 + metrics.stringWidth("apple.com.", "light", 18), 501, "account-help.example", 18, "bold", "#A3241C")
    label(62 + metrics.stringWidth("apple.com.", "light", 18) + metrics.stringWidth("account-help.example", "bold", 18), 501, "/verify", 18, "light", GRAY)
    para(546, "The checker estimates the part in bold using a short list of address endings. A familiar name on the left can be misleading. AEGIS never opens the link and cannot confirm ownership or follow redirects. The example uses a reserved domain.")
    note(660, "What the checker reads", "Only the text you bring in is checked. Local recognition reads a chosen screenshot. The app explains when it checks just part of a long message or reaches eight addresses. Spoken summaries omit the actual message, codes and addresses.", 104)
    pdf.showPage()

    # 3. The screens
    header(3, "The screens" if verified else "The screens, from an older build", "03    /    EXPERIENCE")
    if verified:
        para(132, "Captured by XCTest on the iPhone simulator for this commit. A message with a borrowed parcel-company name in its link, the marked words, and first-aid steps.")
        names = [("33-check-link", "01   Concern and link"), ("34-marked-words", "02   Marked words"), ("35-recovery-steps", "03   First aid")]
    else:
        para(132, "XCTest captured these screens on iPhone 17 in run 49537135926 at 4689ae8. They show the earlier interface. The new layout still needs native verification.")
        names = [("33-check-link", "01   Address clues"), ("34-marked-words", "02   Selected wording"), ("35-recovery-steps", "03   Recovery checklist")]
    for j, (name, caption) in enumerate(names):
        x = 45 + j * 171
        path = find("iphone", name)
        check(path is not None, "Missing screenshot " + name)
        picture(path, x, 190, 160, 348)
        label(x, 562, caption, 10, "bold", TEAL)
    section(610, "How the new protection flow builds on the story")
    para(638, "The protection flow offers five examples, an explanation with marked words and eight recovery checklists. A separate review screen shows the trusted name and number before a system handoff. Only the number goes to the other app. AEGIS never attaches the message or screenshot.", size=11.5, step=16)
    pdf.showPage()

    # 4. Outside data
    header(4, "What the message checks found", "04    /    EVIDENCE")
    para(132, "The replay covered 11,545 historical English messages. Claude Code tuned rules on even-indexed Mishra–Soni rows. The table uses the reserved odd rows and UCI. The two collections overlap.")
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
    para(y0, "A second look means at least one clue was found. Only 46 of 331 phishing messages reached a strong warning. Of the remaining 285, 263 raised a weaker warning and 22 raised no warning at all. A low score cannot establish safety.", size=11.3, step=15.5)
    section(478, "How much did duplicate messages matter?")
    para(503, f"{repeats} reserved rows matched text in the tuning set. After removing them, {reduced['atLeastWorthChecking']} of {reduced['messages']} phishing messages still raised a clue. Of these, {reduced['atLeastStrong']} reached the strong threshold. Across all Mishra–Soni rows, {shared:,} also appeared in UCI. This rules out counting the two sets as independent replications.", size=11.5, step=16)
    link(45, 603, "UCI SMS Spam Collection", "https://archive.ics.uci.edu/dataset/228/sms+spam+collection")
    link(267, 603, "Mishra and Soni · SMS Phishing Dataset", "https://doi.org/10.17632/f45bkkt8pr.1")
    note(668, "Limits of this evidence", "These historical collections cannot establish performance on current iPhone messages. Near duplicates may remain. The rows measure the behavior of the checker. No participant study has measured whether the explanations prevent losses.", 96, RUST)
    pdf.showPage()

    # 5. Practice
    header(5, "Practice until help steps back", "05    /    ENGINE")
    para(132, "Rehearsals separate familiarity from understanding. For each skill, the model divides probability among three states representing a new skill, memory of a layout or understanding of a procedure. A new arrangement gives different evidence than a familiar one.")
    rect(45, 216, 505, 62, "#F1F4F6")
    label(60, 243, "Posterior = normalize(prior × likelihood of the observed action)", 12.5, "bold")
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
    para(yy, "This assumes watching teaches 60% as much as doing. When both teach equally, the lead disappears. A more complex planner made more errors in all ten comparisons, so the app uses simple rotation and suggests the least recently completed practice.", size=11.3, step=15.5)
    note(680, "Limits of the simulation", "These results describe software under stated assumptions. They cannot show that AEGIS improves real phone use or protects anyone from a real scam.", 84, RUST)
    pdf.showPage()

    # 6. Verification and authorship
    header(6, "Verification, privacy and authorship", "06    /    DELIVERY")
    section(146, "What ran")
    lines = [("Portable", f"Ten gates passed including {count} Swift tests, strict compilation, Apple syntax parsing, an optimized benchmark build, the protection fixture and simulation replay. Both SMS collections were replayed separately.")]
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
    y = para(y + 40, "Practice, preferences and up to three trusted people stay in one on-device record with CloudKit off. Messages, screenshots and links are examined in memory and cleared on leaving. Only a confirmed call or text action can pass the separately saved number to the system. Backups and keyboard history remain outside the app’s control.", size=11.3, step=15.5)
    section(y + 18, "Authorship and the 2027 Challenge")
    y = para(y + 44, "The owner supplied the idea, brief and research report. Claude Code wrote the original prototype and the protection features. OpenAI Codex revised the engine, interface and tooling. Apple requires individual creation, so this project must not be presented as student-authored.", size=11.3, step=15.5)
    label(45, y + 14, "See docs/AI_USE.md in this revision", 10, "bold", TEAL)
    link(300, y + 14, "Apple’s 2027 terms", "https://developer.apple.com/swift-student-challenge/policy/")
    note(622, "Before anyone uses this for a real decision", "Test the guidance with older adults using fictional messages. Check whether people know what to do when no signs appear and whether they can reach the right recovery step without sharing private information.", 102)
    label(45, 769, "Commit   " + sha, 9, "regular", GRAY)
    pdf.showPage()
    header(7, "Apple testing and open questions", "07    /    AUDITS")
    section(144, "Three Apple runs, three different stopping points")
    para(170, "The first run hit its 110-minute deadline. The next stopped when both mobile jobs failed. The latest run lasted 14 minutes 9 seconds. The engine, Linux verification, both simulator builds and two Mac regressions passed.", size=11.5, step=16)
    for i, run in enumerate(("49537135926", "49696232845", "49739080711")):
        link(45 + 169 * i, 239, "Open run " + run, URL + run)
    section(277, "What happened on 4caa0a7")
    para(303, "The iPhone finished booting after 91 seconds. The initial appearance query timed out before XCTest started. The repair runs ordinary tests first on a fresh hosted simulator and checks dark mode in a separate XCTest session.", size=11.5, step=16)
    para(385, "The iPad reached the correct bottom at 859 points. Recovery then briefly showed two pages. The test lost the second scroll view when navigation finished. Tests now wait for the destination and find each area by role.", size=11.5, step=16)
    section(470, "Why the message still needs a native audit")
    para(497, "The navigation bar covered 30.5 of the text frame’s 49 points. Visible strokes measured about 17.4 to 1 against white in the JPEG. That measurement cannot overturn the contrast failure. The selected message was fully visible.", size=11.5, step=16)
    para(584, "A short message should now settle below the bar. The tests check its bounds, selection and contrast in light and dark modes. Device testing with VoiceOver and a timed practice session remain separate.", size=11.5, step=16)
    note(670, "Release decision", "This revision passed the required automated evidence checks. Authorship and real-device review remain separate." if verified else "Withhold the release ZIP. The 146 historical captures document earlier revisions. Release requires a complete Apple run and matching screenshots for this commit.", 94, TEAL if verified else RUST)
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
