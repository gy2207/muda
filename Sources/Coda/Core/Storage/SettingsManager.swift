import SwiftUI

enum AudioQuality: String, CaseIterable, Identifiable {
    case standard
    case higher
    case exhigh
    case lossless
    case hires
    case jyeffect
    case sky
    case jymaster

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .standard: return String(localized: "标准")
        case .higher: return String(localized: "较高")
        case .exhigh: return String(localized: "极高")
        case .lossless: return String(localized: "无损")
        case .hires: return "Hi-Res"
        case .jyeffect: return String(localized: "高清臻音")
        case .sky: return String(localized: "沉浸环绕声")
        case .jymaster: return String(localized: "超清母带")
        }
    }

    var badge: String {
        switch self {
        case .standard: return String(localized: "标准")
        case .higher: return String(localized: "较高")
        case .exhigh: return String(localized: "极高")
        case .lossless: return String(localized: "无损")
        case .hires: return String(localized: "高解析")
        case .jyeffect: return String(localized: "高清臻音")
        case .sky: return String(localized: "沉浸环绕声")
        case .jymaster: return String(localized: "超清母带")
        }
    }
}

enum AppAppearance: String, CaseIterable, Identifiable {
    case auto, light, dark

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: return String(localized: "跟随系统")
        case .light: return String(localized: "浅色")
        case .dark: return String(localized: "深色")
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .auto: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// What to show above Japanese lyrics.
enum LyricsAnnotation: String, CaseIterable, Identifiable {
    case off
    case romaji
    case furigana

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .off: return String(localized: "关闭")
        case .romaji: return String(localized: "罗马音")
        case .furigana: return String(localized: "汉字读音")
        }
    }
}

@MainActor
final class SettingsManager: ObservableObject {
    static let shared = SettingsManager()

    /// Internal rather than private: `AudioCache` reads its own limit straight
    /// from `UserDefaults` before any settings object exists, and must spell
    /// the key the same way.
    enum Keys {
        static let quality = "settings.audioQuality"
        static let highestQuality = "settings.alwaysHighestAudioQuality"
        static let appearance = "settings.appearance"
        static let showTranslation = "settings.showLyricsTranslation"
        static let showRomaji = "settings.showLyricsRomaji"  // migrated to `annotation`
        static let annotation = "settings.lyricsAnnotation"
        static let verbatimLyrics = "settings.verbatimLyrics"
        static let volume = "settings.volume"
        static let fmMode = "settings.fmMode"
        /// Gray-track unblocking is always on; these settings were removed.
        static let legacyUnblock = ["settings.enableUnblock", "settings.enabledUnblockSources"]
        static let autoCheckUpdates = "settings.autoCheckUpdates"
        static let desktopLyrics = "settings.showDesktopLyrics"
        #if os(macOS)
        static let automix = "settings.automixEnabled"
        static let automixTransitions = "settings.automixTransitions"
        static let automixOrder = "settings.automixOrder"
        static let loudnessCompensation = "settings.loudnessCompensation"
        static let audioCacheLimit = "settings.audioCacheLimit"
        static let outputDevice = "settings.outputDeviceUID"
        #endif
        #if os(iOS)
        static let keepNowPlayingAwake = "settings.keepNowPlayingAwake"
        static let mixWithOtherApps = "settings.mixWithOtherApps"
        #endif
        static let desktopLyricsCentered = "settings.desktopLyricsCentered"
        static let desktopLyricsFontFamily = "settings.desktopLyricsFontFamily"
        static let desktopLyricsFontWeight = "settings.desktopLyricsFontWeight"
        static let desktopLyricsAlignment = "settings.desktopLyricsAlignment"
        static let desktopLyricsShowsBackground = "settings.desktopLyricsShowsBackground"
        static let desktopLyricsShowsFrame = "settings.desktopLyricsShowsFrame"
        static let desktopLyricsLocked = "settings.desktopLyricsLocked"
        static let desktopLyricsFrameWidth = "settings.desktopLyricsFrameWidth"
        static let desktopLyricsFontSize = "settings.desktopLyricsFontSize"
        static let desktopLyricsColorHex = "settings.desktopLyricsColorHex"
        static let desktopLyricsKaraoke = "settings.desktopLyricsKaraoke"
        static let desktopLyricsSungColorHex = "settings.desktopLyricsSungColorHex"
        static let desktopLyricsUnsungColorHex = "settings.desktopLyricsUnsungColorHex"
        static let themeColorHex = "settings.themeColorHex"
        static let accentColorHex = "settings.accentColorHex"
        static let customColors = "settings.customColors"
        static let menuBarItem = "settings.menuBarItem"
        static let menuBarItemOnlyIcon = "settings.menuBarItemOnlyIcon"
        static let menuBarItemLyrics = "settings.menuBarItemLyrics"
        static let menuBarItemKaraoke = "settings.menuBarItemKaraoke"
        static let menuBarItemWidth = "settings.menuBarItemWidth"
        static let accentFollowsTheme = "settings.accentFollowsTheme"
        static let glassStyle = "settings.glassStyle"
        static let windowOpacity = "settings.windowOpacity"
        static let mainWindowAmbientBackground = "settings.showMainWindowAmbientBackground"
        static let mainWindowAmbientBackgroundIntensity = "settings.mainWindowAmbientBackgroundIntensity"
        static let enableAudioCache = "settings.enableAudioCache"
        static let audioCacheSizeMB = "settings.audioCacheSizeMB"
        static let audioCacheAutomatic = "settings.audioCacheAutomatic"
    }

