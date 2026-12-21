import Foundation
@testable import StreamServer
import Testing

struct SessionReminderTests {
    private let reminder = SessionReminder(
        url: URL.temporaryDirectory.appending(path: UUID().uuidString).appending(path: "live-session-reminder.txt")
    )

    @Test func theReminderExistsOnlyBetweenWritingAndRemoving() throws {
        reminder.write()
        #expect(try String(contentsOf: reminder.url, encoding: .utf8) == SessionReminder.text + "\n")
        reminder.remove()
        #expect(!FileManager.default.fileExists(atPath: reminder.url.path()))
        reminder.remove()
        try FileManager.default.removeItem(at: reminder.url.deletingLastPathComponent())
    }
}
