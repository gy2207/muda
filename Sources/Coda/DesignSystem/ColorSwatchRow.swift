import SwiftUI

/// A round colour swatch for the colour rows in settings.
struct ColorSwatchButton: View {
    let color: Color
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(color)
                .frame(width: 18, height: 18)
                .overlay {
                    Circle().strokeBorder(
                        isSelected ? Theme.accent : .primary.opacity(0.15),
                        lineWidth: isSelected ? 2 : 1
                    )
                }
        }
        .buttonStyle(.plain)
    }
}

/// One colour setting: the four classic swatches, the colours saved from the
/// picker, and the picker itself. Saved colours belong to this row alone.
struct ColorSwatchRow: View {
    let title: String
    @Binding var hex: String
    let presets: [ColorPreset]
    let slot: SettingsManager.CustomColorSlot
    /// What the setting resolves to while nothing is chosen, so the picker's
    /// well never disagrees with the colour the app renders.
    var fallbackColor = Color.primary.opacity(0.12)
    @ObservedObject private var settings = SettingsManager.shared

    private var savedColors: [String] { settings.customColors[slot.rawValue] ?? [] }

    var body: some View {
        HStack(spacing: Theme.Spacing.small) {
            Text(title)
            Spacer(minLength: Theme.Spacing.small)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Spacing.small) {
                    ForEach(presets) { preset in
                        ColorSwatchButton(
                            color: SRGB(hex: preset.hex)?.color ?? .clear, isSelected: hex == preset.hex
                        ) { hex = preset.hex }
                            .accessibilityLabel(preset.name)
                    }
                    ForEach(savedColors, id: \.self) { saved in
                        ColorSwatchButton(
                            color: SRGB(hex: saved)?.color ?? .clear, isSelected: hex == saved
                        ) { hex = saved }
                            .accessibilityLabel(String(localized: "我的主题色") + " " + saved)
                            .contextMenu {
                                Button(String(localized: "删除"), role: .destructive) {
                                    settings.customColors[slot.rawValue]?.removeAll { $0 == saved }
                                }
                            }
                    }
                    ColorPicker("", selection: colorBinding, supportsOpacity: false)
                        .labelsHidden()
                    Button {
                        settings.customColors[slot.rawValue, default: []].append(hex)
                    } label: {
                        Image(systemName: "plus.circle")
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSave)
                    .accessibilityLabel(String(localized: "保存到我的主题色"))
                }
            }
        }
    }

    /// A colour worth saving is one the row does not already offer.
    private var canSave: Bool {
        !hex.isEmpty
            && !savedColors.contains(hex)
            && !presets.contains { $0.hex == hex }
    }

    private var colorBinding: Binding<Color> {
        Binding(
            get: { SRGB(hex: hex)?.color ?? fallbackColor },
            set: { if let value = SRGB($0)?.hex { hex = value } }
        )
    }
}