    @Published var audioQuality: AudioQuality {
        didSet { UserDefaults.standard.set(audioQuality.rawValue, forKey: Keys.quality) }
    }

    @Published var alwaysHighestAudioQuality: Bool {
        didSet { UserDefaults.standard.set(alwaysHighestAudioQuality, forKey: Keys.highestQuality) }
    }

    var preferredPlaybackQuality: AudioQuality {
        alwaysHighestAudioQuality ? .jymaster : audioQuality
    }

    static let audioCacheSizeRangeMB = 100...10_000
    static let audioCacheSizeStepMB = 100

    /// Use locally stored audio files before resolving a remote source and
    /// retain completed remote playback for future requests.
    @Published var enableAudioCache: Bool {
        didSet { UserDefaults.standard.set(enableAudioCache, forKey: Keys.enableAudioCache) }
    }

    /// Size the song cache from the device's free space instead of
    /// `audioCacheSizeMB`; see `AutomaticCacheLimit`.
    @Published var audioCacheAutomatic: Bool {
        didSet { UserDefaults.standard.set(audioCacheAutomatic, forKey: Keys.audioCacheAutomatic) }
    }

    static func normalizedAudioCacheSizeMB(_ value: Int) -> Int {
        let boundedValue = min(
            max(value, audioCacheSizeRangeMB.lowerBound),
            audioCacheSizeRangeMB.upperBound
        )
        let distanceFromLowerBound = boundedValue - audioCacheSizeRangeMB.lowerBound
        return audioCacheSizeRangeMB.lowerBound
            + Int((Double(distanceFromLowerBound) / Double(audioCacheSizeStepMB)).rounded())
                * audioCacheSizeStepMB
    }

    @Published var audioCacheSizeMB: Int {
        didSet {
            let normalizedValue = Self.normalizedAudioCacheSizeMB(audioCacheSizeMB)
            guard normalizedValue == audioCacheSizeMB else {
                audioCacheSizeMB = normalizedValue
                return
            }
            UserDefaults.standard.set(audioCacheSizeMB, forKey: Keys.audioCacheSizeMB)
        }
    }

    // Retain the legacy sync value, but appearance now always follows the system.
    @Published private(set) var appearance: AppAppearance = .auto


    @Published var showLyricsTranslation: Bool {
        didSet { UserDefaults.standard.set(showLyricsTranslation, forKey: Keys.showTranslation) }
    }

