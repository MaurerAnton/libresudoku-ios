// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct CrashReport: Codable, Equatable, Sendable {
    public let timestamp: Date
    public let message: String
    public let stack: String

    public init(timestamp: Date = Date(), message: String, stack: String) {
        self.timestamp = timestamp
        self.message = message
        self.stack = stack
    }

    public var formattedText: String {
        "[\(timestamp)] \(message)\n\(stack)"
    }
}

public final class CrashDiagnosticsStore {
    private let fileURL: URL
    private let lock = NSLock()

    public init(directory: URL? = nil) {
        let base = directory ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.fileURL = base.appendingPathComponent("last_crash.json")
    }

    public func saveCrash(_ error: Error, file: String = #file, line: Int = #line, function: String = #function) {
        let report = CrashReport(
            message: "\(error.localizedDescription) [\(URL(fileURLWithPath: file).lastPathComponent):\(line) \(function)]",
            stack: Thread.callStackSymbols.joined(separator: "\n")
        )
        saveReport(report)
    }

    public func saveReport(_ report: CrashReport) {
        lock.lock()
        defer { lock.unlock() }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(report) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    public func loadLastCrash() -> CrashReport? {
        lock.lock()
        defer { lock.unlock() }
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(CrashReport.self, from: data)
    }

    public func clear() {
        lock.lock()
        defer { lock.unlock() }
        try? FileManager.default.removeItem(at: fileURL)
    }

    public static func githubIssueURL(for crash: CrashReport) -> URL? {
        var components = URLComponents(string: "https://github.com/kaajjo/Libre-Sudoku/issues/new")
        var items = [URLQueryItem(name: "title", value: "Crash report")]
        let snippet = String(crash.formattedText.prefix(1200))
        items.append(URLQueryItem(name: "body", value: "```\n\(snippet)\n```"))
        components?.queryItems = items
        return components?.url
    }
}
