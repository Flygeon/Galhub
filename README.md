# Galhub for iOS

Galhub is an iPhone game library for **Rewrite+** and **AIR**. It combines the `siglus_rs` based Rewrite+ player, including Simplified Chinese and Japanese resource selection, with the native AIR player from the AIR1 port. Each imported game folder launches through its matching engine.

Bring your own complete game files. Rewrite+ Simplified Chinese also requires the matching translation files. Galhub does not include commercial game files, translations, game archives, saves, or signing certificates.

[Build IPA](docs/CI_BUILD.md) · [GitHub Actions](https://github.com/Flygeon/Galhub/actions/workflows/native-candidate.yml) · [Report an issue](https://github.com/Flygeon/Galhub/issues)

## Build and install

The iOS target builds for iPhone ARM64 and declares iOS 14.0 as its minimum. Fork this repository, open **Actions**, enable **Build Galhub (manual)**, then run it with `target = ios`. Enable `upload_candidate` to retain the build files as an Actions artifact. The workflow produces an unsigned IPA.

Download `Galhub-ios-<run number>` from the completed run and extract `Galhub-ios-arm64-unsigned.ipa`. Install it with a signing or sideloading tool available for your device. The bundle identifier remains `org.galport.rewriteplus.candidate` so existing installs can update in place. Back up game saves before updating.

## Import both games

Use **Import** to choose a complete game folder. Galhub copies it into `Files → On My iPhone → Galhub → siglus`. You can also copy folders there yourself, then refresh the library. Keep the original directory structure and all game archives.

Rewrite+ folders are discovered through `Gameexe.dat` and `Scene.pck`. AIR folders are discovered through `AIR.exe` and the core files below. The player reads the other required AIR archives from the same `files` directory.

```text
siglus/
├── Rewrite+/
│   ├── Gameexe.dat
│   ├── Scene.pck
│   ├── Gameexe.chs                 optional Simplified Chinese resources
│   ├── Scene.chs                   optional Simplified Chinese resources
│   ├── g00/                        original .g00 and translated .g01 albums
│   ├── mov/
│   ├── mov_chs/ED00.wmv            optional translated ending movie
│   └── savedata/
└── AIR/
    ├── AIR.exe
    ├── files/
    │   ├── PARAM.PAK
    │   ├── SCRIPT.PAK
    │   ├── SYSSE.PAK
    │   ├── image/
    │   ├── music/
    │   ├── se/
    │   └── voice/
    └── SAVEDATA/
```

If both `Gameexe.chs` and `Scene.chs` exist, a newly imported Rewrite+ game starts in Simplified Chinese. Open the card menu to switch between Simplified Chinese and the Japanese original. AIR has its own language selector in the player.

## Touch and saves

- Tap to advance or choose a branch. AIR exposes its own in-game menu and language selector. Rewrite+ hides the in-game pointer and separates quick taps across engine frames.
- Rewrite+ uses `savedata`. Galhub snapshots existing Rewrite+ saves before the first launch in each supported language. Save snapshots are stored under `Files → On My iPhone → Galhub → RewritePLUS-Backups`.
- AIR uses `SAVEDATA` inside its imported game folder. Rewrite+ and AIR saves remain in their respective game folders.
- Deleting a game card deletes that imported folder and its saves. Keep a backup outside Galhub before deleting a card or reinstalling the app.

## Version and verification

The public build adds AIR to the Rewrite+ iOS library and displays **Galhub** as the app name. The integrated IPA build is version 1.3, build 5. CI checks the iOS ARM64 binary, verifies the bundled engine symbols and license files, and runs synthetic game library and touch tests. These checks do not establish full-game compatibility or replace device testing for AIR.

The macOS and Android workflow targets remain engine probes. The combined Galhub launcher is currently built for iOS.

## Source and licenses

The Rewrite+ engine is fetched from the pinned [`siglus_rs` revision](https://github.com/xmoezzz/siglus_rs/tree/04deac3433ded8b9847eb930cbdcf8249e2e39b5). Galhub applies the Chinese adaptation and the iOS multi-game integration patch during the build. AIR iOS source is in [`ports/air`](ports/air). See the [local build guide](docs/CI_BUILD.md).

- Rewrite+ adapter patches, scripts, and documentation use [MPL-2.0](LICENSE). The upstream `siglus_rs` code retains its MPL-2.0 terms.
- AIR port source retains the GalPort scaffold's [MIT license](ports/air/LICENSE). `stb_vorbis` retains its [MIT notice](licenses/stb_vorbis-MIT.txt).
- Noto Sans CJK SC and JP use [SIL Open Font License 1.1](licenses/Noto-OFL.txt).

Game titles, trademarks, original assets, and translations remain the property of their respective rights holders. The project licenses do not cover those materials.
