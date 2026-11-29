<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="MyUsage/Resources/AppIcon.appiconset/icon_256x256_dark.png">
    <source media="(prefers-color-scheme: light)" srcset="MyUsage/Resources/AppIcon.appiconset/icon_256x256.png">
    <img src="MyUsage/Resources/AppIcon.appiconset/icon_256x256.png" width="128" height="128" alt="MyUsage app icon">
  </picture>
</p>

<h1 align="center">MyUsage</h1>

<p align="center">
  One native macOS menu bar instrument for every AI coding tool.
</p>

<p align="center">
  <a href="https://github.com/zchan0/MyUsage/releases/latest"><img src="https://img.shields.io/github/v/release/zchan0/MyUsage?style=flat-square&color=30a664" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-26%2B-1c2330?style=flat-square" alt="macOS 26+">
  <img src="https://img.shields.io/badge/Swift-6.2-f05138?style=flat-square" alt="Swift 6.2">
  <a href="https://zchan0.github.io/MyUsage/"><img src="https://img.shields.io/badge/site-zchan0.github.io%2FMyUsage-30a664?style=flat-square" alt="Project site"></a>
  <a href="README.zh-CN.md"><img src="https://img.shields.io/badge/lang-中文-d9822b?style=flat-square" alt="中文说明"></a>
</p>

<p align="center">
  <strong>Project site:</strong> <a href="https://zchan0.github.io/MyUsage/">zchan0.github.io/MyUsage</a> — landing, install guide, technical docs, and engineering notes.
</p>

<p align="center">
  <img src="docs/screenshot.png" width="390" alt="Earlier MyUsage release showing provider limits">
  <img src="docs/screenshots/codex-detail.png" width="390" alt="Earlier MyUsage release showing Codex detail">
</p>

## Why MyUsage

If you switch between **Claude Code, Codex, Cursor, Antigravity, and LiteLLM gateways**, every tool hides its quota windows, pace pressure, and token usage behind a different interface — or doesn't surface API-equivalent costs at all.

MyUsage brings them together in a lightweight native macOS 26 Liquid Glass menu bar app that:

- Monitors all four built-in tools plus named **LiteLLM gateways** in one capsule-dock popover — or gives each tool its own menu bar icon.
- Turns raw quota bars into actionable **capacity runway** by comparing elapsed time against utilization (`reserve`, `deficit`, `Runs out in 3h`, or `Lasts until reset`).
- Scans local session logs and transcripts to show today's hourly activity and 30-day trends by model, including token totals, prompt-cache hit rates, and per-model costs.

It's free, MIT-licensed, zero telemetry, no MyUsage backend, and pure Swift 6.2 / SwiftUI with zero third-party dependencies.

## Highlights

- **Native macOS 26 Liquid Glass chrome.** Renders on `NSGlassEffectView` with concentric corners, translucent data sheets, interactive capsule dock and scope pills, and a redesigned 4-section floating Liquid Glass Settings window.
- **Built-in tools and custom gateways in one popover.** Track Claude Code, Codex, Cursor, Antigravity, and multiple named LiteLLM gateway instances. Switch providers in the capsule dock (with amber attention dots when another provider needs focus) or enable one menu bar icon per provider.
- **Actionable quota runway.** A calibrated pace marker shows how much of a rolling window has elapsed, surfacing reserve, usage over pace, and projected exhaustion when available.
- **Local usage and cost estimation by model.** Switch between today's hours and the last 30 days in Claude Code, Codex, and Antigravity. Hover any bar to inspect token totals, prompt-cache hit rates, and per-model costs — exact agent-reported costs for Claude Code, and `models.dev` API-equivalent estimates (`~` / `≥`) for Codex and Antigravity.
- **Reset credits.** Claude Code and Codex surface the available reset-credit count and nearest expiry when reported, expandable for individual grants.
- **Opt-in statusline integrations.** Connect Claude Code or Antigravity CLI (`agy`) directly inside Settings → Providers. MyUsage captures private local quota snapshots without accessing credentials, querying private profile APIs, or launching the CLI.
- **Dedicated limit-pressure notifications.** Configure warn and crit thresholds (default 80% / 95%) in Settings → Notifications with a live color-coded 3-zone preview bar. Idempotent across refreshes and automatically resets on window rollover.
- **In-app update channel.** Checks GitHub Releases on launch, marks Settings → About when a newer tag ships, and downloads the release zip directly to reveal in Finder.
- **Zero third-party dependencies.** Built exclusively on Apple frameworks (`SwiftUI`, `AppKit`, `SQLite3`, `Security`, `UserNotifications`, `ServiceManagement`). No Electron, no Sparkle, no analytics SDK.

