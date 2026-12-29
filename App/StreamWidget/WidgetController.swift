import AppKit
import OSLog
import StreamEvents
import SwiftUI

/// How long a pane keeps a row before fading it out.
enum FadeDelay: Int, CaseIterable {
    case never = 0
    case thirtySeconds = 30
    case oneMinute = 60
    case twoMinutes = 120
    case fiveMinutes = 300
    case tenMinutes = 600

    var interval: TimeInterval? { self == .never ? nil : TimeInterval(rawValue) }

    fileprivate init(savedAs key: String) {
        self = (UserDefaults.standard.object(forKey: key) as? Int).flatMap(Self.init) ?? .twoMinutes
    }
}

/// Where the widget sits among other windows.
enum WindowPosition: String, CaseIterable {
    case normal
    case top
    case bottom

    fileprivate var level: NSWindow.Level {
        switch self {
        case .normal: .normal
        case .top: .floating
        // NOTE: The desktop's own levels would be lower still, but OBS leaves windows at those levels out of its list.
        case .bottom: .init(rawValue: NSWindow.Level.normal.rawValue - 1)
        }
    }

    fileprivate var collectionBehavior: NSWindow.CollectionBehavior {
        switch self {
        // NOTE: Floating windows otherwise disappear in Mission Control, which would interrupt capture.
        case .normal, .top: .managed
        case .bottom: [.stationary, .canJoinAllSpaces]
        }
    }
}

@MainActor
@Observable
final class WidgetController {
    static let title = "Overlay"
    private static let windowPositionKey = "WidgetWindowPosition"
    private static let fontKey = "WidgetFont"
    private static let fontSizeKey = "WidgetFontSize"
    private static let backdropRadiusKey = "WidgetBackdropRadius"
    private static let streamerNameKey = "WidgetStreamerName"
    private static let communityLineLimitKey = "WidgetCommunityLineLimit"
    private static let showsConfettiKey = "WidgetShowsConfetti"
    private static let projectFadeDelayKey = "WidgetProjectFadeDelay"
    private static let communityFadeDelayKey = "WidgetCommunityFadeDelay"
    var font = UserDefaults.standard.string(forKey: fontKey).flatMap({ WidgetFont(identifier: $0) }) ?? .sourceSans {
        didSet { UserDefaults.standard.set(font.identifier, forKey: Self.fontKey) }
    }
    /// The size of a row's main text, in points. Everything else in the widget is sized to match.
    var fontSize = UserDefaults.standard.object(forKey: fontSizeKey) as? Double ?? WidgetText.size {
        didSet { UserDefaults.standard.set(fontSize, forKey: Self.fontSizeKey) }
    }
    var textScale: CGFloat { fontSize / WidgetText.size }
    var windowPosition = UserDefaults.standard.string(forKey: windowPositionKey).flatMap(WindowPosition.init) ?? .normal {
        didSet {
            UserDefaults.standard.set(windowPosition.rawValue, forKey: Self.windowPositionKey)
            window?.position = windowPosition
        }
    }
    /// How round the backdrop's top left corner is, in points at the artwork's full size.
    var backdropRadius = UserDefaults.standard.object(forKey: backdropRadiusKey) as? Double ?? WidgetLayout.backdropRadius {
        didSet { UserDefaults.standard.set(backdropRadius, forKey: Self.backdropRadiusKey) }
    }
    /// The name shown on the streamer's own messages.
    var streamerName = UserDefaults.standard.string(forKey: streamerNameKey) ?? String(NSFullUserName().prefix { $0 != " " }) {
        didSet { UserDefaults.standard.set(streamerName, forKey: Self.streamerNameKey) }
    }
    /// How many lines a community message can take, or nothing to show all of it.
    var communityLineLimit = UserDefaults.standard.object(forKey: communityLineLimitKey) as? Int {
        didSet { UserDefaults.standard.set(communityLineLimit, forKey: Self.communityLineLimitKey) }
    }
    var showsConfetti = UserDefaults.standard.object(forKey: showsConfettiKey) as? Bool ?? true {
        didSet { UserDefaults.standard.set(showsConfetti, forKey: Self.showsConfettiKey) }
    }
    var projectFadeDelay = FadeDelay(savedAs: projectFadeDelayKey) {
        didSet { UserDefaults.standard.set(projectFadeDelay.rawValue, forKey: Self.projectFadeDelayKey) }
    }
    var communityFadeDelay = FadeDelay(savedAs: communityFadeDelayKey) {
        didSet { UserDefaults.standard.set(communityFadeDelay.rawValue, forKey: Self.communityFadeDelayKey) }
    }
    /// Goes up each time confetti should go off.
    private(set) var confettiBurst = 0
    /// How many bursts the latest celebration has.
    private(set) var confettiBursts = 1
    private(set) var visible = false
    let spotlight = Spotlight()
    /// The clickable areas inside the widget, in top-left window coordinates. Dragging starts anywhere else.
    @ObservationIgnored var buttonFrames: [StreamEvent.Category: CGRect] = [:] {
        didSet { window?.buttonFrames = Array(buttonFrames.values) }
    }
    @ObservationIgnored var showDashboard: () -> Void = {}
    @ObservationIgnored private let events: EventManager
    @ObservationIgnored private let promos: PromosModel
    @ObservationIgnored private let images: ChatImages
    @ObservationIgnored private let artwork: WidgetArtwork
    @ObservationIgnored private var window: WidgetWindow?

