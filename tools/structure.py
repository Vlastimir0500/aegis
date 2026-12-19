"""Static contracts only. This cannot evaluate a rendered view or an OS service."""
import json
from pathlib import Path
import re
import struct
import tempfile
import xml.etree.ElementTree as ET
import zlib
import generate_project as generator

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "AEGIS/Assets.xcassets"
APP = ROOT / "AEGIS/App"


def require(ok, detail):
    if not ok:
        raise ValueError(detail)


def png(path, expected):
    data = path.read_bytes()
    require(data[:8] == b"\x89PNG\r\n\x1a\n", path)
    offset = 8
    kinds = []
    while offset < len(data):
        size, kind = struct.unpack_from(">I4s", data, offset)
        end = offset + 8 + size
        crc, = struct.unpack_from(">I", data, end)
        require(crc == zlib.crc32(data[offset+4:end]), f"Corrupt {path}")
        if kind == b"IHDR":
            w, h = struct.unpack_from(">II", data, offset+8)
            require((w, h) == (expected, expected), f"Wrong icon dimensions in {path}")
        kinds.append(kind)
        offset = end + 4
    require(kinds[0] == b"IHDR" and b"IDAT" in kinds and kinds[-1] == b"IEND", path)


def resources():
    # Recreate the synchronized project, scheme and all generated catalog metadata out of tree.
    with tempfile.TemporaryDirectory() as folder:
        original = generator.ROOT
        try:
            generator.ROOT = Path(folder)
            generator.assets()
            generator.project()
            for f in generator.ROOT.rglob("*"):
                if f.is_file():
                    target = ROOT / f.relative_to(generator.ROOT)
                    require(target.read_text(encoding="utf8") == f.read_text(encoding="utf8"),
                            f"Project or resource drift at {target}")
        finally:
            generator.ROOT = original
    scheme = ET.parse(ROOT / "AEGIS.xcodeproj/xcshareddata/xcschemes/AEGIS.xcscheme")
    require(scheme.find(".//TestableReference[@skipped='NO']/BuildableReference[@BlueprintName='AEGISUITests']") is not None,
            "UI suite is disabled")
    # 50452885108: LLDB was attached to every launch and the first launch on a
    # fresh simulator took over three minutes. Tests start the app directly.
    action = scheme.find("TestAction")
    require(action.get("selectedDebuggerIdentifier") == "" and "PosixSpawn" in action.get("selectedLauncherIdentifier"),
            "UI tests must launch without a debugger")
    icons = ASSETS / "AppIcon.appiconset"
    manifest = json.loads((icons / "Contents.json").read_text(encoding="utf8"))
    for icon in manifest["images"]:
        pixels = int(icon["size"].split("x")[0]) * int(icon.get("scale", "1x")[0])
        png(icons / icon["filename"], pixels)
    for f in ASSETS.rglob("*.json"):
        require(json.loads(f.read_text(encoding="utf8"))["info"]["version"] == 1, f)
    print(f"Project, test scheme, {len(manifest['images'])} icon slots and four modes of {len(generator.COLORS)} colors agree.")


