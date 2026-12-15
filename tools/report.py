"""Render the December engineering review from portable evidence and the original Xcode diagnostic.

Usage: python tools/report.py --native /path/to/apple-51f7...-1 --output review.pdf
Requires ReportLab, Segoe UI and a clean checkout with matching build/portable.
The report explicitly separates the incomplete Apple run from the portable results.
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

TEAL, DARK, GRAY, LIGHT, RUST = "#075F62", "#152731", "#425864", "#DBEBE7", "#973E22"
DIAG = "51f7f5eb6b4baac57919164ea4e94160dcf6533e"
URL = "https://github.com/Vlastimir0500/aegis/actions/runs/"
W, H = 595, 842


def render(portable, native, output):
    sha = git("rev-parse", "HEAD")
    check(not git("status", "--porcelain"), "Use a clean checkout")
    validate(portable, sha, "portable")
    diagnostic = json.loads((native/"record.json").read_text(encoding="utf8"))
    check(diagnostic["commit"] == DIAG and diagnostic["files"] == manifest(native), "Wrong diagnostic evidence")
    check(diagnostic["gates"] == {"mac":"failed", "iphone":"passed", "ios-build":"passed", "ipad":"failed"},
          "The diagnostic does not match the review")
    data = json.loads((portable/"benchmark.json").read_text(encoding="utf8"))
    count = swift_count((portable/"swift-tests.log").read_text(encoding="utf8", errors="replace"))
    for key, file in (("regular","segoeui"),("bold","segoeuib"),("light","segoeuil")):
        metrics.registerFont(TTFont(key, "C:/Windows/Fonts/" + file + ".ttf"))
    pdf = Canvas(str(output), pagesize=(W,H))
    pdf.setTitle("AEGIS | Engineering review and verification evidence")
    pdf.setAuthor("AEGIS project | OpenAI Codex, AI-assisted engineering record")

    def label(x,y,s,size=11,face="regular",ink=DARK):
        check(x + metrics.stringWidth(s, face, size) < W-24, "Text overrun: "+s)
        pdf.setFillColor(color(ink))
        pdf.setFont(face,size)
        pdf.drawString(x,H-y,s)

    def rect(x,y,w,h,ink):
        pdf.setFillColor(color(ink))
        pdf.rect(x,H-y-h,w,h,stroke=0,fill=1)

    def para(y,text,x=45,width=505,size=12,step=17,ink=GRAY):
        for line in simpleSplit(text,"regular",size,width):
            label(x,y,line,size,"regular",ink)
            y += step
        return y

    def picture(name,x,y,w,h):
        pic = ImageReader(str(native / name))
        width,height = pic.getSize()
        scale = min(w/width,h/height)
        a,b = width*scale,height*scale
        pdf.drawImage(pic,x+(w-a)/2,H-y-b,width=a,height=b)

    def header(n,title,section):
        label(45,41,"AEGIS     /     ENGINEERING REVIEW",10,"bold",TEAL)
        label(430,41,section,9,"bold",GRAY)
        rect(45,54,505,1,LIGHT)
        label(45,101,title,27,"bold")
        rect(45,788,505,1,LIGHT)
        label(45,807,"15 DEC 2026     /     CANDIDATE  "+sha[:12],9,"bold",GRAY)
        label(495,807,f"{n:02d}  /  06",9,"bold",TEAL)

    def section(y,s):
        label(45,y,s,16,"bold",TEAL)

    def note(y,heading,content,h=87):
        rect(45,y,505,h,"#ECF4F1")
        rect(45,y,3,h,TEAL)
        label(60,y+22,heading,11,"bold",TEAL)
        end=para(y+42,content,60,474,11,15)
        check(end<=y+h+5, "Note overflow")

    def link(x,y,caption,url):
        label(x,y,caption,10,"bold",TEAL)
        pdf.linkURL(url,(x,H-y-3,x+metrics.stringWidth(caption,"bold",10),H-y+12),relative=0,thickness=0)

    header(1,"Practice until help can step back","01    /    DECISION")
    para(136,"AEGIS gives older adults a place to try everyday phone tasks without sending money, following links or changing real accounts.",size=14,step=20)
    picture("iphone/02-story-message.jpg",45,207,186,404)
    label(260,231,"RELEASE ON HOLD",12,"bold",RUST)
    para(263,"The portable engine passed its tests and replayed the benchmark. Apple verification is incomplete. This prototype also has a separate authorship issue for the Swift Student Challenge.",260,280,12,17)
    for j,(number,term) in enumerate([(str(count),"Swift tests passed"),("351","simulation rows checked"),("1 / 3","Apple targets passed the story test")]):
        y=416+68*j
        label(260,y,number,25,"bold",TEAL)
        label(260,y+20,term,11,"regular")
    label(260,609,"The Apple result is from 51f7f5e only.",11,"bold",RUST)
    note(653,"The design question","Can a person learn how to check a request on a different screen, even when the buttons move? The story measures behavior inside the rehearsal. No participant study has tested transfer to real services.",99)
    pdf.showPage()

    header(2,"Asha checks a delivery fee","02    /    EXPERIENCE")
    para(132,"A message asks for $1.99 before midnight. Asha opens the fictional parcel app herself and checks order 7714. Each phone changes the wording or positions.")
    for j,(name,caption) in enumerate([("04-phone-1","01   First layout"),("04-phone-4","02   New combination"),("06-finale","03   What happened")]):
        x=45+j*171
        picture("iphone/"+name+".jpg",x,193,160,348)
        label(x,566,caption,10,"bold",TEAL)
    para(601,"On this run the planned assistance moved from demonstration through highlight and hint to independent practice. The last phone records three steps without help. The dots describe planned assistance. A hint that never appeared cannot reduce credit.",size=11.6,step=16)
    note(685,"The three-minute goal is still open","The iPhone UI test took 260.525 seconds. About 160 seconds elapsed between the first story tap and the message screenshot. This is automation timing. A timed offline walkthrough with a person remains necessary.",89)
    pdf.showPage()

    header(3,"How a choice changes the model","03    /    ENGINE")
    para(132,"The portable engine receives actions and elapsed time. SwiftUI handles the phone layout, narration and feedback. Tests can replay a session without a device.")
    section(208,"Separate familiarity from understanding")
    para(235,"For each skill, the model divides probability among three states. Someone may be new, may remember a layout, or may understand the procedure. Success in a familiar position cannot distinguish the latter two. A new arrangement gives the model different evidence.")
    rect(45,321,505,75,"#F1F4F6")
    label(60,349,"posterior(state)  ∝  prior(state) × P(action | state, help, layout)",13,"bold")
    label(60,375,"27 combinations of learning, guessing and slipping keep uncertainty visible.",11,"regular",GRAY)
    section(442,"Respond to the help actually used")
    para(468,"At the example guess and slip rates of 0.20 and 0.10, an unaided success is 4.50 times as likely with the skill as without it. After a demonstration the ratio falls to about 1.02. The policy uses a cautious estimate to withdraw one level of help and restores support after repeated errors.")
    section(575,"Keep the time since practice")
    para(601,"The original session advanced the date when planning. That consumed the time gap before an action could update the memory estimate. A preview now leaves the recorded date untouched. Seven days after a first practice, an unaided success changes the seven-day half-life to 14 days. An error changes it to 4.9 days.")
    note(689,"What the progress ring can measure","Practiced performance contributes 45%, unfamiliar layouts 35% and a return after a day 20%. Unmeasured parts remain visible as missing evidence. The weights are design choices, not validated measures of everyday independence.",87)
    pdf.showPage()

    header(4,"What the simulations support","04    /    BENCHMARKS")
    para(132,"Each policy faced the same 1,000 synthetic learners per family. The outcome is the estimated probability of an unaided step on an unseen layout after one week. No person took part.")
    section(213,"AEGIS compared with a step-by-step tutorial")
    label(45,237,"Difference in percentage points with paired 95% intervals",11,"regular",GRAY)
    rows = [r for r in data["main"] if r["arm"]=="Step-by-step tutorial"]
    for j,r in enumerate(rows):
        y=273+j*31
        label(45,y,r["family"].capitalize(),11,"bold")
        d = r["aegisAdvantageWeek"]
        value = d["mean"]*100
        ci = d["ci"]*100
        rect(153,y-10,value*43,10,TEAL)
        rect(153+(value-ci)*43,y-6,ci*86,2,DARK)
        for a in (value-ci,value+ci):
            rect(153+a*43,y-13,1,16,DARK)
        label(460,y,f"+{value:.2f} ± {ci:.2f}",11,"bold",TEAL)
    para(430,"This comparison assumes watching teaches 60% as much as doing. When both taught equally, the lead disappeared in the two families tested. When watching taught more, the tutorial won.",size=11.7,step=16)
    section(520,"Keep rotation")
    para(546,"The more complex planner caused more errors in all ten family and schedule comparisons. Its one-month gain over rotation was inconclusive in the matched family for both schedules. The app continues to suggest the least recently completed practice.")
    section(640,"Keep motor changes optional")
    para(666,"In a separate simulation with 17 points of vertical spread, 8 points of bias and 10% stray taps, a 60-point target missed 14.83% of taps. The suggestion based only on hits missed 10.26%. A fixed 76-point target missed 7.60%. Successful taps alone underestimate the difficulty.")
    label(45,763,"Source data   /   docs/results/benchmark.json and tools/touch_sensitivity.py",10,"bold",GRAY)
    pdf.showPage()

    header(5,"What actually ran on Apple","05    /    NATIVE")
    para(133,"Xcode 27.2 on macOS 27.0.1 built the iOS test target. This diagnostic selected one story test per platform at commit 51f7f5e. All 22 images in the evidence set come from that run.")
    picture("mac/04-phone-4.jpg",45,198,324,246)
    picture("ipad/01-home.jpg",385,198,165,246)
    label(45,458,"Mac   /   fourth practice layout",10,"bold",TEAL)
    label(385,458,"iPad Air   /   home",10,"bold",TEAL)
    for j,(device,status,detail) in enumerate([
        ("Mac","FAILED","The final headline passed. The additional count assertion failed. The log did not capture the actual label."),
        ("iPhone 17","PASSED","The story completed with three unaided steps on the fourth phone. The separate practice history stayed empty."),
        ("iPad Air M4","FAILED","The app did not report idle after the story tap. The UI snapshot timed out. The cause remains unconfirmed.")]):
        y=494+j*61
        label(45,y,device,11,"bold")
        label(45,y+17,status,9,"bold",TEAL if status=="PASSED" else RUST)
        para(y,detail,159,386,11,15)
    note(664,"Follow-up changes need a new native run","Speech setup now waits for a request. The count has an explicit label, and tests capture the finale and label diagnostics before checking the result. The full runtime accessibility suite has yet to run on this candidate.",90)
    link(45,773,"Open the Apple diagnostic",URL+"49346793656")
    link(292,773,"Open the Linux replay for 51f7f5e",URL+"49346801919")
    pdf.showPage()

    header(6,"The remaining release gates","06    /    DELIVERY")
    section(149,"Accessibility and privacy")
    para(175,"The suite defines 47 iOS audit checkpoints per family and four Mac audit views. Every reported issue fails. An older iPhone audit raised 16 findings involving touch size, clipping and contrast. A complete retest and manual review with VoiceOver, large text, both orientations, Reduce Motion and real devices remain open.")
    para(278,"The app stores practice data and preferences locally, including up to 60 recent vertical tap offsets. CloudKit is disabled. Pasted text and selected images stay out of the saved record. Backups and system photo availability are separate concerns. Offline operation and erasure still need device checks.")
    section(393,"Reproduce the checks")
    for j,(cmd,desc) in enumerate([
        ("python tools/local.py","Run the portable suite and replay the seeded results."),
        ("bash tools/verify.sh","Run all targets on a Mac with Xcode 27."),
        ("python tools/package.py","Require complete, matching evidence before archiving.")]):
        y=427+j*37
        label(45,y,cmd,10,"bold",TEAL)
        label(217,y,desc,10,"regular")
    para(547,"No release ZIP is certified. A filtered run, skipped method, failed audit or record for a different revision blocks packaging. The reference implementation is available as source.",size=11.5,step=16)
    section(628,"Authorship and the 2027 Challenge")
    para(652,"The owner supplied the brief and research report. Claude implemented the original prototype. OpenAI Codex revised the engine, interface, tests and tooling and prepared this review. Apple requires individual creation and substantial personal contributions. This project should not be represented as student-authored.",size=11.4,step=16)
    link(45,743,"Apple’s 2027 terms","https://developer.apple.com/swift-student-challenge/policy/")
    link(245,743,"Apple eligibility","https://developer.apple.com/swift-student-challenge/eligibility/")
    label(45,769,"Candidate   "+sha,9,"regular",GRAY)
    pdf.showPage()
    pdf.save()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--portable", type=Path, default=ROOT/"build/portable")
    parser.add_argument("--native", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    render(args.portable, args.native, args.output)
