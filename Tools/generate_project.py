"""Regenerate the Xcode project, including the official NAVER Maps package."""
# shortcut: resets project build/signing settings; add files in Xcode once signing is configured.
from pathlib import Path
import hashlib
import json

root = Path(__file__).resolve().parents[1]
objects = {}
def ident(name):
    return hashlib.sha1(name.encode()).hexdigest()[:24].upper()
def add(label, isa, **fields):
    key = ident(label)
    objects[key] = dict(isa=isa, **fields)
    return key

def configurations(name, settings):
    configs = []
    for mode in ('Debug', 'Release'):
        cfg = dict(settings)
        cfg.update(SWIFT_OPTIMIZATION_LEVEL='-Onone' if mode == 'Debug' else '-O')
        if mode == 'Debug':
            cfg.update(ENABLE_TESTABILITY='YES', SWIFT_ACTIVE_COMPILATION_CONDITIONS='DEBUG')
        configs.append(add(name + mode, 'XCBuildConfiguration', name=mode, buildSettings=cfg))
    return add(name + 'configs', 'XCConfigurationList', buildConfigurations=configs,
               defaultConfigurationIsVisible=0, defaultConfigurationName='Release')

naver_package = add('naver-package', 'XCRemoteSwiftPackageReference', repositoryURL='https://github.com/navermaps/SPM-NMapsMap', requirement=dict(kind='revision', revision='f106f929ced301c915ba840f7f613003a3afdedc'))
naver_product = add('naver-product', 'XCSwiftPackageProductDependency', package=naver_package, productName='NMapsMap')
products, groups, targets = [], [], []
for name, kind, extension in [('FoodLog', 'application', 'app'),
                               ('FoodLogTests', 'bundle.unit-test', 'xctest'),
                               ('FoodLogUITests', 'bundle.ui-testing', 'xctest')]:
    files, children = [], []
    for path in sorted((root / name).glob('*.swift')):
        ref = add(str(path.relative_to(root)), 'PBXFileReference', lastKnownFileType='sourcecode.swift',
                  path=path.name, sourceTree='<group>')
        children.append(ref)
        files.append(add(str(path.relative_to(root)) + 'build', 'PBXBuildFile', fileRef=ref))
    resources = []
    if name == 'FoodLog':
        for filename, filetype in [('Info.plist', 'text.plist.xml'), ('PrivacyInfo.xcprivacy', 'text.xml')]:
            ref = add(filename, 'PBXFileReference', lastKnownFileType=filetype, path=filename, sourceTree='<group>')
            children.append(ref)
            if filename.endswith('xcprivacy'):
                resources.append(add(filename + 'build', 'PBXBuildFile', fileRef=ref))
    groups.append(add(name + 'group', 'PBXGroup', path=name, sourceTree='<group>', children=children))
    product = add(name + 'product', 'PBXFileReference', explicitFileType='wrapper.application' if extension == 'app' else 'wrapper.cfbundle',
                  path=name + '.' + extension, sourceTree='BUILT_PRODUCTS_DIR')
    products.append(product)
    phases = [add(name + 'sources', 'PBXSourcesBuildPhase', buildActionMask=2147483647, files=files, runOnlyForDeploymentPostprocessing=0),
              add(name + 'frameworks', 'PBXFrameworksBuildPhase', buildActionMask=2147483647, files=[add('naver-link', 'PBXBuildFile', productRef=naver_product)] if name == 'FoodLog' else [], runOnlyForDeploymentPostprocessing=0),
              add(name + 'resources', 'PBXResourcesBuildPhase', buildActionMask=2147483647, files=resources, runOnlyForDeploymentPostprocessing=0)]
    settings = dict(PRODUCT_NAME='$(TARGET_NAME)', PRODUCT_BUNDLE_IDENTIFIER='com.example.' + name,
                    TARGETED_DEVICE_FAMILY='1,2', CODE_SIGN_STYLE='Automatic', GENERATE_INFOPLIST_FILE='YES',
                    SUPPORTED_PLATFORMS='iphoneos iphonesimulator', SUPPORTS_MACCATALYST='NO')
    dependencies = []
    if name == 'FoodLog':
        settings.update(LD_RUNPATH_SEARCH_PATHS='$(inherited) @executable_path/Frameworks', INFOPLIST_FILE='FoodLog/Info.plist', INFOPLIST_KEY_UILaunchScreen_Generation='YES',
                        INFOPLIST_KEY_UIApplicationSceneManifest_Generation='YES',
                        MARKETING_VERSION='0.1.0', CURRENT_PROJECT_VERSION='1')
    else:
        proxy = add(name + 'proxy', 'PBXContainerItemProxy', containerPortal=ident('project'), proxyType=1,
                    remoteGlobalIDString=ident('FoodLogtarget'), remoteInfo='FoodLog')
        dependencies.append(add(name + 'dependency', 'PBXTargetDependency', target=ident('FoodLogtarget'), targetProxy=proxy))
        if name == 'FoodLogTests':
            settings.update(TEST_HOST='$(BUILT_PRODUCTS_DIR)/FoodLog.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/FoodLog', BUNDLE_LOADER='$(TEST_HOST)')
        else:
            settings.update(TEST_TARGET_NAME='FoodLog')
    targets.append(add(name + 'target', 'PBXNativeTarget', name=name, productName=name,
                       productType='com.apple.product-type.' + kind, productReference=product,
                       buildConfigurationList=configurations(name, settings), buildPhases=phases, buildRules=[], dependencies=dependencies,
                       packageProductDependencies=[naver_product] if name == 'FoodLog' else []))
