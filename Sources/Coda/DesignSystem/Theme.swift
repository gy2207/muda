import SwiftUI
#if os(macOS)
import AppKit
#endif

/// Design tokens: color, radius, spacing, layout metrics.
enum Theme {
    /// The theme's accent, or the system accent when no theme colour is
    /// chosen. Read through `ThemeStore` so a view repaints when the choice
    /// changes.
    static var accent: Color { ThemeStore.shared.palette.accent }

    /// Foreground for solid accent fills, following the accent's brightness.
    static var onAccent: Color { ThemeStore.shared.palette.onAccent }

    /// How solid the window's background surfaces are. Text and controls ignore
    /// this, so lowering it lets the desktop through without dimming content.
    /// The system's "reduce transparency" setting overrides it.
    static var surfaceOpacity: Double {
        let store = ThemeStore.shared
        return store.reduceTransparency ? 1 : store.windowOpacity
    }

    /// The window's own base surface: the theme's page colour when one is
    /// chosen, so nothing in the app keeps a system colour of its own.
    static var windowSurface: Color {
        (ThemeStore.shared.palette.pageBackground ?? Platform.windowBackgroundColor)
            .opacity(surfaceOpacity)
    }

    /// The base surface behind floating chrome — sidebar, playback bar, back
    /// control — which takes the theme's card surface.
    static var chromeSurface: Color {
        (ThemeStore.shared.palette.surface ?? Platform.windowBackgroundColor)
            .opacity(surfaceOpacity)
    }

    /// A wash of the theme's surface laid behind system glass and materials,
    /// so translucent chrome still takes the app's base colour, fading with the
    /// window's own opacity. `nil` when no theme colour is chosen, leaving the
    /// system material untouched.
    static var chromeTint: Color? {
        ThemeStore.shared.palette.surface.map { $0.opacity(0.55 * surfaceOpacity) }
    }

    /// Shared translucent surface for the iPad navigation and playback bars.
    static let barMaterial: Material = .regular

    /// Page and card surfaces: the theme's colours when one is chosen, and
    /// system semantic colors otherwise, which follow appearance and the
    /// increased-contrast setting.
    enum LikedMusic {
        static func background(_ scheme: ColorScheme) -> Color {
            if let color = ThemeStore.shared.palette.pageBackground {
                return color.opacity(Theme.surfaceOpacity)
            }
            #if os(iOS)
            return Color(uiColor: .systemGroupedBackground).opacity(Theme.surfaceOpacity)
            #else
            return Color(nsColor: .windowBackgroundColor).opacity(Theme.surfaceOpacity)
            #endif
        }
        static func surface(_ scheme: ColorScheme) -> Color {
            if let color = ThemeStore.shared.palette.surface {
                return color.opacity(Theme.surfaceOpacity)
            }
            #if os(iOS)
            return Color(uiColor: .secondarySystemGroupedBackground).opacity(Theme.surfaceOpacity)
            #else
            return Color(nsColor: .controlBackgroundColor).opacity(Theme.surfaceOpacity)
            #endif
        }
        static func accent(_ scheme: ColorScheme) -> Color { Theme.accent }
        static var cover: Color {
            if let color = ThemeStore.shared.palette.cover {
                return color.opacity(Theme.surfaceOpacity)
            }
            #if os(iOS)
            return Color(uiColor: .tertiarySystemFill).opacity(Theme.surfaceOpacity)
            #else
            return Color(nsColor: .quaternaryLabelColor).opacity(Theme.surfaceOpacity)
            #endif
        }
    }

    enum Radius {
        static let badge: CGFloat = 4
        static let small: CGFloat = 6
        static let standard: CGFloat = 8
        static let large: CGFloat = 12
        /// Playlist and album covers share the card radius.
        static let cover: CGFloat = 12
        static let panel: CGFloat = 16
    }

