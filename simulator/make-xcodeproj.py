#!/usr/bin/env python3
"""Writes PwEeveeSim.xcodeproj from the lists below. Run from this folder:

    python3 make-xcodeproj.py

Add a tweak source to TWEAK_SOURCES (or an app source to APP_SOURCES) and run it again: the project is
regenerated rather than edited by hand, so the file references, build files and groups cannot drift apart.
"""
import hashlib
import json
import os
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent
PROJECT = ROOT / "PwEeveeSim.xcodeproj"

APP_PATH = "PwEeveeSim"
APP_SOURCES = ["main.m", "AppDelegate.m", "SourcesDemo.m", "stubs.m", "SettingsStubs.m"]

# The tweak's own sources this harness compiles. All of these are plain Objective-C without Logos, so Xcode
# builds them as they ship; add a page's files here (and a row in AppDelegate.m) to bring that page in.
TWEAK_SOURCES = [
    "Core/SGLog.m", "Core/SGPrefs.m", "Core/SGViewTree.m", "Core/SGFlagForce.m", "Core/SGUIMode.m",
    "Core/SGBuildStamp.m", "Core/SGPalette.m", "Redesigned/Kit/SGRTokens.m",
    "Settings/SGPage.m", "Settings/SGPageStyle.m", "Settings/SGSourcesPage.m",
    "App/ModSettings.m", "Settings/SGModPage.m", "Settings/SGMarquee.m",
    "Settings/SGOrderPage.m", "Shared/Navigation/Wrapped.m", "Shared/Compatibility/Mods.m",
    "Shared/AudioEffects/AudioEffectsSettings.m", "Shared/AudioEffects/AudioEffectsPage.m",
    "Shared/AudioEffects/SGDSPCurveView.m", "Shared/AudioEffects/AudioEffectsLibraryPage.m",
    "Shared/AudioEffects/SGDSPFilters.m",
]

FRAMEWORKS = ["UIKit", "QuartzCore", "CoreGraphics", "UniformTypeIdentifiers", "Accelerate", "Foundation"]


def oid(text):
    return hashlib.md5(text.encode()).hexdigest()[:24].upper()


def ref(name):
    return oid("ref-" + name)


def build(name):
    return oid("build-" + name)


missing = [p for p in TWEAK_SOURCES if not (ROOT.parent / "tweak" / "Sources" / p).exists()]
if missing:
    sys.exit("missing tweak source(s): " + ", ".join(missing))

update = ROOT.parent / "update.json"
version = os.environ.get("VERSION", "").strip()
if not version:
    version = "0.0.0"
    if update.exists():
        try:
            feed = json.loads(update.read_text(encoding="utf-8"))
            version = feed.get("version") or feed["alpha"]
        except (ValueError, KeyError):
            pass

# The tweak is built with -DSG_VERSION="...", and Xcode strips the quotes out of a preprocessor definition, so the
# version reaches the sources through a prefix header instead: same macro, still a string literal.
(ROOT / "PwEeveeSim" / "SGVersion.h").write_text(
    "// Written by make-xcodeproj.py: the tweak's own -DSG_VERSION and -DSG_CODENAME, kept string literals.\n"
    "#define SG_VERSION \"%s\"\n"
    "#define SG_CODENAME \"Patchs_and_Fixs\"\n" % version)

refs, builds, sources, app_children, tweak_children = [], [], [], [], []
for name in APP_SOURCES:
    # The group already carries the folder, so the reference names the file alone.
    refs.append("\t\t%s /* %s */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.c.objc; path = %s; sourceTree = \"<group>\"; };"
                % (ref(name), name, name))
    builds.append("\t\t%s /* %s in Sources */ = {isa = PBXBuildFile; fileRef = %s /* %s */; };"
                  % (build(name), name, ref(name), name))
    sources.append("\t\t\t\t%s /* %s in Sources */," % (build(name), name))
    app_children.append("\t\t\t\t%s /* %s */," % (ref(name), name))

for path in TWEAK_SOURCES:
    key = "tweak-" + path
    refs.append("\t\t%s /* %s */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.c.objc; path = ../tweak/Sources/%s; sourceTree = \"<group>\"; };"
                % (ref(key), path, path))
    builds.append("\t\t%s /* %s in Sources */ = {isa = PBXBuildFile; fileRef = %s /* %s */; };"
                  % (build(key), path, ref(key), path))
    sources.append("\t\t\t\t%s /* %s in Sources */," % (build(key), path))
    tweak_children.append("\t\t\t\t%s /* %s */," % (ref(key), path))

framework_builds, framework_refs, framework_children = [], [], []
for name in FRAMEWORKS:
    key = "fw-" + name
    refs.append("\t\t%s /* %s.framework */ = {isa = PBXFileReference; lastKnownFileType = wrapper.framework; name = %s.framework; path = System/Library/Frameworks/%s.framework; sourceTree = SDKROOT; };"
                % (ref(key), name, name, name))
    framework_builds.append("\t\t%s /* %s.framework in Frameworks */ = {isa = PBXBuildFile; fileRef = %s /* %s.framework */; };"
                            % (build(key), name, ref(key), name))
    framework_children.append("\t\t\t\t%s /* %s.framework */," % (ref(key), name))

