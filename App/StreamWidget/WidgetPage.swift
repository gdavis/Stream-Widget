import SwiftUI

/// How the widget looks and behaves on stream.
struct WidgetPage: View {
    @Bindable var widget: WidgetController
    let artwork: WidgetArtwork

    var body: some View {
        Form {
            Section {
                Toggle("Confetti for subs, gifted subs, cheers and donations", isOn: $widget.showsConfetti)
            }
            Section("Window") {
                Picker("Window position", selection: $widget.windowPosition) {
                    ForEach(WindowPosition.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }
            ArtworkSection(widget: widget, artwork: artwork)
            Section("Messages") {
                TextField("Your name", text: $widget.streamerName, prompt: Text("Shown on your own messages"))
                Picker("Line limit for community messages", selection: $widget.communityLineLimit) {
                    Text("None").tag(Int?.none)
                    Divider()
                    ForEach(1...10, id: \.self) { Text("^[\($0) line](inflect: true)").tag(Int?.some($0)) }
                }
                FadeDelayPicker(title: "Fade out project messages", selection: $widget.projectFadeDelay)
                FadeDelayPicker(title: "Fade out community messages", selection: $widget.communityFadeDelay)
            }
            Section("Text") {
                Picker("Font", selection: $widget.font) {
                    ForEach(WidgetFont.system, id: \.self) { Text($0.title).tag($0) }
                    Divider()
                    ForEach(WidgetFont.installed, id: \.self) { Text($0.title).tag($0) }
                }
                PointSlider(title: "Font size", value: $widget.fontSize, range: 10...24)
            }
        }
        .formStyle(.grouped)
    }
}

/// A slider for a size in whole points, with its value beside it.
struct PointSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>

    var body: some View {
        LabeledContent(title) {
            Slider(value: $value, in: range, step: 1).accessibilityLabel(title)
            Text("\(Int(value)) pt")
                .monospacedDigit()
                .frame(width: 44, alignment: .trailing)
        }
    }
}

private struct FadeDelayPicker: View {
    let title: String
    @Binding var selection: FadeDelay

    var body: some View {
        Picker(title, selection: $selection) {
            ForEach(FadeDelay.allCases, id: \.self) { delay in
                Text(delay.title).tag(delay)
                if delay == .never { Divider() }
            }
        }
    }
}

private extension WindowPosition {
    var title: String {
        switch self {
        case .normal: "Normal"
        case .top: "Keep on top"
        case .bottom: "Keep on bottom"
        }
    }
}

private extension FadeDelay {
    var title: String {
        switch self {
        case .never: "Never"
        case .thirtySeconds: "After 30 seconds"
        case .oneMinute: "After 1 minute"
        case .twoMinutes: "After 2 minutes"
        case .fiveMinutes: "After 5 minutes"
        case .tenMinutes: "After 10 minutes"
        }
    }
}
