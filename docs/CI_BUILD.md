# 从源码构建 Rewrite+ for iOS

[返回使用说明](../README.md) · [工作流](../.github/workflows/native-candidate.yml) · [实机记录表](DEVICE_ACCEPTANCE.md)

本仓库维护上游引擎的增量补丁和构建脚本。编译过程只用公开依赖与合成测试数据，无需游戏文件、开发者证书或仓库密钥。

## 使用 GitHub Actions

1. Fork 仓库，进入自己仓库的 **Actions → Build Rewrite+ (manual)**。如果工作流未启用，先在 Actions 页面启用它。
2. 点击 **Run workflow**，选择 `main` 和 `target = ios`。勾选 `upload_candidate` 才会保存可下载的产物，默认关闭。工作流仅接受手动触发，仓库内容权限为只读。
3. 打开运行详情。`ios engine probe` 负责编译和检查 IPA，`Build local resource checker for Windows` 独立构建离线检查工具。其余平台没有选中时会跳过对应构建步骤。
4. 在 **Artifacts** 中下载 `RewritePLUS-ios-<运行编号>`，解压后在产物目录执行 `shasum -a 256 -c SHA256SUMS`。工作流设置的保存期为 7 天。若上传失败，请检查该步骤的日志和账户存储额度，也可在本地构建。

需要自行验证游戏资源时，可在 Windows 上使用另一个产物中的 `check_resources.exe <游戏目录副本>`。只在本地用隔离副本运行。统计结果不能代替真机游玩验证。

## 在 Mac 上构建

使用 Apple Silicon Mac、完整 Xcode 及 iOS SDK、Git、Homebrew、rustup 和 Python 3.11 或更高版本。`setup.sh` 使用 Homebrew 安装 XcodeGen，并通过 rustup 安装锁文件指定的 Rust 和目标平台。运行前确认 `python3` 指向所需版本。

```bash
git clone https://github.com/Flygeon/RewritePLUS-iOS.git
cd RewritePLUS-iOS
workdir="$(mktemp -d)"
python3 scripts/ci/fetch_engine.py --dest "$workdir/engine"
python3 scripts/ci/apply_ios.py "$workdir/engine"
bash scripts/ci/setup.sh ios
bash scripts/ci/build.sh ios "$workdir/engine" "$workdir/out"
python3 scripts/ci/record_result.py ios success "$workdir/out"
(cd "$workdir/out" && shasum -a 256 -c SHA256SUMS)
open "$workdir/out"
```

逐行运行，任一步失败就先处理错误。只有构建脚本成功后才执行 `record_result.py ios success`。再次构建请创建新的临时目录。若只想阅读应用补丁后的源码，完成 `apply_ios.py` 即可，源码位于 `$workdir/engine`。

## 依赖和校验

- [引擎锁文件](../config/native-candidate.lock.json)记录 `siglus_rs` 的提交、归档地址和 SHA-256。`fetch_engine.py` 验证归档，解压时排除上游的默认字体。需要离线使用已有归档时，在这一步加 `--archive /path/to/source.zip`。
- [适配锁文件](../config/ios-chinese.lock.json)记录[补丁](../patches/ios-chinese-resources.patch)、Noto 字体和许可的摘要。`apply_ios.py` 在应用补丁之前检查上游版本、补丁和字体。日文回退使用 Noto Sans CJK JP，中文模式优先使用 Noto Sans CJK SC。已缓存两款原始 OTF 和 `LICENSE` 时可加 `--local-fonts /path/to/fonts`。
- iOS 构建运行配置解析、资源选择、图集解码、中文字形、游戏库迁移、备份和触控测试。然后使用 Cargo 的 `--locked` 模式、XcodeGen 和 Xcode 生成真机包，并检查架构、版本、文档共享和内嵌字体。运行环境和工具版本记录在 `toolchain.txt`。
- `result.json` 记录本次任务实际执行的阶段，`artifact-inspection.json` 记录包检查结果。`NOT_RUN` 表示该阶段未在本次任务中执行。签名、真机功能、性能和正式发布资格需要独立验证。

## 产物与平台

| 目标 | 构建成功后的文件 | 范围 |
| --- | --- | --- |
| `ios` | `RewritePLUS-CHS-1.2-ios-arm64-unsigned.ipa` | 1.2（Build 4），iPhoneOS ARM64，中文和日文资源选择，未签名 |
| `macos` | `RewritePLUS-engine-macos-arm64-unsigned.app.zip` | ARM64 引擎测试包，未验证中文适配 |
| `android` | `RewritePLUS-engine-android-arm64-unsigned.apk` | ARM64 引擎测试包，未签名，未验证中文适配 |

`all` 会选择三个目标。macOS 和 Android 只安装 Noto 日文回退字体，不应用 iOS 补丁。`game.toml` 保留了 GalPort 的项目描述与模板配置，实际集成以构建脚本和实机结果为准。

iOS 的应用标识为 `org.galport.rewriteplus.candidate`。脚本关闭 Xcode 签名。签名工具可能更改应用标识或数据容器，升级前请备份 `savedata`。字体变更后请着重检查日文换行、标点、菜单布局和对白裁切。

## 贡献代码

请只提交适配文件。不要上传原版游戏、汉化数据、存档、签名材料、设备标识或原始日志。更新补丁后同步更新适配锁文件。可在仓库根目录用以下命令导出白名单内的源码和新清单，目标目录须尚不存在。

```bash
python3 scripts/ci/prepare_upload.py --dest ../rewriteplus-export
cp ../rewriteplus-export/UPLOAD_MANIFEST.json ./UPLOAD_MANIFEST.json
git diff --check
```
