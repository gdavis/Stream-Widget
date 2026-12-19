import Foundation
import Testing
@testable import StreamServer

private final class MemoryStore: GrantStore {
    var saved: [ClientGrant] = []
    var failure: (any Error)?

    func load() throws -> [ClientGrant] {
        if let failure { throw failure }
        return saved
    }

    func save(_ grants: [ClientGrant]) throws {
        if let failure { throw failure }
        saved = grants
    }
}

@MainActor
struct ClientAccessTests {
    private let store = MemoryStore()
    private let claude = ClientIdentity(path: "/versions/1/claude", signingID: "com.anthropic.claude-code", team: "TEAM1")

    @Test(arguments: [
        ("/claude/versions/2.1.32", "TEAM", "claude-code"),
        ("/claude/versions/2.1.32", nil, "2.1.32"),
        ("/claude-code/2.1.353/claude", "TEAM", "claude")
    ] as [(String, String?, String)])
    func versionedExecutablesAreNamedByTheirSignature(path: String, team: String?, name: String) {
        #expect(ClientIdentity(path: path, signingID: "com.anthropic.claude-code", team: team).name == name)
    }

    @Test func signedClientMatchesAfterItsPathChanges() {
        let updated = ClientIdentity(path: "/versions/2/claude", signingID: claude.signingID, team: claude.team)
        #expect(claude.matches(updated))
    }

    @Test(arguments: [
        ClientIdentity(path: "/versions/1/claude", signingID: "com.anthropic.claude-code", team: "TEAM2"),
        ClientIdentity(path: "/versions/1/claude", signingID: "other", team: "TEAM1"),
        ClientIdentity(path: "/versions/1/claude", signingID: nil, team: nil)
    ])
    func differentSignerAtTheSamePathDoesNotMatch(other: ClientIdentity) {
        #expect(!claude.matches(other))
        #expect(!other.matches(claude))
    }

    @Test func unsignedClientMatchesOnlyItsExactPath() {
        let tool = ClientIdentity(path: "/opt/tool", signingID: nil, team: nil)
        #expect(tool.matches(tool))
        #expect(!tool.matches(ClientIdentity(path: "/tmp/tool", signingID: nil, team: nil)))
    }

    @Test func savedApprovalSurvivesRelaunchWithANewToken() throws {
        let first = ClientAccess(store: store)
        let header = first.header(for: try first.approve(claude, persist: true))

        let second = ClientAccess(store: store)
        try second.load()
        let grant = try #require(second.remembered(claude))
        #expect(second.resolve(header) == nil)
        #expect(second.resolve(second.header(for: grant)) == grant.id)
    }

    @Test func singleApprovalIsNeverSavedAndEndsWithTheServer() throws {
        let access = ClientAccess(store: store)
        let header = access.header(for: try access.approve(claude, persist: false))
        #expect(access.resolve(header) != nil)
        #expect(access.remembered(claude) == nil)
        #expect(store.saved.isEmpty)

        access.resetConnections()
        #expect(access.resolve(header) == nil)
        #expect(access.grants.isEmpty)
    }

    @Test func lateApprovalWorksOnceForThatClientOnly() {
        let access = ClientAccess(store: store)
        let codex = ClientIdentity(path: "/codex", signingID: "codex", team: "TEAM3")
        access.allowNextConnection(from: claude)
        #expect(!access.redeemPass(for: codex))
        #expect(access.redeemPass(for: claude))
        #expect(!access.redeemPass(for: claude))
        #expect(store.saved.isEmpty)
    }

    @Test func lateApprovalExpires() {
        let access = ClientAccess(store: store)
        let start = ContinuousClock.now
        access.allowNextConnection(from: claude, now: start)
        #expect(!access.redeemPass(for: claude, now: start.advanced(by: .seconds(120))))
    }

    @Test func stoppingTheServerCancelsLateApprovals() {
        let access = ClientAccess(store: store)
        access.allowNextConnection(from: claude)
        access.resetConnections()
        #expect(!access.redeemPass(for: claude))
    }

    @Test func revokingStopsOnlyThatClient() throws {
        let access = ClientAccess(store: store)
        let codex = ClientIdentity(path: "/codex", signingID: "codex", team: "TEAM3")
        let removed = try access.approve(claude, persist: true)
        let kept = try access.approve(codex, persist: true)
        let removedHeader = access.header(for: removed)
        let keptHeader = access.header(for: kept)

        try access.revoke(removed)
        #expect(access.resolve(removedHeader) == nil)
        #expect(access.header(for: removed) == nil)
        #expect(access.resolve(keptHeader) == kept.id)
        #expect(store.saved.map(\.id) == [kept.id])
    }

    @Test func failedSaveGrantsNothing() {
        store.failure = CocoaError(.fileWriteUnknown)
        let access = ClientAccess(store: store)
        #expect(throws: CocoaError.self) { try access.approve(claude, persist: true) }
        #expect(access.grants.isEmpty)
    }

    @Test func missingOrUnknownHeadersAreRejected() {
        let access = ClientAccess(store: store)
        #expect(access.resolve(nil) == nil)
        #expect(access.resolve("Bearer unknown") == nil)
    }
}
