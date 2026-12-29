import Foundation

public struct TwitchError: LocalizedError, Equatable {
    public let status: Int
    public let message: String

    public var errorDescription: String? { "Twitch answered with error \(status). \(message)" }
}

/// The requests Stream Widget makes to Twitch for a signed-in account.
public struct TwitchAPI: Sendable {
    public typealias Send = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    struct SignInCode: Decodable {
        let deviceCode: String
        let userCode: String
        let verificationUri: URL
        let interval: Int
        let expiresIn: Int
    }

    struct Tokens: Decodable {
        let accessToken: String
        let refreshToken: String
    }

    private struct Failure: Decodable { let message: String }
    private struct List<Item: Decodable>: Decodable { let data: [Item] }

    private struct Badge: Decodable {
        struct Version: Decodable {
            let id: String
            let picture: URL

            private enum CodingKeys: String, CodingKey {
                case id
                // the decoder turns `image_url_2x` into this before matching it
                case picture = "imageUrl2X"
            }
        }

        let setId: String
        let versions: [Version]
    }

    private struct Profile: Decodable { let profileImageUrl: URL }

    private struct Subscription: Encodable {
        struct Transport: Encodable {
            let method = "websocket"
            let sessionID: String

            enum CodingKeys: String, CodingKey {
                case method
                case sessionID = "session_id"
            }
        }

        let type: String
        let version: String
        let condition: [String: String]
        let transport: Transport
    }

    private static let session = URLSession(configuration: .ephemeral)
    private static let login = URL(string: "https://id.twitch.tv/oauth2")!
    private static let data = URL(string: "https://api.twitch.tv/helix")!
    private static let scopes = Set(TwitchTopic.allCases.map(\.scope)).sorted().joined(separator: " ")

    // Twitch treats client IDs as public, so this isn't a secret
    private let clientID = "tuids05zaqcw2v8gogbh0rsbcewvlv"
    private let send: Send

    /// - Parameter send: Replaces the network, for tests.
    public init(send: Send? = nil) {
        self.send = send ?? { try await Self.session.data(for: $0) }
    }

    func startSignIn() async throws -> SignInCode {
        try await Self.decode(perform(form("device", ["scopes": Self.scopes])))
    }

    /// Returns nothing while Twitch is still waiting for the user to approve.
    func finishSignIn(_ code: SignInCode) async throws -> Tokens? {
        do {
            return try await Self.decode(perform(form("token", [
                "scopes": Self.scopes,
                "device_code": code.deviceCode,
                "grant_type": "urn:ietf:params:oauth:grant-type:device_code"
            ])))
        } catch let error as TwitchError where error.message == "authorization_pending" {
            return nil
        }
    }

    func refresh(_ refreshToken: String) async throws -> Tokens {
        try await Self.decode(perform(form("token", ["grant_type": "refresh_token", "refresh_token": refreshToken])))
    }

    func revoke(_ accessToken: String) async throws {
        _ = try await perform(form("revoke", ["token": accessToken]))
    }

    func user(for accessToken: String) async throws -> TwitchUser {
        try await Self.decode(perform(authorized(Self.login.appending(path: "validate"), accessToken)))
    }

    func subscribe(to topic: TwitchTopic, for user: TwitchUser, socket: String, accessToken: String) async throws {
        var request = authorized(Self.data.appending(path: "eventsub/subscriptions"), accessToken)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(Subscription(
            type: topic.rawValue, version: topic.version, condition: topic.condition(for: user), transport: .init(sessionID: socket)
        ))
        _ = try await perform(request)
    }

    /// The pictures for every badge a chatter on this channel can have, by names such as `subscriber/12`.
    func badges(for user: TwitchUser, accessToken: String) async throws -> [String: URL] {
        let badges = Self.data.appending(path: "chat/badges")
        let shared: List<Badge> = try await Self.decode(perform(authorized(badges.appending(path: "global"), accessToken)))
        let channel = badges.appending(queryItems: [URLQueryItem(name: "broadcaster_id", value: user.id)])
        let own: List<Badge> = try await Self.decode(perform(authorized(channel, accessToken)))
        let pictures = (shared.data + own.data).flatMap { set in set.versions.map { ("\(set.setId)/\($0.id)", $0.picture) } }
        return Dictionary(pictures) { _, own in own }
    }

    /// Where a viewer's profile picture is, or nothing if their account is gone.
    func picture(ofUser id: String, accessToken: String) async throws -> URL? {
        let url = Self.data.appending(path: "users").appending(queryItems: [URLQueryItem(name: "id", value: id)])
        let profiles: List<Profile> = try await Self.decode(perform(authorized(url, accessToken)))
        return profiles.data.first?.profileImageUrl
    }

    static func decode<Value: Decodable>(_ data: Data) throws -> Value {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(Value.self, from: data)
    }

    private func authorized(_ url: URL, _ accessToken: String) -> URLRequest {
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue(clientID, forHTTPHeaderField: "Client-Id")
        return request
    }

    private func form(_ path: String, _ fields: [String: String]) -> URLRequest {
        var request = URLRequest(url: Self.login.appending(path: path))
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let body = fields.merging(["client_id": clientID]) { $1 }.map { name, value in
            "\(name)=\(value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")"
        }
        request.httpBody = Data(body.joined(separator: "&").utf8)
        return request
    }

    private func perform(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await send(request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard 200..<300 ~= status else {
            let failure: Failure? = try? Self.decode(data)
            throw TwitchError(status: status, message: failure?.message ?? "")
        }
        return data
    }
}