    /// Shared spacing rhythm. Safe-area clearance and optical corrections live
    /// with their owning component rather than being rounded to this scale.
    enum Spacing {
        static let micro: CGFloat = 2
        static let tight: CGFloat = 4
        static let small: CGFloat = 8
        static let control: CGFloat = 12
        static let component: CGFloat = 16
        /// Space within a composed component, independent of page section rhythm.
        static let group: CGFloat = 24
        static let phonePage: CGFloat = 20
        static let page: CGFloat = 24
        static let section: CGFloat = 20
        static let largeSection: CGFloat = 24
        static let discoverySection: CGFloat = 32
    }

    /// Semantic text styles on every platform, so Dynamic Type and the
    /// accessibility text sizes apply. Symbol sizes and lyric typography are
    /// intentionally separate roles.
    enum Typography {
        static let pageTitle: Font = .largeTitle.bold()
        static let sectionTitle: Font = .title2.weight(.semibold)
        static let detailTitle: Font = .title2.bold()
        static let cardTitle: Font = .headline
        static let body: Font = .body
        static let trackTitle: Font = .body.weight(.medium)
        #if os(iOS)
        static let secondary: Font = .subheadline
        static let caption: Font = .footnote
        #else
        static let secondary: Font = .callout
        static let caption: Font = .subheadline
        #endif
        static let badge: Font = .caption2.weight(.medium)
    }

    enum Layout {
        static var contentInset: CGFloat {
            #if os(iOS)
            UIDevice.current.userInterfaceIdiom == .phone ? Spacing.phonePage : Spacing.page
            #else
            Spacing.page
            #endif
        }
        static let dividedColumnSpacing: CGFloat = 32
        static let emptyStateInset: CGFloat = 40
        static let controlHeight: CGFloat = 44
        static let detailActionHeight: CGFloat = 56
        static let trackRowHeight: CGFloat = 64
        static let trackArtworkSize: CGFloat = 48
        static let trackRowHorizontalInset = Spacing.control
        /// Align row content, including its internal inset, to the page edge.
        static var trackListInset: CGFloat { contentInset - trackRowHorizontalInset }
        /// Home song shelves use one column width on Mac, iPad and iPhone:
        /// the width of a 393pt-wide iPhone's column (393 − 2×8 − 20pt peek).
        static let homeSongColumnWidth: CGFloat = 357
        /// Cover cards everywhere match the home radar cards.
        static let cardSize: CGFloat = 178
        static func fittedShelfCardSize(availableWidth: CGFloat, leadingInset: CGFloat, spacing: CGFloat = 16) -> CGFloat {
            let usableWidth = availableWidth - leadingInset - spacing
            // A zero-width proposal while the split view is resizing still needs one 1pt card.
            let visibleCount = max(1, Int(ceil((usableWidth + spacing) / (cardSize + spacing))))
            return max(1, (usableWidth - CGFloat(visibleCount - 1) * spacing) / CGFloat(visibleCount))
        }
        /// Row height for a shelf of cover cards: artwork, then up to two lines
        /// of title and one of subtitle.
        static let coverShelfHeight: CGFloat = cardSize + 96
        static let sidebarWidth: CGFloat = 332
        static let playerBarHeight: CGFloat = 64
        static let playerBarHorizontalMargin: CGFloat = 16
        static let playerBarProgressMinimumWidth: CGFloat = 720
        /// Gap between the floating player bar and the window's bottom edge.
        /// Must match the bar's own `.padding(.bottom,)` in PlayerBar.
        static let playerBarBottomMargin: CGFloat = 10
        /// Bottom inset pages need so scrolled content clears the floating bar.
        static var playerChromeClearance: CGFloat { playerBarHeight + playerBarBottomMargin }
        /// Extra breathing margin for scrollable content clearing chrome.
        static let scrollBreathingMargin: CGFloat = 8

        #if os(iOS)
        /// Shared dimensions for the floating iPad playback surface.
        static let iPadPlayerBarHeight = playerBarHeight
        static let iPadPlayerBarHorizontalMargin = playerBarHorizontalMargin
        static let iPadPlayerBarBottomMargin = playerBarBottomMargin
        static let iPadChromeCornerRadius: CGFloat = 26
        static var iPadPlayerChromeClearance: CGFloat {
            iPadPlayerBarHeight + iPadPlayerBarBottomMargin
        }

        #endif