    init(events: EventManager, promos: PromosModel, images: ChatImages, artwork: WidgetArtwork) {
        self.events = events
        self.promos = promos
        self.images = images
        self.artwork = artwork
    }

    func lineLimit(for category: StreamEvent.Category) -> Int? {
        category == .community ? communityLineLimit : nil
    }

    func fadeDelay(for category: StreamEvent.Category) -> TimeInterval? {
        (category == .community ? communityFadeDelay : projectFadeDelay).interval
    }

    func celebrate(_ event: StreamEvent) {
        let bursts = Confetti.bursts(for: event)
        guard showsConfetti, bursts > 0 else { return }
        confettiBursts = bursts
        confettiBurst += 1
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

    private func makeWindow() -> WidgetWindow {
        let screen = NSScreen.main?.visibleFrame
        let canvas = WidgetLayout.canvas
        let width = min(canvas.width, (screen?.width ?? canvas.width) * 0.9)
        let panel = WidgetWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: width * canvas.height / canvas.width),
            styleMask: [.borderless, .resizable],
            backing: .buffered,
            defer: false
        )
        panel.title = Self.title
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.position = windowPosition
        // hiding the app would otherwise take the widget off the stream
        panel.canHide = false
        let host = NSHostingView(rootView: WidgetView(widget: self, events: events, promos: promos, artwork: artwork).environment(images))
        host.sizingOptions = [.minSize]
        panel.contentView = host
        panel.clicked = { [weak self] in self?.click(at: $0, count: $1) }
        panel.contentAspectRatio = canvas
        if let screen {
            panel.setFrameOrigin(.init(x: screen.midX - width / 2, y: screen.minY))
        }
        panel.setFrameAutosaveName("StreamWidget")
        return panel
    }

    func hide() {
        window?.orderOut(nil)
        visible = false
    }

    private func click(at point: NSPoint, count: Int) {
        guard spotlight.entry == nil else { return spotlight.close() }
        guard let window else { return }
        let view = window.contentView?.superview?.hitTest(point)
        let list = sequence(first: view, next: { $0?.superview }).lazy.compactMap { $0 as? FeedCollectionView }.first
        if let list { list.click(at: point) } else if count == 2 { showDashboard() }
    }
}

final class WidgetWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    var position = WindowPosition.normal {
        didSet {
            level = position.level
            collectionBehavior = position.collectionBehavior
        }
    }
    var buttonFrames: [CGRect] = []
    /// Called with where the mouse was, in window coordinates, and the click count when it's pressed and released without dragging.
    var clicked: (NSPoint, Int) -> Void = { _, _ in }
    private var dragOffset: NSPoint?
    private var isDragging = false

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            NSApp.activate()
            makeKeyAndOrderFront(nil)
            let interior = NSRect(origin: .zero, size: frame.size).insetBy(dx: 6, dy: 6)
            let point = CGPoint(x: event.locationInWindow.x, y: frame.height - event.locationInWindow.y)
            if interior.contains(event.locationInWindow), !buttonFrames.contains(where: { $0.contains(point) }) {
                dragOffset = event.locationInWindow
                isDragging = false
                return
            }
        case .leftMouseDragged:
            if let offset = dragOffset {
                isDragging = isDragging || hypot(event.locationInWindow.x - offset.x, event.locationInWindow.y - offset.y) > 3
                guard isDragging else { return }
                let point = convertPoint(toScreen: event.locationInWindow)
                setFrameOrigin(.init(x: point.x - offset.x, y: point.y - offset.y))
                return
            }
        case .leftMouseUp:
            if let offset = dragOffset {
                dragOffset = nil
                if !isDragging { clicked(offset, event.clickCount) }
                return
            }
        default:
            break
        }
        super.sendEvent(event)
    }
}
