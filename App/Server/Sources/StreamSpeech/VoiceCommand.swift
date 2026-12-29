import Foundation

/// A short name that the streamer gave one of Hail's voices.
public struct VoiceNickname: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var name: String
    /// The ID of the voice.
    public var voice: String

    public init(name: String, voice: String) {
        self.name = name
        self.voice = voice
    }
}

/// What a viewer writes in a message to choose the voice it's read in, such as "voiceRussell".
public struct VoiceCommand: Sendable {
    public enum PatternProblem: Error {
        case hasSpaces
        /// It has to have the placeholder once, with something around it, or everyday words would change the voice.
        case needsPlaceholder
        /// Twitch's cheers look like `Cheer100`, so such a command would be taken for bits.
        case endsInNumber
    }

    public static let placeholder = "{{VoiceName}}"
    public static let standardPattern = "voice" + placeholder
    /// Words that don't say which voice is meant.
    private static let fillers: Set = ["a", "and", "of", "the", "under"]

    private let prefix: String
    private let suffix: String
    /// The voice for each name in its plain form.
    private let voices: [String: String]
    /// The best name to show for each voice.
    private let names: [String: String]

    public init(pattern: String = standardPattern, nicknames: [VoiceNickname] = [], voices: [HailVoice] = []) {
        let parts = pattern.components(separatedBy: Self.placeholder)
        prefix = parts.first ?? ""
        suffix = parts.dropFirst().first ?? ""

        let shorthands = voices.map { voice in (voice: voice.id, words: voice.words, all: voice.shorthands.subtracting(Self.fillers)) }
        let uses = shorthands.flatMap(\.all).reduce(into: [:]) { $0[$1, default: 0] += 1 }
        var found: [String: String] = [:]
        var names: [String: String] = [:]
        for voice in shorthands {
            for name in voice.all where uses[name] == 1 { found[name] = voice.voice }
        }
        // a whole name counts even if it's also part of another
        for voice in shorthands.reversed() { found[voice.words.joined().plain] = voice.voice }
        for voice in shorthands {
            names[voice.voice] = voice.words.first { found[$0.plain] == voice.voice } ?? voice.words.joined()
        }
        for nickname in nicknames.reversed() where !nickname.name.plain.isEmpty {
            found[nickname.name.plain] = nickname.voice
            names[nickname.voice] = nickname.name
        }
        self.voices = found
        self.names = names
    }

    public static func problem(with pattern: String) -> PatternProblem? {
        if pattern.contains(where: \.isWhitespace) { return .hasSpaces }
        if pattern == placeholder || pattern.components(separatedBy: placeholder).count != 2 { return .needsPlaceholder }
        return pattern.last?.isNumber == true ? .endsInNumber : nil
    }

    /// What a viewer can write for a voice, such as "voiceCaptain".
    public func example(for voice: HailVoice) -> String {
        prefix + (names[voice.id] ?? voice.words.joined()) + suffix
    }

    /// Takes the commands out of what a viewer wrote. The first one decides the voice.
    func applied(to text: String) -> (text: String, voice: String?) {
        var voice: String?
        let words = text.split(whereSeparator: \.isWhitespace).filter { word in
            guard let chosen = self.voice(in: word) else { return true }
            voice = voice ?? chosen
            return false
        }
        return (words.joined(separator: " "), voice)
    }

    /// Also finds a command with punctuation after it, such as in "voiceRussell: hello".
    private func voice(in word: Substring) -> String? {
        guard !prefix.isEmpty || !suffix.isEmpty else { return nil }
        let end = word.lastIndex { !",.:;!?".contains($0) }
        return [word, end.map { word[...$0] }].lazy.compactMap(\.self).compactMap { word in
            guard word.count > prefix.count + suffix.count,
                  word.prefix(prefix.count).caseInsensitiveCompare(prefix) == .orderedSame,
                  word.suffix(suffix.count).caseInsensitiveCompare(suffix) == .orderedSame else { return nil }
            return voices[word.dropFirst(prefix.count).dropLast(suffix.count).plain]
        }.first
    }
}

extension [VoiceNickname] {
    public enum Problem: Error {
        case hasSpaces, endsInNumber, isTaken
    }

    /// Why a nickname can't be used, or nothing if it can. An empty one has no problem yet.
    /// - Parameter id: The entry that the nickname is for.
    public func problem(with name: String, for id: VoiceNickname.ID) -> Problem? {
        if name.contains(where: \.isWhitespace) { return .hasSpaces }
        if name.last?.isNumber == true { return .endsInNumber }
        return !name.isEmpty && contains { $0.id != id && $0.name.plain == name.plain } ? .isTaken : nil
    }
}

private extension HailVoice {
    var words: [String] { name.split { !$0.isLetter && !$0.isNumber }.map(String.init) }

    /// Every run of words in the name, such as "snowqueen" for "The Snow Queen".
    var shorthands: Set<String> {
        let words = words.map(\.plain)
        return Set(words.indices.flatMap { start in (start..<words.count).map { words[start...$0].joined() } })
    }
}

private extension StringProtocol {
    /// Only the letters and numbers, without capitals or accents.
    var plain: String {
        String(filter { $0.isLetter || $0.isNumber }).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