## Supported Providers

| Provider | Data Source | What You See |
| --- | --- | --- |
| Claude Code | Opt-in local statusline snapshot, local `.claude.json` profile cache, and JSONL logs | Rolling `5h` / `7d` limits, pace runway, and reset credits · hourly & 30-day tokens, cache hit rate, and agent-reported costs by model |
| Codex | OAuth API (`~/.codex/auth.json` / Keychain) and local JSONL logs | Rolling `5h` / `7d` limits, pace runway, and reset credits · hourly & 30-day tokens, cache hit rate, and API-equivalent cost estimates (`~`) by model |
| Cursor | Local SQLite + Connect RPC (`state.vscdb`) | Included quota and on-demand spend · billing-cycle total and reset date |
| Antigravity | Local language server RPC, opt-in CLI statusline snapshot, and local transcript logs | Grouped `5h` / `7d` quotas or legacy per-model quotas · hourly & 30-day tokens, cache hit rate, and API-equivalent cost estimates (`~`) by model |
| LiteLLM gateway | Configured HTTPS host + Keychain API key; read-only usage APIs | User or key budget and spend · optional UTC month-to-date cost, model alias, and token history |

## Requirements

- macOS 26+ (Tahoe)
- A supported tool installed and signed in, or a configured LiteLLM gateway

## Install

