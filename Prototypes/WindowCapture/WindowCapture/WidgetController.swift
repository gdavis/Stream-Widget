import SwiftUI

@MainActor
@Observable
final class WidgetController: NSObject, NSWindowDelegate {
    static let title = "Stream Widget — Session Log"

    let simulation = Simulation()
    let meter = FrameMeter()
    var background = Color(red: 0.045, green: 0.066, blue: 0.105)
    var opacity = 0.9
    var radius = 24.0
    var shadow = false {
        didSet { window?.hasShadow = shadow }
    }
    var alwaysOnTop = false {
        didSet { window?.level = alwaysOnTop ? .floating : .normal }
    }
    private(set) var isOpen = false
    private(set) var isMinimized = false
    @ObservationIgnored private var window: NSWindow?
    @ObservationIgnored private var lastFrame: NSRect?

    func open() {
        if let window {
            window.deminiaturize(nil)
            window.orderFront(nil)
            return
        }

        let frame = lastFrame ?? initialFrame()
        let panel = WidgetWindow(
            contentRect: frame,
            styleMask: [.borderless, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        panel.title = Self.title
        panel.delegate = self
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = shadow
        panel.level = alwaysOnTop ? .floating : .normal
        let host = WidgetHostingView(rootView: WidgetView(widget: self))
        host.sizingOptions = [.minSize]
        panel.contentView = host
        window = panel
        panel.orderFront(nil)
        isOpen = true
        meter.start(in: panel)
    }

    private func initialFrame() -> NSRect {
        var frame = NSRect(x: 0, y: 0, width: 560, height: 356)
        if let screen = NSScreen.main?.visibleFrame {
            frame.origin.x = (screen.maxX - max(0, (screen.width - frame.width) * 0.12) - frame.width).rounded()
            frame.origin.y = (screen.midY - frame.height / 2).rounded()
        }
        return frame
    }

    func close() {
        window?.close()
    }

    func minimize() {
        window?.miniaturize(nil)
    }

    func windowDidMiniaturize(_ notification: Notification) {
        isMinimized = true
    }

    func windowDidDeminiaturize(_ notification: Notification) {
        isMinimized = false
    }

    func windowWillClose(_ notification: Notification) {
        meter.stop()
        lastFrame = window?.frame
        window?.contentView = nil
        window = nil
        isOpen = false
        isMinimized = false
    }
}

private final class WidgetWindow: NSWindow {
    override var canBecomeKey: Bool { true }
}

private final class WidgetHostingView: NSHostingView<WidgetView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard bounds.insetBy(dx: 6, dy: 6).contains(point) else {
            super.mouseDown(with: event)
            return
        }
        window?.performDrag(with: event)
    }
}
