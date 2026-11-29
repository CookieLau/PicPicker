import Foundation

/// Parsed rating, rejection flag, and keyword tags extracted from an Adobe XMP sidecar file.
public struct ParsedXmpMetadata: Equatable, Sendable {
    public let rating: Int
    public let isRejected: Bool
    public let keywords: [String]

    public init(rating: Int, isRejected: Bool, keywords: [String]) {
        self.rating = rating
        self.isRejected = isRejected
        self.keywords = keywords
    }
}

/// Summary result of a batch XMP sidecar export operation.
public struct XmpExportResult: Sendable {
    public let writtenCount: Int
    public let failures: [(fileName: String, message: String)]

    public init(writtenCount: Int, failures: [(fileName: String, message: String)]) {
        self.writtenCount = writtenCount
        self.failures = failures
    }
}

/// Generates, writes, exports, and parses Adobe Lightroom / Capture One compatible `.xmp` sidecars.
public enum XmpService {
    /// Returns `<directory or photoURL.deletingLastPathComponent()>/<stem>.xmp`.
    public static func sidecarURL(for photoURL: URL, in directory: URL? = nil) -> URL {
        let stem = photoURL.deletingPathExtension().lastPathComponent
        let targetDirectory = directory ?? photoURL.deletingLastPathComponent()
        return targetDirectory.appendingPathComponent("\(stem).xmp", isDirectory: false)
    }

    /// Generates standards-compliant Adobe XMP XML containing rating, rejection state, and Dublin Core subject keywords.
    public static func generateXmpXML(rating: Int, isRejected: Bool, tagNames: [String]) -> String {
        let ratingValue = isRejected ? "-1" : "\(max(0, min(5, rating)))"
        let sortedTags = Array(
            Set(
                tagNames
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            )
        ).sorted()

        var attributes: [String] = [
            "rdf:about=\"\"",
            "xmlns:xmp=\"http://ns.adobe.com/xap/1.0/\"",
            "xmlns:dc=\"http://purl.org/dc/elements/1.1/\"",
            "xmp:CreatorTool=\"PicPicker\"",
            "xmp:Rating=\"\(ratingValue)\"",
        ]
        if isRejected {
            attributes.append("xmp:Label=\"Red\"")
        }

        let formattedAttributes = attributes.joined(separator: "\n    ")

        var lines: [String] = [
            "<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
            "<x:xmpmeta xmlns:x=\"adobe:ns:meta/\" x:xmptk=\"PicPicker\">",
            " <rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\">",
        ]

        if sortedTags.isEmpty {
            lines.append("  <rdf:Description \(formattedAttributes)/>")
        } else {
            lines.append("  <rdf:Description \(formattedAttributes)>")
            lines.append("   <dc:subject>")
            lines.append("    <rdf:Bag>")
            for tag in sortedTags {
                lines.append("     <rdf:li>\(xmlEscape(tag))</rdf:li>")
            }
            lines.append("    </rdf:Bag>")
            lines.append("   </dc:subject>")
            lines.append("  </rdf:Description>")
        }

        lines.append(" </rdf:RDF>")
        lines.append("</x:xmpmeta>")
        lines.append("")

        return lines.joined(separator: "\n")
    }