product_group = add('products', 'PBXGroup', name='Products', sourceTree='<group>', children=products)
main_group = add('main', 'PBXGroup', sourceTree='<group>', children=groups + [product_group])
project_settings = dict(CLANG_ENABLE_MODULES='YES', SDKROOT='iphoneos', IPHONEOS_DEPLOYMENT_TARGET='17.0',
                        SWIFT_VERSION='5.0', SWIFT_STRICT_CONCURRENCY='complete', DEBUG_INFORMATION_FORMAT='dwarf',
                        OTHER_SWIFT_FLAGS='$(inherited) -enable-upcoming-feature InferSendableFromCaptures')
project = add('project', 'PBXProject', attributes=dict(LastUpgradeCheck='2720', BuildIndependentTargetsInParallel='YES'),
              buildConfigurationList=configurations('project', project_settings), compatibilityVersion='Xcode 14.0',
              developmentRegion='ko', knownRegions=['ko', 'en', 'Base'], mainGroup=main_group, productRefGroup=product_group,
              projectDirPath='', projectRoot='', targets=targets, packageReferences=[naver_package])
def encode(value):
    if isinstance(value, dict):
        return '{' + '\n'.join(json.dumps(k) + ' = ' + encode(v) + ';' for k, v in value.items()) + '}'
    if isinstance(value, list):
        return '(' + ','.join(encode(v) for v in value) + ')'
    return json.dumps(value)
(root / 'FoodLog.xcodeproj/project.pbxproj').write_text('// !$*UTF8*$!\n' + encode(dict(archiveVersion=1, classes={}, objectVersion=56, objects=objects, rootObject=project)))
refs = {name: f'<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{ident(name + "target")}" BuildableName="{name}.{ext}" BlueprintName="{name}" ReferencedContainer="container:FoodLog.xcodeproj"/>'
        for name, ext in [('FoodLog', 'app'), ('FoodLogTests', 'xctest'), ('FoodLogUITests', 'xctest')]}
(root / 'FoodLog.xcodeproj/xcshareddata/xcschemes/FoodLog.xcscheme').write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2720" version="1.3">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">{refs['FoodLog']}</BuildActionEntry></BuildActionEntries></BuildAction>
<TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO">{refs['FoodLogTests']}</TestableReference><TestableReference skipped="NO">{refs['FoodLogUITests']}</TestableReference></Testables></TestAction>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">{refs['FoodLog']}</BuildableProductRunnable></LaunchAction>
<ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">{refs['FoodLog']}</BuildableProductRunnable></ProfileAction>
<AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>''')
print('Generated FoodLog.xcodeproj')