    /// Check for updates on launch. When off, no update sheet appears
    /// automatically; the user can still check manually (#42).
    @Published var autoCheckUpdates: Bool {
        didSet {
            UserDefaults.standard.set(autoCheckUpdates, forKey: Keys.autoCheckUpdates)
            #if os(macOS)
            UpdaterManager.shared.setAutomaticChecks(autoCheckUpdates)
            #endif
        }
    }

    /// Reading shown for Japanese lyrics: a romaji line above, furigana over
    /// the kanji, or nothing.
    @Published var lyricsAnnotation: LyricsAnnotation {
        didSet { UserDefaults.standard.set(lyricsAnnotation.rawValue, forKey: Keys.annotation) }
    }

    /// Karaoke-style word-by-word highlighting when the song has verbatim
    /// (yrc) lyrics; falls back to line highlighting when it doesn't.
    @Published private(set) var verbatimLyrics = true

    /// Floating desktop lyrics window (LyricsX-style).
    @Published var showDesktopLyrics: Bool {
        didSet { UserDefaults.standard.set(showDesktopLyrics, forKey: Keys.desktopLyrics) }
    }
    #if os(macOS)

    /// The AutoMix master switch. Off means no per-track analysis at all, and
    /// every sub-setting below is inert. Opt-in: AutoMix costs CPU (analysis),
    /// sometimes network (the order's candidates),
    /// so it does not turn itself on. macOS-only for now (spec §7).
    @Published var automixEnabled: Bool {
        didSet { UserDefaults.standard.set(automixEnabled, forKey: Keys.automix) }
    }

    /// Beat-matched / crossfaded hand-overs between queue tracks. Off still
    /// gives gapless playback, and off is *only* a statement about the seam:
    /// analysis still runs when another sub-setting below wants it.
    @Published var automixTransitionsEnabled: Bool {
        didSet {
            UserDefaults.standard.set(automixTransitionsEnabled,
                                      forKey: Keys.automixTransitions)
        }
    }

    /// The `.autoMix` queue order — reorder the queue by how well the seams
    /// come out. It scores candidates, which means downloading tracks the
    /// listener has not asked for yet, so it is off by default even under an
    /// AutoMix that is on.
    @Published var automixOrderEnabled: Bool {
        didSet { UserDefaults.standard.set(automixOrderEnabled, forKey: Keys.automixOrder) }
    }

    /// Even out mastering loudness differences between songs, so the next
    /// track does not arrive several dB louder. Needs AutoMix's per-track
    /// analysis, so it is inert while AutoMix is off.
    @Published var loudnessCompensationEnabled: Bool {
        didSet {
            UserDefaults.standard.set(loudnessCompensationEnabled,
                                      forKey: Keys.loudnessCompensation)
        }
    }

    /// Audio cache LRU limit in bytes; 0 = unlimited. AudioCache reads the
    /// same defaults key at startup and receives changes from here.
    @Published var audioCacheLimit: Int64 {
        didSet {
            UserDefaults.standard.set(audioCacheLimit, forKey: Keys.audioCacheLimit)
            Task { await EngineAudioCache.shared.setLimitBytes(audioCacheLimit) }
        }
    }

    /// CoreAudio UID of the chosen output device; "" follows the system
    /// default. UID rather than the numeric AudioDeviceID, which is not
    /// stable across launches. Written by `AudioOutputController`.
    @Published var outputDeviceUID: String {
        didSet { UserDefaults.standard.set(outputDeviceUID, forKey: Keys.outputDevice) }
    }

    /// The menu bar item: a drawn note icon, optionally followed by the current
    /// lyric line or the track title.
    @Published var showMenuBarItem: Bool {
        didSet { UserDefaults.standard.set(showMenuBarItem, forKey: Keys.menuBarItem) }
    }

    /// Show the icon alone, without any text beside it.
    @Published var menuBarItemShowsOnlyIcon: Bool {
        didSet { UserDefaults.standard.set(menuBarItemShowsOnlyIcon, forKey: Keys.menuBarItemOnlyIcon) }
    }

