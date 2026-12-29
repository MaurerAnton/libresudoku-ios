// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public protocol FileImportParser {
    func toBoards(content: String) -> FileImportResult
}

public enum FileImportResult: Equatable, Sendable {
    case success([String])
    case failure

    public static func fromBoards(_ boards: [String]) -> FileImportResult {
        boards.isEmpty ? .failure : .success(boards)
    }
}

public func parseClassicBoard(_ data: String?) -> String? {
    guard let raw = data?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
    guard raw.count == 81 else { return nil }
    var out = ""
    out.reserveCapacity(81)
    for ch in raw {
        if ch >= "0" && ch <= "9" {
            out.append(ch)
        } else if ch == "." {
            out.append("0")
        } else {
            return nil
        }
    }
    return out
}

public func readPuzzleFile(data: Data) -> FileImportResult {
    guard !data.isEmpty else { return .failure }

    // GZIP magic bytes 0x1f 0x8b: OpenSudoku v4 gzipped JSON
    if data.count >= 2 && data[data.startIndex] == 0x1f && data[data.startIndex + 1] == 0x8b {
        return OpenSudokuV4Parser.toBoards(data: data, compressed: true)
    }

    // Check optional UTF-8 BOM + leading whitespace for JSON object
    if startsWithJsonObject(data: data) {
        return OpenSudokuV4Parser.toBoards(data: data, compressed: false)
    }

    guard let content = String(data: data, encoding: .utf8) else {
        return .failure
    }

    if content.contains("<opensudoku") {
        return OpenSudokuParser().toBoards(content: content)
    } else if content.contains("<onegravitysudoku") {
        return GsudokuParser().toBoards(content: content)
    } else {
        return SdmParser().toBoards(content: content)
    }
}

private func startsWithJsonObject(data: Data) -> Bool {
    var idx = data.startIndex
    let end = data.endIndex
    if end - idx >= 3 && data[idx] == 0xef && data[idx + 1] == 0xbb && data[idx + 2] == 0xbf {
        idx += 3
    }
    while idx < end {
        let byte = data[idx]
        if byte == 0x20 || byte == 0x09 || byte == 0x0a || byte == 0x0d {
            idx += 1
        } else {
            return byte == 0x7b // '{'
        }
    }
    return false
}

public final class SdmParser: FileImportParser {
    public init() {}

    public func toBoards(content: String) -> FileImportResult {
        let cleaned = content.hasPrefix("\u{FEFF}") ? String(content.dropFirst()) : content
        let boards = cleaned
            .split(whereSeparator: \.isNewline)
            .compactMap { parseClassicBoard(String($0)) }
        return FileImportResult.fromBoards(boards)
    }

    public func boardsToSdm(boards: [SudokuBoard]) -> String {
        boards.map(\.initialBoard).joined(separator: "\n")
    }
}

public final class GsudokuParser: FileImportParser {
    public init() {}

    public func toBoards(content: String) -> FileImportResult {
        guard let data = content.data(using: .utf8) else { return .failure }
        let delegate = GsudokuXMLDelegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        guard parser.parse(), delegate.isValidRoot else {
            return .failure
        }
        return FileImportResult.fromBoards(delegate.boards)
    }
}

private final class GsudokuXMLDelegate: NSObject, XMLParserDelegate {
    var isValidRoot = false
    var boards: [String] = []

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        if !isValidRoot {
            if elementName == "onegravitysudoku" {
                isValidRoot = true
            } else {
                parser.abortParsing()
            }
            return
        }
        if elementName == "sudoku" {
            if let board = parseClassicBoard(attributeDict["data"]) {
                boards.append(board)
            }
        }
    }
}

