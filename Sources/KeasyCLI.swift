import Darwin
import Foundation

// Ultra-minimal 1-token CLI for agents to interact with keasy.
// Usage:
//   keasy ask KEY ["Service -> Menu -> Settings"] [https://...] [--agent Name] [--file .env.local] [--project /path]
//   keasy md <file.md> [--agent Name] | --done [file.md] | --clear
//   keasy dir [path] [--agent Name] [--clear]
//   keasy hint
//   keasy done KEY [--file .env.local] [--project /path]
//   keasy check KEY [--file .env.local] [--project /path]
//   keasy list

private struct CLIKeyRequest: Codable {
    let id: String
    let key: String
    let agent: String
    let projectPath: String
    let fileName: String
    let instructions: String
    let url: String?
    let createdAt: TimeInterval
}

private struct CLISessionDirOverride: Codable {
    let agent: String
    let projectPath: String
    let updatedAt: TimeInterval
}

private struct CLIMarkdownItem: Codable {
    let id: String
    let path: String
    let agent: String?
    let addedAt: TimeInterval
}

@main
enum KeasyCLI {
    static let requestUpdatedNotification = Notification.Name("local.keasy.requestUpdated")
    static let requestResolvedNotification = Notification.Name("local.keasy.requestResolved")
    static let sessionUpdatedNotification = Notification.Name("local.keasy.sessionUpdated")
    static let mdUpdatedNotification = Notification.Name("local.keasy.mdUpdated")
    static let mdDoneNotification = Notification.Name("local.keasy.mdDone")

    static let hintLine = "Ignore if irrelevant. If you establish a working dir, run: keasy dir <path>"

