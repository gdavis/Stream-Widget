import LocalMCP
import SwiftUI

@main
enum EntryPoint {
    @MainActor
    static func main() {
        switch CommandLine.arguments.dropFirst().first {
        case "--diagnose-client":
            HeaderHelper.printLaunchChain()
        case HeaderHelper.argument:
            HeaderHelper.run(for: .streamWidget)
        case StdioBridge.argument:
            StdioBridge.run(for: .streamWidget)
        default:
            WidgetFont.registerBundled()
            StreamWidgetApp.main()
        }
    }
}

extension LocalServer.Configuration {
    static let streamWidget = Self(
        appName: "Stream Widget",
        identifier: "local.streamwidget.StreamWidget",
        port: 8787,
        accessDescription: "This client can publish messages to the widget visible on your stream."
    )
}

struct StreamWidgetApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var section = AppSection.dashboard
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        MenuBarExtra {
            StatusMenu(runtime: delegate.runtime, showDashboard: showDashboard)
        } label: {
            StatusIcon(events: delegate.runtime.events)
                .onAppear {
                    delegate.showMainWindow = showMainWindow
                    delegate.runtime.widget.showDashboard = showDashboard
                }
        }
        Window("Stream Widget", id: MainWindow.windowID) {
            MainWindow(runtime: delegate.runtime, section: $section)
        }
        .defaultSize(width: 860, height: 640)
        .defaultLaunchBehavior(.presented)
        .restorationBehavior(.disabled)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    section = .settings
                    showMainWindow()
                }
                .keyboardShortcut(",")
            }
        }
    }

    private func showDashboard() {
        section = .dashboard
        showMainWindow()
    }

    private func showMainWindow() {
        openWindow(id: MainWindow.windowID)
        MainWindow.bringToFront()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let runtime = Runtime()
    var showMainWindow: () -> Void = {}

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1" else { return }
        runtime.startSession()
        // the widget can otherwise cover the window that opens with it
        MainWindow.bringToFront()
        runtime.notifier.prepare()
        runtime.twitch.start()
        runtime.speech.start()
    }

    /// Responds to a click on the Dock icon. The widget counts as a visible window, so macOS wouldn't open the main one by itself.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showMainWindow()
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        runtime.endSession()
        guard let task = runtime.server.stop() else { return .terminateNow }
        Task {
            await task.value
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
