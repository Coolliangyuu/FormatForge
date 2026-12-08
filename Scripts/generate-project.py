#!/usr/bin/env python3
"""Regenerate the deterministic Xcode project without XcodeGen or Ruby gems."""
from pathlib import Path
import hashlib
root = Path(__file__).resolve().parents[1]
def uid(value): return hashlib.sha1(value.encode()).hexdigest()[:24].upper()
def q(value): return '"' + str(value).replace('\\','\\\\').replace('"','\\"') + '"'
objects = []
def add(key, body): objects.append(f'\t\t{uid(key)} = {{ {body} }};')
swift = sorted((root/'FormatForge').rglob('*.swift'))
resources = ['FormatForge/Resources/Assets.xcassets', 'FormatForge/Resources/PrivacyInfo.xcprivacy']
refs = []
for path in swift:
    rel = str(path.relative_to(root)); refs.append(uid(rel))
    add(rel, f'isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {q(rel)}; sourceTree = SOURCE_ROOT;')
    add('build:'+rel, f'isa = PBXBuildFile; fileRef = {uid(rel)};')
for name in ['FFmpeg-GPL-3.0.txt', 'FFmpegKit-LGPL-3.0.txt', 'ThirdPartyNotices.txt']:
    rel = 'FormatForge/Resources/' + name
    resources.append(rel); refs.append(uid(rel))
    add(rel, f'isa = PBXFileReference; lastKnownFileType = text; path = {q(rel)}; sourceTree = SOURCE_ROOT;')
for rel, kind in [(resources[0],'folder.assetcatalog'),(resources[1],'text.xml'),('FormatForge/Resources/Info.plist','text.plist.xml')]:
    refs.append(uid(rel)); add(rel, f'isa = PBXFileReference; lastKnownFileType = {kind}; path = {q(rel)}; sourceTree = SOURCE_ROOT;')
for rel in resources: add('build:'+rel, f'isa = PBXBuildFile; fileRef = {uid(rel)};')
add('product', 'isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = FormatForge.app; sourceTree = BUILT_PRODUCTS_DIR;')
add('group', f'isa = PBXGroup; children = ({uid("sources")}, {uid("products")}); sourceTree = "<group>";')
add('sources', f'isa = PBXGroup; children = ({", ".join(refs)}); name = FormatForge; sourceTree = "<group>";')
add('products', f'isa = PBXGroup; children = ({uid("product")}); name = Products; sourceTree = "<group>";')
add('sources-phase', f'isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ({", ".join(uid("build:"+str(p.relative_to(root))) for p in swift)}); runOnlyForDeploymentPostprocessing = 0;')
add('resources-phase', f'isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = ({", ".join(uid("build:"+r) for r in resources)}); runOnlyForDeploymentPostprocessing = 0;')
add('engine-build', f'isa = PBXBuildFile; productRef = {uid("engine-product")};')
add('frameworks-phase', f'isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = ({uid("engine-build")}); runOnlyForDeploymentPostprocessing = 0;')
# The binary revision is fixed; Scripts/prepare-full-engine.sh can switch to a source-built local package.
engine = root/'Vendor/FFmpegKit/Package.swift'
if engine.exists():
    add('engine-reference','isa = XCLocalSwiftPackageReference; relativePath = Vendor/FFmpegKit;')
else:
    add('engine-reference','isa = XCRemoteSwiftPackageReference; repositoryURL = "https://github.com/jaywcjlove/ffmpeg-kit.git"; requirement = { kind = revision; revision = 0bd85df8f9693061f6f979414662baaf876a3e20; };')