    /// Show the current lyric line beside the icon instead of the track title.
    @Published var menuBarItemShowsLyrics: Bool {
        didSet { UserDefaults.standard.set(menuBarItemShowsLyrics, forKey: Keys.menuBarItemLyrics) }
    }

    /// Colour the lyric line as it is sung, like the desktop lyrics do.
    @Published var menuBarItemShowsKaraoke: Bool {
        didSet { UserDefaults.standard.set(menuBarItemShowsKaraoke, forKey: Keys.menuBarItemKaraoke) }
    }

    /// The item's fixed width, so the menu bar stops resizing as the text
    /// beside the icon changes.
    static let menuBarItemWidthRange: ClosedRange<Double> = 80...400

    @Published var menuBarItemWidth: Double {
        didSet { UserDefaults.standard.set(menuBarItemWidth, forKey: Keys.menuBarItemWidth) }
    }
    #endif

    #if os(iOS)
    /// Keep the screen from auto-locking while the now-playing page is shown.
    @Published var keepNowPlayingAwake: Bool {
        didSet { UserDefaults.standard.set(keepNowPlayingAwake, forKey: Keys.keepNowPlayingAwake) }
    }

    /// Play alongside other apps' audio. The system does not treat a mixable
    /// app as the Now Playing app, so the lock screen and CarPlay lose the song.
    @Published var mixWithOtherApps: Bool {
        didSet { UserDefaults.standard.set(mixWithOtherApps, forKey: Keys.mixWithOtherApps) }
    }
    #endif

    /// Lock the desktop-lyrics capsule to the horizontal centre of the screen
    /// instead of the free-drag position (#48).
    @Published var desktopLyricsCentered: Bool {
        didSet { UserDefaults.standard.set(desktopLyricsCentered, forKey: Keys.desktopLyricsCentered) }
    }

    static let desktopLyricsFontSizeRange: ClosedRange<Double> = 16...48

    /// PostScript name of the desktop-lyrics face; empty means the system
    /// rounded face, and `DesktopLyricsFont` holds the choices.
    @Published var desktopLyricsFontFamily: String {
        didSet { UserDefaults.standard.set(desktopLyricsFontFamily, forKey: Keys.desktopLyricsFontFamily) }
    }

    @Published var desktopLyricsFontSize: Double {
        didSet { UserDefaults.standard.set(desktopLyricsFontSize, forKey: Keys.desktopLyricsFontSize) }
    }

    @Published var desktopLyricsFontWeight: String {
        didSet { UserDefaults.standard.set(desktopLyricsFontWeight, forKey: Keys.desktopLyricsFontWeight) }
    }

    @Published var desktopLyricsAlignment: String {
        didSet { UserDefaults.standard.set(desktopLyricsAlignment, forKey: Keys.desktopLyricsAlignment) }
    }

    @Published var desktopLyricsShowsBackground: Bool {
        didSet { UserDefaults.standard.set(desktopLyricsShowsBackground, forKey: Keys.desktopLyricsShowsBackground) }
    }

    /// Show the lyric frame's border, lock button and resize edges. The frame
    /// still bounds the lyrics while it is hidden.
    @Published var desktopLyricsShowsFrame: Bool {
        didSet { UserDefaults.standard.set(desktopLyricsShowsFrame, forKey: Keys.desktopLyricsShowsFrame) }
    }

    @Published var desktopLyricsLocked: Bool {
        didSet { UserDefaults.standard.set(desktopLyricsLocked, forKey: Keys.desktopLyricsLocked) }
    }

    /// The frame's width as a fraction of the screen, so it survives a
    /// display change.
    static let desktopLyricsFrameWidthRange: ClosedRange<Double> = 0.05...1

    @Published var desktopLyricsFrameWidth: Double {
        didSet { UserDefaults.standard.set(desktopLyricsFrameWidth, forKey: Keys.desktopLyricsFrameWidth) }
    }

    /// sRGB hex, so a chosen colour survives a relaunch without archiving one.
    @Published var desktopLyricsColorHex: String {
        didSet { UserDefaults.standard.set(desktopLyricsColorHex, forKey: Keys.desktopLyricsColorHex) }
    }

