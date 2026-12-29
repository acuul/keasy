import Foundation

enum EnvParser {
    static func inspectDirectory(_ dirURL: URL) -> [EnvFileInfo] {
        let fm = FileManager.default
        return EnvFileKind.allCases
            .sorted { $0.sortOrder < $1.sortOrder }
            .map { kind in
                let fileURL = dirURL.appendingPathComponent(kind.filename)
                let exists = fm.fileExists(atPath: fileURL.path)
                let count = exists ? countKeys(in: fileURL) : 0
                return EnvFileInfo(kind: kind, url: fileURL, exists: exists, keyCount: count)
            }
    }

    static func countKeys(in url: URL) -> Int {
        guard let content = try? String(contentsOf: url, encoding: .utf8) else { return 0 }
        var count = 0
        content.enumerateLines { line, _ in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { return }
            let body = trimmed.hasPrefix("export ") ? String(trimmed.dropFirst(7)).trimmingCharacters(in: .whitespaces) : trimmed
            if let eq = body.firstIndex(of: "="), eq > body.startIndex {
                count += 1
            }
        }
        return count
    }

    static func load(url: URL, kind: EnvFileKind) throws -> EnvDocument {
        let fm = FileManager.default
        let attrs = try? fm.attributesOfItem(atPath: url.path)
        let perms = (attrs?[.posixPermissions] as? NSNumber)?.intValue
        let content = try String(contentsOf: url, encoding: .utf8)
        let hadTrailingNewline = content.hasSuffix("\n")

        var rawLines = content.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "\n" }).map { String($0) }
        if hadTrailingNewline, let last = rawLines.last, last.isEmpty {
            rawLines.removeLast()
        }

        let lines: [RawEnvLine] = rawLines.map { line in
            // Strip CR if CRLF file
            let clean = line.hasSuffix("\r") ? String(line.dropLast()) : line
            return RawEnvLine(raw: clean, kind: parseLine(clean))
        }

        return EnvDocument(
            url: url,
            kind: kind,
            lines: lines,
            hadTrailingNewline: hadTrailingNewline || lines.isEmpty,
            originalPermissions: perms
        )
    }

    static func save(_ doc: EnvDocument) throws {
        var rendered = doc.lines.map { line -> String in
            switch line.kind {
            case .blank, .comment:
                return line.raw
            case .entry(let entry):
                let trimmedKey = entry.key.trimmingCharacters(in: .whitespaces)
                if trimmedKey.isEmpty {
                    return ""
                }
                if !entry.isDirty && !line.raw.isEmpty {
                    return line.raw
                }
                return formatEntry(entry)
            }
        }
        // Drop empty trailing lines added by blank new rows
        while rendered.last == "" && doc.lines.count > rendered.count {
            rendered.removeLast()
        }
        var output = rendered.joined(separator: "\n")
        if doc.hadTrailingNewline && !output.isEmpty {
            output.append("\n")
        } else if output.isEmpty {
            output = ""
        }

        let data = Data(output.utf8)
        try data.write(to: doc.url, options: .atomic)

        if let perms = doc.originalPermissions {
            try? FileManager.default.setAttributes([.posixPermissions: perms], ofItemAtPath: doc.url.path)
        } else if doc.kind.isSecretByDefault {
            // Default secret files (.env / .env.local) to owner read/write only.
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: doc.url.path)
        }
    }

    static func createFile(kind: EnvFileKind, in dirURL: URL, from sourceURL: URL? = nil) throws -> URL {
        let targetURL = dirURL.appendingPathComponent(kind.filename)
        if FileManager.default.fileExists(atPath: targetURL.path) {
            return targetURL
        }

        var content = ""
        if kind == .envExample, let sourceURL = sourceURL,
           let sourceDoc = try? load(url: sourceURL, kind: .envLocal) {
            content = buildExampleContent(from: sourceDoc)
        }

        try Data(content.utf8).write(to: targetURL, options: .atomic)
        let perms = kind.isSecretByDefault ? 0o600 : 0o644
        try? FileManager.default.setAttributes([.posixPermissions: perms], ofItemAtPath: targetURL.path)
        return targetURL
    }

    /// Merges keys from `sourceDoc` that are missing in `targetDoc` with empty values.
    /// Returns how many new keys were added.
    static func syncMissingKeys(from sourceDoc: EnvDocument, into targetDoc: inout EnvDocument) -> Int {
        var existing = targetDoc.existingKeys()
        var added = 0
        for entry in sourceDoc.entries {
            let key = entry.key.trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty, !existing.contains(key) else { continue }
            existing.insert(key)
            let newEntry = EnvEntry(key: key, value: "", hasExportPrefix: entry.hasExportPrefix, isDirty: true)
            targetDoc.lines.append(RawEnvLine(raw: "", kind: .entry(newEntry)))
            added += 1
        }
        return added
    }

    static func buildExampleContent(from sourceDoc: EnvDocument) -> String {
        var out: [String] = []
        for line in sourceDoc.lines {
            switch line.kind {
            case .blank:
                out.append("")
            case .comment:
                out.append(line.raw)
            case .entry(let entry):
                let key = entry.key.trimmingCharacters(in: .whitespaces)
                guard !key.isEmpty else { continue }
                let prefix = entry.hasExportPrefix ? "export " : ""
                out.append("\(prefix)\(key)=")
            }
        }
        if out.isEmpty { return "" }
        return out.joined(separator: "\n") + "\n"
    }

    // MARK: - Line Parsing & Formatting

    private static func parseLine(_ raw: String) -> EnvLineKind {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return .blank }
        if trimmed.hasPrefix("#") { return .comment(raw) }

        var body = trimmed
        var hasExport = false
        if body.hasPrefix("export ") {
            hasExport = true
            body = String(body.dropFirst(7)).trimmingCharacters(in: .whitespaces)
        }

        guard let eqIndex = body.firstIndex(of: "="), eqIndex > body.startIndex else {
            return .comment(raw)
        }

        let key = String(body[..<eqIndex]).trimmingCharacters(in: .whitespaces)
        let afterEq = String(body[body.index(after: eqIndex)...])
        let (value, quoteStyle, inlineComment) = parseValue(afterEq)

        return .entry(EnvEntry(
            key: key,
            value: value,
            hasExportPrefix: hasExport,
            quoteStyle: quoteStyle,
            inlineComment: inlineComment,
            isDirty: false
        ))
    }

    private static func parseValue(_ rawValue: String) -> (String, EnvEntry.QuoteStyle, String?) {
        let trimmed = rawValue.trimmingCharacters(in: .whitespaces)
        guard let first = trimmed.first else {
            return ("", .none, nil)
        }

        if first == "\"" || first == "'" {
            let quote = first
            let style: EnvEntry.QuoteStyle = quote == "\"" ? .double : .single
            var chars = trimmed.dropFirst().makeIterator()
            var result = ""
            var closed = false
            var remainder = ""

            while let ch = chars.next() {
                if style == .double && ch == "\\" {
                    if let next = chars.next() {
                        switch next {
                        case "n": result.append("\n")
                        case "r": result.append("\r")
                        case "t": result.append("\t")
                        case "\"": result.append("\"")
                        case "\\": result.append("\\")
                        default:
                            result.append("\\")
                            result.append(next)
                        }
                    } else {
                        result.append("\\")
                    }
                } else if ch == quote {
                    closed = true
                    while let r = chars.next() { remainder.append(r) }
                    break
                } else {
                    result.append(ch)
                }
            }

            if closed {
                let remTrimmed = remainder.trimmingCharacters(in: .whitespaces)
                let comment = remTrimmed.hasPrefix("#") ? remTrimmed : nil
                return (result, style, comment)
            }
            return (trimmed, .none, nil)
        }

        // Unquoted: inline comment starts at whitespace followed by '#'
        var prevWasSpace = false
        for idx in trimmed.indices {
            let ch = trimmed[idx]
            if ch == "#" && prevWasSpace {
                let val = String(trimmed[..<idx]).trimmingCharacters(in: .whitespaces)
                let comment = String(trimmed[idx...]).trimmingCharacters(in: .whitespaces)
                return (val, .none, comment)
            }
            prevWasSpace = (ch == " " || ch == "\t")
        }

        return (trimmed, .none, nil)
    }

    private static func formatEntry(_ entry: EnvEntry) -> String {
        let prefix = entry.hasExportPrefix ? "export " : ""
        let key = entry.key.trimmingCharacters(in: .whitespaces)
        let val = entry.value

        var style = entry.quoteStyle
        if style == .none {
            let needsQuotes = val.contains("\n") || val.contains("#") || val.contains("\"")
                || val.contains("'") || val.hasPrefix(" ") || val.hasSuffix(" ")
            if needsQuotes {
                style = .double
            }
        }

        let formattedVal: String
        switch style {
        case .none:
            formattedVal = val
        case .single:
            if val.contains("'") {
                formattedVal = "\"" + escapeDouble(val) + "\""
            } else {
                formattedVal = "'\(val)'"
            }
        case .double:
            formattedVal = "\"" + escapeDouble(val) + "\""
        }

        if let comment = entry.inlineComment, !comment.isEmpty {
            return "\(prefix)\(key)=\(formattedVal) \(comment)"
        }
        return "\(prefix)\(key)=\(formattedVal)"
    }

    private static func escapeDouble(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
            .replacingOccurrences(of: "\t", with: "\\t")
    }
}
