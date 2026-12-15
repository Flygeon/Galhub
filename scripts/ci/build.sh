#!/usr/bin/env bash
set -euo pipefail
project="$(cd "$(dirname "$0")/../.." && pwd)"
target="${1:?ios, macos or android}"
source="${2:?verified engine source}"
out="${3:?new output directory}"
test -f "$source/SOURCE_ID.json"
test -f "$source/Noto-OFL.txt"
test ! -e "$out"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
cd "$source"
toolchain="$(python3 -c 'import json; print(json.load(open("SOURCE_ID.json"))["rust_toolchain"])')"
xcodegen_version="$(python3 -c 'import json; print(json.load(open("SOURCE_ID.json"))["xcodegen_version"])')"
xcodegen_bin="$(command -v xcodegen || true)"
if [[ -z "$xcodegen_bin" ]]; then
  xcodegen_bin="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/galhub-tools/xcodegen-$xcodegen_version/xcodegen/bin/xcodegen"
fi
test -x "$xcodegen_bin"
export RUSTUP_TOOLCHAIN="$toolchain"
export RUSTFLAGS="${RUSTFLAGS:--A static_mut_refs}"
candidate_app_id="$(python3 - "$project/game.toml" <<'PY'
import re, sys, tomllib
app_id = tomllib.load(open(sys.argv[1], 'rb'))['app_id'] + '.candidate'
assert re.fullmatch(r'[A-Za-z][A-Za-z0-9]*(?:\.[A-Za-z][A-Za-z0-9]*)+', app_id)
print(app_id)
PY
)"
python3 - "$source/SOURCE_ID.json" "$project/config/native-candidate.lock.json" <<'PY'
import json, sys
assert json.load(open(sys.argv[1])) == json.load(open(sys.argv[2])), 'Source identity mismatch'
PY
python3 - "$project/config/ios-chinese.lock.json" <<'PY'
import hashlib, json, pathlib, sys
files = json.load(open(sys.argv[1]))['files']
for path, key in [('crates/siglus_scene_vm/assets/fonts/default.ttf', 'Sans/OTF/Japanese/NotoSansCJKjp-Regular.otf'),
                  ('Noto-OFL.txt', 'LICENSE')]:
    if hashlib.sha256(pathlib.Path(path).read_bytes()).hexdigest() != files[key]:
        raise SystemExit('Missing or unexpected Noto file: ' + path)
PY
rustc -Vv > "$out/toolchain.txt"
cargo -V >> "$out/toolchain.txt"
uname -a >> "$out/toolchain.txt"

