import AppKit
import StreamEvents
import SwiftUI

/// How a list's rows show their text.
struct FeedStyle: Equatable {
    /// How many lines a row's text can take, or nothing to show all of it.
    var lineLimit: Int?
    var font = WidgetFont.sourceSans
    var scale: CGFloat = 1
    var streamerName = ""
}

/// A scrolling list of widget rows that only draws the ones in view.
struct FeedList: NSViewRepresentable {
    let entries: [StreamEvent]
    let spacing: CGFloat
    let images: ChatImages
    let spotlight: Spotlight
    /// A row to keep in place, whatever arrives.
    let held: StreamEvent.ID?
    let style: FeedStyle
    /// How long a row stays before it fades out, or nothing to keep it.
    let fadeDelay: TimeInterval?
    /// Whether the list stays on its newest row. Scrolling back turns it off, and setting it returns to the newest row.
    @Binding var isFollowing: Bool
    /// Whether there are rows below the ones in view while a row is held.
    @Binding var hasNewer: Bool

    func makeCoordinator() -> FeedController {
        FeedController(spacing: spacing, images: images, spotlight: spotlight)
    }

    func makeNSView(context: Context) -> NSScrollView {
        context.coordinator.scrollView
    }

    func updateNSView(_ view: NSScrollView, context: Context) {
        context.coordinator.followingChanged = { isFollowing = $0 }
        context.coordinator.newerChanged = { hasNewer = $0 }
        context.coordinator.held = held
        context.coordinator.style = style
        context.coordinator.fade.delay = fadeDelay
        context.coordinator.show(entries)
        if isFollowing { context.coordinator.jumpToLatest() }
    }
}

@MainActor
final class FeedController: NSObject {
    private static let slide: TimeInterval = 0.22
    let scrollView: NSScrollView = FeedScrollView()
    var followingChanged: (Bool) -> Void = { _ in }
    var newerChanged: (Bool) -> Void = { _ in }
    var held: StreamEvent.ID? {
        didSet {
            if oldValue != nil, staysOnLatest { slideToLatest() }
            if oldValue == nil { reportNewer() }
            if oldValue != held {
                if let oldValue { changedAt[oldValue] = .now }
                updateFade()
            }
        }
    }
    var fade = RowFade() {
        didSet { if fade != oldValue { updateFade() } }
    }
    var style = FeedStyle() {
        didSet { if style != oldValue { styleChanged() } }
    }
    private let images: ChatImages
    private let spotlight: Spotlight
    private let layout: FeedLayout
    private let list = FeedCollectionView()
    private lazy var source = makeSource()
    private lazy var ruler = NSHostingController(rootView: FeedRow?.none)
    private var entries: [StreamEvent.ID: StreamEvent] = [:]
    private var order: [StreamEvent.ID] = []
    private var heights: [StreamEvent.ID: CGFloat] = [:]
    private var measuredWidth: CGFloat = 0
    private var isFollowing = true
    /// When rows last changed their text or status, or stopped being held.
    private var changedAt: [StreamEvent.ID: Date] = [:]
    private var fadeTimer: Task<Void, Never>?

    private var staysOnLatest: Bool { isFollowing && held == nil }
    private var clip: NSClipView { scrollView.contentView }
    private var bottom: CGFloat { max(0, list.frame.height - clip.bounds.height) }

