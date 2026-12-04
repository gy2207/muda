import SwiftUI

/// A round colour swatch for the colour rows in settings. A dashed ring marks
/// a swatch that means "follow something else" rather than a colour of its own.
struct ColorSwatchButton: View {
    let color: Color
    let isSelected: Bool
    var isDashed = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(color)
                .frame(width: 18, height: 18)
                .overlay {
                    Circle().strokeBorder(
                        isSelected ? Theme.accent : .primary.opacity(0.15),
                        style: StrokeStyle(lineWidth: isSelected ? 2 : 1, dash: isDashed ? [3, 2] : [])
                    )
                }
        }
        .buttonStyle(.plain)
    }
}

/// One colour setting: swatches plus a free picker. The dashed swatch clears
/// the choice so the colour follows the system again.
struct ColorSwatchRow: View {
    let title: String
    @Binding var hex: String
    let presets: [ColorPreset]

    var body: some View {
        HStack(spacing: Theme.Spacing.small) {
            Text(title)
            Spacer(minLength: Theme.Spacing.small)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Spacing.small) {
                    ColorSwatchButton(
                        color: ThemePalette.systemAccent, isSelected: hex.isEmpty, isDashed: true
                    ) { hex = "" }
                        .accessibilityLabel("跟随系统")
                    ForEach(presets) { preset in
                        ColorSwatchButton(
                            color: SRGB(hex: preset.hex)?.color ?? .clear, isSelected: hex == preset.hex
                        ) { hex = preset.hex }
                            .accessibilityLabel(preset.name)
                    }
                    ColorPicker("", selection: colorBinding, supportsOpacity: false)
                        .labelsHidden()
                }
            }
        }
    }

    private var colorBinding: Binding<Color> {
        Binding(
            get: { SRGB(hex: hex)?.color ?? ThemePalette.systemAccent },
            set: { if let value = SRGB($0)?.hex { hex = value } }
        )
    }
}
