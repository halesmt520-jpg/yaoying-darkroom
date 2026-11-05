#!/usr/bin/env python3
"""Generate a dependency-free, deterministic iOS Xcode project and stock catalog."""
import hashlib
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
REPO = ROOT.parent

def sources():
    windows = {'gpu/vulkan_gpu.cpp', 'pipeline/windows_unported.cpp'}
    base = REPO / 'engine/src'
    return sorted(ROOT.joinpath('YaoYing').glob('*.swift')) + sorted(
        p for p in base.rglob('*.cpp')
        if p.relative_to(base).parts[0] not in {'io', 'desktop'}
        and p.relative_to(base).as_posix() not in windows)

def catalog():
    profiles = {}
    for directory in ['resources', 'resources_product']:
        for path in sorted((REPO / 'engine' / directory / 'profiles').glob('*.json')):
            profiles[path.stem] = json.loads(path.read_text())
    def info(key):
        value = profiles[key]
        result = info(value['derived_from']) if 'derived_from' in value else {}
        return {**result, **value['info']}
    stocks = []
    for key in sorted(profiles):
        value = info(key)
        if value.get('stage') not in {'filming', 'printing'}:
            continue
        stocks.append(dict(id=key, name=value['name'], stage=value['stage'],
                           type=value['type'], targetPrint=value.get('target_print'),
                           monochrome=value.get('channel_model') == 'bw'))
    return json.dumps(stocks, indent=2, ensure_ascii=False) + '\n'

def quote(value):
    return json.dumps(str(value), ensure_ascii=False)

