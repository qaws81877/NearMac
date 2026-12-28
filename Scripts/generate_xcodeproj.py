#!/usr/bin/env python3
"""Generate NearMac.xcodeproj from the checked-in layout.

XcodeGen (`xcodegen generate`) is preferred on a Mac. This script exists so the
repository can also carry a buildable project without requiring XcodeGen.
"""

from __future__ import annotations

import os
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PROJECT = ROOT / "NearMac.xcodeproj"
PBXPROJ = PROJECT / "project.pbxproj"


def uid(n: int) -> str:
    return f"{n:024X}"


# Stable IDs keep diffs readable.
IDS = {
    "project": uid(1),
    "mac_target": uid(2),
    "phone_target": uid(3),
    "mac_product": uid(4),
    "phone_product": uid(5),
    "root_group": uid(6),
    "products_group": uid(7),
    "apps_group": uid(8),
    "packages_group": uid(9),
    "mac_sync": uid(10),
    "phone_sync": uid(11),
    "mac_sources": uid(12),
    "phone_sources": uid(13),
    "mac_frameworks": uid(14),
    "phone_frameworks": uid(15),
    "mac_resources": uid(16),
    "phone_resources": uid(17),
    "mac_pkg_dep": uid(18),
    "phone_pkg_dep": uid(19),
    "mac_pkg_build": uid(20),
    "phone_pkg_build": uid(21),
    "local_pkg": uid(22),
    "project_configs": uid(23),
    "mac_configs": uid(24),
    "phone_configs": uid(25),
    "project_debug": uid(26),
    "project_release": uid(27),
    "mac_debug": uid(28),
    "mac_release": uid(29),
    "phone_debug": uid(30),
    "phone_release": uid(31),
    "docs_group": uid(32),
    "spec": uid(33),
    "architecture": uid(34),
    "readme": uid(35),
    "project_yml": uid(36),
    "mac_exceptions": uid(37),
    "phone_exceptions": uid(38),
}