case "$target" in
  ios|macos)
    test "$(uname -s)" = Darwin
    xcodebuild -version >> "$out/toolchain.txt"
    "$xcodegen_bin" --version >> "$out/toolchain.txt"
    # Synthetic tests only. No game data enters CI.
    touch "$out/host-tests.started"
    cargo test --locked -p siglus_assets --lib gameexe::tests
    if [[ "$target" == ios ]]; then
      cmp IOS_ADAPTER.json "$project/config/ios-chinese.lock.json"
      python3 "$project/scripts/ci/test_ios_library.py" platform/ios/SiglusLauncher/SiglusLauncher/GameLibrary.swift
      cat platform/ios/SiglusLauncher/SiglusLauncher/SiglusTouchInput.swift \
        "$project/scripts/ci/test_ios_touch.swift" > "$source/ci-touch.swift"
      xcrun swift "$source/ci-touch.swift"
      CARGO_PROFILE_TEST_DEBUG=0 cargo test --locked -p siglus_scene_vm --lib rewriteplus_ -- --nocapture
      cp "$project/patches/ios-chinese-resources.patch" "$out/"
      cp "$project/patches/galhub-ios.patch" "$out/"
      cp IOS_ADAPTER.json "$out/"
    fi
    touch "$out/host-tests.ok"
    touch "$out/compile-link.started"
    if [[ "$target" == ios ]]; then
      cargo build --locked --release -p game_launcher --lib --target aarch64-apple-ios
      cargo build --locked --release -p game_launcher --lib --target aarch64-apple-ios-sim
      ios_dir="$source/platform/ios/SiglusLauncher"
      mkdir -p "$ios_dir/Vendor"
      mkdir -p "$source/ci-libs/ios" "$source/ci-libs/sim"
      cp "$source/target/aarch64-apple-ios/release/libgame_launcher.a" "$source/ci-libs/ios/libsiglus.a"
      cp "$source/target/aarch64-apple-ios-sim/release/libgame_launcher.a" "$source/ci-libs/sim/libsiglus.a"
      xcodebuild -create-xcframework \
        -library "$source/ci-libs/ios/libsiglus.a" -headers "$ios_dir/Headers" \
        -library "$source/ci-libs/sim/libsiglus.a" -headers "$ios_dir/Headers" \
        -output "$ios_dir/Vendor/Siglus.xcframework"
      (cd "$ios_dir" && "$xcodegen_bin" generate --spec project.yml)
      xcodebuild -project "$ios_dir/SiglusLauncher.xcodeproj" -scheme SiglusLauncher \
        -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
        -derivedDataPath "$source/ci-derived/ios" ARCHS=arm64 ONLY_ACTIVE_ARCH=NO \
        PRODUCT_BUNDLE_IDENTIFIER="$candidate_app_id" \
        CODE_SIGN_STYLE=Manual CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY='' build
      app="$source/ci-derived/ios/Build/Products/Release-iphoneos/Galhub.app"
      test -d "$app"
      touch "$out/compile-link.ok"
      touch "$out/inspection.started"
      /usr/libexec/PlistBuddy -c 'Add :CFBundleDisplayName string Galhub' "$app/Info.plist"
      /usr/libexec/PlistBuddy -c 'Set :CFBundleShortVersionString 1.3' "$app/Info.plist"
      /usr/libexec/PlistBuddy -c 'Set :CFBundleVersion 5' "$app/Info.plist"
      cp Noto-OFL.txt "$app/"
      cp LICENSE-MPL-2.0 "$app/Siglus-MPL-2.0.txt"
      cp LICENSE-MPL-2.0 "$out/"
      cp "$project/licenses/GalPort-MIT.txt" "$app/GalPort-MIT.txt"
      cp "$project/licenses/GalPort-MIT.txt" "$app/AIR-GalPort-MIT.txt"
      cp "$project/licenses/stb_vorbis-MIT.txt" "$app/stb_vorbis-MIT.txt"
      cp "$project/ports/air/LICENSE" "$app/AIR-Scaffold-MIT.txt"
      cp Noto-OFL.txt "$out/"
      cp "$project/licenses/GalPort-MIT.txt" "$out/"
      cp "$project/ports/air/LICENSE" "$out/AIR-Scaffold-MIT.txt"
      cp "$project/licenses/stb_vorbis-MIT.txt" "$out/"
      python3 "$project/scripts/ci/inspect_artifact.py" ios "$app" "$out"
      touch "$out/inspection.ok"
      touch "$out/package.started"
      mkdir -p "$source/ci-payload/Payload"
      ditto "$app" "$source/ci-payload/Payload/Galhub.app"
      (cd "$source/ci-payload" && COPYFILE_DISABLE=1 zip -qry "$out/Galhub-ios-arm64-unsigned.ipa" Payload)
    else
      cargo build --locked --release -p game_launcher --lib --target aarch64-apple-darwin
      mac_dir="$source/platform/macos/SiglusLauncher"
      mkdir -p "$mac_dir/Vendor"
      cp "$source/target/aarch64-apple-darwin/release/libgame_launcher.dylib" "$mac_dir/Vendor/libsiglus.dylib"
      install_name_tool -id '@rpath/libsiglus.dylib' "$mac_dir/Vendor/libsiglus.dylib"
      (cd "$mac_dir" && "$xcodegen_bin" generate --spec project.yml)
      xcodebuild -project "$mac_dir/SiglusLauncher.xcodeproj" -scheme SiglusLauncher \
        -configuration Release -arch arm64 -derivedDataPath "$source/ci-derived/macos" \
        PRODUCT_BUNDLE_IDENTIFIER="$candidate_app_id.macos" \
        CODE_SIGN_STYLE=Manual CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY='' build
      app="$source/ci-derived/macos/Build/Products/Release/Siglus.app"
      test -d "$app"
      mkdir -p "$app/Contents/Frameworks"
      cp "$mac_dir/Vendor/libsiglus.dylib" "$app/Contents/Frameworks/"
      touch "$out/compile-link.ok"
      touch "$out/inspection.started"
      /usr/libexec/PlistBuddy -c 'Set :CFBundleDisplayName Rewrite+ Engine Probe' "$app/Contents/Info.plist"
      python3 "$project/scripts/ci/inspect_artifact.py" macos "$app" "$out"
      touch "$out/inspection.ok"
      touch "$out/package.started"
      ditto -c -k --keepParent "$app" "$out/RewritePLUS-engine-macos-arm64-unsigned.app.zip"
    fi
    ;;
  android)
    export ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-${ANDROID_HOME:?Android SDK missing}}"
    ndk="$(python3 -c 'import json; print(json.load(open("SOURCE_ID.json"))["android_ndk"])')"
    export ANDROID_NDK_HOME="$ANDROID_SDK_ROOT/ndk/$ndk"
    export CARGO_NDK_PLATFORM=28
    java -version 2>> "$out/toolchain.txt"
    cat "$ANDROID_NDK_HOME/source.properties" >> "$out/toolchain.txt"
    python3 - "$candidate_app_id" <<'PY'
from pathlib import Path
import sys
p = Path('platform/android/app/build.gradle.kts')
s = p.read_text(encoding='utf-8')
old = 'applicationId = "com.chino.siglus"'
assert s.count(old) == 1, 'Upstream applicationId changed; review adapter'
p.write_text(s.replace(old, 'applicationId = "' + sys.argv[1] + '"'), encoding='utf-8')
PY
    touch "$out/compile-link.started"
    cargo ndk -t arm64-v8a -o platform/android/app/src/main/jniLibs \
      build --locked --release -p game_launcher --lib
    cp platform/android/app/src/main/jniLibs/arm64-v8a/libgame_launcher.so \
       platform/android/app/src/main/jniLibs/arm64-v8a/libsiglus.so
    # Release variant has no signingConfig; never call assembleDebug (auto signs).
    bash platform/android/gradlew -p platform/android --no-daemon \
      -PsiglusAbis=arm64-v8a :app:assembleRelease
    apk="$source/platform/android/app/build/outputs/apk/release/app-release-unsigned.apk"
    test -f "$apk"
    touch "$out/compile-link.ok"
    touch "$out/inspection.started"
    python3 "$project/scripts/ci/inspect_artifact.py" android "$apk" "$out"
    touch "$out/inspection.ok"
    touch "$out/package.started"
    cp "$apk" "$out/RewritePLUS-engine-android-arm64-unsigned.apk"
    ;;
  *) echo "Unknown target: $target" >&2; exit 2 ;;
esac
cp "$source/Noto-OFL.txt" "$out/"
cp "$source/LICENSE-MPL-2.0" "$out/LICENSE-MPL-2.0"
cp "$source/SOURCE_ID.json" "$out/SOURCE_ID.json"
cp "$project/docs/CANDIDATE_NOTICE.txt" "$out/READ-ME-FIRST.txt"
touch "$out/package.ok"
