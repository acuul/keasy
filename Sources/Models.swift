import Foundation

enum AppKind: String, CaseIterable, Codable {
    case t3Code = "T3 Code"
    case claudeCode = "Claude Code"
    case codex = "Codex"
    case antigravity = "Antigravity"
    case opencode = "OpenCode"
    case omp = "OMP"
    case manual = "Folder"

    var shortLabel: String {
        switch self {
        case .t3Code: return "T3"
        case .claudeCode: return "Claude"
        case .codex: return "Codex"
        case .antigravity: return "Antigravity"
        case .opencode: return "OpenCode"
        case .omp: return "OMP"
        case .manual: return "Folder"
        }
    }

    var symbolName: String {
        switch self {
        case .t3Code: return "square.stack.3d.up"
        case .claudeCode: return "sparkles"
        case .codex: return "terminal"
        case .antigravity: return "arrow.up.circle"
        case .opencode: return "chevron.left.forwardslash.chevron.right"
        case .omp: return "command"
        case .manual: return "folder"
        }
    }

    var candidateBundleIDs: [String] {
        switch self {
        case .t3Code: return ["com.t3tools.t3code"]
        case .claudeCode: return ["com.anthropic.claudefordesktop"]
        case .codex: return ["com.openai.codex"]
        case .antigravity: return ["com.google.antigravity"]
        case .opencode: return ["ai.opencode.desktop"]
        case .omp: return [
            "com.mitchellh.ghostty",
            "com.googlecode.iterm2",
            "dev.warp.Warp-Stable",
            "net.kovidgoyal.kitty",
            "com.github.wez.wezterm",
            "org.alacritty",
            "com.apple.Terminal"
        ]
        case .manual: return []
        }
    }

    var candidateAppPaths: [String] {
        switch self {
        case .t3Code: return ["/Applications/T3 Code.app"]
        case .claudeCode: return ["/Applications/Claude.app"]
        case .codex: return ["/Applications/Codex.app", "/Applications/ChatGPT.app"]
        case .antigravity: return ["/Applications/Antigravity.app"]
        case .opencode: return ["/Applications/OpenCode.app", "/Applications/opencode.app"]
        case .omp: return ["/System/Applications/Utilities/Terminal.app"]
        case .manual: return []
        }
    }
}

enum EnvFileKind: String, CaseIterable {
    case env = ".env"
    case envLocal = ".env.local"
    case envExample = ".env.example"

    var filename: String { rawValue }

    var isSecretByDefault: Bool {
        switch self {
        case .env, .envLocal: return true
        case .envExample: return false
        }
    }

    var sortOrder: Int {
        switch self {
        case .envLocal: return 0
        case .env: return 1
        case .envExample: return 2
        }
    }
}

struct EnvFileInfo: Equatable {
    let kind: EnvFileKind
    let url: URL
    let exists: Bool
    let keyCount: Int
}

struct DetectedProject: Equatable {
    let path: String
    let name: String
    let source: AppKind
    let detail: String?
    /// When the detected path is a git worktree, optionally holds the primary repo root.
    let alternateRoot: String?
    let alternateLabel: String?

    var url: URL { URL(fileURLWithPath: path) }

    var shortPath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }
}

enum EnvLineKind {
    case blank
    case comment(String)
    case entry(EnvEntry)
}

struct EnvEntry: Equatable {
    var key: String
    var value: String
    var hasExportPrefix: Bool
    var quoteStyle: QuoteStyle
    var inlineComment: String?
    /// Tracks whether the user modified this entry so untouched lines serialize losslessly.
    var isDirty: Bool

    enum QuoteStyle: Equatable {
        case none
        case single
        case double
    }

    init(
        key: String,
        value: String,
        hasExportPrefix: Bool = false,
        quoteStyle: QuoteStyle = .none,
        inlineComment: String? = nil,
        isDirty: Bool = false
    ) {
        self.key = key
        self.value = value
        self.hasExportPrefix = hasExportPrefix
        self.quoteStyle = quoteStyle
        self.inlineComment = inlineComment
        self.isDirty = isDirty
    }
}

struct RawEnvLine {
    let raw: String
    var kind: EnvLineKind
}

struct EnvDocument {
    let url: URL
    let kind: EnvFileKind
    var lines: [RawEnvLine]
    let hadTrailingNewline: Bool
    let originalPermissions: Int?

    var entryIndices: [Int] {
        lines.indices.filter {
            if case .entry = lines[$0].kind { return true }
            return false
        }
    }

    var entries: [EnvEntry] {
        entryIndices.compactMap {
            if case .entry(let e) = lines[$0].kind { return e }
            return nil
        }
    }

    mutating func updateEntry(atLineIndex lineIndex: Int, key: String, value: String) {
        guard lines.indices.contains(lineIndex),
              case .entry(var entry) = lines[lineIndex].kind else { return }
        if entry.key != key || entry.value != value {
            entry.key = key
            entry.value = value
            entry.isDirty = true
            lines[lineIndex].kind = .entry(entry)
        }
    }

    mutating func appendEntry(key: String = "", value: String = "") -> Int {
        let entry = EnvEntry(key: key, value: value, isDirty: true)
        lines.append(RawEnvLine(raw: "", kind: .entry(entry)))
        return lines.count - 1
    }

    mutating func removeLine(at lineIndex: Int) {
        guard lines.indices.contains(lineIndex) else { return }
        lines.remove(at: lineIndex)
    }

    mutating func existingKeys() -> Set<String> {
        var set = Set<String>()
        for entry in entries {
            let trimmed = entry.key.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty { set.insert(trimmed) }
        }
        return set
    }
}

enum EnvSuggestions {
    /// Applies the user's exact rule:
    /// - If `.env.local` exists, NEVER suggest creating `.env`.
    /// - If `.env` exists (and no `.env.local`), don't suggest creating `.env` or nag about `.env.local`.
    /// - If neither `.env` nor `.env.local` exists, suggest creating `.env.local` and `.env`.
    /// - If `.env.example` does not exist, always suggest creating `.env.example`.
    static func creatableKinds(for files: [EnvFileInfo]) -> [EnvFileKind] {
        let existsByKind = Dictionary(uniqueKeysWithValues: files.map { ($0.kind, $0.exists) })
        let hasEnv = existsByKind[.env] ?? false
        let hasLocal = existsByKind[.envLocal] ?? false
        let hasExample = existsByKind[.envExample] ?? false

        var suggestions: [EnvFileKind] = []
        if !hasLocal && !hasEnv {
            suggestions.append(.envLocal)
            suggestions.append(.env)
        }
        if !hasExample {
            suggestions.append(.envExample)
        }
        return suggestions
    }

    /// Best source file for populating keys into a new or existing `.env.example`.
    static func templateSource(for files: [EnvFileInfo]) -> EnvFileInfo? {
        if let local = files.first(where: { $0.kind == .envLocal && $0.exists }) {
            return local
        }
        if let env = files.first(where: { $0.kind == .env && $0.exists }) {
            return env
        }
        return nil
    }
}
