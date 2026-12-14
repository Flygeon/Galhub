# Rewrite+ for iOS

在 iPhone 上用同一份《Rewrite+》游戏目录游玩简体中文版和日文原版。项目基于 [siglus_rs](https://github.com/xmoezzz/siglus_rs)，提供中文游戏库、资源选择、触控适配和未签名 IPA 的构建脚本。

**需要自备完整的原版游戏文件。** 游玩简体中文版还需要与原版匹配的汉化资源。仓库和构建包均不附带游戏本体、汉化内容、存档或签名证书。

[构建 IPA](docs/CI_BUILD.md) · [查看构建记录](https://github.com/Flygeon/RewritePLUS-iOS/actions/workflows/native-candidate.yml) · [反馈问题](https://github.com/Flygeon/RewritePLUS-iOS/issues)

## 获取和安装

目标为 **iPhone ARM64，最低系统版本为 iOS 14.0**。仓库提供源码和手动构建流程。没有 Mac 也可以在自己的 GitHub 仓库中构建。

1. Fork 本仓库，在自己的 **Actions** 页面启用工作流，选择 **Build Rewrite+ (manual)**。
2. 点击 **Run workflow**，选择 `target = ios`，勾选 `upload_candidate`，再开始构建。默认只做构建检查，不保存安装包。
3. 在成功运行的 **Artifacts** 区域下载 `RewritePLUS-ios-<运行编号>`，解压后取出 `RewritePLUS-CHS-1.2-ios-arm64-unsigned.ipa`。同页的 `local-checker` 是 Windows 检查工具。
4. 使用适合你设备的签名或安装工具安装 IPA，打开 **Rewrite+**。从旧版升级前，先把游戏目录里的 `savedata` 复制到应用目录之外，再尝试原位更新。**请勿先卸载旧版。**

## 导入游戏

在首页点「导入游戏」，选择已经解压好的**整个游戏文件夹**。应用会复制一份到本地，请预留足够空间。如果已用「文件」App 手动放到「我的 iPhone → Rewrite+ → siglus」下，回到游戏库点击刷新即可。重复导入会新增一份副本。

下面只列出与语言选择和存档有关的文件。请保留原有音频、视频和其他子目录。

```text
siglus/
└── Rewrite+/                 游戏文件夹，名称可自定
    ├── Gameexe.dat           原版配置
    ├── Scene.pck             原版剧本
    ├── Gameexe.chs           简体中文配置
    ├── Scene.chs             简体中文剧本
    ├── g00/                  原版 .g00 与汉化包中的同名 .g01
    ├── mov/                  原版视频
    ├── mov_chs/ED00.wmv      中文字幕视频（如有）
    └── savedata/             已有存档（如有）
```

两份 `.chs` 文件齐全且非空时，新导入的游戏默认选择简体中文。已有游戏会保留上次的选择。点游戏卡片右下角的 **「…」→「游戏语言」→「简体中文」或「日文原版」**，再点封面启动。

## 触控与存档

- 轻点推进剧情或选择按钮，按住并滑动可调节音量。游戏隐藏鼠标光标，连续轻点会分帧处理，轻微抖动仍按落指位置判定。两侧黑边不响应点击。
- 中日文共用同一份 `savedata`。有中文资源时，每种语言首次启动前，应用会把已有存档复制到「我的 iPhone → Rewrite+ → RewritePLUS-Backups」。复制失败会暂停启动。这份快照不会随进度自动更新。
- 切换语言前请保留独立备份，先用空槽测试。恢复时完全退出应用，另存当前 `savedata`，再把选中的快照文件夹复制回游戏目录并改名为 `savedata`。游戏库中的「删除游戏」会同时删除游戏目录及其存档。

## 常见问题

| 现象 | 可以先检查什么 |
| --- | --- |
| 刷新后没有游戏卡片 | 确认已解压，`Gameexe.dat` 和 `Scene.pck` 位于同一游戏目录。避免把游戏嵌套在多层文件夹内。 |
| 选不了简体中文 | 检查 `Gameexe.chs` 和 `Scene.chs` 是否都在原版文件旁边且不为空，补齐后刷新。不要给日文文件改扩展名。 |
| 对白是中文，部分菜单仍是日文 | 中文模式优先读取 `g00` 下同名的 `.g01` 图集。缺少对应图集时会沿用原图。 |
| 升级后看不到进度 | 先刷新游戏库，确认打开的是原来的文件夹。重复导入的副本可能带有数字后缀。 |

## 版本与验证范围

1.2（Build 3）已有 iPhone 用户反馈可以正常游玩。公开源码对应 **1.2（Build 4）**，沿用同一份中文和触控补丁，默认日文字体改为 Noto Sans CJK JP。这个构建仍需单独确认真机排版、跨语言读档和完整路线。最低部署版本不代表每款设备都经过测试。

中文适配针对 iOS。仓库保留 macOS 和 Android 的引擎构建选项，尚未验证这两个平台的中文游玩体验。欢迎按[实机记录表](docs/DEVICE_ACCEPTANCE.md)反馈问题，写明构建号、系统版本和复现步骤即可，请勿上传游戏文件或个人存档。

## 源码与许可

构建脚本下载[固定版本的引擎](https://github.com/xmoezzz/siglus_rs/tree/04deac3433ded8b9847eb930cbdcf8249e2e39b5)，校验摘要后应用 [Rust 和 Swift 补丁](patches/ios-chinese-resources.patch)。[本地构建说明](docs/CI_BUILD.md)包含还原完整工作目录、测试和核对产物的方法。

- 本项目原创适配代码、脚本及文档采用 [MPL-2.0](LICENSE)。上游 [siglus_rs](https://github.com/xmoezzz/siglus_rs) 的代码沿用其 MPL-2.0 许可。
- 工程模板来自 [GalPort](https://github.com/pcg562240/GalPort)，保留其 [MIT 许可与版权声明](licenses/GalPort-MIT.txt)。
- [Noto Sans CJK SC / JP](https://github.com/notofonts/noto-cjk) 使用 [SIL Open Font License 1.1](licenses/Noto-OFL.txt)。字体版权归 Adobe 等相应权利人所有。

本项目是非官方适配。游戏名称、商标、原作素材与汉化内容归各自权利人所有，项目的开源许可不涵盖这些内容。
