"""Writes AEGIS.xcodeproj and the color assets.

The project uses Xcode's folder-synchronized groups, so adding a Swift file to
AEGIS/ or AEGISUITests/ needs no project edit. Run again only to change build
settings or colors.  Usage: python tools/generate_project.py
"""
import json
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent

# name: (light, dark, light high contrast, dark high contrast)
COLORS = {
    "AccentColor": ("0B5D63", "7FD1CF", "06444A", "A6EAE8"),
    "Paper": ("F5F3EE", "12161A", "FFFFFF", "000000"),
    "Card": ("FFFFFF", "1E2429", "F2F2F2", "16191C"),
    "Ink": ("16202A", "F2F1EC", "000000", "FFFFFF"),
    "QuietInk": ("4A5560", "B9C0C6", "2B333B", "DCE1E5"),
    "Line": ("7F878E", "77828B", "4A5157", "A9B2B9"),
    "Brand0": ("2F4B7C", "A9C1EE", "1D3259", "C9DAFA"),
    "Brand1": ("7A3E1D", "F0B48C", "572A11", "FAD0B4"),
    "Brand2": ("4B5B1E", "C7D68E", "344011", "DDE9B0"),
    "Caution": ("8A4B08", "F2C46D", "6B3A04", "FFD996"),
    "Alert": ("A3241C", "FF9E92", "7E1912", "FFC2BA"),
    "AccentSoft": ("E0EFEE", "16312F", "EAF6F5", "0E2321"),
    "CautionSoft": ("FBF0DC", "33280F", "FFF6E6", "241B05"),
    "AlertSoft": ("FBE7E4", "3A1C19", "FFF0EE", "2A0F0C"),
}


def write(path, text):
    path = ROOT / path
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8", newline="\n")


def assets():
    base = "AEGIS/Assets.xcassets"
    info = {"info": {"author": "xcode", "version": 1}}
    write(f"{base}/Contents.json", json.dumps(info, indent=2))

    def entry(hexa, dark, high):
        appearances = []
        if dark:
            appearances.append({"appearance": "luminosity", "value": "dark"})
        if high:
            appearances.append({"appearance": "contrast", "value": "high"})
        rgb = {k: f"0x{hexa[i:i + 2]}" for k, i in (("red", 0), ("green", 2), ("blue", 4))}
        e = {"idiom": "universal", "color": {"color-space": "srgb", "components": {**rgb, "alpha": "1.000"}}}
        if appearances:
            e["appearances"] = appearances
        return e

    for name, (a, b, c, d) in COLORS.items():
        data = {"colors": [entry(a, 0, 0), entry(b, 1, 0), entry(c, 0, 1), entry(d, 1, 1)], **info}
        write(f"{base}/{name}.colorset/Contents.json", json.dumps(data, indent=2))
    icons = [{"idiom": "universal", "platform": "ios", "size": "1024x1024", "filename": "icon.png"}]
    for size in (16, 32, 128, 256, 512):
        for scale in (1, 2):
            icons.append({"idiom": "mac", "size": f"{size}x{size}", "scale": f"{scale}x", "filename": f"mac{size * scale}.png"})
    write(f"{base}/AppIcon.appiconset/Contents.json", json.dumps({"images": icons, **info}, indent=2))


COMMON = """
				CLANG_ENABLE_MODULES = YES;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				DEAD_CODE_STRIPPING = YES;
				GENERATE_INFOPLIST_FILE = YES;
				IPHONEOS_DEPLOYMENT_TARGET = 18.0;
				MACOSX_DEPLOYMENT_TARGET = 15.0;
				MARKETING_VERSION = 1.0;
				SUPPORTED_PLATFORMS = "iphoneos iphonesimulator macosx";
				SWIFT_VERSION = 6.0;
				TARGETED_DEVICE_FAMILY = "1,2";
"""
APP = COMMON + """				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
				ENABLE_APP_SANDBOX = YES;
				ENABLE_HARDENED_RUNTIME = YES;
				ENABLE_PREVIEWS = YES;
				INFOPLIST_KEY_CFBundleDisplayName = AEGIS;
				INFOPLIST_KEY_LSApplicationCategoryType = "public.app-category.education";
				INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;
				INFOPLIST_KEY_UILaunchScreen_Generation = YES;
				INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad = "UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";
				INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone = "UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight";
				PRODUCT_BUNDLE_IDENTIFIER = org.aegis.rehearsal;
				PRODUCT_NAME = AEGIS;
"""
UITEST = COMMON + """				PRODUCT_BUNDLE_IDENTIFIER = org.aegis.rehearsal.uitests;
				PRODUCT_NAME = AEGISUITests;
				SWIFT_OPTIMIZATION_LEVEL = "-O";
				TEST_TARGET_NAME = AEGIS;
"""


def uid(n):
    return f"AE6150000000000000{n:06d}"


def config(i, name, settings):
    return f"""		{uid(i)} /* {name} */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{{settings}			}};
			name = {name};
		}};
"""


def configs(i, debug, release):
    return f"""		{uid(i)} = {{
			isa = XCConfigurationList;
			buildConfigurations = ({uid(debug)}, {uid(release)});
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
"""


