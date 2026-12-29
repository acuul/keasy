import Foundation

enum KeasyIPC {
    static let requestUpdatedNotification = Notification.Name("local.keasy.requestUpdated")
    static let requestResolvedNotification = Notification.Name("local.keasy.requestResolved")
    static let sessionUpdatedNotification = Notification.Name("local.keasy.sessionUpdated")
    static let mdUpdatedNotification = Notification.Name("local.keasy.mdUpdated")
    static let mdDoneNotification = Notification.Name("local.keasy.mdDone")
    static let requestsFileURL: URL = {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("keasy/requests.json")
    }()
    static let sessionsFileURL: URL = {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport.appendingPathComponent("keasy/sessions.json")
    }()
}

struct SessionDirOverride: Codable, Equatable {
    let agent: String
    let projectPath: String
    let updatedAt: TimeInterval
}

final class SessionDirStore {
    private let fm = FileManager.default
    private let storageURL: URL
    private(set) var overrides: [String: SessionDirOverride] = [:]

    init(storageURL: URL = KeasyIPC.sessionsFileURL) {
        self.storageURL = storageURL
        reload()
    }

    @discardableResult
    func reload() -> [String: SessionDirOverride] {
        guard fm.fileExists(atPath: storageURL.path),
              let data = try? Data(contentsOf: storageURL),
              let decoded = try? JSONDecoder().decode([String: SessionDirOverride].self, from: data) else {
            overrides = [:]
            return [:]
        }
        overrides = decoded
        return overrides
    }

    func overridePath(for kind: AppKind) -> String? {
        reload()
        guard let entry = overrides[kind.rawValue.lowercased()] else { return nil }
        // Ignore stale overrides older than 24h or deleted paths.
        guard Date().timeIntervalSince1970 - entry.updatedAt < 86_400 else { return nil }
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: entry.projectPath, isDirectory: &isDir), isDir.boolValue else { return nil }
        return entry.projectPath
    }
}

struct KeyRequest: Codable, Equatable, Identifiable {
    let id: String
    let key: String
    let agent: String
    let projectPath: String
    let fileName: String
    let instructions: String
    let url: String?
    let createdAt: TimeInterval

    var formattedInstructions: String {
        instructions
            .replacingOccurrences(of: "->", with: "→")
            .replacingOccurrences(of: "=>", with: "→")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var displayURL: String? {
        guard let raw = url?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        if let parsed = URL(string: raw), let host = parsed.host {
            let path = parsed.path == "/" ? "" : parsed.path
            let compact = host + path
            return compact.count > 44 ? String(compact.prefix(43)) + "…" : compact
        }
        return raw.count > 44 ? String(raw.prefix(43)) + "…" : raw
    }

    var targetURL: URL? {
        guard let raw = url?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        return URL(string: raw)
    }

    var fileURL: URL {
        URL(fileURLWithPath: projectPath).appendingPathComponent(fileName)
    }

    var fileKind: EnvFileKind {
        EnvFileKind(rawValue: fileName) ?? .envLocal
    }

    static func makeID(projectPath: String, fileName: String, key: String) -> String {
        "\(projectPath.lowercased())::\(fileName)::\(key)"
    }
}

final class KeyRequestStore {
    private let fm = FileManager.default
    private let storageURL: URL
    private(set) var requests: [KeyRequest] = []

    init(storageURL: URL = KeasyIPC.requestsFileURL) {
        self.storageURL = storageURL
        reload()
    }

    @discardableResult
    func reload() -> [KeyRequest] {
        guard fm.fileExists(atPath: storageURL.path),
              let data = try? Data(contentsOf: storageURL),
              let decoded = try? JSONDecoder().decode([KeyRequest].self, from: data) else {
            requests = []
            return []
        }
        requests = decoded
        return requests
    }

    func save() {
        let dir = storageURL.deletingLastPathComponent()
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(requests) {
            try? data.write(to: storageURL, options: .atomic)
        }
    }

    func pendingForProject(_ projectPath: String) -> [KeyRequest] {
        let norm = URL(fileURLWithPath: projectPath).standardizedFileURL.path.lowercased()
        return requests.filter {
            URL(fileURLWithPath: $0.projectPath).standardizedFileURL.path.lowercased() == norm
        }
    }

    func pendingForFile(projectPath: String, fileName: String) -> [KeyRequest] {
        let norm = URL(fileURLWithPath: projectPath).standardizedFileURL.path.lowercased()
        return requests.filter {
            URL(fileURLWithPath: $0.projectPath).standardizedFileURL.path.lowercased() == norm
            && $0.fileName == fileName
        }
    }

    func request(for projectPath: String, fileName: String, key: String) -> KeyRequest? {
        let norm = URL(fileURLWithPath: projectPath).standardizedFileURL.path.lowercased()
        return requests.first {
            URL(fileURLWithPath: $0.projectPath).standardizedFileURL.path.lowercased() == norm
            && $0.fileName == fileName
            && $0.key == key
        }
    }

    func hasAnyPending() -> Bool {
        !requests.isEmpty
    }

    func resolve(id: String) {
        let before = requests.count
        requests.removeAll { $0.id == id }
        if requests.count != before {
            save()
            DistributedNotificationCenter.default().post(
                name: KeasyIPC.requestResolvedNotification,
                object: id
            )
        }
    }

    /// Removes any pending requests in `doc` that now have a non-empty value.
    @discardableResult
    func resolveFilledEntries(in doc: EnvDocument) -> [String] {
        let projPath = doc.url.deletingLastPathComponent().standardizedFileURL.path.lowercased()
        let fileName = doc.kind.filename
        var resolvedIDs: [String] = []

        var nonEmptyKeys = Set<String>()
        for entry in doc.entries {
            let k = entry.key.trimmingCharacters(in: .whitespaces)
            let v = entry.value.trimmingCharacters(in: .whitespaces)
            if !k.isEmpty && !v.isEmpty {
                nonEmptyKeys.insert(k)
            }
        }

        let before = requests.count
        requests.removeAll { req in
            let sameFile = URL(fileURLWithPath: req.projectPath).standardizedFileURL.path.lowercased() == projPath
                && req.fileName == fileName
            if sameFile && nonEmptyKeys.contains(req.key) {
                resolvedIDs.append(req.id)
                return true
            }
            return false
        }

        if requests.count != before {
            save()
            for id in resolvedIDs {
                DistributedNotificationCenter.default().post(
                    name: KeasyIPC.requestResolvedNotification,
                    object: id
                )
            }
        }
        return resolvedIDs
    }
}
