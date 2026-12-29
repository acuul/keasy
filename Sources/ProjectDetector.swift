import AppKit
import ApplicationServices
import CoreGraphics
import Darwin
import Foundation
import SQLite3

final class ProjectDetector {
    private static let terminalBundleIDs: Set<String> = [
        "com.apple.Terminal",
        "com.googlecode.iterm2",
        "com.mitchellh.ghostty",
        "net.kovidgoyal.kitty",
        "com.github.wez.wezterm",
        "org.alacritty",
        "dev.warp.Warp-Stable",
        "co.zeit.hyper"
    ]

    private let home = FileManager.default.homeDirectoryForCurrentUser.path
    private let fm = FileManager.default
    private let sessionStore = SessionDirStore()
    private var iconCache: [AppKind: NSImage] = [:]

    func appIcon(for kind: AppKind, size: NSSize = NSSize(width: 18, height: 18)) -> NSImage {
        if let cached = iconCache[kind] {
            let copy = cached.copy() as! NSImage
            copy.size = size
            return copy
        }

        var resolved: NSImage?
        // For OMP, prefer whichever supported terminal app is currently running.
        if kind == .omp {
            if let runningTerm = NSWorkspace.shared.runningApplications.first(where: {
                guard let id = $0.bundleIdentifier else { return false }
                return Self.terminalBundleIDs.contains(id)
            }), let url = runningTerm.bundleURL {
                resolved = NSWorkspace.shared.icon(forFile: url.path)
            }
        }

        if resolved == nil {
            for bundleID in kind.candidateBundleIDs {
                if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
                    resolved = NSWorkspace.shared.icon(forFile: url.path)
                    break
                }
            }
        }
        if resolved == nil {
            for path in kind.candidateAppPaths where fm.fileExists(atPath: path) {
                resolved = NSWorkspace.shared.icon(forFile: path)
                break
            }
        }
        let finalIcon = resolved ?? NSImage(systemSymbolName: kind.symbolName, accessibilityDescription: kind.rawValue) ?? NSImage()
        iconCache[kind] = finalIcon
        let copy = finalIcon.copy() as! NSImage
        copy.size = size
        return copy
    }

    // MARK: - Classification

    func appKind(for app: NSRunningApplication) -> AppKind? {
        guard app.activationPolicy == .regular else { return nil }
        let bundleID = app.bundleIdentifier ?? ""
        let name = app.localizedName ?? ""

        if bundleID == "com.t3tools.t3code" || (name.localizedCaseInsensitiveContains("T3 Code") && !name.localizedCaseInsensitiveContains("Helper")) {
            return .t3Code
        }
        if bundleID == "com.anthropic.claudefordesktop" || name == "Claude" {
            return .claudeCode
        }
        if bundleID == "com.openai.codex" || name == "Codex" {
            return .codex
        }
        if bundleID == "com.google.antigravity" || name == "Antigravity" {
            return .antigravity
        }
        if bundleID == "ai.opencode.desktop" || name.localizedCaseInsensitiveContains("OpenCode") {
            return .opencode
        }
        if Self.terminalBundleIDs.contains(bundleID) {
            return .omp
        }
        return nil
    }

    func isSupportedApp(_ app: NSRunningApplication) -> Bool {
        appKind(for: app) != nil
    }

    // MARK: - Primary Detection Entry Point

    func detectProject(for app: NSRunningApplication?) -> DetectedProject? {
        guard let app = app, let kind = appKind(for: app) else {
            return detectFallbackProject()
        }

        let pid = app.processIdentifier
        let windowTitle = focusedWindowTitle(for: pid, appName: app.localizedName)

        let detected: DetectedProject?
        switch kind {
        case .t3Code:
            detected = detectT3Code(windowTitle: windowTitle)
        case .claudeCode:
            detected = detectClaudeCode(windowTitle: windowTitle)
        case .codex:
            detected = detectCodex(windowTitle: windowTitle)
        case .antigravity:
            detected = detectAntigravity(windowTitle: windowTitle)
        case .opencode:
            detected = detectOpenCode(windowTitle: windowTitle)
        case .omp:
            detected = detectOMP(windowTitle: windowTitle, terminalPID: pid)
        case .manual:
            detected = nil
        }

        if let detected = detected {
            // If the app is in a "no project" / scratch / home directory and the agent registered a real dir via `keasy dir`, prefer it.
            if isNoProjectPath(detected.path), let override = sessionStore.overridePath(for: kind) {
                return makeProject(path: override, source: kind, detail: detected.detail)
            }
            return detected
        }

        // If no project was detected at all, check if the agent called `keasy dir`.
        if let override = sessionStore.overridePath(for: kind) {
            return makeProject(path: override, source: kind, detail: windowTitle)
        }

        // Generic AX document fallback (for any app exposing file:// document URL; skip home dir)
        if let docPath = focusedDocumentDirectory(for: pid), docPath != home {
            return makeProject(path: docPath, source: kind, detail: windowTitle)
        }

        return nil
    }

    private func isNoProjectPath(_ path: String) -> Bool {
        let lower = path.lowercased()
        return path == home
            || lower.contains("/.t3/scratch")
            || lower.contains("/claude/scratch-workspaces")
            || lower.contains("/documents/default project")
            || lower.hasPrefix("/tmp")
            || lower.hasPrefix("/private/tmp")
    }

    func detectFallbackProject() -> DetectedProject? {
        // Check running OMP first, then most recent project from known apps.
        if let omp = detectOMP(windowTitle: nil, terminalPID: nil) {
            return omp
        }
        return recentProjects().first
    }

    // MARK: - Currently Open Supported Apps

    struct OpenAppEntry {
        let kind: AppKind
        let displayName: String
        let project: DetectedProject?
    }

    func openApps() -> [OpenAppEntry] {
        var entries: [OpenAppEntry] = []
        var seenDesktopKinds = Set<AppKind>()

        for app in NSWorkspace.shared.runningApplications {
            guard app.activationPolicy == .regular,
                  let kind = appKind(for: app) else { continue }

            if kind == .omp {
                // Skip generic terminals here; we list live `omp` TUI sessions below instead.
                continue
            }

            if seenDesktopKinds.contains(kind) { continue }
            seenDesktopKinds.insert(kind)

            let project = detectProject(for: app)
            entries.append(OpenAppEntry(
                kind: kind,
                displayName: kind.rawValue,
                project: project
            ))
        }

        // Only include OMP when an `omp` process is actually running.
        let ompProcs = listOMPProcesses()
        for proc in ompProcs {
            let folder = URL(fileURLWithPath: proc.cwd).lastPathComponent
            let proj = makeProject(path: proc.cwd, name: folder, source: .omp, detail: "TUI session")
            entries.append(OpenAppEntry(
                kind: .omp,
                displayName: "OMP",
                project: proj
            ))
        }

        // Sort stably in a predictable order: T3, Claude, Codex, Antigravity, OpenCode, OMP.
        let order: [AppKind] = [.t3Code, .claudeCode, .codex, .antigravity, .opencode, .omp]
        return entries.sorted { a, b in
            let ia = order.firstIndex(of: a.kind) ?? 99
            let ib = order.firstIndex(of: b.kind) ?? 99
            if ia != ib { return ia < ib }
            return (a.project?.name ?? "") < (b.project?.name ?? "")
        }
    }

    // MARK: - Recent Projects Across All Supported Apps

    func recentProjects(limit: Int = 18) -> [DetectedProject] {
        var results: [DetectedProject] = []
        var seenPaths = Set<String>()

        func add(_ project: DetectedProject?) {
            guard let p = project else { return }
            let normalized = URL(fileURLWithPath: p.path).standardizedFileURL.path
            let dedupeKey = normalized.lowercased()
            guard isValidDir(normalized), !seenPaths.contains(dedupeKey) else { return }
            seenPaths.insert(dedupeKey)
            results.append(p)
        }

        // Live OMP processes first
        for p in listOMPProjects() {
            add(p)
        }
        // T3 Code projects (ordered by most recent thread)
        for p in listT3Projects() {
            add(p)
        }
        // Codex local projects + recent threads
        for p in listCodexProjects() {
            add(p)
        }
        // Claude Code recent sessions (excluding generic scratch dirs unless they have .env)
        for p in listClaudeProjects() {
            add(p)
        }
        // Antigravity recent workspace projects
        for p in listAntigravityProjects() {
            add(p)
        }
        // OpenCode recent projects
        for p in listOpenCodeProjects() {
            add(p)
        }

        return Array(results.prefix(limit))
    }

    // MARK: - Window Title & AX Helpers

    private func focusedWindowTitle(for pid: pid_t, appName: String?) -> String? {
        // 1. Accessibility API (fast, exact focused window/tab)
        if AXIsProcessTrusted() {
            let appEl = AXUIElementCreateApplication(pid)
            var windowObj: CFTypeRef?
            if AXUIElementCopyAttributeValue(appEl, kAXFocusedWindowAttribute as CFString, &windowObj) == .success,
               let win = windowObj {
                let winEl = win as! AXUIElement
                var titleObj: CFTypeRef?
                if AXUIElementCopyAttributeValue(winEl, kAXTitleAttribute as CFString, &titleObj) == .success,
                   let title = titleObj as? String, !title.trimmingCharacters(in: .whitespaces).isEmpty {
                    return title.trimmingCharacters(in: .whitespaces)
                }
            }
            // Fallback to main window if focused window isn't exposed
            var mainWinObj: CFTypeRef?
            if AXUIElementCopyAttributeValue(appEl, kAXMainWindowAttribute as CFString, &mainWinObj) == .success,
               let win = mainWinObj {
                let winEl = win as! AXUIElement
                var titleObj: CFTypeRef?
                if AXUIElementCopyAttributeValue(winEl, kAXTitleAttribute as CFString, &titleObj) == .success,
                   let title = titleObj as? String, !title.trimmingCharacters(in: .whitespaces).isEmpty {
                    return title.trimmingCharacters(in: .whitespaces)
                }
            }
        }

        // 2. CGWindowListCopyWindowInfo fallback (works even without AX focusedWindow)
        if let windowList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] {
            for w in windowList {
                guard let layer = w[kCGWindowLayer as String] as? Int, layer == 0 else { continue }
                let ownerPID = (w[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value ?? -1
                let ownerName = w[kCGWindowOwnerName as String] as? String
                if ownerPID == pid || (appName != nil && ownerName == appName) {
                    if let name = w[kCGWindowName as String] as? String, !name.trimmingCharacters(in: .whitespaces).isEmpty {
                        return name.trimmingCharacters(in: .whitespaces)
                    }
                }
            }
        }
        return nil
    }

    private func focusedDocumentDirectory(for pid: pid_t) -> String? {
        guard AXIsProcessTrusted() else { return nil }
        let appEl = AXUIElementCreateApplication(pid)
        var winObj: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appEl, kAXFocusedWindowAttribute as CFString, &winObj) == .success,
              let win = winObj else { return nil }
        var docObj: CFTypeRef?
        guard AXUIElementCopyAttributeValue(win as! AXUIElement, kAXDocumentAttribute as CFString, &docObj) == .success,
              let docStr = docObj as? String,
              let url = URL(string: docStr), url.isFileURL else { return nil }
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return nil }
        return isDir.boolValue ? url.path : url.deletingLastPathComponent().path
    }

    // MARK: - 1. T3 Code

    private struct T3Project {
        let id: String
        let title: String
        let workspaceRoot: String
        let updatedAt: String
    }

    private struct T3Thread {
        let projectId: String
        let projectTitle: String
        let workspaceRoot: String
        let threadTitle: String
        let worktreePath: String?
        let updatedAt: String
    }

    private func t3DBPath() -> String {
        "\(home)/.t3/userdata/statev2.sqlite"
    }

    private func loadT3Data() -> ([T3Project], [T3Thread]) {
        guard let db = openReadOnlySQLite(t3DBPath()) else { return ([], []) }
        defer { sqlite3_close(db) }

        var projects: [T3Project] = []
        var projMap: [String: T3Project] = [:]

        query(db, """
            SELECT project_id, title, workspace_root, updated_at
            FROM projection_projects
            WHERE deleted_at IS NULL AND archived_at IS NULL
            ORDER BY updated_at DESC;
        """) { stmt in
            let p = T3Project(
                id: colString(stmt, 0),
                title: colString(stmt, 1),
                workspaceRoot: colString(stmt, 2),
                updatedAt: colString(stmt, 3)
            )
            projects.append(p)
            projMap[p.id] = p
        }

        var threads: [T3Thread] = []
        // v2 table (primary in T3 Code v2)
        query(db, """
            SELECT project_id, title, json_extract(payload_json, '$.worktreePath'), updated_at
            FROM orchestration_v2_projection_threads
            WHERE deleted_at IS NULL AND archived_at IS NULL
            ORDER BY updated_at DESC
            LIMIT 200;
        """) { stmt in
            let pid = colString(stmt, 0)
            guard let proj = projMap[pid] else { return }
            let wt = colOptionalString(stmt, 2)
            threads.append(T3Thread(
                projectId: pid,
                projectTitle: proj.title,
                workspaceRoot: proj.workspaceRoot,
                threadTitle: colString(stmt, 1),
                worktreePath: (wt?.isEmpty == false) ? wt : nil,
                updatedAt: colString(stmt, 3)
            ))
        }

        // Legacy projection_threads fallback
        if threads.isEmpty {
            query(db, """
                SELECT project_id, title, worktree_path, updated_at
                FROM projection_threads
                WHERE deleted_at IS NULL AND archived_at IS NULL
                ORDER BY updated_at DESC
                LIMIT 200;
            """) { stmt in
                let pid = colString(stmt, 0)
                guard let proj = projMap[pid] else { return }
                let wt = colOptionalString(stmt, 2)
                threads.append(T3Thread(
                    projectId: pid,
                    projectTitle: proj.title,
                    workspaceRoot: proj.workspaceRoot,
                    threadTitle: colString(stmt, 1),
                    worktreePath: (wt?.isEmpty == false) ? wt : nil,
                    updatedAt: colString(stmt, 3)
                ))
            }
        }

        return (projects, threads)
    }

    private func detectT3Code(windowTitle: String?) -> DetectedProject? {
        let (projects, threads) = loadT3Data()
        guard !projects.isEmpty || !threads.isEmpty else { return nil }

        if let title = windowTitle?.trimmingCharacters(in: .whitespaces), !title.isEmpty {
            // T3 Code title format: "<projectTitle> / <threadTitle>"
            let parts = title.components(separatedBy: " / ")
            if parts.count >= 2 {
                let projPart = parts[0].trimmingCharacters(in: .whitespaces)
                let threadPart = parts.dropFirst().joined(separator: " / ").trimmingCharacters(in: .whitespaces)

                // 1. Exact project + exact thread
                if let match = threads.first(where: {
                    matchesTitle($0.projectTitle, projPart) && matchesTitle($0.threadTitle, threadPart)
                }) {
                    return projectFromT3Thread(match)
                }

                // 2. Exact thread match (handles project rename)
                if let match = threads.first(where: { matchesTitle($0.threadTitle, threadPart) }) {
                    return projectFromT3Thread(match)
                }

                // 3. Exact project match
                if let proj = projects.first(where: { matchesTitle($0.title, projPart) }),
                   isValidDir(proj.workspaceRoot) {
                    return makeProject(
                        path: proj.workspaceRoot,
                        name: proj.title,
                        source: .t3Code,
                        detail: threadPart
                    )
                }
            } else {
                // Single title (either project or thread name)
                if let proj = projects.first(where: { matchesTitle($0.title, title) }),
                   isValidDir(proj.workspaceRoot) {
                    return makeProject(path: proj.workspaceRoot, name: proj.title, source: .t3Code, detail: nil)
                }
                if let match = threads.first(where: { matchesTitle($0.threadTitle, title) }) {
                    return projectFromT3Thread(match)
                }
                if let proj = projects.first(where: { title.localizedCaseInsensitiveContains($0.title) && $0.title != "No project" }),
                   isValidDir(proj.workspaceRoot) {
                    return makeProject(path: proj.workspaceRoot, name: proj.title, source: .t3Code, detail: title)
                }
            }
        }

        // Fallback: most recently updated non-scratch thread, else most recent thread
        if let best = threads.first(where: { $0.projectTitle != "No project" && isValidDir($0.workspaceRoot) }) ?? threads.first {
            return projectFromT3Thread(best)
        }
        if let proj = projects.first(where: { $0.title != "No project" && isValidDir($0.workspaceRoot) }) ?? projects.first,
           isValidDir(proj.workspaceRoot) {
            return makeProject(path: proj.workspaceRoot, name: proj.title, source: .t3Code, detail: nil)
        }
        return nil
    }

    private func projectFromT3Thread(_ thread: T3Thread) -> DetectedProject? {
        let rootValid = isValidDir(thread.workspaceRoot)
        let wt = thread.worktreePath
        let wtValid = wt != nil && isValidDir(wt!)

        if wtValid, let worktreePath = wt, worktreePath != thread.workspaceRoot {
            let wtHasEnv = hasAnyEnvFile(worktreePath)
            let rootHasEnv = rootValid && hasAnyEnvFile(thread.workspaceRoot)
            // Smart default: if worktree lacks .env* and main repo has .env*, open main repo with worktree alternate.
            if !wtHasEnv && rootHasEnv {
                return makeProject(
                    path: thread.workspaceRoot,
                    name: thread.projectTitle,
                    source: .t3Code,
                    detail: thread.threadTitle,
                    alternateRoot: worktreePath,
                    alternateLabel: "Worktree"
                )
            }
            return makeProject(
                path: worktreePath,
                name: thread.projectTitle == "No project" ? URL(fileURLWithPath: worktreePath).lastPathComponent : thread.projectTitle,
                source: .t3Code,
                detail: thread.threadTitle,
                alternateRoot: rootValid ? thread.workspaceRoot : nil,
                alternateLabel: rootValid ? "Main repo" : nil
            )
        }

        if rootValid {
            return makeProject(
                path: thread.workspaceRoot,
                name: thread.projectTitle,
                source: .t3Code,
                detail: thread.threadTitle
            )
        }
        return nil
    }

    private func listT3Projects() -> [DetectedProject] {
        let (projects, _) = loadT3Data()
        return projects.compactMap { p in
            guard p.title != "No project", isValidDir(p.workspaceRoot) else { return nil }
            return makeProject(path: p.workspaceRoot, name: p.title, source: .t3Code, detail: nil)
        }
    }

    // MARK: - 2. Claude Code (Desktop)

    private struct ClaudeSession {
        let title: String
        let cwd: String
        let lastFocusedAt: Double
    }

    private func loadClaudeSessions() -> [ClaudeSession] {
        let base = "\(home)/Library/Application Support/Claude/claude-code-sessions"
        guard let enumerator = fm.enumerator(atPath: base) else { return [] }
        var sessions: [ClaudeSession] = []

        while let rel = enumerator.nextObject() as? String {
            let fileName = (rel as NSString).lastPathComponent
            guard fileName.hasPrefix("local_"), fileName.hasSuffix(".json") else { continue }
            let fullPath = (base as NSString).appendingPathComponent(rel)
            guard let data = fm.contents(atPath: fullPath),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }

            let title = (obj["title"] as? String) ?? ""
            let cwd = (obj["cwd"] as? String) ?? (obj["originCwd"] as? String) ?? ""
            let lastFocused = (obj["lastFocusedAt"] as? NSNumber)?.doubleValue
                ?? (obj["lastActivityAt"] as? NSNumber)?.doubleValue
                ?? 0

            guard !cwd.isEmpty else { continue }
            sessions.append(ClaudeSession(title: title, cwd: cwd, lastFocusedAt: lastFocused))
        }

        return sessions.sorted { $0.lastFocusedAt > $1.lastFocusedAt }
    }

    private func detectClaudeCode(windowTitle: String?) -> DetectedProject? {
        let sessions = loadClaudeSessions()
        guard !sessions.isEmpty else { return nil }

        let cleaned = cleanClaudeWindowTitle(windowTitle)
        if let cleaned = cleaned, !cleaned.isEmpty {
            if let match = sessions.first(where: { matchesTitle($0.title, cleaned) && isValidDir($0.cwd) }) {
                return projectFromClaudeSession(match)
            }
            if let match = sessions.first(where: {
                !($0.title.isEmpty) && (cleaned.localizedCaseInsensitiveContains($0.title) || $0.title.localizedCaseInsensitiveContains(cleaned)) && isValidDir($0.cwd)
            }) {
                return projectFromClaudeSession(match)
            }
        }

        // Prefer most recently focused non-scratch project, else most recently focused valid session
        if let best = sessions.first(where: { !$0.cwd.contains("/scratch-workspaces/") && isValidDir($0.cwd) })
            ?? sessions.first(where: { isValidDir($0.cwd) }) {
            return projectFromClaudeSession(best)
        }
        return nil
    }

    private func projectFromClaudeSession(_ session: ClaudeSession) -> DetectedProject {
        let isScratch = session.cwd.contains("/scratch-workspaces/")
        let displayName = isScratch && !session.title.isEmpty
            ? session.title
            : URL(fileURLWithPath: session.cwd).lastPathComponent
        return makeProject(
            path: session.cwd,
            name: displayName,
            source: .claudeCode,
            detail: session.title.isEmpty ? nil : session.title
        )
    }

    private func listClaudeProjects() -> [DetectedProject] {
        loadClaudeSessions().compactMap { s in
            guard isValidDir(s.cwd), !s.cwd.contains("/scratch-workspaces/") else { return nil }
            return projectFromClaudeSession(s)
        }
    }

    private func cleanClaudeWindowTitle(_ title: String?) -> String? {
        guard var t = title?.trimmingCharacters(in: .whitespaces), !t.isEmpty else { return nil }
        for suffix in [" — Claude", " - Claude", " | Claude"] {
            if t.hasSuffix(suffix) {
                t = String(t.dropLast(suffix.count)).trimmingCharacters(in: .whitespaces)
            }
        }
        return t == "Claude" ? nil : t
    }

    // MARK: - 3. Codex (ChatGPT.app / Codex.app)

    private struct CodexLocalProject {
        let id: String
        let name: String
        let rootPaths: [String]
    }

    private struct CodexThread {
        let title: String
        let name: String
        let cwd: String
        let projectId: String?
        let updatedAt: Int64
    }

    private func loadCodexLocalProjects() -> ([CodexLocalProject], String?) {
        let dbPath = "\(home)/.codex/.codex-global-state.sqlite"
        guard let db = openReadOnlySQLite(dbPath) else { return ([], nil) }
        defer { sqlite3_close(db) }

        var projects: [CodexLocalProject] = []
        var lastRoute: String?

        query(db, "SELECT key, value FROM settings WHERE key IN ('local-projects', 'desktop-last-route-v1');") { stmt in
            let key = colString(stmt, 0)
            let val = colString(stmt, 1)
            if key == "desktop-last-route-v1" {
                lastRoute = val.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            } else if key == "local-projects",
                      let data = val.data(using: .utf8),
                      let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                for (id, raw) in dict {
                    guard let obj = raw as? [String: Any] else { continue }
                    let name = (obj["name"] as? String) ?? ""
                    let roots = (obj["rootPaths"] as? [String]) ?? []
                    if !roots.isEmpty {
                        projects.append(CodexLocalProject(id: id, name: name, rootPaths: roots))
                    }
                }
            }
        }

        return (projects, lastRoute)
    }

    private func loadCodexThreads() -> [CodexThread] {
        let dbPath = "\(home)/.codex/state_5.sqlite"
        guard let db = openReadOnlySQLite(dbPath) else { return [] }
        defer { sqlite3_close(db) }

        var threads: [CodexThread] = []
        query(db, """
            SELECT title, COALESCE(name, ''), cwd, project_id, updated_at
            FROM threads
            WHERE archived = 0
            ORDER BY updated_at DESC
            LIMIT 100;
        """) { stmt in
            threads.append(CodexThread(
                title: colString(stmt, 0),
                name: colString(stmt, 1),
                cwd: colString(stmt, 2),
                projectId: colOptionalString(stmt, 3),
                updatedAt: sqlite3_column_int64(stmt, 4)
            ))
        }
        return threads
    }

    private func detectCodex(windowTitle: String?) -> DetectedProject? {
        let (localProjects, lastRoute) = loadCodexLocalProjects()
        let threads = loadCodexThreads()
        let cleaned = windowTitle?.trimmingCharacters(in: .whitespaces)
        let titleIsGeneric = cleaned == nil || cleaned == "ChatGPT" || cleaned == "Codex"

        // 1. Match focused window title to Codex thread name or title
        if let t = cleaned, !titleIsGeneric {
            if let match = threads.first(where: {
                (matchesTitle($0.name, t) || matchesTitle($0.title, t)) && isValidDir($0.cwd)
            }) {
                return projectFromCodexThread(match, localProjects: localProjects)
            }
            // Match window title to local project name
            if let proj = localProjects.first(where: { matchesTitle($0.name, t) || t.localizedCaseInsensitiveContains($0.name) }),
               let root = proj.rootPaths.first(where: { isValidDir($0) }) {
                return makeProject(path: root, name: proj.name, source: .codex, detail: t)
            }
        }

        // 2. Check desktop-last-route-v1 (e.g. "/g/g-p-...-viminate/c/...")
        if let route = lastRoute, !route.isEmpty {
            for proj in localProjects {
                let slug = proj.name.lowercased().replacingOccurrences(of: " ", with: "-")
                if !slug.isEmpty && route.lowercased().contains("-\(slug)"),
                   let root = proj.rootPaths.first(where: { isValidDir($0) }) {
                    return makeProject(path: root, name: proj.name, source: .codex, detail: titleIsGeneric ? nil : cleaned)
                }
            }
        }

        // 3. Most recently updated thread cwd
        if let latest = threads.first(where: { isValidDir($0.cwd) }) {
            return projectFromCodexThread(latest, localProjects: localProjects)
        }

        // 4. First local project
        if let proj = localProjects.first,
           let root = proj.rootPaths.first(where: { isValidDir($0) }) {
            return makeProject(path: root, name: proj.name, source: .codex, detail: nil)
        }

        return nil
    }

    private func projectFromCodexThread(_ thread: CodexThread, localProjects: [CodexLocalProject]) -> DetectedProject {
        let isWorktree = thread.cwd.contains("/.codex/worktrees/")
        var matchedRoot: String?
        var displayName = URL(fileURLWithPath: thread.cwd).lastPathComponent

        if let pid = thread.projectId, let proj = localProjects.first(where: { $0.id == pid }) {
            matchedRoot = proj.rootPaths.first(where: { isValidDir($0) })
            if !proj.name.isEmpty { displayName = proj.name }
        } else if isWorktree {
            let folderName = URL(fileURLWithPath: thread.cwd).lastPathComponent
            if let proj = localProjects.first(where: { $0.name.lowercased() == folderName.lowercased() }) {
                matchedRoot = proj.rootPaths.first(where: { isValidDir($0) })
                if !proj.name.isEmpty { displayName = proj.name }
            }
        }

        let detail = thread.name.isEmpty ? (thread.title.isEmpty ? nil : String(thread.title.prefix(60))) : thread.name

        if isWorktree, let root = matchedRoot, root != thread.cwd {
            if !hasAnyEnvFile(thread.cwd) && hasAnyEnvFile(root) {
                return makeProject(
                    path: root,
                    name: displayName,
                    source: .codex,
                    detail: detail,
                    alternateRoot: thread.cwd,
                    alternateLabel: "Worktree"
                )
            }
            return makeProject(
                path: thread.cwd,
                name: displayName,
                source: .codex,
                detail: detail,
                alternateRoot: root,
                alternateLabel: "Main repo"
            )
        }

        return makeProject(path: thread.cwd, name: displayName, source: .codex, detail: detail)
    }

    private func listCodexProjects() -> [DetectedProject] {
        let (localProjects, _) = loadCodexLocalProjects()
        return localProjects.compactMap { p in
            guard let root = p.rootPaths.first(where: { isValidDir($0) }) else { return nil }
            return makeProject(path: root, name: p.name.isEmpty ? URL(fileURLWithPath: root).lastPathComponent : p.name, source: .codex, detail: nil)
        }
    }

    // MARK: - 4. Antigravity

    private struct AntigravitySummary {
        let title: String
        let workspacePaths: [String]
        let lastModified: String
    }

    private func loadAntigravitySummaries() -> [AntigravitySummary] {
        let dbPath = "\(home)/.gemini/antigravity/conversation_summaries.db"
        guard let db = openReadOnlySQLite(dbPath) else { return [] }
        defer { sqlite3_close(db) }

        var rows: [AntigravitySummary] = []
        query(db, """
            SELECT title, workspace_uris, last_modified_time
            FROM conversation_summaries
            WHERE workspace_uris != '' AND workspace_uris != '[]'
            ORDER BY last_modified_time DESC
            LIMIT 100;
        """) { stmt in
            let title = colString(stmt, 0)
            let urisRaw = colString(stmt, 1)
            let lastMod = colString(stmt, 2)
            let paths = parseFileURIs(urisRaw)
            if !paths.isEmpty {
                rows.append(AntigravitySummary(title: title, workspacePaths: paths, lastModified: lastMod))
            }
        }
        return rows
    }

    private func detectAntigravity(windowTitle: String?) -> DetectedProject? {
        let summaries = loadAntigravitySummaries()
        guard !summaries.isEmpty else { return nil }

        if let title = windowTitle?.trimmingCharacters(in: .whitespaces), !title.isEmpty, title != "Antigravity" {
            if let match = summaries.first(where: {
                matchesTitle($0.title, title) && $0.workspacePaths.contains(where: { isValidDir($0) })
            }), let path = match.workspacePaths.first(where: { isValidDir($0) }) {
                return makeProject(path: path, name: URL(fileURLWithPath: path).lastPathComponent, source: .antigravity, detail: match.title)
            }
            // Match workspace folder name directly if window title mentions it
            if let match = summaries.first(where: {
                $0.workspacePaths.contains { path in
                    let name = URL(fileURLWithPath: path).lastPathComponent
                    return isValidDir(path) && !name.isEmpty && title.localizedCaseInsensitiveContains(name)
                }
            }), let path = match.workspacePaths.first(where: { isValidDir($0) }) {
                return makeProject(path: path, name: URL(fileURLWithPath: path).lastPathComponent, source: .antigravity, detail: title)
            }
        }

        // Fallback: most recently modified workspace (skip /tmp scratchpads if a real dir exists)
        if let best = summaries.first(where: { $0.workspacePaths.contains { isValidDir($0) && !$0.contains("/private/tmp/") } })
            ?? summaries.first(where: { $0.workspacePaths.contains { isValidDir($0) } }),
           let path = best.workspacePaths.first(where: { isValidDir($0) }) {
            return makeProject(path: path, name: URL(fileURLWithPath: path).lastPathComponent, source: .antigravity, detail: best.title.isEmpty ? nil : best.title)
        }
        return nil
    }

    private func listAntigravityProjects() -> [DetectedProject] {
        loadAntigravitySummaries().compactMap { s in
            guard let path = s.workspacePaths.first(where: { isValidDir($0) && !$0.contains("/private/tmp/") }) else { return nil }
            return makeProject(path: path, name: URL(fileURLWithPath: path).lastPathComponent, source: .antigravity, detail: nil)
        }
    }

    // MARK: - 5. OpenCode (Desktop)

    private struct OpenCodeSession {
        let title: String
        let directory: String
        let lastActive: Int64
    }

    private func loadOpenCodeSessions() -> [OpenCodeSession] {
        let dbPath = "\(home)/.local/share/opencode/opencode.db"
        guard let db = openReadOnlySQLite(dbPath) else { return [] }
        defer { sqlite3_close(db) }

        var sessions: [OpenCodeSession] = []
        query(db, """
            SELECT COALESCE(title, ''), directory, COALESCE(time_viewed, time_updated)
            FROM session_v2
            WHERE time_archived IS NULL
            ORDER BY COALESCE(time_viewed, time_updated) DESC
            LIMIT 80;
        """) { stmt in
            sessions.append(OpenCodeSession(
                title: colString(stmt, 0),
                directory: colString(stmt, 1),
                lastActive: sqlite3_column_int64(stmt, 2)
            ))
        }
        if sessions.isEmpty {
            query(db, """
                SELECT COALESCE(name, ''), worktree, time_active
                FROM project
                WHERE time_archived IS NULL
                ORDER BY time_active DESC
                LIMIT 50;
            """) { stmt in
                sessions.append(OpenCodeSession(
                    title: colString(stmt, 0),
                    directory: colString(stmt, 1),
                    lastActive: sqlite3_column_int64(stmt, 2)
                ))
            }
        }
        return sessions
    }

    private func detectOpenCode(windowTitle: String?) -> DetectedProject? {
        let sessions = loadOpenCodeSessions()
        guard !sessions.isEmpty else { return nil }

        if let title = windowTitle?.trimmingCharacters(in: .whitespaces), !title.isEmpty, title != "OpenCode" {
            if let match = sessions.first(where: { matchesTitle($0.title, title) && isValidDir($0.directory) }) {
                return makeProject(path: match.directory, name: URL(fileURLWithPath: match.directory).lastPathComponent, source: .opencode, detail: match.title)
            }
            if let match = sessions.first(where: {
                let dirName = URL(fileURLWithPath: $0.directory).lastPathComponent
                return isValidDir($0.directory) && !dirName.isEmpty && title.localizedCaseInsensitiveContains(dirName)
            }) {
                return makeProject(path: match.directory, name: URL(fileURLWithPath: match.directory).lastPathComponent, source: .opencode, detail: title)
            }
        }

        if let best = sessions.first(where: { isValidDir($0.directory) }) {
            return makeProject(path: best.directory, name: URL(fileURLWithPath: best.directory).lastPathComponent, source: .opencode, detail: best.title.isEmpty ? nil : best.title)
        }
        return nil
    }

    private func listOpenCodeProjects() -> [DetectedProject] {
        loadOpenCodeSessions().compactMap { s in
            guard isValidDir(s.directory) else { return nil }
            return makeProject(path: s.directory, name: URL(fileURLWithPath: s.directory).lastPathComponent, source: .opencode, detail: nil)
        }
    }

    // MARK: - 6. OMP (TUI via Native libproc)

    private struct OMPProcess {
        let pid: pid_t
        let cwd: String
        let startSeconds: Int64
    }

    private func listOMPProcesses() -> [OMPProcess] {
        let expectedBytes = proc_listallpids(nil, 0)
        guard expectedBytes > 0 else { return [] }
        let count = Int(expectedBytes) + 64
        var pids = [pid_t](repeating: 0, count: count)
        let actualBytes = proc_listallpids(&pids, Int32(count * MemoryLayout<pid_t>.stride))
        guard actualBytes > 0 else { return [] }
        let actualCount = Int(actualBytes) / MemoryLayout<pid_t>.stride

        var results: [OMPProcess] = []
        var pathBuf = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)

        for i in 0..<actualCount {
            let pid = pids[i]
            guard pid > 0 else { continue }
            let len = proc_pidpath(pid, &pathBuf, UInt32(pathBuf.count))
            guard len > 0 else { continue }
            let exePath = String(cString: pathBuf)
            let exeName = (exePath as NSString).lastPathComponent
            guard exeName == "omp" else { continue }

            guard let cwd = processCWD(pid: pid), isValidDir(cwd) else { continue }

            var bsdInfo = proc_bsdinfo()
            let bsdSize = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsdInfo, Int32(MemoryLayout<proc_bsdinfo>.stride))
            let startSec: Int64 = bsdSize == Int32(MemoryLayout<proc_bsdinfo>.stride) ? Int64(bsdInfo.pbi_start_tvsec) : 0

            results.append(OMPProcess(pid: pid, cwd: cwd, startSeconds: startSec))
        }

        return results.sorted { $0.startSeconds > $1.startSeconds }
    }

    private func processCWD(pid: pid_t) -> String? {
        var vnodeInfo = proc_vnodepathinfo()
        let size = MemoryLayout<proc_vnodepathinfo>.stride
        let ret = proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &vnodeInfo, Int32(size))
        guard ret == Int32(size) else { return nil }
        return withUnsafePointer(to: &vnodeInfo.pvi_cdir.vip_path) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) { cstr in
                String(cString: cstr)
            }
        }
    }

    private func detectOMP(windowTitle: String?, terminalPID: pid_t?) -> DetectedProject? {
        let procs = listOMPProcesses()
        guard !procs.isEmpty else { return nil }

        // If terminal window title is present, match it against an OMP cwd basename (handles multiple tabs/windows!)
        if let title = windowTitle?.trimmingCharacters(in: .whitespaces), !title.isEmpty {
            if let match = procs.first(where: {
                let folder = URL(fileURLWithPath: $0.cwd).lastPathComponent
                return !folder.isEmpty && title.localizedCaseInsensitiveContains(folder)
            }) {
                return makeProject(
                    path: match.cwd,
                    name: URL(fileURLWithPath: match.cwd).lastPathComponent,
                    source: .omp,
                    detail: "PID \(match.pid)"
                )
            }
        }

        // Otherwise return most recently started OMP session
        let best = procs[0]
        return makeProject(
            path: best.cwd,
            name: URL(fileURLWithPath: best.cwd).lastPathComponent,
            source: .omp,
            detail: procs.count > 1 ? "\(procs.count) omp sessions" : "TUI session"
        )
    }

    private func listOMPProjects() -> [DetectedProject] {
        listOMPProcesses().map {
            makeProject(path: $0.cwd, name: URL(fileURLWithPath: $0.cwd).lastPathComponent, source: .omp, detail: "Running")
        }
    }

    // MARK: - SQLite Helpers (Zero-Subprocess Read-Only)

    private func openReadOnlySQLite(_ path: String) -> OpaquePointer? {
        guard fm.fileExists(atPath: path) else { return nil }
        var db: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX
        let status = sqlite3_open_v2(path, &db, flags, nil)
        guard status == SQLITE_OK, let db = db else {
            if let db = db { sqlite3_close(db) }
            return nil
        }
        sqlite3_busy_timeout(db, 150)
        return db
    }

    private func query(_ db: OpaquePointer, _ sql: String, row: (OpaquePointer) -> Void) {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt = stmt else { return }
        defer { sqlite3_finalize(stmt) }
        while sqlite3_step(stmt) == SQLITE_ROW {
            row(stmt)
        }
    }

    private func colString(_ stmt: OpaquePointer, _ index: Int32) -> String {
        guard let cstr = sqlite3_column_text(stmt, index) else { return "" }
        return String(cString: cstr)
    }

    private func colOptionalString(_ stmt: OpaquePointer, _ index: Int32) -> String? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL,
              let cstr = sqlite3_column_text(stmt, index) else { return nil }
        return String(cString: cstr)
    }

    // MARK: - Utilities

    private func matchesTitle(_ candidate: String, _ windowTitle: String) -> Bool {
        let a = candidate.trimmingCharacters(in: .whitespaces).lowercased()
        var b = windowTitle.trimmingCharacters(in: .whitespaces).lowercased()
        guard !a.isEmpty, !b.isEmpty else { return false }
        if a == b { return true }

        // Handle ellipsis truncation in window titles (e.g. "MacOS Menu Bar Env Manage...")
        for ellipsis in ["...", "…"] {
            if b.hasSuffix(ellipsis) {
                b = String(b.dropLast(ellipsis.count)).trimmingCharacters(in: .whitespaces)
                if !b.isEmpty && a.hasPrefix(b) { return true }
            }
        }
        return false
    }

    private func parseFileURIs(_ raw: String) -> [String] {
        guard let data = raw.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [String] else {
            return []
        }
        return arr.compactMap { str in
            guard let url = URL(string: str), url.isFileURL else { return nil }
            return url.path
        }
    }

    private func isValidDir(_ path: String) -> Bool {
        var isDir: ObjCBool = false
        return fm.fileExists(atPath: path, isDirectory: &isDir) && isDir.boolValue
    }

    private func hasAnyEnvFile(_ path: String) -> Bool {
        EnvFileKind.allCases.contains {
            fm.fileExists(atPath: (path as NSString).appendingPathComponent($0.filename))
        }
    }

    private func makeProject(
        path: String,
        name: String? = nil,
        source: AppKind,
        detail: String? = nil,
        alternateRoot: String? = nil,
        alternateLabel: String? = nil
    ) -> DetectedProject {
        let normalized = URL(fileURLWithPath: path).standardizedFileURL.path
        let finalName = (name?.isEmpty == false) ? name! : URL(fileURLWithPath: normalized).lastPathComponent
        return DetectedProject(
            path: normalized,
            name: finalName,
            source: source,
            detail: detail,
            alternateRoot: alternateRoot,
            alternateLabel: alternateLabel
        )
    }
}
