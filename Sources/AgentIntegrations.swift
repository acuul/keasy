import AppKit
import Foundation

struct AgentIntegrationStatus: Identifiable {
    let kind: AppKind
    let id: String
    let name: String
    let subtitle: String
    let isInstalled: Bool
    let isConfigured: Bool
    let canToggleDirectly: Bool
}

/// Manages native lifecycle hooks / plugins / extensions for every supported agent harness.
/// Never modifies user instruction files (`CLAUDE.md`, `AGENTS.md`, `GEMINI.md`).
enum AgentIntegrations {
    private static var home: String {
        FileManager.default.homeDirectoryForCurrentUser.path
    }

    private static var fm: FileManager { FileManager.default }

    // MARK: - Paths

    private static var keasyBin: String { "\(home)/.local/bin/keasy" }
    private static var claudeSettingsPath: String { "\(home)/.claude/settings.json" }
    private static var codexHooksPath: String { "\(home)/.codex/hooks.json" }
    private static var antigravityHooksPath: String { "\(home)/.gemini/config/hooks.json" }
    private static var opencodePluginPath: String { "\(home)/.config/opencode/plugins/keasy.js" }
    private static var ompExtensionPath: String { "\(home)/.omp/agent/extensions/keasy.ts" }

    // MARK: - Detection

    static func installedStatuses() -> [AgentIntegrationStatus] {
        var result: [AgentIntegrationStatus] = []

        // 1. Claude Code — native SessionStart hook in ~/.claude/settings.json
        let claudeInstalled = isAppInstalled(bundleID: "com.anthropic.claudefordesktop", path: "/Applications/Claude.app")
            || fm.fileExists(atPath: "\(home)/.claude")
            || fm.fileExists(atPath: "\(home)/.local/bin/claude")
        let claudeConfigured = isJSONHookInstalled(at: claudeSettingsPath, commandContains: "keasy hint")
        if claudeInstalled {
            result.append(AgentIntegrationStatus(
                kind: .claudeCode,
                id: "claude",
                name: "Claude Code",
                subtitle: "SessionStart hook",
                isInstalled: true,
                isConfigured: claudeConfigured,
                canToggleDirectly: true
            ))
        }

        // 2. Codex — native SessionStart hook in ~/.codex/hooks.json (trust once via /hooks)
        let codexInstalled = isAppInstalled(bundleID: "com.openai.codex", path: "/Applications/Codex.app")
            || fm.fileExists(atPath: "\(home)/.codex")
            || fm.fileExists(atPath: "\(home)/.local/bin/codex")
        let codexConfigured = isJSONHookInstalled(at: codexHooksPath, commandContains: "keasy hint")
        if codexInstalled {
            result.append(AgentIntegrationStatus(
                kind: .codex,
                id: "codex",
                name: "Codex",
                subtitle: "hooks.json (trust via /hooks)",
                isInstalled: true,
                isConfigured: codexConfigured,
                canToggleDirectly: true
            ))
        }

        // 3. Antigravity — native SessionStart hook in ~/.gemini/config/hooks.json
        let agyInstalled = isAppInstalled(bundleID: "com.google.antigravity", path: "/Applications/Antigravity.app")
            || fm.fileExists(atPath: "\(home)/.gemini/antigravity")
        let agyConfigured = isAntigravityHookInstalled()
        if agyInstalled {
            result.append(AgentIntegrationStatus(
                kind: .antigravity,
                id: "antigravity",
                name: "Antigravity",
                subtitle: "config/hooks.json",
                isInstalled: true,
                isConfigured: agyConfigured,
                canToggleDirectly: true
            ))
        }

        // 4. OpenCode — global plugin in ~/.config/opencode/plugins/keasy.js
        let opencodeInstalled = isAppInstalled(bundleID: "ai.opencode.desktop", path: "/Applications/OpenCode.app")
            || fm.fileExists(atPath: "\(home)/Library/Application Support/ai.opencode.desktop")
            || fm.fileExists(atPath: "\(home)/.config/opencode")
        let opencodeConfigured = fm.fileExists(atPath: opencodePluginPath)
        if opencodeInstalled {
            result.append(AgentIntegrationStatus(
                kind: .opencode,
                id: "opencode",
                name: "OpenCode",
                subtitle: "plugins/keasy.js",
                isInstalled: true,
                isConfigured: opencodeConfigured,
                canToggleDirectly: true
            ))
        }

        // 5. OMP — global extension in ~/.omp/agent/extensions/keasy.ts
        let ompInstalled = fm.fileExists(atPath: "\(home)/.omp")
            || fm.fileExists(atPath: "\(home)/.local/bin/omp")
        let ompConfigured = fm.fileExists(atPath: ompExtensionPath)
        if ompInstalled {
            result.append(AgentIntegrationStatus(
                kind: .omp,
                id: "omp",
                name: "OMP",
                subtitle: "extensions/keasy.ts",
                isInstalled: true,
                isConfigured: ompConfigured,
                canToggleDirectly: true
            ))
        }

        // 6. T3 Code — inherits Claude Code & Codex SessionStart hooks automatically
        let t3Installed = isAppInstalled(bundleID: "com.t3tools.t3code", path: "/Applications/T3 Code.app")
            || fm.fileExists(atPath: "\(home)/.t3")
        if t3Installed {
            result.append(AgentIntegrationStatus(
                kind: .t3Code,
                id: "t3",
                name: "T3 Code",
                subtitle: "Via Claude / Codex hooks",
                isInstalled: true,
                isConfigured: claudeConfigured || codexConfigured,
                canToggleDirectly: false
            ))
        }

        return result
    }

