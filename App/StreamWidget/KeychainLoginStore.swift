import StreamTwitch

struct KeychainLoginStore: TwitchLoginStore {
    private let item = KeychainItem<TwitchLogin>(account: "twitch-login")

    func load() throws -> TwitchLogin? { try item.load() }

    func save(_ login: TwitchLogin?) throws {
        if let login { try item.save(login) } else { try item.delete() }
    }
}
