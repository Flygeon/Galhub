# Build Galhub for iOS

[Galhub README](../README.md) · [Build workflow](../.github/workflows/native-candidate.yml) · [Device acceptance checklist](DEVICE_ACCEPTANCE.md)

The iOS build downloads the pinned public engine source, installs verified Noto fonts, applies the Rewrite+ and Galhub integration patches, and adds the AIR player source. It uses synthetic test folders and does not require game data or signing credentials.

## GitHub Actions

1. Fork this repository and open **Actions → Build Galhub (manual)**. Enable the workflow if GitHub prompts you.
2. Choose `target = ios`. Enable `upload_candidate` to retain a downloadable IPA and build evidence. The workflow uses read-only repository permissions.
3. Download `Galhub-ios-<run number>` from the successful run. Its IPA is unsigned. `local-checker` contains the Windows resource checker for Rewrite+.
4. Verify the files with `shasum -a 256 -c SHA256SUMS`.

The workflow retains artifacts for 7 days. GitHub may reject uploads when the account storage quota is full. Build locally on a Mac in that case.

## Build locally on a Mac

Use macOS, Xcode with the iOS SDK, Git, Homebrew, rustup, and Python 3.11 or later. The build cross-compiles the iPhone package for ARM64 and checks that architecture before packaging. The setup script installs XcodeGen and the pinned Rust toolchain.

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

Run commands in order and stop if any step fails. Only record a successful result after the build script completes. Use a new temporary directory for each build.

## Source and checks

- `config/native-candidate.lock.json` pins the upstream engine commit, archive digest, and universal XcodeGen 2.48.0 archive digest. The official XcodeGen download replaces Homebrew in the build and runs on Intel or Apple Silicon macOS. `fetch_engine.py` verifies the source and omits the upstream fallback font whose redistribution terms are not included with the project.
- `config/ios-chinese.lock.json` pins the original Rewrite+ patch, Galhub integration patch, and Noto font digests. `apply_ios.py` verifies and applies those patches, then copies the AIR C and Objective-C sources from `ports/air` into the iOS target.
- iOS host tests cover resource selection, translated image loading, Chinese glyphs, Rewrite+ save snapshots, AIR folder discovery, engine dispatch, and touch scheduling. The build links both the Siglus and AIR players into the same `Galhub.app`.
- `artifact-inspection.json` checks the arm64 executable, version, app display name, embedded font and third-party licenses, and AIR engine symbols. Game archives are rejected from the built app.
- `result.json` records only stages that ran. Device functionality, performance, signature verification, and release approval require separate evidence.

## Build targets

| Target | Artifact | Scope |
| --- | --- | --- |
| `ios` | `Galhub-ios-arm64-unsigned.ipa` | Galhub launcher with Rewrite+ and AIR players, iPhoneOS ARM64, unsigned |
| `macos` | `RewritePLUS-engine-macos-arm64-unsigned.app.zip` | upstream engine probe |
| `android` | `RewritePLUS-engine-android-arm64-unsigned.apk` | upstream engine probe, unsigned |

`all` runs the three CI targets. The macOS and Android jobs remain engine probes and do not build the Galhub launcher. The iOS app keeps bundle identifier `org.galport.rewriteplus.candidate` for in-place updates to the existing test installation. The visible app name is Galhub.

## Contributing

Submit source code and build recipes only. Do not commit original game folders, translation files, game archives, saves, device logs, screenshots containing private information, or signing material. Update the relevant source digest when changing an adapter patch. `scripts/ci/prepare_upload.py` exports the reviewed allowlist and generates `UPLOAD_MANIFEST.json`.
