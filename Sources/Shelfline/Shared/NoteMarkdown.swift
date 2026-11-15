import AppKit

/// 把便签里的轻量 Markdown 渲染成卡片可显示的富文本。
/// 只处理卡片预览需要的语法，编辑时仍然使用纯文本。
enum NoteMarkdown {
    static func render(
        _ text: String,
        font: NSFont = DesignTokens.Typography.cardBody,
        color: NSColor,
        secondaryColor: NSColor? = nil
    ) -> NSAttributedString {
        let secondary = secondaryColor ?? color.withAlphaComponent(0.62)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 4
        paragraph.paragraphSpacing = 3

        let lines = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")
        let output = NSMutableAttributedString()

        for (index, line) in lines.enumerated() {
            let rendered = renderLine(line, font: font, color: color, secondary: secondary)
            output.append(rendered)
            if index < lines.count - 1 {
                output.append(NSAttributedString(string: "\n", attributes: [
                    .font: font,
                    .foregroundColor: color
                ]))
            }
        }

        let fullRange = NSRange(location: 0, length: output.length)
        output.addAttributes([.paragraphStyle: paragraph, .foregroundColor: color], range: fullRange)
        return output
    }

    private static func renderLine(
        _ line: String,
        font: NSFont,
        color: NSColor,
        secondary: NSColor
    ) -> NSAttributedString {
        let headingLevel = headingLevel(of: line)
        if headingLevel > 0 {
            let content = String(line.dropFirst(headingLevel)).trimmingCharacters(in: .whitespaces)
            let size = font.pointSize + [0, 3.5, 2.0, 1.0][min(headingLevel, 3)]
            let headingFont = NSFont.systemFont(ofSize: size, weight: .bold)
            return inline(content, base: headingFont, color: color, secondary: secondary)
        }

        if line.hasPrefix("> ") {
            let content = String(line.dropFirst(2))
            let italic = italicFont(font)
            let rendered = NSMutableAttributedString(attributedString: inline(
                content,
                base: italic,
                color: secondary,
                secondary: secondary
            ))
            rendered.insert(NSAttributedString(string: "│  ", attributes: [
                .font: font,
                .foregroundColor: secondary.withAlphaComponent(0.55)
            ]), at: 0)
            return rendered
        }

        if let checkbox = checkboxPrefix(of: line) {
            let content = line.dropFirst(checkbox.prefixLength)
            let rendered = NSMutableAttributedString(attributedString: inline(
                String(content),
                base: font,
                color: checkbox.isDone ? secondary : color,
                secondary: secondary
            ))
            let marker = checkbox.isDone ? "☑  " : "☐  "
            rendered.insert(NSAttributedString(string: marker, attributes: [
                .font: NSFont.systemFont(ofSize: font.pointSize + 1, weight: .medium),
                .foregroundColor: checkbox.isDone ? secondary : color
            ]), at: 0)
            if checkbox.isDone {
                rendered.addAttribute(
                    .strikethroughStyle,
                    value: NSUnderlineStyle.single.rawValue,
                    range: NSRange(location: marker.utf16.count, length: rendered.length - marker.utf16.count)
                )
            }
            return rendered
        }

        if isBullet(line) {
            let content = String(line.dropFirst(2))
            let rendered = NSMutableAttributedString(attributedString: inline(
                content,
                base: font,
                color: color,
                secondary: secondary
            ))
            rendered.insert(NSAttributedString(string: "•  ", attributes: [
                .font: font,
                .foregroundColor: secondary
            ]), at: 0)
            return rendered
        }

        if let (marker, content) = orderedPrefix(of: line) {
            let rendered = NSMutableAttributedString(attributedString: inline(
                content,
                base: font,
                color: color,
                secondary: secondary
            ))
            rendered.insert(NSAttributedString(string: "\(marker)  ", attributes: [
                .font: font,
                .foregroundColor: secondary
            ]), at: 0)
            return rendered
        }

        return inline(line, base: font, color: color, secondary: secondary)
    }

