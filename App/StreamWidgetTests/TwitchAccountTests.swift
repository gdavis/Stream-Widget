import Foundation
@testable import StreamTwitch
import Testing

/// Stands in for Twitch's login pages. Each refresh token works once, like the real ones.
private actor FakeTwitch {
    private(set) var requests: [String] = []
    private var valid: Set<String> = []
    private var refreshable: Set<String> = []
    private var approvals: Int
    private var count = 0
    private var isOffline = false

    init(checksBeforeApproval: Int = 0) { approvals = checksBeforeApproval }

    func invalidateAccess() { valid = [] }
    func invalidateEverything() { valid = []; refreshable = [] }
    func goOffline() { isOffline = true }

    func answer(_ request: URLRequest) throws -> (Data, URLResponse) {
        guard !isOffline else { throw URLError(.notConnectedToInternet) }
        let url = request.url!
        let body = String(decoding: request.httpBody ?? Data(), as: UTF8.self)
        requests.append(url.lastPathComponent)
        switch url.lastPathComponent {
        case "device":
            return reply(200, #"{"device_code":"d","user_code":"U","verification_uri":"https://www.twitch.tv/activate","interval":0,"expires_in":60}"#)
        case "token" where body.contains("refresh_token=refresh"):
            let token = body.split(separator: "&").first { $0.hasPrefix("refresh_token=") }!.dropFirst("refresh_token=".count)
            return refreshable.remove(String(token)) != nil ? newTokens() : reply(400, #"{"status":400,"message":"Invalid refresh token"}"#)
        case "token":
            approvals -= 1
            return approvals < 0 ? newTokens() : reply(400, #"{"status":400,"message":"authorization_pending"}"#)
        case "validate":
            let token = request.value(forHTTPHeaderField: "Authorization")!.dropFirst("Bearer ".count)
            return valid.contains(String(token))
                ? reply(200, #"{"client_id":"c","login":"pixelpilot","user_id":"42","scopes":[],"expires_in":100}"#)
                : reply(401, #"{"status":401,"message":"invalid access token"}"#)
        case "global":
            return reply(200, Self.badges(("vip", "1", "shared-vip"), ("subscriber", "0", "shared-sub")))
        case "badges":
            return reply(200, url.query() == "broadcaster_id=42" ? Self.badges(("subscriber", "0", "own-sub")) : "")
        case "users":
            return reply(200, url.query() == "id=7" ? #"{"data":[{"id":"7","profile_image_url":"https://a/7.png"}]}"# : #"{"data":[]}"#)
        default:
            return reply(200, "")
        }
    }

    private static func badges(_ badges: (set: String, version: String, picture: String)...) -> String {
        let sets = badges.map {
            #"{"set_id":"\#($0.set)","versions":[{"id":"\#($0.version)","image_url_1x":"https://a/1","image_url_2x":"https://a/\#($0.picture)","title":""}]}"#
        }
        return #"{"data":[\#(sets.joined(separator: ","))]}"#
    }

    private func newTokens() -> (Data, URLResponse) {
        count += 1
        valid.insert("access\(count)")
        refreshable.insert("refresh\(count)")
        return reply(200, #"{"access_token":"access\#(count)","refresh_token":"refresh\#(count)","expires_in":100,"scope":[],"token_type":"bearer"}"#)
    }

    private func reply(_ status: Int, _ body: String) -> (Data, URLResponse) {
        (Data(body.utf8), HTTPURLResponse(url: URL(string: "https://id.twitch.tv")!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }
}

private final class MemoryStore: TwitchLoginStore {
    var login: TwitchLogin?
    func load() -> TwitchLogin? { login }
    func save(_ login: TwitchLogin?) { self.login = login }
}

@MainActor
struct TwitchAccountTests {
    private let store = MemoryStore()

    private func account(_ twitch: FakeTwitch) -> TwitchAccount {
        TwitchAccount(store: store, api: TwitchAPI { try await twitch.answer($0) })
    }

    private func wait(for condition: () -> Bool) async throws {
        for _ in 0..<200 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(condition())
    }

    private func signedIn(_ twitch: FakeTwitch) async throws -> TwitchAccount {
        let account = account(twitch)
        account.signIn { _ in }
        try await wait { account.user != nil }
        return account
    }

    @Test func signingInWaitsForApprovalAndSavesTheLogin() async throws {
        let account = account(FakeTwitch(checksBeforeApproval: 3))
        var opened: [URL] = []
        account.signIn { opened.append($0) }
        try await wait { account.user != nil }
        #expect(opened.map(\.absoluteString) == ["https://www.twitch.tv/activate"])
        #expect(account.user?.name == "pixelpilot")
        #expect(store.login?.user.id == "42")
        #expect(account.errorMessage == nil)
    }

    @Test func cancellingLeavesNoLogin() async throws {
        let account = account(FakeTwitch(checksBeforeApproval: .max))
        account.signIn { _ in }
        try await wait { account.state != .signedOut }
        account.cancelSignIn()
        try await Task.sleep(for: .milliseconds(50))
        #expect(account.state == .signedOut)
        #expect(account.errorMessage == nil)
        #expect(store.login == nil)
    }

    @Test func aSavedLoginIsUsedAfterARelaunch() async throws {
        let twitch = FakeTwitch()
        _ = try await signedIn(twitch)
        let relaunched = account(twitch)
        relaunched.restore()
        #expect(relaunched.user?.name == "pixelpilot")
    }

    @Test func aChannelsOwnBadgesReplaceTheSharedOnes() async throws {
        let account = try await signedIn(FakeTwitch())
        let badges = try await account.badges().mapValues(\.lastPathComponent)
        #expect(badges == ["vip/1": "shared-vip", "subscriber/0": "own-sub"])
    }

    @Test func viewersPicturesAreLookedUp() async throws {
        let account = try await signedIn(FakeTwitch())
        #expect(try await account.picture(ofUser: "7") == URL(string: "https://a/7.png"))
        #expect(try await account.picture(ofUser: "8") == nil)
    }

    @Test func requestsThatFailTogetherShareOneRenewal() async throws {
        let twitch = FakeTwitch()
        let account = try await signedIn(twitch)
        await twitch.invalidateAccess()
        try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<5 {
                group.addTask { try await account.authorized { try await $0.user(for: $1).name } }
            }
            for try await name in group { #expect(name == "pixelpilot") }
        }
        #expect(await twitch.requests.count { $0 == "token" } == 2)
        #expect(store.login?.refreshToken == "refresh2")
    }

    @Test func aRefusedRenewalAsksForANewSignIn() async throws {
        let twitch = FakeTwitch()
        let account = try await signedIn(twitch)
        var changes = 0
        account.onChange = { changes += 1 }
        await twitch.invalidateEverything()
        await #expect(throws: (any Error).self) { try await account.authorized { try await $0.user(for: $1) } }
        #expect(account.state == .expired)
        #expect(store.login == nil)
        #expect(changes == 1)
    }

    @Test func beingOfflineKeepsTheLogin() async throws {
        let twitch = FakeTwitch()
        let account = try await signedIn(twitch)
        await twitch.goOffline()
        await #expect(throws: URLError.self) { try await account.authorized { try await $0.user(for: $1) } }
        #expect(account.user != nil)
        #expect(store.login != nil)
    }

    @Test func signingOutDeletesAndRevokesTheLogin() async throws {
        let twitch = FakeTwitch()
        let account = try await signedIn(twitch)
        account.signOut()
        #expect(account.state == .signedOut)
        #expect(store.login == nil)
        for _ in 0..<100 where await !twitch.requests.contains("revoke") { try await Task.sleep(for: .milliseconds(10)) }
        #expect(await twitch.requests.contains("revoke"))
    }
}
