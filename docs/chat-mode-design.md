# Chat mode / terminal mode

[KiteTerm](../README.md) / [Docs](README.md)

How a pane chooses between terminal and chat, how Pi sessions own queues, forks and worktrees, and which rules keep paired phones in sync.

![Launch mode, transcript, Pi queue and worktree flow](visuals/chat-mode-design.svg)

## Pi queue ownership and background sessions

`PiOutboxController` owns editable, in-memory text drafts on the desktop. Each mutation checks a revision. Mirrors may reuse unchanged items only against the corresponding baseline. One acknowledged dispatch removes the sent item. Rejection or a lost connection keeps unsent text paused. Pi owns messages after `steer` or `follow_up` succeeds. `stopRecover` asks Pi for the remaining texts with `clear_queue`, pauses them in the outbox and only then aborts the same active turn. A late clear can return text but cannot cancel a subsequent run.

`turnOutcome` records the settled result separately from UI notices. A missing assistant result, failed provider response or cancellation cannot advance the outbox. The activity inbox observes transitions and expires finished entries after 20 minutes. The pairing feed carries catalog IDs, outcomes and timestamps. Message bodies stay behind the subscribed chat read.

`PiIdle` is opt-in on each local desktop pane. A hidden pane needs a completed turn, no approvals or pending messages, no active graph assignment or schedule, and a fresh matching `get_state` with a nonempty session file. Active mirror reads keep it awake. The old process generation is invalidated before shutdown. A foreground pane or mirror read reopens the captured directory and profile with `--session`, verifies the ID, then restores history. Only persisted Pi state survives shutdown.

## Local Pi worktrees

`LocalAgentWorkspaces` resolves a live, local Pi pane within its workspace group. It creates a unique `teampilot/agent-*` branch and checkout under the native app data root. `WorkbenchShellLauncher` opens a separate native Pi pane with the original profile, a fixed working directory and no existing session ID. The graph clears the original binding while allocating. If creation succeeds but opening the pane fails, a retry checks and reuses that checkout. The original pane never receives an implicit fallback dispatch.

`AgentGraphWorkspaces` schedules a read-only report after a settled run. Automatic checks share a serial queue, while independent Git reads inside one check may overlap. The inspector verifies both roots, branches, common Git directory and ancestry. It compares the recorded base to the task HEAD and reports uncommitted paths separately. A divergent branch uses `git merge-tree --write-tree` for preflight only. This command can add Git objects without updating the target checkout, index or branch. Each category retains up to 100 file names. The phone sees at most five validated relative names per category. The Git runner still buffers command output before parsing.

The local diff reader is an explicit desktop-only capability. `readWorkspaceDiff` checks that the task still exposes the exact report object and then reads one file already listed under that report category. The reader re-inspects both worktrees, requires matching branch and common Git directory records, and compares the reviewed heads with fresh values. Committed files compare base to task HEAD; pending files require a tracked path before comparing task HEAD with the index and worktree; conflict rows compare target to task HEAD as a preview. No merge result is implied.

Git receives fixed flags disabling ext-diff, textconv, color, renames, pagers and optional locks. Paths must be safe relative literals and pass the sensitive-file filter. Untracked files are rejected. Output is capped at 128 KiB with UTF-8 trimming and a bounded stderr buffer; binary and truncated states are separate from read failures. Each read is serialized locally and discarded if the report, task binding, or active callback changes. External Git clients and concurrent edits are detected through the fresh inspection but are not frozen by a cross-process lock, and untracked conflict or dirty data remain outside this preview.

`AgentFastForward` serializes merges and rechecks the reviewed pair of commits, branch identities and working tree status. Git receives the reviewed object ID with `--ff-only`, `--no-autostash` and `--no-overwrite-ignore`. Only an explicit desktop confirmation can initiate it. External Git clients do not share the application lock. The review snapshot and worktree operation handles are deliberately transient. Saved tasks cannot replay a merge or supply a path to Git after restart.

## Pi history forks

