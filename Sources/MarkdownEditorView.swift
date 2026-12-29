import AppKit
import Foundation

/// Minimal monochrome Google-Docs-style icon drawn crisply in code (matches keasy's style).
enum DocsIconFactory {
    static func makeIcon(size: NSSize = NSSize(width: 15, height: 15), color: NSColor = .secondaryLabelColor) -> NSImage {
        let image = NSImage(size: size, flipped: false) { rect in
            let w = rect.width
            let h = rect.height
            let docRect = NSRect(x: w * 0.16, y: h * 0.08, width: w * 0.68, height: h * 0.84)
            let docPath = NSBezierPath(roundedRect: docRect, xRadius: w * 0.13, yRadius: w * 0.13)
            color.setStroke()
            docPath.lineWidth = 1.25
            docPath.stroke()

            let linePath = NSBezierPath()
            linePath.lineWidth = 1.2
            linePath.lineCapStyle = .round

            let xStart = docRect.minX + docRect.width * 0.22
            let xEnd = docRect.maxX - docRect.width * 0.22
            let xShort = docRect.minX + docRect.width * 0.58

            // 3 horizontal lines inside the page (classic Docs silhouette)
            for (i, endX) in [(0.70, xEnd), (0.50, xEnd), (0.30, xShort)] {
                let y = docRect.minY + docRect.height * CGFloat(i)
                linePath.move(to: NSPoint(x: xStart, y: y))
                linePath.line(to: NSPoint(x: endX, y: y))
            }
            linePath.stroke()
            return true
        }
        image.isTemplate = false
        return image
    }
}

/// Sleek drag-and-drop Markdown editor panel hosted inside keasy's popover.
final class MarkdownEditorView: NSView, NSTextViewDelegate {
    private static let allowedExtensions: Set<String> = ["md", "markdown", "mdown", "mkd", "txt"]

    private let store: MarkdownStore
    private var activeItem: MarkdownItem?
    private var isDirty = false
    private var isDragHighlighted = false { didSet { updateDropAppearance() } }

    var onBack: (() -> Void)?
    var onStateChanged: (() -> Void)?

    // Header
    private let backButton = NSButton()
    private let titleLabel = NSTextField(labelWithString: "Markdown")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let statusLabel = NSTextField(labelWithString: "")
    private let doneButton = NSButton()

    // File tabs strip (shown when > 1 file loaded)
    private let tabsStack = NSStackView()
    private var tabsHeightConstraint: NSLayoutConstraint?

    // Empty dropbox view
    private let emptyDropView = NSView()
    private let emptyDropBorder = CAShapeLayer()
    private let emptyLabel = NSTextField(labelWithString: "Drop .md files here")

    // Editor view
    private let scrollView = NSScrollView()
    private let textView = NSTextView()

    // Footer
    private let footerPathLabel = NSTextField(labelWithString: "")
    private let countLabel = NSTextField(labelWithString: "")
    private let saveButton = NSButton()
    private let shortcutHint = NSTextField(labelWithString: "⌘S")

