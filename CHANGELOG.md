# Changelog

All notable changes are listed here. Each release section is bilingual
(English first, 中文 second). Format loosely follows [Keep a Changelog](https://keepachangelog.com).

The English half of each section is what GitHub's Release page shows;
the 中文 half lives here only.

## v0.23.1 — 2026-12-09

### Fixed
- **Show non-headline Claude model-scoped weekly quotas (such as Fable).**
  Anthropic's `/api/oauth/usage` `limits[]` array uses `is_active: true` solely
  to mark the single headline row, while all other active rows carry
  `is_active: false`. `ClaudeOAuthClient`, `ClaudeStatuslineSnapshot`, and
  `ClaudeLocalCachedLimits` no longer drop `weekly_scoped` rows when
  `is_active` is `false`, restoring `Fable only` runway bars, menu-bar worst
  usage, and limit notifications whenever another window is the headline pick.

### 中文

- **修复 Claude 模型级周限额（如 Fable）被过滤不展示的问题**：Anthropic
  `/api/oauth/usage` 返回的 `limits[]` 中，`is_active: true` 仅标记服务端选出的单个主展示项，其余有效限额均带有
  `is_active: false`。现已在 `ClaudeOAuthClient`、`ClaudeStatuslineSnapshot` 与
  `ClaudeLocalCachedLimits` 中移除对 `is_active == false` 的误过滤，使 `Fable only` 进度条、菜单栏最紧额度及限额提醒在非主展示项时也能正常显示。

## v0.23.0 — 2026-12-08

### Added
- **Claude Code manual-only OAuth refresh with fail-closed Network Guard.**
  `ClaudeProvider` now fetches live 5-hour, 7-day, model-scoped weekly limits,
  and reset-credit grants on explicit manual refresh via Claude Code's local
  Keychain / `.credentials.json` OAuth credentials (no Keychain prompt storms,
  with escalating 429 cooldowns). Automatic background refreshes never contact
  Anthropic. Before sending any authenticated request, a fail-closed,
  unauthenticated `api.anthropic.com/cdn-cgi/trace` preflight checks that
  traffic routes through an allowed country region (configurable in
  **Settings → Providers**).
- **Antigravity Desktop 2.34+ env CSRF & `agy -p /usage` fallback.**
  `ProcessHelper` now reads `ANTIGRAVITY_SERVER_CSRF_TOKEN` from same-user
  `language_server` processes via Darwin `KERN_PROCARGS2` for Desktop 2.34+/2.38+
  local RPC. When Desktop RPC is unavailable (such as `agy 1.2.2+` or headless
  `agy acp` workflows), `AntigravityProvider` falls back to
  `agy -p /usage --output-format json` (version-gated `>= 1.1.11`, browser-popup
  stubbed, 15-minute cooldown on automatic refreshes).
- **Persistent local quota caches.** Both Claude and Antigravity save their
  last fetched quota snapshot to private `0600` local cache files (zero tokens
  or credentials stored) so bars appear immediately on relaunch.

### Changed
- **No more 15-minute stale hiding.** Quota progress bars for Claude and
  Antigravity remain visible indefinitely after refresh instead of disappearing
  after 15 minutes; the popover footer shows each provider's actual last refresh
  timestamp, and `LimitNotifier` skips expired windows so stale bars never
  trigger false alerts.
- **Simplified Settings → Providers.** Removed Statusline integration strips
  from Settings in favor of Claude's inline **Network Guard** controls while
  keeping `--claude-statusline` and `--antigravity-statusline` CLI flags
  backward-compatible for existing shell hooks.

### 中文

- **Claude Code 手动 OAuth 刷新与 Fail-Closed 地区预检（Network Guard）**：
  `ClaudeProvider` 现支持在手动点击刷新时无弹窗读取本机 Claude Code Keychain /
  `.credentials.json` 凭据并拉取实时 5h、7d、模型级周限额与重置额度（内置 429 阶梯冷却）；
  后台定时刷新**绝不**静默访问 Anthropic。每次带凭据请求前，先向
  `api.anthropic.com/cdn-cgi/trace` 发起无凭据预检，确认当前代理节点地区处于允许白名单内
  （可在 **Settings → Providers** 配置）才会发出请求，失败或命中非白名单地区立即拦截并保留现有进度条。
- **Antigravity 桌面端 2.34+ 环境变量 CSRF 与 `agy -p /usage` 回退**：
  `ProcessHelper` 新增同 UID 进程的 Darwin `KERN_PROCARGS2` 读取，支持从环境变量提取
  `ANTIGRAVITY_SERVER_CSRF_TOKEN` 修复 2.34+/2.38+ 桌面端本地 RPC；当桌面端 RPC 不可用时
  （如 `agy 1.2.2+` 或 `agy acp` 场景），自动回退到 `agy -p /usage --output-format json`
  （要求 `agy >= 1.1.11`、防弹窗 stub、自动轮询 15 分钟冷却）。
- **本地私有额度缓存持久化**：Claude 与 Antigravity 均将最近一次成功拉取的额度快照写入本机
  `0600` 缓存（不含任何凭据），重启应用即可直接展示进度条。
- **取消 15 分钟过期隐藏进度条 & 精简 Settings**：不再在 15 分钟后隐藏 Claude / Antigravity
  进度条，弹窗底栏按当前 Provider 展示真实上次刷新时间，通知器自动忽略已过重置时间的窗口；
  Settings → Providers 移除 Statusline 配置条并替换为 Claude 地区预检控制项（继续保留
  `--claude-statusline` / `--antigravity-statusline` 命令行兼容）。

## v0.22.2 — 2026-12-01

### Added
- **Claude model-scoped weekly quota support (such as Fable).** Extended
  `ClaudeStatuslineSnapshot` (schema v1 backward-compatible) to allowlist
  model-scoped weekly limits (`model_scoped`, `weekly_scoped` entries in
  `limits`, and `seven_day_{fable,opus,sonnet,haiku}`), with a read-only
  fallback to Claude Code's local `~/.claude.json` `cachedUsageUtilization`
  cache (account-matched with a 1-hour TTL, zero credential or network access).
  Active model caps flow into `Fable only` runway bars, menu-bar worst usage,
  automatic reset expiry, and valid-only notifications.
- **Antigravity CLI transcript discovery.** `AntigravityLogParser` now scans
  `~/.gemini/antigravity-cli/brain` (honoring `ANTIGRAVITY_CLI_CONFIG_DIR`) and
  `~/.gemini/antigravity-ide/brain` alongside `~/.gemini/antigravity/brain`,
  recovering missing recent CLI usage and costs without double-counting chunks.

### Fixed
- **Accurate Claude & Codex local cost and token accounting.** Deduplicated
  Claude Code's streamed `assistant` JSONL blocks by `(message.id, requestId)`
  across files, dropped undated session-exit `cost-state` checkpoints that
  distorted daily charts, and switched Claude turns without native `costUSD` to
  per-turn `ModelPricingCatalog` estimates (matching Codex and Antigravity).
  Fixed Codex double-counting `reasoning_output_tokens` and duplicate
  `token_count` events, and summed reported + estimated costs consistently in
  `LocalUsageReport`.
- **Linear cost sparkbars & cleaner model breakdown.** Scaled usage chart bars
  linearly by daily/hourly `costUSD` whenever cost data is available (with
  matching cost-share bars and `30-day cost` / `Today cost` captions), removed
  the ambiguous per-model bare cache-hit `%` column (keeping the clear header
  cache-hit readout with tooltip), and showed `—` for unpriced models.

### 中文

- **支持 Claude 模型级周限额（如 Fable）纯本地双源展示**：在 schema v1 下向后兼容扩展
  `ClaudeStatuslineSnapshot` 白名单接收模型周限额（`model_scoped`、`limits` 中的
  `weekly_scoped` 以及 `seven_day_{fable,opus,sonnet,haiku}`），并新增对 Claude Code
  本地 `~/.claude.json` 中 `cachedUsageUtilization` 的只读回退（校验账号 UUID 且保留 1 小时
  TTL，全程不碰凭据、不发起网络请求），完整接入 `Fable only` 进度条、自动过期调度、菜单栏与通知。
- **补全 Antigravity CLI 日志扫描目录**：`AntigravityLogParser` 现同时扫描
  `~/.gemini/antigravity/brain`、`~/.gemini/antigravity-cli/brain`（兼容
  `ANTIGRAVITY_CLI_CONFIG_DIR`）与 `~/.gemini/antigravity-ide/brain`，补回最近几天在
  Antigravity CLI 中的用量与费用。
- **修复 Claude 与 Codex 本地费用和 Token 计数失真**：Claude 按 `(message.id, requestId)`
  去重流式分块与跨文件副本，移除跨天错位的 `cost-state` 归因，改用逐轮
  `ModelPricingCatalog` 估算（单轮自带 `costUSD` 时优先采用）；同步修复 Codex 重复计入
  `reasoning_output_tokens` 与重复 `token_count` 事件，并统一混合上报/估算口径确保总价与各日之和严格一致。
- **线性费用柱状图与更简洁的模型明细**：存在费用数据时，柱状图高度直接按每日/每小时 `costUSD`
  线性比例绘制（同步更新 `30-day cost` / `Today cost` 标注与模型费用占比条）；移除模型行中易误解的独立
  `xx%` 列，统一在顶部展示总体缓存命中率与悬停说明。

## v0.22.1 — 2026-11-28

### Changed
- **Redesigned macOS 26 adaptive Light & Dark app icon.** Replaced the legacy
  4-bar graphic with a precision AI coding quota gauge (270° emerald-to-amber
  arc, pace marker, centered AI spark, and `>_` CLI prompt) with optical sizing
  across 16 px–1024 px. Packaged as a native Icon Composer bundle
  (`AppIcon.icon` compiled into `Assets.car` with Light, Dark, and Tinted
  appearances alongside a full-resolution `AppIcon.icns` fallback).
- **Refreshed README and project site.** Updated English and Chinese READMEs
  plus the GitHub Pages site (`zchan0.github.io/MyUsage`) with adaptive
  Light/Dark icons, a new Open Graph social card, and accurate macOS 26 /
  LiteLLM / statusline documentation.

### 中文

- **全新 macOS 26 原生明暗自适应 App Icon**：将旧版四色柱状图替换为更具识别度的
  AI 编程配额仪表盘（270° 翠绿→琥珀弧环、pace 刻度标记、居中 AI 星芒与底部 `>_`
  终端提示符），并对 16 px–1024 px 做三级光学尺寸适配。新增原生 Icon Composer
  资源包 `AppIcon.icon`，打包时由 `actool` 编译产出支持 Light / Dark / Tinted
  三态外观的 `Assets.car`（同时保留全尺寸 `AppIcon.icns` 兜底）。
- **同步更新 README 与项目站点**：中英文 README 及 GitHub Page
  （`zchan0.github.io/MyUsage`）接入明暗自适应图标与全新 OG 分享图，并将内容全面校准至
  macOS 26 Liquid Glass、statusline 接入与 LiteLLM 网关的当前能力。

## v0.22.0 — 2026-11-27

### Added
- **API-equivalent token cost estimation for Codex and Antigravity.** Local
  session logs now estimate per-turn costs using model pricing fetched from
  `models.dev/api.json` (cached locally for 24 hours with a bundled offline
  fallback), including cached input rates and long-context pricing tiers.
  Estimated totals and per-model rows display an explicit `~` prefix (or `≥`
  when any tokens come from an unpriced model) with explanatory hover tooltips,
  while Claude Code continues showing exact agent-reported costs from local logs.

### Fixed
- **macOS 26 Liquid Glass popover polish.** Removed the stray rectangular outer
  border and corner shadow outside the rounded glass surface, simplified the
  account header to a subtle single-row email + compact tier badge (hiding the
  statusline icon in healthy `.valid` state), vertically centered `5h` / `7d`
  labels with their quota bars, aligned cost and token columns across 3-digit
  estimates, and ordered Antigravity grouped quotas consistently (`5h` above
  `7d`).
- **Zero-warning builds.** Excluded `AppIcon.icns` from the SwiftPM target
  (packaged directly into `Contents/Resources/`) and routed the legacy
  no-interaction Keychain fallback through a private protocol shim to eliminate
  remaining build warnings.

### 中文

- **Codex 与 Antigravity API 等价费用估算**：本地会话日志现按单轮请求结合
  `models.dev/api.json` 模型单价估算费用（24 小时本地缓存 + 内置离线兜底表），
  支持缓存读取单价与长上下文阶梯定价。界面以 `~$`（含未定价模型时以 `≥$`）清晰标示
  估算值并附带悬停说明；Claude Code 仍保持读取本地日志原生上报费用。
- **macOS 26 液态玻璃弹窗细节修补**：移除圆角玻璃外层多余的矩形边框与四角阴影；
  账号栏精简为克制的单排「邮箱 + 会员角标」（正常态隐藏状态栏小图标）；修复 `5h` /
  `7d` 标签与进度条垂直居中对齐、百元级费用列对齐，并统一 Antigravity 分组额度顺序为
  `5h` 在上、`7d` 在下。
- **零警告构建**：在 `Package.swift` 中排除已由打包脚本直接复制的 `AppIcon.icns`，并
  消除 Keychain 无交互查询的废弃 API 编译警告。

## v0.21.0 — 2026-11-27

### Added
- **Redesigned macOS 26 Settings window.** Replaced the top-tab preferences layout
  with a 4-section floating Liquid Glass sidebar (`General`, `Providers`,
  `Notifications`, and `About`) supporting keyboard arrow navigation and live
  sidebar status badges.
- **Unified Providers & inline statusline controls.** Claude Code and Antigravity
  CLI statusline integration status and actions (`Connect`, `Disconnect`,
  `Reconnect`, `Reveal`, `Reset`) now live directly inside each provider row
  alongside visibility and dock-ordering controls, with LiteLLM gateway setup
  grouped cleanly below.
- **Dedicated Notifications pane with live alert-zone preview.** Separated limit
  alerts from `General` and added a real-time color-coded threshold bar paired
  with continuous sliders and steppers for warning and critical thresholds.

### Changed
- **Requires macOS 26+ (Tahoe) and native Liquid Glass chrome.** Raised the
  minimum macOS target to `26.0` (Swift 6.2 / `macos-26` CI & release builds).
  The menu-bar panel now renders on native `NSGlassEffectView` with concentric
  corners (`26pt` outer / `16pt` inner sheets), interactive Liquid Glass dock
  and scope pills, crisp non-bouncing provider transitions, and smooth numeric
  readouts.

### Removed
- **Removed cross-device cost sync and API pricing estimation.** Dropped the
  multi-device sync folder ledger, `Devices` settings tab, remote LiteLLM
  pricing catalog fetches, and legacy estimated-cost views. Claude Code and
  Codex refreshes now scan local session logs once for `LocalUsageReport`
  (tokens, prompt-cache hit rates, and Claude-reported costs). Retired local
  app-owned ledger/cache files are cleaned up silently on startup without
  touching any external user sync folder.

### 中文

- **全新 macOS 26 侧边栏设置窗口**：重构为 4 分区浮动液态玻璃侧边栏
  （`General`、`Providers`、`Notifications`、`About`），支持键盘上下切换与侧边栏状态提示点。
- **统一 Providers 与内联 Statusline 控制**：将 Claude Code 和 Antigravity CLI 的
  statusline 接入状态与操作（`Connect` / `Disconnect` / `Reconnect` / `Reveal` / `Reset`）
  直接整合进对应工具行内，消除原先上下重复展示的割裂感，并在下方提供统一的自定义网关入口。
- **独立 Notifications 提醒页**：从 General 拆分出独立额度提醒页面，新增实时三段式
  `Alert zones` 阈值预览条，配合平滑滑块与步进器调节警告与危急阈值。
- **升级至 macOS 26+ 与原生 Liquid Glass 质感**：最低系统版本提升至 macOS 26.0（CI 与
  Release 同步切至 `macos-26`）；菜单栏弹窗改用原生 `NSGlassEffectView` 浮动面板与同心圆角，
  交互控件接入液态玻璃反馈，并优化了切页与高度缩放动效，消除顶部灰条闪烁。
- **移除跨设备成本同步与 API 定价估算体系**：移除跨设备账本同步、`Devices` 设置页、
  远端价格表拉取及遗留旧视图；Claude Code 与 Codex 每次刷新仅单次扫描本地日志生成用量图表
  （保留 token、缓存命中率及 Claude 日志原生费用）。启动时自动静默清理本机遗留账本与缓存文件，
  不会触碰用户外部同步文件夹。

## v0.20.0 — 2026-11-27

### Added
- **Antigravity 2.0 grouped quotas and CLI statusline support.** Live local
  language server probing now reads grouped rolling `7d` / `5h` buckets via
  `RetrieveUserQuotaSummary` (with pace and runway projection), while keeping
  fallback to legacy per-model quotas. When live process RPC is unavailable
  (such as Antigravity 2.34+ private stdin bridge tokens or CLI-only sessions),
  opt in under **Settings → Providers → Statusline Integrations** to capture
  local quota snapshots from Antigravity CLI (`agy`) via `--antigravity-statusline`
  while preserving existing `statusLine` commands and settings.
- **Local usage charts for Claude Code, Codex, and Antigravity.** Switch between
  today's hourly activity and a 30-day trend directly inside the provider card,
  and hover any bar to inspect token totals, prompt-cache hit rate, and
  Claude-reported costs by model. Antigravity reads local conversation
  transcripts from `~/.gemini/antigravity/brain/`.
- **Claude Code local profile display and reset credits.** Displays cached email
  and plan name from local `.claude.json` (display-only, never written to
  snapshots or sync) and surfaces reset-credit grants reported by Claude
  statusline snapshots.

### Changed
- **Direct provider-first popover.** Opens straight to the active provider with
  a compact capsule dock and amber attention dot instead of a separate Overview
  tab.
- **Redesigned Statusline Integrations settings.** Claude Code and Antigravity
  CLI now share one compact **Statusline Integrations** card showing live
  connection status, last receipt timestamp, and a single contextual action
  (`Connect`, `Disconnect`, one-click `Reconnect` after moving the app, or
  `Reveal` / `Reset` when edited externally).

### 中文

- **支持 Antigravity 2.0 分组额度与 CLI statusline 接入**：本地 language server
  探测新增 `RetrieveUserQuotaSummary` 分组滚动额度（`7d` / `5h` 窗口与 pace
  预测），并保留旧版单模型额度回退。当本地进程 RPC 不可用（例如 Antigravity
  2.34+ 私有 stdin token 或纯 `agy` CLI 场景）时，可在 **Settings → Providers →
  Statusline Integrations** 启用 Antigravity CLI (`agy`) statusline 接入，
  完整保留原有命令与配置，快照仅存本机、过期自动隐藏且仅有效快照触发通知。
- **新增本地模型用量图表（Claude Code / Codex / Antigravity）**：支持在今日按小时
  与近 30 天趋势之间切换，悬停柱条查看分模型 token、缓存命中率及 Claude
  本地日志费用；Antigravity 从 `~/.gemini/antigravity/brain/` 读取本地对话日志。
- **Claude Code 本地账号展示与 Reset Credits**：从本机 `.claude.json` 仅作展示
  读取邮箱和套餐（不写入快照与同步），并支持展示 statusline 上报的重置额度。
- **精简弹窗与 Statusline 设置界面**：弹窗直接打开当前 provider，通过顶部胶囊栏切换；
  Settings → Providers 合并为一张 **Statusline Integrations** 状态卡，实时识别未接入、
  已接入、等待数据、应用路径变动（一键 Reconnect）及外部改动（Reveal / Reset）。

## v0.19.1 — 2026-11-03

### Changed
- **Claude quota from official statusline data.** Enable the integration in
  **Settings → Providers → Claude Code statusline**. MyUsage reads private local
  snapshots instead of reading Claude OAuth credentials, querying usage/profile
  APIs, or launching Claude Code to probe or renew credentials. Existing
  statusline commands retain their input, output, and other settings; their own
  credential or network behavior remains unchanged.
- **Dated quota snapshots.** Overview and Claude Detail show the local receipt
  date/time and relative age. Missing windows remain unknown; expired windows
  disappear from current limits. Refresh only rereads local files. When Claude
  Code stops or provides no new data, MyUsage can only show a dated old snapshot.
  Email and plan are not provided by this source. Local JSONL costs, tokens,
  and the existing sync ledger remain separate from subscription quota.

### Fixed
- **Suppress Claude alerts from unusable snapshots.** Only valid, enabled Claude
  data can generate new quota notifications. Old, disconnected, waiting, or
  damaged data does not dispatch alerts or advance the saved notification tier.

### 中文

- **Claude 额度改读官方 statusline**：在 **Settings → Providers → Claude Code
  statusline** 明确启用。MyUsage 不再读取 Claude OAuth 凭据、请求用量/资料接口，
  或启动 Claude Code 探测、续期。保留原 statusline 的输入、输出和其他设置；
  原脚本自己的凭据读取或网络行为保持原样。
- **明确快照时间和状态**：Overview 与 Claude 详情显示本地接收日期、时间和距今
  时长。缺失窗口保持未知，已重置窗口不再作为当前额度。刷新只重读本地文件；
  Claude Code 未运行或没有新数据时，只能展示带时间标记的旧快照。邮箱、套餐
  显示未提供。本地 JSONL 成本、token 和已有同步账本与订阅额度分开。
- **修复旧快照触发额度通知**：只有有效且启用的 Claude 数据才能生成新通知。
  旧数据、断开接入、等待数据和损坏状态均不发送通知，也不推进通知等级。

## v0.19.0 — 2026-11-03

Release automation stopped during test compilation on Xcode 16. No application
artifact was published. The changes are included in **v0.19.1**.

### 中文

Xcode 16 下的测试编译失败，未生成发布产物。相关改动包含在 **v0.19.1**。

## v0.18.2 — 2026-09-23

### Fixed
- **Recover saved gateway keys after app updates.** Updating or rebuilding
  an ad-hoc signed app can require Keychain authorization again. MyUsage now
  distinguishes this from a missing key. Click **Refresh**, or leave the key
  empty in **Edit Gateway → Check Usage Access**, and choose **Always Allow**
  in the system dialog to restore access without re-entering the API key.
  Background refreshes stay silent, and cancelling authorization preserves
  the saved key and connection. A later build may require authorization again.

### 中文

- **修复更新后已保存的网关 key 无法读取**：更新或重新编译 ad-hoc 签名应用后，
  Keychain 可能要求重新授权。现在会明确区分授权失败和 key 缺失；点击
  **Refresh**，或在 **Edit Gateway** 中将 key 留空并点击 **Check Usage Access**，
  然后在系统弹窗中选择 **Always Allow（始终允许）**，即可恢复访问，无须重填
  API key。后台刷新不弹窗，取消授权会保留原 key 和连接；后续更换构建仍可能
  需要再次授权。

## v0.18.1 — 2026-09-22

### Fixed
- **LiteLLM model aliases and usage.** Model details now read aliases and
  metrics from `model_groups`, matching the names used in Codex and Claude
  Code and preserving request totals that include failures. Deployment-level
  `models` could show internal names such as `custom-model-b12` and omit
  failed requests. Missing model groups leave model details unavailable
  while preserving daily totals.

### 中文

- **修复 LiteLLM 模型别名与统计来源**：模型明细改读 `model_groups`，展示
  Codex、Claude Code 中使用的别名，并保留该分组上报的含失败请求的请求总数。
  原先读取的部署级 `models` 可能显示 `custom-model-b12` 等内部名称并遗漏
  失败请求。缺少模型分组时不回退到部署级数据，每日总量仍保留。

## v0.18.0 — 2026-09-22

### Added
- **LiteLLM gateway providers.** Add a named connection in Settings → Providers
  with your host and API key. Each connection can be enabled, ordered, edited,
  and tracked in the menu bar independently. Keys stay in the macOS Keychain.
  Check Usage Access verifies the gateway's read-only usage APIs.
- **Gateway budgets and monthly usage.** View account or key budget usage and,
  where supported by the deployment, UTC month-to-date costs, model breakdowns,
  and tokens. Budget periods remain distinct from calendar-month history;
  missing permissions, incomplete data, and failed refreshes have explicit
  states. Gateway costs stay separate from local estimates and device sync.

### Changed
- **Provider tabs scroll horizontally.** Overview stays fixed, the selected
  provider stays visible, and an overflow menu gives direct access to longer
  provider lists.
- **Compact gateway details.** One refresh timestamp, four token counters,
  and no duplicate budget-spend row. Zero-cost models are hidden without
  changing token totals; positive costs below one cent display as `<$0.01`.
  A train icon based on LiteLLM's mark adapts to light and dark menu bars.

### 中文

- **新增 LiteLLM 网关 provider**：在 Settings → Providers 配置名称、host 和
  API key；每个连接独立启停、排序、编辑和菜单栏追踪。凭据保存在 macOS
  Keychain，Check Usage Access 通过只读用量 API 检查访问权限。
- **展示网关额度与本月用量**：支持账户或 key 的预算消费，以及部署允许读取的
  UTC 月累计费用、模型分解和 token。预算周期与自然月历史分别展示；权限不足、
  数据不完整和刷新失败明确提示。网关费用不与本地估价或设备同步数据求和。
- **顶部 provider 横向滚动**：Overview 固定，当前选中项自动进入可见范围；
  内容溢出时可从全部 provider 菜单直接跳转。
- **精简网关详情**：更新时间只保留一处，token 只保留四列，删除重复预算消费行。
  零费用模型隐藏但保留其 token 总量，非零微额费用显示 `<$0.01`；LiteLLM
  列车图标适配菜单栏明暗外观。

## v0.17.2 — 2026-09-22

The LiteLLM gateway release was initially published under this patch version.
It is superseded by **v0.18.0**, which uses the minor version appropriate for
these new features. The application features are the same; use v0.18.0.

### 中文

LiteLLM 网关功能最初误用了此补丁版本号发布。新增功能应升级次版本号，
现由 **v0.18.0** 接替；功能内容相同，请使用 v0.18.0。

## v0.17.1 — 2026-08-05

### Fixed
- **The cache TTL notice was permanent.** It read the trailing two *usable
  rows* of the ledger series rather than the trailing two calendar days, so a
  gap in usage pinned the verdict to whenever the user last worked hard: a
  downgrade measured on 2026-08-01 was still on screen four days later, beside
  a 5-hour bar reading 0% used. The share was volume-weighted across those
  rows too, so a clean current day contributing 2% of the writes could not
  clear it. The verdict is now read off the current day only, needs 500k cache
  writes before it will call one, and is drawn only while the 5-hour window is
  actually near its cap — which is the condition that causes the downgrade in
  the first place.
- **"Today" was frequently not today.** A quiet day falls below the volume
  floor and the headline falls back to the last day that clears it. That day
  was still captioned "today", so week-old numbers read as current. The
  section now names the day it is describing.

### Removed
- **The cache-hit meter.** Across this app's own ledger the ratio never leaves
  91–98% on any day with real volume, while the effective rate over the same
  days swings 5×. The bar was always nearly full, no reading of it changed
  anything, and the rate already absorbs it — a cache that stops working shows
  up as a more expensive million tokens. The absolute re-cached count stays in
  the footnote.

### 中文

- **修复缓存 TTL 提示常驻不消**：判定窗口取的是 ledger 序列的最后两个**有效行**，
  而不是最后两个日历日。中间几天不用，结论就会一直钉在你上次重度使用的那天：
  2026-08-01 测到的降级，四天后仍然挂在面板上，旁边的 5-hour 却写着 0% used。
  份额还是按写入量跨日加权的，于是干净的当天只占 2% 写入量，根本压不下去。
  现在只读当天，且要求当天至少有 50 万缓存写入才下结论，并且只在 5 小时窗口
  确实接近打满时才显示 —— 那正是触发降级的前提条件。
- **修复「today」经常不是今天**：清闲的一天达不到volume门槛，头条会回退到最近一个
  达标的日子，但标签仍写着 today，于是一周前的数字被当成当前数据读。现在标注的是
  它真正描述的那一天。
- **删除缓存命中率条**：用本 app 自己的 ledger 实测，任何有真实用量的一天，命中率
  都在 91%–98% 之间，而同期等效单价摆动 5 倍。那根条永远接近满格，怎么读都不改变
  任何决定，而且单价本来就已经吸收了它 —— 缓存失效会直接表现为「每百万 token 更贵」。
  re-cached 的绝对值仍保留在注脚里。

## v0.17.0 — 2026-08-01

### Added
- **Token efficiency replaces the raw token counters.** The four counters
  (total / input / output / cache) described the same shape every day — for an
  agentic client roughly 99% of tokens are prompt and 97% of those are cache
  reads — so nothing in them moved. In their place: the effective rate in
  dollars per million tokens, which absorbs both model mix and cache efficiency
  and has real range (measured $0.74–$3.89 across 30 days), a 14-day trend, and
  a cache-hit meter. The headline is the current day against a median of the
  recent ones — an average over the whole window is the one shape guaranteed to
  hide the anomaly the reading exists to catch. Token volume stays as a
  footnote, where it serves as the denominator rather than a headline.
- **Cache TTL downgrade notice.** Exhausting the 5-hour quota makes the server
  hand back the 5-minute prompt cache instead of the 1-hour one, after which
  context stops surviving ordinary idle gaps and is rebuilt several times as
  often. Nothing surfaced this before. MyUsage already tracks the 5-hour limit,
  so it can name the cause and the recovery condition rather than just raising
  an alarm.

### Fixed
- **Cache writes were charged at the wrong rate.** Claude bills the 5-minute
  prompt cache at 1.25x input and the 1-hour one at 2x. Both the transcript and
  the upstream price table carry the distinction and MyUsage discarded it on
  both sides, so nearly every Claude cache write — Claude Code uses the 1-hour
  TTL — was priced at the cheaper rate. Measured on one account, August to date
  moved from $92.99 to $112.10. Existing installs pick the corrected rates up
  when the 24-hour pricing cache next refreshes; pre-split history is left at
  its recorded value rather than revalued on a guess. **Expect cost figures to
  step up by roughly 10-15% after upgrading** — that is the correction landing,
  not new spend.

### 中文

- **Token efficiency 取代原始计数器**：Total / Input / Output / Cache 四个数每天
  讲同一句话（约 99% 是 prompt，其中 97% 是 cache read），形状永远不变。改为展示
  等效单价 $/Mtok —— 它同时吸收模型组合与缓存效率，实测 30 天区间 $0.74–$3.89，
  是唯一有真实动态范围的指标 —— 外加 14 天趋势线和缓存命中率条。token 总量降为注脚，
  在那里当分母而不是头条。
- **缓存 TTL 降级提示**：打满 5 小时配额后，服务端会把 1 小时缓存换成 5 分钟的，
  此后上下文撑不过正常的空闲间隔，重建次数成倍增加。此前没有任何工具展示这件事。
  MyUsage 本来就在跟踪 5 小时限额，因此能同时说明成因和恢复条件，而不是只报警。
- **修复缓存写入计价错档**：Claude 的 5 分钟缓存按 input 的 1.25 倍计费，1 小时按
  2 倍。transcript 和上游价格表都提供了这个区分，而 MyUsage 两边都丢掉了 —— Claude
  Code 用的正是 1 小时档，于是几乎所有 Claude 缓存写入都按便宜的档位计价。实测某账号
  8 月至今由 $92.99 修正为 $112.10。存量安装在 24 小时价格缓存刷新后自动生效；
  拆分之前的历史保留原值，不做凭空重估。**升级后成本数字会上调约 10–15%**，
  那是修正生效，不是新增花费。

## v0.16.4 — 2026-08-01

### Fixed
- **Monthly cost estimate counted rows from previous months.** The scan
  selected log *files* by modification time but then counted every row inside
  them, so a session resumed today charged its entire back-history to the
  current month. On 2026-08-01 that reported ~$123 against a real August spend
  of ~$11, pulling in 50.4M July cache-read tokens. Rows are now filtered by
  their own timestamp; undated rows still fall back to the file's mtime. The
  popover usually showed the correct ledger figure instead, so this was mostly
  visible before the ledger had data for the month — a fresh install, or the
  first refresh after a month rolls over.

### Changed
- **Per-model weekly caps are now first-class limits.** Plans that report
  model-scoped weekly caps (`weekly_scoped` — Fable, Opus, …) rendered them on
  a small secondary rail, visually unlike the 5-hour and Weekly instruments
  they belong beside. They now use the same instrument: same bar, same
  percentage, their own reset and their own 7-day pace. Because they are real
  quotas, they also compete for the Overview focus — a Fable cap at 98% is the
  binding constraint even while a pooled weekly bar reads 40%, and that used to
  be invisible there. Product caps (Daily Routines, OAuth apps) stay on the
  compact rail; they are not capacity in the same sense.
- **Estimated weekly split is limited to the leading model.** Enumerating every
  family repeated the cost chart's legend and padded the page with derived
  numbers. Only the model actually driving the week gets a row, chosen by
  share rather than by name.
- **Per-model rows moved above `Additional limits`.** Everything that is
  capacity now reads top to bottom without a secondary rail interrupting it.

### 中文

- **修复月度成本估算把往月的数据算进来**：扫描按文件修改时间筛选，却统计了文件里
  的**全部**行——今天续上的会话会把它整段历史都算进当月。2026-08-01 实测报出
  ~$123，而 8 月真实花费只有 ~$11，多算了 5040 万个 7 月的 cache-read token。
  现在按每行自己的时间戳过滤，没有时间戳的行仍回落到文件 mtime。面板通常显示的是
  ledger 的正确数字，所以这个偏差主要出现在 ledger 当月还没有数据时——新装，
  或跨月后的第一次刷新。
- **分模型行挪到 `Additional limits` 上方**：属于「容量」的东西现在从上到下连续排列，
  中间不再被次级条打断。

- **分模型周限额升为一等限额**：API 返回分模型周限额（`weekly_scoped`，如 Fable、
  Opus）的套餐，此前用的是次级小条，和它旁边的 5-hour / Weekly 完全不是一套视觉。
  现在改用同一个 instrument：同样的进度条、同样的百分比，reset 和 pace 都用它自己的
  7 天窗口算。既然是真配额，它也会参与 Overview 的焦点竞争——Fable 打到 98%
  而汇总 Weekly 才 40% 时，那才是真正卡住你的那条，以前在 Overview 完全看不见。
  Daily Routines、OAuth apps 这类 product 限额留在紧凑条上，它们不是同一种「容量」。
- **本地估算的周内分模型只保留占比最高的那个**：全部列出来既重复了下方成本图的图例，
  又用一堆推算数字撑长页面。现在只显示真正吃掉这周额度的那个模型，按占比选，不绑模型名。

## v0.16.3 — 2026-07-31

### Added
- **Weekly usage by model.** Pooled Claude plans (Max included) report only
  `session` and `weekly_all` — no per-model caps — so Fable never had a bar to
  appear in. The Claude detail page now splits the Weekly limit into estimated
  per-model shares from the local cost ledger: the rows sum to the Weekly
  percentage and sit directly under it, sharing its reset and pace rather than
  inventing their own. Marked `estimated`, and suppressed entirely whenever the
  API does report real model-scoped caps.

### Fixed
- **No more daily Keychain password prompts.** The Claude CLI writes its
  rotated OAuth token with `security add-generic-password -U`, which resets
  the Keychain item's ACL *partition list* to `apple-tool:` — silently
  revoking the "Always Allow" grant roughly every 8 hours and forcing a new
  password panel. MyUsage now reads that item through `/usr/bin/security`,
  whose `apple-tool:` identity is the one the CLI's own write keeps
  authorized, so rotation no longer costs a prompt. No ACL or signing change
  is involved; Developer ID signing would not have fixed this, because the
  reset clears every partition, not just ad-hoc ones. Full analysis in
  `docs/claude-keychain-prompt-bug.md`.

### 中文

- **不再每天弹钥匙串密码框**：Claude CLI 用 `security add-generic-password -U`
  写轮转后的 OAuth token，而这条命令会把钥匙串条目的 ACL **partition list**
  重置成只剩 `apple-tool:`——等于每约 8 小时静默作废一次「始终允许」，于是又弹一次
  密码框。现在 MyUsage 改走 `/usr/bin/security` 读取该条目：它的 `apple-tool:`
  身份正是 CLI 自己的写入唯一会保留的那一个，轮转不再产生弹窗。不改 ACL、不改签名；
  顺带纠正一个旧结论——Developer ID 签名解决不了这个问题，因为重置会清掉*所有*
  partition，不只 ad-hoc 的那种。完整分析见 `docs/claude-keychain-prompt-bug.md`。
- **周用量分模型展示**：汇总型 Claude 套餐（含 Max）只返回 `session` 和
  `weekly_all`，没有任何分模型配额，Fable 因此从来就没有条可展示。现在 Claude
  详情页用本地成本 ledger 把 Weekly 限额拆成各模型的估算占比：各行之和等于 Weekly
  百分比，紧贴其下方，**reset 和 pace 直接沿用 Weekly 的**，不另造一套。标注
  `estimated`；一旦 API 真的返回分模型配额，该区域自动让位。

## v0.16.2 — 2026-07-27

### Added
- **Claude additional limits.** Claude Detail now surfaces model- and
  product-specific weekly caps such as Fable and Daily Routines in one
  compact `Additional limits` section. Structured rate-limit entries and
  legacy response aliases are both supported and deduplicated, so future
  caps can appear without a per-model UI change.

### Changed
- **More compact rolling limits.** The 5-hour and Weekly regions use smaller
  14pt percentages and tighter spacing. Detail always presents 5-hour before
  Weekly for predictable scanning, while Overview continues to prioritize
  whichever window carries the highest risk.
- **Provider-themed cost charts.** Model stacks and legend markers now use
  opacity steps of the provider's own restrained tint, replacing unrelated
  categorical colors with a more cohesive Claude or Codex palette.

### 中文

- **Claude 附加限额**：Claude 详情页会在紧凑的 `Additional limits` 区域展示
  Fable、Daily Routines 等模型或产品级周限额。解析同时兼容结构化
  rate-limit entries 与旧响应字段别名，并自动去重；未来新增限额无需逐个修改 UI。
- **滚动限额更紧凑**：5-hour 与 Weekly 使用更小的 14pt 百分比和更紧凑的间距；
  详情页固定按 5-hour → Weekly 展示，Overview 仍优先显示风险最高的窗口。
- **成本图回归 provider 主题色**：模型堆叠柱和图例标识改用 provider 克制主题色
  的不同透明度，不再混用无关分类色；Claude 与 Codex 的视觉更统一协调。

## v0.16.1 — 2026-07-24

### Changed
- **Distinct per-model colors in the cost chart.** Each model family now gets
  its own validated, colorblind-safe hue instead of shades of a single
  provider color, so a heavy model (for example Fable) reads as its own
  series rather than a darker version of the one above it. Colors are keyed
  to the model name — they stay put when spend rankings shift — and any new
  model is assigned a color automatically, with no per-model code.
- **Tighter popover.** Panel width trimmed 348 → 330 pt.

### Fixed
- **Consistent footer timestamp.** The "Updated …" label and its relative
  time now share one font, size, and color instead of three mismatched
  treatments.

### Removed
- **Dead "Show Claude per-model bars" setting.** The toggle stopped driving
  any UI after the popover redesign; removed it and its stored preference.
  Per-model weekly bars require per-model caps in the API, which pooled
  plans (including Max) don't expose.

### 中文

- **成本图分模型独立配色**:每个模型有自己经过校验的、色盲安全的颜色,不再是同一
  provider 色的深浅,重度模型(如 Fable)一眼可辨。颜色按模型名固定,花费排名变化
  也不换色;新模型自动分配颜色,无需为每个模型改代码。
- **面板更紧凑**:宽度 348 → 330 pt。
- **修复底栏时间戳字体不一致**:"Updated …" 标签与相对时间现在统一字体、字号、颜色。
- **移除失效的 "Show Claude per-model bars" 开关**:改版后它已不控制任何 UI,连同
  其存储的偏好一并删除。分模型周限额条需要 API 返回分模型配额,而汇总型套餐
  (包括 Max)并不提供。

## v0.16.0 — 2026-07-23

### Added
- **Synced 30-day token usage.** Claude and Codex Detail now show
  Total / Input / Output / Cache tokens across all ledger accounts and
  synced Macs. The v3 ledger wire format carries daily token buckets while
  remaining compatible with existing v1/v2 data.
- **Per-model cost inspection.** The 30-day chart now pairs its stable model
  colors with a vertical cost breakdown. The default state shows each
  model's rolling total; hovering a day swaps the header to that day's total
  and the same rows to daily model costs without shifting the layout.

### Changed
- **Clean-glass popover refresh.** Provider comparison and Detail use a
  quieter translucent surface, restrained provider color, tighter
  navigation, clearer account identity, and a more balanced information
  hierarchy. The previous card-view implementation and its unused visual
  components have been removed.
- **Actionable capacity pace.** Rolling limits now describe distance from
  the pace marker as a familiar **reserve** or **deficit**, then add the
  concrete outcome — **Runs out in…** or **Lasts until reset** — once the
  projection is reliable.
- **More compact provider detail.** Codex reset credits collapse to one
  summary row with expandable expiry details. Cost scopes, chart spacing,
  usage typography, provider identity, Overview alignment, row hover
  feedback, and refresh progress have all been refined.

### Fixed
- Early in a rolling window, clearly accelerated usage no longer falls
  through the projection reliability gate and incorrectly reports
  **On track**. Detail, Overview attention counts, and provider ordering now
  share the same pace-risk fallback.
- Claude retains an explicit credential-recovery path when automatic account
  discovery cannot read the CLI credential, and release checksums now use
  portable relative paths.

### 中文
- **同步的 30 天 Token 用量**：Claude / Codex 详情页新增
  Total / Input / Output / Cache，汇总所有 ledger 账户与同步 Mac；v3
  ledger 传输每日 token bucket，同时继续兼容 v1/v2 数据。
- **按模型查看成本**：30 天图表下方改为稳定的纵向 model cost 明细；默认
  显示各模型滚动 30 天成本，悬停某天时，header 切换为当天总成本，同一组
  行原位切换为当天各模型成本，不换序、不跳高。
- **Clean Glass 弹窗刷新**：Overview 与 Detail 使用更克制的半透明层次、
  provider 色、紧凑导航、清晰账户身份和更平衡的信息结构；旧卡片视图及未使用
  的视觉组件已删除。
- **可行动的容量 pace**：滚动额度用 **reserve / deficit** 表达与 pace
  刻度的距离；投影可靠后，再补充 **Runs out in… / Lasts until reset**
  的具体结果。
- **更紧凑的 provider 详情**：Codex reset credits 收成一行摘要，点击可展开
  过期明细；同时优化成本 scope、图表间距、usage 字号、provider 身份、
  Overview 对齐、行 hover 与刷新反馈。
- 修复滚动窗口早期的告警盲区：明显超速不再因投影可靠性门控而误报
  **On track**；Detail、Overview attention 数量和 provider 排序现在共用
  同一套 pace-risk 兜底逻辑。
- Claude 在自动账户发现读不到 CLI 凭据时仍提供明确的手动恢复入口；发布
  checksum 改用可移植的相对路径。

## v0.15.1 — 2026-07-22

### Added
- **Codex reset-credit inventory.** MyUsage now reads Codex's reset-credit
  endpoint and shows the authoritative available count, the next expiry,
  and every reported expiry time. Expired or non-available records are
  filtered; malformed or contradictory responses are shown as unavailable
  rather than guessed.
- **Focus Overview.** With two or more providers, Overview promotes one
  actionable capacity window, keeps the focused provider's other windows
  in context, and orders the remaining providers by pressure in a compact
  watchlist. Reliable projected overshoots and high usage outrank routine
  resets; otherwise the next reset wins.

### Changed
- **400pt capacity console.** The popover now has a stable, roomier width
  and content-driven height. One enabled provider skips Overview and tabs
  entirely; two or more providers get the Focus view and a flat icon rail.
- **Deck provider detail.** Rolling limits become large side-by-side
  instruments with full-length segmented rails, pace markers, reset timing,
  and explicit projection text. Cost and 30-day history remain at the
  bottom, after capacity and reset credits.
- **Compact action rail.** Refresh, Settings, Update, About, and Quit remain
  available in a 44pt footer instead of a tall vertical menu.

### Fixed
- Xcode 16 CI compatibility for the DEBUG preview-provider injection path.
- Claude's legacy CLI Keychain item is recognized correctly when a silent
  no-UI read is blocked by its ACL; long provider errors remain complete and
  retry delays use human units.
- Provider navigation labels and the cost chart's final x-axis label no
  longer crowd or truncate.

### 中文
- 修复 DEBUG Preview provider 注入路径在 Xcode 16 CI 上的编译兼容性。
- **Codex reset credit 库存**：读取真实的 reset-credit 接口，显示官方可用
  次数、最近过期时间与全部已上报的过期时间；已过期/非 available 条目会被
  过滤，格式错误或相互矛盾的响应只显示 Unavailable，绝不猜数。
- **Focus Overview**：启用两个及以上 provider 时，突出一个最值得行动的
  容量窗口，同时保留该 provider 的其他窗口，并把其余 provider 按压力排序
  成紧凑 watchlist；可靠的超额预测和高占用优先，否则选择最近 reset。
- **固定 400pt 容量控制台**：宽度更从容、高度随内容变化；单 provider 直接
  进入详情，不再显示无意义的 Overview/Tab；多 provider 使用扁平图标导航。
- **Deck 详情页**：滚动额度改为并排大仪表，完整显示刻度、pace、reset 时间
  与超额预测；成本和 30 天历史统一放到底部，排在容量与 reset credits 之后。
- **紧凑操作栏**：Refresh / Settings / Update / About / Quit 功能保留，但页脚
  从高占用的竖排菜单收敛为 44pt 图标操作栏。
- 修复 Claude 旧 CLI Keychain 条目在静默读取被 ACL 拒绝时无法识别的问题；
  provider 长错误不再截断，重试时间使用可读单位；导航和成本图表末端标签不再
  拥挤或裁切。

## v0.14.0 — 2026-07-17

### Added
- **Overview summary tiles.** The Overview tab now opens with a
  three-tile strip — today's estimated spend (with a neutral
  vs-7-day-average delta), this month's total, and the next window to
  reset across every provider — shown whenever two or more providers
  are enabled.