    /// Writes an atomic UTF-8 `.xmp` sidecar for a single photo and returns the written sidecar URL.
    public static func writeSidecar(
        for photo: PhotoItem,
        tags: [PhotoTag],
        in directory: URL? = nil
    ) throws -> URL {
        let tagLookup = Dictionary(uniqueKeysWithValues: tags.map { ($0.id, $0.name) })
        let tagNames = photo.tagIDs.compactMap { tagLookup[$0] }
        let xml = generateXmpXML(rating: photo.rating, isRejected: photo.isRejected, tagNames: tagNames)
        let targetURL = sidecarURL(for: photo.pairedRAWURL ?? photo.url, in: directory)

        if let directory {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        try Data(xml.utf8).write(to: targetURL, options: .atomic)
        return targetURL
    }

    /// Exports `.xmp` sidecars for a batch of photos on a background task, deduplicating target `.xmp` paths cleanly.
    public static func exportSidecars(
        for photos: [PhotoItem],
        tags: [PhotoTag],
        in directory: URL? = nil
    ) async -> XmpExportResult {
        await Task.detached(priority: .userInitiated) {
            let tagLookup = Dictionary(uniqueKeysWithValues: tags.map { ($0.id, $0.name) })
            var writtenCount = 0
            var failures: [(fileName: String, message: String)] = []
            var seenPaths = Set<String>()

            if let directory {
                do {
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                } catch {
                    return XmpExportResult(
                        writtenCount: 0,
                        failures: [(fileName: directory.lastPathComponent, message: error.localizedDescription)]
                    )
                }
            }

            for photo in photos {
                if Task.isCancelled {
                    break
                }

                let targetURL = sidecarURL(for: photo.pairedRAWURL ?? photo.url, in: directory)
                let canonicalPath = targetURL.standardizedFileURL.path
                guard seenPaths.insert(canonicalPath).inserted else {
                    continue
                }

                let tagNames = photo.tagIDs.compactMap { tagLookup[$0] }
                let xml = generateXmpXML(rating: photo.rating, isRejected: photo.isRejected, tagNames: tagNames)

                do {
                    try Data(xml.utf8).write(to: targetURL, options: .atomic)
                    writtenCount += 1
                } catch {
                    failures.append((fileName: targetURL.lastPathComponent, message: error.localizedDescription))
                }
            }

            return XmpExportResult(writtenCount: writtenCount, failures: failures)
        }.value
    }

    /// Parses `xmp:Rating` and `<dc:subject>` `<rdf:li>` keywords from an `.xmp` sidecar file.
    public static func parseSidecar(at url: URL) -> ParsedXmpMetadata? {
        guard let data = try? Data(contentsOf: url),
              let xml = String(data: data, encoding: .utf8) else {
            return nil
        }

        let rawRating = parseRating(from: xml) ?? 0
        let isRejected = rawRating < 0
        let normalizedRating = isRejected ? 0 : max(0, min(5, rawRating))
        let keywords = parseKeywords(from: xml)

        return ParsedXmpMetadata(
            rating: normalizedRating,
            isRejected: isRejected,
            keywords: keywords
        )
    }

    // MARK: - XML Helpers

    private static func xmlEscape(_ string: String) -> String {
        var result = ""
        result.reserveCapacity(string.count)
        for ch in string {
            switch ch {
            case "&": result.append("&amp;")
            case "<": result.append("&lt;")
            case ">": result.append("&gt;")
            case "\"": result.append("&quot;")
            case "'": result.append("&apos;")
            default: result.append(ch)
            }
        }
        return result
    }

    private static func xmlUnescape(_ string: String) -> String {
        guard string.contains("&") else { return string }
        var result = string
        result = result.replacingOccurrences(of: "&lt;", with: "<")
        result = result.replacingOccurrences(of: "&gt;", with: ">")
        result = result.replacingOccurrences(of: "&quot;", with: "\"")
        result = result.replacingOccurrences(of: "&apos;", with: "'")
        result = result.replacingOccurrences(of: "&amp;", with: "&")
        return result
    }

    private static func parseRating(from xml: String) -> Int? {
        // Match attribute form: xmp:Rating="4" or xmp:Rating='-1'
        let attributePattern = #"xmp:Rating\s*=\s*["'](-?\d+)["']"#
        if let value = firstCapture(pattern: attributePattern, in: xml),
           let parsed = Int(value) {
            return parsed
        }
        // Match element form: <xmp:Rating>4</xmp:Rating>
        let elementPattern = #"<xmp:Rating[^>]*>\s*(-?\d+)\s*</xmp:Rating>"#
        if let value = firstCapture(pattern: elementPattern, in: xml),
           let parsed = Int(value) {
            return parsed
        }
        return nil
    }

    private static func parseKeywords(from xml: String) -> [String] {
        let subjectPattern = #"<dc:subject\b[^>]*>([\s\S]*?)</dc:subject>"#
        guard let subjectBlock = firstCapture(pattern: subjectPattern, in: xml) else {
            return []
        }

        let itemPattern = #"<rdf:li\b[^>]*>([\s\S]*?)</rdf:li>"#
        guard let regex = try? NSRegularExpression(pattern: itemPattern, options: []) else {
            return []
        }

        let range = NSRange(subjectBlock.startIndex..., in: subjectBlock)
        let matches = regex.matches(in: subjectBlock, options: [], range: range)
        var keywords: [String] = []
        keywords.reserveCapacity(matches.count)

        for match in matches {
            guard match.numberOfRanges > 1,
                  let swiftRange = Range(match.range(at: 1), in: subjectBlock) else {
                continue
            }
            let raw = String(subjectBlock[swiftRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            let unescaped = xmlUnescape(raw)
            if !unescaped.isEmpty {
                keywords.append(unescaped)
            }
        }
        return keywords
    }

    private static func firstCapture(pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return nil
        }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              match.numberOfRanges > 1,
              let swiftRange = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return String(text[swiftRange])
    }
}
