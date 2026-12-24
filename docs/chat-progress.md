# TeamPilot 聊天与智能体开发进度

本表按原待办顺序跟踪，最后一组拆成自动化和内容管理两项。基线为 `54dfce56` 和工作区已有的 Codex 原生实现。协议细节见[聊天模式设计](chat-mode-design.md)。

**如何使用**　点击终端工具栏的机器人图标，选择对应智能体的「终端」或「原生聊天」，再点击启动。展开「智能体看板」可搜索和操作当前工作区已经打开的原生会话。普通新窗口与分屏仍遵循「设置 → 会话」的默认模式。

**状态口径**　已验证表示下面列出的行为通过了对应测试。模拟协议、真实 CLI 和实机验证分开记录。部分完成表示还有明确缺口。每次推进后同步更新状态、证据与剩余项。

## 进度表

| 顺序 | 优先级 | 功能 | 状态 | 使用入口和验收结果 |
|---|---|---|---|---|
| 01 | P0 | Claude 原生聊天 | 已验证 | 新会话、流式收发、工具结果、单次审批、停止、模型及命令列表 |
| 02 | P0 | OpenCode、OMP 原生 ACP | 已验证 | 独立创建会话，处理文本和工具更新、单次权限、取消 |
| 03 | P0 | 历史列表、搜索与恢复 | 已验证 | 聊天工具栏「恢复 CLI 会话」可切换当前目录或所有工作区，按工作区、目录、标题、会话 ID、CLI 和近期正文搜索，选择后在新窗格继续 |
| 04 | P0 | 图片和文件附件 | 已验证 | 原生输入框支持多选、追加和逐个移除。桌面端可粘贴截图，或从文件管理器和工作区文件树拖入文件。发送被拒时保留草稿 |
| 05 | P1 | Markdown 与消息操作 | 已验证 | 回复与代码块可单独复制。支持引用、编辑为新消息、重发文字、快捷键调出上一条输入。代码块有基础词法高亮和横向滚动 |
| 06 | P1 | 推理深度与用量 | 已验证 | Codex 和 Pi 根据协议显示可用级别、Token 总量和上下文占比 |
| 07 | P1 | 各智能体独立启动偏好 | 已验证 | 启动器为五种智能体分别记忆终端或原生聊天，不改已有窗格 |
| 08 | P1 | Codex 斜杠命令与历史线程 | 已验证 | 命令菜单提供 `/review` 和 `/compact`，从原生 Codex 选择同类历史会执行 `thread/resume` |
| 09 | P1 | SSH 原生聊天 | 模拟通道验证 | 断线自动重试和手动重连。恢复原会话，拒绝过期通道的数据，不重发中断的输入。真实 SSH 主机待验证 |
| 10 | P2 | 多智能体看板与并行任务 | 已验证 | 勾选多个空闲会话分派任务，查看状态和最新回复，可停止或进入窗格 |
| 11 | P2 | 跨 CLI 会话库、账号与用量 | 同一运行目标内已验证 | 检索历史正文，可手动建立和清除本机离线索引。选择本机 Claude、Pi、Codex 具名配置并在新窗格切换。看板按目标、CLI 和配置汇总已打开的原生会话用量 |
| 12 | P2 | 自动化任务 | 已验证 | 看板配置重复任务，可选重启后恢复。支持暂停、继续、移除，会话内保留最近 20 次状态、回复摘要或错误，区分忙碌跳过和执行失败 |
| 13 | P2 | 技能目录与 Artifacts | 已验证 | 浏览 `anthropics/skills`、导入本地 Markdown、审阅和移除技能，预览、复制或导出最新回复 |

## 验证证据

