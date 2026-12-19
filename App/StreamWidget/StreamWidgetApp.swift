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

    var body: some Scene {
        MenuBarExtra {
            StatusMenu(runtime: delegate.runtime, section: $section)
        } label: {
            StatusIcon(events: delegate.runtime.events)
        }
        Window("Stream Widget", id: MainWindow.windowID) {
            MainWindow(runtime: delegate.runtime, section: $section)
        }
        .defaultSize(width: 860, height: 640)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .commands {
            CommandGroup(replacing: .appSettings) {
                SettingsCommand(section: $section)
            }
        }
    }
}

private struct SettingsCommand: View {
    @Binding var section: AppSection
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Settings…") {
            section = .settings
            openWindow(id: MainWindow.windowID)
        }
        .keyboardShortcut(",")
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let runtime = Runtime()

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1" else { return }
        runtime.server.start()
        runtime.twitch.start()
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
