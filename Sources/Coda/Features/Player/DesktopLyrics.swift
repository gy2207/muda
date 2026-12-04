#if os(macOS)
import AppKit
import SwiftUI

/// LyricsX-style desktop lyrics: a borderless, transparent window that never
/// becomes key and covers the one display the lyric frame sits on. Only the
/// frame is hit-testable (transparent regions pass clicks through). Its
/// position is kept in global screen coordinates, so dropping it on another
/// display moves the window there.
@MainActor
final class DesktopLyricsController: ObservableObject {
    static let shared = DesktopLyricsController()

    /// The display the window covers, in global screen coordinates.
    @Published private(set) var screenFrame: CGRect = .zero
    /// Centre of the lyric frame, in global screen coordinates (y up).
    @Published private(set) var center: CGPoint = .zero
    /// Width while an edge is being dragged; zero means the stored width.
    @Published private(set) var liveWidth: CGFloat = 0
    @Published private(set) var isResizing = false

    private var window: NSWindow?
    private var observers: [NSObjectProtocol] = []

    private enum Keys {
        static let centerX = "desktopLyrics.centerX"
        static let centerY = "desktopLyrics.centerY"
        static let legacyXFactor = "desktopLyrics.xFactor"
        static let legacyYFactor = "desktopLyrics.yFactor"
    }

    static let minimumWidth: CGFloat = 160
    private static let edgeMargin: CGFloat = 8
    private static let verticalMargin: CGFloat = 40

    private init() {
        let defaults = UserDefaults.standard
        if let x = defaults.object(forKey: Keys.centerX) as? Double,
           let y = defaults.object(forKey: Keys.centerY) as? Double {
            center = CGPoint(x: x, y: y)
        } else {
            // Positions used to be fractions of a window spanning every display.
            let union = NSScreen.screens.dropFirst()
                .reduce(NSScreen.screens.first?.frame ?? .zero) { $0.union($1.frame) }
            let x = defaults.object(forKey: Keys.legacyXFactor) as? Double ?? 0.5
            let y = defaults.object(forKey: Keys.legacyYFactor) as? Double ?? 0.9
            center = CGPoint(x: union.minX + union.width * x, y: union.maxY - union.height * y)
        }
    }

    var isVisible: Bool { window?.isVisible ?? false }