    init(store: MarkdownStore) {
        self.store = store
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        registerForDraggedTypes([.fileURL])
        setupUI()
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: - Public API

    func reload(selecting item: MarkdownItem? = nil) {
        store.reload()
        if let item = item {
            activeItem = item
        } else if let cur = activeItem, store.items.contains(where: { $0.id == cur.id }) {
            activeItem = store.items.first(where: { $0.id == cur.id })
        } else {
            activeItem = store.items.first(where: { $0.isAgentSent }) ?? store.items.first
        }
        rebuildTabs()
        loadActiveFile()
    }

    func saveIfDirty() {
        guard isDirty else { return }
        saveActiveFile()
    }

    func handleSaveShortcut() {
        saveActiveFile()
    }

    // MARK: - Build UI

    private func setupUI() {
        backButton.image = NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "Back")
        backButton.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
        backButton.isBordered = false
        backButton.contentTintColor = .secondaryLabelColor
        backButton.target = self
        backButton.action = #selector(handleBack)
        backButton.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = .monospacedSystemFont(ofSize: 12.5, weight: .semibold)
        titleLabel.textColor = .labelColor
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        subtitleLabel.font = .systemFont(ofSize: 11, weight: .regular)
        subtitleLabel.textColor = .tertiaryLabelColor
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = .systemFont(ofSize: 10.5, weight: .medium)
        statusLabel.textColor = .tertiaryLabelColor
        statusLabel.alignment = .right
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.setContentHuggingPriority(.required, for: .horizontal)

        doneButton.title = "Done"
        doneButton.bezelStyle = .rounded
        doneButton.controlSize = .small
        doneButton.target = self
        doneButton.action = #selector(handleDone)
        doneButton.translatesAutoresizingMaskIntoConstraints = false

        let topDivider = makeDivider()

        tabsStack.orientation = .horizontal
        tabsStack.spacing = 6
        tabsStack.alignment = .centerY
        tabsStack.translatesAutoresizingMaskIntoConstraints = false
        let tabsH = tabsStack.heightAnchor.constraint(equalToConstant: 0)
        tabsHeightConstraint = tabsH

        // Empty dropbox
        emptyDropView.wantsLayer = true
        emptyDropView.translatesAutoresizingMaskIntoConstraints = false
        emptyDropBorder.fillColor = NSColor.clear.cgColor
        emptyDropBorder.strokeColor = NSColor.separatorColor.cgColor
        emptyDropBorder.lineWidth = 1.25
        emptyDropBorder.lineDashPattern = [5, 4]
        emptyDropView.layer?.addSublayer(emptyDropBorder)

        let dropIcon = NSImageView()
        dropIcon.image = DocsIconFactory.makeIcon(size: NSSize(width: 30, height: 30), color: .tertiaryLabelColor)
        dropIcon.translatesAutoresizingMaskIntoConstraints = false

        emptyLabel.font = .systemFont(ofSize: 12.5, weight: .medium)
        emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.alignment = .center
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false

        emptyDropView.addSubview(dropIcon)
        emptyDropView.addSubview(emptyLabel)

        // Editor scroll + text view
        textView.isEditable = true
        textView.isSelectable = true
        textView.isRichText = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.drawsBackground = false
        textView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        textView.textColor = .labelColor
        textView.insertionPointColor = .labelColor
        textView.textContainerInset = NSSize(width: 14, height: 12)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.delegate = self

        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        let bottomDivider = makeDivider()

        footerPathLabel.font = .systemFont(ofSize: 10.5, weight: .regular)
        footerPathLabel.textColor = .tertiaryLabelColor
        footerPathLabel.lineBreakMode = .byTruncatingMiddle
        footerPathLabel.translatesAutoresizingMaskIntoConstraints = false

        countLabel.font = .systemFont(ofSize: 10.5, weight: .regular)
        countLabel.textColor = .tertiaryLabelColor
        countLabel.translatesAutoresizingMaskIntoConstraints = false
        countLabel.setContentHuggingPriority(.required, for: .horizontal)

        shortcutHint.font = .systemFont(ofSize: 10.5, weight: .regular)
        shortcutHint.textColor = .tertiaryLabelColor
        shortcutHint.translatesAutoresizingMaskIntoConstraints = false

        saveButton.title = "Save"
        saveButton.bezelStyle = .rounded
        saveButton.controlSize = .small
        saveButton.target = self
        saveButton.action = #selector(handleSaveButton)
        saveButton.isEnabled = false
        saveButton.translatesAutoresizingMaskIntoConstraints = false

        addSubview(backButton)
        addSubview(titleLabel)
        addSubview(subtitleLabel)
        addSubview(statusLabel)
        addSubview(doneButton)
        addSubview(topDivider)
        addSubview(tabsStack)
        addSubview(emptyDropView)
        addSubview(scrollView)
        addSubview(bottomDivider)
        addSubview(footerPathLabel)
        addSubview(countLabel)
        addSubview(shortcutHint)
        addSubview(saveButton)

        NSLayoutConstraint.activate([
            backButton.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            backButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            backButton.widthAnchor.constraint(equalToConstant: 24),
            backButton.heightAnchor.constraint(equalToConstant: 24),

            titleLabel.leadingAnchor.constraint(equalTo: backButton.trailingAnchor, constant: 4),
            titleLabel.centerYAnchor.constraint(equalTo: backButton.centerYAnchor),

            subtitleLabel.leadingAnchor.constraint(equalTo: titleLabel.trailingAnchor, constant: 7),
            subtitleLabel.centerYAnchor.constraint(equalTo: backButton.centerYAnchor),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: statusLabel.leadingAnchor, constant: -8),

            doneButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            doneButton.centerYAnchor.constraint(equalTo: backButton.centerYAnchor),

            statusLabel.trailingAnchor.constraint(equalTo: doneButton.leadingAnchor, constant: -10),
            statusLabel.centerYAnchor.constraint(equalTo: backButton.centerYAnchor),

            topDivider.topAnchor.constraint(equalTo: backButton.bottomAnchor, constant: 8),
            topDivider.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            topDivider.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),

            tabsStack.topAnchor.constraint(equalTo: topDivider.bottomAnchor, constant: 6),
            tabsStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            tabsStack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -12),
            tabsH,