ids = {k: oid(k) for k in ["product", "target", "project", "group-main", "group-app", "group-tweak", "group-fw",
                           "group-products", "phase-sources", "phase-frameworks", "phase-resources",
                           "cl-project", "cl-target", "cfg-project-debug", "cfg-project-release",
                           "cfg-target-debug", "cfg-target-release"]}

framework_phase_files = "\n".join("\t\t\t\t%s /* %s.framework in Frameworks */," % (build("fw-" + n), n) for n in FRAMEWORKS)

common = dict(
    archive="1", object_version="56",
    refs="\n".join(refs), builds="\n".join(builds), sources="\n".join(sources),
    framework_builds="\n".join(framework_builds), framework_phase_files=framework_phase_files,
    app_children="\n".join(app_children), tweak_children="\n".join(tweak_children),
    framework_children="\n".join(framework_children),
    version=version,
    product_ref=ref("product"), product_build=build("product"),
)
common.update(ids)

TEMPLATE = """// !$*UTF8*$!
{
	archiveVersion = $archive;
	classes = {
	};
	objectVersion = $object_version;
	objects = {

/* Begin PBXBuildFile section */
$builds
$framework_builds
/* End PBXBuildFile section */

/* Begin PBXFileReference section */
$refs
		$product_ref /* PwEeveeSim.app */ = {isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = PwEeveeSim.app; sourceTree = BUILT_PRODUCTS_DIR; };
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
		$phase-frameworks /* Frameworks */ = {
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
$framework_phase_files
			);
			runOnlyForDeploymentPostprocessing = 0;
		};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
		$group-main = {
			isa = PBXGroup;
			children = (
				$group-app /* PwEeveeSim */,
				$group-tweak /* Tweak sources */,
				$group-fw /* Frameworks */,
				$group-products /* Products */,
			);
			sourceTree = "<group>";
		};
		$group-app /* PwEeveeSim */ = {
			isa = PBXGroup;
			children = (
$app_children
			);
			path = PwEeveeSim;
			sourceTree = "<group>";
		};
		$group-tweak /* Tweak sources */ = {
			isa = PBXGroup;
			children = (
$tweak_children
			);
			name = "Tweak sources";
			sourceTree = "<group>";
		};
		$group-fw /* Frameworks */ = {
			isa = PBXGroup;
			children = (
$framework_children
			);
			name = Frameworks;
			sourceTree = "<group>";
		};
		$group-products /* Products */ = {
			isa = PBXGroup;
			children = (
				$product_ref /* PwEeveeSim.app */,
			);
			name = Products;
			sourceTree = "<group>";
		};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		$target /* PwEeveeSim */ = {
			isa = PBXNativeTarget;
			buildConfigurationList = $cl-target /* Build configuration list for PBXNativeTarget "PwEeveeSim" */;
			buildPhases = (
				$phase-sources /* Sources */,
				$phase-frameworks /* Frameworks */,
				$phase-resources /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
			);
			name = PwEeveeSim;
			productName = PwEeveeSim;
			productReference = $product_ref /* PwEeveeSim.app */;
			productType = "com.apple.product-type.application";
		};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
		$project /* Project object */ = {
			isa = PBXProject;
			attributes = {
				BuildIndependentTargetsInParallel = 1;
				LastUpgradeCheck = 1600;
				TargetAttributes = {
					$target = {
						CreatedOnToolsVersion = 16.0;
					};
				};
			};
			buildConfigurationList = $cl-project /* Build configuration list for PBXProject "PwEeveeSim" */;
			compatibilityVersion = "Xcode 14.0";
			developmentRegion = en;
			hasScannedForEncodings = 0;
			knownRegions = (
				en,
				Base,
			);
			mainGroup = $group-main;
			productRefGroup = $group-products /* Products */;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				$target /* PwEeveeSim */,
			);
		};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
		$phase-resources /* Resources */ = {
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
		$phase-sources /* Sources */ = {
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
$sources
			);
			runOnlyForDeploymentPostprocessing = 0;
		};
/* End PBXSourcesBuildPhase section */

/* Begin XCBuildConfiguration section */
		$cfg-project-debug /* Debug */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ANALYZER_NONNULL = YES;
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				CLANG_WARN_DEPRECATED_OBJC_IMPLEMENTATIONS = YES;
				CLANG_WARN_OBJC_IMPLICIT_RETAIN_SELF = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = dwarf;
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				ENABLE_TESTABILITY = YES;
				GCC_C_LANGUAGE_STANDARD = gnu17;
				GCC_NO_COMMON_BLOCKS = YES;
				GCC_OPTIMIZATION_LEVEL = 0;
				GCC_PREPROCESSOR_DEFINITIONS = (
					"DEBUG=1",
					"$(inherited)",
				);
				IPHONEOS_DEPLOYMENT_TARGET = 16.0;
				ONLY_ACTIVE_ARCH = YES;
				SDKROOT = iphoneos;
			};
			name = Debug;
		};
		$cfg-project-release /* Release */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
				ENABLE_NS_ASSERTIONS = NO;
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				GCC_C_LANGUAGE_STANDARD = gnu17;
				GCC_NO_COMMON_BLOCKS = YES;
				IPHONEOS_DEPLOYMENT_TARGET = 16.0;
				SDKROOT = iphoneos;
				VALIDATE_PRODUCT = YES;
			};
			name = Release;
		};
		$cfg-target-debug /* Debug */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				CODE_SIGNING_ALLOWED = NO;
				CODE_SIGNING_REQUIRED = NO;
				CURRENT_PROJECT_VERSION = 1;
				GCC_PREPROCESSOR_DEFINITIONS = (
					"$(inherited)",
				);
				GCC_PREFIX_HEADER = "$(SRCROOT)/PwEeveeSim/SGVersion.h";
				HEADER_SEARCH_PATHS = (
					"$(SRCROOT)/../tweak/Sources",
					"$(SRCROOT)/../tweak/Sources/Shared/AudioEffects",
					"$(inherited)",
				);
				INFOPLIST_FILE = PwEeveeSim/Info.plist;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
				);
				MARKETING_VERSION = 1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.pweevee.simulator;
				PRODUCT_NAME = "$(TARGET_NAME)";
				TARGETED_DEVICE_FAMILY = "1,2";
			};
			name = Debug;
		};
		$cfg-target-release /* Release */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
				CODE_SIGNING_ALLOWED = NO;
				CODE_SIGNING_REQUIRED = NO;
				CURRENT_PROJECT_VERSION = 1;
				GCC_PREPROCESSOR_DEFINITIONS = (
					"$(inherited)",
				);
				GCC_PREFIX_HEADER = "$(SRCROOT)/PwEeveeSim/SGVersion.h";
				HEADER_SEARCH_PATHS = (
					"$(SRCROOT)/../tweak/Sources",
					"$(SRCROOT)/../tweak/Sources/Shared/AudioEffects",
					"$(inherited)",
				);
				INFOPLIST_FILE = PwEeveeSim/Info.plist;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
				);
				MARKETING_VERSION = 1.0;
				PRODUCT_BUNDLE_IDENTIFIER = com.pweevee.simulator;
				PRODUCT_NAME = "$(TARGET_NAME)";
				TARGETED_DEVICE_FAMILY = "1,2";
			};
			name = Release;
		};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
		$cl-project /* Build configuration list for PBXProject "PwEeveeSim" */ = {
			isa = XCConfigurationList;
			buildConfigurations = (
				$cfg-project-debug /* Debug */,
				$cfg-project-release /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		};
		$cl-target /* Build configuration list for PBXNativeTarget "PwEeveeSim" */ = {
			isa = XCConfigurationList;
			buildConfigurations = (
				$cfg-target-debug /* Debug */,
				$cfg-target-release /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		};
/* End XCConfigurationList section */
	};
	rootObject = $project /* Project object */;
}
"""

