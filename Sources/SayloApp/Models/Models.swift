import Foundation
import CoreGraphics

// MARK: - History Entry

public struct DictationEntry: Codable, Sendable, Identifiable, Hashable {
    public let id: UUID
    public let date: Date
    public let text: String
    public let rawText: String
    public let language: String
    public let durationSec: Double
    public let appBundleID: String?
    public let correctionsApplied: [CorrectionRecord]

    public init(
        id: UUID = UUID(),
        date: Date = Date(),
        text: String,
        rawText: String,
        language: String,
        durationSec: Double,
        appBundleID: String? = nil,
        correctionsApplied: [CorrectionRecord] = []
    ) {
        self.id = id
        self.date = date
        self.text = text
        self.rawText = rawText
        self.language = language
        self.durationSec = durationSec
        self.appBundleID = appBundleID
        self.correctionsApplied = correctionsApplied
    }

    public static func == (lhs: DictationEntry, rhs: DictationEntry) -> Bool {
        lhs.id == rhs.id
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

public struct CorrectionRecord: Codable, Sendable, Equatable {
    public let original: String
    public let corrected: String
    public let type: CorrectionType
    public let timestamp: Date

    public init(original: String, corrected: String, type: CorrectionType, timestamp: Date = Date()) {
        self.original = original
        self.corrected = corrected
        self.type = type
        self.timestamp = timestamp
    }
}

public enum CorrectionType: String, Codable, Sendable {
    case keywordBias = "keyword_bias"
    case postCorrection = "post_correction"
}

// MARK: - Dictionary Entry

public struct DictionaryEntry: Codable, Sendable, Identifiable, Hashable {
    public let id: UUID
    public var phrase: String
    public var replacement: String?
    public var type: DictionaryEntryType
    public let createdAt: Date
    public var updatedAt: Date
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        phrase: String,
        replacement: String? = nil,
        type: DictionaryEntryType,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.phrase = phrase
        self.replacement = replacement
        self.type = type
        self.createdAt = Date()
        self.updatedAt = Date()
        self.isEnabled = isEnabled
    }

    public static func == (lhs: DictionaryEntry, rhs: DictionaryEntry) -> Bool {
        lhs.id == rhs.id
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

public enum DictionaryEntryType: String, Codable, Sendable, CaseIterable, Identifiable {
    case word = "word"
    case correction = "correction"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .word: return "Word/Phrase"
        case .correction: return "Correction"
        }
    }
}

// MARK: - Preferences are `@AppStorage`-backed in PreferencesStore

public enum HotkeyConfig: String, Codable, Sendable, CaseIterable, Identifiable {
    // Single modifier keys (left/right differentiated where macOS provides distinct keycodes)
    case fn = "fn"
    case rightOption = "right_option"
    case leftOption = "left_option"
    case rightCommand = "right_command"
    case leftCommand = "left_command"
    case rightControl = "right_control"
    case leftControl = "left_control"
    case rightShift = "right_shift"
    case leftShift = "left_shift"

    // Two-modifier combinations
    case controlOption = "control_option"
    case controlShift = "control_shift"
    case controlCommand = "control_command"
    case optionCommand = "option_command"
    case optionShift = "option_shift"
    case commandShift = "command_shift"
    case fnControl = "fn_control"
    case fnOption = "fn_option"
    case fnCommand = "fn_command"
    case fnShift = "fn_shift"

    public var id: String { rawValue }

    public static let singleKeys: [HotkeyConfig] = [
        .fn,
        .rightOption, .leftOption,
        .rightCommand, .leftCommand,
        .rightControl, .leftControl,
        .rightShift, .leftShift,
    ]

    public static let combinations: [HotkeyConfig] = [
        .controlOption, .controlShift, .controlCommand,
        .optionCommand, .optionShift,
        .commandShift,
        .fnControl, .fnOption, .fnCommand, .fnShift,
    ]

