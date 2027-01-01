import StreamSpeech
import SwiftUI

struct SpeechRuleEditor: View {
    @State var rule: SpeechRule
    let voices: [HailVoice]
    let save: (SpeechRule) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Picker("Read", selection: $rule.trigger) {
                    ForEach(SpeechRule.Trigger.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if rule.trigger == .reward {
                    TextField(text: $rule.reward, prompt: Text("Any reward")) {
                        Text("Reward")
                        Text("Its exact title on Twitch.")
                    }
                }
                if let unit = rule.trigger.unit {
                    Picker("Amount", selection: $rule.comparison) {
                        ForEach(SpeechRule.Comparison.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    if rule.comparison != .any {
                        LabeledContent(rule.comparison.title) {
                            TextField("Amount", value: $rule.amount, format: .number)
                                .labelsHidden()
                                .frame(width: 80)
                            Text(unit)
                        }
                    }
                }
                if rule.trigger.hasOptionalMessage {
                    Toggle("Only with a message", isOn: $rule.needsMessage)
                }
                HailVoicePicker(voice: $rule.voice, voices: voices, placeholder: "Howl’s default voice")
                if rule.trigger.canHaveMessage {
                    Toggle(isOn: $rule.viewersChooseVoice) {
                        Text("Viewers can choose the voice")
                        Text("By naming one in their message, such as voiceZoey.")
                    }
                }
            }
            .formStyle(.grouped)
            .onChange(of: rule.trigger) { rule.viewersChooseVoice = rule.trigger.usuallyLetsViewersChooseVoice }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    rule.reward = rule.reward.trimmingCharacters(in: .whitespacesAndNewlines)
                    save(rule)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(rule.amount <= 0)
            }
            .padding()
        }
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
    }
}