    func show() {
        if window == nil {
            let window = KeylessWindow(
                contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true
            )
            window.backgroundColor = .clear
            window.isOpaque = false
            window.hasShadow = false
            window.level = .floating
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
            window.sharingType = .none // keep lyrics out of screenshots/recordings
            window.isReleasedWhenClosed = false

            let host = NSHostingView(rootView: DesktopLyricsSurface())
            host.layer?.backgroundColor = .clear
            window.contentView = host
            self.window = window

            observers.append(NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.adopt(Self.screen(containing: self.center)?.frame)
                }
            })
        }
        adopt(Self.screen(containing: center)?.frame)
        window?.orderFrontRegardless()
    }

    func hide() {
        window?.orderOut(nil)
    }

    func sync(with enabled: Bool) {
        enabled ? show() : hide()
    }

    /// Width the frame takes on a display, from the stored fraction of it.
    func frameWidth(on screen: CGRect) -> CGFloat {
        Self.boundedWidth(
            screen.width * CGFloat(SettingsManager.shared.desktopLyricsFrameWidth), on: screen
        )
    }

    static func boundedWidth(_ width: CGFloat, on screen: CGRect) -> CGFloat {
        min(max(width, minimumWidth), max(minimumWidth, screen.width - 32))
    }

    private(set) var isDragging = false
    private var grabOffset: CGSize = .zero
    private var resizeEdge: HorizontalEdge = .trailing
    private var fixedEdge: CGFloat = 0
    private var mouseMonitor: Any?

    /// Start of a drag, with the cursor in global screen coordinates.
    func beginDrag(at cursor: CGPoint) {
        grabOffset = CGSize(width: center.x - cursor.x, height: center.y - cursor.y)
        isDragging = true
        updateMouseMonitor()
    }

    /// Live drag: the frame follows the cursor inside the display it is on.
    func drag(to cursor: CGPoint) {
        move(to: CGPoint(x: cursor.x + grabOffset.width, y: cursor.y + grabOffset.height))
    }

    /// Move the frame without a drag in progress; a resize keeps the opposite
    /// edge where it was.
    func move(to point: CGPoint) {
        var point = point
        if SettingsManager.shared.desktopLyricsCentered { point.x = screenFrame.midX }
        center = clamped(point, into: screenFrame)
    }

    /// End of a drag: the frame lands on the display under the cursor.
    func endDrag(at cursor: CGPoint) {
        guard isDragging else { return }
        let target = Self.screen(containing: cursor)?.frame
        if let target, target != screenFrame { adopt(target) }
        move(to: CGPoint(x: cursor.x + grabOffset.width, y: cursor.y + grabOffset.height))
        commit()
        isDragging = false
        updateMouseMonitor()
    }

    /// Start of an edge drag, with the cursor in global screen coordinates.
    func beginResize(_ edge: HorizontalEdge, at cursor: CGPoint) {
        let width = frameWidth(on: screenFrame)
        resizeEdge = edge
        fixedEdge = edge == .trailing ? center.x - width / 2 : center.x + width / 2
        isResizing = true
        updateMouseMonitor()
    }

    /// Live resize: the dragged edge follows the cursor and the opposite edge
    /// stays where it was. A centred frame grows and shrinks around its centre.
    func resize(to cursor: CGPoint) {
        guard isResizing, screenFrame.width > 0 else { return }
        let low: CGFloat
        let high: CGFloat
        if SettingsManager.shared.desktopLyricsCentered {
            let half = min(
                max(abs(cursor.x - screenFrame.midX), Self.minimumWidth / 2),
                screenFrame.width / 2 - Self.edgeMargin
            )
            low = screenFrame.midX - half
            high = screenFrame.midX + half
        } else {
            let limit = screenFrame.width - 2 * Self.edgeMargin
            var dragged = cursor.x
            let reach = min(Self.minimumWidth, limit)
            if resizeEdge == .trailing {
                dragged = min(max(dragged, fixedEdge + reach), screenFrame.maxX - Self.edgeMargin)
                low = fixedEdge
                high = dragged
            } else {
                dragged = max(min(dragged, fixedEdge - reach), screenFrame.minX + Self.edgeMargin)
                low = dragged
                high = fixedEdge
            }
        }
        liveWidth = high - low
        center = clamped(CGPoint(x: (low + high) / 2, y: center.y), into: screenFrame, width: liveWidth)
    }

    /// End of an edge drag: the new width is stored as a fraction of the display.
    func endResize(at cursor: CGPoint) {
        guard isResizing else { return }
        resize(to: cursor)
        guard screenFrame.width > 0 else { return }
        SettingsManager.shared.desktopLyricsFrameWidth = Double(liveWidth / screenFrame.width)
        commit()
        liveWidth = 0
        isResizing = false
        updateMouseMonitor()
    }

    private func cancelInteraction() {
        isDragging = false
        liveWidth = 0
        isResizing = false
        updateMouseMonitor()
    }

    /// Keep what a drag or a resize left behind.
    func commit() {
        UserDefaults.standard.set(center.x, forKey: Keys.centerX)
        UserDefaults.standard.set(center.y, forKey: Keys.centerY)
    }

    private func adopt(_ frame: CGRect?) {
        guard let frame, frame.width > 0 else { return }
        screenFrame = frame
        var point = clamped(center, into: frame)
        if SettingsManager.shared.desktopLyricsCentered { point.x = frame.midX }
        center = point
        window?.setFrame(frame, display: true)
    }

    /// Keeps the whole frame on its display, snapping to the display's centre
    /// lines within 8pt.
    private func clamped(_ point: CGPoint, into screen: CGRect, width: CGFloat? = nil) -> CGPoint {
        guard screen.width > 0 else { return point }
        let half = (width ?? frameWidth(on: screen)) / 2 + Self.edgeMargin
        var x = min(max(point.x, screen.minX + half), max(screen.minX + half, screen.maxX - half))
        var y = min(
            max(point.y, screen.minY + Self.verticalMargin),
            max(screen.minY + Self.verticalMargin, screen.maxY - Self.verticalMargin)
        )
        if abs(x - screen.midX) < 8 { x = screen.midX }
        if abs(y - screen.midY) < 8 { y = screen.midY }
        return CGPoint(x: x, y: y)
    }

    private static func screen(containing point: CGPoint) -> NSScreen? {
        NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.screens.first
    }

    /// The gesture can end without a callback once the cursor has left the
    /// window, which is where the other displays are; watch the mouse itself so
    /// the drop still lands, and let a fresh click clear an interaction that
    /// never finished.
    private func updateMouseMonitor() {
        let needed = isDragging || isResizing
        if needed, mouseMonitor == nil {
            mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) {
                [weak self] event in
                Task { @MainActor in
                    guard let self else { return }
                    if event.type == .leftMouseUp {
                        if self.isDragging { self.endDrag(at: NSEvent.mouseLocation) }
                        if self.isResizing { self.endResize(at: NSEvent.mouseLocation) }
                    } else {
                        self.cancelInteraction()
                    }
                }
                return event
            }
        } else if !needed, let monitor = mouseMonitor {
            NSEvent.removeMonitor(monitor)
            mouseMonitor = nil
        }
    }
}

