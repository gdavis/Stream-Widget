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

    var body: some Scene {
        MenuBarExtra {
            StatusMenu(runtime: delegate.runtime)
        } label: {
            StatusIcon(events: delegate.runtime.events)
        }
        Window("Dashboard", id: Dashboard.windowID) {
            Dashboard(runtime: delegate.runtime)
        }
        .defaultSize(width: 580, height: 620)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        Settings {
            AccessSettings(approvals: delegate.runtime.server.approvals)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let runtime = Runtime()

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1" else { return }
        runtime.server.start()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let task = runtime.server.stop() else { return .terminateNow }
        Task {
            await task.value
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