    // MARK: - Install / Remove

    static func installAll() throws {
        for status in installedStatuses() where status.canToggleDirectly {
            try install(id: status.id)
        }
    }

    static func install(id: String) throws {
        switch id {
        case "claude":
            try setJSONSessionStartHook(at: claudeSettingsPath, command: "\"\(keasyBin)\" hint", matcher: "", enabled: true)
        case "codex":
            try setJSONSessionStartHook(at: codexHooksPath, command: "\"\(keasyBin)\" hint", matcher: "startup", enabled: true)
        case "antigravity":
            try setAntigravityHook(enabled: true)
        case "opencode":
            try setOpenCodePlugin(enabled: true)
        case "omp":
            try setOMPExtension(enabled: true)
        default:
            break
        }
    }

    static func remove(id: String) throws {
        switch id {
        case "claude":
            try setJSONSessionStartHook(at: claudeSettingsPath, command: "\"\(keasyBin)\" hint", matcher: "", enabled: false)
        case "codex":
            try setJSONSessionStartHook(at: codexHooksPath, command: "\"\(keasyBin)\" hint", matcher: "startup", enabled: false)
        case "antigravity":
            try setAntigravityHook(enabled: false)
        case "opencode":
            try setOpenCodePlugin(enabled: false)
        case "omp":
            try setOMPExtension(enabled: false)
        default:
            break
        }
    }

    // MARK: - Claude Code & Codex (`hooks.SessionStart` JSON)

    private static func isJSONHookInstalled(at path: String, commandContains needle: String) -> Bool {
        guard let data = fm.contents(atPath: path),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let hooks = root["hooks"] as? [String: Any],
              let sessionStart = hooks["SessionStart"] as? [[String: Any]] else {
            return false
        }
        return sessionStart.contains { entry in
            guard let list = entry["hooks"] as? [[String: Any]] else { return false }
            return list.contains { ($0["command"] as? String)?.contains(needle) == true }
        }
    }

    private static func setJSONSessionStartHook(at path: String, command: String, matcher: String, enabled: Bool) throws {
        let url = URL(fileURLWithPath: path)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)

