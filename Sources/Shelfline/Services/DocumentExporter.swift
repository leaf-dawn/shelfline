import Foundation

enum DocumentFormat: String, CaseIterable {
    case txt
    case docx

    var displayName: String { rawValue.uppercased() }
}

enum DocumentExporterError: LocalizedError {
    case packagingFailed

    var errorDescription: String? { "DOCX 打包失败，请稍后重试。" }
}

enum DocumentExporter {
    static func export(items: [ShelfItem], format: DocumentFormat, to url: URL) throws {
        switch format {
        case .txt:
            try text(for: items).write(to: url, atomically: true, encoding: .utf8)
        case .docx:
            try exportDOCX(items: items, to: url)
        }
    }

    static func text(for items: [ShelfItem]) -> String {
        let formatter = ISO8601DateFormatter()
        return items.map { item in
            let metadata = [item.group, item.tagList.isEmpty ? nil : item.tagList.joined(separator: "、")]
                .compactMap { $0 }.joined(separator: " · ")
            return [
                item.title,
                "类型：\(item.kind.rawValue)    日期：\(formatter.string(from: item.createdAt))",
                metadata.isEmpty ? nil : "分类：\(metadata)",
                item.text ?? item.todoText.ifEmpty(item.path ?? "")
            ].compactMap { $0 }.joined(separator: "\n")
        }.joined(separator: "\n\n--------------------\n\n")
    }

    private static func exportDOCX(items: [ShelfItem], to url: URL) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ShelflineDOCX-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory.appendingPathComponent("_rels"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: directory.appendingPathComponent("word"), withIntermediateDirectories: true)
        let contentTypes = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>
        """
        let relationships = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>
        """
        let paragraphs = items.map { item in
            let text = item.text ?? item.todoText.ifEmpty(item.path ?? "")
            return "<w:p><w:r><w:t xml:space=\"preserve\">\(escapeXML("\(item.title)\n\(text)"))</w:t></w:r></w:p>"
        }.joined()
        let document = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>\(paragraphs)</w:body></w:document>
        """
        try contentTypes.write(to: directory.appendingPathComponent("[Content_Types].xml"), atomically: true, encoding: .utf8)
        try relationships.write(to: directory.appendingPathComponent("_rels/.rels"), atomically: true, encoding: .utf8)
        try document.write(to: directory.appendingPathComponent("word/document.xml"), atomically: true, encoding: .utf8)
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        process.arguments = ["-q", "-r", url.path, "."]
        process.currentDirectoryURL = directory
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw DocumentExporterError.packagingFailed }
    }

    private static func escapeXML(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}

private extension String {
    func ifEmpty(_ fallback: String) -> String {
        isEmpty ? fallback : self
    }
}
