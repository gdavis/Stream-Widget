import StreamServer

struct KeychainGrantStore: GrantStore {
    private let item = KeychainItem<[ClientGrant]>(account: "authorized-clients")

    func load() throws -> [ClientGrant] { try item.load() ?? [] }

    func save(_ grants: [ClientGrant]) throws { try item.save(grants) }
}