- **At-a-glance pressure everywhere.** Each provider's tab carries a
  2pt usage micro-bar (its worst window, severity-tinted), each card
  gains a one-word status chip (**Healthy / Watch / Critical**), and
  the monthly-cost row gains a 14-day trend sparkline — so you can read
  the whole popover without switching tabs.
- **Always-on pace.** Every rolling-window bar now shows where you'd be
  on a steady burn (a notch on the bar and a `pace N%` readout), not
  just when an overshoot is predicted.
- **Richer provider detail.** A provider's own tab shows a 2×2 stat
  grid — today's cost, pace, credit balance, and a **multi-device
  spend split** — plus an account row (email · plan · device count).

### Changed
- **Popover redesign.** Neutral card surfaces with crisp hairlines
  replace the old brand-gradient washes; usage bars become segmented
  tick rails; the layout is roomier throughout (wider panel, more space
  between and inside cards) and each provider tab now shows its name.
- **Bottom action menu.** The lone settings gear is replaced by a
  vertical menu — Refresh, Settings…, About / Update, Quit — the way a
  menu-bar dropdown reads. Refresh moves here from the panel header, and
  the update-available indicator moves onto the About row.

### Fixed
- **Keychain prompt on launch.** Reading the Claude CLI's credentials no
  longer risks throwing the "enter your login keychain password" dialog
  and blocking startup — the legacy login-keychain ACL prompt is now
  suppressed on the silent no-UI probe.

