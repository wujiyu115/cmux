# KiteTerm

![KiteTerm · 在同一个工作区管理终端、代码和智能体。支持本地、WSL 和 SSH](docs/visuals/cover.svg)

[下载发行包](https://github.com/wujiyu115/cmux/releases) · [桌面指南](docs/desktop.md) · [手机与平板](docs/mobile.md) · [开发指南](docs/DEVELOPMENT.md) · [全部文档](docs/README.md)

**KiteTerm 是一款可以从手机接着操作的桌面终端工作台。** 在电脑上打开一个仓库，左边让 Pi 修改代码，右边跑测试，旁边就能看 Git 差异。离开电脑后，手机仍能看到同一个终端的输出，处理授权请求，或者发出下一条命令。

## 第一次使用

![在电脑添加项目，打开终端，扫码配对，最后从手机操作同一窗格](docs/visuals/overview.svg)

1. **打开项目。** 新建工作区并添加仓库目录。前端和后端可以放在同一个工作区，也可以分别在不同标签里打开。
2. **选一个入口。** 点击标签栏的「＋」，选「普通终端」就能运行 Shell。要使用 Claude、Codex、Pi、OpenCode 或 OMP，先在对应的运行环境安装 CLI，再从新建标签页选择它。
3. **切换视图。** 选中窗格后按 `Ctrl+Shift+J`，macOS 用 `⌘⇧J`。终端适合操作交互式程序，聊天视图适合阅读长回复、检查工具调用和编写多行消息。[了解聊天进程与终端的关系](docs/chat-mode-design.md)
4. **按需连接手机。** 两台设备接入同一局域网，在电脑「设置 → 设备配对」显示二维码，手机扫码后选择在线窗格。终端和智能体在电脑或远端运行，连接期间请保持桌面端在线。[配对、重连与输入接管](docs/mobile.md#配对与连接)

## 从一个窗格到并行工作

![工作流示意图。主工作树跑测试，Pi 在另一个工作树中修改登录逻辑，手机查看差异并回复](docs/visuals/workspace.svg)

| 想做什么 | 在哪里操作 |
| --- | --- |
| 一边跑服务，一边调试 | [分屏与布局](docs/desktop.md#分屏与布局)提供五种预设，可以最大化当前窗格，随时切回分屏。 |
| 在不同机器上开发 | 选择本机、WSL 发行版或 SSH 主机。文件树、编辑器和终端使用对应的工作目录。 |
| 让几个智能体分别处理改动 | 通过 [Git Worktree](docs/desktop.md#git-worktree) 分开工作目录，在 [Pi 任务图](docs/desktop.md#多智能体任务与任务图) 中安排依赖、分派窗格和查看执行结果。 |
| 找回运行过的命令 | 从[命令日志与历史](docs/desktop.md#命令日志与历史)中查找，或在当前窗格搜索输出。支持 OSC 133 Shell 集成。 |
| 收到审批或完成提醒 | 打开[通知中心](docs/desktop.md#工作区会话与通知)定位对应窗格。可配置系统通知、配对手机通知和 Bark。 |
| 把手机上的截图交给智能体 | 在[移动工作台](docs/mobile.md#从手机上传文件)选取文件，查看上传进度。中断后可续传符合条件的文件。 |

## 安装

从 [GitHub Releases](https://github.com/wujiyu115/cmux/releases) 选择含目标平台附件的版本。iOS 的构建单独发布，其他平台的安装包以各次发布的附件为准。

| 平台 | 文件与使用方式 |
| --- | --- |
| Windows | 运行 `*-windows-setup.exe`，或完整解压 ZIP 后打开 `KiteTerm.exe`。企业分发可选 MSIX。 |
| macOS | 打开 DMG，将 KiteTerm 拖入「应用程序」。首次打开若受阻，确认来源后在「系统设置 → 隐私与安全性」中允许。 |
| Linux | Debian / Ubuntu 使用 `.deb`，也可运行 AppImage。见下方命令。 |
| Android | 按 CPU 架构选择 APK。大多数新机型用 `arm64-v8a`，部分旧设备用 `armeabi-v7a`。仅对可信安装来源授权。 |
| iOS / iPadOS | 下载独立 iOS Release 中的 `.ipa`。**未签名 IPA 需自行签名后安装。** |

<details>
<summary>Linux 安装与卸载命令</summary>

在下载目录中选择一种方式。Debian / Ubuntu 可以让 APT 同时处理依赖。

```bash
sudo apt install ./*-linux.deb
```

卸载时运行 `sudo apt remove teampilot`，以实际包名为准。

```bash
chmod +x ./*-linux.AppImage
./*-linux.AppImage
```

AppImage 需要 FUSE。Ubuntu 22.04 可安装 `libfuse2`，桌面菜单集成可使用 [AppImageLauncher](https://github.com/TheAssassin/AppImageLauncher)。

</details>

## 从源码构建

```bash
git clone --recurse-submodules https://github.com/wujiyu115/cmux.git
cd cmux/client
flutter pub get
dart run tool/sync_bundled_google_fonts.dart
dart run native_splash_screen_cli gen
```

编译前请按[开发指南](docs/DEVELOPMENT.md)安装 Flutter、Rust 和目标平台工具链。终端由 [flutter_alacritty](https://github.com/wujiyu115/flutter_alacritty) 和 Alacritty 驱动，本机 PTY 使用 `flutter_pty_new`，SSH 使用 `dartssh2`。

[工作区存储布局](docs/workspace-storage-layout.md) · [聊天与智能体开发进度](docs/chat-progress.md) · [贡献约定](AGENTS.md) · [品牌资源与图标生成](docs/brand.md)

## 社区与许可

项目派生自 [hhoao/teampilot](https://github.com/hhoao/teampilot/)，遵循 [GNU AGPL v3.0](LICENSE)。文件图标来自 Philipp Kief 和 material-extensions 的 [Material Icon Theme](https://github.com/material-extensions/vscode-material-icon-theme)，采用 MIT 许可。

[提交问题](https://github.com/wujiyu115/cmux/issues) · [Discord 频道](https://discord.com/channels/1518523215767666719/1518523216912449669) · QQ 群 `1016450915`
