#!/bin/bash
# Run locally on a Mac; no remote account access, signing, or deployment.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
if [[ "$(uname -s)" != Darwin ]]; then
    echo "请在装有完整 Xcode 的 Mac 上运行。Linux 检查不能代替 iOS 编译。" >&2
    exit 1
fi
base="${YAOYING_REVIEW_DIR:-$root/ios/build-review}"
mkdir -p "$base"
run="$(mktemp -d "$base/run-XXXXXX")"
exec > >(tee "$run/review.log") 2>&1
cd "$root"
echo "Review outputs: $run"
xcodebuild -version
python3 ios/Tools/gen-project.py --check
python3 ios/Tests/check_project.py
xcrun --sdk iphoneos --find metal
xcrun --sdk iphonesimulator --find metal
xcodebuild -project ios/YaoYing.xcodeproj -scheme YaoYing \
    -configuration Debug -destination 'generic/platform=iOS' \
    -derivedDataPath "$run/device" -resultBundlePath "$run/device-build.xcresult" \
    CODE_SIGNING_ALLOWED=NO build
python3 - "$run/device/Build/Products/Debug-iphoneos/YaoYing.app" <<'PY'
import json, sys
from pathlib import Path
app=Path(sys.argv[1])
required=['Engine/spektrafilm.metallib','Engine/spektrafilm_constants.bin',
          'Engine/profiles/kodak_portra_400.json', 'Engine/profiles/ilford_hp5_plus_400.json',
          'Engine/PRODUCT_PROFILES_NOTICE.md','Resources/Stocks.json',
          'Licenses/Application-GPL-3.0.txt','Licenses/Profiles-CC-BY-SA-4.0.txt',
          'Licenses/metal-cpp-Apache-2.0.txt','Licenses/CHANGELOG.txt']
for name in required:
    path=app/name
    assert path.is_file() and path.stat().st_size>0, f'Missing bundled resource: {name}'
for stock in json.loads((app/'Resources/Stocks.json').read_text()):
    assert (app/'Engine/profiles'/f'{stock["id"]}.json').is_file(), stock['id']
print('PASS: Actual built iOS app contains required resources and licenses.')
PY
xcrun simctl list devices available -j > "$run/simulators.json"
simulator="${YAOYING_SIMULATOR_ID:-}"
if [[ -z "$simulator" ]]; then
    simulator="$(python3 - "$run/simulators.json" <<'PY'
import json,sys
value=json.load(open(sys.argv[1]))
phones=[d for runtime,devices in value['devices'].items() if '.iOS-' in runtime
        for d in devices if d.get('isAvailable',False) and 'iPhone' in d['name']]
phones.sort(key=lambda d: d.get('state')!='Booted')
if not phones: sys.exit('没有可用 iPhone 模拟器；请在 Xcode 中安装 iOS Runtime 后重试。')
print(phones[0]['udid'])
PY
)"
fi
xcodebuild -project ios/YaoYing.xcodeproj -scheme YaoYing \
    -configuration Debug -destination "platform=iOS Simulator,id=$simulator" \
    -derivedDataPath "$run/simulator" -resultBundlePath "$run/simulator-tests.xcresult" \
    CODE_SIGNING_ALLOWED=NO test
echo "PASS: unsigned device build, bundled resources and simulator XCTest completed."
echo "Still required: signed installation, actual-device Metal rendering, Photos permission/export, peak memory and orientation checks."
echo "Evidence: $run"
