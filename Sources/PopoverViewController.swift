import AppKit
import Foundation
import ServiceManagement

final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

private final class PaddedTextFieldCell: NSTextFieldCell {
    private let horizontalPadding: CGFloat = 7

    private func adjustedRect(for rect: NSRect) -> NSRect {
        let inset = rect.insetBy(dx: horizontalPadding, dy: 0)
        let textHeight = super.cellSize(forBounds: inset).height
        let yOffset = max(0, (inset.height - textHeight) * 0.5)
        return NSRect(x: inset.origin.x, y: inset.origin.y + yOffset, width: inset.width, height: textHeight)
    }

    override func drawingRect(forBounds rect: NSRect) -> NSRect {
        adjustedRect(for: rect)
    }

    override func edit(withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, event: NSEvent?) {
        super.edit(withFrame: adjustedRect(for: rect), in: controlView, editor: textObj, delegate: delegate, event: event)
    }

    override func select(withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, start selStart: Int, length selLength: Int) {
        super.select(withFrame: adjustedRect(for: rect), in: controlView, editor: textObj, delegate: delegate, start: selStart, length: selLength)
    }
}

private final class PaddedSecureTextFieldCell: NSSecureTextFieldCell {
    private let horizontalPadding: CGFloat = 7

    private func adjustedRect(for rect: NSRect) -> NSRect {
        let inset = rect.insetBy(dx: horizontalPadding, dy: 0)
        let textHeight = super.cellSize(forBounds: inset).height
        let yOffset = max(0, (inset.height - textHeight) * 0.5)
        return NSRect(x: inset.origin.x, y: inset.origin.y + yOffset, width: inset.width, height: textHeight)
    }

    override func drawingRect(forBounds rect: NSRect) -> NSRect {
        adjustedRect(for: rect)
    }

    override func edit(withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, event: NSEvent?) {
        super.edit(withFrame: adjustedRect(for: rect), in: controlView, editor: textObj, delegate: delegate, event: event)
    }

    override func select(withFrame rect: NSRect, in controlView: NSView, editor textObj: NSText, delegate: Any?, start selStart: Int, length selLength: Int) {
        super.select(withFrame: adjustedRect(for: rect), in: controlView, editor: textObj, delegate: delegate, start: selStart, length: selLength)
    }
}

private final class PaddedTextField: NSTextField {
    override class var cellClass: AnyClass? {
        get { PaddedTextFieldCell.self }
        set { super.cellClass = newValue }
    }
}

private final class PaddedSecureTextField: NSSecureTextField {
    override class var cellClass: AnyClass? {
        get { PaddedSecureTextFieldCell.self }
        set { super.cellClass = newValue }
    }
}

private final class EnvFileRowView: NSView {
    let info: EnvFileInfo
    let isCreateAction: Bool
    let subtitleText: String?

    var isSelected: Bool = false { didSet { updateAppearance() } }
    private var isHovered: Bool = false { didSet { updateAppearance() } }
    private var trackingArea: NSTrackingArea?

    var onSelect: (() -> Void)?
    var onDoubleClick: (() -> Void)?
    var onCreate: (() -> Void)?

    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let pendingDot = NSView()
    private let metaLabel = NSTextField(labelWithString: "")
    private let chevronView = NSImageView()

    init(info: EnvFileInfo, isCreateAction: Bool, hasPendingRequest: Bool = false, subtitleText: String? = nil) {
        self.info = info
        self.isCreateAction = isCreateAction
        self.subtitleText = subtitleText
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 8
        translatesAutoresizingMaskIntoConstraints = false
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(isCreateAction ? "Create \(info.kind.filename)" : info.kind.filename)
        setupUI(hasPendingRequest: hasPendingRequest)
    }

    required init?(coder: NSCoder) { fatalError() }

    private func setupUI(hasPendingRequest: Bool) {
        let symbolName: String
        if isCreateAction {
            symbolName = "plus.circle"
        } else if info.kind.isSecretByDefault {
            symbolName = "lock.doc"
        } else {
            symbolName = "doc.text"
        }

        iconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
        iconView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        iconView.contentTintColor = isCreateAction ? .controlAccentColor : .secondaryLabelColor
        iconView.translatesAutoresizingMaskIntoConstraints = false

        let title = isCreateAction ? "Create \(info.kind.filename)" : info.kind.filename
        titleLabel.stringValue = title
        titleLabel.font = isCreateAction
            ? .systemFont(ofSize: 13, weight: .regular)
            : .monospacedSystemFont(ofSize: 12.5, weight: .medium)
        titleLabel.textColor = isCreateAction ? .secondaryLabelColor : .labelColor
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        if isCreateAction {
            metaLabel.stringValue = subtitleText ?? ""
            metaLabel.font = .systemFont(ofSize: 11, weight: .regular)
            metaLabel.textColor = .tertiaryLabelColor
        } else {
            let count = info.keyCount
            metaLabel.stringValue = count == 1 ? "1 key" : "\(count) keys"
            metaLabel.font = .systemFont(ofSize: 11, weight: .regular)
            metaLabel.textColor = .tertiaryLabelColor
        }
        metaLabel.alignment = .right
        metaLabel.translatesAutoresizingMaskIntoConstraints = false
        metaLabel.setContentHuggingPriority(.required, for: .horizontal)

        pendingDot.wantsLayer = true
        pendingDot.layer?.backgroundColor = NSColor.systemOrange.cgColor
        pendingDot.layer?.cornerRadius = 3
        pendingDot.isHidden = !hasPendingRequest
        pendingDot.translatesAutoresizingMaskIntoConstraints = false

        chevronView.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)
        chevronView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
        chevronView.contentTintColor = .tertiaryLabelColor
        chevronView.alphaValue = 0
        chevronView.translatesAutoresizingMaskIntoConstraints = false

        addSubview(iconView)
        addSubview(titleLabel)
        addSubview(pendingDot)
        addSubview(metaLabel)
        addSubview(chevronView)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 38),

            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 18),

            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 8),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: pendingDot.leadingAnchor, constant: -8),

            pendingDot.trailingAnchor.constraint(equalTo: metaLabel.leadingAnchor, constant: -6),
            pendingDot.centerYAnchor.constraint(equalTo: centerYAnchor),
            pendingDot.widthAnchor.constraint(equalToConstant: 6),
            pendingDot.heightAnchor.constraint(equalToConstant: 6),

            chevronView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            chevronView.centerYAnchor.constraint(equalTo: centerYAnchor),
            chevronView.widthAnchor.constraint(equalToConstant: 10),

            metaLabel.trailingAnchor.constraint(equalTo: chevronView.leadingAnchor, constant: -6),
            metaLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])

        updateAppearance()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, alphaValue > 0.01 else { return nil }
        let local = convert(point, from: superview)
        return bounds.contains(local) ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        if isCreateAction {
            onCreate?()
            return
        }
        onSelect?()
        if event.clickCount >= 2 {
            onDoubleClick?()
        }
    }

    private func updateAppearance() {
        let bgColor: NSColor
        if isSelected && !isCreateAction {
            bgColor = NSColor.controlAccentColor.withAlphaComponent(0.16)
        } else if isHovered {
            bgColor = NSColor.labelColor.withAlphaComponent(0.06)
        } else {
            bgColor = .clear
        }
        layer?.backgroundColor = bgColor.cgColor

        if isSelected && !isCreateAction {
            iconView.contentTintColor = .controlAccentColor
            chevronView.alphaValue = 0.85
        } else if isHovered {
            iconView.contentTintColor = isCreateAction ? .controlAccentColor : .labelColor
            titleLabel.textColor = .labelColor
            chevronView.alphaValue = isCreateAction ? 0.5 : 0.65
        } else {
            iconView.contentTintColor = isCreateAction ? .controlAccentColor : .secondaryLabelColor
            titleLabel.textColor = isCreateAction ? .secondaryLabelColor : .labelColor
            chevronView.alphaValue = 0.3
        }
    }
}

private final class GlowingKeyCTAButton: NSView {
    private let iconView = NSImageView()
    private var trackingArea: NSTrackingArea?
    private var isHovered = false { didSet { updateInteractionState(animated: true) } }
    private var isPressed = false { didSet { updateInteractionState(animated: true) } }

    var isExpanded: Bool = false { didSet { updateIcon() } }
    var onClick: (() -> Void)?

    private static let baseColor = NSColor(red: 0.99, green: 0.76, blue: 0.14, alpha: 1.0)
    private static let hoverColor = NSColor(red: 1.0, green: 0.84, blue: 0.28, alpha: 1.0)

    private var layersConfigured = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Get key")

        iconView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 10.5, weight: .bold)
        iconView.contentTintColor = Self.baseColor
        iconView.imageScaling = .scaleProportionallyDown
        iconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 28),
            heightAnchor.constraint(equalToConstant: 22),
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])

        updateIcon()
        configureLayersIfNeeded()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func configureLayersIfNeeded() {
        guard !layersConfigured, let rootLayer = self.layer else { return }
        layersConfigured = true
        rootLayer.cornerRadius = 5.5
        rootLayer.borderWidth = 1.5
        rootLayer.borderColor = Self.baseColor.cgColor
        rootLayer.backgroundColor = NSColor.clear.cgColor
    }

    override func layout() {
        super.layout()
        configureLayersIfNeeded()
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        isPressed = false
    }

    override func mouseDown(with event: NSEvent) {
        isPressed = true
    }

    override func mouseUp(with event: NSEvent) {
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        isPressed = false
        if inside { onClick?() }
    }

    private func updateIcon() {
        let sym = isExpanded ? "chevron.up" : "arrow.up.right"
        iconView.image = NSImage(systemSymbolName: sym, accessibilityDescription: isExpanded ? "Hide guide" : "Get key")
    }

    private func updateInteractionState(animated: Bool) {
        guard let rootLayer = layer else { return }
        let scale: CGFloat = isPressed ? 0.92 : (isHovered ? 1.07 : 1.0)
        let strokeColor = isHovered ? Self.hoverColor : Self.baseColor
        let fillAlpha: CGFloat = isPressed ? 0.22 : (isHovered ? 0.13 : 0.0)

        let apply = {
            let cx = self.bounds.midX
            let cy = self.bounds.midY
            var t = CATransform3DIdentity
            t = CATransform3DTranslate(t, cx, cy, 0)
            t = CATransform3DScale(t, scale, scale, 1.0)
            t = CATransform3DTranslate(t, -cx, -cy, 0)
            rootLayer.transform = t
            rootLayer.borderColor = strokeColor.cgColor
            rootLayer.backgroundColor = strokeColor.withAlphaComponent(fillAlpha).cgColor
            self.iconView.contentTintColor = strokeColor
        }

        if animated {
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.12)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
            apply()
            CATransaction.commit()
        } else {
            apply()
        }
    }
}