            emptyDropView.topAnchor.constraint(equalTo: tabsStack.bottomAnchor, constant: 12),
            emptyDropView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            emptyDropView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            emptyDropView.bottomAnchor.constraint(equalTo: bottomDivider.topAnchor, constant: -12),

            dropIcon.centerXAnchor.constraint(equalTo: emptyDropView.centerXAnchor),
            dropIcon.centerYAnchor.constraint(equalTo: emptyDropView.centerYAnchor, constant: -12),

            emptyLabel.topAnchor.constraint(equalTo: dropIcon.bottomAnchor, constant: 8),
            emptyLabel.centerXAnchor.constraint(equalTo: emptyDropView.centerXAnchor),

            scrollView.topAnchor.constraint(equalTo: tabsStack.bottomAnchor, constant: 2),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomDivider.topAnchor),

            bottomDivider.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            bottomDivider.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            bottomDivider.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -42),

            footerPathLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            footerPathLabel.centerYAnchor.constraint(equalTo: saveButton.centerYAnchor),
            footerPathLabel.trailingAnchor.constraint(lessThanOrEqualTo: countLabel.leadingAnchor, constant: -10),

            countLabel.trailingAnchor.constraint(equalTo: shortcutHint.leadingAnchor, constant: -10),
            countLabel.centerYAnchor.constraint(equalTo: saveButton.centerYAnchor),

            shortcutHint.trailingAnchor.constraint(equalTo: saveButton.leadingAnchor, constant: -8),
            shortcutHint.centerYAnchor.constraint(equalTo: saveButton.centerYAnchor),

            saveButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            saveButton.centerYAnchor.constraint(equalTo: bottomDivider.bottomAnchor, constant: 21)
        ])
    }

    override func layout() {
        super.layout()
        let rect = emptyDropView.bounds.insetBy(dx: 1, dy: 1)
        emptyDropBorder.path = CGPath(roundedRect: rect, cornerWidth: 10, cornerHeight: 10, transform: nil)
    }

    // MARK: - Data Loading

    private func rebuildTabs() {
        tabsStack.arrangedSubviews.forEach {
            tabsStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        let showTabs = store.items.count > 1
        tabsHeightConstraint?.constant = showTabs ? 24 : 0
        guard showTabs else { return }

        for item in store.items {
            let isSelected = (item.id == activeItem?.id)
            let pill = NSView()
            pill.wantsLayer = true
            pill.layer?.cornerRadius = 5
            pill.layer?.backgroundColor = (isSelected
                ? NSColor.controlAccentColor.withAlphaComponent(0.18)
                : NSColor.labelColor.withAlphaComponent(0.06)).cgColor
            pill.translatesAutoresizingMaskIntoConstraints = false

            let selectBtn = NSButton(title: item.fileName, target: self, action: #selector(handleSelectTab(_:)))
            selectBtn.isBordered = false
            selectBtn.font = .systemFont(ofSize: 11, weight: isSelected ? .semibold : .regular)
            selectBtn.contentTintColor = isSelected ? .labelColor : .secondaryLabelColor
            selectBtn.identifier = NSUserInterfaceItemIdentifier(item.id)
            selectBtn.translatesAutoresizingMaskIntoConstraints = false

            let closeBtn = NSButton()
            closeBtn.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "Remove")
            closeBtn.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 8.5, weight: .bold)
            closeBtn.isBordered = false
            closeBtn.contentTintColor = .tertiaryLabelColor
            closeBtn.target = self
            closeBtn.action = #selector(handleCloseTab(_:))
            closeBtn.identifier = NSUserInterfaceItemIdentifier(item.id)
            closeBtn.translatesAutoresizingMaskIntoConstraints = false

            pill.addSubview(selectBtn)
            pill.addSubview(closeBtn)

            NSLayoutConstraint.activate([
                pill.heightAnchor.constraint(equalToConstant: 22),
                selectBtn.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 7),
                selectBtn.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
                closeBtn.leadingAnchor.constraint(equalTo: selectBtn.trailingAnchor, constant: 4),
                closeBtn.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -5),
                closeBtn.centerYAnchor.constraint(equalTo: pill.centerYAnchor),
                closeBtn.widthAnchor.constraint(equalToConstant: 12),
                closeBtn.heightAnchor.constraint(equalToConstant: 12)
            ])
            tabsStack.addArrangedSubview(pill)
        }
    }

    private func loadActiveFile() {
        guard let item = activeItem else {
            titleLabel.stringValue = "Markdown"
            subtitleLabel.stringValue = ""
            statusLabel.stringValue = ""
            footerPathLabel.stringValue = "Drop .md files anywhere here"
            countLabel.stringValue = ""
            doneButton.isHidden = true
            saveButton.isEnabled = false
            scrollView.isHidden = true
            emptyDropView.isHidden = false
            isDirty = false
            return
        }

        emptyDropView.isHidden = true
        scrollView.isHidden = false
        doneButton.isHidden = false
        doneButton.title = item.isAgentSent ? "Done" : "Close"

        titleLabel.stringValue = item.fileName
        subtitleLabel.stringValue = item.agent ?? ""
        footerPathLabel.stringValue = item.shortPath

        let content = (try? String(contentsOf: item.url, encoding: .utf8)) ?? ""
        textView.string = content
        isDirty = false
        saveButton.isEnabled = false
        statusLabel.stringValue = ""
        updateCounts()
    }

    private func updateCounts() {
        let str = textView.string
        let words = str.split { $0.isWhitespace || $0.isNewline }.count
        countLabel.stringValue = words == 1 ? "1 word" : "\(words) words"
    }

    private func saveActiveFile() {
        guard let item = activeItem else { return }
        do {
            try Data(textView.string.utf8).write(to: item.url, options: .atomic)
            isDirty = false
            saveButton.isEnabled = false
            statusLabel.stringValue = "Saved"
            statusLabel.textColor = .systemGreen
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in
                guard let self = self, !self.isDirty else { return }
                self.statusLabel.stringValue = ""
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't save \(item.fileName)"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    // MARK: - NSTextViewDelegate

    func textDidChange(_ notification: Notification) {
        if !isDirty {
            isDirty = true
            saveButton.isEnabled = true
            statusLabel.stringValue = "Unsaved"
            statusLabel.textColor = .systemOrange
        }
        updateCounts()
    }

    // MARK: - Drag & Drop

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard extractDroppedMarkdownURLs(from: sender).isEmpty == false else { return [] }
        isDragHighlighted = true
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        isDragHighlighted = false
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        isDragHighlighted = false
        let urls = extractDroppedMarkdownURLs(from: sender)
        guard !urls.isEmpty else { return false }

        var lastAdded: MarkdownItem?
        for url in urls {
            lastAdded = store.addUserFile(path: url.path)
        }
        reload(selecting: lastAdded)
        onStateChanged?()
        return true
    }

    private func extractDroppedMarkdownURLs(from info: NSDraggingInfo) -> [URL] {
        guard let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] else {
            return []
        }
        return urls.filter { Self.allowedExtensions.contains($0.pathExtension.lowercased()) }
    }

    private func updateDropAppearance() {
        if isDragHighlighted {
            emptyDropBorder.strokeColor = NSColor.controlAccentColor.cgColor
            emptyDropView.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.08).cgColor
        } else {
            emptyDropBorder.strokeColor = NSColor.separatorColor.cgColor
            emptyDropView.layer?.backgroundColor = NSColor.clear.cgColor
        }
    }

    // MARK: - Actions

    @objc private func handleBack() {
        if isDirty { saveActiveFile() }
        onBack?()
    }

    @objc private func handleSaveButton() {
        saveActiveFile()
    }

    @objc private func handleDone() {
        guard let item = activeItem else {
            onBack?()
            return
        }
        if isDirty { saveActiveFile() }
        store.markDone(id: item.id)
        onStateChanged?()

        if store.items.isEmpty && !store.isPersistentEnabled {
            onBack?()
        } else {
            activeItem = store.items.first
            rebuildTabs()
            loadActiveFile()
        }
    }

    @objc private func handleSelectTab(_ sender: NSButton) {
        if isDirty { saveActiveFile() }
        guard let id = sender.identifier?.rawValue,
              let target = store.items.first(where: { $0.id == id }) else { return }
        activeItem = target
        rebuildTabs()
        loadActiveFile()
    }

    @objc private func handleCloseTab(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue else { return }
        if id == activeItem?.id && isDirty { saveActiveFile() }
        store.remove(id: id)
        onStateChanged?()
        reload()
    }

    private func makeDivider() -> NSView {
        let line = NSView()
        line.wantsLayer = true
        line.layer?.backgroundColor = NSColor.separatorColor.cgColor
        line.translatesAutoresizingMaskIntoConstraints = false
        line.heightAnchor.constraint(equalToConstant: 0.5).isActive = true
        return line
    }
}
