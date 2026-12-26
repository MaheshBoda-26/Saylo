import SayloCore
import SwiftUI
import DesignSystem

/// Settings dialog — matches Paper artboard 06:
/// 840×580 modal, 230pt sidebar, serif content title,
/// grouped cards with hairline dividers and Paper toggles.
public struct SettingsWindow: View {
    @EnvironmentObject private var preferencesStore: PreferencesStore
    @EnvironmentObject private var historyStore: HistoryStore
    @EnvironmentObject private var dictionaryStore: DictionaryStore
    @EnvironmentObject private var permissionsManager: PermissionsManager

    @State private var selectedTab: PaperSettingsTab = .system
    @State private var tabHistory: [PaperSettingsTab] = [.system]

    private var canGoBack: Bool { tabHistory.count > 1 }

    private func goBack() {
        guard canGoBack else { return }
        tabHistory.removeLast()
        if let previous = tabHistory.last {
            selectedTab = previous
        }
    }

    public init() {}

    public var body: some View {
        HStack(spacing: 0) {
            // Sidebar
            VStack {
                VStack(alignment: .leading, spacing: 4) {
                    Button(action: goBack) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: DesignSystem.Typography.sm, weight: .semibold))
                            .foregroundStyle(canGoBack ? DesignSystem.Color.ink : DesignSystem.Color.muted)
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!canGoBack)
                    .help("Back")
                    .padding(.horizontal, 2)
                    .padding(.bottom, DesignSystem.Spacing.s1)

                    Text("SETTINGS")
                        .sayloLabel()
                        .padding(.horizontal, DesignSystem.Spacing.s2)
                        .padding(.bottom, DesignSystem.Spacing.s2)
                    ForEach(PaperSettingsTab.allCases) { tab in
                        SayloNavRow(title: tab.title, emoji: tab.emoji, isActive: selectedTab == tab) {
                            selectedTab = tab
                            if tabHistory.last != tab {
                                tabHistory.append(tab)
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: DesignSystem.Spacing.s1) {
                    Text("Saylo v\(AppInfo.version)")
                        .font(DesignSystem.Typography.mono(DesignSystem.Typography.micro))
                        .foregroundStyle(DesignSystem.Color.muted)
                    if let modelSize = AppInfo.modelSize {
                        Text("NVIDIA Parakeet · \(modelSize)")
                            .font(DesignSystem.Typography.mono(DesignSystem.Typography.micro))
                            .foregroundStyle(DesignSystem.Color.accent)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, DesignSystem.Spacing.s6)
            .padding(.horizontal, DesignSystem.Spacing.s4)
            .frame(width: 230)
            .background(DesignSystem.Color.chrome)
            .overlay(alignment: .trailing) {
                Divider().overlay(DesignSystem.Color.line)
            }

            // Content
            ScrollView {
                VStack(alignment: .leading, spacing: DesignSystem.Spacing.s6) {
                    Text(selectedTab.title)
                        .font(DesignSystem.Typography.serif(DesignSystem.Typography.serifAccent))
                        .foregroundStyle(DesignSystem.Color.ink)
                    switch selectedTab {
                    case .general:
                        GeneralPane()
                    case .system:
                        SystemPane()
                    case .microphone:
                        MicrophonePane()
                    case .engine:
                        EnginePane()
                    case .permissions:
                        PermissionsPane()
                    }
                }
                .padding(.vertical, DesignSystem.Spacing.s8)
                .padding(.horizontal, DesignSystem.Spacing.s8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(DesignSystem.Color.surface)
        }
        .frame(width: 840, height: 580)
        // Paper design is light-mode only: pin it so native controls
        // (segmented + popup pickers) draw dark text in Dark Mode.
        .preferredColorScheme(.light)
        .tint(DesignSystem.Color.accent)
        .clipShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.lg))
        .overlay(
            RoundedRectangle(cornerRadius: DesignSystem.Radius.lg)
                .stroke(DesignSystem.Color.line, lineWidth: 1)
        )
        .shadow(
            color: DesignSystem.Shadow.windowColor,
            radius: DesignSystem.Shadow.windowRadius,
            x: 0,
            y: DesignSystem.Shadow.windowY
        )
    }
}

private enum PaperSettingsTab: String, CaseIterable, Identifiable {
    case general, system, microphone, engine, permissions
    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General"
        case .system: return "System"
        case .microphone: return "Microphone"
        case .engine: return "Parakeet Engine"
        case .permissions: return "Permissions"
        }
    }

    var emoji: String {
        switch self {
        case .general: return "⚙"
        case .system: return "💻"
        case .microphone: return "🎙"
        case .engine: return "⚡"
        case .permissions: return "🔒"
        }
    }
}

// MARK: - Panes

