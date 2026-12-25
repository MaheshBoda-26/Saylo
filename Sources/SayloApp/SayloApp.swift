import SwiftUI
import SayloCore
import DesignSystem

@main
struct SayloApp: App {
    // Core services — plain `let` references so state updates inside these
    // ObservableObjects never re-evaluate `SayloApp.body` (which triggered
    // recursive scene updates on macOS 27.3.1). Child views observe them via
    // `.environmentObject(...)`.
    private let dictionaryStore: DictionaryStore
    private let historyStore: HistoryStore
    private let preferencesStore: PreferencesStore
    private let permissionsManager: PermissionsManager
    private let dictationController: DictationController

    /// Closes the hotkey → dictation → floating-pill loop.
    private let hotkeyCoordinator: DictationHotkeyCoordinator

    /// Native AppKit menu bar status item + lazy popover (replaces SwiftUI
    /// `MenuBarExtra` to avoid the macOS 27.3.1 `AppGraph` recursion bug).
    private let menuBarController: MenuBarController

    init() {
        // Inter / Instrument Serif / Geist Mono must be registered before any
        // view resolves DesignSystem.Typography.*, otherwise every custom font
        // silently falls back to the system face.
        DesignSystem.registerBundledFonts()

        // Initialize stores (single shared instances)
        let jStore = JSONStore()
        let dictStore = DictionaryStore(jsonStore: jStore)
        let histStore = HistoryStore(jsonStore: jStore)
        let pStore = PreferencesStore()
        let perms = PermissionsManager()
        let monitor = HotkeyMonitor()

        // Initialize dictation controller. The Parakeet model loads
        // asynchronously after launch: cached weights are read from disk, and
        // the first run downloads them into FluidAudio's Application Support
        // cache.
        let dController = DictationController(
            audioRecorder: AudioRecorder(),
            textInserter: TextInserter(),
            dictionaryStore: dictStore,
            historyStore: histStore,
            preferencesStore: pStore
        )

        self.dictionaryStore = dictStore
        self.historyStore = histStore
        self.preferencesStore = pStore
        self.permissionsManager = perms
        self.dictationController = dController

        self.hotkeyCoordinator = DictationHotkeyCoordinator(
            dictationController: dController,
            preferencesStore: pStore,
            permissionsManager: perms,
            hotkeyMonitor: monitor
        )

        self.menuBarController = MenuBarController(
            dictationController: dController,
            preferencesStore: pStore,
            historyStore: histStore,
            dictionaryStore: dictStore,
            permissionsManager: perms
        )

        Task { @MainActor in
            await dController.prepareSpeechEngine()
        }
    }

    var body: some Scene {
        // Main window
        WindowGroup {
            MainWindow()
                .environmentObject(dictationController)
                .environmentObject(historyStore)
                .environmentObject(dictionaryStore)
                .environmentObject(preferencesStore)
                .environmentObject(permissionsManager)
                .task {
                    hotkeyCoordinator.activate()
                    menuBarController.activate()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1280, height: 840)
        .commands {
            AppCommands(dictationController: dictationController)
        }

        // Dictionary window
        WindowGroup("Dictionary", id: "dictionary") {
            DictionaryWindow()
                .environmentObject(dictionaryStore)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 600, height: 500)
    }
}

// MARK: - App Commands

struct AppCommands: Commands {
    // NOTE: Commands do NOT inherit .environmentObject() modifiers applied to a
    // Scene's content, so this is injected explicitly by SayloApp.body.
    let dictationController: DictationController

    var body: some Commands {
        CommandGroup(replacing: .newItem) {}

        CommandGroup(after: .newItem) {
            Button("New Dictation") {
                dictationController.startRecording()
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])
            .disabled(dictationController.state.isActive)
        }

        CommandGroup(after: .sidebar) {
            Button("Open Dictionary") {
                NotificationCenter.default.post(name: .openDictionary, object: nil)
            }
            .keyboardShortcut("d", modifiers: [.command])

            Divider()

            Button("Clear History") {
                NotificationCenter.default.post(name: .clearHistory, object: nil)
            }
            .keyboardShortcut(.delete, modifiers: [.command, .shift])
        }

        CommandMenu("Dictation") {
            Button("Start/Stop") {
                switch dictationController.state {
                case .idle, .error:
                    dictationController.startRecording()
                case .recording:
                    dictationController.stopRecording()
                default:
                    break
                }
            }
            .keyboardShortcut(" ", modifiers: [.command])

            Button("Cancel") {
                dictationController.cancelRecording()
            }
            .keyboardShortcut(.escape)
            .disabled(dictationController.state != .recording)
        }
    }
}
