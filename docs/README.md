# KiteTerm 文档

[返回项目首页](../README.md) · [下载安装](../README.md#安装) · [品牌资源](brand.md)

![从桌面、移动、开发与性能排查四个方向查找文档](visuals/library.svg)

## 使用 KiteTerm

| 你想完成的事 | 从这里开始 |
| --- | --- |
| 在一个窗口并排跑服务和测试 | [桌面指南](desktop.md) · [分屏和快捷键](desktop.md#分屏与布局) · [终端主题](desktop.md#终端主题) |
| 让 Pi 在独立分支上修改文件 | [Git 工作树](desktop.md#git-worktree) · [多智能体任务与任务图](desktop.md#多智能体任务与任务图) |
| 从手机继续操作电脑上的终端 | [配对与重连](mobile.md#配对与连接) · [镜像与接管](mobile.md#镜像与接管) · [手机工作台](mobile.md#手机工作台) |
| 发送照片、文件或语音 | [从手机上传文件](mobile.md#从手机上传文件) · [语音输入](mobile.md#语音输入) |

## 构建与维护

| 主题 | 文档 |
| --- | --- |
| 环境与发行 | [开发指南](DEVELOPMENT.md) · [Linux 打包](../client/linux/packaging/README.md) · [图标与启动屏](brand.md) |
| 代码与架构 | [仓库约定](../AGENTS.md) · [代码质量](CODE_QUALITY.md) · [工作区存储布局](workspace-storage-layout.md) |
| 聊天与智能体 | [窗格与进程](chat-mode-design.md) · [功能进度和验证记录](chat-progress.md) · [Orca 对标与集成记录](orca-integration-plan.md) |
| 视觉设计方案 | [字号与界面缩放](font-size-model.md) · [颜色主题模型](theme-model.md) |
| 调试与性能 | [排查步骤](DEBUGGING.md) · [渐进绘制](PERFORMANCE.md) · [分析 DevTools 快照](PERFORMANCE_ANALYSIS.md) |
| WSL | [终端启动超时](wsl-terminal-startup-stall.md) · [中继空转](wsl-relay-cpu-spin.md) · [常驻文件系统助手提案](wsl-fs-helper-design.md) |

## 设计档案

以下文档记录当时的设计决策和实施步骤。当前操作方式见上方的使用指南。

| 功能 | 设计 | 实施计划 |
| --- | --- | --- |
| 终端快捷工具栏 | [设计](superpowers/specs/2026-08-01-mobile-toolbar-design.md) | [计划](superpowers/plans/2026-08-01-mobile-toolbar.md) |
| 多行文本面板 | [设计](superpowers/specs/2026-08-01-mobile-composer-design.md) | [计划](superpowers/plans/2026-08-01-mobile-composer.md) |
| 语音输入 | [设计](superpowers/specs/2026-08-02-mobile-voice-input-design.md) | [计划](superpowers/plans/2026-08-02-mobile-voice-input.md) |
| 配对文件传输 | [设计](superpowers/specs/2026-08-02-pairing-file-transfer-design.md) | [计划](superpowers/plans/2026-08-02-pairing-file-transfer.md) |
| 工作区状态标识 | [设计](superpowers/specs/2026-08-27-workspace-nav-agent-status-design.md) | — |
| 快速打开 | [设计](superpowers/specs/2026-08-28-quick-open-design.md) | [计划](superpowers/plans/2026-08-28-quick-open.md) |
| 索引与忽略规则 | [设计](superpowers/specs/2026-08-28-quick-open-gitignore-design.md) | [计划](superpowers/plans/2026-08-28-quick-open-gitignore.md) |