/// A borderless window that never steals focus.
private final class KeylessWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

// MARK: - Content

/// Transparent surface over one display, placing the lyric frame at the
/// controller's global centre. The drag reads the cursor in global screen
/// coordinates rather than the gesture's translation, so the frame can be
/// carried past the window's edge and dropped on the next display.
private struct DesktopLyricsSurface: View {
    @ObservedObject private var controller = DesktopLyricsController.shared
    @StateObject private var player = PlayerService.shared
    @StateObject private var settings = SettingsManager.shared

    var body: some View {
        let screen = controller.screenFrame
        DesktopLyricsBox(width: controller.liveWidth > 0 ? controller.liveWidth : controller.frameWidth(on: screen))
            .overlay(alignment: .leading) { resizeHandle(.leading) }
            .overlay(alignment: .trailing) { resizeHandle(.trailing) }
            .position(
                x: settings.desktopLyricsCentered
                    ? screen.midX
                    : controller.center.x - screen.minX,
                y: screen.maxY - controller.center.y
            )
            .gesture(
                DragGesture()
                    .onChanged { _ in
                        let cursor = NSEvent.mouseLocation
                        if !controller.isDragging { controller.beginDrag(at: cursor) }
                        controller.drag(to: cursor)
                    }
                    .onEnded { _ in
                        controller.endDrag(at: NSEvent.mouseLocation)
                    },
                including: settings.desktopLyricsLocked ? .none : .all
            )
            .environmentObject(player)
            .environmentObject(settings)
    }

    /// Dragging an edge widens or narrows the frame and keeps the opposite
    /// edge where it was. The grip stays visible while the frame is unlocked,
    /// so the edges can be found without turning the border on.
    @ViewBuilder
    private func resizeHandle(_ edge: HorizontalEdge) -> some View {
        if !settings.desktopLyricsLocked {
            ZStack {
                Color.clear
                Capsule()
                    .fill(.white.opacity(controller.isResizing ? 0.85 : 0.35))
                    .frame(width: 3, height: 22)
            }
            .frame(width: 16)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture()
                    .onChanged { _ in
                        let cursor = NSEvent.mouseLocation
                        if !controller.isResizing { controller.beginResize(edge, at: cursor) }
                        controller.resize(to: cursor)
                    }
                    .onEnded { _ in
                        controller.endResize(at: NSEvent.mouseLocation)
                    }
            )
            .accessibilityHidden(true)
        }
    }
}