    private static func headingLevel(of line: String) -> Int {
        var count = 0
        for character in line {
            guard character == "#", count < 3 else { break }
            count += 1
        }
        guard count > 0, line.dropFirst(count).first == " " else { return 0 }
        return count
    }

    private static func isBullet(_ line: String) -> Bool {
        ["- ", "* ", "+ "].contains { line.hasPrefix($0) }
    }

    private static func checkboxPrefix(of line: String) -> (prefixLength: Int, isDone: Bool)? {
        for (prefix, done) in [("- [ ] ", false), ("- [x] ", true), ("- [X] ", true)] {
            if line.hasPrefix(prefix) {
                return (prefix.count, done)
            }
        }
        return nil
    }

    private static func orderedPrefix(of line: String) -> (String, String)? {
        guard let match = line.range(of: #"^\d{1,2}[.)] "#, options: .regularExpression) else { return nil }
        let marker = String(line[match].dropLast())
        return (marker, String(line[match.upperBound...]))
    }

    private struct Token {
        let range: NSRange
        let content: NSRange
        let attributes: [NSAttributedString.Key: Any]
    }

    private static func inline(
        _ text: String,
        base: NSFont,
        color: NSColor,
        secondary: NSColor
    ) -> NSAttributedString {
        guard !text.isEmpty else { return NSAttributedString() }
        let source = text as NSString
        let full = NSRange(location: 0, length: source.length)
        var tokens: [Token] = []
        var occupied = [NSRange]()

        func add(pattern: String, options: NSRegularExpression.Options = [], attributes: [NSAttributedString.Key: Any]) {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return }
            for match in regex.matches(in: text, range: full) where match.numberOfRanges > 1 {
                let content = match.range(at: 1)
                guard content.location != NSNotFound,
                      !occupied.contains(where: { NSIntersectionRange($0, match.range).length > 0 }) else { continue }
                occupied.append(match.range)
                tokens.append(Token(range: match.range, content: content, attributes: attributes))
            }
        }

        add(
            pattern: "`([^`\\n]+)`",
            attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: base.pointSize - 0.5, weight: .regular),
                .foregroundColor: color,
                .backgroundColor: color.withAlphaComponent(0.09)
            ]
        )
        add(
            pattern: "\\*\\*([^*\\n]+)\\*\\*",
            attributes: [.font: boldFont(base)]
        )
        add(
            pattern: "~~([^~\\n]+)~~",
            attributes: [
                .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                .foregroundColor: secondary
            ]
        )
        add(
            pattern: "(?<![*_\\w])\\*([^*\\n]+)\\*(?![*_])",
            attributes: [.font: italicFont(base)]
        )
        add(
            pattern: "(?<![*_\\w])_([^_\\n]+)_(?![*_])",
            attributes: [.font: italicFont(base)]
        )

        tokens.sort { $0.range.location < $1.range.location }

        let output = NSMutableAttributedString()
        let baseAttributes: [NSAttributedString.Key: Any] = [.font: base, .foregroundColor: color]
        var cursor = 0
        for token in tokens {
            if token.range.location > cursor {
                let plain = NSRange(location: cursor, length: token.range.location - cursor)
                output.append(NSAttributedString(string: source.substring(with: plain), attributes: baseAttributes))
            }
            var attributes = baseAttributes
            token.attributes.forEach { attributes[$0.key] = $0.value }
            output.append(NSAttributedString(string: source.substring(with: token.content), attributes: attributes))
            cursor = token.range.upperBound
        }
        if cursor < source.length {
            output.append(NSAttributedString(
                string: source.substring(from: cursor),
                attributes: baseAttributes
            ))
        }
        return output
    }

    private static func boldFont(_ font: NSFont) -> NSFont {
        NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
    }

    private static func italicFont(_ font: NSFont) -> NSFont {
        NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
    }
}
