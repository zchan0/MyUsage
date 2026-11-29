<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="MyUsage/Resources/AppIcon.appiconset/icon_256x256_dark.png">
    <source media="(prefers-color-scheme: light)" srcset="MyUsage/Resources/AppIcon.appiconset/icon_256x256.png">
    <img src="MyUsage/Resources/AppIcon.appiconset/icon_256x256.png" width="128" height="128" alt="MyUsage app icon">
  </picture>
</p>

<h1 align="center">MyUsage（中文说明）</h1>

<p align="center">
  一个原生 macOS 菜单栏仪表盘，统揽你所有 AI 编程工具的配额与本地用量。
</p>

<p align="center">
  <a href="https://github.com/zchan0/MyUsage/releases/latest"><img src="https://img.shields.io/github/v/release/zchan0/MyUsage?style=flat-square&color=30a664" alt="最新版本"></a>
  <img src="https://img.shields.io/badge/macOS-26%2B-1c2330?style=flat-square" alt="macOS 26+">
  <img src="https://img.shields.io/badge/Swift-6.2-f05138?style=flat-square" alt="Swift 6.2">
  <a href="https://zchan0.github.io/MyUsage/"><img src="https://img.shields.io/badge/site-zchan0.github.io%2FMyUsage-30a664?style=flat-square" alt="项目站点"></a>
  <a href="README.md"><img src="https://img.shields.io/badge/lang-English-d9822b?style=flat-square" alt="English README"></a>
</p>

<p align="center">
  <strong>项目站点：</strong><a href="https://zchan0.github.io/MyUsage/">zchan0.github.io/MyUsage</a>——介绍页、安装指南、技术文档与工程笔记。
</p>

<p align="center">
  <img src="docs/screenshot.png" width="390" alt="MyUsage 旧版 provider 额度截图">
  <img src="docs/screenshots/codex-detail.png" width="390" alt="MyUsage 旧版 Codex 详情截图">
</p>

## 为什么需要 MyUsage

如果你同时使用 **Claude Code、Codex、Cursor、Antigravity 以及自建 LiteLLM 网关**，每个工具的配额窗口、消耗速度与模型费用都分散在不同的界面里，有的甚至不展示等价 API 费用。

MyUsage 是一个轻量级的原生 macOS 26 液态玻璃菜单栏应用，解决方式是：

- 在同一个胶囊栏弹层里集中查看四个内置工具和多个自定义 **LiteLLM 网关**，也支持为每个工具分别显示独立菜单栏图标。
- 把原始额度条转化为可直接决策的 **额度续航（runway）**：对比已过去的时间与已用比例，直接给出 `reserve`、`deficit`，以及 `Runs out in 3h` 或 `Lasts until reset`。
- 扫描本机会话日志与对话记录，展示今日按小时与近 30 天趋势，悬停即可查看分模型 tokens、缓存命中率与费用。

免费、MIT、零遥测、无自建后端，纯 Swift 6.2 / SwiftUI 实现，零第三方依赖。

## 特色能力

- **原生 macOS 26 Liquid Glass 质感**：基于 `NSGlassEffectView` 与同心圆角构建菜单栏面板与半透明数据卡，配备全新 4 分区浮动液态玻璃侧边栏设置窗口（`General`、`Providers`、`Notifications`、`About`）。
- **内置工具与自定义网关一站聚合**：支持 Claude Code、Codex、Cursor、Antigravity 及多个独立命名的 LiteLLM 网关。可通过胶囊栏（支持数字键 `1`–`4` 与方向键）快速切换，其他 provider 出现配额压力时胶囊栏会显示琥珀色提示点；也可切换为「每个工具一个菜单栏图标」。
- **可行动的额度与 pace 续航**：校准的 pace 刻度标记显示窗口已过去的比例，额度卡展示余量、超出 pace 的幅度与可用时的预计耗尽时间。
- **本地模型用量与 API 等价费用估算**：Claude Code、Codex 与 Antigravity 均支持在今日按小时与近 30 天视图间切换；悬停任意柱形可查看 tokens、提示词缓存命中率及分模型费用——Claude Code 显示日志原生上报费用，Codex 与 Antigravity 结合 `models.dev` 模型单价展示等价估算（`~` / `≥`）。
- **Reset credits**：数据源上报重置额度时，Claude Code 和 Codex 会显示可用次数与最近过期时间，展开查看每份明细。
- **可选的原生 statusline 接入**：在 Settings → Providers 内联启用 Claude Code 或 Antigravity CLI（`agy`）接入，仅读取本机私有快照，不碰凭据、不请求私有资料接口，也不启动 CLI。
- **独立的 Limit 压力通知页**：在 Settings → Notifications 中通过实时三段式 `Alert zones` 预览条调节警告/危急阈值（默认 80% / 95%）；同档幂等不重复弹窗，窗口重置后自动恢复。
- **应用内升级**：启动时检查 GitHub Releases，有新版本时在 Settings → About 显示提示并支持一键下载 `.zip` 后在 Finder 中定位。
- **零第三方依赖**：仅依赖系统框架（`SwiftUI`、`AppKit`、`SQLite3`、`Security`、`UserNotifications`、`ServiceManagement`）。无 Electron、无 Sparkle、无任何分析 SDK。

