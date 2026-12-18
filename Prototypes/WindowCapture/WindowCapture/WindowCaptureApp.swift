import SwiftUI

@main
struct WindowCaptureApp: App {
    @State private var widget = WidgetController()

    var body: some Scene {
        Window("Window Capture", id: "controls") {
            ControlsView(widget: widget)
                .onAppear { widget.open() }
        }
        .windowResizability(.contentSize)
        .defaultPosition(UnitPoint(x: 0.16, y: 0.5))
    }
}