    init(spacing: CGFloat, images: ChatImages, spotlight: Spotlight) {
        self.images = images
        self.spotlight = spotlight
        layout = FeedLayout(spacing: spacing)
        super.init()
        layout.rowHeights = { [weak self] in self?.rowHeights(for: $0) ?? [] }
        list.collectionViewLayout = layout
        list.backgroundColors = [.clear]
        list.rowClicked = { [weak self] in self?.rowClicked(at: $0) }
        list.register(FeedItem.self, forItemWithIdentifier: FeedItem.identifier)
        scrollView.documentView = list
        (scrollView as? FeedScrollView)?.scrolled = { [weak self] in self?.fade.restartedAt = .now }
        scrollView.drawsBackground = false
        scrollView.clipsToBounds = true
        scrollView.automaticallyAdjustsContentInsets = false
        clip.postsFrameChangedNotifications = true
        list.postsFrameChangedNotifications = true
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(userScrolled), name: NSScrollView.didLiveScrollNotification, object: scrollView)
        center.addObserver(self, selector: #selector(userScrolled), name: NSScrollView.didEndLiveScrollNotification, object: scrollView)
        center.addObserver(self, selector: #selector(sizeChanged), name: NSView.frameDidChangeNotification, object: list)
        center.addObserver(self, selector: #selector(sizeChanged), name: NSView.frameDidChangeNotification, object: clip)
    }

    func show(_ new: [StreamEvent]) {
        let changed = new.filter { entries[$0.id].map { [new = $0] old in old != new } ?? false }
        let ids = new.map(\.id)
        guard ids != order || !changed.isEmpty else { return }
        let added = order.isEmpty ? [] : ids.filter { entries[$0] == nil }
        let moved = movedToEnd(of: ids)
        for entry in changed where entries[entry.id].map({ $0.message != entry.message || $0.status != entry.status }) ?? false {
            changedAt[entry.id] = .now
        }
        entries = Dictionary(uniqueKeysWithValues: new.map { ($0.id, $0) })
        order = ids
        heights = heights.filter { entries[$0.key] != nil }
        changedAt = changedAt.filter { entries[$0.key] != nil }
        for entry in changed {
            heights[entry.id] = nil
            item(for: entry.id)?.show(row(for: entry))
        }

        var snapshot = NSDiffableDataSourceSnapshot<Int, StreamEvent.ID>()
        snapshot.appendSections([0])
        snapshot.appendItems(ids)
        let start = place(in: ids.filter { $0 != moved })
        let earlier = moved == nil ? [:] : tops(of: ids)
        source.apply(snapshot, animatingDifferences: false)
        relayout(keeping: start)
        if staysOnLatest, ids.last.map(added.contains) ?? false {
            slide(from: start)
            for id in added { fadeIn(id) }
        } else if staysOnLatest, let moved {
            for (id, top) in earlier where id != moved { closeGap(id, from: top) }
            fadeIn(moved)
        }
        updateFade()
    }

    /// The row that went from an earlier place to the end, such as a task that finished.
    private func movedToEnd(of ids: [StreamEvent.ID]) -> StreamEvent.ID? {
        guard let last = ids.last, let previous = order.last, last != previous, entries[last] != nil, ids.contains(previous) else { return nil }
        return last
    }

    /// Where the loaded rows sit in the view.
    private func tops(of ids: [StreamEvent.ID]) -> [StreamEvent.ID: CGFloat] {
        ids.reduce(into: [:]) { tops, id in
            if let view = item(for: id)?.view { tops[id] = view.frame.minY - clip.bounds.minY }
        }
    }

    func jumpToLatest() {
        guard !isFollowing else { return }
        isFollowing = true
        fade.restartedAt = .now
        slideToLatest()
    }

    private func slideToLatest() {
        let start = place(in: order)
        scroll(to: bottom)
        slide(from: start)
    }

    private func rowClicked(at path: IndexPath) {
        guard let id = source.itemIdentifier(for: path), let entry = entries[id], !isFaded(id) else { return }
        spotlight.show(entry, in: self)
    }

    /// Where a row is in the widget, or nothing when it's out of view.
    func frame(of id: StreamEvent.ID) -> CGRect? {
        guard let view = item(for: id)?.view, view.frame.intersects(clip.bounds), let widget = view.window?.contentView else { return nil }
        return view.convert(view.bounds, to: widget)
    }

    /// Where a visible row sits in the view.
    private struct Place {
        let id: StreamEvent.ID
        let offset: CGFloat
    }

    /// The held row, or the first one in view that's also in `ids`.
    private func place(in ids: [StreamEvent.ID]) -> Place? {
        let kept = Set(ids)
        if let held, kept.contains(held), let top = top(of: held) { return Place(id: held, offset: top - clip.bounds.minY) }
        return layout.layoutAttributesForElements(in: clip.bounds).lazy.compactMap { [source, clip] row in
            guard let path = row.indexPath, let id = source.itemIdentifier(for: path), kept.contains(id) else { return nil }
            return Place(id: id, offset: row.frame.minY - clip.bounds.minY)
        }.first
    }

    private func top(of id: StreamEvent.ID) -> CGFloat? {
        source.indexPath(for: id).flatMap { layout.layoutAttributesForItem(at: $0)?.frame.minY }
    }

    /// Lays the rows out again, staying on the newest one or else leaving the rows being read where they are.
    private func relayout(keeping place: Place?) {
        // keeps only the rows on screen loaded, which would otherwise be about 2,000 points of them
        var shown = list.visibleRect
        let above = max(0, unfinishedSlide)
        shown.origin.y -= above
        shown.size.height += above
        list.preparedContentRect = shown
        layout.invalidateLayout()
        list.layoutSubtreeIfNeeded()
        if staysOnLatest {
            scroll(to: bottom)
        } else if let place, let top = top(of: place.id) {
            scroll(to: min(max(0, top - place.offset), bottom))
        }
        reportNewer()
    }

    private func reportNewer() {
        guard held != nil else { return }
        // the list changes while SwiftUI updates its views, when they can't be changed again
        Task { newerChanged(clip.bounds.minY < bottom - 8) }
    }

    /// Plays the move from a row's earlier place to its current one, without laying anything out again.
    private func slide(from place: Place?) {
        guard let place, let top = top(of: place.id), let layer = list.layer else { return }
        let distance = place.offset - (top - clip.bounds.minY) + unfinishedSlide
        guard distance < clip.bounds.height else { return pushOut() }
        move(layer, from: distance)
    }

    /// Moves one row into the space another one left.
    private func closeGap(_ id: StreamEvent.ID, from top: CGFloat) {
        guard let view = item(for: id)?.view, let layer = view.layer else { return }
        let distance = top - (view.frame.minY - clip.bounds.minY)
        if abs(distance) > 0.5 { move(layer, from: distance) }
    }

    private func move(_ layer: CALayer, from distance: CGFloat) {
        let move = CABasicAnimation(keyPath: "position.y")
        move.fromValue = distance
        move.toValue = 0
        move.isAdditive = true
        move.duration = Self.slide
        move.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(move, forKey: "slide")
    }

    /// Replaces everything in view, for moves too long to slide through.
    private func pushOut() {
        let push = CATransition()
        push.type = .push
        push.subtype = .fromTop
        push.duration = Self.slide
        push.timingFunction = CAMediaTimingFunction(name: .easeOut)
        clip.layer?.add(push, forKey: kCATransition)
    }

    /// How far the rows still have to move up.
    private var unfinishedSlide: CGFloat {
        guard let layer = list.layer, let shown = layer.presentation() else { return 0 }
        return shown.position.y - layer.position.y
    }

    private func fadeIn(_ id: StreamEvent.ID) {
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.duration = Self.slide
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        item(for: id)?.view.layer?.add(fade, forKey: "fade")
    }

    /// When a row is due to fade. Nothing fades while the streamer is reading back.
    private func fadeDate(of id: StreamEvent.ID) -> Date? {
        guard isFollowing, id != held, let entry = entries[id] else { return nil }
        return fade.date(for: entry, changedAt: changedAt[id])
    }

    private func isFaded(_ id: StreamEvent.ID) -> Bool {
        fadeDate(of: id).map { $0 <= .now } ?? false
    }

    /// Shows or fades the loaded rows, and waits for the next one that's due.
    private func updateFade() {
        fadeTimer?.cancel()
        for id in order { item(for: id)?.setFaded(isFaded(id)) }
        guard let next = order.lazy.compactMap({ self.fadeDate(of: $0) }).filter({ $0 > .now }).min() else { return }
        fadeTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(next.timeIntervalSinceNow))
            if !Task.isCancelled { self?.updateFade() }
        }
    }

