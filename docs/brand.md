# KiteTerm 品牌资源

[返回项目首页](../README.md) · [全部文档](README.md)

![KiteTerm 帆形标志、深色底板和四个品牌色](visuals/identity.svg)

KiteTerm 的图形来自一只折叠的**风筝**与终端**命令提示符**的组合。薄荷绿的风筝面指向上方，蓝色折面构成航向，琥珀色短划线像终端光标。标志放在深夜蓝圆角底板上，小尺寸仍能保留三块色面的方向感。

## 颜色

| 用途 | 色值 | 说明 |
| --- | --- | --- |
| 深夜底色 | `#0B1220` | 启动页、图标底板、暗色文档图表的主背景 |
| 面板深蓝 | `#15233B` | 底板渐变与卡片层次 |
| 风筝薄荷绿 | `#56F2CF` | 图标顶部折面、终端提示符、状态强调 |
| 航向蓝 | `#528BFF` | 图标中段折面、连接线和选中状态 |
| 光标琥珀 | `#FFB65C` | 图标底部提示符、等待审批等提醒 |

## 源文件

| 文件 | 用途 |
| --- | --- |
| [`client/assets/icons/icon.svg`](../client/assets/icons/icon.svg) | 三色矢量标志，保留三个独立填充色 |
| [`client/assets/icons/icon.png`](../client/assets/icons/icon.png) | 透明背景标志，用于启动页、应用内 Logo 和 iOS 启动图 |
| [`client/assets/icons/icon_bg.png`](../client/assets/icons/icon_bg.png) | 1024 像素深色底板图标，用于 Linux 打包与通知 |
| [`client/assets/icons/icon_fg.png`](../client/assets/icons/icon_fg.png) | Android 自适应图标前景，已按 16% 安全区缩放 |
| [`client/tool/brand/desktop.png`](../client/tool/brand/desktop.png) | 圆角透明底板桌面图标，macOS 与 Linux 发行包使用 |
| [`client/tool/brand/export.py`](../client/tool/brand/export.py) | 从矢量标志导出各平台资源的脚本，依赖 `resvg-py` 与 Pillow |

文档中的暗色图表由 `docs/visuals/` 下的独立 SVG 组成，配色和图标复用同一套色板。需要调整图表时修改对应 SVG 或重新生成后，检查 Markdown 中的相对路径。

## 重新生成

在 `client/` 目录安装 Python 依赖后依次执行：

```bash
python tool/brand/export.py
dart run tool/sync_app_icons.dart
dart run flutter_native_splash:create
dart run native_splash_screen_cli gen
```

`export.py` 会写出 `icon.png`、`icon_bg.png`、`icon_fg.png`、Android 12 启动图、桌面圆角图、十档 Windows ICO 和 macOS 启动窗口位图；`sync_app_icons.dart` 再同步 Android、iOS、macOS 的启动图标与 Linux 图标副本。改动只有 `icon.svg` 时也建议重新跑完这四步，避免平台资源停留在旧色板。

## 平台对应关系

| 平台 | 图标来源 | 启动屏 |
| --- | --- | --- |
| Windows | `windows/runner/resources/app_icon.ico`（16–256 十档） | `native_splash_screen.yaml`，深色背景加居中标志 |
| macOS | `tool/brand/desktop.png` | `tool/brand/macos-splash.png` 与生成的原生 Swift 配置 |
| Linux | `linux/runner/resources/app_icon.png` | `native_splash_screen.yaml`，GTK 窗口深色背景 |
| Android | `flutter_launcher_icons` 自适应图标与 `res/mipmap-*` | `flutter_native_splash` 生成的 `splash.png`、`android12splash.png` |
| iOS / iPadOS | `Assets.xcassets/AppIcon.appiconset` | `LaunchScreen.storyboard` 深色背景与 `LaunchImage` 三倍图 |

应用包 ID、桌面数据目录、配对协议和已有环境变量为兼容旧安装保留技术值，不随显示名称改变。升级时不需要迁移工作区或重新配对；可见的窗口标题、菜单、安装包名称和文档统一使用 KiteTerm。