| 项目 | 证据 | 覆盖范围 |
|---|---|---|
| 01、02 | `client/test/services/chat/native_agents_test.dart` | 模拟流式替换、工具、停止、过期审批、ACP 会话归属和单次授权。Windows Claude Code 2.1.292 实际连接本机模拟 Messages 服务并完成收发。Windows OpenCode 和 OMP 实际完成 ACP 初始化及 `session/new` |
| 03 | `chat_transcript_session_test.dart`、`workspace_terminal_resume_menu_test.dart` | 固定读取所选历史文件，同目录重复提问不重绑。搜索后返回正确记录 |
| 04 | `native_agents_test.dart`、`codex_rpc_chat_test.dart`、`pi_rpc_chat_test.dart`、`chat_attachments_test.dart` | 模拟 Claude、Codex、Pi、ACP 多图片消息、图文混发、容量和路径校验、无图片能力时整批拒收。320px 窄屏测试覆盖追加、取消、移除和失败后重试 |
| 04 | `chat_attachment_input_test.dart` | 模拟剪贴板、系统文件拖放回调和文件树拖放。覆盖选区替换、图片预览、拒收整批、切换窗格、后台标签隔离和终端聊天 |
| 05 | `chat_transcript_pane_test.dart` | 320px 窄屏复制原代码 |
| 06、08 | `codex_rpc_chat_test.dart`、`native_agents_test.dart`、`client/test/integration/codex_rpc_chat_integration_test.dart` | 模型与推理级别匹配，区分总量与当轮上下文，模拟恢复、评审与压缩，真实 Codex 进程连接本机模拟服务 |
| 07、09 | `pane_mode_test.dart`、`native_agents_test.dart` | 偏好保存及旧配置回退，SSH 目录引号、字节流转换、握手、断线和释放 |
| 10、11、12 | `native_agents_test.dart`、`agent_board_test.dart` | 独立会话并发、拒绝忙碌与失效实例、配置目录隔离、搜索、模拟时钟下的跳过与暂停恢复 |
| 11 | `agent_library_test.dart`、`agent_cli_sessions_test.dart` | 按配置隔离会话目录，缺失时不回退。历史正文检索只使用可见用户与助手消息，取消或读取失败均有覆盖。重复打开同一线程按最高累计值计一次 |
| 13 | `agent_board_test.dart`、`native_agents_test.dart` | 复制时只包含所选回复、技能保存与删除、拒绝非法目录名和超大内容。公开目录 API 和一个示例 `SKILL.md` 通过 HTTP 可达性检查 |

## 使用边界与后续验证

- **设备和环境**　MuMu Android 15 模拟器已验证配对和终端聊天文本收发。真实手机、配对端原生多附件及真实 SSH 主机尚未实测。SSH 目标需支持 POSIX shell 和非交互 PATH。WSL 需在目标发行版内安装对应 CLI。当前 Ubuntu 的默认 Codex 指向 Windows npm 安装，先前收发验证使用临时 Linux 版本。未使用付费模型验证图片理解或真实审批操作。
- **历史和账号**　具名配置只对新建的本机窗格生效。首次在同名终端使用 CLI 自身的登录流程。配置目录由 `CODEX_HOME`、`CLAUDE_CONFIG_DIR` 或 `PI_CODING_AGENT_DIR` 指定，实际身份也可能受系统钥匙串或环境变量影响。具名配置只扫描对应 CLI 的配置目录，不读取默认配置的历史。聊天历史可扩展到当前运行目标和配置下的所有工作区。按回车或点击「搜索近期消息正文」，每个会话最多读取最近 4 MiB。各 CLI 保留近期会话发现上限，例如 Codex 只扫描最新三个有记录的日期目录。用量只汇总已打开的原生会话中 CLI 报告的 Token，不能用来核对账单。离线索引仅保存手动选定范围内的可见消息。运行中账号热切换未支持。
- **消息能力**　每条消息可附加最多 8 个文件，合计不超过 2 MiB，每个 UTF-8 文本文件限 128 KiB。ACP 根据握手能力开放图片，最终仍需模型支持。二进制文档和全部 CLI 内置命令尚未覆盖。代码块超过 32000 字符时保留纯文本显示，外部图片不自动加载。
- **并行和调度**　多个窗格可以共享同一目录。需要隔离文件修改时先创建各自的 worktree。重复任务每个窗格一个，间隔 1 至 10080 分钟，首次在一个间隔后执行，忙碌和等待确认时跳过。主动关闭窗格会删除对应任务。勾选「重启后恢复定时任务」后，重新启动应用会按原配置创建专用新会话，保留暂停状态，沿原时间间隔调度。应用关闭时不执行，重启不补跑。
- **技能与分享**　目录只保存用户审阅后的 Markdown 指令，插入任务后仍需主动运行。不会安装脚本、依赖或关联资源。分享采用复制和 Markdown 文件导出，未接入托管链接。

## 2026-12-25 重连、调度恢复、消息操作与离线检索

全量非集成测试 3,566 项通过，真实 Codex 回环集成测试 2 项通过。静态分析为 0 个错误、23 条警告和 39 条提示。Windows Debug 构建通过，已核对调试包包含四项功能。未手动操作用户桌面实例，本轮未在实体手机或真实 SSH 主机上验证。

- `native_agents_test.dart` 模拟 SSH 断线和通道恢复。测试检查 Codex 线程、过期响应、Pi 身份不匹配、ACP 加载能力以及 Claude 和 Pi 启动参数。`codex_rpc_chat_integration_test.dart` 另用真实 Codex、隔离配置和本地模型响应，在第二个进程中恢复原线程并核对回复。
- `agent_schedule_restore_test.dart` 从测试偏好存储重建工作区窗格，验证暂停状态、重启恢复、避免重复和主动关闭后的清理。该测试模拟 SSH 连接，不会向外部模型提交任务。
- `chat_transcript_pane_test.dart` 验证编辑为新消息、快捷键、引用、重发及草稿保护。重发只使用消息中可见的文本，不会重新读取图片或原文件。
- `chat_history_index_test.dart` 用模拟 CLI 存储和真实 SQLite 文件验证跨日期检索、取消、重新打开、目标和账号隔离、排除工具参数以及清除操作。手动重建后才能在本机离线查正文，继续对话需要原 CLI 与会话仍可用。