        var root: [String: Any] = [:]
        if let data = fm.contents(atPath: path),
           let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            root = parsed
        }

        var hooks = (root["hooks"] as? [String: Any]) ?? [:]
        var sessionStart = (hooks["SessionStart"] as? [[String: Any]]) ?? []

        // Always strip older bare/duplicate keasy hint entries first so updates stay clean.
        sessionStart.removeAll { entry in
            guard let list = entry["hooks"] as? [[String: Any]] else { return false }
            return list.contains { ($0["command"] as? String)?.contains("keasy hint") == true }
        }

        if enabled {
            sessionStart.append([
                "matcher": matcher,
                "hooks": [["type": "command", "command": command]]
            ])
        }

        if sessionStart.isEmpty {
            hooks.removeValue(forKey: "SessionStart")
        } else {
            hooks["SessionStart"] = sessionStart
        }

        if hooks.isEmpty {
            root.removeValue(forKey: "hooks")
        } else {
            root["hooks"] = hooks
        }

        if root.isEmpty && !enabled {
            try? fm.removeItem(at: url)
            return
        }

        var out = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        out.append(0x0A)
        try out.write(to: url, options: .atomic)
    }

    // MARK: - Antigravity (`~/.gemini/config/hooks.json`)

    private static func isAntigravityHookInstalled() -> Bool {
        guard let data = fm.contents(atPath: antigravityHooksPath),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let keasy = root["keasy"] as? [String: Any],
              let sessionStart = keasy["SessionStart"] as? [[String: Any]] else {
            return false
        }
        return !sessionStart.isEmpty
    }

    private static func setAntigravityHook(enabled: Bool) throws {
        let url = URL(fileURLWithPath: antigravityHooksPath)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)

        var root: [String: Any] = [:]
        if let data = fm.contents(atPath: antigravityHooksPath),
           let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            root = parsed
        }

        if enabled {
            root["keasy"] = [
                "SessionStart": [
                    [
                        "type": "command",
                        "command": "\"\(keasyBin)\" hint --json",
                        "timeout": 5
                    ]
                ]
            ]
        } else {
            root.removeValue(forKey: "keasy")
        }

        if root.isEmpty && !enabled {
            try? fm.removeItem(at: url)
            return
        }

        var out = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        out.append(0x0A)
        try out.write(to: url, options: .atomic)
    }

    // MARK: - OpenCode (`~/.config/opencode/plugins/keasy.js`)

    private static func setOpenCodePlugin(enabled: Bool) throws {
        let url = URL(fileURLWithPath: opencodePluginPath)
        if !enabled {
            try? fm.removeItem(at: url)
            return
        }
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let source = """
        import { execFileSync } from "node:child_process";

        // Managed by keasy — injects a 1-line hint only in no-project/scratch sessions.
        export default async function keasyPlugin({ client, directory }) {
          return {
            event: async ({ event }) => {
              if (event?.type !== "session.created") return;
              try {
                const args = directory ? ["hint", "--project", directory] : ["hint"];
                const hint = execFileSync("\(keasyBin)", args, { encoding: "utf8" }).trim();
                if (!hint) return;
                const sessionID = event?.properties?.id || event?.properties?.info?.id;
                if (sessionID && client?.session?.prompt) {
                  await client.session.prompt({
                    sessionID,
                    noReply: true,
                    parts: [{ type: "text", text: hint }],
                  });
                }
              } catch {}
            },
          };
        }
        """
        try Data(source.utf8).write(to: url, options: .atomic)
    }

    // MARK: - OMP (`~/.omp/agent/extensions/keasy.ts`)

    private static func setOMPExtension(enabled: Bool) throws {
        let url = URL(fileURLWithPath: ompExtensionPath)
        if !enabled {
            try? fm.removeItem(at: url)
            return
        }
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let source = """
        import { execFileSync } from "node:child_process";

        // Managed by keasy — runs on session_start and emits a hint only in no-project/scratch sessions.
        export default function (pi: any) {
          pi.on("session_start", async (_event: any, ctx: any) => {
            try {
              const args = ctx?.cwd ? ["hint", "--project", ctx.cwd] : ["hint"];
              const hint = execFileSync("\(keasyBin)", args, { encoding: "utf8" }).trim();
              if (!hint) return;
              if (typeof pi.sendMessage === "function") {
                pi.sendMessage({ customType: "keasy-hint", content: hint, display: false });
              } else {
                ctx?.ui?.notify?.(hint, "info");
              }
            } catch {}
          });
        }
        """
        try Data(source.utf8).write(to: url, options: .atomic)
    }

    private static func isAppInstalled(bundleID: String, path: String) -> Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil
            || fm.fileExists(atPath: path)
    }
}