private final class EnvKeyValueRowView: NSView, NSTextFieldDelegate {
    let lineIndex: Int
    let keyField = PaddedTextField()
    private let plainValueField = PaddedTextField()
    private let secureValueField = PaddedSecureTextField()
    private let flagButton = GlowingKeyCTAButton()
    private let deleteButton = NSButton()
    private let guideBox = NSView()
    private let guideTextLabel = NSTextField(wrappingLabelWithString: "")
    private let guideLinkButton = NSButton()
    private var guideHeightConstraint: NSLayoutConstraint?
    private var trackingArea: NSTrackingArea?

    let keyRequest: KeyRequest?
    var isGuideExpanded: Bool = false { didSet { updateGuideVisibility() } }

    var isMasked: Bool {
        didSet { applyMaskState() }
    }

    var onChange: ((Int, String, String) -> Void)?
    var onDelete: ((Int) -> Void)?
    var onToggleGuide: ((String, KeyRequest) -> Void)?
    var onLaunchGuideLink: ((KeyRequest) -> Void)?

    init(lineIndex: Int, key: String, value: String, masked: Bool, keyRequest: KeyRequest? = nil, guideExpanded: Bool = false) {
        self.lineIndex = lineIndex
        self.isMasked = masked
        self.keyRequest = keyRequest
        self.isGuideExpanded = guideExpanded
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 5
        translatesAutoresizingMaskIntoConstraints = false
        setupUI(key: key, value: value)
    }

    required init?(coder: NSCoder) { fatalError() }

    private func setupUI(key: String, value: String) {
        let monoKey = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .medium)
        let monoVal = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)

        configureInput(keyField, font: monoKey, placeholder: "KEY_NAME", value: key)
        configureInput(plainValueField, font: monoVal, placeholder: "value", value: value)
        configureInput(secureValueField, font: monoVal, placeholder: "value", value: value)

        flagButton.isHidden = (keyRequest == nil)
        flagButton.isExpanded = isGuideExpanded
        flagButton.toolTip = keyRequest.map { "\($0.agent) needs this key" }
        flagButton.onClick = { [weak self] in
            self?.handleFlagClick()
        }

        deleteButton.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "Delete variable")
        deleteButton.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 9.5, weight: .semibold)
        deleteButton.isBordered = false
        deleteButton.contentTintColor = .tertiaryLabelColor
        deleteButton.alphaValue = 0.0
        deleteButton.target = self
        deleteButton.action = #selector(handleDelete)
        deleteButton.translatesAutoresizingMaskIntoConstraints = false
        deleteButton.toolTip = "Remove variable"

        guideBox.wantsLayer = true
        guideBox.layer?.cornerRadius = 6
        guideBox.layer?.backgroundColor = NSColor.systemOrange.withAlphaComponent(0.11).cgColor
        guideBox.translatesAutoresizingMaskIntoConstraints = false
        guideBox.isHidden = true

        guideTextLabel.font = .systemFont(ofSize: 11, weight: .medium)
        guideTextLabel.textColor = .labelColor
        guideTextLabel.maximumNumberOfLines = 2
        guideTextLabel.stringValue = keyRequest?.formattedInstructions ?? ""
        guideTextLabel.translatesAutoresizingMaskIntoConstraints = false

        guideLinkButton.isBordered = false
        guideLinkButton.alignment = .left
        guideLinkButton.target = self
        guideLinkButton.action = #selector(handleLaunchLink)
        guideLinkButton.translatesAutoresizingMaskIntoConstraints = false

        if let req = keyRequest, let display = req.displayURL {
            guideLinkButton.attributedTitle = NSAttributedString(
                string: "\(display) ↗",
                attributes: [
                    .font: NSFont.systemFont(ofSize: 10.5, weight: .regular),
                    .foregroundColor: NSColor.linkColor,
                    .underlineStyle: NSUnderlineStyle.single.rawValue
                ]
            )
        } else {
            guideLinkButton.isHidden = true
        }

        guideBox.addSubview(guideTextLabel)
        guideBox.addSubview(guideLinkButton)

        addSubview(keyField)
        addSubview(plainValueField)
        addSubview(secureValueField)
        addSubview(flagButton)
        addSubview(deleteButton)
        addSubview(guideBox)

        let valueTrailingAnchor = (keyRequest != nil) ? flagButton.leadingAnchor : deleteButton.leadingAnchor
        let gh = guideBox.heightAnchor.constraint(equalToConstant: 0)
        self.guideHeightConstraint = gh
        let rowWidthGuard = keyField.widthAnchor.constraint(equalTo: widthAnchor, multiplier: 0.40, constant: -10)
        rowWidthGuard.priority = .required

        NSLayoutConstraint.activate([
            keyField.leadingAnchor.constraint(equalTo: leadingAnchor),
            keyField.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            keyField.heightAnchor.constraint(equalToConstant: 26),
            rowWidthGuard,

            plainValueField.leadingAnchor.constraint(equalTo: keyField.trailingAnchor, constant: 6),
            plainValueField.centerYAnchor.constraint(equalTo: keyField.centerYAnchor),
            plainValueField.heightAnchor.constraint(equalToConstant: 26),
            plainValueField.trailingAnchor.constraint(equalTo: valueTrailingAnchor, constant: -5),

            secureValueField.leadingAnchor.constraint(equalTo: plainValueField.leadingAnchor),
            secureValueField.trailingAnchor.constraint(equalTo: plainValueField.trailingAnchor),
            secureValueField.centerYAnchor.constraint(equalTo: plainValueField.centerYAnchor),
            secureValueField.heightAnchor.constraint(equalTo: plainValueField.heightAnchor),

            flagButton.trailingAnchor.constraint(equalTo: deleteButton.leadingAnchor, constant: -4),
            flagButton.centerYAnchor.constraint(equalTo: keyField.centerYAnchor),

            deleteButton.trailingAnchor.constraint(equalTo: trailingAnchor),
            deleteButton.centerYAnchor.constraint(equalTo: keyField.centerYAnchor),
            deleteButton.widthAnchor.constraint(equalToConstant: 18),
            deleteButton.heightAnchor.constraint(equalToConstant: 18),

            guideBox.topAnchor.constraint(equalTo: keyField.bottomAnchor, constant: 4),
            guideBox.leadingAnchor.constraint(equalTo: leadingAnchor),
            guideBox.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            guideBox.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),
            gh,

            guideTextLabel.topAnchor.constraint(equalTo: guideBox.topAnchor, constant: 6),
            guideTextLabel.leadingAnchor.constraint(equalTo: guideBox.leadingAnchor, constant: 8),
            guideTextLabel.trailingAnchor.constraint(equalTo: guideBox.trailingAnchor, constant: -8),

            guideLinkButton.topAnchor.constraint(equalTo: guideTextLabel.bottomAnchor, constant: 2),
            guideLinkButton.leadingAnchor.constraint(equalTo: guideBox.leadingAnchor, constant: 8),
            guideLinkButton.trailingAnchor.constraint(lessThanOrEqualTo: guideBox.trailingAnchor, constant: -8)
        ])

        applyMaskState()
        updateGuideVisibility()
    }

    private func updateGuideVisibility() {
        let shouldShow = isGuideExpanded && keyRequest != nil
        flagButton.isExpanded = shouldShow
        guideBox.isHidden = !shouldShow
        if shouldShow {
            let hasLink = (keyRequest?.displayURL != nil)
            guideHeightConstraint?.constant = hasLink ? 44 : 26
        } else {
            guideHeightConstraint?.constant = 0
        }
    }

    @objc private func handleFlagClick() {
        guard let req = keyRequest else { return }
        onToggleGuide?(req.key, req)
    }

    @objc private func handleLaunchLink() {
        guard let req = keyRequest else { return }
        onLaunchGuideLink?(req)
    }

    private func configureInput(_ field: NSTextField, font: NSFont, placeholder: String, value: String) {
        field.font = font
        field.placeholderString = placeholder
        field.stringValue = value
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .exterior
        field.wantsLayer = true
        field.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.055).cgColor
        field.layer?.cornerRadius = 5
        field.lineBreakMode = .byTruncatingTail
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.delegate = self
        field.translatesAutoresizingMaskIntoConstraints = false
    }

    private func applyMaskState() {
        let currentValue = isMasked ? plainValueField.stringValue : secureValueField.stringValue
        if isMasked {
            secureValueField.stringValue = currentValue
            plainValueField.isHidden = true
            secureValueField.isHidden = false
        } else {
            plainValueField.stringValue = currentValue
            secureValueField.isHidden = true
            plainValueField.isHidden = false
        }
    }

    var activeValueField: NSTextField {
        isMasked ? secureValueField : plainValueField
    }

    func focusKey() {
        window?.makeFirstResponder(keyField)
    }

    func controlTextDidChange(_ obj: Notification) {
        let value = activeValueField.stringValue
        // Keep twin field synced
        plainValueField.stringValue = value
        secureValueField.stringValue = value
        onChange?(lineIndex, keyField.stringValue, value)
    }

    @objc private func handleDelete() {
        onDelete?(lineIndex)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        deleteButton.alphaValue = 0.85
    }

    override func mouseExited(with event: NSEvent) {
        deleteButton.alphaValue = 0.0
    }
}

private final class OpenAppMenuItemView: NSView {
    private let checkView = NSImageView()
    private let iconView = NSImageView()
    private let nameLabel = NSTextField(labelWithString: "")
    private let projectLabel = NSTextField(labelWithString: "")
    private var trackingArea: NSTrackingArea?
    private var isHovered = false { didSet { updateHighlight() } }

    var onSelect: (() -> Void)?
    let isEnabledItem: Bool