def pbxproj() -> str:
    i = IDS
    return f"""// !$*UTF8*$!
{{
	archiveVersion = 1;
	classes = {{
	}};
	objectVersion = 77;
	objects = {{

/* Begin PBXFileReference section */
		{i["mac_product"]} /* NearMac.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = NearMac.app; sourceTree = BUILT_PRODUCTS_DIR; }};
		{i["phone_product"]} /* NearMac.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = NearMac.app; sourceTree = BUILT_PRODUCTS_DIR; }};
		{i["spec"]} /* SPEC.md */ = {{isa = PBXFileReference; lastKnownFileType = net.daringfireball.markdown; path = docs/SPEC.md; sourceTree = SOURCE_ROOT; }};
		{i["architecture"]} /* ARCHITECTURE.md */ = {{isa = PBXFileReference; lastKnownFileType = net.daringfireball.markdown; path = docs/ARCHITECTURE.md; sourceTree = SOURCE_ROOT; }};
		{i["readme"]} /* README.md */ = {{isa = PBXFileReference; lastKnownFileType = net.daringfireball.markdown; path = README.md; sourceTree = SOURCE_ROOT; }};
		{i["project_yml"]} /* project.yml */ = {{isa = PBXFileReference; lastKnownFileType = text.yaml; path = project.yml; sourceTree = SOURCE_ROOT; }};
/* End PBXFileReference section */

/* Begin PBXFileSystemSynchronizedRootGroup section */
		{i["mac_sync"]} /* NearMacMac */ = {{
			isa = PBXFileSystemSynchronizedRootGroup;
			exceptions = (
				{i["mac_exceptions"]} /* Exceptions for "NearMacMac" folder in "NearMacMac" target */,
			);
			path = Apps/NearMacMac;
			sourceTree = SOURCE_ROOT;
		}};
		{i["phone_sync"]} /* NearMacPhone */ = {{
			isa = PBXFileSystemSynchronizedRootGroup;
			exceptions = (
				{i["phone_exceptions"]} /* Exceptions for "NearMacPhone" folder in "NearMacPhone" target */,
			);
			path = Apps/NearMacPhone;
			sourceTree = SOURCE_ROOT;
		}};
/* End PBXFileSystemSynchronizedRootGroup section */

/* Begin PBXFileSystemSynchronizedBuildFileExceptionSet section */
		{i["mac_exceptions"]} /* Exceptions for "NearMacMac" folder in "NearMacMac" target */ = {{
			isa = PBXFileSystemSynchronizedBuildFileExceptionSet;
			membershipExceptions = (
				Info.plist,
				NearMacMac.entitlements,
			);
			target = {i["mac_target"]} /* NearMacMac */;
		}};
		{i["phone_exceptions"]} /* Exceptions for "NearMacPhone" folder in "NearMacPhone" target */ = {{
			isa = PBXFileSystemSynchronizedBuildFileExceptionSet;
			membershipExceptions = (
				Info.plist,
				NearMacPhone.entitlements,
			);
			target = {i["phone_target"]} /* NearMacPhone */;
		}};
/* End PBXFileSystemSynchronizedBuildFileExceptionSet section */

/* Begin PBXFrameworksBuildPhase section */
		{i["mac_frameworks"]} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
				{i["mac_pkg_build"]} /* NearMacCore in Frameworks */,
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{i["phone_frameworks"]} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
				{i["phone_pkg_build"]} /* NearMacCore in Frameworks */,
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
		{i["root_group"]} = {{
			isa = PBXGroup;
			children = (
				{i["apps_group"]} /* Apps */,
				{i["packages_group"]} /* Packages */,
				{i["docs_group"]} /* docs */,
				{i["readme"]} /* README.md */,
				{i["project_yml"]} /* project.yml */,
				{i["products_group"]} /* Products */,
			);
			sourceTree = "<group>";
		}};
		{i["apps_group"]} /* Apps */ = {{
			isa = PBXGroup;
			children = (
				{i["mac_sync"]} /* NearMacMac */,
				{i["phone_sync"]} /* NearMacPhone */,
			);
			path = Apps;
			sourceTree = SOURCE_ROOT;
		}};
		{i["packages_group"]} /* Packages */ = {{
			isa = PBXGroup;
			children = (
			);
			name = Packages;
			path = Packages;
			sourceTree = SOURCE_ROOT;
		}};
		{i["docs_group"]} /* docs */ = {{
			isa = PBXGroup;
			children = (
				{i["spec"]} /* SPEC.md */,
				{i["architecture"]} /* ARCHITECTURE.md */,
			);
			name = docs;
			sourceTree = "<group>";
		}};
		{i["products_group"]} /* Products */ = {{
			isa = PBXGroup;
			children = (
				{i["mac_product"]} /* NearMac.app */,
				{i["phone_product"]} /* NearMac.app */,
			);
			name = Products;
			sourceTree = "<group>";
		}};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		{i["mac_target"]} /* NearMacMac */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {i["mac_configs"]} /* Build configuration list for PBXNativeTarget "NearMacMac" */;
			buildPhases = (
				{i["mac_sources"]} /* Sources */,
				{i["mac_frameworks"]} /* Frameworks */,
				{i["mac_resources"]} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
			);
			fileSystemSynchronizedGroups = (
				{i["mac_sync"]} /* NearMacMac */,
			);
			name = NearMacMac;
			packageProductDependencies = (
				{i["mac_pkg_dep"]} /* NearMacCore */,
			);
			productName = NearMac;
			productReference = {i["mac_product"]} /* NearMac.app */;
			productType = "com.apple.product-type.application";
		}};
		{i["phone_target"]} /* NearMacPhone */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {i["phone_configs"]} /* Build configuration list for PBXNativeTarget "NearMacPhone" */;
			buildPhases = (
				{i["phone_sources"]} /* Sources */,
				{i["phone_frameworks"]} /* Frameworks */,
				{i["phone_resources"]} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
			);
			fileSystemSynchronizedGroups = (
				{i["phone_sync"]} /* NearMacPhone */,
			);
			name = NearMacPhone;
			packageProductDependencies = (
				{i["phone_pkg_dep"]} /* NearMacCore */,
			);
			productName = NearMac;
			productReference = {i["phone_product"]} /* NearMac.app */;
			productType = "com.apple.product-type.application";
		}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
		{i["project"]} /* Project object */ = {{
			isa = PBXProject;
			attributes = {{
				BuildIndependentTargetsInParallel = 1;
				LastSwiftUpdateCheck = 1600;
				LastUpgradeCheck = 1600;
				TargetAttributes = {{
					{i["mac_target"]} = {{
						CreatedOnToolsVersion = 16.0;
					}};
					{i["phone_target"]} = {{
						CreatedOnToolsVersion = 16.0;
					}};
				}};
			}};
			buildConfigurationList = {i["project_configs"]} /* Build configuration list for PBXProject "NearMac" */;
			developmentRegion = ko;
			hasScannedForEncodings = 0;
			knownRegions = (
				ko,
				en,
				Base,
			);
			mainGroup = {i["root_group"]};
			packageReferences = (
				{i["local_pkg"]} /* XCLocalSwiftPackageReference "Packages/NearMacCore" */,
			);
			productRefGroup = {i["products_group"]} /* Products */;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				{i["mac_target"]} /* NearMacMac */,
				{i["phone_target"]} /* NearMacPhone */,
			);
		}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
		{i["mac_resources"]} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{i["phone_resources"]} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
		{i["mac_sources"]} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{i["phone_sources"]} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXSourcesBuildPhase section */

/* Begin XCBuildConfiguration section */
		{i["project_debug"]} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ENABLE_MODULES = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = dwarf;
				ENABLE_TESTABILITY = YES;
				GCC_DYNAMIC_NO_PIC = NO;
				MACOSX_DEPLOYMENT_TARGET = 14.0;
				IPHONEOS_DEPLOYMENT_TARGET = 17.0;
				ONLY_ACTIVE_ARCH = YES;
				SDKROOT = auto;
				SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;
				SWIFT_OPTIMIZATION_LEVEL = "-Onone";
				SWIFT_VERSION = 6.0;
			}};
			name = Debug;
		}};
		{i["project_release"]} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ENABLE_MODULES = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
				MACOSX_DEPLOYMENT_TARGET = 14.0;
				IPHONEOS_DEPLOYMENT_TARGET = 17.0;
				SDKROOT = auto;
				SWIFT_COMPILATION_MODE = wholemodule;
				SWIFT_VERSION = 6.0;
			}};
			name = Release;
		}};
		{i["mac_debug"]} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				CODE_SIGN_ENTITLEMENTS = Apps/NearMacMac/NearMacMac.entitlements;
				CODE_SIGN_IDENTITY = "-";
				CODE_SIGN_STYLE = Automatic;
				COMBINE_HIDPI_IMAGES = YES;
				ENABLE_APP_SANDBOX = NO;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = Apps/NearMacMac/Info.plist;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/../Frameworks",
				);
				MACOSX_DEPLOYMENT_TARGET = 14.0;
				PRODUCT_BUNDLE_IDENTIFIER = app.nearmac.mac;
				PRODUCT_NAME = NearMac;
				SDKROOT = macosx;
				SWIFT_STRICT_CONCURRENCY = complete;
				SWIFT_VERSION = 6.0;
			}};
			name = Debug;
		}};
		{i["mac_release"]} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				CODE_SIGN_ENTITLEMENTS = Apps/NearMacMac/NearMacMac.entitlements;
				CODE_SIGN_IDENTITY = "-";
				CODE_SIGN_STYLE = Automatic;
				COMBINE_HIDPI_IMAGES = YES;
				ENABLE_APP_SANDBOX = NO;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = Apps/NearMacMac/Info.plist;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/../Frameworks",
				);
				MACOSX_DEPLOYMENT_TARGET = 14.0;
				PRODUCT_BUNDLE_IDENTIFIER = app.nearmac.mac;
				PRODUCT_NAME = NearMac;
				SDKROOT = macosx;
				SWIFT_STRICT_CONCURRENCY = complete;
				SWIFT_VERSION = 6.0;
			}};
			name = Release;
		}};
		{i["phone_debug"]} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				CODE_SIGN_IDENTITY = "-";
				CODE_SIGN_STYLE = Automatic;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = Apps/NearMacPhone/Info.plist;
				IPHONEOS_DEPLOYMENT_TARGET = 17.0;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
				);
				PRODUCT_BUNDLE_IDENTIFIER = app.nearmac.phone;
				PRODUCT_NAME = NearMac;
				SDKROOT = iphoneos;
				SWIFT_STRICT_CONCURRENCY = complete;
				SWIFT_VERSION = 6.0;
				TARGETED_DEVICE_FAMILY = 1;
			}};
			name = Debug;
		}};
		{i["phone_release"]} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				CODE_SIGN_IDENTITY = "-";
				CODE_SIGN_STYLE = Automatic;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = Apps/NearMacPhone/Info.plist;
				IPHONEOS_DEPLOYMENT_TARGET = 17.0;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
				);
				PRODUCT_BUNDLE_IDENTIFIER = app.nearmac.phone;
				PRODUCT_NAME = NearMac;
				SDKROOT = iphoneos;
				SWIFT_STRICT_CONCURRENCY = complete;
				SWIFT_VERSION = 6.0;
				TARGETED_DEVICE_FAMILY = 1;
			}};
			name = Release;
		}};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
		{i["project_configs"]} /* Build configuration list for PBXProject "NearMac" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{i["project_debug"]} /* Debug */,
				{i["project_release"]} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{i["mac_configs"]} /* Build configuration list for PBXNativeTarget "NearMacMac" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{i["mac_debug"]} /* Debug */,
				{i["mac_release"]} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{i["phone_configs"]} /* Build configuration list for PBXNativeTarget "NearMacPhone" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{i["phone_debug"]} /* Debug */,
				{i["phone_release"]} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
/* End XCConfigurationList section */

/* Begin XCLocalSwiftPackageReference section */
		{i["local_pkg"]} /* XCLocalSwiftPackageReference "Packages/NearMacCore" */ = {{
			isa = XCLocalSwiftPackageReference;
			relativePath = Packages/NearMacCore;
		}};
/* End XCLocalSwiftPackageReference section */

/* Begin XCSwiftPackageProductDependency section */
		{i["mac_pkg_dep"]} /* NearMacCore */ = {{
			isa = XCSwiftPackageProductDependency;
			package = {i["local_pkg"]} /* XCLocalSwiftPackageReference "Packages/NearMacCore" */;
			productName = NearMacCore;
		}};
		{i["phone_pkg_dep"]} /* NearMacCore */ = {{
			isa = XCSwiftPackageProductDependency;
			package = {i["local_pkg"]} /* XCLocalSwiftPackageReference "Packages/NearMacCore" */;
			productName = NearMacCore;
		}};
/* End XCSwiftPackageProductDependency section */

/* Begin PBXBuildFile section */
		{i["mac_pkg_build"]} /* NearMacCore in Frameworks */ = {{isa = PBXBuildFile; productRef = {i["mac_pkg_dep"]} /* NearMacCore */; }};
		{i["phone_pkg_build"]} /* NearMacCore in Frameworks */ = {{isa = PBXBuildFile; productRef = {i["phone_pkg_dep"]} /* NearMacCore */; }};
/* End PBXBuildFile section */
	}};
	rootObject = {i["project"]} /* Project object */;
}}
"""


