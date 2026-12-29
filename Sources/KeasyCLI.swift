import Darwin
import Foundation

// Ultra-minimal 1-token CLI for agents to flag empty keys in keasy.
// Usage:
//   keasy ask KEY ["Service -> Menu -> Settings"] [https://...] [--agent Name] [--file .env.local] [--project /path]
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

@main
enum KeasyCLI {
    static let requestUpdatedNotification = Notification.Name("local.keasy.requestUpdated")
    static let requestResolvedNotification = Notification.Name("local.keasy.requestResolved")

    static var requestsURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("keasy/requests.json")
    }

    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        guard let cmd = args.first else {
            fputs("usage: keasy ask KEY [\"A -> B\"] [url] | done KEY | check KEY | list\n", stderr)
            exit(2)
        }

        let rest = Array(args.dropFirst())
        switch cmd {
        case "ask":
            handleAsk(rest)
        case "done", "clear":
            handleDone(rest)
        case "check":
            handleCheck(rest)
        case "list":
            handleList()
        default:
            // Shorthand: `keasy KEY "A -> B" "https://..."` acts like `keasy ask ...`
            handleAsk(args)
        }
    }

    private static func parseArgs(_ args: [String]) -> ([String], [String: String]) {
        var positional: [String] = []
        var flags: [String: String] = [:]
        var i = 0
        while i < args.count {
            let a = args[i]
            if a.hasPrefix("--"), i + 1 < args.count {
                flags[String(a.dropFirst(2))] = args[i + 1]
                i += 2
            } else {
                positional.append(a)
                i += 1
            }
        }
        return (positional, flags)
    }

    private static func handleAsk(_ args: [String]) {
        let (pos, flags) = parseArgs(args)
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

    private static func handleDone(_ args: [String]) {
        let (pos, flags) = parseArgs(args)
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
        let (pos, flags) = parseArgs(args)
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

        // Walk parent process chain briefly using proc_pidinfo / proc_pidpath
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
        let dir = requestsURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(list) {
            try? data.write(to: requestsURL, options: .atomic)
        }
    }
}