    public var displayName: String {
        switch self {
        case .fn: return "Fn (Globe)"
        case .rightOption: return "Right Option (⌥)"
        case .leftOption: return "Left Option (⌥)"
        case .rightCommand: return "Right Command (⌘)"
        case .leftCommand: return "Left Command (⌘)"
        case .rightControl: return "Right Control (⌃)"
        case .leftControl: return "Left Control (⌃)"
        case .rightShift: return "Right Shift (⇧)"
        case .leftShift: return "Left Shift (⇧)"
        case .controlOption: return "Control + Option (⌃⌥)"
        case .controlShift: return "Control + Shift (⌃⇧)"
        case .controlCommand: return "Control + Command (⌃⌘)"
        case .optionCommand: return "Option + Command (⌥⌘)"
        case .optionShift: return "Option + Shift (⌥⇧)"
        case .commandShift: return "Command + Shift (⌘⇧)"
        case .fnControl: return "Fn + Control (fn⌃)"
        case .fnOption: return "Fn + Option (fn⌥)"
        case .fnCommand: return "Fn + Command (fn⌘)"
        case .fnShift: return "Fn + Shift (fn⇧)"
        }
    }

    /// Compact form for the floating pill and menu-bar rows.
    public var shortLabel: String {
        switch self {
        case .fn: return "fn"
        case .rightOption: return "R⌥"
        case .leftOption: return "L⌥"
        case .rightCommand: return "R⌘"
        case .leftCommand: return "L⌘"
        case .rightControl: return "R⌃"
        case .leftControl: return "L⌃"
        case .rightShift: return "R⇧"
        case .leftShift: return "L⇧"
        case .controlOption: return "⌃⌥"
        case .controlShift: return "⌃⇧"
        case .controlCommand: return "⌃⌘"
        case .optionCommand: return "⌥⌘"
        case .optionShift: return "⌥⇧"
        case .commandShift: return "⌘⇧"
        case .fnControl: return "fn⌃"
        case .fnOption: return "fn⌥"
        case .fnCommand: return "fn⌘"
        case .fnShift: return "fn⇧"
        }
    }

    /// Required `CGEventFlags` for combinations (and `fn`).
    public var requiredFlags: CGEventFlags {
        switch self {
        case .fn: return .maskSecondaryFn
        case .rightOption, .leftOption: return .maskAlternate
        case .rightCommand, .leftCommand: return .maskCommand
        case .rightControl, .leftControl: return .maskControl
        case .rightShift, .leftShift: return .maskShift
        case .controlOption: return [.maskControl, .maskAlternate]
        case .controlShift: return [.maskControl, .maskShift]
        case .controlCommand: return [.maskControl, .maskCommand]
        case .optionCommand: return [.maskAlternate, .maskCommand]
        case .optionShift: return [.maskAlternate, .maskShift]
        case .commandShift: return [.maskCommand, .maskShift]
        case .fnControl: return [.maskSecondaryFn, .maskControl]
        case .fnOption: return [.maskSecondaryFn, .maskAlternate]
        case .fnCommand: return [.maskSecondaryFn, .maskCommand]
        case .fnShift: return [.maskSecondaryFn, .maskShift]
        }
    }

    /// Virtual keycode when the hotkey targets a specific left/right modifier key.
    public var requiredKeyCode: Int64? {
        switch self {
        case .rightCommand: return 0x36
        case .leftCommand: return 0x37
        case .leftShift: return 0x38
        case .leftOption: return 0x3A
        case .leftControl: return 0x3B
        case .rightShift: return 0x3C
        case .rightOption: return 0x3D
        case .rightControl: return 0x3E
        default: return nil
        }
    }
}

public enum PillPosition: String, Codable, Sendable, CaseIterable, Identifiable {
    case bottomCenter = "bottom_center"
    case topCenter = "top_center"
    case cursor = "cursor"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .bottomCenter: return "Bottom Center"
        case .topCenter: return "Top Center"
        case .cursor: return "Near Cursor"
        }
    }
}

public enum SupportedLanguage: String, Codable, Sendable, CaseIterable, Identifiable {
    case auto = "auto"
    case english = "en"
    case german = "de"
    case french = "fr"
    case spanish = "es"
    case italian = "it"
    case dutch = "nl"
    case polish = "pl"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: return "Auto-detect"
        case .english: return "English"
        case .german: return "German"
        case .french: return "French"
        case .spanish: return "Spanish"
        case .italian: return "Italian"
        case .dutch: return "Dutch"
        case .polish: return "Polish"
        }
    }
}
