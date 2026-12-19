import StreamEvents
import SwiftUI

/// A message being written, before it's posted or saved.
struct EntryDraft {
    private static let limit = 160
    var text = ""
    var work: StreamEvent.Work?

    var message: String {
        text.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }
    var excess: Int { message.count - Self.limit }
    var isValid: Bool { !message.isEmpty && excess <= 0 }
}

struct EntryFields: View {
    let title: LocalizedStringKey
    let prompt: LocalizedStringKey
    @Binding var draft: EntryDraft
    let submit: () -> Void

    var body: some View {
        Picker("Type of work", selection: $draft.work) {
            Text("No type").tag(StreamEvent.Work?.none)
            Divider()
            ForEach(StreamEvent.Work.allCases, id: \.self) { work in
                Text("\(work.emoji) \(Text(work.title))").tag(work)
            }
        }
        .labelsHidden()
        .fixedSize()
        TextField(title, text: $draft.text, prompt: Text(prompt))
            .textFieldStyle(.roundedBorder)
            .labelsHidden()
            .onSubmit(submit)
        if draft.excess > 0 {
            Text("\(draft.excess) over").font(.caption).foregroundStyle(.red).monospacedDigit()
        }
    }
}