## 支持的 Provider

| Provider | 数据来源 | 展示内容 |
| --- | --- | --- |
| Claude Code | 可选本地 statusline 快照、本地 `.claude.json` 资料缓存与 JSONL 日志 | 滚动 `5h` / `7d` 额度、pace 续航与重置额度 · 今日小时 / 近 30 天 tokens、缓存命中率与日志上报分模型费用 |
| Codex | OAuth API（`~/.codex/auth.json` / Keychain）与本地 JSONL 日志 | 滚动 `5h` / `7d` 额度、pace 续航与重置额度 · 今日小时 / 近 30 天 tokens、缓存命中率与 API 等价费用估算（`~`） |
| Cursor | 本地 SQLite + Connect RPC（`state.vscdb`） | 套餐额度与按量支出 · 账期总计与重置日期 |
| Antigravity | 本地 language server RPC、可选 CLI statusline 快照与本地对话记录 | 分组 `5h` / `7d` 额度或旧版分模型额度 · 今日小时 / 近 30 天 tokens、缓存命中率与 API 等价费用估算（`~`） |
| LiteLLM 网关 | 配置的 HTTPS host + Keychain API key（只读用量接口） | 账户或单 key 预算与消费 · 可选 UTC 月初至今费用、模型别名与 token 历史 |

## 系统要求

- macOS 26+（Tahoe）
- 已安装并登录任一支持的工具，或配置了 LiteLLM 网关

## 安装

