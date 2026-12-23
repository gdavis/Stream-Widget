import ServiceManagement
import SwiftUI

/// Whether macOS opens the app at login. The system holds the choice, so it can also change in System Settings.
struct StartupSettings: View {
    @State private var status = SMAppService.mainApp.status
    @State private var errorMessage: String?

    var body: some View {
        Section("Startup") {
            Toggle("Open at login", isOn: Binding { status == .enabled || status == .requiresApproval } set: { setOpensAtLogin($0) })
            Text("A session starts when Stream Widget opens, so with this on, the widget can show activity as soon as you log in.")
                .font(.callout)
                .foregroundStyle(.secondary)
            if status == .requiresApproval {
                Text("Allow Stream Widget in Login Items to finish turning this on.").foregroundStyle(.orange)
                Button("Open Login Items Settings…") { SMAppService.openSystemSettingsLoginItems() }
            }
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            status = SMAppService.mainApp.status
        }
    }

    private func setOpensAtLogin(_ opensAtLogin: Bool) {
        do {
            if opensAtLogin {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        status = SMAppService.mainApp.status
    }
}
