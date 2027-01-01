import Foundation
import TOMLDecoder

/// Edits TOML a whole table at a time, which leaves the user's comments and layout as they are.
struct TOMLText {
    private struct Table {
        let path: [String]
        let isArray: Bool
        let header: Int
        /// The line after the table's last value. Comments after that belong to whatever comes next.
        var end: Int
    }

    private var lines: [String]

    var text: String { lines.joined(separator: "\n") }

    init(_ text: String) {
        lines = text.components(separatedBy: "\n")
    }

    func parsed() throws -> [String: Any] {
        try Dictionary(TOMLTable(source: text))
    }

    mutating func removeTables(where isUnwanted: ([String]) -> Bool) {
        remove(tables.filter { isUnwanted($0.path) })
    }

    /// Removes entries from a list inside each table of another list, and any of those tables that it leaves empty.
    mutating func removeEntries(of path: [String], in list: String, where isUnwanted: ([String: Any]) -> Bool) throws {
        let tables = tables
        var removed: [Table] = []
        for (index, group) in tables.enumerated() where group.isArray && group.path == path {
            let entries = tables[(index + 1)...]
                .prefix { $0.path.count > path.count && $0.path.starts(with: path) }
                .filter { $0.path == path + [list] }
            let unwanted = try entries.filter { try isUnwanted(values(of: $0)) }
            if !unwanted.isEmpty, unwanted.count == entries.count { removed.append(group) }
            removed += unwanted
        }
        remove(removed)
    }

    /// Adds tables to the end.
    /// - Parameter path: What they go in. Throws if that's written inline, because TOML doesn't allow adding a table to it, but
    ///   TOMLDecoder accepts it.
    mutating func append(_ added: [String], in path: [String]) throws {
        var value: Any? = try parsed()
        for (index, key) in path.enumerated() {
            value = (value as? [String: Any])?[key]
            let isTable = tables.contains { $0.path.starts(with: path[...index]) }
            guard value == nil || isTable else { throw CocoaError(.featureUnsupported) }
        }
        while lines.last?.allSatisfy(\.isWhitespace) == true { lines.removeLast() }
        if !lines.isEmpty { lines.append("") }
        lines += added + [""]
    }

    private mutating func remove(_ tables: [Table]) {
        for table in tables.sorted(by: { $0.header > $1.header }) {
            var start = table.header
            while start > 0, lines[start - 1].allSatisfy(\.isWhitespace) { start -= 1 }
            lines.removeSubrange(start..<table.end)
        }
    }

    private func values(of table: Table) throws -> [String: Any] {
        try Dictionary(TOMLTable(source: lines[(table.header + 1)..<table.end].joined(separator: "\n")))
    }

    private var tables: [Table] {
        var tables: [Table] = []
        for (index, line) in lines.enumerated() {
            let content = line.trimmingCharacters(in: .whitespaces)
            if let (path, isArray) = Self.header(content) {
                tables.append(Table(path: path, isArray: isArray, header: index, end: index + 1))
            } else if !tables.isEmpty, !content.isEmpty, !content.hasPrefix("#") {
                tables[tables.count - 1].end = index + 1
            }
        }
        return tables
    }

    private static func header(_ line: String) -> (path: [String], isArray: Bool)? {
        let key = /(?:[A-Za-z0-9_-]+|"(?:[^"\\]|\\.)*"|'[^']*')/
        guard let match = line.wholeMatch(of: /(\[\[?)\s*(.+?)\s*(\]\]?)\s*(?:#.*)?/), match.1.count == match.3.count else { return nil }
        var rest = match.2
        var path: [String] = []
        while let part = rest.prefixMatch(of: key) {
            path.append(part.output.trimmingCharacters(in: CharacterSet(charactersIn: "\"'")))
            rest = rest[part.range.upperBound...].drop(while: \.isWhitespace)
            guard rest.first == "." else { break }
            rest = rest.dropFirst().drop(while: \.isWhitespace)
        }
        return rest.isEmpty ? (path, match.1.count == 2) : nil
    }
}

extension String {
    /// Double-quoted and escaped. Control characters aren't escaped.
    var quoted: String {
        "\"\(replacing("\\", with: "\\\\").replacing("\"", with: "\\\""))\""
    }
}