    /// Recolour the lyric as it is sung: sung characters in the lyric colour,
    /// the rest dim until the sweep reaches them.
    @Published var desktopLyricsKaraoke: Bool {
        didSet { UserDefaults.standard.set(desktopLyricsKaraoke, forKey: Keys.desktopLyricsKaraoke) }
    }

    /// Karaoke colours as sRGB hex. An empty value follows the lyric colour:
    /// full strength for the sung part, dimmed for the rest.
    @Published var desktopLyricsSungColorHex: String {
        didSet { UserDefaults.standard.set(desktopLyricsSungColorHex, forKey: Keys.desktopLyricsSungColorHex) }
    }

    @Published var desktopLyricsUnsungColorHex: String {
        didSet { UserDefaults.standard.set(desktopLyricsUnsungColorHex, forKey: Keys.desktopLyricsUnsungColorHex) }
    }

    /// The colour setting a saved colour belongs to.
    enum CustomColorSlot: String {
        case theme, accent, lyrics, lyricsSung, lyricsUnsung
    }

    /// Colours saved from a picker, keyed by the setting they were saved in, so
    /// each colour row keeps a list of its own.
    @Published var customColors: [String: [String]] {
        didSet { UserDefaults.standard.set(customColors, forKey: Keys.customColors) }
    }

    /// The colour the whole interface is built from, as sRGB hex. Empty follows
    /// the system accent and the system surfaces.
    @Published var themeColorHex: String {
        didSet {
            UserDefaults.standard.set(themeColorHex, forKey: Keys.themeColorHex)
            syncPalette()
        }
    }

    /// The accent for icons and selection, as sRGB hex. Empty follows the
    /// system accent. Ignored while `accentFollowsTheme` is on.
    @Published var accentColorHex: String {
        didSet {
            UserDefaults.standard.set(accentColorHex, forKey: Keys.accentColorHex)
            syncPalette()
        }
    }

    /// Whether the accent is generated from the theme colour instead of the
    /// separately chosen one.
    @Published var accentFollowsTheme: Bool {
        didSet {
            UserDefaults.standard.set(accentFollowsTheme, forKey: Keys.accentFollowsTheme)
            syncPalette()
        }
    }

    /// Which translucent surface the floating chrome uses.
    @Published var glassStyle: String {
        didSet {
            UserDefaults.standard.set(glassStyle, forKey: Keys.glassStyle)
            ThemeStore.shared.glassStyle = CodaGlassStyle(rawValue: glassStyle) ?? .liquid
        }
    }

    /// How solid the main window's background surfaces are, so the desktop
    /// shows through the app while text and controls stay crisp.
    static let windowOpacityRange: ClosedRange<Double> = 0...1

    @Published var windowOpacity: Double {
        didSet {
            UserDefaults.standard.set(windowOpacity, forKey: Keys.windowOpacity)
            ThemeStore.shared.windowOpacity = windowOpacity
            syncPalette()
        }
    }

    private func syncPalette() {
        ThemeStore.shared.palette = ThemePalette(
            themeHex: themeColorHex,
            accentHex: accentColorHex,
            derivesAccent: accentFollowsTheme
        )
    }

    /// The appearance to render in: a chosen theme colour decides it, so text
    /// stays legible on that colour.
    var effectiveColorScheme: ColorScheme? {
        ThemeStore.shared.palette.scheme ?? appearance.colorScheme
    }

    static let mainWindowAmbientBackgroundIntensityRange = 0.5...1.5

    #if os(macOS)
    /// Default song-cache ceiling, shared with `AudioCache` so the two cannot
    /// disagree about what "unset" means.
    nonisolated static let defaultAudioCacheLimit: Int64 = 2_147_483_648  // 2 GB
    #endif

    /// Retained for compatibility with existing views and older sync records.
    @Published private(set) var showMainWindowAmbientBackground = false

