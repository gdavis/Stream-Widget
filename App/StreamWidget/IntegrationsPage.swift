import LocalMCP
import SwiftUI

/// Everything that can post to the project pane.
struct IntegrationsPage: View {
    let approvals: ClientApprovals
    @Bindable var projects: ProjectsModel

    var body: some View {
        Form {
            ApprovedClientsSection(approvals: approvals)
            Section("Services") {
                Toggle(isOn: $projects.showsCommits) {
                    Text("Git")
                    Text("Shows the branch name when there’s a new commit. Commit messages are never shown.")
                }
                Toggle(isOn: $projects.showsBuilds) {
                    Text("Xcode")
                    Text("Shows the scheme name when a build fails, and when it’s fixed. Other builds aren’t shown.")
                }
            }
            ProjectsSection(projects: projects)
        }
        .formStyle(.grouped)
    }
}
