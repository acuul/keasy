<p align="center">
  <img src="assets/icon.png" width="96" height="96" alt="keasy icon" />
</p>

<h1 align="center">keasy</h1>

<p align="center">
  An ultra-lightweight native macOS menu bar <code>.env</code> manager that follows your active AI coding app — and lets agents ask you for missing keys in 1 token.
</p>

---

## Why

Stop opening VS Code just to paste an API key. **keasy** sits in your menu bar (~500 KB native Swift/AppKit binary, 0% idle CPU, zero Electron/WebView), detects whichever project and tab is focused, and lets you edit `.env`, `.env.local`, and `.env.example` directly from a minimal popover.

## Supported Apps

- **T3 Code** — matches focused `project / thread` window title (with worktree ↔ main repo switching)
- **Claude Code** (Desktop) — matches focused session title
- **Codex** (Desktop / ChatGPT app) — matches active thread & local project roots
- **Antigravity** — matches focused conversation workspace
- **OpenCode** (Desktop) — matches active session/project
- **OMP** (TUI) — detects running `omp` processes via `libproc` and matches terminal window title

Click the **app icon** in the top-right header to switch between any **currently open** supported apps.

## Features

- **Smart `.env` detection** — auto-detects `.env`, `.env.local`, and `.env.example` with key counts
  - If `.env.local` exists, it **never** suggests creating `.env`
  - Missing `.env.example` can be created pre-seeded with keys (values blanked) and comments preserved
- **Lossless Key/Value editor** — double-click a file row to drop down a clean editor preserving untouched comments, `export` prefixes, quotes, inline comments, and file permissions (`⌘S` atomic save, `Esc` back, mask/reveal eye toggle, filter bar when > 6 keys)
- **1-token agent key requests** — agents flag missing keys with a single command, triggering a native notification and an amber guide icon inside the editor + a tiny hovering setup card under the menu bar until you paste the value
- **Launch at Login** — toggle from the `…` menu

## Install

Requires macOS 13+ and Xcode Command Line Tools (`swiftc`).

### One-line install

```sh
curl -fsSL https://raw.githubusercontent.com/acuul/keasy/main/install.sh | bash
```

### From source

```sh
git clone https://github.com/acuul/keasy.git
cd keasy
./install.sh
```

### Uninstall

```sh
./install.sh --uninstall
```

## Agent CLI (`keasy`)

`install.sh` installs the standalone `keasy` CLI to `~/.local/bin/keasy`.

```sh
# Flag an empty key (prints "ok" — 1 token)
keasy ask CLOUDFLARE_API_TOKEN "Cloudflare -> R2 -> Manage API Tokens" "https://dash.cloudflare.com/"

# Send a markdown file for quick editing in keasy's dropdown (prints "ok")
keasy md ./PLAN.md

# Register the active dir for a session that started in "no project" / scratch (prints "ok")
keasy dir /path/to/project

# Check whether a key is already set (exit 0 = set, 1 = empty)
keasy check CLOUDFLARE_API_TOKEN

# List or clear pending requests
keasy list
keasy done CLOUDFLARE_API_TOKEN
```

### Native `SessionStart` Hooks (Settings menu)

Open **`…` → `Settings…`** (`⌘,`) to detect installed agent harnesses and install their native lifecycle hooks in one click — without modifying `CLAUDE.md`, `AGENTS.md`, or `GEMINI.md`:

| Harness | Native mechanism |
| --- | --- |
| **Claude Code** | `SessionStart` hook in `~/.claude/settings.json` |
| **Codex** | `SessionStart` hook in `~/.codex/hooks.json` (trust once via `/hooks`) |
| **Antigravity** | `SessionStart` hook in `~/.gemini/config/hooks.json` (`keasy hint --json`) |
| **OpenCode** | Global plugin `~/.config/opencode/plugins/keasy.js` (`session.created`) |
| **OMP** | Global extension `~/.omp/agent/extensions/keasy.ts` (`session_start`) |
| **T3 Code** | Inherits Claude Code / Codex hooks automatically |

`keasy hint` prints **nothing** (0 tokens; `{}` in `--json` mode) when inside an established repo/project, and only emits a tiny 1-line nudge in scratch/home/no-project sessions:

```text
Ignore if irrelevant. If you establish a working dir, run: keasy dir <path>
```

When the agent calls `keasy dir <path>`, keasy immediately tracks that directory for the app/session (without needing to reopen or restart anything).

Optional flags: `--agent "Name"`, `--file .env.local`, `--project /path/to/repo`, `--url https://...`.

The calling agent name (T3 Code, Claude Code, Codex, Antigravity, OpenCode, OMP) and project path (`PWD`) are auto-detected. When you click the amber **`!`** icon on a flagged key and open the hyperlink, **keasy** collapses into a compact non-activating card hovering under the menu bar with only the instructions, link, and a `Paste` / `Save` field until the key is entered.

### Tip: tell your agents in one line

Add this to your `CLAUDE.md` / `AGENTS.md`:

```md
Missing env key? Run: keasy ask KEY "Service -> Menu -> Action" "https://..."
```

## License

MIT
