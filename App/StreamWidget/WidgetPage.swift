import SwiftUI

/// How the widget looks and behaves on stream.
struct WidgetPage: View {
    @Bindable var widget: WidgetController

    var body: some View {
        Form {
            Section("Window") {
                Toggle("Keep on top of other windows", isOn: $widget.isAlwaysOnTop)
                LabeledContent("Background opacity") {
                    Slider(value: $widget.opacity, in: 0...1).accessibilityLabel("Background opacity")
                    Text(widget.opacity, format: .percent.precision(.fractionLength(0)))
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }
                LabeledContent("Corner radius") {
                    Slider(value: $widget.radius, in: 0...40).accessibilityLabel("Corner radius")
                    Text("\(Int(widget.radius)) pt")
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }
            }
            Section("Messages") {
                Toggle("Show the community pane", isOn: $widget.showsCommunity)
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
                LabeledContent("Font size") {
                    Slider(value: $widget.fontSize, in: 10...24, step: 1).accessibilityLabel("Font size")
                    Text("\(Int(widget.fontSize)) pt")
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }
            }
        }
        .formStyle(.grouped)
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
