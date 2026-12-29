import AppKit
import UserNotifications

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover?
    private let detector = ProjectDetector()
    private let requestStore = KeyRequestStore()
    private let markdownStore = MarkdownStore()
    private lazy var guidePanel = GuidePanelController(detector: detector)
    private var popoverVC: PopoverViewController?
    private var lastSupportedApp: NSRunningApplication?
    private var activationObserver: NSObjectProtocol?
    private var reqUpdatedObserver: NSObjectProtocol?
    private var reqResolvedObserver: NSObjectProtocol?
    private var sessionUpdatedObserver: NSObjectProtocol?
    private var mdUpdatedObserver: NSObjectProtocol?
    private var mdDoneObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        installMinimalEditMenu()

        // Track the last active supported app using zero-CPU OS notifications.
        if let front = NSWorkspace.shared.frontmostApplication, detector.isSupportedApp(front) {
            lastSupportedApp = front
        }
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self = self,
                  let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            if app.bundleIdentifier == Bundle.main.bundleIdentifier { return }
            if self.detector.isSupportedApp(app) {
                self.lastSupportedApp = app
            }
        }

        // Configure menu bar status item with a crisp vector key icon (zero CoreSVG load at launch).
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        updateStatusIcon()
        if let button = statusItem.button {
            button.toolTip = "keasy — Edit project .env files"
            button.action = #selector(togglePopover(_:))
            button.target = self
        }

        // Wire compact floating guide panel callback.
        guidePanel.onSaveKey = { [weak self] req, value in
            self?.saveKeyFromGuide(request: req, value: value)
        }

        // Zero-polling IPC from the `keasy` CLI.
        let dist = DistributedNotificationCenter.default()
        reqUpdatedObserver = dist.addObserver(
            forName: KeasyIPC.requestUpdatedNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            self?.handleIncomingRequest(requestID: note.object as? String)
        }
        reqResolvedObserver = dist.addObserver(
            forName: KeasyIPC.requestResolvedNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self = self else { return }
            self.requestStore.reload()
            self.updateStatusIcon()
            if let resolvedID = note.object as? String, self.guidePanel.activeRequest?.id == resolvedID {
                self.guidePanel.hide()
            }
            if self.popover?.isShown == true {
                self.popoverVC?.reloadPendingState()
            }
        }
        sessionUpdatedObserver = dist.addObserver(
            forName: KeasyIPC.sessionUpdatedNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            if self?.popover?.isShown == true {
                self?.refreshDetection()
            }
        }
        mdUpdatedObserver = dist.addObserver(
            forName: KeasyIPC.mdUpdatedNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            self?.handleIncomingMarkdown(path: note.object as? String)
        }
        mdDoneObserver = dist.addObserver(
            forName: KeasyIPC.mdDoneNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self = self else { return }
            self.markdownStore.reload()
            self.updateStatusIcon()
            if self.popover?.isShown == true {
                self.popoverVC?.reloadPendingState()
            }
        }

        // Set notification delegate so clicking "[agent] is asking for a key" opens the target file.
        UNUserNotificationCenter.current().delegate = self
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let obs = activationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
        let dist = DistributedNotificationCenter.default()
        if let obs = reqUpdatedObserver { dist.removeObserver(obs) }
        if let obs = reqResolvedObserver { dist.removeObserver(obs) }
        if let obs = sessionUpdatedObserver { dist.removeObserver(obs) }
        if let obs = mdUpdatedObserver { dist.removeObserver(obs) }
        if let obs = mdDoneObserver { dist.removeObserver(obs) }
    }

    private func updateStatusIcon() {
        let isDark = statusItem?.button?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let hasBadge = requestStore.hasAnyPending() || markdownStore.hasPendingAgentItem
        statusItem?.button?.image = Self.makeMenuBarIcon(hasPendingBadge: hasBadge, isDark: isDark)
    }

    private func ensurePopover() -> (NSPopover, PopoverViewController) {
        if let existingPopover = popover, let existingVC = popoverVC {
            return (existingPopover, existingVC)
        }

        let vc = PopoverViewController(detector: detector, requestStore: requestStore, markdownStore: markdownStore)
        let pop = NSPopover()
        vc.onRequestResize = { [weak pop] size in
            pop?.contentSize = size
        }
        vc.onRequestClose = { [weak pop] in
            pop?.performClose(nil)
        }
        vc.onRefreshRequested = { [weak self] in
            self?.refreshDetection()
        }
        vc.onPendingChanged = { [weak self] in
            guard let self = self else { return }
            self.updateStatusIcon()
            if let active = self.guidePanel.activeRequest,
               !self.requestStore.requests.contains(where: { $0.id == active.id }) {
                self.guidePanel.hide()
            }
        }
        vc.onStartGuide = { [weak self] req in
            guard let self = self else { return }
            self.popover?.performClose(nil)
            if let url = req.targetURL {
                NSWorkspace.shared.open(url)
            }
            self.guidePanel.show(request: req, relativeTo: self.statusItem.button)
        }

        pop.contentViewController = vc
        pop.behavior = .transient
        pop.animates = true
        pop.contentSize = NSSize(width: 304, height: 172)

        self.popover = pop
        self.popoverVC = vc
        return (pop, vc)
    }

    @objc private func togglePopover(_ sender: Any?) {
        if let pop = popover, pop.isShown {
            pop.performClose(sender)
            return
        }
        guard let button = statusItem.button else { return }

        requestStore.reload()
        markdownStore.reload()
        updateStatusIcon()

        let (pop, _) = ensurePopover()
        refreshDetection()

        pop.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func refreshDetection() {
        guard let vc = popoverVC else { return }
        let targetApp: NSRunningApplication?
        if let front = NSWorkspace.shared.frontmostApplication,
           front.bundleIdentifier != Bundle.main.bundleIdentifier,
           detector.isSupportedApp(front) {
            lastSupportedApp = front
            targetApp = front
        } else if let last = lastSupportedApp, !last.isTerminated {
            targetApp = last
        } else {
            targetApp = nil
        }

        let project = detector.detectProject(for: targetApp)
        vc.update(project: project)
    }

    // MARK: - Agent Key Requests & Notifications

    private func handleIncomingRequest(requestID: String?) {
        let requests = requestStore.reload()
        updateStatusIcon()

        let target = requests.first(where: { $0.id == requestID }) ?? requests.last
        guard let req = target else { return }

        sendSystemNotification(for: req)

        if popover?.isShown == true {
            popoverVC?.reloadPendingState()
        }
    }

    private func handleIncomingMarkdown(path: String?) {
        let items = markdownStore.reload()
        updateStatusIcon()
        let target = items.first(where: { $0.path == path }) ?? items.first(where: { $0.isAgentSent })
        if let item = target {
            sendMarkdownNotification(for: item)
        }
        if popover?.isShown == true {
            popoverVC?.reloadPendingState()
        }
    }

    private func sendMarkdownNotification(for item: MarkdownItem) {
        let agent = item.agent ?? "Agent"
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            if granted {
                let content = UNMutableNotificationContent()
                content.title = "\(agent) sent a markdown file"
                content.subtitle = item.fileName
                content.sound = .default
                content.userInfo = ["mdPath": item.path]
                let nreq = UNNotificationRequest(identifier: "keasy-md-\(item.id)", content: content, trigger: nil)
                center.add(nreq, withCompletionHandler: nil)
            } else {
                let title = "\(agent) sent a markdown file".replacingOccurrences(of: "\"", with: "\\\"")
                let body = item.fileName.replacingOccurrences(of: "\"", with: "\\\"")
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                proc.arguments = ["-e", "display notification \"\(body)\" with title \"\(title)\""]
                try? proc.run()
            }
        }
    }

    private func sendSystemNotification(for req: KeyRequest) {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            if granted {
                let content = UNMutableNotificationContent()
                content.title = "\(req.agent) is asking for a key"
                let projectName = URL(fileURLWithPath: req.projectPath).lastPathComponent
                content.subtitle = "\(req.key) · \(projectName)"
                if !req.formattedInstructions.isEmpty {
                    content.body = req.formattedInstructions
                }
                content.sound = .default
                content.userInfo = ["requestID": req.id]

                let nreq = UNNotificationRequest(identifier: "keasy-\(req.id)", content: content, trigger: nil)
                center.add(nreq, withCompletionHandler: nil)
            } else {
                // Graceful fallback banner via osascript when notification permission isn't granted yet.
                self.fallbackOsascriptNotification(for: req)
            }
        }
    }

    private func fallbackOsascriptNotification(for req: KeyRequest) {
        let title = "\(req.agent) is asking for a key".replacingOccurrences(of: "\"", with: "\\\"")
        let projectName = URL(fileURLWithPath: req.projectPath).lastPathComponent
        let body = "\(req.key) · \(projectName)".replacingOccurrences(of: "\"", with: "\\\"")
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-e", "display notification \"\(body)\" with title \"\(title)\""]
        try? proc.run()
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        if let mdPath = userInfo["mdPath"] as? String {
            DispatchQueue.main.async { [weak self] in
                guard let self = self, let button = self.statusItem.button else { return }
                let (pop, vc) = self.ensurePopover()
                pop.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
                vc.openMarkdownEditor(selecting: mdPath)
                NSApp.activate(ignoringOtherApps: true)
            }
            completionHandler()
            return
        }
        let reqID = userInfo["requestID"] as? String
        DispatchQueue.main.async { [weak self] in
            self?.openRequestedKey(id: reqID)
        }
        completionHandler()
    }

    private func openRequestedKey(id: String?) {
        requestStore.reload()
        markdownStore.reload()
        updateStatusIcon()
        guard let req = requestStore.requests.first(where: { $0.id == id }) ?? requestStore.requests.first,
              let button = statusItem.button else { return }

        let (pop, vc) = ensurePopover()
        pop.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        vc.openProjectAndRequest(req)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func saveKeyFromGuide(request: KeyRequest, value: String) {
        let dirURL = URL(fileURLWithPath: request.projectPath)
        let fileURL = request.fileURL

        do {
            if !FileManager.default.fileExists(atPath: fileURL.path) {
                _ = try EnvParser.createFile(kind: request.fileKind, in: dirURL)
            }
            var doc = try EnvParser.load(url: fileURL, kind: request.fileKind)
            if let existingLineIdx = doc.entryIndices.first(where: {
                if case .entry(let e) = doc.lines[$0].kind {
                    return e.key.trimmingCharacters(in: .whitespaces) == request.key
                }
                return false
            }) {
                doc.updateEntry(atLineIndex: existingLineIdx, key: request.key, value: value)
            } else {
                _ = doc.appendEntry(key: request.key, value: value)
            }
            try EnvParser.save(doc)

            requestStore.resolve(id: request.id)
            guidePanel.hide()
            updateStatusIcon()
            popoverVC?.reloadPendingState()
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't save \(request.key)"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    /// Minimal crisp 17×17 template vector icon representing a horizontal key (.env) + optional pending dot.
    private static func makeMenuBarIcon(hasPendingBadge: Bool, isDark: Bool) -> NSImage {
        let size = NSSize(width: 18, height: 17)
        let image = NSImage(size: size, flipped: false) { _ in
            (hasPendingBadge && isDark ? NSColor.white : NSColor.black).setStroke()
            let strokeWidth: CGFloat = 1.4

            // Key head circle
            let circle = NSBezierPath(ovalIn: NSRect(x: 1.8, y: 5.5, width: 6.0, height: 6.0))
            circle.lineWidth = strokeWidth
            circle.stroke()

            // Key shaft + two teeth
            let shaft = NSBezierPath()
            shaft.lineWidth = strokeWidth
            shaft.lineCapStyle = .round
            shaft.lineJoinStyle = .round
            shaft.move(to: NSPoint(x: 7.8, y: 8.5))
            shaft.line(to: NSPoint(x: 14.8, y: 8.5))
            shaft.move(to: NSPoint(x: 12.0, y: 8.5))
            shaft.line(to: NSPoint(x: 12.0, y: 6.1))
            shaft.move(to: NSPoint(x: 14.6, y: 8.5))
            shaft.line(to: NSPoint(x: 14.6, y: 6.5))
            shaft.stroke()

            if hasPendingBadge {
                (isDark ? NSColor.white : NSColor.black).setFill()
                let dot = NSBezierPath(ovalIn: NSRect(x: 12.8, y: 11.2, width: 4.8, height: 4.8))
                dot.fill()
            }
            return true
        }
        // Only use template rendering when there is no orange pending dot so the dot stays amber.
        image.isTemplate = !hasPendingBadge
        return image
    }

    /// Standard Edit menu so ⌘C, ⌘V, ⌘X, ⌘A, ⌘Z work in AppKit text fields for LSUIElement apps.
    private func installMinimalEditMenu() {
        let mainMenu = NSMenu()
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)
        NSApp.mainMenu = mainMenu
    }
}

@main
enum KeasyMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
