import Foundation
import Observation

public struct ClientIdentity: Codable, Sendable, Hashable {
    public let path: String
    public let signingID: String?
    public let team: String?

    public var name: String {
        let file = URL(filePath: path).lastPathComponent
        // some clients name their executable after its version, such as claude/versions/2.1.32
        guard file.first?.isNumber == true, team != nil, let signed = signingID?.split(separator: ".").last else { return file }
        return String(signed)
    }

    public init(path: String, signingID: String?, team: String?) {
        self.path = path
        self.signingID = signingID
        self.team = team
    }

    /// Signed clients match by publisher and signing identifier, so an approval survives updates
    /// that move the executable. Unsigned clients match only by exact path.
    public func matches(_ other: ClientIdentity) -> Bool {
        guard signingID == other.signingID, team == other.team else { return false }
        return team != nil || path == other.path
    }
}

public struct ClientGrant: Codable, Sendable, Identifiable {
    public let id: UUID
    public let client: ClientIdentity
    public let persistent: Bool
}

public protocol GrantStore {
    func load() throws -> [ClientGrant]
    func save(_ grants: [ClientGrant]) throws
}

@MainActor
@Observable
public final class ClientAccess {
    public private(set) var grants: [ClientGrant] = []
    @ObservationIgnored private let store: any GrantStore
    @ObservationIgnored private var tokens: [UUID: String] = [:]
    @ObservationIgnored private var passes: [(client: ClientIdentity, expiry: ContinuousClock.Instant)] = []
    var onRevoke: ((UUID) -> Void)?

    public init(store: any GrantStore) {
        self.store = store
    }

    public func load() throws {
        grants = try store.load()
    }

    public func remembered(_ client: ClientIdentity) -> ClientGrant? {
        grants.first { $0.persistent && $0.client.matches(client) }
    }

    public func approve(_ client: ClientIdentity, persist: Bool) throws -> ClientGrant {
        if let existing = remembered(client) { return existing }
        let grant = ClientGrant(id: UUID(), client: client, persistent: persist)
        if persist {
            try store.save(grants.filter(\.persistent) + [grant])
        }
        grants.append(grant)
        return grant
    }

    /// Allows the client's next connection, for an approval given after the client stopped waiting.
    /// The pass works once and expires after two minutes.
    public func allowNextConnection(from client: ClientIdentity, now: ContinuousClock.Instant = .now) {
        passes.removeAll { $0.client.matches(client) }
        passes.append((client, now.advanced(by: .seconds(120))))
    }

    public func redeemPass(for client: ClientIdentity, now: ContinuousClock.Instant = .now) -> Bool {
        passes.removeAll { $0.expiry <= now }
        guard let index = passes.firstIndex(where: { $0.client.matches(client) }) else { return false }
        passes.remove(at: index)
        return true
    }

    public func revoke(_ grant: ClientGrant) throws {
        tokens[grant.id] = nil
        grants.removeAll { $0.id == grant.id }
        onRevoke?(grant.id)
        if grant.persistent { try store.save(grants.filter(\.persistent)) }
    }

    public func resetConnections() {
        tokens.removeAll()
        passes.removeAll()
        grants.removeAll { !$0.persistent }
    }

    public func header(for grant: ClientGrant) -> String? {
        guard grants.contains(where: { $0.id == grant.id }) else { return nil }
        if let token = tokens[grant.id] { return token }
        let token = "Bearer \(UUID().uuidString)\(UUID().uuidString)"
        tokens[grant.id] = token
        return token
    }

    func resolve(_ header: String?) -> UUID? {
        guard let header else { return nil }
        return tokens.first { $0.value == header }?.key
    }

    func active(_ id: UUID) -> Bool { tokens[id] != nil }

    func client(for id: UUID) -> ClientIdentity? {
        guard active(id) else { return nil }
        return grants.first { $0.id == id }?.client
    }
}