    /// Multiplier applied to the main interface's artwork tint.
    @Published var mainWindowAmbientBackgroundIntensity: Double {
        didSet {
            UserDefaults.standard.set(
                mainWindowAmbientBackgroundIntensity,
                forKey: Keys.mainWindowAmbientBackgroundIntensity
            )
        }
    }
    private init() {
        let defaults = UserDefaults.standard
        audioQuality = defaults.string(forKey: Keys.quality).flatMap(AudioQuality.init) ?? .exhigh
        alwaysHighestAudioQuality = defaults.bool(forKey: Keys.highestQuality)
        enableAudioCache = defaults.object(forKey: Keys.enableAudioCache) as? Bool ?? true
        // A size somebody chose stays chosen; the untouched default becomes automatic.
        audioCacheAutomatic = defaults.object(forKey: Keys.audioCacheAutomatic) as? Bool
            ?? (defaults.object(forKey: Keys.audioCacheSizeMB) as? Int).map { $0 == AudioCache.defaultMaximumSizeMB } ?? true
        let storedAudioCacheSizeMB = defaults.object(forKey: Keys.audioCacheSizeMB) as? Int
            ?? AudioCache.defaultMaximumSizeMB
        let normalizedAudioCacheSizeMB = Self.normalizedAudioCacheSizeMB(storedAudioCacheSizeMB)
        audioCacheSizeMB = normalizedAudioCacheSizeMB
        defaults.set(normalizedAudioCacheSizeMB, forKey: Keys.audioCacheSizeMB)
        defaults.set(AppAppearance.auto.rawValue, forKey: Keys.appearance)
        defaults.removeObject(forKey: "settings.nowPlayingMode")
        showLyricsTranslation = defaults.object(forKey: Keys.showTranslation) as? Bool ?? true
        // Carry over the old on/off romaji toggle for anyone who had it on.
        let storedAnnotation = defaults.string(forKey: Keys.annotation).flatMap(LyricsAnnotation.init)
            ?? (defaults.bool(forKey: Keys.showRomaji) ? .romaji : .off)
        // Furigana no longer has a settings entry; keep only the romaji toggle.
        let annotation = storedAnnotation == .furigana ? LyricsAnnotation.off : storedAnnotation
        lyricsAnnotation = annotation
        defaults.set(annotation.rawValue, forKey: Keys.annotation)
        defaults.set(true, forKey: Keys.verbatimLyrics)
        Keys.legacyUnblock.forEach(defaults.removeObject(forKey:))
        autoCheckUpdates = defaults.object(forKey: Keys.autoCheckUpdates) as? Bool ?? true
        showDesktopLyrics = defaults.object(forKey: Keys.desktopLyrics) as? Bool ?? false
        #if os(macOS)
        automixEnabled = defaults.object(forKey: Keys.automix) as? Bool ?? false
        automixTransitionsEnabled =
            defaults.object(forKey: Keys.automixTransitions) as? Bool ?? true
        automixOrderEnabled = defaults.object(forKey: Keys.automixOrder) as? Bool ?? false
        loudnessCompensationEnabled =
            defaults.object(forKey: Keys.loudnessCompensation) as? Bool ?? true
        audioCacheLimit = (defaults.object(forKey: Keys.audioCacheLimit) as? Int64)
            ?? Self.defaultAudioCacheLimit
        outputDeviceUID = defaults.string(forKey: Keys.outputDevice) ?? ""
        showMenuBarItem = defaults.object(forKey: Keys.menuBarItem) as? Bool ?? false
        menuBarItemShowsOnlyIcon = defaults.object(forKey: Keys.menuBarItemOnlyIcon) as? Bool ?? false
        menuBarItemShowsLyrics = defaults.object(forKey: Keys.menuBarItemLyrics) as? Bool ?? false
        menuBarItemShowsKaraoke = defaults.object(forKey: Keys.menuBarItemKaraoke) as? Bool ?? false
        menuBarItemWidth = min(
            max(defaults.object(forKey: Keys.menuBarItemWidth) as? Double ?? 200,
                Self.menuBarItemWidthRange.lowerBound),
            Self.menuBarItemWidthRange.upperBound
        )
        #endif
        #if os(iOS)
        keepNowPlayingAwake = defaults.bool(forKey: Keys.keepNowPlayingAwake)
        mixWithOtherApps = defaults.bool(forKey: Keys.mixWithOtherApps)
        #endif
        desktopLyricsCentered = defaults.object(forKey: Keys.desktopLyricsCentered) as? Bool ?? false
        desktopLyricsFontFamily = defaults.string(forKey: Keys.desktopLyricsFontFamily) ?? ""
        let storedDesktopLyricsFontSize = defaults.object(forKey: Keys.desktopLyricsFontSize) as? Double ?? 26
        desktopLyricsFontSize = min(
            max(storedDesktopLyricsFontSize, Self.desktopLyricsFontSizeRange.lowerBound),
            Self.desktopLyricsFontSizeRange.upperBound
        )
        desktopLyricsColorHex = defaults.string(forKey: Keys.desktopLyricsColorHex) ?? "FFFFFF"
        desktopLyricsKaraoke = defaults.object(forKey: Keys.desktopLyricsKaraoke) as? Bool ?? true
        desktopLyricsSungColorHex = defaults.string(forKey: Keys.desktopLyricsSungColorHex) ?? ""
        desktopLyricsUnsungColorHex = defaults.string(forKey: Keys.desktopLyricsUnsungColorHex) ?? ""
        desktopLyricsFontWeight = defaults.string(forKey: Keys.desktopLyricsFontWeight) ?? "bold"
        desktopLyricsAlignment = defaults.string(forKey: Keys.desktopLyricsAlignment) ?? "center"
        desktopLyricsShowsBackground = defaults.object(forKey: Keys.desktopLyricsShowsBackground) as? Bool ?? true
        desktopLyricsShowsFrame = defaults.object(forKey: Keys.desktopLyricsShowsFrame) as? Bool ?? false
        desktopLyricsLocked = defaults.object(forKey: Keys.desktopLyricsLocked) as? Bool ?? false
        let storedDesktopLyricsFrameWidth = defaults.object(forKey: Keys.desktopLyricsFrameWidth) as? Double ?? 0.15
        desktopLyricsFrameWidth = min(
            max(storedDesktopLyricsFrameWidth, Self.desktopLyricsFrameWidthRange.lowerBound),
            Self.desktopLyricsFrameWidthRange.upperBound
        )
        defaults.set(false, forKey: Keys.mainWindowAmbientBackground)
        let storedAmbientBackgroundIntensity = defaults.object(
            forKey: Keys.mainWindowAmbientBackgroundIntensity
        ) as? Double ?? 1
        mainWindowAmbientBackgroundIntensity = min(
            max(storedAmbientBackgroundIntensity, Self.mainWindowAmbientBackgroundIntensityRange.lowerBound),
            Self.mainWindowAmbientBackgroundIntensityRange.upperBound
        )
        themeColorHex = defaults.string(forKey: Keys.themeColorHex) ?? ""
        accentColorHex = defaults.string(forKey: Keys.accentColorHex) ?? ColorPreset.defaultAccent.hex
        customColors = defaults.dictionary(forKey: Keys.customColors) as? [String: [String]] ?? [:]
        accentFollowsTheme = defaults.object(forKey: Keys.accentFollowsTheme) as? Bool ?? true
        glassStyle = defaults.string(forKey: Keys.glassStyle) ?? CodaGlassStyle.liquid.rawValue
        let storedWindowOpacity = defaults.object(forKey: Keys.windowOpacity) as? Double ?? 1
        windowOpacity = min(
            max(storedWindowOpacity, Self.windowOpacityRange.lowerBound),
            Self.windowOpacityRange.upperBound
        )
        ThemeStore.shared.glassStyle = CodaGlassStyle(rawValue: glassStyle) ?? .liquid
        ThemeStore.shared.windowOpacity = windowOpacity
        syncPalette()
    }
}
