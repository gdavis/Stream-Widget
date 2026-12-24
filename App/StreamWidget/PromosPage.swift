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
                        lines: message.lines.map(\.text),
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
        .sheet(item: $draft) { PromoEditor(draft: $0, font: widget.font, save: promos.save) }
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
