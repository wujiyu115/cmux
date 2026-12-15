# Chat mode / terminal mode

日期：2026-11 ｜ 参考实现：[stablyai/orca](https://github.com/stablyai/orca) `main`（MIT，仅静态阅读源码 + 官方文档，未运行）

本文说明 Orca 的两类聊天和 TeamPilot 的实现。默认使用终端承载的聊天。本机与 WSL 可通过 `pi --mode rpc` 启用 Pi 原生聊天。

---

## 1. Orca 有两种 chat，不要混为一谈

读 `src/main/native-chat/`（675 个非测试文件）、`src/main/acp/`（168）、`mobile/src/session/native-chat/`，以及 `docs/site/content/docs/agents/native-chat.mdx` 后可以确认：orca 的 "Chat UI" 是两条完全不同的技术路线，UI 长得一样。

### 1.1 结构化 chat（structured / native chat）

不走终端。UI 是 agent 协议的**原生客户端**，每套 CLI 一个适配层：

| CLI | 通道 | 证据（orca 源码路径） |
|---|---|---|
| Claude | Agent SDK 控制协议（`control_request` / `can_use_tool` / 流式 message） | `src/main/claude/claude-agent-sdk-control-requests.ts`、`claude-child-tool-queries.ts` |
| Codex | `codex app-server` JSON-RPC（`session/new`、`turn/*`、通知流） | `src/main/codex/app-server/codex-app-server-*.ts` |
| Grok / opencode / Antigravity / omp | ACP（Agent Client Protocol）+ 各自 dialect | `src/main/acp/acp-dialects/{grok,opencode,omp,antigravity}-dialect.ts` |

官方文档原话：结构化 chat「communicates directly with the agent rather than displaying a terminal session」。代价是这类 tab **没有**就地切回终端的视图——要换形态只能 `Continue with Terminal Agent` 复制出另一个会话。另外每套 CLI 都要维护 model 目录、session option、slash command、permission 卡片、用量、审批……这就是 1900+ 文件的原因（`agent-model-catalog/` 一个目录就 30+ 文件）。

### 1.2 终端承载的 chat（terminal-backed chat）

终端里照常跑 agent CLI，chat 只是**同一进程的另一种呈现**：

- 官方文档：「A terminal-backed chat is a view over a running terminal agent, so switching it does not create a new session」；`Show terminal` / `Ctrl+Shift+J` 来回切；`Continue in Chat UI` 把已有终端会话「shows that same terminal session as a transcript」。
- 会话内容从**CLI 自己写的会话库**取（`~/.claude/projects/…/*.jsonl`、`~/.codex/sessions/…/rollout-*.jsonl`），不是抓 PTY 字节流——orca 有专门的 `config/scripts/diagnostics/terminal-transcripts/capture-agent-pty-transcript.mjs` 说明他们确实验证过 PTY 路线但没走它。
- 手机端：`mobile/src/session/native-chat/transcript/*` 一整套行渲染（`MobileNativeChatProse`、`…ToolPairing…`、`…ReasoningRow`、`…NoticeRow`），RPC golden 里直接有 `session-create-terminal-agent-launched-as-chat.json`、`matrix-session.native-chat-page-nativechat.*` —— 也就是**模式是 session 的线上属性**，手机据此决定画终端还是画对话。

### 1.3 和设置的关系

Orca 里 `Settings → Agents` 每个 agent 一行 `Chat | CLI`，决定**新会话**用哪种形态；已存在的会话保持原形态（「changing an agent's Chat or CLI choice does not convert existing sessions」）。你截图里那句「Chat UI 已开启 / 新智能体默认以聊天模式启动」就是这条。

TeamPilot 抄的是同一条语义，只是作用在 pane 上：`设置 → 会话 → 新窗口默认模式` + `聊天模式的启动命令`，新窗口/分屏按它创建，已开着的窗口不受影响（§3.1）。

---

## 2. TeamPilot 的两条聊天路径

### 2.1 终端承载

普通命令（`pi`、`claude`、`codex`、`opencode` 等）交给窗格的 shell。消息写入同一个 PTY，聊天视图读取 CLI 已保存的会话。可以在工具栏中切换终端和聊天，审批与模型选择沿用 CLI 界面。停止按钮向当前 CLI 发送中断按键，能否停止取决于该 CLI 的响应。

### 2.2 Pi 原生聊天

在「设置 → 会话」把新窗口默认模式设为聊天，启动命令填写 `pi --mode rpc`，再新建窗口。仅这个完整命令会开启原生模式。本机从 PATH 启动 Pi，WSL 在目标发行版和窗格的工作目录下启动。SSH 尚未接入原生模式。连接失败后不会把聊天输入转发给 shell。

`PiRpcChat` 在首次查看时打开专用的 JSONL 管道。窗格保留独立的交互式 shell，切换到终端可以手动处理其他工作。关闭窗格会关闭 Pi 管道并回收进程。

- `get_state`、`get_available_models`、`get_commands` 读取当前模型、模型列表和扩展、模板、技能提供的斜杠命令。选择命令后可继续输入参数。`set_model` 只接受 Pi 返回的模型。
- `message_update` 的片段在约 32 毫秒内合并刷新。`message_end` 替换临时内容。`abort` 取消生成。
- `extension_ui_request` 的确认、选项、输入和编辑请求按顺序显示。只有当前请求的 ID 可以提交答复，用户必须明确确认。界面仅呈现 Pi 扩展实际发出的请求。

---

## 3. 设计

### 3.1 模式是创建时的选项（历史：曾经是视图开关）

模式在 **pane 创建时**决定，之后不再改变（`PaneMode`）：

| 模式 | 是什么 | 创建时做什么 |
|---|---|---|
| `terminal` | 普通交互 shell | 什么也不敲 |
| `chat` | 打开对话 | 普通命令写入 PTY，Pi 原生模式单独建立 RPC 连接 |

- 设置来源：`SessionPreferences.newPaneMode` + `SessionPreferences.chatAgentCommand`（设置 → 会话）。新窗口（工作区 shell 标签、新建终端、分屏）都按它创建。
- `WorkspaceTerminalSessionOps.startChatAgent` 仅负责发送普通启动命令。原生启动命令由 `PiRpcChat` 单独处理。
- 工具条切换当前 `view`，不修改创建时的 `mode`，不会重启程序。普通终端中的智能体也能切到对话视图。
- 不落盘：`notification`/`working directory` 那套 pane 事实本来就不持久化，模式跟着 pane 的生命周期走；重开工作区就是新建 pane，重新按设置来。
- `ChatTranscriptRegistry` 按窗格 ID 保存读取任务。配对协议 `session.list` / `chat.read` 的 `mode` 来自 `WorkspaceTerminalEntry.view`。

### 3.2 会话文件怎么定位

`ChatTranscriptSession`（`lib/services/chat/chat_transcript_session.dart`）：

1. 用 pane 的 cwd（OSC 7 优先，WSL 走 `windowsPathToWsl` 还原成 `/home/...`；见 `paneSessionDirectory`）+ 该 pane 的 `RuntimeTarget`。
2. `AgentCliSessionService` 按创建窗格时保存的启动命令识别 CLI，只扫描对应的会话库。命令是别名或包装脚本且无法识别时，扫描所有已注册的会话库。恢复会话菜单仍扫描全部。
3. adapter 顺带返回 `filePath`（本次新增字段），所以拿到记录就能直接读文件，不用按家目录规则反推路径。

挑哪一条，两级：

| 级别 | 条件 | 说明 |
|---|---|---|
| own | 自动启动时要求 `createdAt >= paneStart`，手动启动时允许提前 2 分钟 | Pi 系从文件名取时间，Claude 系从首条有时间戳的记录取时间，Codex 从 `session_meta` 行首取时间。 |
| borrowed | 仅手动启动时允许，已知 `updatedAt` 时要求 `updatedAt >= paneStart` | 用于保留原始创建时间的恢复会话。 |

**为什么不能只看 mtime**：另一个窗口里的会话只要还在跑，mtime 就一直更新，于是「最新的那条」永远指向别人。曾经因此出现过「聊天视图显示了内容，但发消息毫无反应」——视图读的是另一个窗口的会话，消息写进了自己 pane 的 agent，两边对不上。

**发送后校准**（`markPromptSent`）。桌面端保存发送前的用户记录标识。当前会话没有出现文本匹配的新记录时，在 20 秒内检查相同目录的候选文件。跳过已知修改时间早于发送前 2 秒的文件，只用候选文件的最后一条用户消息匹配。多个窗口在同一目录同时运行相同 CLI、发送相同内容时，仍可能无法准确区分。

**送达检查**。桌面和手机都检查新出现的用户消息。5 秒内没有匹配记录时显示提示，并在输入框为空时恢复文本。延迟写入的消息匹配后会撤销提示，保留用户已编辑的草稿。

新版手机与桌面通过 `chat.action` 共用送达校准，连接旧版宿主时仍沿用终端字节输入。

### 3.3 字体与主题跟着终端走

聊天视图占的是终端网格那个盒子，所以它必须用终端的排版，而不是界面排版：

- **字号**：`AppTypographyTheme.terminal`（= 设置 → 外观 → 等宽字号 / `LayoutPreferences.monoFontSize`）。`ChatTranscriptType` 用它算出三个角色：正文、次级（标签/通知/思考，0.86×）、工具输出（1.35 行高）。之前用 `TpTextStyles`（界面字号 13），于是「等宽字号 10」的终端旁边摆着 13px 的对话。
- **字体**：字体来自 `TpFontTheme.monoFontFamily`（bundled JetBrains Mono + CJK fallback）。工具行原来硬写 `fontFamily: 'monospace'`，手机上会落到 fontconfig 的通用族，iOS 直接解析不到（和镜像终端踩过的是同一个坑）。
- **颜色**：前景/背景取终端主题（`TerminalTheme.foreground/background`），桌面由面板传，手机由 `pairing_mirror_page` 用同一份 `_resolveTerminalTheme()` 传，所以换终端主题换配色，两边一致。
- 端上不需要额外分支：`context.appTypography` / `context.tpFonts` 在桌面、手机、平板上都是同一套 theme extension；手机上「字号」就是本机设置（镜像终端本来也用它）。

### 3.4 命令跑在 pane 自己的 shell 里

除 `pi --mode rpc` 外，启动命令必须能在当前窗格的 shell 中直接运行。Windows 本地安装的 CLI 需在 PATH 中可用。WSL 与 SSH 使用目标机器上的 PATH。

失败不会静默：agent 什么都没写出来时，聊天视图显示「智能体已启动，等它写下第一句话…」，输入框照常可用（prompt 会进到 shell 里），
点工具条的终端图标就能看到 shell 的真实报错。

### 3.5 为什么是轮询而不是 watch

WSL 后端的每个文件操作都是一次 `wsl.exe` 进程（`docs/wsl-fs-helper-design.md` 的老问题）。`FsWatcher` 只有本地/部分后端支持，WSL 上事件驱动反而更贵。所以：固定 800ms 轮询 `stat`，size/mtime 没变就什么都不做；变了才整文件重读 + 重解析。

整文件重读而非增量追加，是因为 CLI 会**改写**前面的记录（title、cost、流式 assistant 块），追加式解析会漂。实际会话文件几百 KB，重解析只要几毫秒。

### 3.6 行模型

`ChatTranscriptRow{ id, kind, text, toolName, detail, running, at }`，`kind ∈ {user, assistant, thought, tool, notice}`。

- `id` 稳定（`<messageId>#<块序号>`），重新解析时同 id 原地替换，界面不会因为一次轮询就重建整个列表。
- 工具行 = 名字 + 一行目标（`Bash  flutter test`），输出折叠；`running` 表示还没等到 `tool_result`。
- `thinking` 块折叠成「思考」；`isSidechain`（子 agent 的对话）、`attachment`、`hook` 摘要、`cost-state` 等噪声一律跳过。
- 工具输出截到 4000 字符：它要发给手机，不能让一次 `cat` 把整条链路撑爆。

### 3.7 解析器现状

`chatTranscriptParserFor(family)`：

| family | 状态 |
|---|---|
| claude / qoder（同一 JSONL schema） | ✅ `ClaudeStyleChatTranscriptParser` |
| pi / oh-my-pi（同一 JSONL schema，`message` 记录） | ✅ `PiChatTranscriptParser` |
| codex | ✅ `CodexChatTranscriptParser`，合并 `event_msg` / `response_item` 中重复的消息，配对工具调用和输出 |
| opencode | ✅ `OpencodeChatTranscriptParser` 读取旧版 JSON 和本机、WSL 的 SQLite 数据库。WSL 需安装含 sqlite3 的 Python 3。 |

pi 家族两个 store 的差别只在目录规则（记录格式完全相同，omp 是 pi 的 fork）：

| CLI | 目录 | 规则 |
|---|---|---|
| pi | `~/.pi/agent/sessions/<safePath>/<ISO>_<sessionId>.jsonl` | `--` + `cwd` 去掉开头分隔符、`/ \ :` 全换成 `-` + `--`（`D:\git\x` → `--D--git-x--`） |
| omp | `~/.omp/agent/sessions/<munged>/…` | 先剥 `$HOME` 前缀再 `mungeDirectory`（`/home/u/git/x` → `-git-x`） |

pi 的 `message` 行按 `role` 分四类：`user`（content 是 `text` block 列表）、`assistant`（`text` / `thinking` / `toolCall`）、`toolResult`（用 `toolCallId` 把输出接回对应的 `toolCall` 行）、`system`（跳过）。`compaction` 行渲染成和 Claude `compact_boundary` 一样的 notice。

没有解析器的 family → 面板显示「这个格式还读不了，请用终端」，不是空白。

---

## 4. 交互

- 面板工具栏多一个按钮（`Icons.forum_outlined` ↔ `Icons.terminal`），切换**当前 pane**。切走时 split tree 原样留着，切回来立刻恢复。
- chat 视图包含消息列表和底部输入框。桌面端单行消息用 `writeln`，多行消息用 `submitFullScreenInput` 分开发送粘贴内容和回车，沿用同一条 PTY 和已有的用户轮次通知。
- 滚动只在「本来就在底部」时跟随新行，往回翻不会被下一次轮询打断。
- 手机端每秒请求一次 `chat.read`，跟随当前窗格视图。`chat.action` 只接受当前连接已订阅的聊天窗格，桌面与手机共用同一份状态和操作。

---

## 5. 本次落地与待办

已实现（`client/`）：

- `services/chat/chat_transcript_row.dart` — 行模型 + 线上 JSON
- `services/chat/chat_transcript_parser.dart`、`codex_chat_transcript_parser.dart` — Claude、Qoder、Pi、oh-my-pi、Codex 的 JSONL 解析
- `services/chat/chat_transcript_session.dart` — 定位 + 轮询 + 解析 + `busy`
- `services/chat/workspace_chat_transcript.dart`、`chat_transcript_registry.dart` — 桌面或手机首次打开时创建共享读取任务，关闭窗格时释放
- `pages/home_workspace/workspace/chat/chat_transcript_pane.dart` — 对话视图 + 输入框
- `PaneMode` + 设置项（`newPaneMode` / `chatAgentCommand`）+ `WorkspaceTerminalSessionOps.startChatAgent`；`AgentCliSessionRecord.filePath`
- 配对协议：`session.list` 带 `mode`、`chat.read` 返回 `{mode, transcript}`；镜面页按模式二选一
- 测试见 `client/test/services/chat/`、`client/test/services/cli/sessions/`、`client/test/services/terminal/workspace_terminal_registry_test.dart` 和 `client/test/pages/home_workspace/workspace/chat/`。

### 手机端验证（MuMu 平板模拟器，真机级）

用 `tool/pair_host_probe.dart` 编译成 release 宿主（`flutter build windows --release -t tool/pair_host_probe.dart`），
`TP_PROBE_ADDR=127.0.0.1` + `adb reverse tcp:47821 tcp:47821`，平板模拟器配对后：

- `probe-chat` 在手机上渲染为对话（用户气泡 / 折叠「思考」/ 助手正文 / 折叠工具行 / 输入框），**没有**终端工具条；
- `probe-alpha` 同时仍是终端 + 工具条 —— 模式逐 pane 生效，不是全局开关；
- 手机输入「hello demo from mumu」→ 宿主把这一轮写进 JSONL → 手机轮询后出现该气泡与回复（同一条 PTY，agent 没被打断）；
- 同一宿主同时有 chat pane 与 terminal pane → 手机按 pane 分别渲染，互不影响（模式来自 `session.list`，不是「有没有内容」）；
- 平板尺寸（最短边 800dp）下左侧列表 + 右侧视图，选中行高亮；手机尺寸（411×914dp）下是单栏 push。

过程中修掉两个真问题（都不是本次功能引入的）：

1. **冷启动深链路由崩**：Android 把 VIEW intent 的 URI 当作 `defaultRouteName`，GoRouter 用它覆盖了 `initialLocation`，
   `teampilot://pair?…` 落到「Page Not Found」。现在 `pairingDeepLinkDestination` 把 scheme 为 `teampilot` 的位置改道 `/home-v2`，
   深链仍由 shell（`app_links`）处理。
2. **重复切到 chat 会丢历史**：构造 `ChatTranscriptSession` 时用的是 `DateTime.now()`，切第二次就超出「文件写在 pane 之后」的窗口，
   显示「没有会话记录」。改为锚定 pane 的 PTY 启动时间（`WorkspaceTerminalEntry.startedAt`）。
3. 轮询失败不再永久停摆：只有宿主**明确回答** `unknown method`（旧桌面）才停；超时/断线继续重试，
   否则一次掉线之后手机永远停在旧模式。

当前限制包括 SSH 上的 OpenCode SQLite 存储、Pi 之外的原生 CLI 协议，以及无法仅凭会话文件判断归属的并发会话。