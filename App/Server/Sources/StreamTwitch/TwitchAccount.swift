import Foundation
import Observation

public struct TwitchUser: Codable, Equatable, Sendable {
    public let id: String
    public let name: String

    // the names Twitch uses when it checks a login
    private enum CodingKeys: String, CodingKey {
        case id = "userId"
        case name = "login"
    }
}

public struct TwitchLogin: Codable, Equatable, Sendable {
    let user: TwitchUser
    var accessToken: String
    var refreshToken: String
}

public protocol TwitchLoginStore {
    func load() throws -> TwitchLogin?
    /// Saving nothing deletes the login.
    func save(_ login: TwitchLogin?) throws
}

/// The streamer's own Twitch login. It renews itself until Twitch refuses, and then asks for a new sign-in.
@MainActor
@Observable
public final class TwitchAccount {
    public enum State: Equatable {
        case signedOut
        case waitingForApproval(URL)
        case signedIn(TwitchUser)
        case expired
    }

    public private(set) var state = State.signedOut
    public private(set) var errorMessage: String?
    @ObservationIgnored public var onChange: () -> Void = {}
    @ObservationIgnored private let api: TwitchAPI
    @ObservationIgnored private let store: any TwitchLoginStore
    @ObservationIgnored private var login: TwitchLogin?
    @ObservationIgnored private var renewal: Task<Void, any Error>?
    @ObservationIgnored private var task: Task<Void, Never>?

    public var user: TwitchUser? {
        if case .signedIn(let user) = state { user } else { nil }
    }

    public init(store: any TwitchLoginStore, api: TwitchAPI = TwitchAPI()) {
        self.store = store
        self.api = api
    }

    /// Picks up the saved login, if there is one.
    public func restore() {
        do {
            guard let saved = try store.load() else { return }
            use(saved)
        } catch {
            errorMessage = "Your saved Twitch login couldn’t be read. \(error.localizedDescription)"
        }
    }

    /// Opens Twitch's approval page, then waits for the user to approve.
    public func signIn(open: @escaping (URL) -> Void) {
        errorMessage = nil
        task?.cancel()
        task = Task {
            do {
                let code = try await api.startSignIn()
                try Task.checkCancellation()
                state = .waitingForApproval(code.verificationUri)
                open(code.verificationUri)
                let tokens = try await approval(of: code)
                let user = try await api.user(for: tokens.accessToken)
                try Task.checkCancellation()
                let login = TwitchLogin(user: user, accessToken: tokens.accessToken, refreshToken: tokens.refreshToken)
                save(login)
                use(login)
            } catch {
                guard !Task.isCancelled else { return }
                state = .signedOut
                errorMessage = "Twitch sign-in didn’t finish. \(error.localizedDescription)"
            }
        }
    }

    public func cancelSignIn() {
        task?.cancel()
        state = .signedOut
    }

    public func signOut() {
        guard let login else { return }
        forget()
        state = .signedOut
        onChange()
        Task { try? await api.revoke(login.accessToken) }
    }

    /// The pictures for every badge on the signed-in account's channel, by names such as `subscriber/12`.
    public func badges() async throws -> [String: URL] {
        guard let user else { return [:] }
        return try await authorized { try await $0.badges(for: user, accessToken: $1) }
    }

    /// Where a viewer's profile picture is. Twitch only says so to a signed-in account.
    public func picture(ofUser id: String) async throws -> URL? {
        try await authorized { try await $0.picture(ofUser: id, accessToken: $1) }
    }

    /// Makes a request with the current login, renewing it once if Twitch says it's no longer valid.
    func authorized<Value>(_ request: (TwitchAPI, _ accessToken: String) async throws -> Value) async throws -> Value {
        guard let used = login?.accessToken else { throw CancellationError() }
        do {
            return try await request(api, used)
        } catch let error as TwitchError where error.status == 401 {
            try await renew(used)
            guard let current = login?.accessToken else { throw CancellationError() }
            return try await request(api, current)
        }
    }

    private func approval(of code: TwitchAPI.SignInCode) async throws -> TwitchAPI.Tokens {
        let deadline = ContinuousClock.now + .seconds(code.expiresIn)
        while ContinuousClock.now < deadline {
            try await Task.sleep(for: .seconds(code.interval))
            if let tokens = try await api.finishSignIn(code) { return tokens }
        }
        throw SignInError.expired
    }

    private func use(_ login: TwitchLogin) {
        self.login = login
        state = .signedIn(login.user)
        onChange()
        task = Task {
            // Twitch asks apps to check a login when they open and every hour after that
            while !Task.isCancelled {
                _ = try? await authorized { try await $0.user(for: $1) }
                try? await Task.sleep(for: .seconds(3_600))
            }
        }
    }

    // NOTE: Twitch accepts each refresh token once, so requests that fail together must share one renewal.
    private func renew(_ used: String) async throws {
        if let renewal { return try await renewal.value }
        guard let login, login.accessToken == used else { return }
        let renewal = Task {
            do {
                let tokens = try await api.refresh(login.refreshToken)
                guard self.login == login else { return }
                var renewed = login
                renewed.accessToken = tokens.accessToken
                renewed.refreshToken = tokens.refreshToken
                self.login = renewed
                save(renewed)
            } catch let error as TwitchError where [400, 401].contains(error.status) {
                if self.login == login { expire() }
                throw error
            }
        }
        self.renewal = renewal
        defer { self.renewal = nil }
        try await renewal.value
    }

    private func expire() {
        forget()
        state = .expired
        onChange()
    }

    private func forget() {
        task?.cancel()
        login = nil
        save(nil)
    }

    private func save(_ login: TwitchLogin?) {
        do {
            try store.save(login)
            errorMessage = nil
        } catch {
            errorMessage = "Your Twitch login couldn’t be saved. \(error.localizedDescription)"
        }
    }
}

enum SignInError: LocalizedError {
    case expired

    var errorDescription: String? { "The request expired before it was approved." }
}
