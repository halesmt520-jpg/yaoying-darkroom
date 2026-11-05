#!/usr/bin/env python3
"""Portable integration checks. Does NOT compile Swift or execute Metal."""
import importlib.util
import json
import plistlib
import re
from pathlib import Path
import subprocess
import sys
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
REPO = ROOT.parent
spec = importlib.util.spec_from_file_location('project', ROOT/'Tools/gen-project.py')
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)

subprocess.run([sys.executable, str(ROOT/'Tools/gen-project.py'), '--check'], check=True)
files = module.sources()
assert files and all(p.exists() for p in files)
assert len(files) == len(set(files))
assert not any('vulkan' in str(p) or 'windows_unported' in str(p) for p in files)
project = (ROOT/'YaoYing.xcodeproj/project.pbxproj').read_text(encoding='utf-8')
for path in files:
    assert module.quote(__import__('os').path.relpath(path, ROOT).replace('\\','/')) in project, path
assert '.metal;' not in project, 'Metal must go through safe-math build phase'
ET.parse(ROOT/'YaoYing.xcodeproj/xcshareddata/xcschemes/YaoYing.xcscheme')
info = plistlib.loads((ROOT/'YaoYing/Info.plist').read_bytes())
assert info['NSPhotoLibraryAddUsageDescription']
assert 'NSPhotoLibraryUsageDescription' not in info
assert info['CFBundleDisplayName'] == 'YaoYing'  # AltServer app-ID registration requires ASCII

stocks = json.loads((ROOT/'YaoYing/Resources/Stocks.json').read_text(encoding='utf-8'))
by_id = {s['id']:s for s in stocks}
assert len(by_id) == len(stocks)
assert 'kodak_portra_400' in by_id and 'kodak_portra_endura' in by_id
for stock in stocks:
    if stock['targetPrint']:
        assert stock['targetPrint'] in by_id, stock
        paper = by_id[stock['targetPrint']]
        assert paper['stage'] == 'printing', stock
        assert stock['monochrome'] == paper['monochrome'], stock
assert sum(s['type']=='positive' and s['stage']=='filming' for s in stocks) >= 4

# Every field actually sent by the iOS adapter must exist in the live C++ schema.
options = (ROOT/'YaoYing/RenderOptions.swift').read_text(encoding='utf-8')
keys = set(re.findall(r'"([a-z_]+)"\s*:', options))
keys |= set(re.findall(r'result\["([a-z_]+)"\]', options))
schema_text = (REPO/'engine/src/core/params.cpp').read_text(encoding='utf-8')
schema_keys = set(re.findall(r'\{"([a-z_]+)",\s*"', schema_text))
assert keys <= schema_keys, keys-schema_keys
assert '"input_cctf_decoding": false' in options
assert '"output_color_space": "sRGB"' in options
engine_adapter = (ROOT/'YaoYing/DarkroomEngine.swift').read_text(encoding='utf-8')
assert 'params["output_color_space"]' in engine_adapter
# Match the model's grayscale filter pack to upstream measured product table.
grades = json.loads((REPO/'engine/resources_product/paper_grades.json').read_text(encoding='utf-8'))
assert grades['grades']['2']['y_filter_neutral'] == 68.0
assert 'result["y_filter_neutral"] = 68.0' in options

build = (ROOT/'Tools/build-resources.sh').read_text(encoding='utf-8')
assert '-fmetal-math-mode=safe' in build and '-fmetal-math-fp32-functions=precise' in build
assert 'air64-apple-ios${IPHONEOS_DEPLOYMENT_TARGET}-simulator' in build
for path in ['engine/resources/spektrafilm_constants.bin', 'license/LICENSE',
             'license/SPEKTRAFILM_LICENSE.txt','engine/third_party/metal-cpp/LICENSE.txt']:
    assert (REPO/path).stat().st_size > 0
subprocess.run(['bash', '-n', str(ROOT/'Tools/build-resources.sh')], check=True)
print(f'PASS: {len(files)} compilation inputs, {len(stocks)} stocks, {len(keys)} schema fields; plist, scheme, scripts and resources.')
print('NOT RUN: Swift/C++ Apple SDK compilation, shader compilation, simulator and device rendering.')
