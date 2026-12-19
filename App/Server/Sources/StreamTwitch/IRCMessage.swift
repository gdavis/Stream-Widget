/// One line from Twitch chat, split into its parts.
struct IRCMessage {
    private typealias Scalars = Substring.UnicodeScalarView

    let tags: [String: String]
    let sender: String?
    let command: String
    let parameters: [String]

    // NOTE: Works on Unicode scalars because a message can start with a combining mark, which would merge with the colon before it into one Character.
    init?(_ line: some StringProtocol) {
        var rest = Substring(line).unicodeScalars

        func nextWord() -> Scalars {
            let end = rest.firstIndex(of: " ") ?? rest.endIndex
            defer { rest = rest[end...].drop { $0 == " " } }
            return rest[..<end]
        }

        var tags: [String: String] = [:]
        if rest.first == "@" {
            for tag in nextWord().dropFirst().split(separator: ";") {
                let pair = tag.split(separator: "=", maxSplits: 1)
                if pair.count == 2 { tags[String(pair[0])] = Self.unescaped(pair[1]) }
            }
        }
        self.tags = tags
        sender = rest.first == ":" ? String(Substring(nextWord().dropFirst().prefix { $0 != "!" })) : nil
        command = String(nextWord())
        guard !command.isEmpty else { return nil }

        var parameters: [String] = []
        while let first = rest.first {
            if first == ":" {
                parameters.append(String(rest.dropFirst()))
                break
            }
            parameters.append(String(nextWord()))
        }
        self.parameters = parameters
    }

    private static func unescaped(_ value: Scalars) -> String {
        var result = String.UnicodeScalarView()
        var isEscaped = false
        for scalar in value {
            if isEscaped {
                switch scalar {
                case "s": result.append(" ")
                case ":": result.append(";")
                case "r", "n": result.append(" ")
                default: result.append(scalar)
                }
                isEscaped = false
            } else if scalar == "\\" {
                isEscaped = true
            } else {
                result.append(scalar)
            }
        }
        return String(result)
    }
}
