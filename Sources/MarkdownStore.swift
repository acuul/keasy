import Foundation

struct MarkdownItem: Codable, Equatable, Identifiable {
    let id: String
    let path: String
    let agent: String? // nil if user dragged it into the persistent dropbox manually
    let addedAt: TimeInterval

    var url: URL { URL(fileURLWithPath: path) }
    var fileName: String { url.lastPathComponent }
    var isAgentSent: Bool { agent != nil && !agent!.isEmpty }

    var shortPath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if path.hasPrefix(home) {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }
}

final class MarkdownStore {
    private static let enabledKey = "keasy.markdownDropEnabled"
    private let fm = FileManager.default
    private let storageURL: URL
    private(set) var items: [MarkdownItem] = []

    var isPersistentEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: Self.enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.enabledKey) }
    }

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        self.storageURL = appSupport.appendingPathComponent("keasy/markdown.json")
        reload()
    }

    @discardableResult
    func reload() -> [MarkdownItem] {
        guard fm.fileExists(atPath: storageURL.path),
              let data = try? Data(contentsOf: storageURL),
              let decoded = try? JSONDecoder().decode([MarkdownItem].self, from: data) else {
            items = []
            return []
        }
        items = decoded.filter { fm.fileExists(atPath: $0.path) }
        return items
    }

    func save() {
        let dir = storageURL.deletingLastPathComponent()
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: storageURL, options: .atomic)
        }
    }

    var hasPendingAgentItem: Bool {
        items.contains { $0.isAgentSent }
    }

    var shouldShowFooterIcon: Bool {
        isPersistentEnabled || hasPendingAgentItem
    }

    @discardableResult
    func addUserFile(path: String) -> MarkdownItem? {
        let normalized = URL(fileURLWithPath: path).standardizedFileURL.path
        guard fm.fileExists(atPath: normalized) else { return nil }
        if let existing = items.first(where: { $0.path.lowercased() == normalized.lowercased() }) {
            return existing
        }
        let item = MarkdownItem(
            id: normalized.lowercased(),
            path: normalized,
            agent: nil,
            addedAt: Date().timeIntervalSince1970
        )
        items.insert(item, at: 0)
        save()
        return item
    }

    func remove(id: String) {
        items.removeAll { $0.id == id }
        save()
    }

    func markDone(id: String) {
        guard let item = items.first(where: { $0.id == id }) else { return }
        if item.isAgentSent {
            // Clear the agent alert; remove completely if persistent mode is OFF.
            if isPersistentEnabled {
                items.removeAll { $0.id == id }
            } else {
                items.removeAll { $0.id == id }
            }
            save()
            DistributedNotificationCenter.default().postNotificationName(
                KeasyIPC.mdDoneNotification,
                object: item.path,
                userInfo: nil,
                deliverImmediately: true
            )
        } else if !isPersistentEnabled {
            items.removeAll { $0.id == id }
            save()
        }
    }
}