    private func scroll(to y: CGFloat) {
        guard clip.bounds.minY != y else { return }
        clip.setBoundsOrigin(NSPoint(x: 0, y: y))
        scrollView.reflectScrolledClipView(clip)
    }

    @objc private func userScrolled() {
        let isAtBottom = clip.bounds.minY >= bottom - 8
        let changed = isAtBottom != isFollowing
        isFollowing = isAtBottom
        fade.restartedAt = .now
        if changed { followingChanged(isAtBottom) }
    }

    @objc private func sizeChanged() {
        guard staysOnLatest else { return reportNewer() }
        scroll(to: bottom)
    }

    private func makeSource() -> NSCollectionViewDiffableDataSource<Int, StreamEvent.ID> {
        NSCollectionViewDiffableDataSource(collectionView: list) { [weak self] list, path, id in
            let item = list.makeItem(withIdentifier: FeedItem.identifier, for: path)
            if let self, let entry = entries[id] { (item as? FeedItem)?.show(row(for: entry)) }
            return item
        }
    }

    private func item(for id: StreamEvent.ID) -> FeedItem? {
        source.indexPath(for: id).flatMap { list.item(at: $0) as? FeedItem }
    }

    private func row(for entry: StreamEvent) -> FeedRow {
        FeedRow(entry: entry, images: images, spotlight: spotlight, style: style, isFaded: isFaded(entry.id)) { [weak self] height in
            // the report arrives during layout, which can't start another one
            Task { self?.heightChanged(height, of: entry.id) }
        }
    }

    private func styleChanged() {
        let start = place(in: order)
        heights.removeAll()
        for (id, entry) in entries { item(for: id)?.show(row(for: entry)) }
        relayout(keeping: start)
    }

    private func heightChanged(_ height: CGFloat, of id: StreamEvent.ID) {
        guard let known = heights[id], abs(known - height) > 0.5 else { return }
        heights[id] = height
        relayout(keeping: place(in: order))
    }

    private func rowHeights(for width: CGFloat) -> [CGFloat] {
        // rows in view report their own heights, so the others can wait until a resize is over
        if width != measuredWidth, !list.inLiveResize {
            measuredWidth = width
            heights.removeAll()
        }
        return source.snapshot().itemIdentifiers.map { id in
            if let height = heights[id] { return height }
            guard let entry = entries[id] else { return 0 }
            ruler.rootView = FeedRow(entry: entry, images: images, spotlight: spotlight, style: style)
            let height = ruler.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height
            heights[id] = height
            return height
        }
    }
}