    init(icon: NSImage, appName: String, projectName: String, isSelected: Bool, isEnabled: Bool, width: CGFloat) {
        self.isEnabledItem = isEnabled
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 28))
        wantsLayer = true
        layer?.cornerRadius = 5

        checkView.image = isSelected ? NSImage(systemSymbolName: "checkmark", accessibilityDescription: "Selected") : nil
        checkView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 10.5, weight: .semibold)
        checkView.contentTintColor = .labelColor
        checkView.translatesAutoresizingMaskIntoConstraints = false

        iconView.image = icon
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.alphaValue = isEnabled ? 1.0 : 0.45
        iconView.translatesAutoresizingMaskIntoConstraints = false

        nameLabel.stringValue = appName
        nameLabel.font = .systemFont(ofSize: 13, weight: .regular)
        nameLabel.textColor = isEnabled ? .labelColor : .tertiaryLabelColor
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        nameLabel.setContentHuggingPriority(.required, for: .horizontal)

        projectLabel.stringValue = projectName
        projectLabel.font = .systemFont(ofSize: 12, weight: .regular)
        projectLabel.textColor = .secondaryLabelColor
        projectLabel.lineBreakMode = .byTruncatingTail
        projectLabel.alignment = .right
        projectLabel.translatesAutoresizingMaskIntoConstraints = false

        addSubview(checkView)
        addSubview(iconView)
        addSubview(nameLabel)
        addSubview(projectLabel)

        NSLayoutConstraint.activate([
            checkView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            checkView.centerYAnchor.constraint(equalTo: centerYAnchor),
            checkView.widthAnchor.constraint(equalToConstant: 12),
            checkView.heightAnchor.constraint(equalToConstant: 12),

            iconView.leadingAnchor.constraint(equalTo: checkView.trailingAnchor, constant: 5),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 16),
            iconView.heightAnchor.constraint(equalToConstant: 16),

            nameLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 7),
            nameLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

            projectLabel.leadingAnchor.constraint(greaterThanOrEqualTo: nameLabel.trailingAnchor, constant: 12),
            projectLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            projectLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        if isEnabledItem { isHovered = true }
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
    }

    override func mouseUp(with event: NSEvent) {
        guard isEnabledItem else { return }
        enclosingMenuItem?.menu?.cancelTracking()
        onSelect?()
    }

    private func updateHighlight() {
        if isHovered {
            layer?.backgroundColor = NSColor.controlAccentColor.cgColor
            nameLabel.textColor = .white
            projectLabel.textColor = NSColor.white.withAlphaComponent(0.85)
            checkView.contentTintColor = .white
        } else {
            layer?.backgroundColor = NSColor.clear.cgColor
            nameLabel.textColor = isEnabledItem ? .labelColor : .tertiaryLabelColor
            projectLabel.textColor = .secondaryLabelColor
            checkView.contentTintColor = .labelColor
        }
    }
}

private final class AppSwitcherButton: NSView {
    override var isFlipped: Bool { true }
    private let iconView = NSImageView()
    private let chevronView = NSImageView()
    private var trackingArea: NSTrackingArea?
    private var isHovered = false { didSet { updateBackground() } }

    var onClick: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 5
        translatesAutoresizingMaskIntoConstraints = false
        setAccessibilityElement(true)
        setAccessibilityRole(.popUpButton)
        setAccessibilityLabel("Switch open app")

        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.translatesAutoresizingMaskIntoConstraints = false

        chevronView.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)
        chevronView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 7.5, weight: .bold)
        chevronView.contentTintColor = .tertiaryLabelColor
        chevronView.translatesAutoresizingMaskIntoConstraints = false

        addSubview(iconView)
        addSubview(chevronView)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 22),

            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 16),
            iconView.heightAnchor.constraint(equalToConstant: 16),

            chevronView.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 3),
            chevronView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            chevronView.centerYAnchor.constraint(equalTo: centerYAnchor),
            chevronView.widthAnchor.constraint(equalToConstant: 8),
            chevronView.heightAnchor.constraint(equalToConstant: 8)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func setIcon(_ image: NSImage, tooltip: String) {
        iconView.image = image
        self.toolTip = tooltip
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, alphaValue > 0.01 else { return nil }
        let local = convert(point, from: superview)
        return bounds.contains(local) ? self : nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea { removeTrackingArea(existing) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }

    override func mouseDown(with event: NSEvent) {
        // Defer slightly so the button's mouseUp doesn't immediately dismiss the menu.
        DispatchQueue.main.async { [weak self] in
            self?.onClick?()
        }
    }

    private func updateBackground() {
        layer?.backgroundColor = isHovered ? NSColor.labelColor.withAlphaComponent(0.08).cgColor : NSColor.clear.cgColor
        chevronView.contentTintColor = isHovered ? .secondaryLabelColor : .tertiaryLabelColor
    }
}

final class PopoverViewController: NSViewController, NSSearchFieldDelegate {
    private enum Mode {
        case list
        case editor
        case settings
        case markdown
    }

    private let detector: ProjectDetector
    private let requestStore: KeyRequestStore
    private let markdownStore: MarkdownStore
    var onRequestResize: ((NSSize) -> Void)?
    var onRequestClose: (() -> Void)?
    var onRefreshRequested: (() -> Void)?
    var onPendingChanged: (() -> Void)?
    var onStartGuide: ((KeyRequest) -> Void)?

    private var mode: Mode = .list
    private var currentProject: DetectedProject?
    private var files: [EnvFileInfo] = []
    private var selectedFileKind: EnvFileKind?
    private var expandedGuideKeys = Set<String>()

    // Editor state
    private var document: EnvDocument?
    private var isDirty: Bool = false
    private var valuesMasked: Bool = true
    private var filterText: String = ""
    private var editorRowViews: [EnvKeyValueRowView] = []
    private var listRowViews: [EnvFileRowView] = []

    // Root container
    private let effectView = NSVisualEffectView()
    private let listContainer = NSView()
    private let editorContainer = NSView()
    private let settingsContainer = NSView()
    private lazy var markdownView = MarkdownEditorView(store: markdownStore)

    // List UI
    private let projectButton = NSButton()
    private let sourceAppButton = AppSwitcherButton()
    private let pathLabel = NSTextField(labelWithString: "")
    private let listStack = NSStackView()
    private let refreshButton = NSButton()
    private let moreButton = NSButton()
    private let docsFooterBar = NSView()
    private var docsFooterHeightConstraint: NSLayoutConstraint?
    private let docsButton = NSButton()
    private let docsDot = NSView()

    // Editor UI
    private let backButton = NSButton()
    private let editorTitleLabel = NSTextField(labelWithString: "")
    private let editorSubtitleLabel = NSTextField(labelWithString: "")
    private let statusLabel = NSTextField(labelWithString: "")
    private let syncButton = NSButton()
    private let maskButton = NSButton()
    private let searchField = NSSearchField()
    private var searchHeightConstraint: NSLayoutConstraint?
    private let editorScroll = NSScrollView()
    private let editorContentView = FlippedView()
    private let editorStack = NSStackView()
    private let addButton = NSButton()
    private let saveButton = NSButton()
    private let shortcutHint = NSTextField(labelWithString: "⌘S")

    // Settings UI
    private let settingsBackButton = NSButton()
    private let settingsStack = NSStackView()
    private let installAllButton = NSButton()
    private let settingsStatusLabel = NSTextField(labelWithString: "")

    private var keyMonitor: Any?

    init(detector: ProjectDetector, requestStore: KeyRequestStore, markdownStore: MarkdownStore) {
        self.detector = detector
        self.requestStore = requestStore
        self.markdownStore = markdownStore
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func loadView() {
        effectView.material = .popover
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.frame = NSRect(x: 0, y: 0, width: 304, height: 172)
        self.view = effectView

        buildListUI()
        buildEditorUI()
        buildSettingsUI()
        markdownView.onBack = { [weak self] in
            self?.reloadDocsFooter()
            self?.onPendingChanged?()
            self?.showListMode(animated: true)
        }
        markdownView.onStateChanged = { [weak self] in
            self?.reloadDocsFooter()
            self?.onPendingChanged?()
        }

        effectView.addSubview(listContainer)
        effectView.addSubview(editorContainer)
        effectView.addSubview(settingsContainer)
        effectView.addSubview(markdownView)

        NSLayoutConstraint.activate([
            listContainer.topAnchor.constraint(equalTo: effectView.topAnchor),
            listContainer.leadingAnchor.constraint(equalTo: effectView.leadingAnchor),
            listContainer.trailingAnchor.constraint(equalTo: effectView.trailingAnchor),
            listContainer.bottomAnchor.constraint(equalTo: effectView.bottomAnchor),

            editorContainer.topAnchor.constraint(equalTo: effectView.topAnchor),
            editorContainer.leadingAnchor.constraint(equalTo: effectView.leadingAnchor),
            editorContainer.trailingAnchor.constraint(equalTo: effectView.trailingAnchor),
            editorContainer.bottomAnchor.constraint(equalTo: effectView.bottomAnchor),

            settingsContainer.topAnchor.constraint(equalTo: effectView.topAnchor),
            settingsContainer.leadingAnchor.constraint(equalTo: effectView.leadingAnchor),
            settingsContainer.trailingAnchor.constraint(equalTo: effectView.trailingAnchor),
            settingsContainer.bottomAnchor.constraint(equalTo: effectView.bottomAnchor),

            markdownView.topAnchor.constraint(equalTo: effectView.topAnchor),
            markdownView.leadingAnchor.constraint(equalTo: effectView.leadingAnchor),
            markdownView.trailingAnchor.constraint(equalTo: effectView.trailingAnchor),
            markdownView.bottomAnchor.constraint(equalTo: effectView.bottomAnchor)
        ])

        editorContainer.isHidden = true
        settingsContainer.isHidden = true
        markdownView.isHidden = true
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        reloadDocsFooter()
        view.layoutSubtreeIfNeeded()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        installKeyMonitor()
        reloadDocsFooter()
        view.layoutSubtreeIfNeeded()
    }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        removeKeyMonitor()
    }

    // MARK: - Public API

    func update(project: DetectedProject?) {
        // Stay on list mode when refreshed externally unless editing same project & clean
        if mode == .editor, let doc = document, let project = project,
           project.path == doc.url.deletingLastPathComponent().path {
            return
        }
        currentProject = project
        reloadFiles()
        showListMode(animated: false)
    }

    func reloadPendingState() {
        markdownStore.reload()
        reloadDocsFooter()
        if mode == .list {
            reloadFiles()
            showListMode(animated: false)
        } else if mode == .editor {
            rebuildEditorRows()
        } else if mode == .markdown {
            markdownView.reload()
        }
    }

    func openMarkdownEditor(selecting path: String? = nil) {
        markdownStore.reload()
        let item = path.flatMap { p in
            let norm = URL(fileURLWithPath: p).standardizedFileURL.path.lowercased()
            return markdownStore.items.first { $0.path.lowercased() == norm }
        }
        mode = .markdown
        listContainer.isHidden = true
        editorContainer.isHidden = true
        settingsContainer.isHidden = true
        markdownView.isHidden = false
        markdownView.reload(selecting: item)
        onRequestResize?(NSSize(width: 580, height: 480))
    }

