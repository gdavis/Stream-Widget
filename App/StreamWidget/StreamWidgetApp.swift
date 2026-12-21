import SwiftUI

@main
enum EntryPoint {
    @MainActor
    static func main() {
        switch CommandLine.arguments.dropFirst().first {
        case "--diagnose-client":
            for process in ClientProcess.ancestry(from: getppid()) {
                print(process.pid, process.path, process.signingID ?? "No signing identifier", process.team ?? "No verified team")
            }
        case "--mcp-headers":
            do { try HelperChannel.printHeaders() }
            catch {
                FileHandle.standardError.write(Data("Check Stream Widget for an access request, then reconnect.\n".utf8))
                exit(1)
            }
        default:
            StreamWidgetApp.main()
        }
    }
}

struct StreamWidgetApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var section = AppSection.dashboard
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        MenuBarExtra {
            StatusMenu(runtime: delegate.runtime) {
                section = .dashboard
                showMainWindow()
            }
        } label: {
            StatusIcon(events: delegate.runtime.events)
                .onAppear { delegate.showMainWindow = showMainWindow }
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
        // sessions don't survive a relaunch, so a crash may have left the last one's reminder behind
        runtime.reminder.remove()
        runtime.widget.show()
        // the widget can otherwise cover the window that opens with it
        MainWindow.bringToFront()
        runtime.notifier.prepare()
        runtime.server.start()
        runtime.twitch.start()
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
