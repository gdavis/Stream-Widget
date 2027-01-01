import LocalMCP
import SwiftUI

/// Everything that can post to the widget.
struct IntegrationsPage: View {
    let twitch: TwitchModel
    let approvals: ClientApprovals
    let agentSetup: AgentSetupModel
    @Bindable var projects: ProjectsModel

    var body: some View {
        Form {
            Section {
                Text("Everything that posts to the widget. Twitch fills the community pane. Agents connected over MCP, Git and Xcode fill the project pane.")
                    .foregroundStyle(.secondary)
            }
            TwitchSettings(twitch: twitch)
            AgentSetupSection(setup: agentSetup)
            ApprovedClientsSection(approvals: approvals, includesSetup: false)
            Section {
                Toggle(isOn: $projects.showsCommits) {
                    Text("Git")
                    Text("Shows the branch name when there’s a new commit. Commit messages are never shown.")
                }
                Toggle(isOn: $projects.showsBuilds) {
                    Text("Xcode")
                    Text("Shows the scheme name when a build fails, and when it’s fixed. Other builds aren’t shown.")
                }
            } header: {
                SectionHeader(title: "Services", subtitle: "Picked up from your watched projects and posted to the project pane.")
            }
            ProjectsSection(projects: projects)
        }
        .formStyle(.grouped)
    }
}

/// A section's title with a line that explains it.
struct SectionHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(subtitle)
                .font(.callout)
                .fontWeight(.regular)
                .foregroundStyle(.secondary)
        }
    }
}