    func openProjectAndRequest(_ req: KeyRequest) {
        let dirURL = URL(fileURLWithPath: req.projectPath)
        currentProject = DetectedProject(
            path: req.projectPath,
            name: dirURL.lastPathComponent,
            source: guessAppKind(from: req.agent),
            detail: "\(req.agent) requested \(req.key)",
            alternateRoot: nil,
            alternateLabel: nil
        )
        if !FileManager.default.fileExists(atPath: req.fileURL.path) {
            _ = try? EnvParser.createFile(kind: req.fileKind, in: dirURL)
        }
        files = EnvParser.inspectDirectory(dirURL)
        expandedGuideKeys.insert(req.key)
        if let info = files.first(where: { $0.kind == req.fileKind }) {
            openEditor(for: info, focusKey: req.key)
        }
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

    // MARK: - Keyboard Shortcuts

    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self, self.view.window != nil else { return event }
            let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

            // ⌘S -> Save
            if mods == .command && event.charactersIgnoringModifiers?.lowercased() == "s" {
                if self.mode == .editor {
                    self.saveCurrentDocument()
                    return nil
                } else if self.mode == .markdown {
                    self.markdownView.handleSaveShortcut()
                    return nil
                }
            }
            // ⌘F -> Filter in editor
            if mods == .command && event.charactersIgnoringModifiers?.lowercased() == "f" {
                if self.mode == .editor && !self.searchField.isHidden {
                    self.view.window?.makeFirstResponder(self.searchField)
                    return nil
                }
            }
            // Escape -> back or close
            if event.keyCode == 53 {
                if self.mode == .editor {
                    self.handleBack()
                } else if self.mode == .markdown {
                    self.markdownView.saveIfDirty()
                    self.reloadDocsFooter()
                    self.showListMode(animated: true)
                } else if self.mode == .settings {
                    self.showListMode(animated: true)
                } else {
                    self.onRequestClose?()
                }
                return nil
            }
            // Return in list mode opens selected file
            if event.keyCode == 36 && self.mode == .list {
                if let kind = self.selectedFileKind,
                   let info = self.files.first(where: { $0.kind == kind && $0.exists }) {
                    self.openEditor(for: info)
                    return nil
                }
            }
            return event
        }
    }

    private func removeKeyMonitor() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
    }

    // MARK: - Build List UI

    private func buildListUI() {
        listContainer.translatesAutoresizingMaskIntoConstraints = false

        projectButton.isBordered = false
        projectButton.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)
        projectButton.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 9, weight: .semibold)
        projectButton.imagePosition = .imageTrailing
        projectButton.font = .systemFont(ofSize: 13.5, weight: .semibold)
        projectButton.contentTintColor = .labelColor
        projectButton.alignment = .left
        projectButton.lineBreakMode = .byTruncatingTail
        projectButton.target = self
        projectButton.action = #selector(showProjectMenu)
        projectButton.translatesAutoresizingMaskIntoConstraints = false
        projectButton.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        sourceAppButton.onClick = { [weak self] in
            self?.showOpenAppsMenu()
        }

        configureIconButton(refreshButton, symbol: "arrow.clockwise", tooltip: "Re-detect focused window", action: #selector(handleRefresh))
        configureIconButton(moreButton, symbol: "ellipsis", tooltip: "More options", action: #selector(showMoreMenu))

        pathLabel.font = .systemFont(ofSize: 11, weight: .regular)
        pathLabel.textColor = .tertiaryLabelColor
        pathLabel.lineBreakMode = .byTruncatingMiddle
        pathLabel.translatesAutoresizingMaskIntoConstraints = false

        let topDivider = makeDivider()

        listStack.orientation = .vertical
        listStack.spacing = 4
        listStack.alignment = .width
        listStack.translatesAutoresizingMaskIntoConstraints = false

        listContainer.addSubview(projectButton)
        listContainer.addSubview(sourceAppButton)
        listContainer.addSubview(refreshButton)
        listContainer.addSubview(moreButton)
        listContainer.addSubview(pathLabel)
        listContainer.addSubview(topDivider)
        listContainer.addSubview(listStack)

        // Hidden-by-default bottom-left Docs button (zero height when off & no pending agent markdown).
        docsFooterBar.translatesAutoresizingMaskIntoConstraints = false
        let initialShow = markdownStore.shouldShowFooterIcon
        docsFooterBar.isHidden = !initialShow

        docsButton.image = DocsIconFactory.makeIcon(size: NSSize(width: 16, height: 16), color: .labelColor)
        docsButton.imagePosition = .imageOnly
        docsButton.isBordered = false
        docsButton.setAccessibilityLabel("Markdown Drop")
        docsButton.toolTip = "Markdown Drop"
        docsButton.target = self
        docsButton.action = #selector(handleDocsButton)
        docsButton.translatesAutoresizingMaskIntoConstraints = false

        docsDot.wantsLayer = true
        docsDot.layer?.cornerRadius = 2.75
        docsDot.layer?.backgroundColor = NSColor.white.cgColor
        docsDot.isHidden = true
        docsDot.translatesAutoresizingMaskIntoConstraints = false

        docsFooterBar.addSubview(docsButton)
        docsFooterBar.addSubview(docsDot)

        listContainer.addSubview(docsFooterBar)

        let docsH = docsFooterBar.heightAnchor.constraint(equalToConstant: initialShow ? 26 : 0)
        docsFooterHeightConstraint = docsH

        NSLayoutConstraint.activate([
            projectButton.topAnchor.constraint(equalTo: listContainer.topAnchor, constant: 12),
            projectButton.leadingAnchor.constraint(equalTo: listContainer.leadingAnchor, constant: 12),
            projectButton.trailingAnchor.constraint(lessThanOrEqualTo: sourceAppButton.leadingAnchor, constant: -6),

            sourceAppButton.centerYAnchor.constraint(equalTo: projectButton.centerYAnchor),
            sourceAppButton.trailingAnchor.constraint(equalTo: refreshButton.leadingAnchor, constant: -4),

            refreshButton.centerYAnchor.constraint(equalTo: projectButton.centerYAnchor),
            refreshButton.trailingAnchor.constraint(equalTo: moreButton.leadingAnchor, constant: -4),
            refreshButton.widthAnchor.constraint(equalToConstant: 22),
            refreshButton.heightAnchor.constraint(equalToConstant: 22),

            moreButton.centerYAnchor.constraint(equalTo: projectButton.centerYAnchor),
            moreButton.trailingAnchor.constraint(equalTo: listContainer.trailingAnchor, constant: -10),
            moreButton.widthAnchor.constraint(equalToConstant: 22),
            moreButton.heightAnchor.constraint(equalToConstant: 22),

            pathLabel.topAnchor.constraint(equalTo: projectButton.bottomAnchor, constant: 2),
            pathLabel.leadingAnchor.constraint(equalTo: listContainer.leadingAnchor, constant: 13),
            pathLabel.trailingAnchor.constraint(equalTo: listContainer.trailingAnchor, constant: -13),

            topDivider.topAnchor.constraint(equalTo: pathLabel.bottomAnchor, constant: 10),
            topDivider.leadingAnchor.constraint(equalTo: listContainer.leadingAnchor, constant: 10),
            topDivider.trailingAnchor.constraint(equalTo: listContainer.trailingAnchor, constant: -10),

            listStack.topAnchor.constraint(equalTo: topDivider.bottomAnchor, constant: 8),
            listStack.leadingAnchor.constraint(equalTo: listContainer.leadingAnchor, constant: 8),
            listStack.trailingAnchor.constraint(equalTo: listContainer.trailingAnchor, constant: -8),
            listStack.bottomAnchor.constraint(equalTo: docsFooterBar.topAnchor, constant: -6),

            docsFooterBar.leadingAnchor.constraint(equalTo: listContainer.leadingAnchor),
            docsFooterBar.trailingAnchor.constraint(equalTo: listContainer.trailingAnchor),
            docsFooterBar.bottomAnchor.constraint(equalTo: listContainer.bottomAnchor, constant: -4),
            docsH,

            docsButton.leadingAnchor.constraint(equalTo: docsFooterBar.leadingAnchor, constant: 10),
            docsButton.centerYAnchor.constraint(equalTo: docsFooterBar.centerYAnchor),
            docsButton.widthAnchor.constraint(equalToConstant: 22),
            docsButton.heightAnchor.constraint(equalToConstant: 22),

            docsDot.topAnchor.constraint(equalTo: docsButton.topAnchor, constant: 1),
            docsDot.trailingAnchor.constraint(equalTo: docsButton.trailingAnchor, constant: 0),
            docsDot.widthAnchor.constraint(equalToConstant: 5.5),
            docsDot.heightAnchor.constraint(equalToConstant: 5.5)
        ])
    }

    // MARK: - Build Editor UI

    private func buildEditorUI() {
        editorContainer.translatesAutoresizingMaskIntoConstraints = false

        configureIconButton(backButton, symbol: "chevron.left", tooltip: "Back to files (Esc)", action: #selector(handleBack))

        editorTitleLabel.font = .monospacedSystemFont(ofSize: 13, weight: .semibold)
        editorTitleLabel.textColor = .labelColor
        editorTitleLabel.translatesAutoresizingMaskIntoConstraints = false

        editorSubtitleLabel.font = .systemFont(ofSize: 11, weight: .regular)
        editorSubtitleLabel.textColor = .tertiaryLabelColor
        editorSubtitleLabel.lineBreakMode = .byTruncatingTail
        editorSubtitleLabel.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = .systemFont(ofSize: 10.5, weight: .medium)
        statusLabel.textColor = .tertiaryLabelColor
        statusLabel.alignment = .right
        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.setContentHuggingPriority(.required, for: .horizontal)

        syncButton.title = "Sync keys"
        syncButton.font = .systemFont(ofSize: 11, weight: .medium)
        syncButton.bezelStyle = .recessed
        syncButton.isBordered = true
        syncButton.target = self
        syncButton.action = #selector(handleSyncMissingKeys)
        syncButton.isHidden = true
        syncButton.translatesAutoresizingMaskIntoConstraints = false

        configureIconButton(maskButton, symbol: "eye.slash", tooltip: "Show or hide values", action: #selector(toggleMask))

        let topDivider = makeDivider()

        searchField.placeholderString = "Filter keys…"
        searchField.font = .systemFont(ofSize: 11.5)
        searchField.controlSize = .small
        searchField.delegate = self
        searchField.translatesAutoresizingMaskIntoConstraints = false

        let keyHeader = NSTextField(labelWithString: "KEY")
        keyHeader.font = .systemFont(ofSize: 9.5, weight: .semibold)
        keyHeader.textColor = .tertiaryLabelColor
        keyHeader.translatesAutoresizingMaskIntoConstraints = false

        let valHeader = NSTextField(labelWithString: "VALUE")
        valHeader.font = .systemFont(ofSize: 9.5, weight: .semibold)
        valHeader.textColor = .tertiaryLabelColor
        valHeader.translatesAutoresizingMaskIntoConstraints = false

        let headerRow = NSView()
        headerRow.translatesAutoresizingMaskIntoConstraints = false
        headerRow.addSubview(keyHeader)
        headerRow.addSubview(valHeader)

        NSLayoutConstraint.activate([
            headerRow.heightAnchor.constraint(equalToConstant: 18),
            keyHeader.leadingAnchor.constraint(equalTo: headerRow.leadingAnchor, constant: 18),
            keyHeader.centerYAnchor.constraint(equalTo: headerRow.centerYAnchor),
            keyHeader.widthAnchor.constraint(equalTo: headerRow.widthAnchor, multiplier: 0.40, constant: -10),
            valHeader.leadingAnchor.constraint(equalTo: keyHeader.trailingAnchor, constant: 6),
            valHeader.centerYAnchor.constraint(equalTo: headerRow.centerYAnchor)
        ])

        editorStack.orientation = .vertical
        editorStack.spacing = 4
        editorStack.alignment = .width
        editorStack.translatesAutoresizingMaskIntoConstraints = false

        editorContentView.translatesAutoresizingMaskIntoConstraints = false
        editorContentView.addSubview(editorStack)

        editorScroll.documentView = editorContentView
        editorScroll.hasVerticalScroller = true
        editorScroll.autohidesScrollers = true
        editorScroll.drawsBackground = false
        editorScroll.borderType = .noBorder
        editorScroll.translatesAutoresizingMaskIntoConstraints = false

        let bottomDivider = makeDivider()

        addButton.title = "Add"
        addButton.image = NSImage(systemSymbolName: "plus", accessibilityDescription: nil)
        addButton.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 10.5, weight: .semibold)
        addButton.imagePosition = .imageLeading
        addButton.bezelStyle = .rounded
        addButton.controlSize = .small
        addButton.target = self
        addButton.action = #selector(handleAddRow)
        addButton.translatesAutoresizingMaskIntoConstraints = false

        shortcutHint.font = .systemFont(ofSize: 10.5, weight: .regular)
        shortcutHint.textColor = .tertiaryLabelColor
        shortcutHint.translatesAutoresizingMaskIntoConstraints = false

        saveButton.title = "Save"
        saveButton.bezelStyle = .rounded
        saveButton.controlSize = .small
        saveButton.keyEquivalent = "s"
        saveButton.keyEquivalentModifierMask = .command
        saveButton.target = self
        saveButton.action = #selector(handleSaveButton)
        saveButton.isEnabled = false
        saveButton.translatesAutoresizingMaskIntoConstraints = false

        editorContainer.addSubview(backButton)
        editorContainer.addSubview(editorTitleLabel)
        editorContainer.addSubview(editorSubtitleLabel)
        editorContainer.addSubview(statusLabel)
        editorContainer.addSubview(syncButton)
        editorContainer.addSubview(maskButton)
        editorContainer.addSubview(topDivider)
        editorContainer.addSubview(searchField)
        editorContainer.addSubview(headerRow)
        editorContainer.addSubview(editorScroll)
        editorContainer.addSubview(bottomDivider)
        editorContainer.addSubview(addButton)
        editorContainer.addSubview(shortcutHint)
        editorContainer.addSubview(saveButton)

        let searchH = searchField.heightAnchor.constraint(equalToConstant: 24)
        self.searchHeightConstraint = searchH

        NSLayoutConstraint.activate([
            backButton.topAnchor.constraint(equalTo: editorContainer.topAnchor, constant: 10),
            backButton.leadingAnchor.constraint(equalTo: editorContainer.leadingAnchor, constant: 10),
            backButton.widthAnchor.constraint(equalToConstant: 24),
            backButton.heightAnchor.constraint(equalToConstant: 24),

            editorTitleLabel.leadingAnchor.constraint(equalTo: backButton.trailingAnchor, constant: 4),
            editorTitleLabel.centerYAnchor.constraint(equalTo: backButton.centerYAnchor),

            editorSubtitleLabel.leadingAnchor.constraint(equalTo: editorTitleLabel.trailingAnchor, constant: 8),
            editorSubtitleLabel.centerYAnchor.constraint(equalTo: backButton.centerYAnchor),
            editorSubtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: statusLabel.leadingAnchor, constant: -8),

            maskButton.trailingAnchor.constraint(equalTo: editorContainer.trailingAnchor, constant: -12),
            maskButton.centerYAnchor.constraint(equalTo: backButton.centerYAnchor),
            maskButton.widthAnchor.constraint(equalToConstant: 24),
            maskButton.heightAnchor.constraint(equalToConstant: 24),

            syncButton.trailingAnchor.constraint(equalTo: maskButton.leadingAnchor, constant: -6),
            syncButton.centerYAnchor.constraint(equalTo: backButton.centerYAnchor),

            statusLabel.trailingAnchor.constraint(equalTo: syncButton.leadingAnchor, constant: -8),
            statusLabel.centerYAnchor.constraint(equalTo: backButton.centerYAnchor),

            topDivider.topAnchor.constraint(equalTo: backButton.bottomAnchor, constant: 8),
            topDivider.leadingAnchor.constraint(equalTo: editorContainer.leadingAnchor, constant: 10),
            topDivider.trailingAnchor.constraint(equalTo: editorContainer.trailingAnchor, constant: -10),

            searchField.topAnchor.constraint(equalTo: topDivider.bottomAnchor, constant: 8),
            searchField.leadingAnchor.constraint(equalTo: editorContainer.leadingAnchor, constant: 12),
            searchField.trailingAnchor.constraint(equalTo: editorContainer.trailingAnchor, constant: -12),
            searchH,

            headerRow.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 8),
            headerRow.leadingAnchor.constraint(equalTo: editorContainer.leadingAnchor),
            headerRow.trailingAnchor.constraint(equalTo: editorContainer.trailingAnchor),

            editorScroll.topAnchor.constraint(equalTo: headerRow.bottomAnchor, constant: 2),
            editorScroll.leadingAnchor.constraint(equalTo: editorContainer.leadingAnchor),
            editorScroll.trailingAnchor.constraint(equalTo: editorContainer.trailingAnchor),
            editorScroll.bottomAnchor.constraint(equalTo: bottomDivider.topAnchor),

            editorContentView.topAnchor.constraint(equalTo: editorScroll.contentView.topAnchor),
            editorContentView.leadingAnchor.constraint(equalTo: editorScroll.contentView.leadingAnchor),
            editorContentView.trailingAnchor.constraint(equalTo: editorScroll.contentView.trailingAnchor),

            editorStack.topAnchor.constraint(equalTo: editorContentView.topAnchor, constant: 4),
            editorStack.leadingAnchor.constraint(equalTo: editorContentView.leadingAnchor, constant: 12),
            editorStack.trailingAnchor.constraint(equalTo: editorContentView.trailingAnchor, constant: -12),
            editorStack.bottomAnchor.constraint(equalTo: editorContentView.bottomAnchor, constant: -10),

            bottomDivider.leadingAnchor.constraint(equalTo: editorContainer.leadingAnchor, constant: 10),
            bottomDivider.trailingAnchor.constraint(equalTo: editorContainer.trailingAnchor, constant: -10),
            bottomDivider.bottomAnchor.constraint(equalTo: editorContainer.bottomAnchor, constant: -44),

            addButton.leadingAnchor.constraint(equalTo: editorContainer.leadingAnchor, constant: 12),
            addButton.centerYAnchor.constraint(equalTo: bottomDivider.bottomAnchor, constant: 22),

            saveButton.trailingAnchor.constraint(equalTo: editorContainer.trailingAnchor, constant: -12),
            saveButton.centerYAnchor.constraint(equalTo: addButton.centerYAnchor),

            shortcutHint.trailingAnchor.constraint(equalTo: saveButton.leadingAnchor, constant: -8),
            shortcutHint.centerYAnchor.constraint(equalTo: addButton.centerYAnchor)
        ])
    }

    // MARK: - Populate List

    private func reloadFiles() {
        listStack.arrangedSubviews.forEach {
            listStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        listRowViews.removeAll()

        guard let project = currentProject else {
            projectButton.title = "No project detected"
            sourceAppButton.setIcon(
                NSImage(systemSymbolName: "app.dashed", accessibilityDescription: "Switch open app") ?? NSImage(),
                tooltip: "Pick an open app"
            )
            sourceAppButton.isHidden = false
            pathLabel.stringValue = "Focus T3 Code, Claude, Codex, Antigravity, OpenCode, or OMP"

            let pickBtn = NSButton(title: "Choose Folder…", target: self, action: #selector(chooseFolder))
            pickBtn.bezelStyle = .rounded
            pickBtn.controlSize = .small
            let wrap = NSView()
            wrap.translatesAutoresizingMaskIntoConstraints = false
            pickBtn.translatesAutoresizingMaskIntoConstraints = false
            wrap.addSubview(pickBtn)
            NSLayoutConstraint.activate([
                wrap.heightAnchor.constraint(equalToConstant: 44),
                pickBtn.centerXAnchor.constraint(equalTo: wrap.centerXAnchor),
                pickBtn.centerYAnchor.constraint(equalTo: wrap.centerYAnchor)
            ])
            listStack.addArrangedSubview(wrap)
            return
        }

        projectButton.title = project.name
        sourceAppButton.isHidden = false
        sourceAppButton.setIcon(
            detector.appIcon(for: project.source, size: NSSize(width: 16, height: 16)),
            tooltip: "\(project.source.rawValue) — Click to switch open app"
        )
        if let detail = project.detail, !detail.isEmpty, detail != project.name {
            pathLabel.stringValue = "\(project.shortPath)  ·  \(detail)"
        } else {
            pathLabel.stringValue = project.shortPath
        }

        files = EnvParser.inspectDirectory(project.url)
        let existing = files.filter { $0.exists }
        let creatableKinds = EnvSuggestions.creatableKinds(for: files)
        let templateSource = EnvSuggestions.templateSource(for: files)

        if selectedFileKind == nil || !existing.contains(where: { $0.kind == selectedFileKind }) {
            selectedFileKind = existing.first?.kind
        }

        for info in existing {
            let hasPending = !requestStore.pendingForFile(projectPath: project.path, fileName: info.kind.filename).isEmpty
            let row = EnvFileRowView(info: info, isCreateAction: false, hasPendingRequest: hasPending)
            row.isSelected = (info.kind == selectedFileKind)
            row.onSelect = { [weak self] in
                self?.selectFile(info.kind)
            }
            row.onDoubleClick = { [weak self] in
                self?.openEditor(for: info)
            }
            listStack.addArrangedSubview(row)
            listRowViews.append(row)
        }

        if !existing.isEmpty && !creatableKinds.isEmpty {
            let spacer = NSView()
            spacer.translatesAutoresizingMaskIntoConstraints = false
            spacer.heightAnchor.constraint(equalToConstant: 4).isActive = true
            listStack.addArrangedSubview(spacer)
        }

        for kind in creatableKinds {
            let placeholderInfo = EnvFileInfo(
                kind: kind,
                url: project.url.appendingPathComponent(kind.filename),
                exists: false,
                keyCount: 0
            )
            let subtitle: String?
            if kind == .envExample, let src = templateSource {
                subtitle = "Keys from \(src.kind.filename)"
            } else {
                subtitle = nil
            }
            let row = EnvFileRowView(info: placeholderInfo, isCreateAction: true, subtitleText: subtitle)
            row.onCreate = { [weak self] in
                self?.createAndOpen(kind: kind)
            }
            listStack.addArrangedSubview(row)
            listRowViews.append(row)
        }
    }

    private func selectFile(_ kind: EnvFileKind) {
        selectedFileKind = kind
        for row in listRowViews {
            row.isSelected = (!row.isCreateAction && row.info.kind == kind)
        }
    }

    private func reloadDocsFooter() {
        markdownStore.reload()
        let show = markdownStore.shouldShowFooterIcon
        docsFooterBar.isHidden = !show
        docsFooterHeightConstraint?.constant = show ? 26 : 0
        let hasPending = markdownStore.hasPendingAgentItem
        docsDot.isHidden = !hasPending
        let isDark = view.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        docsDot.layer?.backgroundColor = (isDark ? NSColor.white : NSColor.black).cgColor
        docsButton.image = DocsIconFactory.makeIcon(
            size: NSSize(width: 15, height: 15),
            color: hasPending ? .labelColor : .secondaryLabelColor
        )
        docsFooterBar.needsLayout = true
        docsFooterBar.needsDisplay = true
        docsButton.needsDisplay = true
        listContainer.needsLayout = true
    }

    @objc private func handleDocsButton() {
        openMarkdownEditor()
    }

    private func showListMode(animated: Bool) {
        mode = .list
        editorContainer.isHidden = true
        settingsContainer.isHidden = true
        markdownView.isHidden = true
        listContainer.isHidden = false
        reloadDocsFooter()

        let rowCount = max(1, listStack.arrangedSubviews.filter { !($0.subviews.isEmpty) }.count)
        let hasSpacer = listStack.arrangedSubviews.contains { $0.subviews.isEmpty }
        let docsExtra: CGFloat = markdownStore.shouldShowFooterIcon ? 22 : 0
        let height = CGFloat(78 + rowCount * 38 + max(0, rowCount - 1) * 4 + (hasSpacer ? 8 : 0)) + docsExtra
        onRequestResize?(NSSize(width: 304, height: min(max(height, 124), 330)))
    }

    // MARK: - Settings UI (Agent Hooks)

    private func buildSettingsUI() {
        settingsContainer.translatesAutoresizingMaskIntoConstraints = false

        configureIconButton(settingsBackButton, symbol: "chevron.left", tooltip: "Back to files (Esc)", action: #selector(handleSettingsBack))

        let title = NSTextField(labelWithString: "Settings")
        title.font = .systemFont(ofSize: 13.5, weight: .semibold)
        title.textColor = .labelColor
        title.translatesAutoresizingMaskIntoConstraints = false

        let subtitle = NSTextField(labelWithString: "Hooks")
        subtitle.font = .systemFont(ofSize: 11, weight: .regular)
        subtitle.textColor = .tertiaryLabelColor
        subtitle.translatesAutoresizingMaskIntoConstraints = false

        let topDivider = makeDivider()

        settingsStack.orientation = .vertical
        settingsStack.spacing = 4
        settingsStack.alignment = .width
        settingsStack.translatesAutoresizingMaskIntoConstraints = false

        let bottomDivider = makeDivider()

        settingsStatusLabel.font = .systemFont(ofSize: 10.5, weight: .medium)
        settingsStatusLabel.textColor = .tertiaryLabelColor
        settingsStatusLabel.translatesAutoresizingMaskIntoConstraints = false

        installAllButton.title = "Install All Hooks"
        installAllButton.bezelStyle = .rounded
        installAllButton.controlSize = .small
        installAllButton.target = self
        installAllButton.action = #selector(handleInstallAllHooks)
        installAllButton.translatesAutoresizingMaskIntoConstraints = false

        settingsContainer.addSubview(settingsBackButton)
        settingsContainer.addSubview(title)
        settingsContainer.addSubview(subtitle)
        settingsContainer.addSubview(topDivider)
        settingsContainer.addSubview(settingsStack)
        settingsContainer.addSubview(bottomDivider)
        settingsContainer.addSubview(settingsStatusLabel)
        settingsContainer.addSubview(installAllButton)

        NSLayoutConstraint.activate([
            settingsBackButton.topAnchor.constraint(equalTo: settingsContainer.topAnchor, constant: 10),
            settingsBackButton.leadingAnchor.constraint(equalTo: settingsContainer.leadingAnchor, constant: 10),
            settingsBackButton.widthAnchor.constraint(equalToConstant: 24),
            settingsBackButton.heightAnchor.constraint(equalToConstant: 24),

            title.leadingAnchor.constraint(equalTo: settingsBackButton.trailingAnchor, constant: 4),
            title.centerYAnchor.constraint(equalTo: settingsBackButton.centerYAnchor),

            subtitle.leadingAnchor.constraint(equalTo: title.trailingAnchor, constant: 7),
            subtitle.centerYAnchor.constraint(equalTo: settingsBackButton.centerYAnchor),

            topDivider.topAnchor.constraint(equalTo: settingsBackButton.bottomAnchor, constant: 8),
            topDivider.leadingAnchor.constraint(equalTo: settingsContainer.leadingAnchor, constant: 10),
            topDivider.trailingAnchor.constraint(equalTo: settingsContainer.trailingAnchor, constant: -10),

            settingsStack.topAnchor.constraint(equalTo: topDivider.bottomAnchor, constant: 8),
            settingsStack.leadingAnchor.constraint(equalTo: settingsContainer.leadingAnchor, constant: 10),
            settingsStack.trailingAnchor.constraint(equalTo: settingsContainer.trailingAnchor, constant: -10),

            bottomDivider.topAnchor.constraint(equalTo: settingsStack.bottomAnchor, constant: 8),
            bottomDivider.leadingAnchor.constraint(equalTo: settingsContainer.leadingAnchor, constant: 10),
            bottomDivider.trailingAnchor.constraint(equalTo: settingsContainer.trailingAnchor, constant: -10),

            settingsStatusLabel.leadingAnchor.constraint(equalTo: settingsContainer.leadingAnchor, constant: 12),
            settingsStatusLabel.centerYAnchor.constraint(equalTo: installAllButton.centerYAnchor),

            installAllButton.topAnchor.constraint(equalTo: bottomDivider.bottomAnchor, constant: 9),
            installAllButton.trailingAnchor.constraint(equalTo: settingsContainer.trailingAnchor, constant: -12),
            installAllButton.bottomAnchor.constraint(equalTo: settingsContainer.bottomAnchor, constant: -10)
        ])
    }

    @objc private func showSettingsMode() {
        mode = .settings
        listContainer.isHidden = true
        editorContainer.isHidden = true
        markdownView.isHidden = true
        settingsContainer.isHidden = false
        settingsStatusLabel.stringValue = ""
        let count = reloadSettingsRows()
        let height = CGFloat(106 + max(1, count) * 38 + 46)
        onRequestResize?(NSSize(width: 320, height: min(max(height, 196), 440)))
    }

    @objc private func handleSettingsBack() {
        showListMode(animated: true)
    }

    @discardableResult
    private func reloadSettingsRows() -> Int {
        settingsStack.arrangedSubviews.forEach {
            settingsStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        let statuses = AgentIntegrations.installedStatuses()
        let direct = statuses.filter { $0.canToggleDirectly }
        let allInstalled = !direct.isEmpty && direct.allSatisfy { $0.isConfigured }

        if allInstalled {
            installAllButton.title = "All Installed"
            installAllButton.isEnabled = false
        } else {
            let missing = direct.filter { !$0.isConfigured }.count
            installAllButton.title = missing == direct.count ? "Install All Hooks" : "Install Missing (\(missing))"
            installAllButton.isEnabled = !direct.isEmpty
        }

        if statuses.isEmpty {
            let empty = NSTextField(labelWithString: "No supported agents detected")
            empty.font = .systemFont(ofSize: 12)
            empty.textColor = .secondaryLabelColor
            empty.alignment = .center
            empty.translatesAutoresizingMaskIntoConstraints = false
            let wrap = NSView()
            wrap.translatesAutoresizingMaskIntoConstraints = false
            wrap.addSubview(empty)
            NSLayoutConstraint.activate([
                wrap.heightAnchor.constraint(equalToConstant: 40),
                empty.centerXAnchor.constraint(equalTo: wrap.centerXAnchor),
                empty.centerYAnchor.constraint(equalTo: wrap.centerYAnchor)
            ])
            settingsStack.addArrangedSubview(wrap)
            return 1
        }

        for status in statuses {
            let row = makeAgentIntegrationRow(status)
            settingsStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: settingsStack.widthAnchor).isActive = true
        }

        // Subtle separator + Markdown Drop toggle (off by default).
        let sep = makeDivider()
        settingsStack.addArrangedSubview(sep)
        sep.widthAnchor.constraint(equalTo: settingsStack.widthAnchor).isActive = true
        let mdRow = makeMarkdownToggleRow()
        settingsStack.addArrangedSubview(mdRow)
        mdRow.widthAnchor.constraint(equalTo: settingsStack.widthAnchor).isActive = true

        return statuses.count
    }

    private func makeMarkdownToggleRow() -> NSView {
        let row = NSView()
        row.wantsLayer = true
        row.layer?.cornerRadius = 7
        row.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.035).cgColor
        row.translatesAutoresizingMaskIntoConstraints = false

        let icon = NSImageView()
        icon.image = DocsIconFactory.makeIcon(size: NSSize(width: 17, height: 17), color: .secondaryLabelColor)
        icon.translatesAutoresizingMaskIntoConstraints = false

        let nameLabel = NSTextField(labelWithString: "Markdown Drop")
        nameLabel.font = .systemFont(ofSize: 12.5, weight: .medium)
        nameLabel.textColor = .labelColor
        nameLabel.translatesAutoresizingMaskIntoConstraints = false

        let subLabel = NSTextField(labelWithString: "Bottom-left docs icon (off by default)")
        subLabel.font = .systemFont(ofSize: 10, weight: .regular)
        subLabel.textColor = .tertiaryLabelColor
        subLabel.translatesAutoresizingMaskIntoConstraints = false

        let toggle = NSSwitch()
        toggle.controlSize = .mini
        toggle.state = markdownStore.isPersistentEnabled ? .on : .off
        toggle.target = self
        toggle.action = #selector(handleToggleMarkdownDrop(_:))
        toggle.translatesAutoresizingMaskIntoConstraints = false

        row.addSubview(icon)
        row.addSubview(nameLabel)
        row.addSubview(subLabel)
        row.addSubview(toggle)

        NSLayoutConstraint.activate([
            row.heightAnchor.constraint(equalToConstant: 36),

            icon.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 9),
            icon.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 18),
            icon.heightAnchor.constraint(equalToConstant: 18),

            nameLabel.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 8),
            nameLabel.topAnchor.constraint(equalTo: row.topAnchor, constant: 4),

            subLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            subLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 0),

            toggle.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -10),
            toggle.centerYAnchor.constraint(equalTo: row.centerYAnchor)
        ])
        return row
    }

    @objc private func handleToggleMarkdownDrop(_ sender: NSSwitch) {
        markdownStore.isPersistentEnabled = (sender.state == .on)
        reloadDocsFooter()
        onPendingChanged?()
    }

    private func makeAgentIntegrationRow(_ status: AgentIntegrationStatus) -> NSView {
        let row = NSView()
        row.wantsLayer = true
        row.layer?.cornerRadius = 7
        row.layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.035).cgColor
        row.translatesAutoresizingMaskIntoConstraints = false

        let icon = NSImageView()
        icon.image = detector.appIcon(for: status.kind, size: NSSize(width: 18, height: 18))
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.translatesAutoresizingMaskIntoConstraints = false

        let nameLabel = NSTextField(labelWithString: status.name)
        nameLabel.font = .systemFont(ofSize: 12.5, weight: .medium)
        nameLabel.textColor = .labelColor
        nameLabel.translatesAutoresizingMaskIntoConstraints = false

        let subLabel = NSTextField(labelWithString: status.subtitle)
        subLabel.font = .systemFont(ofSize: 10, weight: .regular)
        subLabel.textColor = .tertiaryLabelColor
        subLabel.lineBreakMode = .byTruncatingMiddle
        subLabel.translatesAutoresizingMaskIntoConstraints = false

        let dot = NSView()
        dot.wantsLayer = true
        dot.layer?.cornerRadius = 3
        dot.layer?.backgroundColor = (status.isConfigured ? NSColor.systemGreen : NSColor.tertiaryLabelColor.withAlphaComponent(0.45)).cgColor
        dot.translatesAutoresizingMaskIntoConstraints = false

        row.addSubview(icon)
        row.addSubview(nameLabel)
        row.addSubview(subLabel)
        row.addSubview(dot)

        var trailingTarget: NSLayoutXAxisAnchor = row.trailingAnchor
        var trailingConst: CGFloat = -76

        if status.canToggleDirectly {
            let btn = NSButton(
                title: status.isConfigured ? "Remove" : "Install",
                target: self,
                action: #selector(handleToggleSingleAgent(_:))
            )
            btn.bezelStyle = .rounded
            btn.controlSize = .mini
            btn.identifier = NSUserInterfaceItemIdentifier("\(status.id):\(status.isConfigured ? "remove" : "install")")
            btn.translatesAutoresizingMaskIntoConstraints = false
            row.addSubview(btn)
            NSLayoutConstraint.activate([
                btn.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -8),
                btn.centerYAnchor.constraint(equalTo: row.centerYAnchor),
                btn.widthAnchor.constraint(equalToConstant: 60)
            ])
            trailingTarget = btn.leadingAnchor
            trailingConst = -8
        }

        NSLayoutConstraint.activate([
            row.heightAnchor.constraint(equalToConstant: 36),

            icon.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 9),
            icon.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 18),
            icon.heightAnchor.constraint(equalToConstant: 18),

            nameLabel.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 8),
            nameLabel.topAnchor.constraint(equalTo: row.topAnchor, constant: 4),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: dot.leadingAnchor, constant: -8),

            subLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            subLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 0),
            subLabel.trailingAnchor.constraint(lessThanOrEqualTo: dot.leadingAnchor, constant: -8),

            dot.trailingAnchor.constraint(equalTo: trailingTarget, constant: trailingConst),
            dot.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            dot.widthAnchor.constraint(equalToConstant: 6),
            dot.heightAnchor.constraint(equalToConstant: 6)
        ])

        return row
    }

    @objc private func handleInstallAllHooks() {
        do {
            try AgentIntegrations.installAll()
            reloadSettingsRows()
            settingsStatusLabel.stringValue = "Installed"
            settingsStatusLabel.textColor = .systemGreen
        } catch {
            showErrorAlert(title: "Hook install failed", message: error.localizedDescription)
        }
    }

    @objc private func handleToggleSingleAgent(_ sender: NSButton) {
        guard let raw = sender.identifier?.rawValue else { return }
        let parts = raw.split(separator: ":")
        guard parts.count == 2 else { return }
        let id = String(parts[0])
        let action = String(parts[1])
        do {
            if action == "install" {
                try AgentIntegrations.install(id: id)
                settingsStatusLabel.stringValue = "Installed"
                settingsStatusLabel.textColor = .systemGreen
            } else {
                try AgentIntegrations.remove(id: id)
                settingsStatusLabel.stringValue = "Removed"
                settingsStatusLabel.textColor = .secondaryLabelColor
            }
            reloadSettingsRows()
        } catch {
            showErrorAlert(title: "Couldn't update \(id)", message: error.localizedDescription)
        }
    }

    // MARK: - Create & Open Editor

    private func createAndOpen(kind: EnvFileKind) {
        guard let project = currentProject else { return }
        let sourceURL: URL? = (kind == .envExample) ? EnvSuggestions.templateSource(for: files)?.url : nil
        do {
            let url = try EnvParser.createFile(kind: kind, in: project.url, from: sourceURL)
            files = EnvParser.inspectDirectory(project.url)
            if let info = files.first(where: { $0.url == url }) {
                openEditor(for: info)
            }
        } catch {
            showErrorAlert(title: "Couldn't create \(kind.filename)", message: error.localizedDescription)
        }
    }

    private func openEditor(for info: EnvFileInfo, focusKey: String? = nil) {
        do {
            var doc = try EnvParser.load(url: info.url, kind: info.kind)
            // Ensure any requested keys missing from the file appear immediately so the user can fill them.
            let projPath = doc.url.deletingLastPathComponent().path
            let pending = requestStore.pendingForFile(projectPath: projPath, fileName: info.kind.filename)
            let existingKeys = doc.existingKeys()
            var focusLineIdx: Int?
            for req in pending where !existingKeys.contains(req.key) {
                let entry = EnvEntry(key: req.key, value: "", isDirty: true)
                doc.lines.insert(RawEnvLine(raw: "", kind: .entry(entry)), at: 0)
            }
            if let fk = focusKey {
                focusLineIdx = doc.entryIndices.first {
                    if case .entry(let e) = doc.lines[$0].kind {
                        return e.key.trimmingCharacters(in: .whitespaces) == fk
                    }
                    return false
                }
            }

            self.document = doc
            self.isDirty = !pending.filter({ !existingKeys.contains($0.key) }).isEmpty
            self.filterText = ""
            self.searchField.stringValue = ""
            self.valuesMasked = info.kind.isSecretByDefault

            editorTitleLabel.stringValue = info.kind.filename
            editorSubtitleLabel.stringValue = currentProject?.name ?? ""
            updateMaskButton()
            updateDirtyUI()
            updateSyncButton()

            let showSearch = doc.entries.count > 6
            searchField.isHidden = !showSearch
            searchHeightConstraint?.constant = showSearch ? 24 : 0

            rebuildEditorRows(focusLineIndex: focusLineIdx)

            mode = .editor
            listContainer.isHidden = true
            settingsContainer.isHidden = true
            editorContainer.isHidden = false

            let extraGuideHeight = pending.filter { expandedGuideKeys.contains($0.key) }.count * 46
            let targetHeight: CGFloat = min(max(CGFloat(155 + doc.entries.count * 32 + extraGuideHeight), 240), 440)
            onRequestResize?(NSSize(width: 480, height: targetHeight))

            // If file is completely empty, immediately add one ready-to-type row
            if doc.entries.isEmpty {
                handleAddRow()
            }
        } catch {
            showErrorAlert(title: "Couldn't open \(info.kind.filename)", message: error.localizedDescription)
        }
    }

    private func rebuildEditorRows(focusLineIndex: Int? = nil) {
        editorStack.arrangedSubviews.forEach {
            editorStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        editorRowViews.removeAll()

        guard let doc = document else { return }
        let query = filterText.trimmingCharacters(in: .whitespaces).lowercased()
        let projPath = doc.url.deletingLastPathComponent().path

        var focusRow: EnvKeyValueRowView?
        for lineIdx in doc.entryIndices {
            guard case .entry(let entry) = doc.lines[lineIdx].kind else { continue }
            if !query.isEmpty && !entry.key.lowercased().contains(query) && !entry.value.lowercased().contains(query) {
                continue
            }
            let trimmedKey = entry.key.trimmingCharacters(in: .whitespaces)
            let req = requestStore.request(for: projPath, fileName: doc.kind.filename, key: trimmedKey)
            let expanded = req != nil && expandedGuideKeys.contains(trimmedKey)

            let row = EnvKeyValueRowView(
                lineIndex: lineIdx,
                key: entry.key,
                value: entry.value,
                masked: valuesMasked,
                keyRequest: req,
                guideExpanded: expanded
            )
            row.onChange = { [weak self] idx, key, value in
                guard let self = self else { return }
                self.document?.updateEntry(atLineIndex: idx, key: key, value: value)
                if !self.isDirty {
                    self.isDirty = true
                    self.updateDirtyUI()
                }
            }
            row.onDelete = { [weak self] idx in
                guard let self = self else { return }
                self.document?.removeLine(at: idx)
                self.isDirty = true
                self.updateDirtyUI()
                self.rebuildEditorRows()
            }
            row.onToggleGuide = { [weak self] key, _ in
                guard let self = self else { return }
                if self.expandedGuideKeys.contains(key) {
                    self.expandedGuideKeys.remove(key)
                } else {
                    self.expandedGuideKeys.insert(key)
                }
                self.rebuildEditorRows()
            }
            row.onLaunchGuideLink = { [weak self] request in
                self?.onStartGuide?(request)
            }
            editorStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: editorStack.widthAnchor).isActive = true
            editorRowViews.append(row)
            if focusLineIndex == lineIdx {
                focusRow = row
            }
        }

        if let focusRow = focusRow {
            editorContentView.layoutSubtreeIfNeeded()
            let rect = focusRow.convert(focusRow.bounds, to: editorContentView)
            editorContentView.scrollToVisible(rect)
            focusRow.focusKey()
        }
    }

    private func updateDirtyUI() {
        saveButton.isEnabled = isDirty
        statusLabel.stringValue = isDirty ? "Unsaved" : ""
        statusLabel.textColor = isDirty ? .systemOrange : .tertiaryLabelColor
    }

    private func updateMaskButton() {
        let symbol = valuesMasked ? "eye.slash" : "eye"
        maskButton.image = NSImage(systemSymbolName: symbol, accessibilityDescription: valuesMasked ? "Show values" : "Hide values")
        maskButton.contentTintColor = valuesMasked ? .secondaryLabelColor : .controlAccentColor
    }

    private func updateSyncButton() {
        guard let doc = document, doc.kind == .envExample,
              let src = EnvSuggestions.templateSource(for: files),
              let srcDoc = try? EnvParser.load(url: src.url, kind: src.kind) else {
            syncButton.isHidden = true
            return
        }
        var copy = doc
        let existing = copy.existingKeys()
        let missing = srcDoc.entries.filter {
            let k = $0.key.trimmingCharacters(in: .whitespaces)
            return !k.isEmpty && !existing.contains(k)
        }
        if missing.isEmpty {
            syncButton.isHidden = true
        } else {
            syncButton.title = "+\(missing.count) from \(src.kind.filename)"
            syncButton.isHidden = false
        }
    }

    // MARK: - Actions

    @objc private func handleBack() {
        if isDirty {
            let alert = NSAlert()
            alert.messageText = "Save changes to \(document?.kind.filename ?? "file")?"
            alert.informativeText = "Your edits haven't been saved yet."
            alert.addButton(withTitle: "Save")
            alert.addButton(withTitle: "Discard")
            alert.addButton(withTitle: "Cancel")
            let response = alert.runModal()
            if response == .alertFirstButtonReturn {
                saveCurrentDocument()
            } else if response == .alertThirdButtonReturn {
                return
            }
        }
        isDirty = false
        document = nil
        reloadFiles()
        showListMode(animated: true)
    }

    @objc private func handleAddRow() {
        guard var doc = document else { return }
        let newLineIdx = doc.appendEntry(key: "", value: "")
        self.document = doc
        isDirty = true
        updateDirtyUI()
        if !filterText.isEmpty {
            filterText = ""
            searchField.stringValue = ""
        }
        rebuildEditorRows(focusLineIndex: newLineIdx)
    }

    @objc private func handleSaveButton() {
        saveCurrentDocument()
    }

    private func saveCurrentDocument() {
        guard let doc = document else { return }
        do {
            try EnvParser.save(doc)
            let resolved = requestStore.resolveFilledEntries(in: doc)
            if !resolved.isEmpty {
                expandedGuideKeys.removeAll()
                onPendingChanged?()
                rebuildEditorRows()
            }
            isDirty = false
            saveButton.isEnabled = false
            statusLabel.stringValue = "Saved"
            statusLabel.textColor = .systemGreen
            updateSyncButton()
            files = EnvParser.inspectDirectory(doc.url.deletingLastPathComponent())
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                guard let self = self, !self.isDirty else { return }
                self.statusLabel.stringValue = ""
            }
        } catch {
            showErrorAlert(title: "Couldn't save \(doc.kind.filename)", message: error.localizedDescription)
        }
    }

    @objc private func toggleMask() {
        valuesMasked.toggle()
        updateMaskButton()
        for row in editorRowViews {
            row.isMasked = valuesMasked
        }
    }

    @objc private func handleSyncMissingKeys() {
        guard var doc = document,
              let src = EnvSuggestions.templateSource(for: files),
              let srcDoc = try? EnvParser.load(url: src.url, kind: src.kind) else { return }
        let added = EnvParser.syncMissingKeys(from: srcDoc, into: &doc)
        if added > 0 {
            self.document = doc
            isDirty = true
            updateDirtyUI()
            syncButton.isHidden = true
            rebuildEditorRows()
        }
    }

    func controlTextDidChange(_ obj: Notification) {
        if let sf = obj.object as? NSSearchField, sf === searchField {
            filterText = sf.stringValue
            rebuildEditorRows()
        }
    }

    @objc private func handleRefresh() {
        onRefreshRequested?()
    }

    @objc private func showOpenAppsMenu() {
        let menu = NSMenu()
        let openEntries = detector.openApps()
        let menuWidth: CGFloat = 236

        if openEntries.isEmpty {
            let emptyItem = NSMenuItem(title: "No supported apps open", action: nil, keyEquivalent: "")
            emptyItem.isEnabled = false
            menu.addItem(emptyItem)
        } else {
            for entry in openEntries {
                let isSelected: Bool
                if let cur = currentProject, let proj = entry.project {
                    isSelected = (cur.source == entry.kind && cur.path.lowercased() == proj.path.lowercased())
                } else {
                    isSelected = false
                }
                let item = NSMenuItem(title: entry.displayName, action: nil, keyEquivalent: "")
                let itemView = OpenAppMenuItemView(
                    icon: detector.appIcon(for: entry.kind, size: NSSize(width: 16, height: 16)),
                    appName: entry.displayName,
                    projectName: entry.project?.name ?? "No project",
                    isSelected: isSelected,
                    isEnabled: entry.project != nil,
                    width: menuWidth
                )
                itemView.onSelect = { [weak self] in
                    guard let self = self, let proj = entry.project else { return }
                    self.currentProject = proj
                    self.selectedFileKind = nil
                    self.reloadFiles()
                    self.showListMode(animated: true)
                }
                item.view = itemView
                item.isEnabled = (entry.project != nil)
                menu.addItem(item)
            }
        }

        let xOffset = sourceAppButton.bounds.width - menuWidth
        menu.popUp(positioning: nil, at: NSPoint(x: xOffset, y: sourceAppButton.bounds.height + 6), in: sourceAppButton)
    }

    @objc private func showProjectMenu() {
        let menu = NSMenu()

        // Switch between worktree & main repo if available
        if let project = currentProject, let alt = project.alternateRoot {
            let label = project.alternateLabel ?? "Alternate root"
            let item = NSMenuItem(title: "Switch to \(label)", action: #selector(switchToAlternateRoot), keyEquivalent: "")
            item.target = self
            item.representedObject = alt
            menu.addItem(item)
        }

        if let project = currentProject {
            let openItem = NSMenuItem(title: "Reveal in Finder", action: #selector(revealInFinder), keyEquivalent: "")
            openItem.target = self
            menu.addItem(openItem)

            let copyItem = NSMenuItem(title: "Copy Path", action: #selector(copyProjectPath), keyEquivalent: "")
            copyItem.target = self
            menu.addItem(copyItem)
            _ = project
            menu.addItem(.separator())
        }

        let recents = detector.recentProjects()
        if !recents.isEmpty {
            let header = NSMenuItem(title: "Recent Projects", action: nil, keyEquivalent: "")
            header.isEnabled = false
            menu.addItem(header)

            for proj in recents {
                let item = NSMenuItem(title: proj.name, action: #selector(selectRecentProject(_:)), keyEquivalent: "")
                item.image = detector.appIcon(for: proj.source, size: NSSize(width: 15, height: 15))
                item.target = self
                item.representedObject = proj
                if proj.path == currentProject?.path {
                    item.state = .on
                }
                menu.addItem(item)
            }
            menu.addItem(.separator())
        }

        let chooseItem = NSMenuItem(title: "Choose Folder…", action: #selector(chooseFolder), keyEquivalent: "")
        chooseItem.target = self
        menu.addItem(chooseItem)

        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: projectButton.bounds.height + 4), in: projectButton)
    }

    @objc private func showMoreMenu() {
        let menu = NSMenu()

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(showSettingsMode), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)
        menu.addItem(.separator())

        let launchItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launchItem.target = self
        if #available(macOS 13.0, *) {
            launchItem.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
        }
        menu.addItem(launchItem)

        if currentProject != nil {
            let revealItem = NSMenuItem(title: "Reveal Folder in Finder", action: #selector(revealInFinder), keyEquivalent: "")
            revealItem.target = self
            menu.addItem(revealItem)
        }

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit keasy", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        menu.popUp(positioning: nil, at: NSPoint(x: moreButton.bounds.width - 140, y: moreButton.bounds.height + 4), in: moreButton)
    }

    @objc private func switchToAlternateRoot() {
        guard let project = currentProject, let alt = project.alternateRoot else { return }
        let switched = DetectedProject(
            path: alt,
            name: project.name,
            source: project.source,
            detail: project.detail,
            alternateRoot: project.path,
            alternateLabel: project.alternateLabel == "Worktree" ? "Main repo" : "Worktree"
        )
        currentProject = switched
        reloadFiles()
        showListMode(animated: true)
    }

    @objc private func selectRecentProject(_ sender: NSMenuItem) {
        guard let proj = sender.representedObject as? DetectedProject else { return }
        currentProject = proj
        selectedFileKind = nil
        reloadFiles()
        showListMode(animated: true)
    }

    @objc private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Select Project"
        if panel.runModal() == .OK, let url = panel.url {
            currentProject = DetectedProject(
                path: url.path,
                name: url.lastPathComponent,
                source: .manual,
                detail: nil,
                alternateRoot: nil,
                alternateLabel: nil
            )
            selectedFileKind = nil
            reloadFiles()
            showListMode(animated: true)
        }
    }

    @objc private func revealInFinder() {
        guard let project = currentProject else { return }
        NSWorkspace.shared.activateFileViewerSelecting([project.url])
    }

    @objc private func copyProjectPath() {
        guard let project = currentProject else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(project.path, forType: .string)
    }

    @objc private func toggleLaunchAtLogin() {
        if #available(macOS 13.0, *) {
            do {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                } else {
                    try SMAppService.mainApp.register()
                }
            } catch {
                showErrorAlert(title: "Login item error", message: error.localizedDescription)
            }
        }
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    // MARK: - Helpers

    private func configureIconButton(_ button: NSButton, symbol: String, tooltip: String, action: Selector) {
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tooltip)
        button.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
        button.isBordered = false
        button.contentTintColor = .secondaryLabelColor
        button.toolTip = tooltip
        button.target = self
        button.action = action
        button.translatesAutoresizingMaskIntoConstraints = false
    }

    private func makeDivider() -> NSView {
        let line = NSView()
        line.wantsLayer = true
        line.layer?.backgroundColor = NSColor.separatorColor.cgColor
        line.translatesAutoresizingMaskIntoConstraints = false
        line.heightAnchor.constraint(equalToConstant: 0.5).isActive = true
        return line
    }

    private func showErrorAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.runModal()
    }
}
