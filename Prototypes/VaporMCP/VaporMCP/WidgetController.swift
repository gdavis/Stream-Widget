import AppKit
import SwiftUI

@MainActor
@Observable
final class WidgetController {
    static let title = "Stream Widget — Session Log"
    private(set) var visible = false
    @ObservationIgnored private var window: NSWindow?

    func show(model: DashboardModel) {
        if let window {
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
        } else {
            let panel = WidgetWindow(
                contentRect: NSRect(x: 0, y: 0, width: 560, height: 312),
                styleMask: [.borderless, .resizable],
                backing: .buffered,
                defer: false
            )
            panel.title = Self.title
            panel.isReleasedWhenClosed = false
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            let host = NSHostingView(rootView: WidgetView(model: model))
            host.sizingOptions = [.minSize]
            panel.contentView = host
            if let screen = NSScreen.main?.visibleFrame {
                panel.setFrameTopLeftPoint(.init(x: screen.maxX - 608, y: screen.midY + 156))
            }
            panel.setFrameAutosaveName("VaporMCP.SessionLog")
            window = panel
            panel.orderFront(nil)
        }
        visible = true
    }

    func hide() {
        window?.orderOut(nil)
        visible = false
    }
}

final class WidgetWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    private var dragOffset: NSPoint?

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            NSApp.activate()
            makeKeyAndOrderFront(nil)
            let interior = NSRect(origin: .zero, size: frame.size).insetBy(dx: 6, dy: 6)
            if interior.contains(event.locationInWindow) {
                dragOffset = event.locationInWindow
                return
            }
        case .leftMouseDragged:
            if let offset = dragOffset {
                let point = convertPoint(toScreen: event.locationInWindow)
                setFrameOrigin(.init(x: point.x - offset.x, y: point.y - offset.y))
                return
            }
        case .leftMouseUp:
            if dragOffset != nil {
                dragOffset = nil
                return
            }
        default:
            break
        }
        super.sendEvent(event)
    }
}