def phases(first):
    kinds = ("PBXSourcesBuildPhase", "PBXFrameworksBuildPhase", "PBXResourcesBuildPhase")
    return "".join(f"""		{uid(first + i)} = {{
			isa = {k};
			buildActionMask = 2147483647;
			files = ();
			runOnlyForDeploymentPostprocessing = 0;
		}};
""" for i, k in enumerate(kinds))


def project():
    debug = "\n				ONLY_ACTIVE_ARCH = YES;\n				SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;\n				SWIFT_OPTIMIZATION_LEVEL = \"-Onone\";\n				ENABLE_TESTABILITY = YES;\n"
    release = "\n				SWIFT_COMPILATION_MODE = wholemodule;\n"
    write("AEGIS.xcodeproj/project.pbxproj", f"""// !$*UTF8*$!
{{
	archiveVersion = 1;
	classes = {{}};
	objectVersion = 77;
	objects = {{
		{uid(1)} = {{
			isa = PBXProject;
			attributes = {{
				BuildIndependentTargetsInParallel = 1;
				LastSwiftUpdateCheck = 2700;
				LastUpgradeCheck = 2700;
				TargetAttributes = {{ {uid(21)} = {{ TestTargetID = {uid(20)}; }}; }};
			}};
			buildConfigurationList = {uid(30)};
			developmentRegion = en;
			hasScannedForEncodings = 0;
			knownRegions = (en, Base);
			mainGroup = {uid(2)};
			minimizedProjectReferenceProxies = 1;
			preferredProjectObjectVersion = 77;
			productRefGroup = {uid(3)};
			projectDirPath = "";
			projectRoot = "";
			targets = ({uid(20)}, {uid(21)});
		}};
		{uid(2)} = {{ isa = PBXGroup; children = ({uid(4)}, {uid(5)}, {uid(3)}); sourceTree = "<group>"; }};
		{uid(3)} = {{ isa = PBXGroup; children = ({uid(6)}, {uid(7)}); name = Products; sourceTree = "<group>"; }};
		{uid(4)} = {{ isa = PBXFileSystemSynchronizedRootGroup; path = AEGIS; sourceTree = "<group>"; }};
		{uid(5)} = {{ isa = PBXFileSystemSynchronizedRootGroup; path = AEGISUITests; sourceTree = "<group>"; }};
		{uid(6)} = {{ isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = AEGIS.app; sourceTree = BUILT_PRODUCTS_DIR; }};
		{uid(7)} = {{ isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = AEGISUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};
		{uid(20)} = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {uid(31)};
			buildPhases = ({uid(40)}, {uid(41)}, {uid(42)});
			buildRules = ();
			dependencies = ();
			fileSystemSynchronizedGroups = ({uid(4)});
			name = AEGIS;
			packageProductDependencies = ();
			productName = AEGIS;
			productReference = {uid(6)};
			productType = "com.apple.product-type.application";
		}};
		{uid(21)} = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {uid(32)};
			buildPhases = ({uid(43)}, {uid(44)}, {uid(45)});
			buildRules = ();
			dependencies = ({uid(50)});
			fileSystemSynchronizedGroups = ({uid(5)});
			name = AEGISUITests;
			packageProductDependencies = ();
			productName = AEGISUITests;
			productReference = {uid(7)};
			productType = "com.apple.product-type.bundle.ui-testing";
		}};
		{uid(50)} = {{ isa = PBXTargetDependency; target = {uid(20)}; targetProxy = {uid(51)}; }};
		{uid(51)} = {{
			isa = PBXContainerItemProxy;
			containerPortal = {uid(1)};
			proxyType = 1;
			remoteGlobalIDString = {uid(20)};
			remoteInfo = AEGIS;
		}};
{phases(40)}{phases(43)}{config(60, "Debug", debug)}{config(61, "Release", release)}{config(62, "Debug", APP)}{config(63, "Release", APP)}{config(64, "Debug", UITEST)}{config(65, "Release", UITEST)}{configs(30, 60, 61)}{configs(31, 62, 63)}{configs(32, 64, 65)}	}};
	rootObject = {uid(1)};
}}
""")

    def ref(target, product):
        return f"""<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{uid(target)}" BuildableName="{product}" BlueprintName="{product.split('.')[0]}" ReferencedContainer="container:AEGIS.xcodeproj"></BuildableReference>"""
    write("AEGIS.xcodeproj/xcshareddata/xcschemes/AEGIS.xcscheme", f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2700" version="1.7">
   <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{ref(20, "AEGIS.app")}</BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES" preferredScreenCaptureFormat="screenshots">
      <Testables><TestableReference skipped="NO">{ref(21, "AEGISUITests.xctest")}</TestableReference></Testables>
   </TestAction>
   <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES" allowLocationSimulation="YES">
      <BuildableProductRunnable runnableDebuggingMode="0">{ref(20, "AEGIS.app")}</BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES">
      <BuildableProductRunnable runnableDebuggingMode="0">{ref(20, "AEGIS.app")}</BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction buildConfiguration="Debug"></AnalyzeAction>
   <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"></ArchiveAction>
</Scheme>
""")


if __name__ == "__main__":
    assets()
    project()
    print("wrote project and assets")
