"""Extract cue rules and organizations from the Swift sources into JS for the browser preview."""
import json, re, sys
from pathlib import Path
root = Path(__file__).resolve().parents[2]
scam = (root / "AEGIS/Core/ScamAwareness.swift").read_text(encoding="utf8")
rules = [(k, p) for k, p in re.findall(r'\.init\(kind: \.(\w+), pattern: #"(.*?)"#\)', scam)]
titles = dict(re.findall(r'case \.(\w+): "([^"]+)"\n(?=\s+case|\s+\})', scam.split("public var explanation")[0]))
expl = dict(re.findall(r'case \.(\w+): "([^"]+)"', scam.split("public var explanation")[1].split("public struct Cue")[0]))
order = re.search(r"case (urgency[^\n]+)", scam).group(1).replace(" ", "").split(",")
link_rx = re.search(r'link = try! NSRegularExpression\(\s*pattern: #"(.*?)"#', scam, re.S).group(1)
li = (root / "AEGIS/Core/LinkInspector.swift").read_text(encoding="utf8")
orgs = [dict(name=n, tokens=json.loads("[" + t + "]"), domains=json.loads("[" + d + "]"))
        for n, t, d in re.findall(r'\.init\(name: "([^"]+)", tokens: \[([^\]]*)\], domains: \[([^\]]*)\]\)', li)]
def strset(name):
    return json.loads("[" + re.search(name + r': Set<String> = \[(.*?)\]', li, re.S).group(1).strip().rstrip(",") + "]")
signs = dict(re.findall(r'case \.(\w+): "([^"]+)"', li.split("public var explanation")[0]))
sexpl = dict(re.findall(r'case \.(\w+): "([^"]+)"', li.split("public var explanation")[1].split("public var weight")[0]))
mc = (root / "AEGIS/Core/MessageCheck.swift").read_text(encoding="utf8")
ctitle = dict(re.findall(r'case \.(\w+): "([^"]+)"', mc.split("public var advice")[0]))
cadv = dict(re.findall(r'case \.(\w+):\s*\n\s*"([^"]+)"', mc.split("public var advice")[1]))
data = dict(rules=rules, titles=titles, explanations=expl, order=order, linkCue=link_rx, orgs=orgs,
            shorteners=strset("shorteners"), twoPart=strset("twoPartEndings"), common=strset("commonEndings"),
            notAddresses=strset("notAddresses"), signs=signs, signExplanations=sexpl, concernTitles=ctitle, concernAdvice=cadv)
assert len(rules) > 20 and len(orgs) > 30 and len(titles) == len(order) and len(cadv) == 4, (len(rules), len(orgs), len(titles), len(cadv))
# Decode the shared recovery steps from Swift without adding a second set of instructions.
recovery = (root / "AEGIS/Core/Recovery.swift").read_text(encoding="utf8")
head, body = recovery.split("public var steps:")
step = r'RecoveryStep\("([^"]+)", "([^"]+)"[^)]*\)'
shared = {key: (title, detail) for key, title, detail in re.findall(r"let (\w+) = " + step, body)}
first = dict(re.findall(r'case \.(\w+): "([^"]+)"', head)[:8])
steps = {}
for key, section in re.findall(r'case \.(\w+):\s*return \[(.*?)\]', body, re.S):
    steps[first[key]] = [shared[ref] if ref else (a, b)
                         for a, b, ref in re.findall(step + r'|\b(bank|password|trusted|report)\b', section)]
assert len(steps) == 8 and sum(map(len, steps.values())) == 37
assert all(3 <= len(row) <= 6 and row[-1] == shared["trusted"] for row in steps.values())
data["recovery"] = steps
output = Path(__file__).with_name("rules.js")
generated = ("globalThis.AEGIS_RULES = " + json.dumps(data, ensure_ascii=False) + ";\n").encode("utf8")
if "--check" in sys.argv:
    if output.read_text(encoding="utf8") != generated.decode("utf8"):
        sys.exit("Regenerate preview rules with python tools/preview/generate.py")
else:
    output.write_bytes(generated)
