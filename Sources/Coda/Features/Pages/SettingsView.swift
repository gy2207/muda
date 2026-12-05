import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: SettingsManager
    @EnvironmentObject private var account: AccountStore
    @Environment(\.closeSettings) private var closeSettings
    @StateObject private var accountsPresentation = MusicAccountsPresentation()
    @Environment(\.openDestination) private var openDestination
    @StateObject private var storageModel = StorageSpaceModel()
    @State private var pendingStorageDeletion: StorageItem?
    @State private var automaticCacheLimitMB: Int?
    @State private var showsDisclaimer = false
    @StateObject private var customSourcesPresentation = CustomSourcesPresentation()
    @StateObject private var fileImporter = FilePicker()
    #if os(iOS)
    /// Edit mode for the whole Form; only the custom-source section turns it on, to reorder.
    @State private var editMode: EditMode = .inactive
    #endif

    /// iPhone presents settings in a sheet with its own stack; Mac and iPad
    /// show them in the main content column and push shared destinations.
    private enum SettingsPage: Hashable {
        case licenses
    }

    private var usesMainColumn: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad
        #else
        true
        #endif
    }

    var body: some View {
        settingsForm
            .accessibilityIdentifier("settingsForm")
            #if os(macOS)
            .safeAreaInset(edge: .top, alignment: .leading, spacing: 12) {
                if let closeSettings {
                    DesktopFloatingBackButton(action: closeSettings)
                        .padding(.leading, 20)
                }
            }
            #endif
    }

    private var settingsForm: some View {
        Form {
            Group {
                MusicAccountsSection(presentation: accountsPresentation)

                Section("主题") {
                    ColorSwatchRow(title: "主题色", hex: $settings.themeColorHex, presets: ColorPreset.theme,
                                   slot: .theme)
                    Toggle("强调色自适应", isOn: $settings.accentFollowsTheme)
                    ColorSwatchRow(title: "强调色", hex: $settings.accentColorHex, presets: ColorPreset.theme,
                                   slot: .accent, fallbackColor: ThemePalette.systemAccent)
                        .disabled(settings.accentFollowsTheme)
                    Picker("窗口材质", selection: $settings.glassStyle) {
                        ForEach(CodaGlassStyle.allCases) { style in
                            Text(style.displayName).tag(style.rawValue)
                        }
                    }
                    #if os(macOS)
                    HStack {
                        Text("窗口不透明度")
                        Slider(value: $settings.windowOpacity,
                               in: SettingsManager.windowOpacityRange, step: 0.05)
                        Text("\(Int(settings.windowOpacity * 100))%")
                            .font(Theme.Typography.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .frame(width: 40, alignment: .trailing)
                    }
                    #endif
                    Text("主题色决定整个界面的底色——页面、侧栏、卡片、播放条与浮层；文字会自动改用深色或浅色以保证可读，不选则跟随系统。")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                    Text("强调色只用于强调性文字、按钮与图标：选中项、链接、当前页签与角标；正文与次要文字保持中性色。")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                    Text("强调色自适应会按主题色生成同色相、对比足够的强调色；关闭后可单独指定强调色。")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                    Text("用调色盘选好颜色后，点右侧的「+」可存入我的主题色，右键已保存的色块即可删除；每一项颜色各自保存，互不影响。")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                    Text("窗口不透明度决定界面自身底色的不透明度：越低越接近整窗一块玻璃，桌面会透过玻璃透出来；文字与控件始终保持清晰。系统开启「减少透明度」时窗口保持不透明。")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                }

                #if os(macOS)

                AutoMixSettingsSection()
                #endif

                CustomSourcesSection(presentation: customSourcesPresentation)

                #if os(iOS)
                Section("杂项") {
                    Toggle(isOn: $settings.keepNowPlayingAwake) {
                        VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                            Text("播放页常亮")
                            Text("停留在播放页时屏幕不会自动锁定")
                                .font(Theme.Typography.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityLabel("播放页常亮")
                    .accessibilityHint("停留在播放页时屏幕不会自动锁定")
                    Toggle(isOn: $settings.mixWithOtherApps) {
                        VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                            Text("允许与其他应用同时播放")
                            Text("锁屏、控制中心与车载将不显示播放的歌曲")
                                .font(Theme.Typography.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityLabel("允许与其他应用同时播放")
                    .accessibilityHint("锁屏、控制中心与车载将不显示播放的歌曲")
                }
                #endif

                #if os(macOS)
                Section("外观") {
                    Toggle("菜单栏图标", isOn: $settings.showMenuBarItem)
                    if settings.showMenuBarItem {
                        Toggle("仅显示图标", isOn: $settings.menuBarItemShowsOnlyIcon)
                        Toggle("显示歌词", isOn: $settings.menuBarItemShowsLyrics)
                            .disabled(settings.menuBarItemShowsOnlyIcon)
                        Toggle("卡拉OK 着色", isOn: $settings.menuBarItemShowsKaraoke)
                            .disabled(settings.menuBarItemShowsOnlyIcon || !settings.menuBarItemShowsLyrics)
                        HStack {
                            Text("菜单栏宽度")
                            Slider(value: $settings.menuBarItemWidth,
                                   in: SettingsManager.menuBarItemWidthRange, step: 10)
                            Text("\(Int(settings.menuBarItemWidth)) pt")
                                .font(Theme.Typography.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                                .frame(width: 56, alignment: .trailing)
                        }
                        Text("在菜单栏显示图标，图标在右侧；关闭「仅显示图标」后，图标左侧显示当前歌词或歌曲名。宽度是歌词的上限：显示歌词时固定为该宽度，歌词长短变化时菜单栏不再伸缩，放不下的内容会滚动显示；只显示歌名或图标时按内容自适应，不超过该宽度。卡拉OK 着色按演唱进度给歌词逐字上色。")
                            .font(Theme.Typography.caption)
                            .foregroundStyle(.secondary)
                    }
                    Toggle("桌面歌词", isOn: $settings.showDesktopLyrics)
                    if settings.showDesktopLyrics {
                        Toggle("桌面歌词水平居中", isOn: $settings.desktopLyricsCentered)
                        DesktopLyricsAppearanceRows()
                    }
                    Text("在屏幕上悬浮显示当前歌词，可拖动调整位置")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                }
                #endif

                // On iPhone the sheet's openDestination closes settings first.
                StorageSpaceSections(model: storageModel, pendingDeletion: $pendingStorageDeletion,
                                     automaticLimitMB: automaticCacheLimitMB) {
                    openDestination(.downloaded)
                }

                #if os(macOS)
                Section("通用") {
                    NavigationLink(value: Destination.shortcuts) {
                        Label("快捷键", systemImage: "keyboard")
                    }
                    .pageFormNavigationRow()
                }
                #endif

                if account.provider == .netease { SyncSettingsSection() }

                if usesMainColumn {
                    AboutSections(licensesRoute: Destination.openSourceLicenses, showsDisclaimer: $showsDisclaimer)
                } else {
                    AboutSections(licensesRoute: SettingsPage.licenses, showsDisclaimer: $showsDisclaimer)
                }
            }
            .pageFormRows()
        }
        .pageFormStyle()
        .nativeTabBarScrolling()
        // Host presentations on the Form, never on a Section: iOS dismisses them when the List re-renders.
        .modifier(MusicAccountsPresenter(presentation: accountsPresentation))
        .modifier(CustomSourcesPresenter(presentation: customSourcesPresentation))
        .filePickerHost(fileImporter)
        #if os(iOS)
        // Only while reordering custom sources: native grips, as in the play queue.
        .environment(\.editMode, $editMode)
        #endif
        .storageSpaceHost(model: storageModel, pendingDeletion: $pendingStorageDeletion,
                          automaticLimitMB: $automaticCacheLimitMB)
        .sheet(isPresented: $showsDisclaimer) { DisclaimerView() }
        .navigationDestination(for: SettingsPage.self) { page in
            switch page {
            case .licenses:
                OpenSourceLicensesView()
            }
        }
    }

}
