#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
target="${1:?ios, macos or android}"
lock_value() { python3 -c 'import json,sys; print(json.load(open("config/native-candidate.lock.json"))[sys.argv[1]])' "$1"; }
toolchain="$(lock_value rust_toolchain)"
rustup toolchain install "$toolchain" --profile minimal
case "$target" in
  ios|macos)
    command -v xcodebuild >/dev/null
    xcodebuild -version
    brew install xcodegen
    if [[ "$target" == ios ]]; then
      rustup target add --toolchain "$toolchain" aarch64-apple-ios aarch64-apple-ios-sim
    else
      rustup target add --toolchain "$toolchain" aarch64-apple-darwin
    fi
    ;;
  android)
    export ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-${ANDROID_HOME:?Android SDK missing on runner}}"
    sdkmanager="$(command -v sdkmanager || true)"
    if [[ -z "$sdkmanager" ]]; then sdkmanager="$ANDROID_SDK_ROOT/cmdline-tools/latest/bin/sdkmanager"; fi
    test -x "$sdkmanager"
    "$sdkmanager" --sdk_root="$ANDROID_SDK_ROOT" \
      "platforms;android-$(lock_value android_compile_sdk)" \
      "build-tools;$(lock_value android_build_tools)" \
      "ndk;$(lock_value android_ndk)" "cmake;$(lock_value android_cmake)"
    rustup target add --toolchain "$toolchain" aarch64-linux-android
    cargo "+$toolchain" install cargo-ndk --version "$(lock_value cargo_ndk)" --locked
    ;;
  *) echo "Unknown target: $target" >&2; exit 2 ;;
esac
