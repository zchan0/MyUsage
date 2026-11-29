---
title: Providers, Statusline Bridges & Local Privacy
description: How MyUsage reads Claude Code, Codex, Cursor, Antigravity, and LiteLLM gateways on macOS 26 without a backend or telemetry.
order: 1
---

MyUsage runs completely locally on macOS 26+ (Tahoe). There is no MyUsage cloud service, no analytics SDK, and no third-party package dependency. Each provider reads only the narrow local artifacts or read-only usage endpoints required for that tool.

## Claude Code statusline bridge

Claude Code subscription quotas come exclusively from Claude Code's official statusline payload (`rate_limits.five_hour` and `rate_limits.seven_day`), enabled explicitly in **Settings → Providers → Claude Code → Connect**.

- **Opt-in only.** Launching MyUsage or clicking Refresh never edits Claude Code settings or launches Claude Code.
- **Preserves your existing setup.** MyUsage wraps `statusLine.command` in `CLAUDE_CONFIG_DIR/settings.json` (or `~/.claude/settings.json`), pipes the exact stdin bytes into its native `--claude-statusline` collector, and forwards the same bytes to your original command with stdout, stderr, exit status, and unrelated keys intact.
- **Safe disconnect & external edit protection.** Clicking **Disconnect** restores only the original command. If you edit or remove the command outside MyUsage, MyUsage refuses to overwrite your edit and offers **Reveal** / **Reset**.
- **Strict local snapshot isolation.** Snapshots live in `~/Library/Application Support/MyUsage/ClaudeStatusline/snapshots/` (`0700` directories, `0600` files and lock files, excluded from system backup). Only allowlisted fields (`schemaVersion`, local `receivedAt`, `sessionID`, Claude Code version, and the two quota windows) are stored per session with atomic rename.
- **Honest freshness.** Receipts older than 15 minutes are labeled stale, expired windows disappear automatically at read time, and only valid enabled snapshots can trigger limit notifications. Account email and recognized plan come purely from the local `.claude.json` profile cache for display.

## Antigravity live RPC & CLI statusline fallback

Antigravity supports two quota sources automatically:

1. **Live local language server RPC** — reads grouped rolling `5h` / `7d` buckets via `RetrieveUserQuotaSummary` (with fallback to legacy per-model quotas) whenever a tokenized local process is running.
2. **Opt-in Antigravity CLI (`agy`) statusline** — enabled under **Settings → Providers → Antigravity → Connect** as a fallback for builds using private stdin tokens (Antigravity 2.34+) or CLI-only sessions.

The wrapper updates `ANTIGRAVITY_CLI_CONFIG_DIR/settings.json` (or `~/.gemini/antigravity-cli/settings.json`), sets `stack_with_default: true` when no prior command exists so `agy`'s built-in status line stays visible, and writes allowlisted snapshots to `~/Library/Application Support/MyUsage/AntigravityStatusline/snapshots/` (`0700` / `0600`, excluded from backup) with the same 15-minute age policy and valid-only notification guard as Claude Code.

## Local usage charts & API-equivalent cost estimates

Claude Code, Codex, and Antigravity all scan local session logs and conversation transcripts to build **Today (hourly)** and **30-day** activity charts:

- **Claude Code** reads local JSONL session logs and reports exact agent-reported costs alongside token totals and prompt-cache hit rates.
- **Codex** (local JSONL logs) and **Antigravity** (`~/.gemini/antigravity/brain/` transcripts) compute **API-equivalent cost estimates** using `ModelPricingCatalog`, which fetches `models.dev/api.json` into a 24-hour local cache with a bundled offline fallback, supporting cached-input rates and long-context pricing tiers.
- Estimated totals are explicitly prefixed with `~` (or `≥` when any tokens belong to an unpriced model) with explanatory hover tooltips so estimates are never confused with billed invoices.

## LiteLLM gateways

Open **Settings → Providers → Add Gateway…** to add one or more named LiteLLM instances:

- **Keychain-only credentials.** API keys are saved strictly in macOS Keychain; changing the host requires re-entering the key. Because MyUsage is ad-hoc signed, updating or rebuilding the app may prompt once on manual **Refresh** or **Check Usage Access** — choose **Always Allow** for that build. Background refreshes never trigger Keychain prompts.
- **Read-only scope discovery.** Checks `/key/info`, then `/user/info?user_id=…` when user identity is known, letting you choose **My account** or **This API key** when both are readable.
- **Month-to-date model breakdown.** Account scope optionally reads `/user/daily/activity` (UTC month-to-date) and maps `breakdown.model_groups` to client-facing model aliases without falling back to internal deployment names.

## Historical note on multi-device sync

Earlier versions of MyUsage (prior to v0.21.0) included a BYO-sync-folder ledger for cross-Mac cost aggregation. That feature was retired in v0.21.0 in favor of fast single-pass local log scans and macOS 26 Liquid Glass simplicity. The archival design note remains available at [Multi-device sync (archived)](/MyUsage/docs/multi-device-sync).