add('engine-product', f'isa = XCSwiftPackageProductDependency; package = {uid("engine-reference")}; productName = ffmpegkit;')
add('target',f'isa = PBXNativeTarget; buildConfigurationList = {uid("target-configs")}; buildPhases = ({uid("sources-phase")}, {uid("frameworks-phase")}, {uid("resources-phase")}); buildRules = (); dependencies = (); name = FormatForge; packageProductDependencies = ({uid("engine-product")}); productName = FormatForge; productReference = {uid("product")}; productType = "com.apple.product-type.application";')
project_common = {'CLANG_ENABLE_MODULES':'YES','CLANG_ENABLE_OBJC_ARC':'YES','IPHONEOS_DEPLOYMENT_TARGET':'27.0','SDKROOT':'iphoneos','SWIFT_VERSION':'5.0','SWIFT_STRICT_CONCURRENCY':'targeted','ENABLE_USER_SCRIPT_SANDBOXING':'YES'}
target_common = {'PRODUCT_BUNDLE_IDENTIFIER':'com.CoolLiangYu.FormatForge','PRODUCT_NAME':'$(TARGET_NAME)','MARKETING_VERSION':'1.0.0','CURRENT_PROJECT_VERSION':'2','INFOPLIST_FILE':'FormatForge/Resources/Info.plist','GENERATE_INFOPLIST_FILE':'NO','ASSETCATALOG_COMPILER_APPICON_NAME':'AppIcon','TARGETED_DEVICE_FAMILY':'1,2','SUPPORTED_PLATFORMS':'iphoneos iphonesimulator','SUPPORTS_MACCATALYST':'NO','CODE_SIGN_STYLE':'Automatic','LD_RUNPATH_SEARCH_PATHS':'$(inherited) /usr/lib/swift @loader_path/Frameworks @executable_path/Frameworks','SWIFT_EMIT_LOC_STRINGS':'YES','ENABLE_BITCODE':'NO'}
for scope, settings in [('project',project_common),('target',target_common)]:
    for config in ['Debug','Release']:
        values=dict(settings)
        if scope=='project': values.update({'SWIFT_OPTIMIZATION_LEVEL':'-Onone' if config=='Debug' else '-O','DEBUG_INFORMATION_FORMAT':'dwarf' if config=='Debug' else 'dwarf-with-dsym','SWIFT_COMPILATION_MODE':'singlefile' if config=='Debug' else 'wholemodule'})
        body=' '.join(f'{k} = {q(v)};' for k,v in values.items())
        add(scope+config, f'isa = XCBuildConfiguration; buildSettings = {{ {body} }}; name = {config};')
    add(scope+'-configs', f'isa = XCConfigurationList; buildConfigurations = ({uid(scope+"Debug")}, {uid(scope+"Release")}); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
add('project', f'isa = PBXProject; attributes = {{ LastUpgradeCheck = 2700; TargetAttributes = {{ {uid("target")} = {{ CreatedOnToolsVersion = 27.0; }}; }}; }}; buildConfigurationList = {uid("project-configs")}; compatibilityVersion = "Xcode 14.0"; developmentRegion = "zh-Hans"; hasScannedForEncodings = 0; knownRegions = ("zh-Hans", en, Base); mainGroup = {uid("group")}; packageReferences = ({uid("engine-reference")}); productRefGroup = {uid("products")}; projectDirPath = ""; projectRoot = ""; targets = ({uid("target")});')
project = root/'FormatForge.xcodeproj'; project.mkdir(exist_ok=True)
(project/'project.pbxproj').write_text('// !$*UTF8*$!\n{\n\tarchiveVersion = 1;\n\tclasses = {};\n\tobjectVersion = 56;\n\tobjects = {\n'+'\n'.join(objects)+'\n\t};\n\trootObject = '+uid('project')+';\n}\n')
scheme=project/'xcshareddata/xcschemes/FormatForge.xcscheme'; scheme.parent.mkdir(parents=True,exist_ok=True)
ref=f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{uid("target")}" BuildableName="FormatForge.app" BlueprintName="FormatForge" ReferencedContainer="container:FormatForge.xcodeproj"/>'
scheme.write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2700" version="1.3">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{ref}</BuildActionEntry></BuildActionEntries></BuildAction>
  <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"/>
  <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{ref}</BuildableProductRunnable></LaunchAction>
  <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{ref}</BuildableProductRunnable></ProfileAction>
  <AnalyzeAction buildConfiguration="Debug"/>
  <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
''')
print(f'Generated {project.name}: {len(swift)} Swift files, iOS 27.0, version 1.0.0')