        enum FloatingChrome {
            /// Total height of GlassTabBar: 56pt content + 2 * 4pt inset.
            static let tabBarHeight: CGFloat = 64
            /// Total height of legacy mini player bar: 44pt button + 2 * 4pt vertical padding.
            static let miniPlayerHeight: CGFloat = 52
            static let horizontalMargin: CGFloat = 12
            /// Spacing between mini player and tab bar in customTabInterface.
            static let barSpacing: CGFloat = 8
            /// Bottom padding under the tab bar.
            static let bottomMargin: CGFloat = 6
            /// Breathing margin ensuring content clears above the floating bars.
            static let extraPadding: CGFloat = 12

            /// Clearance needed when only the tab bar is visible.
            static var tabBarClearance: CGFloat {
                tabBarHeight + bottomMargin + extraPadding
            }

            /// Clearance needed when both mini player and tab bar are visible.
            static var fullChromeClearance: CGFloat {
                miniPlayerHeight + barSpacing + tabBarHeight + bottomMargin + extraPadding
            }
        }
        static let minWindowHeight: CGFloat = 640
        static let defaultWindowWidth: CGFloat = 1200
        static let defaultWindowHeight: CGFloat = 780
    }
}

/// Motion tokens. Springs stay close to critically damped: transitions settle
/// quickly without the overshoot that reads as decoration.
enum AppAnimation {
    static let quick = Animation.easeOut(duration: 0.15)
    static let standard = Animation.easeInOut(duration: 0.25)
    static let smooth = Animation.easeInOut(duration: 0.35)
    static let spring = Animation.spring(response: 0.32, dampingFraction: 0.85)
    static let bouncy = Animation.spring(response: 0.36, dampingFraction: 0.8)
    static let snappy = Animation.spring(response: 0.24, dampingFraction: 0.9)

    static let staggerDelay = 0.04
    static let maxStaggerDelay = 0.4

    static func stagger(for index: Int) -> Double {
        min(Double(index) * staggerDelay, maxStaggerDelay)
    }
}

extension View {
    /// `scrollClipDisabled` is iOS 17 / macOS 14; older systems clip normally.
    @ViewBuilder
    func compatScrollClipDisabled() -> some View {
        if #available(iOS 17.0, macOS 14.0, *) { scrollClipDisabled() } else { self }
    }

    /// Hides the toolbar background; `toolbarBackgroundVisibility` is
    /// macOS 15+/iOS 18+, so iOS 17 falls back to `toolbarBackground`.
    @ViewBuilder
    func compatHiddenToolbarBackground() -> some View {
        #if os(macOS)
        toolbarBackgroundVisibility(.hidden, for: .automatic)
        #else
        if #available(iOS 18.0, *) {
            toolbarBackgroundVisibility(.hidden, for: .automatic)
        } else {
            toolbarBackground(.hidden, for: .navigationBar)
        }
        #endif
    }

    /// Native glass on new systems, with the same fallback recipe across devices.
    func compatGlass(interactive: Bool = false, in shape: some Shape) -> some View {
        modifier(CompatibleGlassSurface(shape: shape, interactive: interactive))
    }
}

private struct CompatibleGlassSurface<S: Shape>: ViewModifier {
    let shape: S
    let interactive: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceTransparency {
            content.background(Theme.chromeSurface, in: shape)
        } else {
            nativeOrLegacy(content)
        }
    }

    @ViewBuilder
    private func nativeOrLegacy(_ content: Content) -> some View {
        #if compiler(<6.2)
        content.background(LegacyGlassBackground(shape: shape))
        #elseif os(macOS)
        if #available(macOS 26.0, *), ThemeStore.shared.glassStyle == .liquid {
            content.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
                .background { shape.fill(Theme.chromeTint ?? .clear) }
        } else {
            content.background(LegacyGlassBackground(shape: shape))
        }
        #elseif os(iOS)
        if #available(iOS 26.0, *), ThemeStore.shared.glassStyle == .liquid {
            content.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
                .background { shape.fill(Theme.chromeTint ?? .clear) }
        } else {
            content.background(LegacyGlassBackground(shape: shape))
        }
        #else
        content.background(LegacyGlassBackground(shape: shape))
        #endif
    }
}
