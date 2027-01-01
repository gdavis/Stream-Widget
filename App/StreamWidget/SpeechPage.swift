import StreamSpeech
import SwiftUI

/// What Hail reads aloud from Twitch.
struct SpeechPage: View {
    @Bindable var speech: SpeechModel
    let twitch: TwitchModel
    @State private var draft: SpeechRule?

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $speech.isOn) {
                    Text("Read messages aloud with Howl")
                    Text("Howl says each message and shows it on a card, along with your agents’ cards.")
                }
                if speech.isOn {
                    HailStatusRow(hail: speech.hail)
                }
            }
            Section {
                ForEach(speech.rules) { rule in
                    SpeechRuleRow(
                        rule: rule,
                        voice: speech.hail.voiceSummary(for: rule),
                        canTest: speech.hail.status == .connected,
                        setOn: { isOn in
                            var changed = rule
                            changed.isOn = isOn
                            speech.save(changed)
                        },
                        test: { speech.test(rule) },
                        edit: { draft = rule },
                        remove: { speech.remove(rule.id) }
                    )
                }
                Button("Add Rule…", systemImage: "plus") { draft = SpeechRule(trigger: .cheer) }
            } header: {
                SectionHeader(
                    title: "What’s read",
                    subtitle: "If several rules fit, an exact amount wins over the highest minimum. Each message waits \(SpeechModel.moderationTime) seconds first, and removing it on Twitch or from the widget stops it."
                )
            }
            SpeechPictureSection(speech: speech, isSignedIn: twitch.account.user != nil)
            VoiceCommandSection(speech: speech)
        }
        .formStyle(.grouped)
        .sheet(item: $draft) { SpeechRuleEditor(rule: $0, voices: speech.hail.voices, save: speech.save) }
    }
}

private struct HailStatusRow: View {
    let hail: HailConnection

    private var summary: (text: String, detail: String?, color: Color) {
        switch hail.status {
        case .off: ("Off", nil, .secondary)
        case .notRunning: ("Howl isn’t open", "Open Howl and it connects by itself.", .orange)
        case .connecting: ("Connecting to Howl…", nil, .orange)
        case .waitingForApproval: ("Waiting for Howl…", "If Howl asks about Stream Widget, choose Always Allow.", .orange)
        case .connected where hail.voices.isEmpty: ("Connected to Howl", "Howl is getting its voices ready.", .orange)
        case .connected: ("Connected to Howl", nil, .green)
        case .refused: ("Howl didn’t allow Stream Widget", "Try again, then choose Always Allow in Howl.", .red)
        case .outdated: ("Howl needs an update", "This version can’t read messages from other apps.", .red)
        }
    }

    var body: some View {
        LabeledContent {
            if hail.status == .refused {
                Button("Try Again") { hail.start() }
            }
        } label: {
            HStack(spacing: 8) {
                Circle().fill(summary.color).frame(width: 8, height: 8)
                Text(summary.text)
            }
            if let detail = summary.detail { Text(detail) }
        }
        if let message = hail.errorMessage {
            Text(message).foregroundStyle(.red)
        }
    }
}

private struct SpeechRuleRow: View {
    let rule: SpeechRule
    let voice: String
    let canTest: Bool
    let setOn: (Bool) -> Void
    let test: () -> Void
    let edit: () -> Void
    let remove: () -> Void

    var body: some View {
        let title = rule.summary
        LabeledContent {
            Button("Test", systemImage: "play.fill", action: test)
                .disabled(!canTest)
                .help(canTest ? "Hear a sample in Howl" : "Connect to Howl to hear a sample")
                .accessibilityLabel("Test \(title)")
            Button("Edit…", action: edit)
                .accessibilityLabel("Edit \(title)")
            Button("Remove", role: .destructive, action: remove)
                .accessibilityLabel("Remove \(title)")
            Toggle(title, isOn: Binding { rule.isOn } set: { setOn($0) })
                .labelsHidden()
                .toggleStyle(.switch)
        } label: {
            Text(title)
            Text(voice)
        }
    }
}

private struct SpeechPictureSection: View {
    @Bindable var speech: SpeechModel
    let isSignedIn: Bool
    @State private var isChoosing = false
    @State private var errorMessage: String?

    var body: some View {
        Section("Pictures") {
            Toggle(isOn: $speech.showsPictures) {
                Text("Show viewers’ Twitch pictures")
                Text("Viewers choose these themselves, and they can appear on your stream.")
                if speech.showsPictures, !isSignedIn {
                    Text("Sign in with Twitch under Integrations to get them.").foregroundStyle(.orange)
                }
            }
            LabeledContent {
                if let image = speech.standInPicture.flatMap(NSImage.init(data:)) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 32, height: 32)
                        .clipShape(.circle)
                        .accessibilityHidden(true)
                }
                Button("Choose…") { isChoosing = true }
                Button("Remove") { speech.removeStandInPicture() }
                    .disabled(speech.standInPicture == nil)
            } label: {
                Text("Stand-in picture")
                Text("Used when there’s no picture of the viewer.")
            }
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            }
        }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.image]) { result in
            do {
                try speech.chooseStandInPicture(result.get())
                errorMessage = nil
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

private extension HailConnection {
    func voiceSummary(for rule: SpeechRule) -> String {
        let voice = rule.voice.map(voiceName) ?? "Howl’s default voice"
        return rule.trigger.canHaveMessage && rule.viewersChooseVoice ? "\(voice), or the viewer’s choice" : voice
    }
}

extension SpeechRule {
    /// Such as "Cheer · at least 100 bits".
    var summary: String {
        var parts = [trigger.title]
        if trigger == .reward, !reward.isEmpty { parts.append(reward) }
        if let unit = trigger.unit, comparison != .any { parts.append("\(comparison.title.lowercased()) \(amount.formatted()) \(unit)") }
        if trigger.hasOptionalMessage, needsMessage { parts.append("with a message") }
        return parts.joined(separator: " · ")
    }
}

extension SpeechRule.Comparison {
    var title: String {
        switch self {
        case .any: "Any"
        case .atLeast: "At least"
        case .exactly: "Exactly"
        }
    }
}
