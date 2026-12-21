import AppKit
import OSLog
import StreamServer
import UserNotifications

/// Posts silent banners, and brings the agent's app forward when one is clicked.
@MainActor
final class SystemNotifications: NSObject, NotificationDelivery, UNUserNotificationCenterDelegate {
    nonisolated private static let hostAppKey = "hostApp"
    private static let logger = Logger(subsystem: "local.streamwidget.StreamWidget", category: "Notifications")
    private let center = UNUserNotificationCenter.current()

    override init() {
        super.init()
        center.delegate = self
    }

    func prepare() {
        Task {
            do { _ = try await center.requestAuthorization(options: [.alert]) }
            catch { Self.logger.error("Couldn’t ask to post notifications: \(error.localizedDescription)") }
        }
    }

    func deliver(_ notification: AgentNotification) {
        Task {
            do {
                guard try await center.requestAuthorization(options: [.alert]) else {
                    return Self.logger.info("Notifications are turned off for Stream Widget in System Settings.")
                }
                try await center.add(request(for: notification))
            } catch {
                Self.logger.error("Couldn’t post a notification: \(error.localizedDescription)")
            }
        }
    }

    private func request(for notification: AgentNotification) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.body = notification.body
        if let project = notification.subtitle {
            content.subtitle = project
            content.threadIdentifier = project
        }
        if let hostApp = notification.hostApp {
            content.userInfo = [Self.hostAppKey: hostApp]
            do {
                if let icon = try icon(ofApp: hostApp) { content.attachments = [icon] }
            } catch {
                Self.logger.error("Couldn’t attach the app’s icon: \(error.localizedDescription)")
            }
        }
        return UNNotificationRequest(identifier: notification.id, content: content, trigger: nil)
    }

    private func icon(ofApp bundleID: String) throws -> UNNotificationAttachment? {
        let workspace = NSWorkspace.shared
        guard let url = workspace.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        var frame = CGRect(x: 0, y: 0, width: 128, height: 128)
        guard let image = workspace.icon(forFile: url.path).cgImage(forProposedRect: &frame, context: nil, hints: nil),
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return nil }
        let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).png")
        try png.write(to: file)
        return try UNNotificationAttachment(identifier: bundleID, url: file)
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard let hostApp = response.notification.request.content.userInfo[Self.hostAppKey] as? String else { return }
        await Self.bringForward(hostApp)
    }

    private static func bringForward(_ bundleID: String) async {
        guard let url = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == bundleID })?.bundleURL else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        do { try await NSWorkspace.shared.openApplication(at: url, configuration: configuration) }
        catch { logger.error("Couldn’t bring \(bundleID) forward: \(error.localizedDescription)") }
    }
}
