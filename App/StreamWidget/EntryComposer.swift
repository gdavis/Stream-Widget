import StreamEvents
import SwiftUI

struct EntryComposer: View {
    private static let limit = 160
    let events: EventManager
    @State private var draft = ""
    @State private var work: StreamEvent.Work?

    private var message: String {
        draft.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }
    private var excess: Int { message.count - Self.limit }

    var body: some View {
        HStack {
            Picker("Type of work", selection: $work) {
                Text("No type").tag(StreamEvent.Work?.none)
                Divider()
                ForEach(StreamEvent.Work.allCases, id: \.self) { work in
                    Text("\(work.emoji) \(Text(work.title))").tag(work)
                }
            }
            .labelsHidden()
            .fixedSize()
            TextField("Your milestone", text: $draft, prompt: Text(events.session == nil ? "Start a session to add your own" : "Add your own milestone"))
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
                .onSubmit(add)
            if excess > 0 {
                Text("\(excess) over").font(.caption).foregroundStyle(.red).monospacedDigit()
            }
            Button("Add", action: add)
                .disabled(message.isEmpty || excess > 0)
        }
        .disabled(events.session == nil)
    }

    private func add() {
        guard !message.isEmpty, excess <= 0, (try? events.add(message, source: .manual, work: work)) != nil else { return }
        draft = ""
        work = nil
    }
}
