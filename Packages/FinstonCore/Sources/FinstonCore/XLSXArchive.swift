import CZlib
import Foundation

enum XLSXError: Error {
    case badArchive, unsupportedArchive, invalidWorkbook
}

struct XLSXArchive {
    struct Member {
        let offset: Int
        let compressed: Int
        let size: Int
        let method: Int
        let checksum: UInt32
    }

    private let bytes: Data
    private let members: [String: Member]

    init(bytes: Data) throws {
        guard (22...64 * 1024 * 1024).contains(bytes.count) else { throw XLSXError.badArchive }
        let marker = stride(from: bytes.count - 22, through: max(0, bytes.count - 65_557), by: -1).first {
            bytes.littleEndian32($0) == 0x06054b50 && $0 + 22 + bytes.littleEndian16($0 + 20) == bytes.count
        }
        guard let marker, bytes.littleEndian16(marker + 4) == 0, bytes.littleEndian16(marker + 6) == 0 else {
            throw XLSXError.badArchive
        }
        var cursor = bytes.littleEndian32(marker + 16)
        let centralEnd = cursor + bytes.littleEndian32(marker + 12)
        let count = bytes.littleEndian16(marker + 10)
        guard centralEnd <= marker, count <= 4096 else { throw XLSXError.unsupportedArchive }
        var members: [String: Member] = [:]
        for _ in 0..<count {
            guard cursor + 46 <= centralEnd, bytes.littleEndian32(cursor) == 0x02014b50 else {
                throw XLSXError.badArchive
            }
            let nameEnd = cursor + 46 + bytes.littleEndian16(cursor + 28)
            let next = nameEnd + bytes.littleEndian16(cursor + 30) + bytes.littleEndian16(cursor + 32)
            guard next <= centralEnd, bytes.littleEndian16(cursor + 8) & 1 == 0,
                  let name = String(data: bytes[(cursor + 46)..<nameEnd], encoding: .utf8), members[name] == nil
            else { throw XLSXError.unsupportedArchive }
            members[name] = Member(
                offset: bytes.littleEndian32(cursor + 42), compressed: bytes.littleEndian32(cursor + 20),
                size: bytes.littleEndian32(cursor + 24), method: bytes.littleEndian16(cursor + 10),
                checksum: UInt32(bytes.littleEndian32(cursor + 16))
            )
            cursor = next
        }
        self.bytes = bytes
        self.members = members
    }

    func read(_ path: String) throws -> Data? {
        guard let member = members[path] else { return nil }
        let offset = member.offset
        guard offset + 30 <= bytes.count, bytes.littleEndian32(offset) == 0x04034b50,
              member.size <= 32 * 1024 * 1024
        else { throw XLSXError.badArchive }
        let start = offset + 30 + bytes.littleEndian16(offset + 26) + bytes.littleEndian16(offset + 28)
        let end = start + member.compressed
        guard end <= bytes.count else { throw XLSXError.badArchive }
        let input = bytes[start..<end]
        let output: Data
        switch member.method {
        case 0:
            guard member.compressed == member.size else { throw XLSXError.badArchive }
            output = input
        case 8:
            output = try Self.inflate(input, size: member.size)
        default:
            throw XLSXError.unsupportedArchive
        }
        let checksum = output.withUnsafeBytes {
            crc32(0, $0.bindMemory(to: UInt8.self).baseAddress, UInt32(output.count))
        }
        guard checksum == member.checksum else { throw XLSXError.badArchive }
        return output
    }

    private static func inflate(_ data: Data, size: Int) throws -> Data {
        var stream = z_stream()
        let setup = inflateInit2_(&stream, -MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size))
        guard setup == Z_OK else { throw XLSXError.badArchive }
        defer { inflateEnd(&stream) }
        var output = Data(count: size + 1)
        let status = data.withUnsafeBytes { (source: UnsafeRawBufferPointer) in
            output.withUnsafeMutableBytes { (target: UnsafeMutableRawBufferPointer) in
                stream.next_in = UnsafeMutablePointer(mutating: source.bindMemory(to: UInt8.self).baseAddress)
                stream.avail_in = UInt32(source.count)
                stream.next_out = target.bindMemory(to: UInt8.self).baseAddress
                stream.avail_out = UInt32(target.count)
                return CZlib.inflate(&stream, Z_FINISH)
            }
        }
        guard status == Z_STREAM_END, stream.total_out == size, stream.total_in == data.count else {
            throw XLSXError.badArchive
        }
        output.removeLast()
        return output
    }
}

private extension Data {
    func littleEndian16(_ offset: Int) -> Int {
        Int(self[offset]) | Int(self[offset + 1]) << 8
    }

    func littleEndian32(_ offset: Int) -> Int {
        littleEndian16(offset) | littleEndian16(offset + 2) << 16
    }
}
