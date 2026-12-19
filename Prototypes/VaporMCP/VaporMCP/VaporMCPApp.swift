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
                FileHandle.standardError.write(Data("Check VaporMCP for an access request, then reconnect.\n".utf8))
                exit(1)
            }
        default:
            VaporMCPApp.main()
        }
    }
}

struct VaporMCPApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Window("Vapor MCP", id: "dashboard") {
            Dashboard(model: delegate.model, widget: delegate.widget)
        }
        .defaultSize(width: 580, height: 590)
        .defaultPosition(UnitPoint(x: 0.12, y: 0.5))
        Settings {
            AccessSettings(approvals: delegate.model.approvals)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = DashboardModel()
    let widget = WidgetController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1" else { return }
        model.start()
        widget.show(model: model)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let task = model.stop() else { return .terminateNow }
        Task {
            await task.value
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
