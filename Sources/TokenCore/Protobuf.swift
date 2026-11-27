import Foundation

// Only decode wire types required to locate explicitly selected metadata fields.
struct Proto {
    private var integers: [Int: UInt64] = [:]
    private var blobs: [Int: Data] = [:]

    init(_ data: Data) throws {
        try data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            var i = 0
            func varint() throws -> UInt64 {
                var result: UInt64 = 0
                for shift in stride(from: 0, through: 63, by: 7) {
                    guard i < bytes.count else { throw ReadError.invalid }
                    let byte = bytes[i]; i += 1
                    if shift == 63 && byte > 1 { throw ReadError.invalid }
                    result |= UInt64(byte & 127) << shift
                    if byte < 128 { return result }
                }
                throw ReadError.invalid
            }
            func advance(_ n: Int) throws -> Range<Int> {
                guard n <= bytes.count - i else { throw ReadError.invalid }
                let start = i; i += n
                return start..<i
            }
            while i < bytes.count {
                let tag = try varint()
                guard tag >> 3 > 0, tag >> 3 <= 536_870_911 else { throw ReadError.invalid }
                let field = Int(tag >> 3)
                switch tag & 7 {
                case 0: integers[field] = try varint()
                case 1: _ = try advance(8)
                case 2:
                    let size = try varint()
                    guard size <= UInt64(bytes.count - i) else { throw ReadError.invalid }
                    let range = try advance(Int(size))
                    blobs[field] = data.subdata(in: range)
                case 5: _ = try advance(4)
                default: throw ReadError.invalid
                }
            }
        }
    }

    func integer(_ field: Int) -> UInt64? { integers[field] }
    func blob(_ field: Int) -> Data? { blobs[field] }
    func child(_ field: Int) throws -> Proto? { try blobs[field].map(Proto.init) }
    func timestamp() -> Date? {
        guard let seconds = integers[1], seconds > 0, seconds < 253_402_300_800,
              integers[2, default: 0] < 1_000_000_000 else { return nil }
        return Date(timeIntervalSince1970: Double(seconds) + Double(integers[2, default: 0]) / 1e9)
    }
}
