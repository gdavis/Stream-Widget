import Foundation

public struct Milestone: Identifiable, Sendable {
    public let id = UUID()
    public let timestamp = Date()
    public let message: String
}