/// Faces offered for the desktop lyrics; the raw value is the stored setting.
enum DesktopLyricsFont: String, CaseIterable, Identifiable {
    case systemRounded = ""
    case system = "system"
    case pingfang = "pingfang"
    case songti = "songti"
    case kaiti = "kaiti"
    case yuanti = "yuanti"
    case hiragino = "hiragino"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .systemRounded: return "系统圆体"
        case .system: return "系统标准"
        case .pingfang: return "苹方"
        case .songti: return "宋体"
        case .kaiti: return "楷体"
        case .yuanti: return "圆体"
        case .hiragino: return "冬青黑体"
        }
    }

    /// The face for a weight, or nil for the two system faces, which are built
    /// from size and weight instead. Families without a face for a weight use
    /// the nearest one they do have.
    func postScriptName(weight: DesktopLyricsFontWeight) -> String? {
        let faces: [String]
        switch self {
        case .systemRounded, .system: return nil
        case .pingfang:
            faces = ["PingFangSC-Regular", "PingFangSC-Medium", "PingFangSC-Semibold", "PingFangSC-Semibold"]
        case .songti:
            faces = ["STSongti-SC-Regular", "STSongti-SC-Regular", "STSongti-SC-Bold", "STSongti-SC-Bold"]
        case .kaiti:
            faces = ["STKaitiSC-Regular", "STKaitiSC-Regular", "STKaitiSC-Bold", "STKaitiSC-Bold"]
        case .yuanti:
            faces = ["STYuanti-SC-Regular", "STYuanti-SC-Regular", "STYuanti-SC-Bold", "STYuanti-SC-Bold"]
        case .hiragino:
            faces = ["HiraginoSansGB-W3", "HiraginoSansGB-W3", "HiraginoSansGB-W6", "HiraginoSansGB-W6"]
        }
        return faces[weight.index]
    }
}

enum DesktopLyricsFontWeight: String, CaseIterable, Identifiable {
    case regular
    case medium
    case semibold
    case bold

    var id: String { rawValue }
    var index: Int { Self.allCases.firstIndex(of: self) ?? 0 }

    var displayName: String {
        switch self {
        case .regular: return "常规"
        case .medium: return "中等"
        case .semibold: return "半粗"
        case .bold: return "粗体"
        }
    }

    var fontWeight: Font.Weight {
        switch self {
        case .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        }
    }
}

/// Where the lines sit inside the capsule.
enum DesktopLyricsAlignment: String, CaseIterable, Identifiable {
    case center
    case leading
    case trailing

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .center: return "居中"
        case .leading: return "左对齐"
        case .trailing: return "右对齐"
        }
    }

    var textAlignment: NSTextAlignment {
        switch self {
        case .center: return .center
        case .leading: return .left
        case .trailing: return .right
        }
    }

    var stackAlignment: HorizontalAlignment {
        switch self {
        case .center: return .center
        case .leading: return .leading
        case .trailing: return .trailing
        }
    }

    var multiline: TextAlignment {
        switch self {
        case .center: return .center
        case .leading: return .leading
        case .trailing: return .trailing
        }
    }
}

/// Light colours that stay legible on the capsule's dark backdrop.
struct DesktopLyricsColorPreset: Identifiable {
    let name: String
    let hex: String
    var id: String { hex }

    static let all: [DesktopLyricsColorPreset] = [
        .init(name: "纯白", hex: "FFFFFF"),
        .init(name: "暖白", hex: "FFF3DC"),
        .init(name: "浅黄", hex: "FFE08A"),
        .init(name: "浅绿", hex: "BDEFC8"),
        .init(name: "浅青", hex: "AEE6E6"),
        .init(name: "浅蓝", hex: "B5D4FF"),
        .init(name: "浅粉", hex: "FFC9D6"),
    ]
}

extension Color {
    init?(desktopLyricsHex hex: String) {
        var digits = hex
        if digits.hasPrefix("#") { digits.removeFirst() }
        guard digits.count == 6, let value = UInt64(digits, radix: 16) else { return nil }
        self.init(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255,
            opacity: 1
        )
    }

    var desktopLyricsHex: String? {
        guard let color = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        let channel = { (component: CGFloat) in Int((component * 255).rounded()) }
        return String(format: "%02X%02X%02X",
                      channel(color.redComponent), channel(color.greenComponent), channel(color.blueComponent))
    }
}

