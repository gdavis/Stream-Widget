import LocalMCP
import StreamProjects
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

private struct ProjectsSection: View {
    let projects: ProjectsModel
    @State private var isChoosing = false
    @State private var errorMessage: String?

    var body: some View {
        Section {
            ForEach(projects.folders, id: \.self) { folder in
                ProjectRow(folder: folder, needsRepository: projects.showsCommits) { projects.remove(folder) }
            }
            if projects.folders.isEmpty, projects.showsCommits || projects.showsBuilds {
                Label("Add a project to see its commits and builds.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            }
            Button("Add Project…", systemImage: "plus") { isChoosing = true }
        } header: {
            Text("Projects to Watch")
        } footer: {
            Text("Git and Xcode only post from these folders and their Git worktrees, and only during a live session.")
        }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.folder], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let folders):
                projects.add(folders)
                errorMessage = nil
            case .failure(let error):
                errorMessage = error.localizedDescription
            }
        }
    }
}

private struct ProjectRow: View {
    let folder: URL
    let needsRepository: Bool
    let remove: () -> Void
    @State private var hasRepository = true

    var body: some View {
        LabeledContent {
            Button("Remove", role: .destructive, action: remove)
                .accessibilityLabel("Stop watching \(folder.lastPathComponent)")
        } label: {
            Text(folder.lastPathComponent)
            Text(folder.path(percentEncoded: false)).textSelection(.enabled)
            if needsRepository, !hasRepository {
                Text("No Git repository here, so commits won’t show. Choose the folder that contains it.")
                    .foregroundStyle(.orange)
            }
        }
        .task { hasRepository = ProjectWatcher.hasRepository(in: folder) }
    }
}