`listPiForkMessages` opens a separate local RPC child against the exact session id and reads Pi's `get_fork_messages` list. Only user-message `entryId` values can start a fork; the list is bounded to 200 items and 2,000 code units per item. `forkPiBranch` validates the selected id against that list, issues Pi `fork`, and requires a new persisted session that passes a fresh reopen check. The source session file is never written. A missing capability, unknown entry, extension cancellation, failed receipt, timeout, unchanged id or persistence probe failure returns no branch. The paired host limits mirror list text to 600 code units. It checks the supplied session ID against the subscribed pane and the selected entry against Pi's list. The host resolves the command, profile and directory. The branch contains the history before the selected user message. The whole-session `clone` path remains available when no entry is selected.

## Side questions during a local Pi turn

`PiRpcChat` publishes a one-use `sideTicket` during a live local turn. `ChatTranscriptPane` offers a separate question dialog on desktop and paired phones. Pressing Enter on `/side` or `/btw` while the capability is active opens the same confirmation step. A phone submits its session ID, ticket and question through `workbench.call`. The desktop verifies the subscription and live Pi instance, hides the ticket during launch and invalidates it at settlement or disconnect. A duplicate request cannot re-use the ticket.

`openPiSideQuestion` opens a fresh Pi pane with the same profile and directory. It checks that the child has a different session ID, an empty transcript, no pending input and the same provider/model before calling `dispatchConfirmed` once. The question is limited to 8,000 UTF-16 code units. Only the last successful visible assistant reply observed by the source during this run can be appended as reference text, capped at 1,200 units. This path never reopens the active session file. The processes share filesystem access. Their approvals, outboxes and histories remain independent. A timeout can leave an empty pane or an unconfirmed send. Neither condition triggers automatic resubmission.

## Prompt recency and terminal commands

A successful insertion into a chat draft calls `markUsed` with a scope and ID. The desktop validates both against current templates and stores up to 50 references per workspace. The same rank is applied on the paired phone. A recent-use write failure does not invalidate the draft.

The desktop terminal context menu opens a separate `TerminalCommandStore`. Each workspace can store 30 plaintext commands. The editor preserves pasted line breaks for validation. C0, DEL, C1 and Unicode line separators are rejected at save, read and paste. Selection uses the original terminal engine and its paste mode without adding a submit key. No pairing action reads or runs stored terminal commands.

## Task templates

`AgentGraphTemplateStore` keeps existing plaintext templates private to the desktop home. `forWorkspace` opens a separate shared library keyed by home and workspace. Each library serializes writes, publishes a revision after successful mutations and holds at most 20 templates. Each template stores a name and up to 50 task definitions with titles, prompts, dependencies, summary and approval settings. Applying a template requires a paused graph without a workspace mutation. It appends tasks in dependency order with new IDs, rolls back inserted tasks on failure and leaves workers unassigned.

The graph snapshot advertises `templateVersion: 1` and an opaque `templateTicket` for the current graph and shared library revisions. The paired `graphTemplates` action resolves both from the subscribed pane. `list` returns IDs, names, task counts and the current ticket on demand. `save` captures the graph on the desktop. `apply` and `delete` resolve an ID from this shared library. A stale ticket or lost subscription invalidates a mutation. Existing graph snapshots can show task prompt excerpts after application. Private templates are never copied to the shared library automatically.

## Graph timeline

The graph board computes dependency layers on expansion. The desktop view limits rendering to eight layers, eight tasks per layer and four attempts per task, with omission counts. The paired view reuses the same renderer and derives display rows from the current snapshot on expansion. It reads at most 50 tasks, 49 dependencies per task and the last five attempts per task. It ignores prompt text, worker IDs, attempt details, approval tickets and worktree data. Opening the timeline makes no additional RPC calls.

## Batch assignment

The desktop can preview assignments while a graph is paused with no running tasks or workspace mutations. The user selects idle native panes. Tasks are grouped by dependency depth and assigned round-robin in selection order. Previously attempted, bound or isolated tasks are excluded. Confirmation rechecks task and pane identity, current availability, selection and dependencies. `assignNewTasks` updates the bindings and clears approvals synchronously before publishing one graph change. Dispatch still requires starting the graph and satisfying each approval gate.

