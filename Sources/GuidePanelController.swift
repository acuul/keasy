import AppKit
import Foundation

/// Ultra-compact floating HUD pinned directly below the menu bar item until the user enters the key.
final class GuidePanelController: NSObject, NSTextFieldDelegate {
    private var panel: NSPanel?
    private let effectView = NSVisualEffectView()
    private let appIconView = NSImageView()
    private let keyLabel = NSTextField(labelWithString: "")
    private let closeButton = NSButton()
    private let instructionsLabel = NSTextField(wrappingLabelWithString: "")
    private let linkButton = NSButton()
    private let valueField = NSSecureTextField()
    private let pasteButton = NSButton()
    private let saveButton = NSButton()

    private(set) var activeRequest: KeyRequest?
    private let detector: ProjectDetector
    var onSaveKey: ((KeyRequest, String) -> Void)?
    var onDismiss: (() -> Void)?

    init(detector: ProjectDetector) {
        self.detector = detector
        super.init()
    }

    func show(request: KeyRequest, relativeTo statusButton: NSStatusBarButton?) {
        activeRequest = request
        ensurePanel()
        populate(request)

        guard let panel = panel else { return }
        layoutAndSizePanel()

        if let button = statusButton, let buttonWindow = button.window {
            let rectInWindow = button.convert(button.bounds, to: nil)
            let screenRect = buttonWindow.convertToScreen(rectInWindow)
            let panelWidth = panel.frame.width
            let panelHeight = panel.frame.height
            var x = screenRect.midX - panelWidth / 2
            let y = screenRect.minY - panelHeight - 6

            if let screen = buttonWindow.screen ?? NSScreen.main {
                let visible = screen.visibleFrame
                x = min(max(x, visible.minX + 8), visible.maxX - panelWidth - 8)
            }
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        }

        panel.orderFrontRegardless()
    }

    func hide() {
        activeRequest = nil
        valueField.stringValue = ""
        panel?.orderOut(nil)
    }

    var isShowing: Bool {
        panel?.isVisible ?? false
    }

    private func ensurePanel() {
        if panel != nil { return }

        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 316, height: 112),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.isMovableByWindowBackground = true