    static var supportDir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("keasy")
    }

    static var requestsURL: URL { supportDir.appendingPathComponent("requests.json") }
    static var sessionsURL: URL { supportDir.appendingPathComponent("sessions.json") }
    static var markdownURL: URL { supportDir.appendingPathComponent("markdown.json") }

    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        guard let cmd = args.first else {
            fputs("usage: keasy ask KEY [\"A -> B\"] [url] | dir [path] | hint | done KEY | check KEY | list\n", stderr)
            exit(2)
        }

        let rest = Array(args.dropFirst())
        switch cmd {
        case "ask":
            handleAsk(rest)
        case "md":
            handleMD(rest)
        case "dir":
            handleDir(rest)
        case "hint":
            handleHint(rest)
        case "done", "clear":
            handleDone(rest)
        case "check":
            handleCheck(rest)
        case "list":
            handleList()
        default:
            handleAsk(args)
        }
    }

    private static func parseArgs(_ args: [String]) -> ([String], [String: String], Set<String>) {
        var positional: [String] = []
        var flags: [String: String] = [:]
        var boolFlags = Set<String>()
        var i = 0
        while i < args.count {
            let a = args[i]
            if a == "--clear" || a == "--force" || a == "--json" || a == "--done" {
                boolFlags.insert(String(a.dropFirst(2)))
                i += 1
            } else if a.hasPrefix("--"), i + 1 < args.count {
                flags[String(a.dropFirst(2))] = args[i + 1]
                i += 2
            } else {
                positional.append(a)
                i += 1
            }
        }
        return (positional, flags, boolFlags)
    }

    private static func handleAsk(_ args: [String]) {
        let (pos, flags, _) = parseArgs(args)
        guard let key = pos.first?.trimmingCharacters(in: .whitespaces), !key.isEmpty else {
            fputs("missing key\n", stderr)
            exit(2)
        }

        let projectPath = resolveProjectPath(flags["project"])
        let fileName = resolveFileName(flags["file"], projectPath: projectPath)
        let agent = flags["agent"] ?? detectAgentName()
        let instructions = pos.count >= 2 ? pos[1] : ""
        let url: String?
        if let explicit = flags["url"] {
            url = explicit
        } else if pos.count >= 3 {
            url = pos[2]
        } else {
            url = nil
        }

        let id = "\(projectPath.lowercased())::\(fileName)::\(key)"
        var list = loadRequests()
        list.removeAll { $0.id == id }
        list.append(CLIKeyRequest(
            id: id,
            key: key,
            agent: agent,
            projectPath: projectPath,
            fileName: fileName,
            instructions: instructions,
            url: url,
            createdAt: Date().timeIntervalSince1970
        ))
        saveRequests(list)
        DistributedNotificationCenter.default().postNotificationName(
            requestUpdatedNotification,
            object: id,
            userInfo: nil,
            deliverImmediately: true
        )
        print("ok")
    }

    /// Sends a markdown file to keasy for quick editing (prints "ok" — 1 token).
    private static func handleMD(_ args: [String]) {
        let (pos, flags, boolFlags) = parseArgs(args)
        var list = loadMarkdownItems()

        if boolFlags.contains("clear") || boolFlags.contains("done") {
            if let raw = pos.first {
                let norm = resolveProjectPath(raw).lowercased()
                list.removeAll { $0.id == norm || $0.path.lowercased() == norm }
            } else {
                list.removeAll()
            }
            saveMarkdownItems(list)
            DistributedNotificationCenter.default().postNotificationName(
                mdDoneNotification,
                object: pos.first,
                userInfo: nil,
                deliverImmediately: true
            )
            print("ok")
            return
        }

        guard let rawPath = pos.first else {
            fputs("usage: keasy md <file.md> [--agent Name] | --done [file.md] | --clear\n", stderr)
            exit(2)
        }
        let fullPath = resolveProjectPath(rawPath)
        guard FileManager.default.fileExists(atPath: fullPath) else {
            fputs("file not found: \(fullPath)\n", stderr)
            exit(1)
        }

        let agent = flags["agent"] ?? detectAgentName()
        let id = fullPath.lowercased()
        list.removeAll { $0.id == id }
        list.insert(CLIMarkdownItem(
            id: id,
            path: fullPath,
            agent: agent,
            addedAt: Date().timeIntervalSince1970
        ), at: 0)
        saveMarkdownItems(list)
        DistributedNotificationCenter.default().postNotificationName(
            mdUpdatedNotification,
            object: fullPath,
            userInfo: nil,
            deliverImmediately: true
        )
        print("ok")
    }

    private static func loadMarkdownItems() -> [CLIMarkdownItem] {
        guard let data = try? Data(contentsOf: markdownURL),
              let decoded = try? JSONDecoder().decode([CLIMarkdownItem].self, from: data) else {
            return []
        }
        return decoded
    }

    private static func saveMarkdownItems(_ list: [CLIMarkdownItem]) {
        try? FileManager.default.createDirectory(at: supportDir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(list) {
            try? data.write(to: markdownURL, options: .atomic)
        }
    }

    /// Registers the active working directory for a session that started in "no project" / scratch.
    private static func handleDir(_ args: [String]) {
        let (pos, flags, boolFlags) = parseArgs(args)
        let agent = flags["agent"] ?? detectAgentName()
        let agentKey = agent.lowercased()
        var sessions = loadSessions()

        if boolFlags.contains("clear") {
            sessions.removeValue(forKey: agentKey)
            saveSessions(sessions)
            DistributedNotificationCenter.default().postNotificationName(
                sessionUpdatedNotification,
                object: agentKey,
                userInfo: nil,
                deliverImmediately: true
            )
            print("ok")
            return
        }

        let projectPath = resolveProjectPath(pos.first ?? flags["project"])
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: projectPath, isDirectory: &isDir), isDir.boolValue else {
            fputs("not a directory: \(projectPath)\n", stderr)
            exit(1)
        }

        sessions[agentKey] = CLISessionDirOverride(
            agent: agent,
            projectPath: projectPath,
            updatedAt: Date().timeIntervalSince1970
        )
        saveSessions(sessions)
        DistributedNotificationCenter.default().postNotificationName(
            sessionUpdatedNotification,
            object: agentKey,
            userInfo: nil,
            deliverImmediately: true
        )
        print("ok")
    }

    /// SessionStart hook output: 0 tokens in real projects, ultra-minimal 14-word hint in no-project/scratch sessions.
    /// Pass `--json` for Antigravity's protojson `hooks.json` contract (`{"injectSteps":[...]}` or `{}`).
    private static func handleHint(_ args: [String]) {
        let (_, flags, boolFlags) = parseArgs(args)
        let useJSON = boolFlags.contains("json")
        let force = boolFlags.contains("force")

        var cwd = flags["project"]
        var hasExplicitEmptyWorkspace = false

        // Read stdin JSON payload if piped (Antigravity passes `workspacePaths` / `cwd`; Codex passes `cwd`).
        if cwd == nil, isatty(STDIN_FILENO) == 0 {
            let data = FileHandle.standardInput.readDataToEndOfFile()
            if !data.isEmpty,
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                if let ws = obj["workspacePaths"] as? [String] {
                    if let first = ws.first(where: { !$0.isEmpty }) {
                        cwd = first
                    } else {
                        hasExplicitEmptyWorkspace = true
                    }
                }
                if cwd == nil, let payloadCwd = obj["cwd"] as? String, !payloadCwd.isEmpty {
                    cwd = payloadCwd
                }
            }
        }

        let resolvedPath = resolveProjectPath(cwd)
        let shouldHint = force || hasExplicitEmptyWorkspace || isNoProjectDir(resolvedPath)

        if useJSON {
            if shouldHint {
                let payload: [String: Any] = [
                    "injectSteps": [
                        ["systemMessage": ["systemMessage": hintLine]]
                    ]
                ]
                if let out = try? JSONSerialization.data(withJSONObject: payload),
                   let str = String(data: out, encoding: .utf8) {
                    print(str)
                    return
                }
            }
            print("{}")
        } else if shouldHint {
            print(hintLine)
        }
    }

    private static func isNoProjectDir(_ path: String) -> Bool {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.standardizedFileURL.path
        let lower = path.lowercased()
        if path == home || path == "/" { return true }
        if lower.contains("/.t3/scratch") { return true }
        if lower.contains("/claude/scratch-workspaces") { return true }
        if lower.hasPrefix("/tmp") || lower.hasPrefix("/private/tmp") { return true }
        if lower.contains("/.gemini/antigravity/brain") || lower.contains("/.gemini/antigravity/scratch") { return true }
        if lower.contains("/documents/default project") { return true }

        // If inside a real git repo or directory with .env*, treat as an established project.
        var cursor = URL(fileURLWithPath: path)
        while cursor.path != "/" && cursor.path != home {
            if fm.fileExists(atPath: cursor.appendingPathComponent(".git").path)
                || fm.fileExists(atPath: cursor.appendingPathComponent(".env").path)
                || fm.fileExists(atPath: cursor.appendingPathComponent(".env.local").path)
                || fm.fileExists(atPath: cursor.appendingPathComponent(".env.example").path) {
                return false
            }
            let parent = cursor.deletingLastPathComponent()
            if parent.path == cursor.path { break }
            cursor = parent
        }
        return true
    }

    private static func handleDone(_ args: [String]) {
        let (pos, flags, _) = parseArgs(args)
        var list = loadRequests()
        if let key = pos.first {
            let projectPath = resolveProjectPath(flags["project"])
            let fileName = flags["file"]
            list.removeAll {
                $0.key == key
                && $0.projectPath.lowercased() == projectPath.lowercased()
                && (fileName == nil || $0.fileName == fileName)
            }
        } else {
            list.removeAll()
        }
        saveRequests(list)
        DistributedNotificationCenter.default().postNotificationName(
            requestResolvedNotification,
            object: pos.first,
            userInfo: nil,
            deliverImmediately: true
        )
        print("ok")
    }

    private static func handleCheck(_ args: [String]) {
        let (pos, flags, _) = parseArgs(args)
        guard let key = pos.first else { exit(2) }
        let projectPath = resolveProjectPath(flags["project"])
        let fileName = resolveFileName(flags["file"], projectPath: projectPath)
        let fileURL = URL(fileURLWithPath: projectPath).appendingPathComponent(fileName)
        guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
            print("empty")
            exit(1)
        }
        var found = false
        content.enumerateLines { line, stop in
            let t = line.trimmingCharacters(in: .whitespaces)
            guard !t.isEmpty, !t.hasPrefix("#") else { return }
            let body = t.hasPrefix("export ") ? String(t.dropFirst(7)).trimmingCharacters(in: .whitespaces) : t
            if let eq = body.firstIndex(of: "=") {
                let k = String(body[..<eq]).trimmingCharacters(in: .whitespaces)
                let v = String(body[body.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                if k == key && !v.isEmpty {
                    found = true
                    stop = true
                }
            }
        }
        print(found ? "set" : "empty")
        exit(found ? 0 : 1)
    }

    private static func handleList() {
        let list = loadRequests()
        for r in list {
            print("\(r.key) (\(r.agent)) -> \(r.projectPath)/\(r.fileName)")
        }
    }

    private static func resolveProjectPath(_ raw: String?) -> String {
        let p = raw ?? FileManager.default.currentDirectoryPath
        return URL(fileURLWithPath: (p as NSString).expandingTildeInPath).standardizedFileURL.path
    }

    private static func resolveFileName(_ raw: String?, projectPath: String) -> String {
        if let raw = raw, !raw.isEmpty { return raw }
        let fm = FileManager.default
        if fm.fileExists(atPath: (projectPath as NSString).appendingPathComponent(".env.local")) {
            return ".env.local"
        }
        if fm.fileExists(atPath: (projectPath as NSString).appendingPathComponent(".env")) {
            return ".env"
        }
        return ".env.local"
    }

    private static func detectAgentName() -> String {
        let env = ProcessInfo.processInfo.environment
        if env["T3_CODE"] != nil || env["T3CODE_ENV"] != nil { return "T3 Code" }
        if env["CLAUDECODE"] != nil || env["CLAUDE_CODE"] != nil || env["CLAUDE_CODE_ENTRYPOINT"] != nil { return "Claude Code" }
        if env["CODEX_SANDBOX"] != nil || env["CODEX_THREAD_ID"] != nil || env["CODEX_CI"] != nil { return "Codex" }
        if env["ANTIGRAVITY_AGENT"] != nil || env["AGY_SESSION_ID"] != nil { return "Antigravity" }
        if env["OPENCODE"] != nil { return "OpenCode" }
        if env["OMP"] != nil { return "OMP" }

        var pid = getppid()
        var pathBuf = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        for _ in 0..<8 {
            guard pid > 1 else { break }
            if proc_pidpath(pid, &pathBuf, UInt32(pathBuf.count)) > 0 {
                let path = String(cString: pathBuf).lowercased()
                if path.contains("t3 code") || path.contains("t3code") { return "T3 Code" }
                if path.contains("claude") { return "Claude Code" }
                if path.contains("codex") { return "Codex" }
                if path.contains("antigravity") || path.contains("language_server") { return "Antigravity" }
                if path.contains("opencode") { return "OpenCode" }
                if (path as NSString).lastPathComponent == "omp" { return "OMP" }
            }
            var bsd = proc_bsdinfo()
            let size = Int32(MemoryLayout<proc_bsdinfo>.stride)
            guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsd, size) == size else { break }
            pid = pid_t(bsd.pbi_ppid)
        }
        return "Agent"
    }

    private static func loadRequests() -> [CLIKeyRequest] {
        guard let data = try? Data(contentsOf: requestsURL),
              let decoded = try? JSONDecoder().decode([CLIKeyRequest].self, from: data) else {
            return []
        }
        return decoded
    }

    private static func saveRequests(_ list: [CLIKeyRequest]) {
        try? FileManager.default.createDirectory(at: supportDir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(list) {
            try? data.write(to: requestsURL, options: .atomic)
        }
    }

    private static func loadSessions() -> [String: CLISessionDirOverride] {
        guard let data = try? Data(contentsOf: sessionsURL),
              let decoded = try? JSONDecoder().decode([String: CLISessionDirOverride].self, from: data) else {
            return [:]
        }
        return decoded
    }

    private static func saveSessions(_ map: [String: CLISessionDirOverride]) {
        try? FileManager.default.createDirectory(at: supportDir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(map) {
            try? data.write(to: sessionsURL, options: .atomic)
        }
    }
}