class Substitute(dict):
    def __missing__(self, key):
        raise KeyError("unknown placeholder: " + key)

# Template names may not contain a dash, and these ids do: `$group-main` would be read as `$group`. Both the
# names and their uses get an underscore instead.
template = TEMPLATE
names = {}
for key, value in common.items():
    names[key.replace("-", "_")] = value
for prefix in ("group-", "phase-", "cl-", "cfg-"):
    template = template.replace("$" + prefix, "$" + prefix.replace("-", "_"))
# `$cfg-project-debug` has a second dash, which would end the name at `cfg_project`.
template = template.replace("$cfg_project-", "$cfg_project_").replace("$cfg_target-", "$cfg_target_")
common = names

import string
# The first line of a pbxproj is the literal marker `// !$*UTF8*$!`, which the template language reads as a
# placeholder, so it is swapped out for a token that cannot be one and put back afterwards.
MARKER = "// !$*UTF8*$!"
template = template.replace(MARKER, "@@PBX_MARKER@@")
# Xcode's own variables (`$(SRCROOT)`, `$(TARGET_NAME)`) look like placeholders to the template language.
template = template.replace("$(", "@@DOLLAR@(")
written = string.Template(template).substitute(Substitute(common)).replace("@@PBX_MARKER@@", MARKER).replace("@@DOLLAR@(", "$(")
(PROJECT / "project.pbxproj").write_text(written)
print("wrote %s (%d app + %d tweak sources)" % (PROJECT / "project.pbxproj", len(APP_SOURCES), len(TWEAK_SOURCES)))
