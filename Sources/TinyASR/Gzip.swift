import Foundation
import Compression

enum Gzip {
    /// Minimal gzip decoder: strips the header/trailer and inflates the raw deflate stream.
    static func decompress(_ data: Data) throws -> Data {
        let bytes = [UInt8](data.prefix(1024))
        guard bytes.count > 18, bytes[0] == 0x1f, bytes[1] == 0x8b, bytes[2] == 8 else {
            throw TinyASRError.invalidModelFile("not a gzip file")
        }
        let flags = bytes[3]
        var offset = 10
        if flags & 0x04 != 0 { // FEXTRA
            offset += 2 + Int(bytes[offset]) + (Int(bytes[offset + 1]) << 8)
        }
        if flags & 0x08 != 0 { // FNAME (zero-terminated)
            while offset < bytes.count, bytes[offset] != 0 { offset += 1 }
            offset += 1
        }
        if flags & 0x10 != 0 { // FCOMMENT (zero-terminated)
            while offset < bytes.count, bytes[offset] != 0 { offset += 1 }
            offset += 1
        }
        if flags & 0x02 != 0 { offset += 2 } // FHCRC

        guard offset < data.count - 8 else { throw TinyASRError.invalidModelFile("truncated gzip header") }
        let payload = data.dropFirst(offset).dropLast(8) // trailer: CRC32 + ISIZE
        return try (Data(payload) as NSData).decompressed(using: .zlib) as Data
    }
}