### 中文
- **概览汇总条**：Overview 顶部新增三枚 stat tile —— 今日预估花费（带
  与 7 日均值的中性对比）、本月总额、跨 provider 最近解锁的窗口；启用
  ≥2 个 provider 时显示。
- **一眼看全压力**：每个 provider 的 tab 带 2pt 用量微条（最紧窗口、按
  严重度着色），每张卡加一句状态 chip（Healthy / Watch / Critical），
  月度成本行加 14 天趋势缩影 —— 不切 tab 也能读完整个弹窗。
- **常驻 pace**：每根滚动窗口条都显示匀速消耗此刻应处的位置（条上刻度
  线 + `pace N%`），不再只在预测超标时才出现。
- **更丰富的详情页**：provider 自己的 tab 显示 2×2 指标网格（今日成本、
  pace、额度余额、多设备花费占比）+ 账户行（email · 计划 · 设备数）。
- **弹窗改版**：中性卡面 + 细线取代品牌渐变；用量条改分段刻度；整体更
  宽松（面板加宽、卡片内外留白加大），每个 provider tab 显示名字。
- **底部动作菜单**：孤零零的齿轮换成竖排菜单 —— Refresh / Settings… /
  About·Update / Quit，像菜单栏下拉该有的样子；刷新键从头部移到这里，
  更新提示移到 About 行。