def generate():
    objects = {}
    def add(key, body):
        uid = hashlib.sha1(key.encode()).hexdigest()[:24].upper()
        objects[uid] = body
        return uid
    file_ids, build_ids = [], []
    for path in sources():
        relative = Path(__import__('os').path.relpath(path, ROOT)).as_posix()
        kind = 'sourcecode.swift' if path.suffix == '.swift' else 'sourcecode.cpp.cpp'
        ref = add('file:' + relative, '{isa = PBXFileReference; lastKnownFileType = '+kind+'; path = '+quote(relative)+'; sourceTree = SOURCE_ROOT;}')
        file_ids.append(ref)
        build_ids.append(add('build:' + relative, '{isa = PBXBuildFile; fileRef = '+ref+';}'))
    resource = add('Resources', '{isa = PBXFileReference; lastKnownFileType = text.json; path = YaoYing/Resources/Stocks.json; sourceTree = SOURCE_ROOT;}')
    resource_build = add('ResourcesBuild', '{isa = PBXBuildFile; fileRef = '+resource+';}')
    product = add('product', '{isa = PBXFileReference; explicitFileType = wrapper.application; path = YaoYing.app; sourceTree = BUILT_PRODUCTS_DIR;}')
    products = add('products', '{isa = PBXGroup; name = Products; children = ('+product+',); sourceTree = "<group>";}')
    group = add('group', '{isa = PBXGroup; children = ('+','.join(file_ids+[resource,products])+',); sourceTree = "<group>";}')
    source_phase = add('sources', '{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ('+','.join(build_ids)+',); runOnlyForDeploymentPostprocessing = 0;}')
    resources_phase = add('resources', '{isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = ('+resource_build+',); runOnlyForDeploymentPostprocessing = 0;}')
    shell_phase = add('shell', '{isa = PBXShellScriptBuildPhase; alwaysOutOfDate = 1; buildActionMask = 2147483647; files = (); inputPaths = (); outputPaths = (); runOnlyForDeploymentPostprocessing = 0; name = "Build iOS Metal and resources"; shellPath = /bin/bash; shellScript = '+quote('"$SRCROOT/Tools/build-resources.sh"')+';}')
    settings = {
        'PRODUCT_NAME':'YaoYing', 'PRODUCT_BUNDLE_IDENTIFIER':'com.changyaoyu.yaoying.darkroom',
        'SDKROOT':'iphoneos','SUPPORTED_PLATFORMS':'iphoneos iphonesimulator',
        'IPHONEOS_DEPLOYMENT_TARGET':'17.0','TARGETED_DEVICE_FAMILY':'1,2',
        'SWIFT_VERSION':'5.0','SWIFT_STRICT_CONCURRENCY':'targeted',
        'ENABLE_TESTABILITY':'YES',
        'CLANG_CXX_LANGUAGE_STANDARD':'c++20','CLANG_ENABLE_MODULES':'YES',
        'CLANG_ENABLE_OBJC_ARC':'YES','GCC_ENABLE_CPP_EXCEPTIONS':'YES',
        'INFOPLIST_FILE':'YaoYing/Info.plist','GENERATE_INFOPLIST_FILE':'NO',
        'SWIFT_OBJC_BRIDGING_HEADER':'YaoYing/Bridge.h',
        'CODE_SIGN_STYLE':'Automatic','ENABLE_USER_SCRIPT_SANDBOXING':'NO',
        'SUPPORTS_MACCATALYST':'NO','SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD':'NO',
        'HEADER_SEARCH_PATHS': ['$(inherited)', '$(SRCROOT)/../engine/include', '$(SRCROOT)/../engine/src', '$(SRCROOT)/../engine/src/core', '$(SRCROOT)/../engine/third_party/metal-cpp'],
        'OTHER_LDFLAGS':['$(inherited)', '-lc++', '-framework', 'Metal', '-framework', 'Foundation', '-framework', 'QuartzCore', '-framework', 'CoreText', '-framework', 'CoreGraphics', '-framework', 'Accelerate'],
        'OTHER_CPLUSPLUSFLAGS':['$(inherited)','-fblocks'],
    }
    def config(name):
        values = dict(settings)
        values['SWIFT_OPTIMIZATION_LEVEL'] = '-Onone' if name == 'Debug' else '-O'
        values['GCC_OPTIMIZATION_LEVEL'] = '0' if name == 'Debug' else '2'
        values['DEBUG_INFORMATION_FORMAT'] = 'dwarf' if name == 'Debug' else 'dwarf-with-dsym'
        values['SWIFT_ACTIVE_COMPILATION_CONDITIONS'] = 'DEBUG' if name == 'Debug' else ''
        def value(v):
            return '('+','.join(quote(x) for x in v)+',)' if isinstance(v,list) else quote(v)
        return add('config:'+name, '{isa = XCBuildConfiguration; name = '+name+'; buildSettings = {'+''.join(k+' = '+value(v)+';' for k,v in values.items())+'};}')
    configs = [config('Debug'),config('Release')]
    config_list = add('config-list','{isa = XCConfigurationList; buildConfigurations = ('+','.join(configs)+',); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;}')
    target = add('target','{isa = PBXNativeTarget; name = YaoYing; productName = YaoYing; productReference = '+product+'; productType = "com.apple.product-type.application"; buildConfigurationList = '+config_list+'; buildPhases = ('+','.join([source_phase,resources_phase,shell_phase])+',); buildRules = (); dependencies = ();}')
    test_ref = add('test-file', '{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = Tests/YaoYingTests.swift; sourceTree = SOURCE_ROOT;}')
    test_build = add('test-build', '{isa = PBXBuildFile; fileRef = '+test_ref+';}')
    test_product = add('test-product', '{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; path = YaoYingTests.xctest; sourceTree = BUILT_PRODUCTS_DIR;}')
    test_phase = add('test-sources', '{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ('+test_build+',); runOnlyForDeploymentPostprocessing = 0;}')
    test_configs = []
    for name in ['Debug', 'Release']:
        test_values = {
            'PRODUCT_NAME': 'YaoYingTests', 'PRODUCT_BUNDLE_IDENTIFIER': 'com.changyaoyu.yaoying.darkroom.tests',
            'SDKROOT': 'iphoneos', 'SUPPORTED_PLATFORMS': 'iphoneos iphonesimulator',
            'IPHONEOS_DEPLOYMENT_TARGET': '17.0', 'TARGETED_DEVICE_FAMILY': '1,2',
            'SWIFT_VERSION': '5.0', 'SWIFT_STRICT_CONCURRENCY': 'targeted',
            'GENERATE_INFOPLIST_FILE': 'YES', 'CODE_SIGN_STYLE': 'Automatic',
            'HEADER_SEARCH_PATHS': '$(inherited) $(SRCROOT)/../engine/include',
            'TEST_HOST': '$(BUILT_PRODUCTS_DIR)/YaoYing.app/YaoYing', 'BUNDLE_LOADER': '$(TEST_HOST)',
            'SWIFT_OPTIMIZATION_LEVEL': '-Onone' if name == 'Debug' else '-O'
        }
        test_configs.append(add('test-config:'+name, '{isa = XCBuildConfiguration; name = '+name+'; buildSettings = {'+''.join(k+' = '+quote(v)+';' for k,v in test_values.items())+'};}'))
    test_list = add('test-list','{isa = XCConfigurationList; buildConfigurations = ('+','.join(test_configs)+',); defaultConfigurationIsVisible = 0; defaultConfigurationName = Debug;}')
    proxy = add('test-proxy','{isa = PBXContainerItemProxy; containerPortal = '+hashlib.sha1(b'project').hexdigest()[:24].upper()+'; proxyType = 1; remoteGlobalIDString = '+target+'; remoteInfo = YaoYing;}')
    dependency = add('test-dependency','{isa = PBXTargetDependency; target = '+target+'; targetProxy = '+proxy+';}')
    test_target = add('test-target','{isa = PBXNativeTarget; name = YaoYingTests; productName = YaoYingTests; productReference = '+test_product+'; productType = "com.apple.product-type.bundle.unit-test"; buildConfigurationList = '+test_list+'; buildPhases = ('+test_phase+',); buildRules = (); dependencies = ('+dependency+',);}')
    objects[group] = objects[group].replace(products+',', test_ref+','+products+',')
    objects[products] = objects[products].replace(product+',', product+','+test_product+',')
    project_configs = [add('project-config:'+name,'{isa = XCBuildConfiguration; name = '+name+'; buildSettings = {};}') for name in ['Debug','Release']]
    project_list = add('project-list','{isa = XCConfigurationList; buildConfigurations = ('+','.join(project_configs)+',); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;}')
    project = add('project','{isa = PBXProject; attributes = {LastUpgradeCheck = 2600;}; buildConfigurationList = '+project_list+'; compatibilityVersion = "Xcode 14.0"; developmentRegion = zh_CN; hasScannedForEncodings = 0; knownRegions = (en,zh_CN,Base,); mainGroup = '+group+'; productRefGroup = '+products+'; projectDirPath = ""; projectRoot = ""; targets = ('+target+','+test_target+',);}')
    text = '// !$*UTF8*$!\n{archiveVersion = 1; classes = {}; objectVersion = 56; objects = {\n'
    text += '\n'.join(key+' = '+value+';' for key,value in sorted(objects.items()))
    text += '\n}; rootObject = '+project+';}\n'
    scheme = f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2600" version="1.3">
<BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries><BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target}" BuildableName="YaoYing.app" BlueprintName="YaoYing" ReferencedContainer="container:YaoYing.xcodeproj"/></BuildActionEntry></BuildActionEntries></BuildAction>
<TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{test_target}" BuildableName="YaoYingTests.xctest" BlueprintName="YaoYingTests" ReferencedContainer="container:YaoYing.xcodeproj"/></TestableReference></Testables></TestAction>
<LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target}" BuildableName="YaoYing.app" BlueprintName="YaoYing" ReferencedContainer="container:YaoYing.xcodeproj"/></BuildableProductRunnable></LaunchAction>
<ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"/>
<AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>\n'''
    return {ROOT/'YaoYing.xcodeproj/project.pbxproj':text,
            ROOT/'YaoYing.xcodeproj/xcshareddata/xcschemes/YaoYing.xcscheme':scheme,
            ROOT/'YaoYing/Resources/Stocks.json':catalog()}

if __name__ == '__main__':
    stale=[]
    for path,content in generate().items():
        if '--check' in sys.argv:
            if not path.exists() or path.read_text()!=content: stale.append(str(path.relative_to(ROOT)))
        else:
            path.parent.mkdir(parents=True,exist_ok=True)
            path.write_text(content)
    if stale: sys.exit('Stale generated files: '+', '.join(stale))
    print('iOS project and stock catalog are current.' if '--check' in sys.argv else 'Generated YaoYing iOS project and stock catalog.')
