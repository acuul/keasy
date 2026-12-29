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

enum AgentIntegrations {
    private static let startMarker = "<!-- keasy -->"
    private static let endMarker = "<!-- /keasy -->"
    private static let instructionLine = "Missing env key? Run `keasy ask KEY \"Service -> Menu\" \"https://...\"`. No-project session and established a working dir? Run `keasy dir <path>`."

    private static var managedBlock: String {
        "\(startMarker)\n\(instructionLine)\n\(endMarker)"
    }

    private static var home: String {
        FileManager.default.homeDirectoryForCurrentUser.path
    }

    private static var fm: FileManager { FileManager.default }

    // MARK: - Detection

    static func installedStatuses() -> [AgentIntegrationStatus] {
        var result: [AgentIntegrationStatus] = []

        // 1. Claude Code (official SessionStart hook in ~/.claude/settings.json)
        let claudeInstalled = isAppInstalled(bundleID: "com.anthropic.claudefordesktop", path: "/Applications/Claude.app")
            || fm.fileExists(atPath: "\(home)/.claude")
            || fm.fileExists(atPath: "\(home)/.local/bin/claude")
        let claudeConfigured = isClaudeHookInstalled()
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

        // 2. Codex (~/.codex/AGENTS.md)
        let codexInstalled = isAppInstalled(bundleID: "com.openai.codex", path: "/Applications/Codex.app")
            || fm.fileExists(atPath: "\(home)/.codex")
            || fm.fileExists(atPath: "\(home)/.local/bin/codex")
        let codexConfigured = hasManagedBlock(at: "\(home)/.codex/AGENTS.md")
        if codexInstalled {
            result.append(AgentIntegrationStatus(
                kind: .codex,
                id: "codex",
                name: "Codex",
                subtitle: "~/.codex/AGENTS.md",
                isInstalled: true,
                isConfigured: codexConfigured,
                canToggleDirectly: true
            ))
        }

        // 3. Antigravity (~/.gemini/GEMINI.md)
        let agyInstalled = isAppInstalled(bundleID: "com.google.antigravity", path: "/Applications/Antigravity.app")
            || fm.fileExists(atPath: "\(home)/.gemini/antigravity")
        let agyConfigured = hasManagedBlock(at: "\(home)/.gemini/GEMINI.md")
        if agyInstalled {
            result.append(AgentIntegrationStatus(
                kind: .antigravity,
                id: "antigravity",
                name: "Antigravity",
                subtitle: "~/.gemini/GEMINI.md",
                isInstalled: true,
                isConfigured: agyConfigured,
                canToggleDirectly: true
            ))
        }

        // 4. OpenCode (~/.config/opencode/AGENTS.md)
        let opencodeInstalled = isAppInstalled(bundleID: "ai.opencode.desktop", path: "/Applications/OpenCode.app")
            || fm.fileExists(atPath: "\(home)/Library/Application Support/ai.opencode.desktop")
            || fm.fileExists(atPath: "\(home)/.config/opencode")
        let opencodeConfigured = hasManagedBlock(at: "\(home)/.config/opencode/AGENTS.md")
        if opencodeInstalled {
            result.append(AgentIntegrationStatus(
                kind: .opencode,
                id: "opencode",
                name: "OpenCode",
                subtitle: "~/.config/opencode/AGENTS.md",
                isInstalled: true,
                isConfigured: opencodeConfigured,
                canToggleDirectly: true
            ))
        }

        // 5. OMP (~/.omp/agent/AGENTS.md)
        let ompInstalled = fm.fileExists(atPath: "\(home)/.omp")
            || fm.fileExists(atPath: "\(home)/.local/bin/omp")
        let ompConfigured = hasManagedBlock(at: "\(home)/.omp/agent/AGENTS.md")
        if ompInstalled {
            result.append(AgentIntegrationStatus(
                kind: .omp,
                id: "omp",
                name: "OMP",
                subtitle: "~/.omp/agent/AGENTS.md",
                isInstalled: true,
                isConfigured: ompConfigured,
                canToggleDirectly: true
            ))
        }

        // 6. T3 Code (inherits Claude Code & Codex hooks automatically)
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
            try setClaudeHook(enabled: true)
        case "codex":
            try setManagedBlock(at: "\(home)/.codex/AGENTS.md", enabled: true)
        case "antigravity":
            try setManagedBlock(at: "\(home)/.gemini/GEMINI.md", enabled: true)
        case "opencode":
            try setManagedBlock(at: "\(home)/.config/opencode/AGENTS.md", enabled: true)
        case "omp":
            try setManagedBlock(at: "\(home)/.omp/agent/AGENTS.md", enabled: true)
        default:
            break
        }
    }

    static func remove(id: String) throws {
        switch id {
        case "claude":
            try setClaudeHook(enabled: false)
        case "codex":
            try setManagedBlock(at: "\(home)/.codex/AGENTS.md", enabled: false)
        case "antigravity":
            try setManagedBlock(at: "\(home)/.gemini/GEMINI.md", enabled: false)
        case "opencode":
            try setManagedBlock(at: "\(home)/.config/opencode/AGENTS.md", enabled: false)
        case "omp":
            try setManagedBlock(at: "\(home)/.omp/agent/AGENTS.md", enabled: false)
        default:
            break
        }
    }

    // MARK: - Claude Code JSON Hook

    private static var claudeSettingsPath: String { "\(home)/.claude/settings.json" }

    private static func isClaudeHookInstalled() -> Bool {
        guard let data = fm.contents(atPath: claudeSettingsPath),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let hooks = root["hooks"] as? [String: Any],
              let sessionStart = hooks["SessionStart"] as? [[String: Any]] else {
            return false
        }
        return sessionStart.contains { entry in
            guard let list = entry["hooks"] as? [[String: Any]] else { return false }
            return list.contains { ($0["command"] as? String)?.trimmingCharacters(in: .whitespaces) == "keasy hint" }
        }
    }

    private static func setClaudeHook(enabled: Bool) throws {
        let url = URL(fileURLWithPath: claudeSettingsPath)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)

        var root: [String: Any] = [:]
        if let data = fm.contents(atPath: claudeSettingsPath),
           let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            root = parsed
        }

        var hooks = (root["hooks"] as? [String: Any]) ?? [:]
        var sessionStart = (hooks["SessionStart"] as? [[String: Any]]) ?? []

        if enabled {
            if !isClaudeHookInstalled() {
                sessionStart.append([
                    "matcher": "",
                    "hooks": [["type": "command", "command": "keasy hint"]]
                ])
            }
        } else {
            sessionStart.removeAll { entry in
                guard let list = entry["hooks"] as? [[String: Any]] else { return false }
                return list.contains { ($0["command"] as? String)?.trimmingCharacters(in: .whitespaces) == "keasy hint" }
            }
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

        let out = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        var finalData = out
        finalData.append(0x0A)
        try finalData.write(to: url, options: .atomic)
    }

    // MARK: - Markdown Instruction Blocks

    private static func hasManagedBlock(at path: String) -> Bool {
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return false }
        return text.contains(startMarker) && text.contains(endMarker)
    }

    private static func setManagedBlock(at path: String, enabled: Bool) throws {
        let url = URL(fileURLWithPath: path)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)

        let existing = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        var cleaned = stripManagedBlock(from: existing)

        if enabled {
            cleaned = cleaned.trimmingCharacters(in: .newlines)
            if cleaned.isEmpty {
                cleaned = managedBlock + "\n"
            } else {
                cleaned = cleaned + "\n\n" + managedBlock + "\n"
            }
            try Data(cleaned.utf8).write(to: url, options: .atomic)
        } else if fm.fileExists(atPath: path) {
            let trimmed = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                try? fm.removeItem(at: url)
            } else {
                try Data((trimmed + "\n").utf8).write(to: url, options: .atomic)
            }
        }
    }

    private static func stripManagedBlock(from text: String) -> String {
        guard let startRange = text.range(of: startMarker),
              let endRange = text.range(of: endMarker, range: startRange.upperBound..<text.endIndex) else {
            return text
        }
        var result = text
        result.removeSubrange(startRange.lowerBound..<endRange.upperBound)
        return result.replacingOccurrences(of: "\n\n\n", with: "\n\n")
    }

    private static func isAppInstalled(bundleID: String, path: String) -> Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil
            || fm.fileExists(atPath: path)
    }
}