- **修复启动时的钥匙串弹框**：读取 Claude CLI 凭据不再可能弹出“输入
  登录钥匙串密码”对话框并卡住启动 —— 旧式登录钥匙串的 ACL 弹框已在
  静默探测路径上被压制。

## v0.13.0 — 2026-07-16

### Added
- **Tabbed popover.** The panel now opens on an Overview (the full card
  stack) with a segmented tab strip — one brand-tile tab per enabled
  provider. A provider's own tab shows its expanded card: hero stat
  tiles (**today's estimated cost**, **pace** — the projected
  end-of-window position with a reserve/deficit readout, severity
  tinted — and the **credit balance** where the account has one).
- **Separate menu-bar icons mode.** Settings → Menu Bar → Icons:
  `One per provider` gives each enabled provider its own status item
  (brand icon + its own label text) whose panel shows only that
  provider. Toggling the mode or a provider rebuilds the bar live.
- **30-day daily cost chart**, stacked by model family, on the Claude
  and Codex tabs — fed by the multi-device ledger, with a CVD-validated
  palette and a hover readout of each day's date + total.
- **Self-updating model prices.** Pricing now refreshes from LiteLLM's
  public price table (at most once per 24h, cached on disk, bundled
  fallback) — new models price correctly the day they're listed instead
  of waiting for an app release. A price update forces exactly one
  monthly-cost recompute.