public final class OpenSudokuParser: FileImportParser {
    private static let dataVersionRegex = try! NSRegularExpression(pattern: #"^version:\s*([1-5])\s+"#)
    private static let cellPatterns: [Int: NSRegularExpression] = [
        1: try! NSRegularExpression(pattern: #"([0-9])\|(?:[0-9],|-)+\|([01])\|"#),
        2: try! NSRegularExpression(pattern: #"([0-9])\|[0-9]{1,3}\|{1,2}([01])\|"#),
        3: try! NSRegularExpression(pattern: #"([0-9])\|[0-9]{1,3}\|([01])\|"#),
        4: try! NSRegularExpression(pattern: #"([0-9])\|[0-9]{1,3}\|[0-9]{1,3}\|([01])\|"#),
        5: try! NSRegularExpression(pattern: #"([0-9])\|[0-9]{1,3}\|[0-9]{1,3}\|[0-9]\|([01])\|"#),
    ]

    public init() {}

    public func toBoards(content: String) -> FileImportResult {
        guard let data = content.data(using: .utf8) else { return .failure }
        let delegate = OpenSudokuXMLDelegate(parent: self)
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        guard parser.parse(), delegate.isValidRoot else {
            return .failure
        }
        if let version = delegate.version, !["1", "2", "3"].contains(version) {
            return .failure
        }
        return FileImportResult.fromBoards(delegate.boards)
    }

    fileprivate func parseBoard(from attributes: [String: String]) -> String? {
        if let original = parseClassicBoard(attributes["original_values"]) {
            return original
        }
        guard let rawData = (attributes["cells_data"] ?? attributes["data"])?
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !rawData.isEmpty else {
            return nil
        }
        if let simple = parseClassicBoard(rawData) {
            return simple
        }
        let ns = rawData as NSString
        let fullRange = NSRange(location: 0, length: ns.length)
        guard let header = OpenSudokuParser.dataVersionRegex.firstMatch(in: rawData, range: fullRange),
              let versionRange = Range(header.range(at: 1), in: rawData),
              let version = Int(rawData[versionRange]),
              let cellRegex = OpenSudokuParser.cellPatterns[version] else {
            return nil
        }
        var offset = header.range.location + header.range.length
        var board = ""
        board.reserveCapacity(81)
        for _ in 0..<81 {
            let searchRange = NSRange(location: offset, length: ns.length - offset)
            guard let match = cellRegex.firstMatch(in: rawData, range: searchRange),
                  match.range.location == offset else {
                return nil
            }
            let value = ns.substring(with: match.range(at: 1))
            let editable = ns.substring(with: match.range(at: 2)) == "1"
            board.append(editable ? "0" : value)
            offset = match.range.location + match.range.length
        }
        return offset == ns.length ? board : nil
    }
}

private final class OpenSudokuXMLDelegate: NSObject, XMLParserDelegate {
    private let parent: OpenSudokuParser
    var isValidRoot = false
    var version: String?
    var boards: [String] = []

    init(parent: OpenSudokuParser) {
        self.parent = parent
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        if !isValidRoot {
            if elementName == "opensudoku" {
                isValidRoot = true
                version = attributeDict["version"]
            } else {
                parser.abortParsing()
            }
            return
        }
        if elementName == "game" {
            if let board = parent.parseBoard(from: attributeDict) {
                boards.append(board)
            }
        }
    }
}

public enum OpenSudokuV4Parser {
    private struct ExportFile: Decodable {
        let format: String
        let version: Int
        let folders: [FolderEntry]

        struct FolderEntry: Decodable {
            let puzzles: [PuzzleEntry]
        }

        struct PuzzleEntry: Decodable {
            let givens: String?
        }
    }

    public static func toBoards(data: Data, compressed: Bool) -> FileImportResult {
        let rawData: Data
        if compressed {
            guard let decompressed = gzipDecompress(data: data) else {
                return .failure
            }
            rawData = decompressed
        } else {
            rawData = data
        }
        guard let export = try? JSONDecoder().decode(ExportFile.self, from: rawData) else {
            return .failure
        }
        guard export.format == "opensudoku", export.version == 4 else {
            return .failure
        }
        var boards: [String] = []
        for folder in export.folders {
            for puzzle in folder.puzzles {
                if let givens = puzzle.givens,
                   givens.count == 81,
                   givens.allSatisfy({ $0 >= "0" && $0 <= "9" }) {
                    boards.append(givens)
                }
            }
        }
        return FileImportResult.fromBoards(boards)
    }

    private static func gzipDecompress(data: Data) -> Data? {
        guard !data.isEmpty else { return nil }
        // Use Foundation Compression / zlib via NSData?
        // Pure Swift fallback: Foundation does not include GZIP directly; use zlib inflate via Compression framework.
        return GzipDecompressor.gunzip(data)
    }
}
