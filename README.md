# Galhub for iOS

Galhub is an iPhone game library for **Rewrite+**, using the `siglus_rs` engine
with Simplified Chinese and Japanese resource selection. Bring your own
complete game files. The repository does not include commercial game data,
translations, saves, or signing certificates.

[Build IPA](docs/CI_BUILD.md) · [GitHub Actions](https://github.com/Flygeon/Galhub/actions/workflows/native-candidate.yml) · [Report an issue](https://github.com/Flygeon/Galhub/issues)

## Current status

The verified iOS path is Rewrite+. The earlier `air_native` scaffold was
withdrawn because it did not preserve the original AIR engine behavior. Galhub
does not currently ship an AIR player and does not claim AIR support. AIR will
be added only after a faithful native route for the supplied `AIR.exe` passes
the GalPort-style evidence gates.

The current public iOS package is Galhub 1.3, build 6. It keeps the existing
bundle identifier `org.galport.rewriteplus.candidate` for in-place updates.

## Build and install

The iOS target builds for iPhone ARM64 and declares iOS 14.0 as its minimum.
Fork this repository, open **Actions**, enable **Build Galhub (manual)**, then
run it with `target = ios` and `upload_candidate = true`. Download
`Galhub-ios-<run ID>` and extract `Galhub-ios-arm64-unsigned.ipa`. Install the
unsigned IPA with your signing or sideloading tool.

Automated checks cover the rewrapped engine, app compilation and package
contents. Device functionality, performance, and release approval remain
separate `NOT_RUN` stages until recorded on a real device.

## Import Rewrite+

Use **Import** to select the folder that directly contains `Gameexe.dat` and
`Scene.pck`, or copy that folder into:

```text
Files → On My iPhone → Galhub → siglus → Rewrite+/
```

Keep the original directory structure and all required files:

```text
Rewrite+/
├── Gameexe.dat
├── Scene.pck
├── Gameexe.chs          optional Simplified Chinese resources
├── Scene.chs            optional Simplified Chinese resources
├── g00/                 original .g00 files
├── mov/
├── mov_chs/ED00.wmv     optional translated ending movie
└── savedata/
```

If both `Gameexe.chs` and `Scene.chs` exist, a newly imported game starts in
Simplified Chinese. Open the card menu to switch between Simplified Chinese
and the Japanese original. Back up saves before reinstalling or deleting a
card. Save snapshots are stored under
`Files → On My iPhone → Galhub → RewritePLUS-Backups`.

## Source and licenses

The engine is fetched from the pinned
[`siglus_rs` revision](https://github.com/xmoezzz/siglus_rs/tree/04deac3433ded8b9847eb930cbdcf8249e2e39b5).
Galhub applies the verified Chinese adaptation during the build.

- Galhub recipes and documentation use [MPL-2.0](LICENSE).
- The upstream `siglus_rs` code retains its MPL-2.0 terms.
- Noto Sans CJK SC and JP use [SIL Open Font License 1.1](licenses/Noto-OFL.txt).

Game titles, trademarks, original assets, and translations remain the property
of their respective rights holders.
