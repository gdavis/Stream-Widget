import StreamEvents
import SwiftUI

/// A promo being written, before it's saved.
struct PromoDraft: Identifiable {
    let id: PromoMessage.ID
    let title: String
    let isOn: Bool
    var text: AttributedString

    var message: PromoMessage? { PromoMessage(id: id, isOn: isOn, text: text) }

    init() {
        id = UUID()
        title = "Add Promo"
        isOn = true
        text = AttributedString()
    }

    init(_ message: PromoMessage) {
        id = message.id
        title = "Edit Promo"
        isOn = message.isOn
        text = message.text
    }
}

struct PromoEditor: View {
    private static let fontSize: CGFloat = 16
    let font: WidgetFont
    let save: (PromoMessage) -> Void
    @State private var draft: PromoDraft
    @State private var selection = AttributedTextSelection()
    @Environment(\.dismiss) private var dismiss

    init(draft: PromoDraft, font: WidgetFont, save: @escaping (PromoMessage) -> Void) {
        self.font = font
        self.save = save
        _draft = State(initialValue: draft)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(draft.title).font(.headline)
            HStack {
                PromoColorPicker(selection: style(PromoColorAttribute.self))
                Spacer()
                Picker("Weight", selection: weight) {
                    ForEach(PromoWeight.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            TextEditor(text: $draft.text, selection: $selection)
                .attributedTextFormattingDefinition(PromoFormatting(font: font, size: Self.fontSize))
                .textInputFormattingControlVisibility(.hidden, for: .all)
                .font(font.font(size: Self.fontSize, weight: PromoWeight.standard.fontWeight))
                .foregroundStyle(.white)
                .scrollContentBackground(.hidden)
                .frame(height: 110)
                .padding(6)
                .background(.quinary)
                .background(Color(nsColor: .windowBackgroundColor))
                .clipShape(.rect(cornerRadius: 10))
                // promo colors are too light to read on a light background
                .environment(\.colorScheme, .dark)
                .accessibilityLabel("Promo text")
            Text("Select text to change its color or weight. Each line shows by itself, one after the other. Keep them short, because long lines shrink and then get cut off.")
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
        .frame(width: 560)
    }

    private var weight: Binding<PromoWeight> {
        let style = style(PromoWeightAttribute.self)
        return Binding { style.wrappedValue ?? .standard } set: { style.wrappedValue = $0 }
    }

    /// The style of the selected text, or of what's typed next when nothing is selected.
    private func style<Key: AttributedStringKey>(_ key: Key.Type) -> Binding<Key.Value?> where Key.Value: Sendable {
        Binding {
            selection.typingAttributes(in: draft.text)[key]
        } set: { value in
            draft.text.transformAttributes(in: &selection) { $0[key] = value }
        }
    }
}

private struct PromoColorPicker: View {
    private static let colors: [PromoColor?] = [nil] + PromoColor.allCases
    @Binding var selection: PromoColor?

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Self.colors, id: \.self) { choice in
                Button {
                    selection = choice
                } label: {
                    Circle()
                        .fill(choice.color)
                        .strokeBorder(.black.opacity(0.2))
                        .frame(width: 16, height: 16)
                        .padding(3)
                        .overlay { Circle().strokeBorder(.tint, lineWidth: 2).opacity(choice == selection ? 1 : 0) }
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .help(choice.title)
                .accessibilityLabel(choice.title)
                .accessibilityAddTraits(choice == selection ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Color")
    }
}
