#!/bin/bash
# iOS kernels must be built for the selected SDK. Never reuse a macOS metallib.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
: "${PLATFORM_NAME:?Run this script as an Xcode build phase}"
: "${TARGET_BUILD_DIR:?}"
: "${UNLOCALIZED_RESOURCES_FOLDER_PATH:?}"
: "${DERIVED_FILE_DIR:?}"
: "${IPHONEOS_DEPLOYMENT_TARGET:?}"
case "$PLATFORM_NAME" in
    iphoneos) target="air64-apple-ios${IPHONEOS_DEPLOYMENT_TARGET}" ;;
    iphonesimulator) target="air64-apple-ios${IPHONEOS_DEPLOYMENT_TARGET}-simulator" ;;
    *) echo "Unsupported iOS SDK: $PLATFORM_NAME" >&2; exit 1 ;;
esac
out="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH"
work="$DERIVED_FILE_DIR/YaoYing-$PLATFORM_NAME-metal"
mkdir -p "$out/Engine" "$out/Licenses" "$work"
rsync -a --delete --exclude '*.metallib' "$root/engine/resources/" "$out/Engine/"
cp "$root/engine/resources_product/profiles/"*.json "$out/Engine/profiles/"
cp "$root/engine/resources_product/NOTICE.md" "$out/Engine/PRODUCT_PROFILES_NOTICE.md"
airs=()
for source in "$root/engine/src/shaders/"*.metal; do
    air="$work/$(basename "$source" .metal).air"
    xcrun --sdk "$PLATFORM_NAME" metal -target "$target" \
        -fmetal-math-mode=safe -fmetal-math-fp32-functions=precise \
        -Werror -c "$source" -o "$air"
    airs+=("$air")
done
xcrun --sdk "$PLATFORM_NAME" metallib "${airs[@]}" -o "$out/Engine/spektrafilm.metallib"
cp "$root/license/LICENSE" "$out/Licenses/Application-GPL-3.0.txt"
cp "$root/license/SPEKTRAFILM_LICENSE.txt" "$out/Licenses/Profiles-CC-BY-SA-4.0.txt"
cp "$root/engine/third_party/metal-cpp/LICENSE.txt" "$out/Licenses/metal-cpp-Apache-2.0.txt"
cp "$root/ios/CHANGELOG.txt" "$out/Licenses/CHANGELOG.txt"
for required in spektrafilm_constants.bin neutral_print_filters.json print_luts.json spektrafilm.metallib; do
    test -s "$out/Engine/$required" || { echo "Missing engine resource: $required" >&2; exit 1; }
done
