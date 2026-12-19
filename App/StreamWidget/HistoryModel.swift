import Foundation
import Observation
import StreamHistory

@MainActor
@Observable
final class HistoryModel {
    private static let retentionKey = "HistoryRetentionDays"
    private(set) var retention = (UserDefaults.standard.object(forKey: retentionKey) as? Int)
        .flatMap(HistoryRetention.init) ?? .week
    private(set) var errorMessage: String?
    let store: HistoryStore?

    init() {
        do {
            store = try HistoryStore(url: .applicationSupportDirectory.appending(path: "Stream Widget/History.sqlite"))
        } catch {
            store = nil
            errorMessage = "History isn’t being saved. \(error.localizedDescription)"
        }
        deleteExpiredSessions()
    }

    func expiredSessionCount(for retention: HistoryRetention) -> Int {
        do { return try store?.expiredSessionCount(for: retention) ?? 0 }
        catch {
            errorMessage = error.localizedDescription
            return 0
        }
    }

    func keep(_ retention: HistoryRetention) {
        self.retention = retention
        UserDefaults.standard.set(retention.rawValue, forKey: Self.retentionKey)
        deleteExpiredSessions()
    }

    func deleteExpiredSessions() {
        do { try store?.deleteExpiredSessions(for: retention) }
        catch { errorMessage = "Old sessions couldn’t be deleted. \(error.localizedDescription)" }
    }
}