1. 从 [Releases](https://github.com/zchan0/MyUsage/releases) 下载最新 `MyUsage-<version>.zip`
2. 解压后将 `MyUsage.app` 拖到 `/Applications`
3. 首次启动若出现 Gatekeeper 提示，可右键 `Open` 一次，或执行：

```bash
xattr -cr /Applications/MyUsage.app && open /Applications/MyUsage.app
```

每个 release 都会附带 `.sha256` 文件用于校验包完整性。

## 使用入口

- 点击菜单栏图标打开当前 provider；启用多个工具时可通过胶囊栏（或快捷键 `1`–`4` / 方向键）切换。
- 悬停小时或 30 天柱形图查看该时段明细，点击刷新按钮手动更新数据。
- 在 Settings 中配置：
  - `General`：菜单栏布局（合并单图标 / 分工具独立图标）、追踪工具、轮询频率、开机启动
  - `Providers`：provider 排序与启停、Claude Code / Antigravity CLI statusline 内联接入、LiteLLM 网关新增与编辑
  - `Notifications`：配额压力系统通知、三段式阈值预览条与警告/危急阈值
  - `About`：版本信息、应用内升级下载、诊断报告与项目链接

## Claude Code statusline 接入

在 **Settings → Providers → Claude Code → Connect** 启用。启动 MyUsage 和刷新均不会自动改配置，也不会安装、登录或启动 Claude Code。MyUsage 有 `CLAUDE_CONFIG_DIR` 环境变量时使用该目录的 `settings.json`，否则使用 `~/.claude/settings.json`。项目或受管配置可能覆盖该设置，需在正常会话中验收实际生效的命令。

包装命令先把官方 stdin 交给 MyUsage 原生 `--claude-statusline` 采集入口，再把同一份字节交给原命令。原 stdout、stderr、退出码和其他配置字段均保留。桥接失败不影响原命令。无需 Python、jq 或额外依赖。采集入口绑定启用时的 MyUsage 路径；移动应用后在设置中点 **Reconnect** 即可更新路径。

**Disconnect** 只恢复原命令，保留其他设置的新改动。重复启用/撤销幂等。若用户后来修改或移除了命令，MyUsage 拒绝用旧命令覆盖新配置，并提供 **Reveal** / **Reset**（仅清除 MyUsage 本地记录而不改动 `settings.json`）。接入记录只含原命令与包装命令，不备份整份配置。已有 statusline 脚本保持原样；若它自己读 token 或请求网络，这些行为仍由旧脚本执行，不属于新桥接。

快照仅保存到 `~/Library/Application Support/MyUsage/ClaudeStatusline/snapshots/`。目录权限 `0700`，快照和锁文件权限 `0600`，目录排除系统备份。各 session 独立文件，加锁后原子替换。内容仅含 schema 版本、本地接收时间、session ID、Claude Code 版本和两个额度窗口。不保存完整 stdin、token、项目路径或会话内容。读取时只选最新一份，不累加会话，不拼接窗口，也不从 session ID 推断账号。该来源无法区分不同登录账号。

[官方字段](https://code.claude.com/docs/en/statusline#rate-limit-usage)为 `rate_limits.five_hour` / `rate_limits.seven_day` 下的 `used_percentage`（0～100）和 `resets_at`（Unix 秒）。各窗口可独立缺失。适用订阅在会话收到首次 API 响应后才提供额度。

界面区分未接入、等待额度、本地快照、旧快照和损坏数据。当状态为等待、旧快照或损坏时，账号旁会显示数据状态图标，悬停可查看来源和接收时间（正常有效态默认隐藏）。底栏显示 MyUsage 最近一次本地刷新时间，与额度接收时间独立。接入说明和接收时间保留在 Settings → Providers。缺失窗口保持未知，重置时间已过的窗口不再作为当前额度，即使关闭自动刷新也会过期。接收超过 15 分钟标记为旧快照。只有有效且启用的 Claude 数据才会生成新额度通知；旧数据、断开接入、等待数据和损坏状态均排除。**本地接收时间不等于服务端采样时间**；重复 statusline 事件可能携带相同额度。自动/手动刷新只按设置的周期重读本地文件，不能获得新额度。**Claude Code 未运行或没有新数据时，MyUsage 只能展示带时间标记的旧快照。** 此接入不能保证账号不被限制或封禁。

账号标题可读取 Claude Code 本地 `.claude.json` 资料缓存中的邮箱和已识别套餐（`oauthAccount.emailAddress` / `organizationType`）。默认文件为 `~/.claude.json`；设置 `CLAUDE_CONFIG_DIR` 后使用该目录下的 `.claude.json`。悬停邮箱可看账号缓存来源和已有的缓存时间。资料可能过期，也无法确认某份快照属于该账号。它仅用于展示，不写入快照。字段缺失或无法识别时保持未知，不通过 CLI、凭据或资料接口补查。

本地 JSONL 成本与 token 统计保持独立展示，不替代订阅额度。分模型订阅额度及额外用量账单仍显示未提供。Claude Code 及其他 provider 的凭据保持原样。

## Antigravity CLI statusline 接入

在 **Settings → Providers → Antigravity → Connect** 启用。该接入为可选回退方案，适用于本地 language server 额度接口不可用的场景（例如 Antigravity 2.34+ 使用私有 stdin token，或仅使用 `agy` CLI）。启动 MyUsage 或点击刷新不会自动修改配置，也不会启动 `agy`。配置文件优先读取 `ANTIGRAVITY_CLI_CONFIG_DIR/settings.json`，否则使用 `~/.gemini/antigravity-cli/settings.json`。启用后需新开或重启 `agy` 会话以加载新配置。

包装命令先把 `statusLine` stdin 交给 MyUsage 原生 `--antigravity-statusline` 采集入口，再把同一份字节传给原有命令，完整保留原 stdout、stderr、退出码与其他字段。若原本没有自定义命令，MyUsage 会添加 `stack_with_default: true` 以保留 `agy` 内置状态栏，并在断开接入时移除该新增字段。**Disconnect** 仅恢复原命令及原本的 `enabled` / `type` 状态；若你在外部修改了命令，MyUsage 会拒绝覆盖你的改动并提供 **Reveal** / **Reset**。

快照仅保存在 `~/Library/Application Support/MyUsage/AntigravityStatusline/snapshots/`（目录 `0700`、快照与锁文件 `0600`，排除系统备份），只持久化白名单字段（schema 版本、本地接收时间、会话 ID、CLI 版本、套餐、邮箱与额度桶）。当存在带 token 的本地 language server 进程时仍优先使用实时 RPC；否则回退展示最新本地 statusline 快照，并沿用 15 分钟旧快照标记、读取时自动隐藏过期窗口、状态图标与仅有效快照触发通知等规则。

## LiteLLM 网关

在 **Settings → Providers → Add Gateway…** 填写名称、HTTPS host 和 API key，点击 **Check Usage Access** 检查后添加。当前 Vendor 仅有 LiteLLM；同一供应商可创建多个独立实例，分别排序、启停和编辑。凭据仅保存在本机 Keychain；更换 host 需要重新输入 key。

已保存的 key 会跨应用重启保留。MyUsage 使用 ad-hoc 签名，更新或本地重新编译后，macOS 可能要求重新授权 Keychain 访问。点击 **Refresh**，或在 **Edit Gateway** 中将 key 留空并点击 **Check Usage Access**，然后在系统弹窗中选择 **Always Allow（始终允许）**，为当前构建保留访问权限。后台刷新不会弹窗；拒绝授权会保留原 key，并显示需要授权的提示。

检查读取当前 key 的 `/key/info`，确认用户 ID 后读取 `/user/info?user_id=…`，并探测一页用户历史。无法识别身份时会出现可选 User ID 输入。若账户和 key 均可读，再选择统计范围；账户包括关联的全部 key，单 key 不混入账户历史。

详情展示可读取的预算与消费，以及可选的 UTC 月初至今天的费用、模型别名和 token 历史。权限不足只影响对应区块；缺失字段不当作 0，未完整读取会标记部分数据。网关上报费用不参与本地估价求和。真实部署的版本与权限需要自行验证。

模型名称与分模型统计读取 `breakdown.model_groups`，对应 Codex、Claude Code 等客户端可见的别名。缺少该字段时模型明细保持不可用，不回退到部署级 `models`，避免显示内部模型名或使用可能遗漏失败请求的统计。

## 本地构建与打包

```bash
# 打包 .app
./Scripts/package_app.sh

# 或仅构建 release 二进制
swift build -c release

# 重新生成 Light / Dark 双套 AppIcon.icon、AppIcon.icns、AppIcon.appiconset、站点图标与 OG 图
swift Scripts/generate_app_icon.swift
```

## 数据与隐私

- Claude Code 额度仅来自明确启用的本地 statusline 快照；成本和 token 来自本地 JSONL。其他 provider 按需读取本机凭据、本地状态文件及 Keychain。
- 网络请求仅用于访问对应 provider/网关接口、刷新 `models.dev/api.json` 模型单价表（24 小时本地缓存 + 离线兜底）以及检查 GitHub Releases 更新。
- MyUsage 无自建云服务，不收集任何遥测数据。

## 后续方向

不是承诺，只是可能性。如果哪一项对你特别重要，欢迎在 GitHub 开 issue：

- **签名 + 公证打包** — 在新 Mac 上首次打开不再被 Gatekeeper 拦截。卡在没买 Apple Developer 账号上。
- **接入更多 provider**——GitHub Copilot 是被问得最多的，但它目前对个人订阅用户**不开放**用量 API；一旦开放就加。
- **iOS / iPadOS 配套 app** — 不在 Mac 旁也能瞥一眼。优先级低于核心 macOS feature。

## 许可协议

MIT
