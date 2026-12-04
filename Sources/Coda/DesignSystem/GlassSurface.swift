import SwiftUI
#if os(macOS)
import AppKit
#endif

/// Fallback for systems without `glassEffect`: the system material with a
/// hairline edge, without drawn highlights, spotlight or press deformation.
struct LegacyGlassBackground<S: Shape>: View {
    let shape: S

    var body: some View {
        surface
            .overlay {
                shape.stroke(.primary.opacity(0.08), lineWidth: 0.5)
                    .clipShape(shape)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var surface: some View {
        #if os(macOS)
        if ThemeStore.shared.glassStyle == .frosted {
            // The chosen frosted look: a real backdrop blur, so the window's
            // own translucency and whatever is behind it show through, over a
            // wash of the theme's surface.
            shape.fill(.ultraThinMaterial)
                .background { shape.fill(Theme.chromeTint ?? .clear) }
        } else {
            // A live backdrop across the full-height floating sidebar makes
            // native window transforms sample and blur the desktop repeatedly,
            // and AppKit's material is far more diffused and grey than iOS's.
            // Keep this surface self-contained.
            shape.fill(Theme.chromeSurface)
        }
        #else
        shape.fill(.ultraThinMaterial)
            .background { shape.fill(Theme.chromeTint ?? .clear) }
        #endif
    }
}

/// Shape and spacing belong to the caller; contrast and accessibility belong
/// here so the sidebar, dock, back control and phone capsules stay in sync.
struct FloatingGlassSurface<S: Shape>: ViewModifier {
    let shape: S
    @Environment(\.colorScheme) private var colorScheme

    private var shadowColor: Color {
        .black.opacity(colorScheme == .dark ? 0.16 : 0.06)
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(macOS)
        if #unavailable(macOS 26.0), ThemeStore.shared.glassStyle == .liquid {
            content
                .compatGlass(in: shape)
                .clipShape(shape)
                .background {
                    // Shadow only the outline behind the opaque fallback.
                    shape.fill(Theme.chromeSurface)
                        .shadow(color: shadowColor, radius: 8, y: 2)
                }
        } else {
            nativeSurface(content)
        }
        #else
        nativeSurface(content)
        #endif
    }

    private func nativeSurface(_ content: Content) -> some View {
        content.compatGlass(in: shape)
            .clipShape(shape)
            .shadow(color: shadowColor, radius: 8, y: 2)
    }
}

extension View {
    /// Floating chrome over scrolling content must own every touch inside its
    /// outline. The legacy glass material ignores hits, and on iOS 16/17 a bare
    /// hit shape still lets UIKit lists underneath receive the tap, so an empty
    /// gesture claims the gaps between controls. Apply it to a control
    /// container, never inside a Button's label, where it would win over the
    /// Button's own action.
    func blocksTouchPassThrough(in shape: some Shape) -> some View {
        background {
            shape.fill(Color.clear)
                .contentShape(shape)
                .onTapGesture {}
                #if os(iOS)
                // Before iOS 18 the root hosting view can return the page's
                // nested hosting view from UIKit hit testing even where
                // SwiftUI chrome sits on top, so a tap on a chrome Button also
                // reaches the row underneath. A real UIView behind the chrome
                // ends UIKit hit testing here; the chrome's SwiftUI controls
                // still receive the touch through their own hosting view.
                .background(UIKitTouchBarrier())
                #endif
                .accessibilityHidden(true)
        }
    }
}

#if os(macOS)
/// The pane the whole interface sits on when the window is not fully opaque.
/// The Dock's own translucency on macOS 26+ is liquid glass, so the window uses
/// the same glass; the frosted style and older systems blur the desktop instead.
struct BehindWindowBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        if #available(macOS 26.0, *), ThemeStore.shared.glassStyle == .liquid {
            let glass = NSGlassEffectView()
            glass.style = .regular
            // The system clips the window to this radius, so the glass's own
            // edge highlight follows the same curve instead of being cut off.
            glass.cornerRadius = 16
            return glass
        }
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .underWindowBackground
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}
#endif

#if os(iOS)
private struct UIKitTouchBarrier: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = true
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}
#endif
