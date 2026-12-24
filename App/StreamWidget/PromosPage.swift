import StreamEvents
import SwiftUI

/// The promos that take turns in the widget's header.
struct PromosPage: View {
    @Bindable var promos: PromosModel
    let widget: WidgetController
    @State private var draft: PromoDraft?

    var body: some View {
        Form {
            Section {
                Picker("Show a promo every", selection: $promos.interval) {
                    Text("Never").tag(0)
                    Divider()
                    ForEach([1, 2, 5, 10, 15, 30], id: \.self) {
                        Text(Duration.seconds($0 * 60), format: .units(allowed: [.minutes], width: .wide))
                    }
                }
                Picker("Show each line for", selection: $promos.lineDuration) {
                    ForEach([2, 3, 4, 5, 8, 10], id: \.self) {
                        Text(Duration.seconds($0), format: .units(allowed: [.seconds], width: .wide))
                    }
                }
            } header: {
                SectionHeader(
                    title: "Timing",
                    subtitle: "During a live session, promos take turns in place of the top supporter in the widget’s header. A narrow widget has no room for either."
                )
            }
            Section("Messages") {
                ForEach(promos.messages) { message in
                    PromoRow(
                        lines: message.lines,
                        canPlay: widget.visible,
                        play: { promos.restart(playing: message) },
                        edit: { draft = PromoDraft(message) },
                        remove: { promos.remove(message.id) }
                    )
                }
                Button("Add Promo…", systemImage: "plus") { draft = PromoDraft() }
            }
        }
        .formStyle(.grouped)
        .sheet(item: $draft) { PromoEditor(draft: $0, save: promos.save) }
    }
}

private struct PromoRow: View {
    let lines: [String]
    let canPlay: Bool
    let play: () -> Void
    let edit: () -> Void
    let remove: () -> Void

    var body: some View {
        let title = lines.first ?? ""
        LabeledContent {
            Button("Play", systemImage: "play.fill", action: play)
                .disabled(!canPlay)
                .help(canPlay ? "Show this promo on the widget now" : "Show the widget to play a promo")
                .accessibilityLabel("Play \(title)")
            Button("Edit…", action: edit)
                .accessibilityLabel("Edit \(title)")
            Button("Remove", role: .destructive, action: remove)
                .accessibilityLabel("Remove \(title)")
        } label: {
            Text(title)
            if lines.count > 1 {
                Text(lines.dropFirst().joined(separator: "\n"))
            }
        }
    }
}

/// A promo being written, before it's saved.
private struct PromoDraft: Identifiable {
    let id: PromoMessage.ID
    let title: String
    var text: String

    var message: PromoMessage? { PromoMessage(id: id, text: text) }

    init() {
        id = UUID()
        title = "Add Promo"
        text = ""
    }

    init(_ message: PromoMessage) {
        id = message.id
        title = "Edit Promo"
        text = message.text
    }
}

private struct PromoEditor: View {
    let save: (PromoMessage) -> Void
    @State private var draft: PromoDraft
    @Environment(\.dismiss) private var dismiss

    init(draft: PromoDraft, save: @escaping (PromoMessage) -> Void) {
        self.save = save
        _draft = State(initialValue: draft)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(draft.title).font(.headline)
            TextEditor(text: $draft.text)
                .font(.body)
                .frame(height: 110)
                .padding(6)
                .background(.background, in: .rect(cornerRadius: 6))
                .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(.separator) }
                .accessibilityLabel("Promo text")
            Text("Each line shows by itself, one after the other. Keep them short, because long lines shrink and then get cut off.")
                .font(.callout)
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    guard let message = draft.message else { return }
                    save(message)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                // Return adds a line
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(draft.message == nil)
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}
