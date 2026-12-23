import StreamProjects
import SwiftUI

struct ProjectsSection: View {
    let projects: ProjectsModel
    @State private var isChoosing = false

    var body: some View {
        Section {
            ForEach(projects.folders, id: \.url) { folder in
                if let repositories = folder.repositories {
                    ScannedFolderRow(url: folder.url, repositories: repositories, projects: projects)
                } else {
                    ProjectRow(url: folder.url, needsRepository: projects.showsCommits) { projects.remove(folder.url) }
                }
            }
            if projects.folders.isEmpty, projects.showsCommits || projects.showsBuilds {
                Label("Add a project to see its commits and builds.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
            if let errorMessage = projects.errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            }
            Button("Add Project…", systemImage: "plus") { isChoosing = true }
        } header: {
            SectionHeader(
                title: "Projects to Watch",
                subtitle: "Git commit and Xcode build messages come from these folders and their Git worktrees, for the services turned on above, during a live session."
            )
        }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.folder], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls):
                Task { await projects.add(urls) }
            case .failure(let error):
                projects.report(error)
            }
        }
        .alert(
            projects.proposal?.title ?? "",
            isPresented: Binding(get: { projects.proposal != nil }, set: { if !$0 { projects.dismissProposal() } }),
            presenting: projects.proposal
        ) { proposal in
            Button("Watch Repositories") { projects.approve(proposal) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("When you commit in one of them, its folder name appears on your stream. Branch names stay hidden unless you turn them on. Xcode scheme names appear when a build fails or is fixed. Repositories you add later aren’t watched until you refresh.")
        }
    }
}

private struct ProjectRow: View {
    let url: URL
    let needsRepository: Bool
    let remove: () -> Void
    @State private var hasRepository = true

    var body: some View {
        FolderHeading(url: url, remove: remove) {
            if needsRepository, !hasRepository {
                Text("No Git repository here, so commits won’t show. Add the folder again to look for repositories inside it.")
                    .foregroundStyle(.orange)
            }
        }
        .task { hasRepository = ProjectWatcher.hasRepository(in: url) }
    }
}

private struct ScannedFolderRow: View {
    let url: URL
    let repositories: WatchedFolder.Repositories
    let projects: ProjectsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FolderHeading(url: url, remove: { projects.remove(url) }, refresh: { Task { await projects.refresh(url) } }) {
                Text("\(ProjectsModel.repositories(repositories.paths.count)) · Folder names appear on stream")
            }
            Divider()
            DisclosureGroup {
                VStack(spacing: 0) {
                    ForEach(repositories.paths, id: \.self) { path in
                        Divider()
                        Toggle(path, isOn: Binding(
                            get: { !repositories.switchedOff.contains(path) },
                            set: { isOn in
                                projects.update(url) {
                                    if isOn { $0.switchedOff.remove(path) } else { $0.switchedOff.insert(path) }
                                }
                            }
                        ))
                        .padding(.vertical, 8)
                    }
                }
            } label: {
                Text("Repositories").font(.headline)
                Text("Opening this shows their names on screen").font(.caption).foregroundStyle(.secondary)
            }
            .disclosureGroupStyle(HeaderDisclosureStyle())
            Divider()
            Toggle(isOn: Binding(
                get: { repositories.showsBranches },
                set: { shows in projects.update(url) { $0.showsBranches = shows } }
            )) {
                Text("Show branch names")
                Text("Adds the branch to commit messages in the widget’s project pane.")
            }
        }
    }
}

/// A disclosure whose whole header opens it, with its content lined up under the label.
private struct HeaderDisclosureStyle: DisclosureGroupStyle {
    private static let chevronWidth: CGFloat = 12
    private static let spacing: CGFloat = 8

    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                configuration.isExpanded.toggle()
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: Self.spacing) {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(configuration.isExpanded ? 90 : 0))
                        .animation(.default, value: configuration.isExpanded)
                        .frame(width: Self.chevronWidth)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) { configuration.label }
                    Spacer()
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(configuration.isExpanded ? "Expanded" : "Collapsed")
            if configuration.isExpanded {
                // NOTE: Animating the list's height makes the Form lose its scroll position, so the list only fades in.
                configuration.content
                    .padding(.leading, Self.chevronWidth + Self.spacing)
                    .modifier(FadeIn())
            }
        }
    }
}

private struct FadeIn: ViewModifier {
    @State private var isShown = false

    func body(content: Content) -> some View {
        content
            .opacity(isShown ? 1 : 0)
            .onAppear { withAnimation { isShown = true } }
    }
}

private struct FolderHeading<Note: View>: View {
    let url: URL
    let remove: () -> Void
    var refresh: (() -> Void)?
    @ViewBuilder let note: Note

    var body: some View {
        LabeledContent {
            if let refresh {
                Button("Refresh", systemImage: "arrow.clockwise", action: refresh)
                    .accessibilityLabel("Scan \(url.lastPathComponent) again")
            }
            Button("Remove", role: .destructive, action: remove)
                .accessibilityLabel("Stop watching \(url.lastPathComponent)")
        } label: {
            Text(url.lastPathComponent)
            Text(url.path(percentEncoded: false)).textSelection(.enabled)
            note
        }
    }
}
