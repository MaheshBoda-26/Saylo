import AppKit
import Combine
import SwiftUI

/// Native AppKit menu bar status item + lazy popover hosting `MenuBarView`.
///
/// Replaces SwiftUI's `MenuBarExtra(isInserted:)` which triggers an infinite
/// `AppGraph.sceneList` ↔ `AppKitWindowController.updateRootHost` recursion
/// (100% CPU hang and stack overflow SIGSEGV) on macOS 27.3.1.
@MainActor
final class MenuBarController: NSObject {
    private let dictationController: DictationController
    private let preferencesStore: PreferencesStore
    private let historyStore: HistoryStore
    private let dictionaryStore: DictionaryStore
    private let permissionsManager: PermissionsManager

    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var cancellables = Set<AnyCancellable>()
    private var activated = false
    private var lastState: DictationController.DictationState?

    private static let accentColor = NSColor(srgbRed: 0x3E / 255.0, green: 0x7C / 255.0, blue: 0x6C / 255.0, alpha: 1.0)
    private static let dangerColor = NSColor(srgbRed: 0xB5 / 255.0, green: 0x48 / 255.0, blue: 0x3B / 255.0, alpha: 1.0)

    init(
        dictationController: DictationController,
        preferencesStore: PreferencesStore,
        historyStore: HistoryStore,
        dictionaryStore: DictionaryStore,
        permissionsManager: PermissionsManager
    ) {
        self.dictationController = dictationController
        self.preferencesStore = preferencesStore
        self.historyStore = historyStore
        self.dictionaryStore = dictionaryStore
        self.permissionsManager = permissionsManager
        super.init()

        dictationController.$state
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                self?.updateIcon(for: state)
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: .preferencesChanged)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.activated else { return }
                self.updateVisibility()
            }
            .store(in: &cancellables)
    }

    /// Idempotent. Call after the app finishes launching so `NSStatusBar.system`
    /// is always initialized.
    func activate() {
        guard !activated else { return }
        activated = true
        updateVisibility()
        updateIcon(for: dictationController.state)
    }

    private func updateVisibility() {
        if preferencesStore.showMenuBarIcon {
            guard statusItem == nil else { return }
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            if let button = item.button {
                button.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "Saylo")
                button.image?.isTemplate = true
                button.target = self
                button.action = #selector(togglePopover(_:))
                button.toolTip = "Saylo"
            }
            statusItem = item
            lastState = nil
            updateIcon(for: dictationController.state)
        } else if let item = statusItem {
            popover?.performClose(nil)
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    private func updateIcon(for state: DictationController.DictationState) {
        guard lastState != state else { return }
        lastState = state
        guard let button = statusItem?.button else { return }

        switch state {
        case .recording:
            button.image?.isTemplate = false
            button.contentTintColor = Self.dangerColor
        case .transcribing, .inserting:
            button.image?.isTemplate = false
            button.contentTintColor = Self.accentColor
        case .idle, .error:
            button.image?.isTemplate = true
            button.contentTintColor = nil
        }
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem?.button else { return }
        let popover = ensurePopover()
        if popover.isShown {
            popover.performClose(sender)
        } else {
            // Refresh cached default mic name on open so device switches show up.
            AppInfo.refreshDefaultInputName()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func ensurePopover() -> NSPopover {
        if let popover { return popover }
        let pop = NSPopover()
        pop.behavior = .transient
        pop.animates = true
        let rootView = MenuBarView()
            .environmentObject(dictationController)
            .environmentObject(preferencesStore)
            .environmentObject(historyStore)
            .environmentObject(dictionaryStore)
            .environmentObject(permissionsManager)
        pop.contentViewController = NSHostingController(rootView: rootView)
        popover = pop
        return pop
    }
}