Download the latest `MyUsage-<version>.zip` from [GitHub Releases](https://github.com/zchan0/MyUsage/releases), unzip it, then move `MyUsage.app` to `/Applications`.

MyUsage is ad-hoc signed (no paid Apple Developer certificate), so Gatekeeper will warn on first launch:

- Right-click `MyUsage.app` → `Open` → `Open` once.
- Or run:

```bash
xattr -cr /Applications/MyUsage.app && open /Applications/MyUsage.app
```

Each release includes a `.sha256` file for checksum verification.

## Quick Usage

1. Launch MyUsage from `/Applications`.
2. Click the menu bar icon to open the active provider. Use the capsule dock (or number keys `1`–`4` / arrow keys) to switch providers when multiple are enabled.
3. Hover any bar in the hourly or 30-day usage chart to inspect that interval. Click Refresh to update usage immediately.
4. Open Settings for:
   - `General`: menu bar layout (`Merged` vs `One per provider`), tracked provider, polling interval, launch at login
   - `Providers`: reorder and toggle tools, connect Claude Code / Antigravity CLI statusline integrations, add or edit named LiteLLM gateways
   - `Notifications`: limit-pressure alerts with live 3-zone preview and tunable warn / crit thresholds
   - `About`: app version, in-app update downloads, issue diagnostics, and project links

## Claude Code statusline integration

Open **Settings → Providers → Claude Code → Connect**. This is opt-in: starting MyUsage or clicking Refresh never edits Claude settings or launches Claude Code. The setting uses `CLAUDE_CONFIG_DIR/settings.json` when that environment variable is present in MyUsage, otherwise `~/.claude/settings.json`. Project/managed settings can override it; verify the effective statusline in a normal Claude Code session.

The wrapper sends the official stdin to MyUsage's native `--claude-statusline` collector, then passes the same bytes to the original command. It preserves the original stdout, stderr, exit status, and other settings. A collector error is silent and does not prevent the original command from running. No Python, jq, helper download, or third-party dependency is needed. MyUsage's executable must stay at the location used when enabling; if you move the app, click **Reconnect** in Settings to update the path.

**Disconnect** restores only the original command and retains edits to other settings. Enabling/disabling is idempotent. If the user changes or removes the installed command, MyUsage refuses to overwrite that change and shows **Reveal** / **Reset** (clearing only MyUsage's local record without editing `settings.json`). The installation record contains only the original and installed commands, not a backup of the full settings file. Existing statusline scripts remain unchanged: if they read tokens or use network APIs, those are their own behaviors and continue until the user changes that script.

Snapshots live only in `~/Library/Application Support/MyUsage/ClaudeStatusline/snapshots/`. Directories are `0700`, files and locks `0600`; the directory is excluded from system backup. Each session has a separate file, serialized with a process lock and replaced atomically. A snapshot contains only schema version, local receipt time, session ID, Claude Code version, and the two quota windows. The app selects one latest receipt; it never sums sessions, combines their windows, or infers account identity from a session ID. Different signed-in accounts cannot be distinguished by this source.

The official fields are `rate_limits.five_hour` and `rate_limits.seven_day`, each with `used_percentage` (0–100) and `resets_at` (Unix seconds). Each window can be absent. Eligible subscriptions report these fields only after the session's first API response. See [Claude Code statusline documentation](https://code.claude.com/docs/en/statusline#rate-limit-usage).

The UI distinguishes not connected, waiting for quota, local snapshot, old snapshot, and damaged data. When Claude quota data is waiting, stale, or invalid, a small data-state icon appears beside the account header with source and receipt time on hover (hidden when `.valid`). The footer shows MyUsage's last local refresh, independently of the quota receipt time. Integration details and receipt time remain in Settings → Providers. Missing windows remain unknown; expired windows disappear from current limits, even with automatic refresh disabled. Receipts older than 15 minutes are labeled old. Only valid, enabled Claude data can generate new quota notifications; old, disconnected, waiting, or damaged data is excluded. **Local receipt time is not the server sample time**: repeated statusline events may carry unchanged quota. Automatic/manual refresh only rereads local files at the configured interval; it cannot obtain new quota. **When Claude Code is not running or provides no new data, MyUsage can only show an old snapshot with its receipt time.** No integration can promise that an account will never be restricted or banned.

Account headers can display the email and a recognized plan from Claude Code's local `.claude.json` profile cache (`oauthAccount.emailAddress` / `organizationType`). The file is `~/.claude.json`, or `$CLAUDE_CONFIG_DIR/.claude.json` when set. Hover over the email for the account-cache source and cache time when available. These details may be outdated and cannot establish which account owns a statusline snapshot. They are display-only and never copied into snapshots. Missing/unrecognized details stay unavailable; no CLI, credential access, or profile API is used to recover them.

Local JSONL cost and token statistics remain separate local reports; they never substitute for subscription quota. Statusline does not supply per-model subscription caps or extra-usage billing, so these remain unprovided. Claude Code and other providers' credentials are never modified.

## Antigravity CLI statusline integration

Open **Settings → Providers → Antigravity → Connect**. This is an opt-in fallback when Antigravity's local language server quota API is unavailable (for example, Antigravity 2.34+ builds using a private stdin bridge token or CLI-only `agy` sessions). Starting MyUsage or clicking Refresh never edits Antigravity CLI settings or launches `agy`. The setting uses `ANTIGRAVITY_CLI_CONFIG_DIR/settings.json` when that environment variable is present in MyUsage, otherwise `~/.gemini/antigravity-cli/settings.json`. Start a new `agy` session after connecting so the CLI loads the updated settings.

The wrapper sends the official `statusLine` stdin to MyUsage's native `--antigravity-statusline` collector, then passes the same bytes to any original command while preserving stdout, stderr, exit status, and unrelated settings. When no prior command is configured, MyUsage sets `stack_with_default: true` so `agy`'s built-in status line remains visible, and removes that added flag when disconnecting. **Disconnect** restores only the original command and `enabled` / `type` state; if you edit the command outside MyUsage, MyUsage refuses to overwrite your change and offers **Reveal** / **Reset**.

Snapshots live only in `~/Library/Application Support/MyUsage/AntigravityStatusline/snapshots/` (`0700` directories, `0600` files and locks, excluded from system backup). Only allowlisted fields (`schemaVersion`, local `receivedAt`, `sessionID`, `cliVersion`, `planTier`, `email`, and quota buckets) are persisted. Live language server RPC remains preferred when a tokenized process is running; otherwise MyUsage displays the latest local statusline receipt with the same 15-minute age label, read-time bucket expiration, data-state icon, and valid-only notification eligibility as Claude Code.

## LiteLLM gateways

Open **Settings → Providers → Add Gateway…**. Enter a name, your gateway's HTTPS base URL, and API key, then **Check Usage Access** and **Add Provider**. Vendor is currently fixed to LiteLLM. Multiple connections to the same vendor remain independent; keys are stored in this Mac's Keychain. Changing the host requires re-entering a key.

Saved keys survive app restarts. After an update or local rebuild, macOS may require Keychain authorization again because MyUsage is ad-hoc signed. Click **Refresh**, or leave the key field empty in **Edit Gateway → Check Usage Access**, and choose **Always Allow** in the system dialog to retain access for that build. Background refreshes never prompt; denied access preserves the saved key and shows an authorization message.

The check reads your own `/key/info`, then `/user/info?user_id=…` when your identity is known. If the key cannot identify a user, an optional User ID field appears. If both scopes are readable, choose **My account** (all linked keys) or **This API key**. The check also probes one short page of account history; history permission failures do not discard a readable budget. Unverified settings can be saved for later.

Account history comes from `/user/daily/activity`, from the first day of the current month through today in UTC. Availability depends on the deployment and key permissions. Key-only scope currently shows its summary without borrowing account history. Budget-period spend and monthly logged usage can differ. Missing values stay unknown; incomplete pagination/model breakdowns are labeled. Gateway-reported costs are separate from local estimates and are not summed across instances.

Model names and per-model metrics come from `breakdown.model_groups`, using the aliases visible in clients such as Codex and Claude Code. If model groups are missing, model details remain unavailable; deployment-level `models` are not used as a fallback because their names and request coverage can differ.

## Build from Source

```bash
# Release build + app bundle
./Scripts/package_app.sh

# Or build release binary only
swift build -c release

# Open packaged app
open MyUsage.app

# Regenerate Light + Dark AppIcon.icon, AppIcon.icns, AppIcon.appiconset, site icons, and OG card
swift Scripts/generate_app_icon.swift
```

Open in Xcode (SwiftPM workspace):

```bash
open .swiftpm/xcode/package.xcworkspace
```

## Architecture Notes

- `UsageManager` drives provider discovery, refresh orchestration, notifications, and UI state.
- Provider adapters normalize external APIs, local statusline snapshots, and session logs into shared snapshot and `LocalUsageReport` models.
- `ModelPricingCatalog` fetches model rates from `models.dev/api.json` (cached locally for 24 hours with a bundled offline fallback) to compute API-equivalent cost estimates (`~` / `≥`) for Codex and Antigravity.

More details: [docs/architecture.md](docs/architecture.md)

## Privacy and Data

- Claude Code quota uses only opt-in local statusline snapshots; its costs and tokens come from local JSONL logs. Other provider integrations read their required local credentials, local state files, and Keychain entries on this Mac.
- Network requests are sent only to configured provider/gateway endpoints, `models.dev/api.json` for pricing refresh, and GitHub Releases for optional update checks.
- MyUsage does not operate a cloud backend and collects zero telemetry.

## Roadmap

Possible directions, not commitments. Open an issue if any of these would make MyUsage materially more useful for you:

- **Notarized + signed releases** — so the `.app` opens without the Gatekeeper warning on a fresh Mac. Blocked on an Apple Developer account.
- **More providers as APIs become available.** GitHub Copilot is the most requested but doesn't currently expose per-user usage to individual subscribers; we'll add it the moment that changes.
- **iOS / iPadOS companion** for at-a-glance checking when you're not at a Mac. Lower priority than core macOS feature work.

## License

MIT