private struct PaneTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(DesignSystem.Typography.sans(
                DesignSystem.Typography.base,
                weight: DesignSystem.Typography.weightSemibold
            ))
            .foregroundStyle(DesignSystem.Color.ink)
    }
}

private struct PaperRow<Content: View>: View {
    let label: String
    var showDivider = true
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(label)
                    .font(DesignSystem.Typography.sans(DesignSystem.Typography.base))
                    .foregroundStyle(DesignSystem.Color.ink)
                Spacer(minLength: 0)
                content
            }
            .padding(.vertical, DesignSystem.Spacing.s3)
            if showDivider {
                Divider().overlay(DesignSystem.Color.line)
            }
        }
    }
}

private struct GeneralPane: View {
    @EnvironmentObject private var preferencesStore: PreferencesStore

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.s2 + 2) {
            PaneTitle("Dictation")
            SayloGroupCard {
                PaperRow(label: "Push-to-Talk Key") {
                    Picker("", selection: $preferencesStore.hotkey) {
                        Section("Single Keys") {
                            ForEach(HotkeyConfig.singleKeys) { config in
                                Text(config.displayName).tag(config)
                            }
                        }
                        Section("Combinations") {
                            ForEach(HotkeyConfig.combinations) { config in
                                Text(config.displayName).tag(config)
                            }
                        }
                    }
                    .pickerStyle(.menu)
                    .foregroundStyle(DesignSystem.Color.ink)
                    .frame(width: 220)
                }
                PaperRow(label: "Hands-Free Mode") {
                    Toggle("", isOn: $preferencesStore.handsFreeEnabled)
                        .toggleStyle(SayloToggleStyle())
                        .labelsHidden()
                }
                PaperRow(label: "Floating Pill Position") {
                    Picker("", selection: $preferencesStore.pillPosition) {
                        ForEach(PillPosition.allCases) { pos in
                            Text(pos.displayName).tag(pos)
                        }
                    }
                    .pickerStyle(.menu)
                    .foregroundStyle(DesignSystem.Color.ink)
                    .frame(width: 180)
                }
                PaperRow(label: "Cleanup Level", showDivider: false) {
                    Picker("", selection: $preferencesStore.selectedCleanupLevel) {
                        ForEach(CleanupLevel.allCases) { level in
                            Text(level.displayName).tag(level)
                        }
                    }
                    .pickerStyle(.menu)
                    .foregroundStyle(DesignSystem.Color.ink)
                    .frame(width: 200)
                }
            }
        }
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.s2 + 2) {
            PaneTitle("Language")
            SayloGroupCard {
                PaperRow(label: "Dictation Language", showDivider: false) {
                    Picker("", selection: $preferencesStore.selectedLanguage) {
                        ForEach(SupportedLanguage.allCases) { lang in
                            Text(lang.displayName).tag(lang)
                        }
                    }
                    .pickerStyle(.menu)
                    .foregroundStyle(DesignSystem.Color.ink)
                    .frame(width: 180)
                }
            }
        }
    }
}

private struct SystemPane: View {
    @EnvironmentObject private var preferencesStore: PreferencesStore

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.s2 + 2) {
            PaneTitle("App settings")
            SayloGroupCard {
                PaperRow(label: "Launch app at login") {
                    Toggle("", isOn: $preferencesStore.launchAtLogin)
                        .toggleStyle(SayloToggleStyle())
                        .labelsHidden()
                }
                PaperRow(label: "Show Saylo Floating Pill at all times") {
                    Toggle("", isOn: $preferencesStore.showFloatingPillAlways)
                        .toggleStyle(SayloToggleStyle())
                        .labelsHidden()
                }
                PaperRow(label: "Show menu bar icon") {
                    Toggle("", isOn: $preferencesStore.showMenuBarIcon)
                        .toggleStyle(SayloToggleStyle())
                        .labelsHidden()
                }
                PaperRow(label: "Show app in dock", showDivider: false) {
                    Toggle("", isOn: $preferencesStore.showInDock)
                        .toggleStyle(SayloToggleStyle())
                        .labelsHidden()
                }
            }
        }
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.s2 + 2) {
            PaneTitle("Sound & Feedback")
            SayloGroupCard {
                PaperRow(label: "Dictation and notification sounds") {
                    Toggle("", isOn: $preferencesStore.playSounds)
                        .toggleStyle(SayloToggleStyle())
                        .labelsHidden()
                }
                PaperRow(label: "Save dictation history", showDivider: false) {
                    Toggle("", isOn: $preferencesStore.storeHistory)
                        .toggleStyle(SayloToggleStyle())
                        .labelsHidden()
                }
            }
        }
    }
}

