# Build Galhub for iOS

[Galhub README](../README.md) · [Build workflow](../.github/workflows/native-candidate.yml) · [Device acceptance checklist](DEVICE_ACCEPTANCE.md)

The current iOS build downloads the pinned public `siglus_rs` source, installs
verified Noto fonts, applies the Rewrite+ Chinese adaptation and the native AIR
runtime patch, and packages the Galhub iPhone app. It uses synthetic test
folders and needs neither game data nor signing credentials.

## GitHub Actions

1. Fork this repository and open **Actions → Build Galhub (manual)**.
2. Choose `target = ios`. Enable `upload_candidate` to retain the IPA and
   build evidence. The workflow uses read-only repository permissions.
3. Download `Galhub-ios-<run ID>` from the successful run. Its IPA is unsigned.
4. Verify the files with `shasum -a 256 -c SHA256SUMS`.

Artifacts expire after seven days. If GitHub rejects an upload because the
account storage quota is full, build locally on a Mac.

## Build locally on a Mac

Use macOS, Xcode with the iOS SDK, Git, rustup, and Python 3.11 or later. The
setup script downloads the pinned universal XcodeGen release and the Rust
toolchain, then the build cross-compiles the iPhone package for ARM64.

```bash
git clone https://github.com/Flygeon/Galhub.git
cd Galhub
workdir="$(mktemp -d)"
python3 scripts/ci/fetch_engine.py --dest "$workdir/engine"
python3 scripts/ci/apply_ios.py "$workdir/engine"
bash scripts/ci/setup.sh ios
bash scripts/ci/build.sh ios "$workdir/engine" "$workdir/out"
python3 scripts/ci/record_result.py ios success "$workdir/out"
(cd "$workdir/out" && shasum -a 256 -c SHA256SUMS)
open "$workdir/out"
```

Run commands in order and stop if any step fails. Only record success after
the build script finishes. Use a new temporary directory for each build.
GitHub's hosted runner is clean each time, so the first build is a full cold
Rust and Xcode compile; later builds can only reuse dependencies if a cache is
added to the workflow.

## Source and checks

- `config/native-candidate.lock.json` pins the upstream engine commit, archive
  digest, and universal XcodeGen 2.48.0 archive digest.
- `fetch_engine.py` verifies the pinned source and omits the upstream fallback
  font whose redistribution terms are not included with this project.
- `config/ios-chinese.lock.json` pins the Rewrite+ patch, AIR engine patch and
  Noto font digests. `apply_ios.py` verifies and applies both patches.
- `patches/air-reallive.patch` adds AIR engine detection, the record-script
  runtime, CZ0/CZ1/CZ3/CZ4 decoding, Ogg audio and the shared framebuffer
  player integration.
- iOS host tests cover resource selection, translated image loading, Chinese
  glyphs, Rewrite+ library migration, save snapshots, and touch scheduling.
- `artifact-inspection.json` checks the ARM64 executable, app version and
  display name, embedded fonts, the linked AIR engine marker, and the absence
  of game archives.
- `result.json` records only stages that actually ran. Device functionality,
  performance, signature verification, and release approval remain separate.

## Build targets

| Target | Artifact | Scope |
| --- | --- | --- |
| `ios` | `Galhub-ios-arm64-unsigned.ipa` | Galhub Rewrite+ and AIR launcher, iPhoneOS ARM64, unsigned |
| `macos` | `RewritePLUS-engine-macos-arm64-unsigned.app.zip` | upstream engine probe |
| `android` | `RewritePLUS-engine-android-arm64-unsigned.apk` | upstream engine probe, unsigned |

The iOS app keeps bundle identifier `org.galport.rewriteplus.candidate` for
in-place updates to the existing test installation. The visible app name is
Galhub.

Submit source and build recipes only. Do not commit game folders, translations,
game archives, saves, device logs, screenshots containing private information,
or signing material. `scripts/ci/prepare_upload.py` exports the reviewed
allowlist and generates `UPLOAD_MANIFEST.json`.