- **Hands-off Claude token refresh.** When the access token expires,
  MyUsage runs the Claude CLI briefly on a PTY so the CLI itself
  rotates the Keychain entry, then continues with the fresh token — the
  "Run `claude` once in Terminal" hint is now just the fallback.
  MyUsage still never touches the OAuth refresh endpoint.
- **Far fewer Keychain password prompts.** Claude credentials load
  through a prompt-minimizing chain: credentials file → the CLI's
  Keychain item via silent no-UI probes → MyUsage's own cached copy.
  The "Always Allow" dialog can only appear once, is rate-limited, and
  an explicit denial backs off for 8 hours. Dev builds (anything not
  running from an .app bundle) never prompt at all.

### Changed
- **Codex windows classify by actual duration.** Plans that only have a
  weekly limit no longer render it as a bogus "5-hour" bar.
- **Codex daily costs now attribute per model** (e.g. "GPT-5.2 Codex")
  in the ledger and the chart, matching Claude.
- **Bundled prices refreshed for the 2026 model generation** — adds
  Claude Fable 5 / Sonnet 5 / Opus 4.6–4.8 and the GPT-5.1–5.4
  families, and fixes Opus 4.5+ being over-priced at legacy Opus 4
  rates via prefix collision (monthly estimates were inflated).
- **Visual refresh**: brand-tinted card gradients and borders, thicker
  limit bars with a subtle sheen, unified severity accents.

### Fixed
- Panels created after a menu-bar layout rebuild could collapse to an
  invisible zero-size window — clicks on status items looked dead and
  the invisible key window kept stealing focus from Settings.
- Settings now activates and comes to the front reliably when opened
  from the popover gear (LSUIElement + macOS cooperative activation).
- Running a dev build via `swift run` no longer crashes at launch
  (UserNotifications requires an .app bundle; notifications are now
  disabled outside one).
- Ledger daily scans cover a trailing 30 days (not just the current
  month), so late-last-month days get model attribution too.

### 中文

- **Tab 式弹窗。** 面板打开即 Overview(完整卡片堆叠),上方分段式 Tab 栏
  每个启用的 provider 一个品牌图标 Tab。provider 自己的 Tab 显示扩展卡片:
  hero 指标贴片(**今日估算成本**、**pace**——按当前速度预测的周期末位置,
  带 reserve/deficit 标注和健康度着色、以及有余额时的 **credit 余额**)。
- **菜单栏多图标模式。** 设置 → Menu Bar → Icons 选 `One per provider`,
  每个启用的 provider 独立菜单栏图标(品牌图标+各自文字),点开只显示该
  provider;切换模式或开关 provider 即时重建菜单栏。
- **30 天每日成本图表**,按模型家族堆叠,位于 Claude / Codex 的 Tab 页,
  数据来自多设备 ledger,配色通过色觉无障碍校验,hover 显示当日日期与金额。
- **模型价格自动更新。** 定价改从 LiteLLM 公开价格表拉取(每 24 小时至多
  一次,磁盘缓存,内置表兜底)——新模型上线当天即可正确计价,不再等发版;
  价格变化只触发一次月成本重算。
- **Claude token 免手动刷新。** access token 过期时,MyUsage 在 PTY 上短暂
  运行 Claude CLI,由 CLI 自己轮转 Keychain 里的 token,然后继续刷新;
  "去终端跑一次 claude" 的提示降级为兜底。MyUsage 依然不碰 OAuth 刷新端点。
- **Keychain 密码弹窗大幅减少。** Claude 凭据按最小弹窗链加载:凭据文件 →
  CLI Keychain 条目的静默探测 → MyUsage 自有缓存副本;"始终允许"对话框至多
  出现一次且有频控,明确拒绝后退避 8 小时;dev 构建(非 .app 运行)完全不弹。

- **Codex 窗口按实际时长分类**,只有周限额的套餐不再显示伪 "5-hour" 条。
- **Codex 每日成本按模型归因**(如 "GPT-5.2 Codex"),与 Claude 一致。
- **内置价格表更新到 2026 模型代际**——新增 Claude Fable 5 / Sonnet 5 /
  Opus 4.6–4.8 与 GPT-5.1–5.4 系列;修复 Opus 4.5+ 因前缀匹配落到旧
  Opus 4 价格导致的月成本虚高。
- **视觉升级**:品牌色卡片渐变与描边、更厚的进度条与微光泽、统一的健康度
  配色。

- 修复菜单栏布局重建后面板可能塌缩为不可见零尺寸窗口的问题(点击图标像
  没反应,且隐形窗口持续抢走 Settings 焦点)。
- 从弹窗齿轮打开 Settings 现在可靠地激活并置顶。
- `swift run` 运行 dev 构建不再启动即崩溃(UserNotifications 需要 .app
  bundle,非 bundle 环境下通知功能自动停用)。
- ledger 每日扫描覆盖最近 30 天(不再只扫当月),上月末的天数也能获得模型
  归因。

## v0.12.0 — 2026-07-11

### Added
- **Per-model weekly caps are back — including the new Fable cap.**
  Anthropic's usage API stopped populating the flat `seven_day_<model>`
  fields (they now return null) and moved every limit into a structured
  `limits` array, where model-scoped weekly caps arrive as `weekly_scoped`
  entries carrying the model's display name. MyUsage now reads that array,
  so the popover's Claude card surfaces each model's separate weekly cap
  again as a peer bar under Weekly — e.g. **Fable** — and will pick up any
  future model-scoped caps automatically. The legacy flat fields remain a
  fallback for older API responses.

### 中文

- **按模型的周额度回来了——包括新的 Fable 额度。** Anthropic 的用量接口不
  再返回扁平的 `seven_day_<模型>` 字段(现在都是 null),改为把所有限额放进
  一个结构化的 `limits` 数组,按模型划分的周额度以 `weekly_scoped` 条目出现,
  并带上模型显示名。MyUsage 现在解析这个数组,于是弹窗里 Claude 卡片的 Weekly
  下方重新显示每个模型独立的周额度条(例如 **Fable**),日后新增的模型额度也
  会自动出现。旧的扁平字段作为老接口响应的回退保留。

## v0.11.1 — 2026-06-05

### Fixed
- **Popover height now tracks its content exactly — no clipping, no
  transparent band, no drift.** `MenuBarExtra(.window)` (shipped in
  v0.11.0) hosts the popover in a system panel that grows to the tallest
  content it has shown and won't shrink back, leaving a transparent strip
  when a shorter layout appears. This replaces it with a self-managed
  `NSStatusItem` + `NSPanel` whose layout follows FluidMenuBarExtra's
  proven recipe: the SwiftUI content is measured at its ideal size but
  always fills the window top-aligned, so it can neither be clipped
  (header/footer cut off) nor expose a transparent gap on shrink. The
  panel resizes downward from the menu bar, animating only while open and
  snapping instantly on first appearance.

### 中文

- **弹窗高度精确贴合内容——不裁切、不透明、不漂移。** v0.11.0 用的
  `MenuBarExtra(.window)` 把弹窗放在一个只涨不缩的系统面板里,内容变矮时
  会留下透明带。现在改用自管的 `NSStatusItem` + `NSPanel`,布局借鉴
  FluidMenuBarExtra 的成熟做法:SwiftUI 内容按真实 ideal 测量、但始终顶
  对齐填满窗口,因此既不会裁掉 header/footer,也不会在收缩时露出透明缝。
  面板从菜单栏向下收放,仅在打开状态下动画,首次出现时直接定位不漂入。

## v0.11.0 — 2026-06-04

### Removed
- **Multi-account per provider.** Removed the swipeable account switcher,
  the per-account snapshot cache, and the Settings → Providers account
  rows. The feature could never deliver its core promise — live usage for
  an account you're *not* currently signed into — because Claude and Codex
  both rotate the OAuth refresh token on every refresh, so polling a
  backgrounded account in the background would revoke the real CLI's
  credentials and log you out. It only ever showed stale snapshots while
  carrying the bulk of the popover's layout complexity. The popover now
  shows the currently signed-in account per provider, full stop.

### Changed
- **Reverted the popover to SwiftUI `MenuBarExtra` rendering.** The
  hand-rolled `NSStatusItem` + `NSPanel` approach computed popover height
  manually and was prone to height jitter and corner artifacts. With the
  multi-account switcher gone, each provider shows a single uniform card,
  so `MenuBarExtra(.window)`'s native content-sizing is both sufficient
  and more stable. The hand-rolled panel/height machinery is deleted.

### Internal
- Pruned now-dead ledger code left behind by the multi-account removal
  (account-scoped queries + the legacy `default → email` migration). The
  ledger's `account_id` column is retained — it's part of cross-device
  sync (see `specs/13-devices-sync-ui.md`) and invisible to the UI.

### 中文

- **移除按 provider 的多账号支持**:删掉可滑动的账号切换卡片、非活跃账号的
  快照缓存,以及 Settings → Providers 里的账号行。这个功能始终无法兑现它的
  核心承诺——查看*当前未登录*账号的实时额度——因为 Claude 和 Codex 每次刷新
  都会轮转 OAuth refresh token,后台刷新一个非活跃账号会使真实 CLI 的凭证失效、
  把你登出。它只能显示陈旧快照,却背了 popover 大部分布局复杂度。现在每个
  provider 只显示当前登录的账号。
- **popover 渲染回退到 SwiftUI `MenuBarExtra`**:手搓的 `NSStatusItem` +
  `NSPanel` 方案手动计算弹窗高度,容易出现高度抖动和圆角残留。多账号切换器
  移除后,每个 provider 只剩一张等高卡片,`MenuBarExtra(.window)` 原生的
  内容自适应既够用又更稳定。手搓的面板/高度逻辑已删除。
- 清理多账号移除后遗留的 ledger 死代码(账号范围查询 + 旧的 `default → email`
  迁移)。ledger 的 `account_id` 列保留——它属于跨设备同步
  (见 `specs/13-devices-sync-ui.md`),对 UI 不可见。

## v0.10.11 — 2026-06-02

### Fixed
- **Popover grew a transparent strip below the footer that kept getting taller.**
  `MenuBarExtra(.window)`'s system panel ratchets up to the tallest content
  it has shown and doesn't reliably shrink — `.fixedSize` only controls
  SwiftUI layout, it can't command the panel to shrink. Replaced
  `MenuBarExtra` with a custom `NSStatusItem` + `NSPanel` that owns its own
  size: a `GeometryReader` measures the SwiftUI content and the panel
  `setFrame`'s to match exactly (growing AND shrinking). The strip is gone
  and the panel can't ratchet up anymore.
- **Account-switch sometimes briefly exposed a clear corner.** Small
  remnant of the previous architecture: implicit `CALayer` animations made
  the rounded corner mask lag the resize. Now the panel owns its size
  end-to-end and the chrome is OS-provided (utility-window rounded
  corners + shadow), so the race is gone.

### 中文

- **弹窗底部长出越来越高的透明带**:`MenuBarExtra(.window)` 的系统面板只
  涨到显示过的最高内容、不可靠地缩回——`.fixedSize` 只管 SwiftUI 排版,
  命令不动面板缩小。把 `MenuBarExtra` 换成自己管的 `NSStatusItem` +
  `NSPanel`,自己测量 SwiftUI 内容高度并 `setFrame`(含变矮),透明带消失,
  也不再棘轮向上。
- **切账号时圆角偶发透明**:原架构的小遗留——隐式 `CALayer` 动画让圆角
  遮罩跟不上 resize。现在面板自己端到端控制尺寸、chrome 由系统提供
  (utility 窗口的圆角 + 阴影),竞态消失。

## v0.10.10 — 2026-05-28

### Fixed
- **Menu-bar refresh icon spun off-center.** The SF Symbol sat on a text
  baseline offset from its frame's geometric center, so rotating it
  orbited/wobbled (more visible after the macOS 26 symbol-rendering
  change). Drawing it as a resizable shape centers it geometrically — it
  now spins in place.
- **Popover lost its rounded corners when tall.** `MenuBarExtra(.window)`'s
  corner mask stopped following a tall `fixedSize` resize on macOS 26,
  exposing a white corner notch in dark mode. The popover now owns its
  chrome — a transparent host window plus a rounded material background
  that tracks the content size — so corners stay rounded at any height.