        effectView.material = .popover
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = 12
        effectView.layer?.masksToBounds = true
        effectView.layer?.borderWidth = 0.5
        effectView.layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.6).cgColor
        effectView.translatesAutoresizingMaskIntoConstraints = false

        let root = NSView(frame: NSRect(x: 0, y: 0, width: 316, height: 112))
        root.addSubview(effectView)

        appIconView.imageScaling = .scaleProportionallyUpOrDown
        appIconView.translatesAutoresizingMaskIntoConstraints = false

        keyLabel.font = .monospacedSystemFont(ofSize: 11.5, weight: .semibold)
        keyLabel.textColor = .labelColor
        keyLabel.lineBreakMode = .byTruncatingTail
        keyLabel.translatesAutoresizingMaskIntoConstraints = false

        closeButton.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "Hide guide")
        closeButton.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 9.5, weight: .semibold)
        closeButton.isBordered = false
        closeButton.contentTintColor = .tertiaryLabelColor
        closeButton.target = self
        closeButton.action = #selector(handleClose)
        closeButton.translatesAutoresizingMaskIntoConstraints = false

        instructionsLabel.font = .systemFont(ofSize: 11.5, weight: .medium)
        instructionsLabel.textColor = .labelColor
        instructionsLabel.maximumNumberOfLines = 3
        instructionsLabel.lineBreakMode = .byWordWrapping
        instructionsLabel.preferredMaxLayoutWidth = 316
        instructionsLabel.translatesAutoresizingMaskIntoConstraints = false

        linkButton.isBordered = false
        linkButton.font = .systemFont(ofSize: 11, weight: .regular)
        linkButton.alignment = .left
        linkButton.target = self
        linkButton.action = #selector(handleOpenLink)
        linkButton.translatesAutoresizingMaskIntoConstraints = false
        linkButton.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        valueField.placeholderString = "Paste key value…"
        valueField.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        valueField.isBordered = false
        valueField.focusRingType = .exterior
        valueField.wantsLayer = true
        valueField.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.065).cgColor
        valueField.layer?.cornerRadius = 5
        valueField.delegate = self
        valueField.target = self
        valueField.action = #selector(handleSave)
        valueField.translatesAutoresizingMaskIntoConstraints = false

        pasteButton.title = "Paste"
        pasteButton.bezelStyle = .rounded
        pasteButton.controlSize = .mini
        pasteButton.target = self
        pasteButton.action = #selector(handlePaste)
        pasteButton.translatesAutoresizingMaskIntoConstraints = false

        saveButton.title = "Save"
        saveButton.bezelStyle = .rounded
        saveButton.controlSize = .mini
        saveButton.target = self
        saveButton.action = #selector(handleSave)
        saveButton.isEnabled = false
        saveButton.translatesAutoresizingMaskIntoConstraints = false

        effectView.addSubview(appIconView)
        effectView.addSubview(keyLabel)
        effectView.addSubview(closeButton)
        effectView.addSubview(instructionsLabel)
        effectView.addSubview(linkButton)
        effectView.addSubview(valueField)
        effectView.addSubview(pasteButton)
        effectView.addSubview(saveButton)

        NSLayoutConstraint.activate([
            effectView.topAnchor.constraint(equalTo: root.topAnchor),
            effectView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            effectView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            effectView.bottomAnchor.constraint(equalTo: root.bottomAnchor),

            appIconView.topAnchor.constraint(equalTo: effectView.topAnchor, constant: 10),
            appIconView.leadingAnchor.constraint(equalTo: effectView.leadingAnchor, constant: 12),
            appIconView.widthAnchor.constraint(equalToConstant: 14),
            appIconView.heightAnchor.constraint(equalToConstant: 14),

            keyLabel.leadingAnchor.constraint(equalTo: appIconView.trailingAnchor, constant: 6),
            keyLabel.centerYAnchor.constraint(equalTo: appIconView.centerYAnchor),
            keyLabel.trailingAnchor.constraint(lessThanOrEqualTo: closeButton.leadingAnchor, constant: -8),

            closeButton.trailingAnchor.constraint(equalTo: effectView.trailingAnchor, constant: -10),
            closeButton.centerYAnchor.constraint(equalTo: appIconView.centerYAnchor),
            closeButton.widthAnchor.constraint(equalToConstant: 16),
            closeButton.heightAnchor.constraint(equalToConstant: 16),

            instructionsLabel.topAnchor.constraint(equalTo: appIconView.bottomAnchor, constant: 7),
            instructionsLabel.leadingAnchor.constraint(equalTo: effectView.leadingAnchor, constant: 12),
            instructionsLabel.trailingAnchor.constraint(equalTo: effectView.trailingAnchor, constant: -12),

            linkButton.topAnchor.constraint(equalTo: instructionsLabel.bottomAnchor, constant: 3),
            linkButton.leadingAnchor.constraint(equalTo: effectView.leadingAnchor, constant: 12),
            linkButton.trailingAnchor.constraint(lessThanOrEqualTo: effectView.trailingAnchor, constant: -12),

            valueField.topAnchor.constraint(equalTo: linkButton.bottomAnchor, constant: 8),
            valueField.leadingAnchor.constraint(equalTo: effectView.leadingAnchor, constant: 12),
            valueField.heightAnchor.constraint(equalToConstant: 22),
            valueField.trailingAnchor.constraint(equalTo: pasteButton.leadingAnchor, constant: -6),
            valueField.bottomAnchor.constraint(equalTo: effectView.bottomAnchor, constant: -10),

            pasteButton.centerYAnchor.constraint(equalTo: valueField.centerYAnchor),
            pasteButton.trailingAnchor.constraint(equalTo: saveButton.leadingAnchor, constant: -4),

            saveButton.centerYAnchor.constraint(equalTo: valueField.centerYAnchor),
            saveButton.trailingAnchor.constraint(equalTo: effectView.trailingAnchor, constant: -12)
        ])

        p.contentView = root
        self.panel = p
    }

    private func populate(_ request: KeyRequest) {
        let kind = guessAppKind(from: request.agent)
        appIconView.image = detector.appIcon(for: kind, size: NSSize(width: 14, height: 14))
        keyLabel.stringValue = request.key

        let instr = request.formattedInstructions
        instructionsLabel.stringValue = instr.isEmpty ? "Enter value for \(request.key)" : instr

        if let display = request.displayURL {
            let attr = NSAttributedString(
                string: "\(display) ↗",
                attributes: [
                    .font: NSFont.systemFont(ofSize: 11, weight: .regular),
                    .foregroundColor: NSColor.linkColor,
                    .underlineStyle: NSUnderlineStyle.single.rawValue
                ]
            )
            linkButton.attributedTitle = attr
            linkButton.isHidden = false
        } else {
            linkButton.attributedTitle = NSAttributedString(string: "")
            linkButton.isHidden = true
        }

        valueField.stringValue = ""
        saveButton.isEnabled = false
    }

    private func layoutAndSizePanel() {
        guard let panel = panel, let content = panel.contentView else { return }
        let width: CGFloat = 340
        content.frame = NSRect(x: 0, y: 0, width: width, height: 200)
        content.layoutSubtreeIfNeeded()
        let fitted = effectView.fittingSize
        let finalHeight = max(fitted.height, 84)
        panel.setContentSize(NSSize(width: width, height: finalHeight))
    }

    func controlTextDidChange(_ obj: Notification) {
        saveButton.isEnabled = !valueField.stringValue.trimmingCharacters(in: .whitespaces).isEmpty
    }

    @objc private func handleOpenLink() {
        guard let url = activeRequest?.targetURL else { return }
        NSWorkspace.shared.open(url)
    }

    @objc private func handlePaste() {
        if let str = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !str.isEmpty {
            valueField.stringValue = str
            saveButton.isEnabled = true
        }
    }

    @objc private func handleSave() {
        guard let req = activeRequest else { return }
        let val = valueField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !val.isEmpty else { return }
        onSaveKey?(req, val)
    }

    @objc private func handleClose() {
        hide()
        onDismiss?()
    }

    private func guessAppKind(from agent: String) -> AppKind {
        let low = agent.lowercased()
        if low.contains("t3") { return .t3Code }
        if low.contains("claude") { return .claudeCode }
        if low.contains("codex") || low.contains("chatgpt") { return .codex }
        if low.contains("antigravity") { return .antigravity }
        if low.contains("opencode") { return .opencode }
        if low.contains("omp") { return .omp }
        return .manual
    }
}