/// Stacks rows from top to bottom. A list shorter than its view sits at the bottom of it.
private final class FeedLayout: NSCollectionViewLayout {
    var rowHeights: (CGFloat) -> [CGFloat] = { _ in [] }
    private let spacing: CGFloat
    private var rows: [NSCollectionViewLayoutAttributes] = []
    private var size = NSSize.zero
    private var visibleSize = NSSize.zero

    init(spacing: CGFloat) {
        self.spacing = spacing
        super.init()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var collectionViewContentSize: NSSize { size }

    override func prepare() {
        super.prepare()
        visibleSize = collectionView?.enclosingScrollView?.contentView.bounds.size ?? .zero
        guard visibleSize.width > 0 else { return }
        let heights = rowHeights(visibleSize.width)
        let total = heights.reduce(0, +) + spacing * CGFloat(max(0, heights.count - 1))
        size = NSSize(width: visibleSize.width, height: max(total, visibleSize.height))
        var y = size.height - total
        rows = heights.enumerated().map { index, height in
            let row = NSCollectionViewLayoutAttributes(forItemWith: IndexPath(item: index, section: 0))
            row.frame = NSRect(x: 0, y: y, width: visibleSize.width, height: height)
            y += height + spacing
            return row
        }
    }

    override func layoutAttributesForElements(in rect: NSRect) -> [NSCollectionViewLayoutAttributes] {
        rows.filter { $0.frame.intersects(rect) }
    }

    override func layoutAttributesForItem(at indexPath: IndexPath) -> NSCollectionViewLayoutAttributes? {
        rows.indices.contains(indexPath.item) ? rows[indexPath.item] : nil
    }

    override func shouldInvalidateLayout(forBoundsChange newBounds: NSRect) -> Bool {
        collectionView?.enclosingScrollView?.contentView.bounds.size != visibleSize
    }
}

private final class FeedScrollView: NSScrollView {
    /// Called for a vertical scroll, even when the rows are too few to move.
    var scrolled: () -> Void = {}

    override class var isCompatibleWithResponsiveScrolling: Bool { true }

    override func scrollWheel(with event: NSEvent) {
        super.scrollWheel(with: event)
        if event.scrollingDeltaY != 0 { scrolled() }
    }

    // a collection view turns its scroll view's scrollers on by itself
    override var hasVerticalScroller: Bool {
        get { false }
        set {}
    }

    override var hasHorizontalScroller: Bool {
        get { false }
        set {}
    }
}

final class FeedCollectionView: NSCollectionView {
    var rowClicked: (IndexPath) -> Void = { _ in }

    /// Takes a point in window coordinates.
    func click(at point: NSPoint) {
        if let path = indexPathForItem(at: convert(point, from: nil)) { rowClicked(path) }
    }

    override func viewDidEndLiveResize() {
        super.viewDidEndLiveResize()
        collectionViewLayout?.invalidateLayout()
    }
}

private final class FeedItem: NSCollectionViewItem {
    static let identifier = NSUserInterfaceItemIdentifier("FeedItem")
    private let host = NSHostingView(rootView: FeedRow?.none)

    override func loadView() {
        host.sizingOptions = []
        view = host
    }

    func show(_ row: FeedRow) {
        host.rootView = row
        // without this, some rows stay blank
        host.needsLayout = true
    }

    func setFaded(_ isFaded: Bool) {
        guard var row = host.rootView, row.isFaded != isFaded else { return }
        row.isFaded = isFaded
        show(row)
    }
}

private struct FeedRow: View {
    let entry: StreamEvent
    let images: ChatImages
    let spotlight: Spotlight
    let style: FeedStyle
    var isFaded = false
    /// Called when the row needs a different height. Without it, the row only takes the space it needs.
    var heightChanged: ((CGFloat) -> Void)?

    var body: some View {
        let row = WidgetRow(entry: entry)
            .lineLimit(style.lineLimit)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .modifier(WidgetText())
            .animation(spotlight.fade) { $0.opacity(spotlight.isShowing(entry.id) ? 0 : 1) }
            .animation(.easeOut(duration: isFaded ? 1 : 0.15)) { $0.opacity(isFaded ? 0 : 1) }
            .environment(\.widgetFont, style.font)
            .environment(\.widgetScale, style.scale)
            .environment(\.streamerName, style.streamerName)
            .environment(images)
            // a reused row would otherwise keep the last entry's state
            .id(entry.id)
        if let heightChanged {
            row
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heightChanged($0) }
                .frame(maxHeight: .infinity, alignment: .top)
        } else {
            row
        }
    }
}