### Changed
- **Menu-bar percentage now labels its window:** `5h · 90%` / `7d · 62%`.
  It still surfaces whichever window is closest to its limit (the binding
  constraint), but the prefix removes the ambiguity when the number jumps
  between the 5-hour and weekly windows.
- **Providers refresh concurrently.** They were refreshed one after
  another, so Codex/Cursor visibly lagged behind whichever provider went
  first. Each provider's network round-trip now overlaps; the popover
  fills in together.

### 中文

- **菜单栏刷新图标转起来偏心**:SF Symbol 坐在文字基线上、偏离 frame
  几何中心,绕中心转就甩出去(macOS 26 符号渲染改动后更明显)。改成按
  可缩放形状绘制、几何居中,现在原地转。
- **弹窗变高后丢圆角**:`MenuBarExtra(.window)` 的圆角遮罩在 macOS 26
  上不跟随 `fixedSize` 的变高,dark 模式下露出白色角。弹窗现在自己接管
  chrome —— 透明宿主窗口 + 跟随内容尺寸的圆角材质背景 —— 任意高度都
  保持圆角。
- **菜单栏百分比标注窗口**:`5h · 90%` / `7d · 62%`。仍然显示离上限最近
  的那个窗口(binding constraint),但前缀消除了数字在 5 小时 / 周窗口
  间跳变时的歧义。
- **provider 并发刷新**:原先一个接一个刷,Codex/Cursor 明显滞后于第一个
  provider。现在各 provider 的网络请求重叠,弹窗一起填充。

## v0.10.9 — 2026-05-27

### Fixed
- **Account switcher indicator floated far below shorter cards.** v0.10.6
  stacked all account cards at the tallest card's height to avoid resize
  flicker, but that left the switcher dots stranded below a short card
  (e.g. an expired-snapshot card) and miscomputed the popover height when
  an Antigravity card stacked beneath a multi-account provider. Reverted
  to rendering only the selected card with the switcher directly below it,
  so the indicator always hugs the current card and stacked cards lay out
  correctly. Account switches are non-animated so the window resizes in a
  single step instead of flashing its background at the bottom.

### 中文

- **账号切换器 indicator 悬在矮卡下方很远**:v0.10.6 为了消除切换闪条,
  把所有账号卡叠在最高卡的高度上,结果看矮卡时切换点悬在下方很远,且
  多账号卡下面再叠 Antigravity 卡时弹窗高度算错。改回只渲染当前选中的
  卡、切换器紧跟其下,indicator 永远贴着当前卡,叠加卡片也排版正常。
  切换不带动画,窗口一步 resize,不再在底部闪背景。

## v0.10.8 — 2026-05-27

### Changed
- **Settings → About now shows the build number** next to the version
  (`Version 0.10.8 (20)`), and the string is selectable. Two builds can
  share a version string during development; the build number lets you
  confirm exactly which one is running. The bug-report template and the
  "currently running" line in the update banner include it too.

### 中文

- **Settings → About 的版本号后面加上 build no**(`Version 0.10.8 (20)`),
  且可选中复制。开发期两个不同编译可能共用同一版本号,build no 能让你
  确认当前跑的到底是哪个。bug 反馈模板和更新横幅的"当前运行版本"也带上了。

## v0.10.7 — 2026-05-27

### Fixed
- **Codex account info missing for several refreshes (esp. free plans).**
  The account identity (email) was recorded only after a successful
  usage-API fetch — but identity comes from the local `auth.json`, not
  the API. A free account whose first refreshes hit a token-timing usage
  failure showed a card with no account info until the usage call
  happened to succeed. Account recording is now decoupled from the usage
  fetch: the account surfaces as soon as `auth.json` is readable.

### 中文

- **Codex 账号信息要刷几次才出现(尤其免费账号)**:账号身份(email)
  之前要等 usage API 拉取成功后才记录 —— 但身份来自本地 `auth.json`,
  跟 API 无关。免费账号头几次刷新若遇到 token 时序导致 usage 失败,卡
  就一直没有账号信息,直到某次 usage 恰好成功。现在账号记录与 usage
  拉取解耦:只要 `auth.json` 可读,账号立刻出现。

## v0.10.6 — 2026-05-27

### Fixed
- **Claude multi-account showed the wrong plan + wrong active account.**
  The profile (email + plan) was fetched once per process and reused for
  the app's whole lifetime, so after the Claude Code CLI switched
  accounts MyUsage kept serving the first account's email and plan — e.g.
  both accounts labelled "Max", and the wrong one marked active. The
  profile is now keyed by the credential fingerprint and re-fetched when
  the CLI's account (token) changes, so email, plan, and active-account
  detection track the account that's actually signed in. Note: existing
  mis-recorded accounts may need a one-time Forget (Settings → Providers);
  signing into each account once on this build records it correctly.
- **Flicker when switching accounts.** Stepping through the account
  switcher changed the card height, which resized the popover window and
  flashed a transparent/white strip at the bottom mid-resize. The
  switcher now stacks all account cards at a stable (tallest) height and
  reveals the selected one, so switching never resizes the window.

### 中文

- **Claude 多账号显示错误的 plan + 错误的活跃账号**:profile(email +
  plan)每个进程只 fetch 一次并复用整个生命周期,所以 Claude Code CLI
  切换账号后,MyUsage 还在用第一个账号的 email 和 plan —— 比如两个账号
  都标 "Max"、活跃账号判断也反了。现在 profile 按凭证指纹做 key,CLI
  账号(token)变了就重新 fetch,email / plan / 活跃判断都跟着真正登录
  的账号走。注意:之前错记的账号可能需要在 Settings → Providers 里
  Forget 一次;用这个版本各账号登录刷新一次后会正确记录。
- **切换账号时闪条**:在切换器里翻账号会改变卡片高度 → popover 窗口
  resize → resize 过程底部闪过透明/白条。现在切换器把所有账号卡叠在
  恒定(最高)高度上、只切换显示哪张,切换不再 resize 窗口。

## v0.10.5 — 2026-05-27

### Fixed
- **Transparent strip below the popover footer.** When the popover grew
  tall (e.g. an account-switcher card), a `MenuBarExtra(.window)` grows
  to fit the tallest layout it has shown but is reluctant to shrink,
  leaving a see-through gap under the footer. Pinned the popover to its
  content's exact height (`fixedSize`) so the window tracks the real
  height with no leftover gap.
- **Stale per-window numbers on inactive account cards.** An inactive
  account's card shows a cached snapshot; once a window's reset time
  passed, it still displayed the old percentage (e.g. "Weekly 62%") even
  though that window had reset. We can't fetch the live value — a
  non-active account's token isn't on disk — so expired windows now
  render an empty muted rail with "—" and a "Sign in to this account to
  refresh" hint instead of a misleading number. The per-model breakdown
  hides alongside an expired weekly window.

### 中文

- **弹窗底部透明条修复**:弹窗变高后(如账号切换卡),`MenuBarExtra(.window)`
  会长到显示过的最高布局却不肯缩回,底部露出一截透明。用 `fixedSize`
  把弹窗钉死在内容真实高度,不再有多余空隙。
- **非活跃账号卡的过期数字修复**:非活跃账号显示的是缓存快照,一旦窗口
  过了 reset 时间,还在显示旧百分比(如"Weekly 62%"),而那个窗口其实
  早重置了。我们拿不到该账号的实时值(非活跃账号的 token 不在本机),
  所以过期窗口改为显示空灰轨 + "—" + "Sign in to this account to
  refresh" 提示,而不是一个误导性的数字。per-model 分项也随过期的
  weekly 窗口一起隐藏。

## v0.10.4 — 2026-05-27

### Fixed
- **Empty popover on macOS 26 (Tahoe).** After the macOS 26 update, the
  popover showed only its header + footer with no provider cards between
  them — on every machine, regardless of healthy provider state. Cause:
  the card list was wrapped in a `ScrollView`, and inside a
  `MenuBarExtra(.window)` — which sizes the window to its content's
  intrinsic height — a `ScrollView` has no height to fill, so macOS 26's
  changed content measurement collapsed it to zero. Replaced with a plain
  `VStack` (there are only ever a handful of cards, so scrolling bought
  nothing). This affected all prior versions; updating fixes it.

### Removed
- **Mock multi-account debug toggle.** Removed entirely — it was a
  development-only aid that added a crash path (an empty account list
  could trap the popover) without shipping user value.

### Internal
- `ProviderSwitcherCard` now guards against an empty / shrinking accounts
  array instead of force-indexing (regression-tested), so a transient
  empty state can never trap.

### 中文

- **macOS 26 下弹窗空白修复**：升级 macOS 26 后，弹窗只剩顶部和底部、
  中间 provider 卡片整片消失（所有机器都中招，与数据是否健康无关）。
  原因：卡片列表外面套了 `ScrollView`，而在 `MenuBarExtra(.window)`
  这种"按内容自适应高度"的窗口里，`ScrollView` 没有可填充的高度，
  macOS 26 改了内容测量方式后它塌成了 0 高度。改用普通 `VStack`
  （本来就只有几张卡，不需要滚动）。此前所有版本都受影响，更新即修复。
- **移除 Mock 多账号调试开关**：纯开发辅助，还引入了一个崩溃路径
  （空账号列表会让弹窗越界崩溃），无用户价值，整个删掉。
- `ProviderSwitcherCard` 现在对空/缩水的账号数组做了防护（加了回归
  测试），不再裸下标访问。

## v0.10.3 — 2026-05-26

### Fixed
- **Codex / Cursor cards no longer stuck on "Not configured" after
  a sign-in.** If MyUsage launched while the provider was signed out,
  `isAvailable` was cached as `false` and `refresh()` early-returned
  forever — running `codex login` (or installing Cursor) later didn't
  recover until the app was relaunched. Both providers now re-check
  for credentials on every refresh when not yet available, matching
  the defensive pattern that ClaudeProvider already had.

### 中文

- **修复 Codex / Cursor 卡片登录后仍显示 "Not configured" 的问题。**
  如果 MyUsage 启动时这两个 provider 是退出状态，`isAvailable` 会被
  缓存成 false，之后即使你 `codex login` / 装上 Cursor，refresh
  也直接早退不会重新检测，必须重启 app 才能恢复。两个 provider
  现在每次 refresh 时如果还没 available 就重新检测一次（跟
  ClaudeProvider 早就有的防御代码一致）。

## v0.10.2 — 2026-05-26

### Changed
- **Claude per-model bars now render as peers of the 5h / Weekly bars,
  not sub-rows under Weekly.** Each row is one model's *independent*
  weekly cap (Anthropic tracks Opus / Sonnet / Design / etc. separately
  from the unified weekly cap), so the visual treatment should reflect
  that. Same `LimitBar` shape, same font, same height as the rolling
  windows above. Matches CodexBar's convention.
- **0% per-model bars are now kept**, not filtered. A 0% bar means
  "this cap exists on your plan but you haven't used it this week" —
  useful information. Buckets the API doesn't return at all (cap
  doesn't exist on your plan) are still dropped.

### Added
- **Settings → General → Display → "Show Claude per-model bars"** toggle
  (on by default). Hides the per-model bars for users who want a more
  compact popover.

### 中文

- **Claude per-model 行改为跟 5h / Weekly 同级的独立 bar**，不再缩进
  当 Weekly 的子项。每行是该模型独立的周配额（Anthropic 对
  Opus / Sonnet / Design 这些 cap 是独立计的），视觉上不该让人误以为
  它们是 Weekly 的拆分。跟 CodexBar 一致。
- **0% 也保留显示**，意思是"这个 cap 在你的 plan 里存在但这周没用"——
  这是有用信息。API 完全没返回字段的 bucket（plan 没这个 cap）依然
  过滤掉。
- **Settings → General → Display → "Show Claude per-model bars" 开关**
  （默认开），不想看的可以关掉让 popover 更紧凑。

## v0.10.1 — 2026-05-21