## 2026-12-25 跨工作区历史搜索

- 打开聊天工具栏的「恢复 CLI 会话」，选择「所有工作区」。默认仍在当前目录查找。搜索范围包括同一运行目标上的工作区文件夹和同一配置已打开的窗格目录。选择结果会在当前工作区新建窗格，以命中目录为工作目录，不改动原会话。
- `chat_history_scope_test.dart` 和 `workspace_terminal_resume_menu_test.dart` 覆盖多目录去重、Windows 和 WSL 路径、配置隔离、Codex 扫描复用、跨 CLI 正文片段、取消和恢复目录。列表加载期间可先按回车，目录扫描完成后自动查找正文。修改关键词或切换范围会取消上次的正文搜索。
- 专项测试 123 项通过，全量非集成测试 3,558 项通过。静态分析为 0 个错误、23 条警告、39 条提示。Windows Debug 构建成功，已核对调试包包含跨工作区搜索代码。使用模拟存储验证搜索和选择，尚未手动在真实 SSH 或 WSL 环境中恢复历史会话。

## 2026-12-24 截图粘贴与文件拖放

- 在支持图片的原生聊天输入框里按 `Ctrl+V`（macOS 用 `⌘V`）或右键选择「粘贴」。拖放可使用整个聊天窗格。附件进入草稿后可预览、移除，再点发送。普通文本照常替换选区，剪贴板里的路径文字不会触发文件读取。
- 聊天、配对服务和引导页专项测试 372 项通过，全量非集成测试 3,553 项通过。Windows Debug 构建成功，已检查调试包包含新代码和剪贴板、拖放插件。跨平台快捷键测试在 Flutter 组件测试中模拟，尚未在各桌面系统手动操作剪贴板和文件管理器，也未实测远程文件树拖放。

## 2026-12-24 多附件与配对回归结果

- Android x64 调试包在 MuMu 1280×720 横屏首次启动时，引导页底部原本溢出 22 像素。改为给底部按钮预留实际高度，内容区使用剩余空间。重装后同尺寸下可完成引导。`onboarding_wizard_test.dart` 覆盖可用区域为 640×336 逻辑像素时的按钮可见性和点击。
- 使用 `tool/pair_host_probe.dart` 作为隔离宿主，通过回环深链配对，进入 `probe-chat`，回车提交文本，确认宿主会话文件写入及模拟器收到脚本回复。未调用外部模型。离线 Android 构建通过临时 Gradle 初始化脚本将 `androidx.test:runner:1.2+` 解析到本机缓存的 `1.2.0`，未修改项目依赖配置。
- 聊天、配对服务和引导页专项测试 361 项通过。Windows 上真实 Codex app-server 连接本机模拟 Responses 服务，两项集成测试通过。覆盖纯文本流式回复和两张 PNG 加一个文本文件的同轮发送，检查服务收到的图片顺序和内容、会话里的文本及回复去重。
- 全量非集成测试 3,542 项通过，包含上述专项。首轮发现 Pi 安装路径测试固定匹配默认目录和正斜杠，已改为按当前 Pi、OMP 配置和平台核对完整路径，安装逻辑未改动。
- `flutter analyze` 为 0 个错误、23 条警告、39 条提示，与之前的基线一致。`git diff --check` 通过。

## 2026-12-16 回归结果

- 聊天、会话目录、看板、配对协议和窗格专项共 231 项通过。全量非集成测试 3,535 项全部通过，包含这些专项测试。
- Windows Codex app-server 回环集成测试 1 项通过，实际执行了启动、流式回复和最终消息去重。Claude Code 单独使用本机模拟 Messages 服务完成流式收发。
- `flutter analyze` 结果为 0 个错误、23 条警告、39 条提示，与修改前基线数量相同。`git diff --check` 通过。
- 在 Windows 上并发执行多个 Flutter 测试曾引发原生 DLL 复制冲突和 Codex 握手超时。最终全量和独立集成测试按顺序运行，保留原有断言和超时。

## 回归命令

从 `client/` 运行。Windows 上若宿主预设了 `TERM_PROGRAM` 和 `VTE_VERSION`，仅在测试子进程清空它们，以验证默认终端环境。

```sh
flutter analyze --no-pub --no-fatal-infos --no-fatal-warnings
flutter test --no-pub test/services/chat test/pages/home_workspace/workspace/chat test/services/pairing test/pages/onboarding
flutter test --no-pub --exclude-tags integration --reporter expanded
flutter test --no-pub test/integration/codex_rpc_chat_integration_test.dart --reporter expanded
```