def main() -> None:
    PROJECT.mkdir(parents=True, exist_ok=True)
    PBXPROJ.write_text(pbxproj(), encoding="utf-8")
    workspace = PROJECT / "project.xcworkspace"
    workspace.mkdir(exist_ok=True)
    (workspace / "contents.xcworkspacedata").write_text(
        """<?xml version="1.0" encoding="UTF-8"?>
<Workspace
   version = "1.0">
   <FileRef
      location = "self:">
   </FileRef>
</Workspace>
""",
        encoding="utf-8",
    )
    schemes = PROJECT / "xcshareddata" / "xcschemes"
    schemes.mkdir(parents=True, exist_ok=True)
    for name, target_id, product in (
        ("NearMacMac", IDS["mac_target"], "NearMac.app"),
        ("NearMacPhone", IDS["phone_target"], "NearMac.app"),
    ):
        (schemes / f"{name}.xcscheme").write_text(
            f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1600"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{target_id}"
               BuildableName = "{product}"
               BlueprintName = "{name}"
               ReferencedContainer = "container:NearMac.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES"
      shouldAutocreateTestPlan = "YES">
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{target_id}"
            BuildableName = "{product}"
            BlueprintName = "{name}"
            ReferencedContainer = "container:NearMac.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{target_id}"
            BuildableName = "{product}"
            BlueprintName = "{name}"
            ReferencedContainer = "container:NearMac.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
""",
            encoding="utf-8",
        )
    print(f"Wrote {PBXPROJ}")


if __name__ == "__main__":
    main()