Paired preview and apply use the same planner. Each connection subscription supplies a stable in-process owner identity that never comes from the wire. A preview caches at most one frozen plan for that owner, with bounded entries and a short expiry. Apply accepts only the opaque ticket, rechecks this subscription, workspace, graph instance and revision, and revalidates the pane instances before making a single graph update. Closing the subscription or opening a new one invalidates the old ticket. The phone cannot specify worker IDs, paths, prompts or launch commands; old desktops simply omit the assignment capability.

## Collaboration boundaries

The desktop owns each workspace task graph. Dispatch checks worker identity and availability, then observes the attempt until settlement. Each node waits for successful dependencies and optional human approval. Changing the worker or dependencies invalidates approval. A retry needs a fresh approval. The paired phone sends the current node ticket and cannot enable local storage. The graph is limited to 50 nodes and one to eight concurrent attempts, with two by default. Users assign existing panes or explicitly provision local Pi worktrees before starting the graph.

`AgentGraphStore` saves only explicitly enabled graphs. The local preferences key includes the home target and workspace. Writes coalesce for 180 ms and shutdown drains pending writes. Each snapshot keeps the graph definition, up to 12 attempts per node and only the result excerpts needed for requested handoffs. Worker bindings, approvals, raw errors and working directories are excluded. The graph loads on demand, always paused, with interrupted attempts marked unconfirmed. Invalid or cyclic snapshots cannot launch work.

`graphResultSummary` selects the last new visible assistant reply. `graphDispatchPrompt` appends direct predecessors as reference data only when the task requests it. The limit is 1,200 UTF-16 code units per excerpt and 6,000 across excerpts. Tool output and reasoning rows are excluded. This is a bounded excerpt, with no extra summarization model call.

Schedule prechecks compare user-message history, pause on failure or compare local Git HEAD at scheduled ticks. The first Git check establishes a baseline and skips dispatch. A confirmed success advances the recorded commit. Remote paths, malformed Git output and obsolete in-flight checks cannot release a task. Only fixed Git arguments are passed to the runner.

Mentions share Quick Open's file index. The host checks relative path segments and rejects sensitive paths and links before returning up to 20 candidates. Prompt templates are stored in local preferences. Diff notes capture side, line range and context. Review and selection actions deliver editable drafts. Image annotation creates a separate PNG after confirmation.