/// A row of colour swatches with a free colour picker. A `followColor` adds a
/// first, dashed swatch that clears the stored value, so the colour follows the
/// lyric colour instead of one of its own.
private struct DesktopLyricsColorRow: View {
    let title: String
    @Binding var hex: String
    let followColor: Color?

    var body: some View {
        HStack(spacing: Theme.Spacing.small) {
            Text(title)
            Spacer()
            if let followColor {
                ColorSwatchButton(color: followColor, isSelected: hex.isEmpty, isDashed: true) { hex = "" }
                    .accessibilityLabel("跟随歌词颜色")
            }
            ForEach(DesktopLyricsColorPreset.all) { preset in
                ColorSwatchButton(
                    color: Color(desktopLyricsHex: preset.hex) ?? .white, isSelected: hex == preset.hex
                ) { hex = preset.hex }
                    .accessibilityLabel(preset.name)
            }
            ColorPicker("", selection: colorBinding, supportsOpacity: false)
                .labelsHidden()
        }
    }

    private var colorBinding: Binding<Color> {
        Binding(
            get: { Color(desktopLyricsHex: hex) ?? followColor ?? .white },
            set: { if let value = $0.desktopLyricsHex { hex = value } }
        )
    }
}

/// Appearance controls for the desktop lyrics, shown under its toggle.
struct DesktopLyricsAppearanceRows: View {
    @ObservedObject private var settings = SettingsManager.shared

    var body: some View {
        Picker("字体", selection: $settings.desktopLyricsFontFamily) {
            ForEach(DesktopLyricsFont.allCases) { font in
                Text(font.displayName).tag(font.rawValue)
            }
        }
        Picker("粗细", selection: $settings.desktopLyricsFontWeight) {
            ForEach(DesktopLyricsFontWeight.allCases) { weight in
                Text(weight.displayName).tag(weight.rawValue)
            }
        }
        Picker("对齐", selection: $settings.desktopLyricsAlignment) {
            ForEach(DesktopLyricsAlignment.allCases) { alignment in
                Text(alignment.displayName).tag(alignment.rawValue)
            }
        }
        Toggle("显示背景", isOn: $settings.desktopLyricsShowsBackground)
        Toggle("显示边框", isOn: $settings.desktopLyricsShowsFrame)
        Toggle("卡拉OK着色", isOn: $settings.desktopLyricsKaraoke)
        if settings.desktopLyricsKaraoke {
            DesktopLyricsColorRow(
                title: "已唱", hex: $settings.desktopLyricsSungColorHex, followColor: lyricColor
            )
            DesktopLyricsColorRow(
                title: "未唱", hex: $settings.desktopLyricsUnsungColorHex,
                followColor: lyricColor.opacity(0.45)
            )
        }
        Text("边框限定歌词的最大宽度，对齐以它为基准。未锁定时可直接拖动左右两侧的握把调整宽度；锁定后需点右上角的解锁按钮才能再移动或调整。")
            .font(Theme.Typography.caption)
            .foregroundStyle(.secondary)
        HStack {
            Text("字号")
            Slider(value: $settings.desktopLyricsFontSize,
                   in: SettingsManager.desktopLyricsFontSizeRange, step: 1)
            Text("\(Int(settings.desktopLyricsFontSize))")
                .font(Theme.Typography.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .frame(width: 28, alignment: .trailing)
        }
        DesktopLyricsColorRow(title: "颜色", hex: $settings.desktopLyricsColorHex, followColor: nil)
    }

    private var lyricColor: Color {
        Color(desktopLyricsHex: settings.desktopLyricsColorHex) ?? .white
    }
}

private struct DesktopLyricsBox: View {
    let width: CGFloat

    @EnvironmentObject private var player: PlayerService
    @ObservedObject private var lyricsCursor = PlayerService.shared.lyricsCursor
    @EnvironmentObject private var settings: SettingsManager

