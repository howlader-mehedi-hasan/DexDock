#!/usr/bin/env python3
import os
import uuid

def gen_id():
    return uuid.uuid4().hex[:24].upper()

def create_pbxproj():
    proj_dir = "DexDock.xcodeproj"
    os.makedirs(proj_dir, exist_ok=True)
    pbx_path = os.path.join(proj_dir, "project.pbxproj")

    # IDs
    proj_id = gen_id()
    main_group_id = gen_id()
    sources_group_id = gen_id()
    products_group_id = gen_id()
    target_id = gen_id()
    config_list_proj = gen_id()
    config_list_target = gen_id()
    config_proj_debug = gen_id()
    config_proj_release = gen_id()
    config_target_debug = gen_id()
    config_target_release = gen_id()
    sources_build_phase = gen_id()
    frameworks_build_phase = gen_id()
    resources_build_phase = gen_id()
    product_file_ref = gen_id()

    # Source files
    files = [
        ("DexDockApp.swift", "Sources/DexDock/DexDockApp.swift", "sourcecode.swift"),
        ("DexDockConsoleView.swift", "Sources/DexDock/DexDockConsoleView.swift", "sourcecode.swift"),
        ("DexDockServer.swift", "Sources/DexDock/DexDockServer.swift", "sourcecode.swift"),
        ("ScreenCaptureBroadcaster.swift", "Sources/DexDock/ScreenCaptureBroadcaster.swift", "sourcecode.swift"),
        ("VideoToolboxEncoder.swift", "Sources/DexDock/VideoToolboxEncoder.swift", "sourcecode.swift"),
        ("TCPInputServer.swift", "Sources/DexDock/TCPInputServer.swift", "sourcecode.swift"),
        ("InputInjector.swift", "Sources/DexDock/InputInjector.swift", "sourcecode.swift"),
        ("UDPVideoBroadcaster.cpp", "Sources/CUDPBroadcaster/UDPVideoBroadcaster.cpp", "sourcecode.cpp.cpp"),
        ("UDPVideoBroadcaster.hpp", "Sources/CUDPBroadcaster/UDPVideoBroadcaster.hpp", "sourcecode.c.h"),
        ("UDPBroadcasterBridge.h", "Sources/CUDPBroadcaster/include/UDPBroadcasterBridge.h", "sourcecode.c.h"),
        ("DexDock-Bridging-Header.h", "DexDock-Bridging-Header.h", "sourcecode.c.h"),
        ("Info.plist", "Info.plist", "text.plist.xml"),
        ("DexDock.entitlements", "DexDock.entitlements", "text.plist.entitlements")
    ]

    file_entries = []
    build_entries = []
    main_children = []

    for name, path, ftype in files:
        f_id = gen_id()
        main_children.append(f_id)
        file_entries.append(f'\t\t{f_id} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = {ftype}; path = "{path}"; sourceTree = "<group>"; }};')

        # Only compile .swift and .cpp
        if ftype in ("sourcecode.swift", "sourcecode.cpp.cpp"):
            b_id = gen_id()
            build_entries.append(f'\t\t{b_id} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {f_id} /* {name} */; }};')

    pbx = f"""// !$*UTF8*$!
{{
	archiveVersion = 1;
	classes = {{
	}};
	objectVersion = 56;
	objects = {{

/* Begin PBXBuildFile section */
{chr(10).join(build_entries)}
/* End PBXBuildFile section */

/* Begin PBXFileReference section */
		{product_file_ref} /* DexDock.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = DexDock.app; sourceTree = BUILT_PRODUCTS_DIR; }};
{chr(10).join(file_entries)}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
		{frameworks_build_phase} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
		{main_group_id} = {{
			isa = PBXGroup;
			children = (
				{f"{chr(10)}				".join([f"{cid} /* file */," for cid in main_children])}
				{products_group_id} /* Products */,
			);
			sourceTree = "<group>";
		}};
		{products_group_id} /* Products */ = {{
			isa = PBXGroup;
			children = (
				{product_file_ref} /* DexDock.app */,
			);
			name = Products;
			sourceTree = "<group>";
		}};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		{target_id} /* DexDock */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {config_list_target} /* Build configuration list for PBXNativeTarget "DexDock" */;
			buildPhases = (
				{sources_build_phase} /* Sources */,
				{frameworks_build_phase} /* Frameworks */,
				{resources_build_phase} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
			);
			name = DexDock;
			productName = DexDock;
			productReference = {product_file_ref} /* DexDock.app */;
			productType = "com.apple.product-type.application";
		}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
		{proj_id} /* Project object */ = {{
			isa = PBXProject;
			attributes = {{
				BuildIndependentTargetsInParallel = 1;
				LastSwiftUpdateCheck = 1500;
				LastUpgradeCheck = 1500;
				TargetAttributes = {{
					{target_id} = {{
						CreatedOnToolsVersion = 15.0;
					}};
				}};
			}};
			buildConfigurationList = {config_list_proj} /* Build configuration list for PBXProject "DexDock" */;
			compatibilityVersion = "Xcode 14.0";
			developmentRegion = en;
			hasScannedForEncodings = 0;
			knownRegions = (
				en,
				Base,
			);
			mainGroup = {main_group_id};
			productRefGroup = {products_group_id} /* Products */;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				{target_id} /* DexDock */,
			);
		}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
		{resources_build_phase} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
		{sources_build_phase} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
				{f"{chr(10)}				".join([b.split()[0] + " /* in Sources */," for b in build_entries])}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXSourcesBuildPhase section */

/* Begin XCBuildConfiguration section */
		{config_proj_debug} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_CXX_LANGUAGE_STANDARD = "c++17";
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				ENABLE_PREVIEWS = YES;
				MACOSX_DEPLOYMENT_TARGET = 14.0;
				SDKROOT = macosx;
				SWIFT_VERSION = 5.0;
			}};
			name = Debug;
		}};
		{config_proj_release} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_CXX_LANGUAGE_STANDARD = "c++17";
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				ENABLE_PREVIEWS = YES;
				MACOSX_DEPLOYMENT_TARGET = 14.0;
				SDKROOT = macosx;
				SWIFT_VERSION = 5.0;
			}};
			name = Release;
		}};
		{config_target_debug} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				CODE_SIGN_ENTITLEMENTS = DexDock.entitlements;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				ENABLE_HARDENED_RUNTIME = YES;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = Info.plist;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/../Frameworks",
				);
				MARKETING_VERSION = 1.0;
				OTHER_LDFLAGS = (
					"-framework", "ScreenCaptureKit",
					"-framework", "VideoToolbox",
					"-framework", "CoreGraphics",
					"-framework", "Network",
					"-framework", "CoreMedia",
					"-framework", "CoreVideo",
					"-framework", "AppKit",
					"-framework", "SwiftUI"
				);
				PRODUCT_BUNDLE_IDENTIFIER = com.dexdock.DexDock;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_OBJC_BRIDGING_HEADER = "DexDock-Bridging-Header.h";
				SWIFT_VERSION = 5.0;
			}};
			name = Debug;
		}};
		{config_target_release} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				CODE_SIGN_ENTITLEMENTS = DexDock.entitlements;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				ENABLE_HARDENED_RUNTIME = YES;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = Info.plist;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/../Frameworks",
				);
				MARKETING_VERSION = 1.0;
				OTHER_LDFLAGS = (
					"-framework", "ScreenCaptureKit",
					"-framework", "VideoToolbox",
					"-framework", "CoreGraphics",
					"-framework", "Network",
					"-framework", "CoreMedia",
					"-framework", "CoreVideo",
					"-framework", "AppKit",
					"-framework", "SwiftUI"
				);
				PRODUCT_BUNDLE_IDENTIFIER = com.dexdock.DexDock;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_OBJC_BRIDGING_HEADER = "DexDock-Bridging-Header.h";
				SWIFT_VERSION = 5.0;
			}};
			name = Release;
		}};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
		{config_list_proj} /* Build configuration list for PBXProject "DexDock" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{config_proj_debug} /* Debug */,
				{config_proj_release} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{config_list_target} /* Build configuration list for PBXNativeTarget "DexDock" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{config_target_debug} /* Debug */,
				{config_target_release} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
/* End XCConfigurationList section */

	}};
	rootObject = {proj_id} /* Project object */;
}}
"""
    with open(pbx_path, "w", encoding="utf-8") as f:
        f.write(pbx)
    print(f"Generated {pbx_path}")

if __name__ == "__main__":
    create_pbxproj()

