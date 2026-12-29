// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import Compression

public enum GzipDecompressor {
    public static func gunzip(_ data: Data) -> Data? {
        guard data.count >= 18 else { return nil }
        // Skip 10-byte GZIP header with optional FEXTRA, FNAME, FCOMMENT, FHCRC
        let bytes = [UInt8](data)
        guard bytes[0] == 0x1f && bytes[1] == 0x8b && bytes[2] == 0x08 else { return nil }
        let flags = bytes[3]
        var offset = 10
        if (flags & 0x04) != 0 {
            guard offset + 2 <= bytes.count else { return nil }
            let xlen = Int(bytes[offset]) | (Int(bytes[offset + 1]) << 8)
            offset += 2 + xlen
        }
        if (flags & 0x08) != 0 {
            while offset < bytes.count && bytes[offset] != 0 { offset += 1 }
            offset += 1
        }
        if (flags & 0x10) != 0 {
            while offset < bytes.count && bytes[offset] != 0 { offset += 1 }
            offset += 1
        }
        if (flags & 0x02) != 0 {
            offset += 2
        }
        guard offset < bytes.count - 8 else { return nil }
        let payload = Data(bytes[offset..<(bytes.count - 8)])

        // Raw deflate decompression using COMPRESSION_ZLIB (raw DEFLATE in Apple's Compression framework)
        var streamPtr = NSMutableData()
        var destination = [UInt8](repeating: 0, count: 4096)
        let stream = UnsafeMutablePointer<compression_stream>.allocate(capacity: 1)
        defer { stream.deallocate() }
        let initStatus = compression_stream_init(stream, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB)
        guard initStatus == COMPRESSION_STATUS_OK else { return nil }
        defer { compression_stream_destroy(stream) }

        let capacity = destination.count
        let result: Data? = payload.withUnsafeBytes { srcRaw in
            guard let srcBase = srcRaw.bindMemory(to: UInt8.self).baseAddress else { return nil }
            stream.pointee.src_ptr = srcBase
            stream.pointee.src_size = payload.count
            var status = COMPRESSION_STATUS_OK
            repeat {
                let produced: Int = destination.withUnsafeMutableBytes { dstRaw in
                    guard let dstBase = dstRaw.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                    stream.pointee.dst_ptr = dstBase
                    stream.pointee.dst_size = capacity
                    status = compression_stream_process(stream, Int32(COMPRESSION_STREAM_FINALIZE.rawValue))
                    return capacity - stream.pointee.dst_size
                }
                if produced > 0 {
                    destination.withUnsafeBytes { ptr in
                        streamPtr.append(ptr.baseAddress!, length: produced)
                    }
                }
            } while status == COMPRESSION_STATUS_OK
            return status == COMPRESSION_STATUS_END ? (streamPtr as Data) : nil
        }
        return result
    }
}