private struct MicrophonePane: View {
    @EnvironmentObject private var permissionsManager: PermissionsManager

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.s2 + 2) {
            PaneTitle("Input")
            SayloGroupCard {
                PaperRow(label: "Microphone", showDivider: false) {
                    Text(AppInfo.defaultInputName)
                        .font(DesignSystem.Typography.sans(DesignSystem.Typography.base))
                        .foregroundStyle(DesignSystem.Color.ink)
                }
            }
        }
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.s2 + 2) {
            PaneTitle("Access")
            PermissionCard(
                title: "Microphone",
                subtitle: "Required for audio capture",
                isGranted: permissionsManager.hasMicrophonePermission,
                grant: { await permissionsManager.requestMicrophonePermission() },
                openSettings: { permissionsManager.openMicrophoneSettings() }
            )
        }
    }
}

private struct EnginePane: View {
    @EnvironmentObject private var dictionaryStore: DictionaryStore

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.s2 + 2) {
            PaneTitle("On-Device Engine")
            SayloGroupCard {
                PaperRow(label: "Model") {
                    Text(AppInfo.modelSize.map { "Parakeet TDT 0.6B v3 · \($0)" }
                        ?? "Parakeet TDT 0.6B v3 · not downloaded")
                        .font(DesignSystem.Typography.mono(DesignSystem.Typography.sm))
                        .foregroundStyle(AppInfo.modelSize == nil ? DesignSystem.Color.muted : DesignSystem.Color.ink)
                }
                PaperRow(label: "Languages", showDivider: false) {
                    Text("25 European languages · auto-detect")
                        .font(DesignSystem.Typography.mono(DesignSystem.Typography.sm))
                        .foregroundStyle(DesignSystem.Color.muted)
                }
            }
        }
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.s2 + 2) {
            PaneTitle("Vocabulary Biasing")
            SayloGroupCard {
                PaperRow(label: "Dictionary Entries", showDivider: false) {
                    Text("\(dictionaryStore.entries.filter(\.isEnabled).count) active")
                        .font(DesignSystem.Typography.mono(DesignSystem.Typography.sm))
                        .foregroundStyle(DesignSystem.Color.muted)
                }
            }
        }
    }
}

private struct PermissionsPane: View {
    @EnvironmentObject private var permissionsManager: PermissionsManager

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSystem.Spacing.s2 + 2) {
            PaneTitle("System Access")
            PermissionCard(
                title: "Microphone",
                subtitle: "Required for audio capture",
                isGranted: permissionsManager.hasMicrophonePermission,
                grant: { await permissionsManager.requestMicrophonePermission() },
                openSettings: { permissionsManager.openMicrophoneSettings() }
            )
            PermissionCard(
                title: "Accessibility",
                subtitle: "Required for global hotkey and text insertion",
                isGranted: permissionsManager.hasAccessibilityPermission,
                grant: { permissionsManager.requestAccessibilityPermission() },
                openSettings: { permissionsManager.openAccessibilitySettings() }
            )
        }
    }
}

// MARK: - Notification Names (posted by settings/vocabulary panes)

extension Notification.Name {
    static let openDictionary = Notification.Name("com.saylo.openDictionary")
    static let clearHistory = Notification.Name("com.saylo.clearHistory")
}

private struct PermissionCard: View {
    let title: String
    let subtitle: String
    let isGranted: Bool
    let grant: () async -> Void
    let openSettings: () -> Void

    var body: some View {
        HStack(spacing: DesignSystem.Spacing.s4) {
            Image(systemName: isGranted ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.system(size: DesignSystem.Typography.xl))
                .foregroundStyle(isGranted ? DesignSystem.Color.accent : DesignSystem.Color.danger)
            VStack(alignment: .leading, spacing: DesignSystem.Spacing.s1) {
                Text(title)
                    .font(DesignSystem.Typography.sans(
                        DesignSystem.Typography.base,
                        weight: DesignSystem.Typography.weightMedium
                    ))
                    .foregroundStyle(DesignSystem.Color.ink)
                Text(subtitle)
                    .font(DesignSystem.Typography.sans(DesignSystem.Typography.sm))
                    .foregroundStyle(DesignSystem.Color.muted)
            }
            Spacer(minLength: 0)
            if !isGranted {
                Button("Grant access") {
                    Task { await grant() }
                }
                .sayloButtonStyle(.accent)
            }
            Button("Open System Settings →") {
                openSettings()
            }
            .font(DesignSystem.Typography.sans(
                DesignSystem.Typography.xs,
                weight: DesignSystem.Typography.weightMedium
            ))
            .foregroundStyle(DesignSystem.Color.accent)
            .buttonStyle(.plain)
        }
        .padding(DesignSystem.Spacing.s4)
        .sayloCard()
    }
}