    private var currentLine: LyricLine? {
        guard player.isPlaying || PlayerService.shared.progress > 0,
              let lyrics = player.lyrics, !lyrics.isEmpty,
              let index = lyricsCursor.activeIndex else { return nil }
        return lyrics.lines[index]
    }

    private var font: DesktopLyricsFont {
        DesktopLyricsFont(rawValue: settings.desktopLyricsFontFamily) ?? .systemRounded
    }
    private var weight: DesktopLyricsFontWeight {
        DesktopLyricsFontWeight(rawValue: settings.desktopLyricsFontWeight) ?? .bold
    }
    private var alignment: DesktopLyricsAlignment {
        DesktopLyricsAlignment(rawValue: settings.desktopLyricsAlignment) ?? .center
    }
    private var size: CGFloat { CGFloat(settings.desktopLyricsFontSize) }
    private var textColor: Color { Color(desktopLyricsHex: settings.desktopLyricsColorHex) ?? .white }
    /// An unset karaoke colour follows the lyric colour: sung at full strength,
    /// unsung dimmed.
    private var sungColor: Color {
        Color(desktopLyricsHex: settings.desktopLyricsSungColorHex) ?? textColor
    }
    private var unsungColor: Color {
        Color(desktopLyricsHex: settings.desktopLyricsUnsungColorHex) ?? textColor.opacity(0.45)
    }
    private var showsFrame: Bool { settings.desktopLyricsShowsFrame }

    var body: some View {
        Group {
            // While adjusting, the frame stays on screen even with no line up,
            // so it can be moved, resized and unlocked.
            if showsFrame || hasLine {
                frame
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var frame: some View {
        lines
            .multilineTextAlignment(alignment.multiline)
            .lineLimit(2)
            // Fill the frame's inner width and align inside it. A fixed-width
            // frame centres its content, which would leave the alignment
            // deciding only how the lines sit against each other.
            .frame(
                maxWidth: .infinity,
                alignment: Alignment(horizontal: alignment.stackAlignment, vertical: .center)
            )
            .padding(.horizontal, 26)
            .padding(.vertical, 10)
            .frame(width: width)
            .frame(minHeight: showsFrame ? 44 : 0)
            .background { capsule }
            .overlay { frameBorder }
            .overlay(alignment: .topTrailing) { lockButton }
    }

    @ViewBuilder
    private var lines: some View {
        VStack(alignment: alignment.stackAlignment, spacing: 5) {
            if let line = currentLine, !line.text.isEmpty {
                if settings.lyricsAnnotation == .romaji, let romaji = line.romaji {
                    secondaryText(romaji, max(11, size * 0.58))
                }
                if settings.desktopLyricsKaraoke {
                    karaokeLine(line)
                } else {
                    LyricText(
                        line: line,
                        size: size,
                        weight: weight.fontWeight,
                        color: textColor,
                        alignment: alignment.textAlignment,
                        rounded: font == .systemRounded,
                        fontName: font.postScriptName(weight: weight)
                    )
                    .shadow(color: .black.opacity(0.5), radius: 3, y: 1)
                }
                if settings.showLyricsTranslation, let translation = line.translation {
                    secondaryText(translation, max(12, size * 0.62))
                }
            }
        }
    }

    /// The line recoloured as it is sung: characters the sweep has passed take
    /// the lyric colour, the rest stay dim. One `Text` carries the per-character
    /// colours, so the line still wraps and aligns as a single run.
    private func karaokeLine(_ line: LyricLine) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !player.isPlaying)) { _ in
            Text(karaokeText(line, at: player.livePlaybackTime))
                .font(face(size))
                .shadow(color: .black.opacity(0.5), radius: 3, y: 1)
        }
        .accessibilityRepresentation { Text(line.text) }
    }

    private func karaokeText(_ line: LyricLine, at time: TimeInterval) -> AttributedString {
        let reveal = reveal(for: line, at: time)
        var result = AttributedString()
        for (index, character) in line.text.enumerated() {
            var piece = AttributedString(String(character))
            let progress = index < reveal.count ? reveal[index] : 1
            piece.foregroundColor = karaokeColor(progress)
            result.append(piece)
        }
        return result
    }

