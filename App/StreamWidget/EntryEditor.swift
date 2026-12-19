import StreamEvents
import SwiftUI

struct EntryEditor: View {
    let events: EventManager
    let event: StreamEvent
    @State private var draft: EntryDraft
    @Environment(\.dismiss) private var dismiss

    private var canEdit: Bool { events.canEdit(event.id) }

    init(events: EventManager, event: StreamEvent) {
        self.events = events
        self.event = event
        _draft = State(initialValue: EntryDraft(text: event.message, work: event.work))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Edit Message").font(.headline)
            HStack {
                EntryFields(title: "Message", prompt: "Message", draft: $draft, submit: save)
            }
            if canEdit {
                Text("Changes show on the widget right away. Later updates to this message won’t replace your text.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                Text("This message was removed or its session ended, so it can’t be changed.")
                    .font(.callout)
                    .foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!draft.isValid || !canEdit)
            }
        }
        .padding(20)
        .frame(width: 620)
    }

    private func save() {
        guard draft.isValid, canEdit else { return }
        events.edit(event.id, message: draft.message, work: draft.work)
        dismiss()
    }
}
