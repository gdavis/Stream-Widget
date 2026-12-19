import Foundation

/// The list of finished builds that Xcode keeps for each project. Apple doesn't document it, so anything missing is skipped.
struct BuildList: Decodable {
    struct Build: Decodable {
        struct Summary: Decodable {
            let highLevelStatus: String?
            let totalNumberOfErrors: Int?
        }

        enum CodingKeys: String, CodingKey {
            case uniqueIdentifier, title, timeStoppedRecording, primaryObservable
            case scheme = "schemeIdentifier-schemeName"
        }

        let uniqueIdentifier: String?
        let title: String?
        let timeStoppedRecording: Double?
        let primaryObservable: Summary?
        let scheme: String?

        var finishedAt: Date? { timeStoppedRecording.map(Date.init(timeIntervalSinceReferenceDate:)) }

        var result: BuildResult? {
            guard title?.hasPrefix("Build ") == true else { return nil }
            return switch primaryObservable?.highLevelStatus {
            case "S", "W": .succeeded
            case "E": .failed(errors: primaryObservable?.totalNumberOfErrors ?? 0)
            default: nil
            }
        }
    }

    let logs: [String: Build]

    init?(file: URL) {
        guard let data = try? Data(contentsOf: file), let list = try? PropertyListDecoder().decode(Self.self, from: data) else { return nil }
        self = list
    }
}