### Fixed
- **Claude per-model rows under the Weekly bar now show each cap's real
  utilization, not cost share.** v0.9.x + v0.10.0 displayed rounded
  cost-share percentages — `Opus 100% / Haiku 0%` for a month with
  99.99% Opus + 0.01% Haiku spending — which read like a quota state
  but wasn't. Reverted to the API's `seven_day_opus.utilization` (etc.)
  path, matching the original design (and CodexBar's convention): each
  row is one model's cap, independently meaningful. Plans that bundle
  everything into a unified weekly cap (Max 5x and most Pro tiers) now
  correctly show no per-model rows — there's no separate per-bucket
  quota to surface. Cost-by-model is still recorded in the ledger for a
  future cost-history view; it just no longer impersonates a quota row.

### Internal
- `ProviderCard.swift` split into four focused files (`ProviderCard` shell
  + `ProviderCardLimits` / `ProviderCardCostRow` / `ProviderCardBadges`).
  Behavior identical; the parent dropped from 477 → 255 lines.

## v0.10.0 — 2026-05-11

### Added
- **Multi-account per provider (spec 15).** When you sign into more than
  one Claude / Codex / Cursor account on the same Mac (work + personal,
  multiple client orgs, etc.), MyUsage now keeps each one's usage
  separated instead of pouring everything into a single bucket.
  - **Identity per provider**: Claude email from `/api/oauth/profile`,
    Codex email from the OIDC `id_token`, Cursor email from the local
    SQLite cache. Falls back to an opaque `Account id:xxxx` only when
    the provider genuinely doesn't expose an email.
  - **Popover account switcher**: when 2+ accounts have been observed
    for a provider, its card becomes swipeable — arrow buttons + dot
    strip below. Inactive accounts render their last-known state under a
    `Snapshot from May 8` banner with a `saturate(0.65)` wash so they
    don't look like live data. Single-account UX is unchanged.
  - **Settings → Providers inline accounts**: per-account month-to-date
    cost + Forget. Forget wipes this Mac's recorded usage for that
    account (both local SQLite and the synced JSONL); other Macs keep
    their own slice.
  - **Notifications include the account**: `Claude Code (user@company.com)
    · 5-hour window at 82%` when 2+ accounts. Single-account wording is
    byte-identical to today's.
- **Per-account ledger queries.** `monthlyTotalsByAccount` (group-by
  account_id, cross-device) and `monthlyTotal(...accountID:)` (single
  account scope) feed the new UI. Legacy `account_id = "default"` rows
  are silently rewritten to your first observed account on first refresh.

### Changed
- **New file `accounts.json`** at
  `~/Library/Application Support/MyUsage/accounts.json` — single atomic
  JSON file holding the per-account snapshot cache + registry. No
  schema-migration concerns: the file is rebuilt from observations on
  every refresh.

### 中文

- **多账号支持（spec 15）**：同一台 Mac 上登过两个或更多
  Claude / Codex / Cursor 账号（工作 + 个人，多客户 org 等）时，MyUsage
  会按账号分开记录用量，不再把全部费用倒进一个桶里。
  - **身份识别**：Claude 取 `/api/oauth/profile` 的 email；Codex
    解 `id_token` 的 email claim；Cursor 读本地 SQLite 缓存的
    `cachedEmail`。只有在提供方真的没给 email 的极少数情况下才
    退化成 `Account id:xxxx`。
  - **Popover 账号切换器**：某个 provider 观测到 ≥2 账号时，那张卡
    变成可切换的 —— 下方左右箭头 + 圆点条。非当前活跃账号显示上次
    登录时缓存的快照，加 `Snapshot from May 8` banner +
    `saturate(0.65)` 弱化处理，跟实时数据区分开。单账号情况下 UI
    完全不变。
  - **Settings → Providers 内联账号管理**：每个账号显示当月花费 +
    Forget 按钮。Forget 会清除本机针对该账号的所有用量记录
    （SQLite + 同步文件夹的 JSONL）；其他 Mac 上的记录不动。
  - **通知文案带账号**：`Claude Code (user@company.com) · 5-hour
    window at 82%`（≥2 账号时）。单账号时文案跟今天完全一致。
- **账号粒度的 ledger 查询**：新增 `monthlyTotalsByAccount`
  （按 account_id 分组，跨设备）和 `monthlyTotal(...accountID:)`
  （单账号范围）。历史 `account_id = "default"` 的行会在第一次
  刷新时静默改写到你的第一个观测账号。

### 改动

- **新文件 `accounts.json`**，位于
  `~/Library/Application Support/MyUsage/accounts.json`，单个原子
  JSON 文件，存账号注册表 + 各账号最近一次的快照缓存。无需 schema
  迁移 —— 每次刷新都会从观测中重建。

## v0.9.1 — 2026-05-04

### Changed
- **LimitBar layout: 3-row separation.** Pct moves to the top-right
  (above the bar); reset moves to the bottom-left (below the bar) on
  its own row alongside the alarm-only projection note. Each axis
  gets its own visual lane instead of crowding pct + reset onto a
  shared meta strip.
- **Reset countdown now includes the absolute clock time.** Format
  adapts to distance: `2h 14m · 16:30` for sub-day, `5d 12h · Tue
  09:00` for sub-week, `28d · May 28` for monthly cycles. Time
  formatting is locale-aware (12 / 24h follows system preference).
- **Pct chip is alarm-only.** Healthy rows show bold mono text
  (no chip). Warn / crit rows wrap the same text in a tinted Capsule
  — amber for warn (≥ 75%), red for crit (≥ 90%). Drops the always-on
  neutral chip from v0.9.0; most rows are healthy at any moment, and
  a coloured chip on every row was visual noise. Padding is
  consistent across states so row height stays stable when usage
  crosses a threshold.

### 中文

- **LimitBar 排版分三行**：百分比挪到 bar 上方右侧，reset 挪到 bar
  下方左侧（与 alarm-only projection note 同行）。每个维度有独立
  的视觉行，不再把 pct + reset 挤在同一条 meta 行里。
- **reset 倒计时附带绝对时刻**：`2h 14m · 16:30` / `5d 12h · Tue
  09:00` / `28d · May 28`。12/24 小时格式跟随系统 locale。
- **百分比胶囊改为只在 alarm 时出现**。Healthy 行只显示 bold mono
  文本（无胶囊框）；warn ≥ 75% 配 amber 浅底胶囊；crit ≥ 90% 配
  红色稍浓胶囊。砍掉 v0.9.0 那个常驻的中性灰胶囊——大部分时候 row
  都是 healthy 的，每行都顶个色块就是噪音。padding 跨状态保持一致，
  跨过阈值时 row 高度不抖。

---

## v0.9.0 — 2026-05-04

### Changed
- **LimitBar redesigned around the projection signal.** Layout cleans
  up: name + percent cluster left in the meta row, reset right-aligned
  on the same row, slim 4 pt sage bar below. The burn-rate signal is now a **dashed
  vertical marker** that *only* appears when current pace would push
  the limit past 100% before reset — the marker overflows past the
  bar's right edge in warn-amber and the footer picks up a
  `projected 118%` note. Healthy projections (≤ 100%) stay silent:
  the bar fill alone communicates "you have headroom," and a marker
  that sits right next to the fill (e.g. current 29% / projected 31%)
  is pure noise. Replaces the v0.8 ghost-extension + ↗ arrow combo,
  which proved hard to read at 4 pt and over-relied on chromatic
  severity.
- The 20% elapsed-window gate from v0.8 stays — projection math
  doesn't even run until at least 20% of the window has elapsed,
  so a single early prompt can't false-trigger the alarm.

### Docs
- README + README.zh-CN updated to describe the alarm-only signal.

### 中文

- **LimitBar 围绕「预测信号」整体重做**：排版收紧——name + percent
  在 meta 行左边成对，reset 同一行右对齐，下面是一根 4 pt 的 sage 细条。burn-rate 信号换成
  **虚线竖向 marker**，*只*在「按当前速度到 reset 时会冲破 100%」
  时才出现——marker 在 bar 右边缘溢出，染 warn-amber，footer 补一行
  `projected 118%`。projected ≤ 100% 全部静默：bar 留白本身就告诉
  你「还有空间」，多画一根挨着 fill 的小竖线（比如 29% / 31% 那种）
  纯属噪音。替换 v0.8 的「幽灵延伸 + ↗ 箭头」，那套在 4 pt 高度上
  太难辨认，且过度依赖颜色分级。
- v0.8 引入的「窗口走完 20% 才开始算预测」门继续保留——单次大请求
  没法把信号炸出来。
- README + README.zh-CN 更新了 burn-rate 那段，对齐新的"只报警"行为。

---

## v0.8.0 — 2026-04-30

### Added
- **Burn-rate projection on rolling-window bars.** Each 5h / weekly bar
  now draws a faint ghost extension showing where you'll land at reset
  if usage continues at the current rate. An ↗ arrow appears next to
  the percent text when the projection clearly overshoots 100% (5pt
  grace) — so you spot "I'm going to run out before Sunday" while
  there's still time to slow down. Linear extrapolation, ignored in
  the first 60s of a window where burn rate is too noisy. Applies to
  Claude Code and Codex.
- **Per-model breakdown under Claude weekly bar.** Anthropic's
  `/api/oauth/usage` ships separate utilization buckets per model
  family — Sonnet, Opus, Haiku. We now surface them as indented mono
  rows directly under the weekly bar, sorted by share descending.
  Models with 0% are dropped (no "Haiku 0%" noise). Tells you which
  model is actually eating the budget.

### Docs
- README rewritten for the v0.8 launch: new tagline, "Why MyUsage"
  opener, Highlights re-ordered to lead with the multi-device +
  multi-provider moat (the only true differentiator vs CodexBar /
  ccusage / the long tail), provider table updated to reflect v0.7.x
  reality, Roadmap pruned of items already shipped.
- `docs/competitive-analysis.md` added — survey of ~12 competitors,
  per-tool notes, and ranked distribution channels with drafted
  Show HN / Reddit / Product Hunt posts.
- `docs/release.md` (new) carries the internal release-flow notes
  (CHANGELOG extraction pipeline, tag-failure recovery procedure)
  that used to clutter the user-facing README.
- GitHub repository metadata set: description, homepage, 12 topics
  for discoverability.

### 中文

- **滚动窗口 bar 增加 burn-rate 预测**：每条 5 小时 / 每周 bar 上叠一层
  幽灵延伸，按当前消耗速度预测 reset 时会落在哪里。如果预测会突破
  100%（>105% 以避免 "101%" 误报），百分数旁边出现红色 ↗ 箭头——
  让你在还有时间放慢之前看到"周日要爆了"。线性外推；窗口刚开始
  60 秒内不预测（数据太抖）。Claude Code 和 Codex 都生效。
- **Claude weekly 卡内多出 per-model 拆分**：Anthropic 的
  `/api/oauth/usage` 本来就返回 Sonnet / Opus / Haiku 的分别用量，
  我们之前没用上。现在在 weekly 主条下面以缩进 mono 列出，按消耗
  排序，0% 的不显示。一眼看到是哪个模型在吃额度。
- README 为 v0.8 上线重写：新 tagline、"Why MyUsage" 开篇、
  Highlights 按 moat-first 重排（multi-device + multi-provider 的
  组合是唯一真护城河），Provider 表格更新到 v0.7.x 现实，Roadmap
  砍掉已经 ship 的项。
- 新增 `docs/competitive-analysis.md` — 调研了约 12 个竞品，每个
  写了简评，给出了 Hacker News / Reddit / Product Hunt 三个渠道的
  发帖草稿。
- 新增 `docs/release.md` 把发版流程（CHANGELOG 抽取 pipeline、tag
  失败回滚操作）从 user-facing README 挪进 internal docs。
- GitHub 仓库元数据设了：description / homepage / 12 个 topics
  方便被搜到。

---

## v0.7.2 — 2026-04-30

### Changed
- **Update banner now downloads the .zip and reveals the new
  `MyUsage.app` in Finder.** No more "open release page in browser →
  hunt for the .zip in the assets list → download → double-click to
  extract" — Settings → About's update banner does all of that and
  drops you in Finder one drag away from `/Applications`. Subtitle
  rotates with state ("Downloading… 47%", "Drag MyUsage.app into
  /Applications, then relaunch."), action button rotates with state
  (Download → spinner + progress → Show in Finder → Retry on error).
  Falls back to the old "Open Release" link when a release ships
  without a .zip asset.

### 中文

- **更新横幅现在自动下载 .zip 并在 Finder 里高亮新的 MyUsage.app。**
  之前要"在浏览器打开 release 页 → 在 assets 列表里找 .zip → 下载
  → 双击解压"，现在 设置 → 关于 那个 banner 一键搞定，最后在
  Finder 里直接看到新的 .app，只剩"拖到 /Applications + 重启"两步
  手动。下载中显示百分比，状态机走到底了 banner 上的副标题和按钮
  都会跟着变（Download → 转圈 + 进度条 → Show in Finder → 出错则
  Retry）。如果某个 release 没传 .zip，会自动回退到原来的"Open
  Release"链接。

---

## v0.7.1 — 2026-04-30

> Originally tagged as v0.7.0, but the v0.7.0 release workflow never
> produced an artifact (Sendable conformance bug on the Xcode 16
> toolchain — local Xcode 26 builds were fine, CI failed). v0.7.1 is
> the first 0.7-line release that actually shipped. The feature set
> below is what's in the build.

### Added
- **Limit-pressure notifications.** Get a macOS notification the moment
  any tracked limit (Claude/Codex 5h or weekly, Cursor included or
  on-demand, each Antigravity model) crosses an upgrade threshold.
  Defaults: warn 80%, crit 95%. Both are user-tunable in Settings →
  General → Notifications. Idempotent — same percent across two
  refreshes never double-fires; tier resets once usage retreats so
  the next climb fires fresh.
- **Update-available check.** On launch, MyUsage polls GitHub Releases
  (debounced to once per 24h) and surfaces a newer tag in two places:
  a small accent dot on the popover refresh icon, and a tinted banner
  at the top of Settings → About with an "Open Release" button. No
  auto-download; click through to GitHub for the .app.
- **Provider reordering** in Settings → Providers, restored after the
  v0.6.0 visual refactor stripped `.onMove`. Up/down arrows on each
  row, disabled at the ends.

### Fixed
- ClaudeProvider profile-fetch errors are now logged instead of
  silently swallowed — falling back to the credentials.planName
  field, but visible in `log stream --category Claude`.
- CI / release pipelines now build on the macos-15 + Xcode 16
  toolchain. Required `extension UNUserNotificationCenter:
  @retroactive @unchecked Sendable {}` because that SDK doesn't yet
  carry Apple's Sendable annotation; without it the protocol-driven
  notification dispatcher couldn't be sent across `await`.

### Changed
- Release notes on GitHub Releases now embed the matching CHANGELOG
  section instead of the same hardcoded install body for every tag.
  Install instructions appended below.
- Documentation: `DevicesTab.swift` docstring points at the actual
  `specs/12a-sync-folder.md` (the unpublished `spec 12` reference
  was a dead link).

### Operations
- New `.github/workflows/ci.yml`: every PR + push to main now runs
  `swift test` and `xcodebuild build` against macOS 15 / Xcode 16.

### 中文

> 这一版原本打成 v0.7.0，但 release workflow 在 Xcode 16 上构建失败
> （Sendable conformance bug — 本地 Xcode 26 编译没问题，CI 跑炸），
> 没有产出 .app artifact。v0.7.1 才是 0.7 系列里第一个真正发出去的
> 版本。下面列的是这次构建里实际带的功能。

- **新增 limit 压力通知**：任意一条受跟踪的 limit（Claude / Codex
  的 5 小时或每周窗口、Cursor 的 Included / On-demand、Antigravity
  的每个模型）跨过提醒阈值时，macOS 系统通知会立即弹出。默认 80%
  告警 / 95% 严重，可在 设置 → 通用 → 通知 里调。带幂等：同一个
  百分比连续两次刷新不会重复弹；用量回落后状态自动复位，下次再升
  会重新触发。
- **新增升级提示**：启动时（每 24 小时最多一次）会去 GitHub Releases
  查最新版本，发现更新时菜单栏 popover 的刷新图标右上角会有蓝点，
  设置 → 关于 顶上会出现"Update available"横幅 + 一键打开 release
  页的按钮。不会自动下载，需要手动到 GitHub 取 .app。
- **恢复 provider 排序**：v0.6.0 视觉重构时把 `.onMove` 拆掉了；
  现在 设置 → Providers 每行加了上下箭头按钮，到顶/底自动禁用。

### 修复

- Claude 的 profile API 拉取失败现在会记到 log（之前是 `try?`
  静默吞掉），通过 `log stream --category Claude` 可见。
- 修复 CI / Release 在 macos-15 + Xcode 16 toolchain 上的构建：
  必须显式声明 `extension UNUserNotificationCenter: @retroactive
  @unchecked Sendable {}`，因为该 SDK 还没带 Apple 的 Sendable
  注解；没这一行的话基于 protocol 的通知 dispatcher 跨 `await`
  传递时编译报错。

### 变更

- GitHub Releases 页的发布说明现在自动从 CHANGELOG.md 抽对应版本
  的段落，而不是每次都一样的硬编码安装说明（安装说明仍附在下面）。
- DevicesTab.swift 的注释指向真实存在的 `specs/12a-sync-folder.md`
  （之前 `spec 12` 是死链）。

### 工程

- 新增 `.github/workflows/ci.yml`：每个 PR 和 push 到 main 现在都
  会跑 `swift test` + `xcodebuild build`（macOS 15 / Xcode 16）。

---

## v0.6.1 — 2026-04-29

### Fixed
- **Claude plan label was missing or stale** for users on the latest
  Claude CLI. Recent CLI builds stopped writing `subscriptionType` /
  `rateLimitTier` into `~/.claude/.credentials.json`, so the popover
  card showed nothing on a fresh refresh, and a stale "Pro" pill on
  any device that hadn't refreshed since the upgrade. The plan label
  is now derived from `/api/oauth/profile` (Max / Pro / Team /
  Enterprise), with the credentials field kept as a fallback for
  older CLIs.

### Docs
- README & README.zh-CN: lift the app icon above the title and refresh
  the screenshot to the v0.6.0 popover.

### 中文

- **修复 Claude 计划标签丢失或过期的问题**：新版 Claude CLI 不再把
  `subscriptionType` / `rateLimitTier` 写进 `~/.claude/.credentials.json`，
  导致 popover 卡上要么不显示，要么停留在升级前缓存的旧 "Pro"。
  现在改成从 `/api/oauth/profile` 拉取（Max / Pro / Team / Enterprise），
  老版 CLI 的 credentials 字段作为兜底。
- README 和 README.zh-CN：把 app 图标提到标题上方居中展示，截图换成
  v0.6.0 的新 popover。

---

## v0.6.0 — 2026-04-29

### Changed
- **Popover redesign.** Provider cards are now glass surfaces with a
  brand-color icon tile; progress bars use a shared safety palette
  (healthy / warn ≥ 75% / crit ≥ 90%) instead of brand color, so
  pressure reads consistently across providers. Each row carries the
  percent + reset countdown in fixed-width monospaced columns so
  multiple limits in one card line up vertically. Plan label is now a
  small monospaced pill (matches the ⊕ devices pill).
- **Header reflow.** App name on the left; updated-time + refresh
  button grouped on the right. Inner dividers between cards removed.
- **Footer simplified.** Quit button removed from the popover footer
  (Cmd-Q from the Settings window still terminates).
- **Settings restyled.** General / Providers / Devices / About tabs
  rebuilt with a new SettingsCard / SettingsRow primitive that mirrors
  the popover's glass card. Sync status indicator uses the same
  safety palette as the popover. Provider rows in the Providers tab
  use the same brand-tile icon as the popover.
- **Devices tab restyled.** Column-aligned device list inside a glass
  card with hairline separators, "THIS MAC" tint pill on the self
  row, monospaced cost columns. Empty state offers a "Sync now"
  button.

### Added
- Settings → About → Help & Feedback. Two buttons: "Report an Issue"
  opens a GitHub issue with version + macOS info pre-filled. "Copy
  Latest Crash Log" scans `~/Library/Logs/DiagnosticReports` for the
  newest MyUsage crash and copies it to the clipboard.

### Fixed
- Doc-comment references to the unpublished `specs/12-usage-ledger.md`
  now point at the existing `specs/12a-sync-folder.md`.

### 中文

- **Popover 视觉大改**：每个 provider 卡变玻璃面板 + 品牌色图标方块；
  进度条改用统一的安全色（< 75% 中性 / 75–89% 琥珀 / ≥ 90% 红），
  品牌色不再出现在条上，多 provider 之间的"压力"信号更一致。每行的
  百分比 + 重置倒计时改成等宽 mono 列对齐，同卡内多条 limit 之间
  上下对齐。Plan 标签变成 mono 小胶囊，跟 ⊕ devices pill 同形系。
- **头部重排**：App 名在左，更新时间 + 刷新按钮放在右侧成对。卡片
  之间的分割线去掉了，每张卡自带边框。
- **底部精简**：popover 底部的 Quit 按钮已移除（Settings 窗口的
  Cmd-Q 仍可退出）。
- **Settings 全套重构**：四个 tab (General / Providers / Devices /
  About) 用新的 SettingsCard 玻璃卡 + SettingsRow（label + 副文 + 控件）
  重写，跟 popover 视觉系统一致。Sync 状态指示灯用同一套安全色。
  Providers 列表里每个 provider 用跟 popover 一致的品牌色图标方块。
- **Devices tab 重写**：列对齐的设备列表放在玻璃卡里，行间用 hairline
  分隔，本机用蓝色 "THIS MAC" 小标识，cost 列用 mono 数字。空状态
  增加 "Sync now" 按钮。
- 新增 设置 → 关于 → 帮助与反馈：「Report an Issue」按钮一键打开 GitHub
  Issue 模板，自动带上版本号和 macOS 版本；「Copy Latest Crash Log」
  扫描 `~/Library/Logs/DiagnosticReports` 找到最新的 MyUsage 崩溃日志
  并复制到剪贴板，方便贴进 Issue。
- 修复源码注释里指向未发布 spec `12-usage-ledger.md` 的死链，统一指向
  实际存在的 `12a-sync-folder.md`。

---

## v0.5.0 — 2026-04-25

### Fixed
- Reinstalling MyUsage no longer creates a duplicate device folder under
  `<sync>/devices/`. The device ID is now derived from the hardware
  `IOPlatformUUID` (salted SHA-256 → UUIDv4), with `UserDefaults`
  acting as a cache. Same Mac → same ID across reinstalls. Raw
  `IOPlatformUUID` never leaves the process. See `specs/14-stable-device-id.md`.

### Added
- Snapshot republish on launch, wake, and folder change. The Sync folder
  is now refreshed from the local SQLite source of truth without waiting
  for a provider sweep, healing missing or stale JSONL files.
- `LedgerStore.entries(forDevice:)`, `LedgerWriter.publishSnapshot`,
  `LedgerSync.syncNow()`.
- Multi-device sync integration test suite (`LedgerSyncIntegrationTests`),
  including a regression test for the spec-14 reinstall bug.
- Tolerance for a final JSONL line without a trailing LF, so a half-flushed
  peer file no longer blocks its last entry forever.
- Legacy snake_case decoder for `LedgerEntry` so older sync files written
  by earlier builds keep parsing.

### Changed
- Settings → Devices → **Forget** is now destructive in the user-facing
  sense: it deletes the local rows *and* removes the peer's folder under
  `<sync>/devices/<id>/`. A confirmation dialog explains the consequences.
  If the peer is still active and publishes again, a fresh folder is
  created — this is expected, not a regression.
- Build number bumped to 3.

### 中文

- **修复重装后多出"幽灵设备"文件夹的问题**。设备 ID 现在由硬件
  `IOPlatformUUID` 派生（加盐 SHA-256 → UUIDv4），`UserDefaults` 仅作
  缓存：同一台 Mac 跨重装永远是同一个 ID。原始硬件 ID 不会被写入磁盘。
  详情见 `specs/14-stable-device-id.md`。
- **新增启动 / 唤醒 / 选目录后主动 publish 同步快照**：从本地 SQLite
  重新写一遍 Sync 文件夹的 JSONL/manifest，自动修复缺失或过期的同步文件。
- 新增多设备同步**端到端集成测试**，覆盖跨设备聚合、Latest-wins、
  Reader 不写自己文件夹、reinstall 不产生重复目录等核心契约。
- 新增对**末尾缺少换行的 JSONL 行**的容错（避免半刷新文件丢最后一条）。
- 新增对**老版本 snake_case JSONL** 的兼容解码。
- **Forget 设备**改为名副其实的"删除"：本地数据 + Sync 文件夹里这个
  设备的子目录一并删掉，弹确认对话框说明后果。如果对端设备仍在运行并
  下次 publish，会重新出现一个新文件夹——这是预期行为，不是 bug。
- Build 号 → 3。

---

## v0.4.0 — 2026-04-24

### Added
- Configurable Sync folder for multi-device ledger (any transport: iCloud
  Drive, Syncthing, Dropbox, NAS, …). See `specs/12a-sync-folder.md`.
- Menu bar icon now follows the currently tracked provider.
- Aligned app versioning between `Info.plist`, About panel, and release
  packaging so distributed bundles always self-report the right version.

### 中文

- 新增可自定义的 Sync 文件夹，支持任意同步通道（iCloud Drive、Syncthing、
  Dropbox、NAS 等）。详见 `specs/12a-sync-folder.md`。
- 菜单栏图标会跟随当前追踪的 provider 变化。
- 统一了 `Info.plist` / 关于页 / 打包脚本的版本来源，发布包始终自报正确版本。

---

## Earlier releases

For v0.3.0 and earlier, see the GitHub Releases page —
https://github.com/zchan0/MyUsage/releases.
