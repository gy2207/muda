#if os(macOS)
import AppKit
import Combine

/// The menu bar item: the current lyric line or the track title on the left,
/// the app icon's note on the right, as QQ Music lays it out.
@MainActor
final class MenuBarItemController: NSObject {
    static let shared = MenuBarItemController()

    private var statusItem: NSStatusItem?
    private var contentView: MenuBarContentView?
    private var animationTimer: Timer?
    private var cancellables: Set<AnyCancellable> = []
    private let icon = MenuBarIcon.image()

    private override init() { super.init() }

    func start() {
        let settings = SettingsManager.shared
        let player = PlayerService.shared
        // `Published` fires before the property changes, so defer the refresh
        // until the new value is readable.
        let triggers: [AnyPublisher<Void, Never>] = [
            settings.$showMenuBarItem.map { _ in () }.eraseToAnyPublisher(),
            settings.$menuBarItemShowsOnlyIcon.map { _ in () }.eraseToAnyPublisher(),
            settings.$menuBarItemShowsLyrics.map { _ in () }.eraseToAnyPublisher(),
            settings.$menuBarItemShowsKaraoke.map { _ in () }.eraseToAnyPublisher(),
            settings.$menuBarItemWidth.map { _ in () }.eraseToAnyPublisher(),
            // The sung colour follows the theme, so a recolour has to redraw.
            settings.$themeColorHex.map { _ in () }.eraseToAnyPublisher(),
            settings.$accentColorHex.map { _ in () }.eraseToAnyPublisher(),
            settings.$accentFollowsTheme.map { _ in () }.eraseToAnyPublisher(),
            settings.$appearance.map { _ in () }.eraseToAnyPublisher(),
            player.$currentTrack.map { _ in () }.eraseToAnyPublisher(),
            player.$lyrics.map { _ in () }.eraseToAnyPublisher(),
            player.$isPlaying.map { _ in () }.eraseToAnyPublisher(),
            player.lyricsCursor.$activeIndex.map { _ in () }.eraseToAnyPublisher()
        ]
        Publishers.MergeMany(triggers)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.refresh() }
            .store(in: &cancellables)
        refresh()
    }

    private func refresh() {
        let settings = SettingsManager.shared
        guard settings.showMenuBarItem else {
            if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
            statusItem = nil
            contentView = nil
            stopAnimating()
            return
        }
        let item = statusItem ?? makeStatusItem()
        let showsLine = settings.menuBarItemShowsLyrics && currentLine != nil
        contentView?.showsKaraoke = settings.menuBarItemShowsKaraoke && showsLine
        if contentView?.showsKaraoke == true { contentView?.reveal = reveal }
        let text = settings.menuBarItemShowsOnlyIcon ? "" : title
        contentView?.text = text
        contentView?.needsDisplay = true
        // A lyric line keeps the item at the chosen width, so the menu bar does
        // not resize as lines change; anything else shrinks to fit.
        let fitting = contentView?.fittingWidth(for: text) ?? CGFloat(settings.menuBarItemWidth)
        item.length = showsLine ? CGFloat(settings.menuBarItemWidth)
            : min(CGFloat(settings.menuBarItemWidth), fitting)
        item.button?.setAccessibilityLabel(text.isEmpty ? "muda" : text)
        updateAnimation()
    }

    private func makeStatusItem() -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        // The button keeps the click handling and the menu; everything visible
        // is drawn by a view laid over it.
        let view = MenuBarContentView()
        view.icon = icon
        if let button = item.button {
            view.frame = button.bounds
            view.autoresizingMask = [.width, .height]
            button.addSubview(view)
        }
        item.menu = makeMenu()
        statusItem = item
        contentView = view
        return item
    }

    private var currentLine: LyricLine? {
        let player = PlayerService.shared
        guard let lyrics = player.lyrics,
              let index = player.lyricsCursor.activeIndex,
              lyrics.lines.indices.contains(index) else { return nil }
        let line = lyrics.lines[index]
        return line.text.isEmpty ? nil : line
    }

    private var title: String {
        if SettingsManager.shared.menuBarItemShowsLyrics, let line = currentLine { return line.text }
        guard let track = PlayerService.shared.currentTrack else { return "" }
        let names = track.artistNames
        return names.isEmpty ? track.name : "\(track.name) - \(names)"
    }

    private var reveal: [Double] {
        let player = PlayerService.shared
        guard let line = currentLine, let lyrics = player.lyrics else { return [] }
        return LyricLineReveal.progress(for: line, in: lyrics.lines, at: player.livePlaybackTime)
    }

    /// Both the scrolling and the karaoke sweep are driven off one tick, and
    /// only while something is playing.
    private func updateAnimation() {
        let animates = statusItem != nil
            && !SettingsManager.shared.menuBarItemShowsOnlyIcon
            && PlayerService.shared.isPlaying
        if animates, animationTimer == nil {
            let timer = Timer(timeInterval: MenuBarContentView.frameInterval, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
            RunLoop.main.add(timer, forMode: .common)
            animationTimer = timer
        } else if !animates {
            stopAnimating()
        }
    }

    private func stopAnimating() {
        animationTimer?.invalidate()
        animationTimer = nil
    }

    private func tick() {
        guard let view = contentView else { return }
        view.advance(by: MenuBarContentView.frameInterval)
        if view.showsKaraoke { view.reveal = reveal }
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(item(String(localized: "播放/暂停"), #selector(togglePlayPause)))
        menu.addItem(item(String(localized: "上一首"), #selector(previousTrack)))
        menu.addItem(item(String(localized: "下一首"), #selector(nextTrack)))
        menu.addItem(.separator())
        menu.addItem(item(String(localized: "显示主窗口"), #selector(showMainWindow)))
        menu.addItem(item(String(localized: "退出"), #selector(quit)))
        return menu
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func togglePlayPause() { PlayerService.shared.togglePlayPause() }
    @objc private func previousTrack() { PlayerService.shared.previous() }
    @objc private func nextTrack() { PlayerService.shared.next() }

    @objc private func showMainWindow() {
        AppDelegate.shared?.openMainWindow?()
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func quit() { NSApp.terminate(nil) }
}

/// The item's visible content, drawn over the status bar button so a line too
/// long for the fixed width can scroll and can be coloured as it is sung.
@MainActor
private final class MenuBarContentView: NSView {
    static let frameInterval: TimeInterval = 1.0 / 30

    var text = "" {
        didSet {
            guard text != oldValue else { return }
            offset = 0
            holdUntil = Date().addingTimeInterval(Self.hold)
            needsDisplay = true
        }
    }

    /// One 0…1 value per character of `text`, while karaoke is on.
    var reveal: [Double] = [] { didSet { needsDisplay = true } }
    var showsKaraoke = false { didSet { needsDisplay = true } }
    var icon: NSImage? { didSet { tintedIcon = nil; needsDisplay = true } }

    private static let leadingInset: CGFloat = 0
    private static let trailingInset: CGFloat = 4
    private static let gap: CGFloat = 8
    private static let scrollSpeed: CGFloat = 26
    private static let hold: TimeInterval = 1.6

    private var offset: CGFloat = 0
    private var holdUntil: Date?
    private var tintedIcon: NSImage?

    /// Clicks belong to the button underneath, which owns the menu.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        needsDisplay = true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        tintedIcon = nil
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        if let icon {
            let size = icon.size
            tinted(icon).draw(in: NSRect(x: bounds.maxX - Self.trailingInset - size.width,
                                          y: (bounds.height - size.height) / 2,
                                          width: size.width, height: size.height),
                               from: .zero, operation: .sourceOver, fraction: 1)
        }
        guard !text.isEmpty else { return }
        let attributed = attributedText()
        let size = attributed.size()
        let rect = textRect()
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: rect).addClip()
        attributed.draw(at: NSPoint(x: rect.minX - offset, y: (bounds.height - size.height) / 2))
        NSGraphicsContext.restoreGraphicsState()
    }

    /// Moves a line that does not fit along, pausing at both ends.
    func advance(by interval: TimeInterval) {
        let overflow = attributedText().size().width - textRect().width
        guard overflow > 0 else {
            offset = 0
            return
        }
        let now = Date()
        if let holdUntil, now < holdUntil { return }
        if offset >= overflow {
            offset = 0
            holdUntil = now.addingTimeInterval(Self.hold)
            needsDisplay = true
            return
        }
        offset = min(offset + Self.scrollSpeed * CGFloat(interval), overflow)
        if offset >= overflow { holdUntil = now.addingTimeInterval(Self.hold) }
        needsDisplay = true
    }

    /// The width the item needs to show `text` in full, icon included.
    func fittingWidth(for text: String) -> CGFloat {
        let width = (text as NSString).size(withAttributes: [.font: NSFont.menuBarFont(ofSize: 0)]).width
        return width + (icon?.size.width ?? 0) + Self.gap + Self.leadingInset + Self.trailingInset
    }

    private func textRect() -> NSRect {
        let iconWidth = icon?.size.width ?? 0
        let width = max(bounds.width - iconWidth - Self.gap - Self.leadingInset - Self.trailingInset, 0)
        return NSRect(x: Self.leadingInset, y: 0, width: width, height: bounds.height)
    }

    private func attributedText() -> NSAttributedString {
        let font = NSFont.menuBarFont(ofSize: 0)
        guard showsKaraoke, reveal.count == text.count else {
            return NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.labelColor])
        }
        let result = NSMutableAttributedString()
        for (index, character) in text.enumerated() {
            let progress = index < reveal.count ? reveal[index] : 1
            result.append(NSAttributedString(string: String(character),
                                             attributes: [.font: font, .foregroundColor: color(at: progress)]))
        }
        return result
    }

    /// The menu bar's own text colour up to the sung colour.
    private func color(at progress: Double) -> NSColor {
        guard progress > 0 else { return .labelColor }
        let sung = NSColor(Theme.accent)
        guard progress < 1 else { return sung }
        guard let from = NSColor.labelColor.usingColorSpace(.sRGB),
              let to = sung.usingColorSpace(.sRGB),
              let mixed = from.blended(withFraction: CGFloat(progress), of: to) else { return sung }
        return mixed
    }

    private func tinted(_ image: NSImage) -> NSImage {
        if let tintedIcon { return tintedIcon }
        let tinted = NSImage(size: image.size, flipped: false) { rect in
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.compositingOperation = .sourceIn
            NSColor.labelColor.setFill()
            rect.fill()
            NSGraphicsContext.restoreGraphicsState()
            return true
        }
        tintedIcon = tinted
        return tinted
    }
}

/// The app icon's note, lifted from the icon asset itself so the menu bar
/// always matches it — without the icon's rounded-square frame, and as a
/// template image so the system tints it for light and dark menu bars.
private enum MenuBarIcon {
    static func image() -> NSImage? {
        guard let url = Bundle.main.url(forResource: "muda", withExtension: "png",
                                        subdirectory: "AppIcon.icon/Assets"),
              let source = NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let glyph = glyphMask(of: source) else { return nil }
        let size = NSSize(width: 19, height: 16)
        let representations = [CGFloat(1), 2].compactMap { representation(of: glyph, size: size, scale: $0) }
        guard !representations.isEmpty else { return nil }
        let image = NSImage(size: size)
        representations.forEach { image.addRepresentation($0) }
        image.isTemplate = true
        return image
    }

    /// The asset is a white glyph on a flat dark square, so a pixel's coverage
    /// is how far its brightness rises above that background. The square
    /// itself is dropped by cropping to the glyph.
    private static func glyphMask(of source: CGImage) -> CGImage? {
        let width = source.width
        let height = source.height
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data else { return nil }
        context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pixels = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
        let background = brightness(pixels, at: 0)
        var mask = [UInt8](repeating: 0, count: width * height * 4)
        var bounds = CGRect.null
        for y in 0..<height {
            for x in 0..<width {
                let index = (y * width + x) * 4
                let coverage = (brightness(pixels, at: index) - background) / (1 - background)
                guard coverage > 0 else { continue }
                mask[index + 3] = UInt8((min(coverage, 1) * 255).rounded())
                if coverage > 0.5 {
                    bounds = bounds.union(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
        guard !bounds.isNull,
              let provider = CGDataProvider(data: Data(mask) as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: false,
                                  intent: .defaultIntent) else { return nil }
        return image.cropping(to: bounds)
    }

    private static func brightness(_ pixels: UnsafePointer<UInt8>, at index: Int) -> Double {
        (0.2126 * Double(pixels[index]) + 0.7152 * Double(pixels[index + 1]) + 0.0722 * Double(pixels[index + 2])) / 255
    }

    private static func representation(of glyph: CGImage, size: NSSize, scale: CGFloat) -> NSBitmapImageRep? {
        let width = Int(size.width * scale)
        let height = Int(size.height * scale)
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        // Fitted rather than stretched, so the glyph keeps the icon's proportions.
        let fit = min(size.width / CGFloat(glyph.width), size.height / CGFloat(glyph.height))
        let drawn = CGSize(width: CGFloat(glyph.width) * fit, height: CGFloat(glyph.height) * fit)
        context.draw(glyph, in: CGRect(x: (size.width - drawn.width) / 2 * scale,
                                       y: (size.height - drawn.height) / 2 * scale,
                                       width: drawn.width * scale, height: drawn.height * scale))
        guard let image = context.makeImage() else { return nil }
        let representation = NSBitmapImageRep(cgImage: image)
        representation.size = size
        return representation
    }
}
#endif