日期：2026-11 ｜ 参考实现：[stablyai/orca](https://github.com/stablyai/orca) `main`（MIT，仅静态阅读源码 + 官方文档，未运行）

本文说明 Orca 的两类聊天和 KiteTerm 的实现。最新功能与验证情况见[开发进度](chat-progress.md)。

| 智能体 | 新窗口原生启动命令 | 协议 |
|---|---|---|
| Claude Code | `claude --print --output-format stream-json` | stream-json 双向控制 |
| OpenCode | `opencode acp` | ACP v1 |
| oh-my-pi | `omp acp` | ACP v1 |
| Pi | `pi --mode rpc` | Pi JSONL |
| Codex | `codex app-server` | app-server v2 |

在终端工具栏点击「启动智能体」可直接选用以上命令。各智能体的视图选择单独保存，只作用于此入口新建的窗格。普通窗口仍遵循会话设置。

**跨工作区历史搜索**　从聊天工具栏「恢复 CLI 会话」进入。默认只列出当前目录的会话。切换到「所有工作区」会按目录逐步显示同一运行目标、同一配置下的结果。范围包含已登记的工作区根目录、附加文件夹和已打开的窗格目录。默认配置同时使用 Claude、Qoder、OMP、Pi、Codex 和 OpenCode 的历史适配器，具名配置只读相应 CLI 的独立存储。

输入文字会即时筛选工作区名、目录、CLI、标题和会话 ID。按回车或点击「搜索近期消息正文」后，按会话读取最近 4 MiB 内可见的用户和助手消息，显示命中片段。可随时停止正文搜索。目录扫描沿用各 CLI 的近期记录上限。默认搜索不写入本地索引。不会连接其他 SSH 主机或启动其他 WSL 发行版。

**离线索引**　选定范围后，点击「离线索引 → 重建索引」。这会把可见消息以明文保存在本机应用支持目录下的 `chat-history-v1.sqlite`，包括远端会话内容。索引按运行目标、CLI 配置目录和工作目录隔离。只读取用户与助手消息，跳过工具参数、思考和协议数据。重建时 Codex 可跨越近期三个日期目录，非批处理后端每个文件存储最多读 256 份文件头，批处理后端最多 64 份。每个会话读取最近 4 MiB，每个目录本轮最多写入 64 MiB 消息。取消时保留上次索引。部分读取失败时可能保留旧结果。按回车检索快照，点击「清除索引」删除所选范围内的记录。恢复对话仍需连接原运行目标。

**消息操作**　用户消息可复制、编辑为新消息或只重发文字。助手回复可复制或引用到输入框。输入框为空时按 `Ctrl/⌘ + ↑` 调出上一条用户消息。操作会保留原消息和现有草稿。重发不重新附加图片，已展开的文本附件属于可见消息内容。点击结果会在当前工作区打开一个新窗格，沿用当前运行目标和配置，并传入结果对应的工作目录。

原生聊天的附件按钮支持多选和追加。桌面端可以把文件从系统文件管理器或工作区文件树拖到聊天窗格，也可以在输入框中按 `Ctrl+V`（macOS 用 `⌘V`）或在右键菜单选择「粘贴」来添加截图。拖入或粘贴只更新草稿，需主动发送。

系统拖入的路径由本机文件系统读取，工作区文件树的路径按来源选择文件系统。拖放只接收文件，目录、无法读取的文件或不支持的类型会让本次操作整批取消。粘贴只尝试读取剪贴板里的图片数据，普通文本沿用编辑器的粘贴行为，路径文字保持原样。终端模式与通过终端读取记录的聊天不经过这套附件入口。

每条消息最多 8 个文件，原始内容合计不超过 2 MiB，单个 UTF-8 文本不超过 128 KiB。发送时按选择顺序将文本连同文件名附在提问后，图片按顺序转换为各协议的图片块。ACP 需要在握手时声明支持图片。只发图片时会用文件名替代空提问。

桌面和配对端都通过 `attach` 发送内容。单文件沿用 `text`、`name`、`data` 三个字段，多文件使用 `text` 和 `files` 数组，每项包含文件名和 Base64 编码的内容。宿主会重新检查所有文件，不会打开客户端路径。任一文件无效时整批拒收。发送端收到确认后才清空附件和提问。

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

KiteTerm 抄的是同一条语义，只是作用在 pane 上：`设置 → 会话 → 新窗口默认模式` + `聊天模式的启动命令`，新窗口/分屏按它创建，已开着的窗口不受影响（§3.1）。

---

## 2. KiteTerm 的两条聊天路径

### 2.1 终端承载

普通命令（`pi`、`claude`、`codex`、`opencode` 等）交给窗格的 shell。消息写入同一个 PTY，聊天视图读取 CLI 已保存的会话。可以在工具栏中切换终端和聊天，审批与模型选择沿用 CLI 界面。停止按钮向当前 CLI 发送中断按键，能否停止取决于该 CLI 的响应。

### 2.2 Pi 原生聊天

在「设置 → 会话」把新窗口默认模式设为聊天，启动命令填写 `pi --mode rpc`，再新建窗口。仅这个完整命令会开启原生模式。本机从 PATH 启动 Pi，WSL 在目标发行版和窗格的工作目录下启动。SSH 使用同一连接上的独立执行通道。连接失败后不会把聊天输入转发给 shell。

`PiRpcChat` 在首次查看时通过 `RpcChat` 打开专用的 JSONL 管道。窗格保留独立的交互式 shell，切换到终端可以手动处理其他工作。关闭窗格会关闭 Pi 管道并回收进程。

- `get_state`、`get_available_models`、`get_commands` 读取当前模型、模型列表和扩展、模板、技能提供的斜杠命令。选择命令后可继续输入参数。`set_model` 只接受 Pi 返回的模型。
- `message_update` 的片段在约 32 毫秒内合并刷新。`message_end` 替换临时内容。`abort` 取消生成。
- `extension_ui_request` 的确认、选项、输入和编辑请求按顺序显示。只有当前请求的 ID 可以提交答复，用户必须明确确认。界面仅呈现 Pi 扩展实际发出的请求。

### 2.3 Codex 原生聊天

设置「新窗口默认模式」为聊天，启动命令填 `codex app-server`，再新建窗口或分屏。普通 `codex` 仍使用终端。Windows 支持 npm 安装的 `.cmd` 启动器。WSL 通过目标发行版的 `bash -lc` 启动，需能在该发行版中运行 `codex --version`。如果它指向 `/mnt/c/.../npm/codex` 且报告缺少 Linux 依赖，请在发行版内安装 Linux 版并检查 PATH。SSH 使用目标机的非交互 PATH。

- `CodexRpcChat` 使用 app-server v2 的 `initialize` 和 `initialized` 握手。每个新窗格用 `thread/start` 在自身目录创建独立线程，沿用当前 Codex 的沙箱和审批配置。切换视图沿用同一线程。终端视图是独立的 shell。
- `model/list` 分页读取可见模型，选择后在下一次 `turn/start` 生效。停止使用 `turn/interrupt`。发送后立即点停止时会等待当前轮次 ID，过期的响应不会影响下一轮。
- `item/started`、流式片段和 `item/completed` 按线程、轮次和条目 ID 合并，支持正文、计划、公开推理摘要、命令输出、文件修改、MCP 工具与搜索。工具内容最多展示 4000 个字符。
- 桌面与手机共用单次命令及文件修改审批。回答绑定当前请求，服务器撤回后不可继续操作。额外目录授权、缺少操作详情的请求会被拒绝。`item/tool/requestUserInput` 支持选择、文本输入和连续多题，取消时不提交部分答案，含敏感问题的请求返回空答案。
- 通过历史入口选择 Codex 记录会在新窗格中执行 `thread/resume`。`/review` 评审未提交的修改，`/compact` 压缩上下文。其他 CLI 专有命令和会话级授权请使用终端。

### 2.4 Claude 和 ACP

Claude 使用双向 `stream-json`，应用追加 `--verbose`、`--include-partial-messages` 和 `--permission-prompt-tool stdio` 等参数。OpenCode 和 OMP 先执行 ACP `initialize`、`session/new`，使用 `session/prompt` 和 `session/cancel` 处理消息。工具请求仅允许本次明确批准，不选择永久授权。SSH 目标必须支持 POSIX 命令和远端 CLI。

### SSH 断线恢复

SSH 原生聊天在断开后按 2、5、12 秒的间隔重试，也可手动重新连接。优先在已有 SSH 连接上重新打开 exec 通道。原连接已失效时按同一配置重新连接。新通道握手前禁用发送，旧通道的延迟事件不会写入新会话。客户端不会自动重发断线时的输入。

已取得会话 ID 时，Codex 使用 `thread/resume`，Pi 使用 `--session`，Claude 使用 `--resume`，ACP 需要对端声明 `loadSession` 并接受 `session/load`。会话尚未落盘、CLI 无法恢复或不支持加载时可能重连失败。尚未分配会话 ID 的连接只能重新初始化。

### 2.5 工作区操作

聊天模式的恢复菜单可在当前目录或所有工作区跨 CLI 按标题、ID 和类型筛选记录，点击「搜索近期消息正文」可检索每个候选会话最近 4 MiB 内的用户和助手消息。默认在独立终端承载的聊天窗格继续，原生 Codex 到 Codex 使用原生恢复。具名配置只读取自己的历史目录，恢复时沿用该配置。启动器可选择已有的本机 Claude、Codex 和 Pi 配置，或输入名称新建配置。切换配置会新建窗格，已有对话保留原身份。

智能体看板以当前工作区打开的原生会话为范围。并行与定时任务可使用同一目录，同时修改相同文件前请先分配不同的 worktree。默认定时任务随窗格关闭或进程退出而取消。勾选「重启后恢复定时任务」会把任务正文、工作区、运行目标、工作目录、智能体、配置名、时间间隔与暂停状态写入本机偏好存储。重启后以相同配置创建专用新聊天，按原周期运行，不补发离线期间的任务。缺少工作区或具名配置时跳过。主动移除任务或关闭其窗格会删除保存项。回复、执行历史和登录凭据不随任务保存。技能目录按需读取 `anthropics/skills` 或本地 Markdown 文件，审阅后只保存文本指令。最近回复可预览、保存 Markdown 或复制。

---

### 2.6 配对手机工作台

工作区列表通过 `session.launch` 传工作区 ID 和预设 CLI 名。镜像页通过 `chat.read` 检测 `workbench` 能力，`workbench.call` 绑定当前终端订阅。桌面从目录索引解析窗格，核对会话实例，在异步操作后复查订阅。切换窗格先订阅新窗格，成功后再释放旧订阅。旧请求的结果不会写进新窗格。

- 新建终端、原生聊天或恢复会话沿用桌面 `WorkbenchShellLauncher`。历史按当前运行环境、目录和配置查找，恢复时再次核对 CLI 和会话 ID。批量任务和定时任务只选同工作区的原生智能体。暂停和删除校验任务创建时间，避免误操作替换后的任务。
- 文件和 Git 以窗格启动目录为准，WSL 转换为发行版内路径。文件逐级检查路径和链接，限制为已有的 128 KiB 以内 UTF-8 文本。桌面在每个订阅中只保留最近一次预览的路径、原文、作用域和版本。保存只接受版本和新内容。配对端写入按路径串行，写入前比对磁盘原文，成功后消费版本。外部编辑器不参与这把锁，可能在检查与写入之间改动文件。
- Git 差异复用镜像的 `git.changes` 和 `git.diff`。暂存或取消暂存前重新取仓库状态，匹配对应区域的文件名并用 Git 字面路径处理。部分暂存文件会分别出现在两个区域，操作粒度为整份文件。

### 2.7 手机断线恢复

`PairingClient` 优先拨上次成功的地址。若该地址迟迟没有响应，间隔 180 毫秒启动备用地址，最多同时建立三个 WebSocket。明确拒绝时立即尝试下一个地址。只有先连上的通道进入握手和认证，其他通道迟到会关闭。所有保存地址均失败后才检查约定的备用端口。桌面公钥校验、配对令牌和加密通道保持原有流程。

`PairingClientCubit` 在回到前台时合并重复的存活检查，健康连接不触发重新订阅。断线后第一次等待 160 毫秒，再按 0.8、1.8、4、8、15、30 秒退避。恢复原订阅后再异步刷新工作区和记录地址。若用户已离开窗格，则释放迟到的订阅。连接检查、重试与用户取消都校验客户端实例。

手机和平板按窗格 ID 保持页面，连接代次变化时只替换终端引擎和输入输出绑定。订阅响应与首屏快照可能连续到达，客户端收到响应就建立单订阅队列，在页面开始监听前保留快照和增量。文件保存继续校验预览所属连接，断线前打开的编辑器保留文字，需要重新打开文件后再提交。

### 2.8 配对聊天的版本校验

手机首次 `chat.read` 读取完整快照，后续在同一连接、同一窗格提交 `ifRevision`。宿主在序列化前核对快照实例、窗格和版本，命中后仅返回 `unchanged`、`revision`、当前模式和能力字段。手机复用上一次的消息对象。切换模式时仍需更新工具栏，不能因记录未变而跳过。桌面与手机每条连接各保留一份不可变基线。发布者修改内容时必须生成新实例。

双方支持增量时，手机在 `chat.read` 请求中带上 `delta: 1`。版本正确且尾部改动不超过 64 行时，宿主复用不变前缀，只传修改后的尾部和当前状态。增长的长消息可以只传新增文字。手机校验会话、基线版本、长度和行 ID，并以 128 行一页复用旧数据。重排、基线不符或任一端缺少支持时走完整快照。手机拒绝非法补丁并在下一次请求全量同步，期间保留原画面。订阅结束、关闭连接或记录消失时清空缓存。

### 2.9 待处理、子任务与回合变更

`ChatTranscriptRegistry` 监听原生聊天的可用对话框，仅在待处理窗格集合变化时通知。已认证的配对连接按 75 ms 合并推送 `chat.pending`，内容只有可用窗格的目录标识。用户点开后仍由实时对话框核对 `requestId`。Claude 的子任务审批也通过原控制通道处理，子任务会话不会取代父会话。

`ChatWorkflowTracker` 按事件 ID 聚合 Claude 委派、工具进度、结束结果。`ChatWorkflowStrip` 在手机和桌面共享，展示有界摘要、阶段和实际完成数。`ChatTurnMonitor` 随工作区聊天读取器释放，异步读取回合前后的 Git 状态。并行任务和基线不足时使用工作树范围。手机复用当前订阅的 Git 变更面板。图片缓存和查找索引的具体限制、压力用例与验证范围见 [Orca 对标与集成方案](orca-integration-plan.md)。

### 2.10 Pi 主力路径

`PiRpcChat` 区分低层 `agent_end` 与会话真正空闲的 `agent_settled`。自动重试、上下文压缩恢复和排队任务期间继续显示忙碌，并显示当前阶段；`queue_update` 提供实际的待引导、待跟进数量。忙碌时可用独立的 `steer`、`follow_up` 命令提交纯文本，失败保留草稿；普通发送仍不会自动排队。进程断线清空队列阶段和临时工具进度。

桌面和手机的交互发送通过 `dispatchConfirmed` 按命令和请求 ID 等待回执。Pi 在 8 秒内拒绝、断线或未确认时保留草稿，超时结果未知，不自动重发。手机宿主在回执后重新检查订阅、会话和窗格模式。定时任务和批量调度仍沿用同步分发。`handled` 只结束对应输入的等待，独立运行仍由 `agent_settled` 收尾。Pi 已接收但 5 秒没有运行事件时只补查一次 `get_state`，等待期间的迟到结果不能覆盖新回合。

原生历史菜单通过 `pi --mode rpc --session <id>` 恢复。SSH 重连在握手前使用已保存且校验过字符的恢复 ID。先核对 `get_state` 中的会话 ID，空会话跳过 `get_messages`。其余会话从末尾构建最多 160 行，并将工具结果关联到更早的调用。历史加载期间，长度达到 65,536 个 UTF-16 码元的协议行在独立 isolate 解码，按流顺序交付。Pi 仍发送完整历史，长记录的接收和首次 JSON 解码仍占用与记录大小相关的内存。实时消息直接解析内存中的对象。

桌面端只对当前可见、可操作的 Pi 普通选择题绑定数字键，回传原始选项和当前问题 ID。确认授权、自定义回答以及搜索期间不接管数字键。普通工具和混合任务共用「执行进度」标题，仅当所有 Pi 条目都有代理类型时使用「子代理」标题。摘要分开统计运行中、完成、失败和已停止。

`PiToolProgress` 跟踪工具的启动、部分结果、结束及跨事件重复消息，按调用 ID 去重，限制最新条目；pi-subagents 结果列表与并行工具在能识别结构时分别展示。只转发有界标题和状态。工具事件格式以本机 Pi 1.8.0 文档和隔离真实进程验证为准，不读取用户真实会话。历史目录支持 `PI_CODING_AGENT_DIR` 环境变量及 `~/` 展开，供默认本地会话扫描使用，命名配置继续隔离。

## 3. 设计

### 3.1 模式是创建时的选项（历史：曾经是视图开关）

模式在 **pane 创建时**决定，之后不再改变（`PaneMode`）：

| 模式 | 是什么 | 创建时做什么 |
|---|---|---|
| `terminal` | 交互式 Shell | 普通终端不输入命令。选择智能体终端时，PTY 就绪后只输入一次对应的 CLI 命令 |
| `chat` | 打开对话 | 普通命令写入 PTY，原生模式单独建立 RPC 连接 |

- 自动创建、默认启动和分屏继续读取会话设置 `SessionPreferences.newPaneMode` 和 `chatAgentCommand`。桌面标签栏的「＋」打开 `chooseAgent(newTab: true)`，点击名称按 `agentView` 启动，优先使用「启动智能体」保存的单独偏好，缺省时用全局模式。直接点击某一行的「聊天」或「终端」只影响这次启动，仍使用当前工作树和运行目标。
- 手机工作区和工作台共用 `showPairedNewTab`。`settings.paneDefaults.get` 返回 `agentCli` 和 `agentModes`。手机把模式偏好存在本地 `PairedDesktop`，选「跟随电脑」清除覆盖。旧宿主只显示原有的聊天和普通终端选项。
- `session.launch` 和 `workbench.call` 的 `launch` 都接受受限标识。`terminal` 打开空白终端，智能体名称打开原生聊天，`cli:pi` 等带前缀的名称在终端启动 CLI。宿主通过 `isPairingLaunch` 校验，`resolveTabLaunch` 根据 `NativeChatCommand` 生成命令，不接受手机传入的命令行。
- `WorkspaceTerminalSessionOps.startChatAgent` 仅负责发送普通启动命令。`NativeChatCommand` 统一识别原生命令，由 `RpcChat` 的对应协议适配器处理。
- 桌面工具栏和 `Ctrl+Shift+J`（macOS 用 `⌘⇧J`）切换焦点窗格。手机镜像页顶部的按钮通过 `workbench` 的 `view` 操作指定目标视图。两端共用 `WorkspaceTerminalGroup.setPaneView`，重复请求同一视图不会再次切换。启动策略 `mode` 保持不变。
- 在普通终端里手动启动 Agent 后可以切到聊天。切回终端时暂停会话文件轮询，再打开时核对终端连接、命令、运行目标和目录。无法确认原命令时重新定位会话文件。原生 RPC 会话在独立 shell 可见时继续运行。
- `SessionPaneView` 按窗格保留已打开的聊天组件，让草稿、附件和待处理的发送回执在切换时保留。隐藏后聊天组件不再接受焦点或编辑器选区。草稿留在各自设备上。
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

除表中的原生启动命令外，启动命令必须能在当前窗格的 shell 中直接运行。Windows 本地安装的 CLI 需在 PATH 中可用。WSL 与 SSH 使用目标机器上的 PATH。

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

### 手机端工具调用和子智能体

- 相邻工具调用合成一组。正在执行的调用显示工具名和耗时，两次调用间保留末组的活动提示。CLI 报告失败或中断后，组头分别计数。失败组默认展开，并预览失败输出的最后一行。搜索期间临时恢复逐行展示，便于定位命中内容。
- 长工具列表独立滚动。打开运行中或含失败的组时定位到末尾。上滑查看旧输出后暂停跟随，回到底部再继续。开启系统减少动态效果或隐藏窗格时停用呼吸动画。
- 单个子智能体直接显示，多个共用组头。点行打开随任务更新的详情面板，点箭头在原处展开。Pi 普通工具不计入子智能体数。只显示宿主提供的步骤、用量和状态，耗时不足一秒时省略。
- 原生 Claude、Pi 和 Codex 会话在下一轮开始前，将上一轮已结束的子智能体摘要附在该轮最后一条消息的 `workflowAfter` 字段。当前轮继续使用 `controls.workflow`，避免重复显示。每个会话在内存中最多保留 8 组旧摘要，每组最多 8 个子智能体。旧手机可以忽略这个可选字段。仅靠本地会话文件重新打开 Claude 或 Pi 历史时，无法还原未写入文件的子智能体详情。
- Codex 原生聊天按 `collabAgentToolCall` 的接收线程归并任务，用 `agentsStates` 更新结果。恢复线程时按轮次重放。普通命令、MCP 工具和文件变更不会生成子智能体。父线程未收到的子线程内部步骤不会显示。
- 同一配对连接内按窗格、CLI 和会话记住最近 512 个展开选择。工具调用 ID 重复时按出现次序区分。连接销毁时释放记录，不将输出内容写入偏好设置。
- `ChatTranscriptRow` 的 `interrupted` 是可选布尔字段，旧宿主缺省为 `false`。明确的失败优先于中断。原生 RPC 轮次结束时仍未结算的调用记为中断。历史记录缺少结果时，只有明确的结构化中断信号才会触发此状态。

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

当前限制包括 SSH 上的 OpenCode SQLite 存储、部分工具的扩展授权流程，以及无法仅凭会话文件判断归属的并发会话。