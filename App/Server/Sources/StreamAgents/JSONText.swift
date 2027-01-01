import Foundation

/// Takes entries out of JSON that's already known to be valid. Serializing it again would reorder and reformat the user's whole file.
struct JSONText {
    private struct Member {
        let key: String
        let range: Range<Int>
        let value: Int
    }

    private var bytes: [UInt8]

    var text: String { String(decoding: bytes, as: UTF8.self) }

    init(_ text: String) {
        bytes = Array(text.utf8)
    }

    mutating func remove(_ path: [String]) throws {
        var object = position(after: 0)
        for key in path.dropLast() {
            guard let member = try members(of: object).last(where: { $0.key == key }) else { throw CocoaError(.fileReadCorruptFile) }
            object = member.value
        }
        let members = try members(of: object)
        guard let index = members.lastIndex(where: { $0.key == path.last }) else { throw CocoaError(.fileReadCorruptFile) }
        let entry = members[index].range
        if index > 0 {
            bytes.removeSubrange(members[index - 1].range.upperBound..<entry.upperBound)
        } else if members.count > 1 {
            bytes.removeSubrange(entry.lowerBound..<members[1].range.lowerBound)
        } else {
            bytes.removeSubrange((object + 1)..<position(after: entry.upperBound))
        }
    }

    private func members(of object: Int) throws -> [Member] {
        guard try byte(at: object) == UInt8(ascii: "{") else { throw CocoaError(.fileReadCorruptFile) }
        var members: [Member] = []
        var next = position(after: object + 1)
        while try byte(at: next) != UInt8(ascii: "}") {
            let keyEnd = try end(ofValueAt: next)
            let key = try JSONDecoder().decode(String.self, from: Data(bytes[next..<keyEnd]))
            let value = position(after: position(after: keyEnd) + 1)
            let end = try end(ofValueAt: value)
            members.append(Member(key: key, range: next..<end, value: value))
            next = position(after: end)
            if try byte(at: next) == UInt8(ascii: ",") { next = position(after: next + 1) }
        }
        return members
    }

    private func end(ofValueAt start: Int) throws -> Int {
        var depth = 0
        var position = start
        repeat {
            switch try byte(at: position) {
            case UInt8(ascii: "{"), UInt8(ascii: "["): depth += 1
            case UInt8(ascii: "}"), UInt8(ascii: "]"): depth -= 1
            case UInt8(ascii: "\""):
                position += 1
                while try byte(at: position) != UInt8(ascii: "\"") { position += bytes[position] == UInt8(ascii: "\\") ? 2 : 1 }
            default:
                guard depth == 0 else { break }
                while position < bytes.count, !Self.ends.contains(bytes[position]) { position += 1 }
                return position
            }
            position += 1
        } while depth > 0
        return position
    }

    /// The first position from here on that isn't a space.
    private func position(after start: Int) -> Int {
        bytes[min(start, bytes.count)...].firstIndex { !Self.space.contains($0) } ?? bytes.count
    }

    private func byte(at position: Int) throws -> UInt8 {
        guard bytes.indices.contains(position) else { throw CocoaError(.fileReadCorruptFile) }
        return bytes[position]
    }

    private static let space = Set(" \t\r\n".utf8)
    private static let ends = space.union(",]}".utf8)
}