def sources():
    project = (ROOT / "AEGIS.xcodeproj/project.pbxproj").read_text(encoding="utf8")
    package = (ROOT / "Package.swift").read_text(encoding="utf8")
    require("developmentRegion = en;" in project and "knownRegions = (en, Base);" in project,
            "Check the English development region")
    require("ENABLE_APP_SANDBOX = YES" in project, "Missing macOS sandbox setting")
    require(not re.search(r"XCRemoteSwiftPackageReference|PBXShellScriptBuildPhase|\.package\s*\(|https?://", package + project), "Review dependency changes")
    require(not list((ROOT / "AEGIS").rglob("*.entitlements")), "Review changed app entitlements")
    files = sorted((ROOT / "AEGIS").rglob("*.swift"))
    code = "\n".join(f.read_text(encoding="utf8") for f in files)
    allowed = {"Foundation", "SwiftUI", "SwiftData", "AVFoundation", "PhotosUI", "Vision", "NaturalLanguage", "AppIntents"}
    for path in files:
        body = path.read_text(encoding="utf8")
        imports = set(re.findall(r"(?m)^\s*(?:@\w+\s+)?import\s+(\w+)", body))
        # Only Theme needs the system device idiom. Keep the rest of the
        # application and every engine source subject to the original list.
        if path == APP / "Theme.swift":
            require("#if os(iOS)\nimport UIKit" in body and "UIDevice.current.userInterfaceIdiom == .phone" in body,
                    "Missing native mobile device routing")
            imports.discard("UIKit")
            require("if MobileFamily.isPhone" in body and "iPhonePage(" in body and "iPadPage(" in body
                    and ".scrollEdgeEffectHidden(true, for: .all)" in body and ".scrollClipDisabled(false)" in body,
                    "Review mobile layout routing, clipping and scroll edges")
            # 50433152601: the contrast audit failed wherever two pale surfaces
            # met inside a text frame. The mobile app has one surface only.
            require("static let card = paper, accentSoft = paper, cautionSoft = paper, alertSoft = paper" in body
                    and "static let line = quietInk" in body and ".sharedBackgroundVisibility(.hidden)" in body,
                    "Keep one opaque mobile surface and plain bar controls")
        if path.name in ("iPhonePage.swift", "iPadPage.swift"):
            require(body.startswith("#if os(iOS)") and "ScrollView(.vertical)" in body and
                    ".scrollDismissesKeyboard(" in body and ".mobileScroll(area)" in body,
                    f"Missing mobile reading surface in {path.name}")
            # 50339844948: a clip above the window bottom cut words at an
            # invisible line. Content must run to the edge and scroll freely.
            require(not re.search(r"\.clipped\(|GeometryReader|ScrollTargetBehavior|LazyVStack", body),
                    f"Review clipping, snapping or estimated heights in {path.name}")
            # 50435923971: without a gap under the bar the scroll view grew
            # behind it and all five iPhone audits stopped at 0...874.
            require(re.search(r"\.topRule\(\)\s*(?://[^\n]*\s*)?\.padding\(\.top, (?:8|12)\)", body),
                    f"Keep the scroll view below the navigation bar in {path.name}")
        if path.name == "RehearsalView.swift":
            require(re.search(r'solidEdges\("combined"\)\s*#if os\(iOS\)\s*\.topRule\(\)\s*\.padding\(\.top, 8\)', body),
                    "Keep the combined rehearsal below the navigation bar")
        require(imports <= allowed, f"Review imported modules {imports - allowed} in {path.name}")
    require(not re.search(r"\b(?:URLSession|URLRequest|WKWebView|WebView|NSURLConnection|NWConnection|AsyncImage|openURL|CKContainer|NSUbiquitousKeyValueStore|UIPasteboard|NSPasteboard)\b|https?://", code),
            "Review network, clipboard or cloud usage")
    require(not re.search(r'(?m)^\s*(?:Text|Label|Button)\(\s*""', code), "Empty English copy")
    require(not any(x in code for x in ("\ufffd", "NSLocalizedString(\"\"", "TODO:", "FIXME:")), "Review incomplete app text")
    for catalog in APP.parent.rglob("*.xcstrings"):
        data = json.loads(catalog.read_text(encoding="utf8"))
        require(data["sourceLanguage"] == "en", catalog)
        for key, entry in data["strings"].items():
            require(key.strip() and entry.get("extractionState") != "stale", f"Review {key!r}")
    # Only hand off a separately reviewed number. Revisit any new action,
    # URL payload or delivery of checked text to another app.
    urls = re.findall(r'URL\(string: "([^"]*)"\)', code)
    require(sorted(urls) == [r"sms:\(number)", r"tel:\(number)"], "Review external action or contact payload")
    require(code.count("Link(destination:") == 1 and "channel.destination(for: reviewing)" in code,
            "Review external links and trusted recipient confirmation")
    require("Text(verbatim:" in code and "coverageNote" in code and "spokenSummary" in code,
            "Review guidance for private or partial messages")
    for name in re.findall(r'Color\("(\w+)"\)', code):
        require(name in generator.COLORS, f"Missing color {name}")
    ui = (ROOT / "AEGISUITests/AEGISUITests.swift").read_text(encoding="utf8")
    for token in ("accessibilityVoiceOverEnabled", "accessibilityReduceMotion", "accessibilityLabel",
                  "dynamicTypeSize", "targetHeight", ".isHeader", ".isSelected", "AccessibilityNotification.Announcement"):
        require(token in code, f"Missing accessibility structure {token}")
    require(ui.count("return true") == 2 and re.search(
                r"ledger\.postpone\(text, stop: location\) \{\s*self\.receipt\([^\n]+\)\s*return true", ui),
            # The other one reports that a screen capture was drawn.
            "Only a recorded debt for hidden text may defer an audit finding")
    # 50473129879: a launch on a busy host started the app, but XCTest gave up.
    require(re.search(r"func launch\([^\n]+\{\s*#if os\(iOS\)\s*waitForQuietHost\(", ui) and ui.count("app.launch()") == 1
            and ui.count("waitForQuietHost(") == 3,
            "Every mobile launch must wait for a quiet host")
    for token in ("performAccessibilityAudit", "showHidden(screen)", "AccessibilityXXXL", ".landscapeLeft", ".dark",
                  "sameMobileStop", "AuditGeometry.bounded", ".textClipped", ".dynamicType", "largest-guide",
                  "sendMoney", "deliveryMessage", "videoCall", "payBill", "unfamiliarScreen"):
        require(token in ui, f"Missing UI coverage {token}")
    require(not re.search(r"\.dynamicTypeSize\(|\.minimumScaleFactor\(", code), "Review text scaling restrictions")
    require(not re.search(r"\bXCTSkip|\.disabled\(", ui), "Review skipped UI tests")
    require("cloudKitDatabase: .none" in code and ".onDisappear { clear() }" in code, "Review data retention")
    print(f"{len(files)} app sources checked for dependencies, English copy and accessibility structure.")


if __name__ == "__main__":
    resources()
    sources()
