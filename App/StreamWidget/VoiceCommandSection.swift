import StreamSpeech
import SwiftUI

/// How viewers can choose the voice for their message.
struct VoiceCommandSection: View {
    let speech: SpeechModel
    @State private var pattern = ""
    @State private var draft: VoiceNickname?

    private var problem: VoiceCommand.PatternProblem? { VoiceCommand.problem(with: pattern) }

    var body: some View {
        Section {
            TextField(text: $pattern, prompt: Text(VoiceCommand.standardPattern)) {
                Text("Viewers write")
                Text("\(VoiceCommand.placeholder) stands for the voice’s name, or a part of it that no other voice has.")
                if let problem {
                    Text(problem.explanation).foregroundStyle(.red)
                }
            }
            .onChange(of: pattern) { if problem == nil { speech.voicePattern = pattern } }
            if !speech.hail.voices.isEmpty {
                DisclosureGroup("What viewers can write") {
                    let command = speech.voiceCommand
                    ForEach(speech.hail.voices) { voice in
                        LabeledContent(voice.name) {
                            Text(command.example(for: voice)).textSelection(.enabled)
                        }
                    }
                }
            }
            ForEach(speech.nicknames) { nickname in
                LabeledContent {
                    Button("Edit…") { draft = nickname }
                        .accessibilityLabel("Edit \(nickname.name)")
                    Button("Remove", role: .destructive) { speech.removeNickname(nickname.id) }
                        .accessibilityLabel("Remove \(nickname.name)")
                } label: {
                    Text(nickname.name)
                    Text(speech.hail.voiceName(for: nickname.voice))
                }
            }
            Button("Add Nickname…", systemImage: "plus") { draft = VoiceNickname(name: "", voice: "") }
        } header: {
            SectionHeader(
                title: "Viewers’ choice of voice",
                subtitle: "Works for rules that let viewers choose. It’s never read aloud, and the first one in a message counts."
            )
        }
        .onAppear { pattern = speech.voicePattern }
        .sheet(item: $draft) { VoiceNicknameEditor(nickname: $0, others: speech.nicknames, voices: speech.hail.voices, save: speech.save) }
    }
}

private struct VoiceNicknameEditor: View {
    @State var nickname: VoiceNickname
    let others: [VoiceNickname]
    let voices: [HailVoice]
    let save: (VoiceNickname) -> Void
    @Environment(\.dismiss) private var dismiss

    private var typed: String { nickname.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var problem: [VoiceNickname].Problem? { others.problem(with: typed, for: nickname.id) }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                TextField(text: $nickname.name, prompt: Text("Cap")) {
                    Text("Nickname")
                    Text("Capitals don’t matter.")
                }
                HailVoicePicker(
                    voice: Binding { nickname.voice.isEmpty ? nil : nickname.voice } set: { nickname.voice = $0 ?? "" },
                    voices: voices,
                    placeholder: "Choose a voice"
                )
                if let problem {
                    Text(problem.explanation).foregroundStyle(.red)
                }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    nickname.name = typed
                    save(nickname)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!typed.contains { $0.isLetter } || nickname.voice.isEmpty || problem != nil)
            }
            .padding()
        }
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct HailVoicePicker: View {
    @Binding var voice: String?
    let voices: [HailVoice]
    /// What it says when no voice is chosen.
    let placeholder: String

    private var groups: [(name: String, voices: [HailVoice])] {
        Dictionary(grouping: voices, by: \.group).map { ($0.key, $0.value) }.sorted { $0.name < $1.name }
    }

    var body: some View {
        Picker("Voice", selection: $voice) {
            Text(placeholder).tag(String?.none)
            if let voice, !voices.contains(where: { $0.id == voice }) {
                Text(voice).tag(Optional(voice))
            }
            ForEach(groups, id: \.name) { group in
                Section(group.name) {
                    ForEach(group.voices) { Text($0.name).tag(Optional($0.id)) }
                }
            }
        }
        if voices.isEmpty {
            Text("Connect to Howl to choose from its voices.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}

extension HailConnection {
    func voiceName(for id: String) -> String { voices.first { $0.id == id }?.name ?? id }
}

private extension VoiceCommand.PatternProblem {
    var explanation: String {
        switch self {
        case .hasSpaces: "Use a single word, without spaces."
        case .needsPlaceholder: "Include \(VoiceCommand.placeholder) once, with something before or after it."
        case .endsInNumber: "It can’t end in a number, because Twitch’s cheers look like that."
        }
    }
}

private extension [VoiceNickname].Problem {
    var explanation: String {
        switch self {
        case .hasSpaces: "Use a single word, without spaces."
        case .endsInNumber: "A nickname can’t end in a number, because Twitch’s cheers look like that."
        case .isTaken: "Another voice already has that nickname."
        }
    }
}
