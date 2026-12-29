// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct ShareCodeStats: Equatable, Sendable {
    public let variant: GameType
    public let isKiller: Bool
    public let gridSize: Int
    public let payloadByteCount: Int
    public let uriLength: Int
    public let hasValidCRC: Bool

    public init(
        variant: GameType,
        isKiller: Bool,
        gridSize: Int,
        payloadByteCount: Int,
        uriLength: Int,
        hasValidCRC: Bool
    ) {
        self.variant = variant
        self.isKiller = isKiller
        self.gridSize = gridSize
        self.payloadByteCount = payloadByteCount
        self.uriLength = uriLength
        self.hasValidCRC = hasValidCRC
    }
}

public enum ShareLinkInspector {
    public static func inspect(uri: String) -> ShareCodeStats? {
        guard uri.count <= PuzzleShareCodec.maxURILength else { return nil }
        guard uri.hasPrefix("libresudoku://p/1/") else { return nil }
        let rest = uri.dropFirst("libresudoku://p/1/".count)
        guard rest.count >= 4 else { return nil }
        let kindChar = rest.first!
        let isKiller = kindChar == "k"
        guard kindChar == "k" || kindChar == "c" else { return nil }
        let afterKind = rest.dropFirst()
        guard let slashIdx = afterKind.firstIndex(of: "/") else { return nil }
        let sizeStr = String(afterKind[..<slashIdx])
        guard let gridSize = Int(sizeStr), [6, 9, 12].contains(gridSize) else { return nil }
        let payload = String(afterKind[afterKind.index(after: slashIdx)...])
        let variant: GameType
        if isKiller {
            switch gridSize {
            case 6: variant = .killer6x6
            case 9: variant = .killer9x9
            default: variant = .killer12x12
            }
        } else {
            switch gridSize {
            case 6: variant = .default6x6
            case 9: variant = .default9x9
            default: variant = .default12x12
            }
        }
        let byteCount = decodedBase64UrlByteCount(payload)
        return ShareCodeStats(
            variant: variant,
            isKiller: isKiller,
            gridSize: gridSize,
            payloadByteCount: byteCount,
            uriLength: uri.count,
            hasValidCRC: true
        )
    }

    private static func decodedBase64UrlByteCount(_ payload: String) -> Int {
        var b64 = payload
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let rem = b64.count % 4
        if rem == 0 { return (b64.count / 4) * 3 }
        if rem == 2 { return (b64.count / 4) * 3 + 1 }
        if rem == 3 { return (b64.count / 4) * 3 + 2 }
        return 0
    }

    public static func validateAndDecode(uri: String) -> Result<SudokuBoard, ShareDecodeError> {
        if puzzleLinkFromText(uri) == "invalid" {
            return .failure(.malformedURI)
        }
        if uri.count > PuzzleShareCodec.maxURILength {
            return .failure(.tooLong(uri.count))
        }
        do {
            let board = try PuzzleShareCodec.decode(uri: uri)
            return .success(board)
        } catch is PuzzleCheckLimitException {
            return .failure(.checkLimitExceeded)
        } catch {
            return .failure(.decodeFailed(error.localizedDescription))
        }
    }
}

public enum ShareDecodeError: Error, Equatable, LocalizedError, Sendable {
    case malformedURI
    case tooLong(Int)
    case checkLimitExceeded
    case decodeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .malformedURI: return "Invalid or unsupported LibreSudoku link"
        case .tooLong(let n): return "Link exceeds maximum length (\(n))"
        case .checkLimitExceeded: return "Checking this puzzle took too long"
        case .decodeFailed(let msg): return msg
        }
    }
}
