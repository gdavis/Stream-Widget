import Foundation
import Observation

public struct AgentNotification: Equatable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String?
    public let body: String
    /// The bundle identifier of the app the agent runs in, which a click brings forward.
    public let hostApp: String?
}

@MainActor
public protocol NotificationDelivery {
    func prepare()
    func deliver(_ notification: AgentNotification)
}

/// The app each approved client runs in, found when the client last asked for access.
public struct HostApps: Sendable {
    private var entries: [(client: ClientIdentity, bundleID: String)] = []

    public init() {}

    public mutating func record(_ bundleID: String?, for client: ClientIdentity) {
        entries.removeAll { $0.client.matches(client) }
        if let bundleID { entries.append((client, bundleID)) }
    }

    public func bundleID(for client: ClientIdentity) -> String? {
        entries.first { $0.client.matches(client) }?.bundleID
    }
}

/// Tells the streamer, privately, when an agent needs them. Nothing here reaches the widget or history.
@MainActor
@Observable
public final class AgentNotifier {
    public static let enabledKey = "NotifiesWhenAgentNeedsMe"

    public var isEnabled: Bool {
        didSet {
            defaults.set(isEnabled, forKey: Self.enabledKey)
            if isEnabled { delivery.prepare() }
        }
    }

    @ObservationIgnored private let delivery: any NotificationDelivery
    @ObservationIgnored private let defaults: UserDefaults

    public init(delivery: any NotificationDelivery, defaults: UserDefaults = .standard) {
        self.delivery = delivery
        self.defaults = defaults
        isEnabled = defaults.object(forKey: Self.enabledKey) as? Bool ?? true
    }

    public func prepare() {
        if isEnabled { delivery.prepare() }
    }

    public func needsAttention(_ message: String, agent: String, project: String?, hostApp: String?) {
        send(AgentNotification(id: UUID().uuidString, title: "\(agent) needs you", subtitle: project, body: message, hostApp: hostApp))
    }

    public func taskFailed(_ message: String, id: UUID, agent: String, project: String?, hostApp: String?) {
        send(AgentNotification(id: id.uuidString, title: "\(agent) task failed", subtitle: project, body: message, hostApp: hostApp))
    }

    private func send(_ notification: AgentNotification) {
        guard isEnabled else { return }
        delivery.deliver(notification)
    }
}
