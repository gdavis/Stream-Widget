import StreamEvents
import SwiftUI

struct EntryComposer: View {
    let events: EventManager
    @State private var draft = EntryDraft()

    var body: some View {
        HStack {
            EntryFields(
                title: "Your milestone",
                prompt: events.session == nil ? "Start a session to add your own" : "Add your own milestone",
                draft: $draft,
                submit: add
            )
            Button("Add", action: add)
                .disabled(!draft.isValid)
        }
        .disabled(events.session == nil)
    }

    private func add() {
        guard draft.isValid, (try? events.add(draft.message, source: .manual, work: draft.work)) != nil else { return }
        draft = EntryDraft()
    }
}
