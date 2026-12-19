import AppKit
import OSLog
import StreamEvents
import SwiftUI

@MainActor
@Observable
final class WidgetController {
    static let title = "Overlay"
    private static let alwaysOnTopKey = "WidgetAlwaysOnTop"
    private static let opacityKey = "WidgetOpacity"
    private static let radiusKey = "WidgetCornerRadius"
    var opacity = UserDefaults.standard.object(forKey: opacityKey) as? Double ?? 0.88 {
        didSet { UserDefaults.standard.set(opacity, forKey: Self.opacityKey) }
    }
    var radius = UserDefaults.standard.object(forKey: radiusKey) as? Double ?? 24 {
        didSet { UserDefaults.standard.set(radius, forKey: Self.radiusKey) }
    }
    var isAlwaysOnTop = UserDefaults.standard.bool(forKey: alwaysOnTopKey) {
        didSet {
            UserDefaults.standard.set(isAlwaysOnTop, forKey: Self.alwaysOnTopKey)
            window?.level = level
        }
    }
    private(set) var visible = false
    /// The clickable area inside the widget, in top-left window coordinates. Dragging starts anywhere else.
    @ObservationIgnored var buttonFrame: CGRect? {
        didSet { window?.buttonFrame = buttonFrame }
    }
    @ObservationIgnored private let events: EventManager
    @ObservationIgnored private var window: WidgetWindow?

    init(events: EventManager) {
        self.events = events
    }

    func show() {
        if window == nil { window = makeWindow() }
        guard let window else { return }
        window.orderFrontRegardless()
        visible = true
        shareWindowID(window.windowNumber)
    }

    /// Tells the OBS script which window to capture. The time makes every showing count as a change, even when the ID stays the same.
    private func shareWindowID(_ id: Int) {
        let folder = URL.applicationSupportDirectory.appending(path: "Stream Widget", directoryHint: .isDirectory)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try "\(id) \(Date.now.timeIntervalSince1970)".write(to: folder.appending(path: "overlay-window"), atomically: true, encoding: .utf8)
        } catch {
            Logger(subsystem: "local.streamwidget.StreamWidget", category: "Overlay")
                .error("Couldn’t share the overlay window with OBS: \(error.localizedDescription)")
        }
    }

    private var level: NSWindow.Level { isAlwaysOnTop ? .floating : .normal }

    private func makeWindow() -> WidgetWindow {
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
        panel.level = level
        // NOTE: Floating windows otherwise disappear in Mission Control, which would interrupt capture.
        panel.collectionBehavior = .managed
        let host = NSHostingView(rootView: WidgetView(widget: self, events: events))
        host.sizingOptions = [.minSize]
        panel.contentView = host
        if let screen = NSScreen.main?.visibleFrame {
            panel.setFrameTopLeftPoint(.init(x: screen.maxX - 608, y: screen.midY + 156))
        }
        panel.setFrameAutosaveName("SessionLog")
        return panel
    }

    func hide() {
        window?.orderOut(nil)
        visible = false
    }
}

final class WidgetWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    var buttonFrame: CGRect?
    private var dragOffset: NSPoint?

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            NSApp.activate()
            makeKeyAndOrderFront(nil)
            let interior = NSRect(origin: .zero, size: frame.size).insetBy(dx: 6, dy: 6)
            let point = CGPoint(x: event.locationInWindow.x, y: frame.height - event.locationInWindow.y)
            if interior.contains(event.locationInWindow), buttonFrame?.contains(point) != true {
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
