import SwiftUI

struct ControlsView: View {
    @Bindable var widget: WidgetController

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                Image(systemName: "macwindow.on.rectangle")
                    .font(.title)
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Capture source").font(.headline)
                    Text(WidgetController.title)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                Spacer()
                Button(widget.isOpen ? "Close Widget" : "Open Widget") {
                    if widget.isOpen { widget.close() } else { widget.open() }
                }
                .buttonStyle(.borderedProminent)
            }

            GroupBox("Appearance") {
                VStack(spacing: 12) {
                    ColorPicker("Pane color", selection: $widget.background, supportsOpacity: false)
                    Divider()
                    Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                        GridRow {
                            Text("Opacity").gridColumnAlignment(.leading)
                            Slider(value: $widget.opacity, in: 0...1, step: 0.01)
                                .accessibilityLabel("Pane opacity")
                            Text(widget.opacity, format: .percent.precision(.fractionLength(0)))
                                .gridColumnAlignment(.trailing)
                        }
                        GridRow {
                            Text("Corners")
                            Slider(value: $widget.radius, in: 0...40, step: 1)
                                .accessibilityLabel("Corner radius")
                            Text("\(Int(widget.radius)) pt")
                                .frame(width: 50, alignment: .trailing)
                        }
                    }
                    .monospacedDigit()
                    Divider()
                    HStack {
                        Toggle("Window shadow", isOn: $widget.shadow)
                        Spacer()
                        Toggle("Always on top", isOn: $widget.alwaysOnTop)
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }
                .padding(10)
            }

            MotionControls(meter: widget.meter, simulation: widget.simulation)

            HStack {
                Button(widget.isMinimized ? "Restore" : "Minimize") {
                    if widget.isMinimized { widget.open() } else { widget.minimize() }
                }
                .disabled(!widget.isOpen)
                Spacer()
                Text("Drag the pane to move it. Drag an edge to resize.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(22)
        .frame(width: 450)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct MotionControls: View {
    @Bindable var meter: FrameMeter
    let simulation: Simulation

    var body: some View {
        GroupBox("Motion test") {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Target FPS", selection: $meter.target) {
                    ForEach([15, 30, 60, 120], id: \.self) { fps in
                        Text(fps, format: .number)
                    }
                }
                .pickerStyle(.segmented)
                Text("The ruler tracks app updates. Check the recording for captured FPS.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Divider()
                HStack {
                    Text("Simulated events")
                    Spacer()
                    Button(simulation.isRunning ? "Pause" : "Start",
                           systemImage: simulation.isRunning ? "pause.fill" : "play.fill") {
                        simulation.isRunning.toggle()
                    }
                    Button("Clear") { simulation.clear() }
                }
            }
            .padding(10)
        }
    }
}
