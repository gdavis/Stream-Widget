import Foundation

public struct TwitchChannel: Equatable, Sendable {
    public let name: String

    /// Accepts a channel's name or its address on twitch.tv.
    public init?(_ text: String) {
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            .replacing(/^(https?:\/\/)?((www|m)\.)?twitch\.tv\//, with: "")
            .trimmingPrefix(/[@#]/)
            .prefix { $0 != "/" && $0 != "?" }
        guard name.wholeMatch(of: /[a-z0-9_]{1,25}/) != nil else { return nil }
        self.name = String(name)
    }
}