    /// The colour a character takes at a point in the sweep, between the
    /// unsung and the sung colour.
    private func karaokeColor(_ progress: Double) -> Color {
        guard let from = NSColor(unsungColor).usingColorSpace(.sRGB),
              let to = NSColor(sungColor).usingColorSpace(.sRGB) else { return textColor }
        let mix = { (a: CGFloat, b: CGFloat) in a + (b - a) * CGFloat(progress) }
        return Color(
            .sRGB,
            red: mix(from.redComponent, to.redComponent),
            green: mix(from.greenComponent, to.greenComponent),
            blue: mix(from.blueComponent, to.blueComponent),
            opacity: mix(from.alphaComponent, to.alphaComponent)
        )
    }

    /// One 0…1 value per character: how far the sweep has passed it.
    private func reveal(for line: LyricLine, at time: TimeInterval) -> [Double] {
        if let words = line.words, !words.isEmpty {
            let syllables = words.map {
                LyricSyllable(text: $0.text, startTime: $0.start, endTime: $0.end)
            }
            var values = TimedLyricTextBuilder.attributes(from: syllables).map {
                LyricHighlightRevealProgress.progress(
                    playbackTime: time, timing: $0, detectionMode: .character, durationThreshold: 0.95
                )
            }
            let joined = words.map(\.text).joined()
            if joined.count != line.text.count {
                let leading = joined.count - joined.drop(while: \.isWhitespace).count
                values = Array(values.dropFirst(leading).prefix(line.text.count))
            }
            return values
        }
        // Only line-level timing exists, so sweep the line over the time it
        // stays up.
        let span = min(max((nextLineTime(after: line) ?? line.time + 4) - line.time, 0.6), 8)
        let played = min(max((time - line.time) / span, 0), 1) * Double(line.text.count)
        return (0..<line.text.count).map { min(max(played - Double($0), 0), 1) }
    }

    private func nextLineTime(after line: LyricLine) -> TimeInterval? {
        guard let lyrics = player.lyrics,
              let index = lyrics.lines.firstIndex(where: { $0.id == line.id }) else { return nil }
        let next = lyrics.lines.index(after: index)
        return next < lyrics.lines.endIndex ? lyrics.lines[next].time : nil
    }

    private func secondaryText(_ text: String, _ size: CGFloat) -> some View {
        Text(text)
            .font(secondaryFont(size))
            .foregroundStyle(textColor.opacity(0.78))
            .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
    }

    @ViewBuilder
    private var capsule: some View {
        if settings.desktopLyricsShowsBackground {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.black.opacity(0.42))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(.white.opacity(0.1), lineWidth: 0.5)
                )
        }
    }

    @ViewBuilder
    private var frameBorder: some View {
        if showsFrame {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                .allowsHitTesting(false)
        }
    }

    private var hasLine: Bool {
        guard let line = currentLine else { return false }
        return !line.text.isEmpty
    }

    @ViewBuilder
    private var lockButton: some View {
        if showsFrame {
            Button {
                settings.desktopLyricsLocked.toggle()
            } label: {
                Image(systemName: settings.desktopLyricsLocked ? "lock.fill" : "lock.open")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(6)
                    .background(Circle().fill(.black.opacity(0.6)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(settings.desktopLyricsLocked ? "解锁桌面歌词" : "锁定桌面歌词")
            .padding(6)
        }
    }

    /// Romaji and translation follow the chosen face and weight at a smaller size.
    private func secondaryFont(_ size: CGFloat) -> Font { face(size) }

    /// The chosen face at a size, or the system face when none was picked.
    private func face(_ size: CGFloat) -> Font {
        font.postScriptName(weight: weight).map { Font.custom($0, fixedSize: size) }
            ?? .system(size: size, weight: weight.fontWeight, design: font == .systemRounded ? .rounded : .default)
    }
}

#else
import SwiftUI

@MainActor
final class DesktopLyricsController {
    static let shared = DesktopLyricsController()
    private init() {}
    var isVisible: Bool { false }
    func show() {}
    func hide() {}
    func sync(with enabled: Bool) {}
}
#endif
