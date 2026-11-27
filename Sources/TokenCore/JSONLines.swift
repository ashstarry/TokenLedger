import Foundation
import Darwin

// Use getline to bound memory to the longest record. Parse only candidate lines.
func visitLines(_ file: URL, marker: String, visit: (Object) -> Void) throws -> Bool {
    guard let stream = fopen(file.path, "rb") else { throw ReadError.unreadable }
    var buffer: UnsafeMutablePointer<CChar>?
    var capacity = 0
    defer { free(buffer); fclose(stream) }
    var valid = true
    while true {
        let length = getline(&buffer, &capacity, stream)
        guard length > 0, let bytes = buffer else { break }
        guard strstr(bytes, marker) != nil else { continue }
        autoreleasepool {
            let data = Data(bytesNoCopy: bytes, count: length, deallocator: .none)
            if let row = (try? JSONSerialization.jsonObject(with: data)) as? Object {
                visit(row)
            } else {
                valid = false
            }
        }
    }
    if ferror(stream) != 0 { throw ReadError.unreadable }
    return valid
}
