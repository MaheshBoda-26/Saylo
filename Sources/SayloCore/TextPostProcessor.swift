import Foundation

/// How aggressively `TextPostProcessor` cleans up spoken dictation before pasting.
public enum CleanupLevel: String, Codable, Sendable, CaseIterable, Identifiable {
    /// Only exact/phonetic dictionary replacements and basic trimming.
    case raw
    /// Removes filled pauses, immediate stutters, and fixes casing/punctuation/acronyms.
    case light
    /// Full Wispr-Flow-style cleanup: discourse markers, self-repairs, auto-lists,
    /// spoken formatting commands, acronyms, grammar fixes, and app-aware formatting.
    case smart

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .raw: return "Raw"
        case .light: return "Light"
        case .smart: return "Smart (Recommended)"
        }
    }
}

/// High-level target app category for context-aware formatting.
public enum AppContext: Sendable, Equatable {
    case code
    case chat
    case document
}

/// Fast, 100% on-device cleanup pipeline applied to raw Parakeet output before
/// insertion. Runs in sub-millisecond time with zero extra model downloads.
public struct TextPostProcessor: Sendable {
    /// Case-insensitive whole-word replacements, e.g. ["salo": "Saylo"].
    public var replacements: [String: String]
    /// Strip hesitation markers (uh, um, …) when true.
    public var removingFillers: Bool
    /// Cleanup aggressiveness.
    public var cleanupLevel: CleanupLevel
    /// Frontmost app bundle ID for context-aware formatting.
    public var appBundleID: String?

    /// Tier 1 hesitation markers stripped as standalone tokens, elongations
    /// included ("uhhh", "ummm"), plus common European-language filled pauses
    /// (German äh/ähm, French euh/bah, Italian ehm, Polish yyy/eee).
    /// The `(?!-)` guard preserves hyphenated affirmations ("uh-huh", "uh-oh",
    /// "mm-hmm") and word boundaries protect real words ("drum", "her", "ahem").
    static let fillerPattern = "\\b(u+h+m*|u+m+|h+m+|m{2,}|a+h+|e+h+|e+r+m*|ä+h+m*|euh+|y{3,}|e{3,})\\b(?!-)[,…]*"

    /// Standalone hesitation "oh" only when set off as a pause ("oh, I mean", "oh...").
    private static let leadingOhPattern = "^oh[,…]+\\s+"
    private static let midOhPattern = ",\\s+oh[,…]+\\s+"

    /// Tier 2 safe clause-bounded discourse markers (never stripped mid-phrase
    /// where they could carry meaning, e.g. "I like Swift" stays intact).
    private static let parentheticalMarkers: [String] = [
        ",\\s+you know\\s*(?=[,;.!?…])",
        "^you know[,…]+\\s+",
        ",\\s+i mean\\s*(?=[,;.!?…])",
        "^i mean[,…]+\\s+",
        ",\\s+like\\s*(?=[,])",
        ",\\s+kind of\\s*(?=[,])",
        ",\\s+sort of\\s*(?=[,])",
        ",\\s+to be honest\\s*(?=[,;.!?…])",
        "^to be honest[,…]+\\s+",
        ",\\s+basically\\s*(?=[,;.!?…\\s])",
        "^basically[,…]+\\s+",
        "^honestly[,…]+\\s+",
        "^literally[,…]+\\s+",
        "^well[,…]+\\s+",
        "^so[,…]+\\s+",
        "^okay[,…]+\\s+",
        "^ok[,…]+\\s+",
    ]

    /// Immediate single-word stutters, skipping words that legitimately repeat
    /// in English ("had had", "that that", "very very").
    private static let stutterSkipWords: Set<String> = ["had", "that", "very"]

    /// Common technical acronyms normalized to canonical uppercase.
    private static let acronyms: [String: String] = [
        "api": "API", "apis": "APIs",
        "url": "URL", "urls": "URLs",
        "uri": "URI", "http": "HTTP", "https": "HTTPS",
        "html": "HTML", "css": "CSS", "json": "JSON", "xml": "XML", "yaml": "YAML",
        "sql": "SQL", "cli": "CLI", "gui": "GUI", "ui": "UI", "ux": "UX",
        "sdk": "SDK", "ide": "IDE", "pr": "PR", "prs": "PRs",
        "ci": "CI", "cd": "CD", "qa": "QA",
        "ai": "AI", "ml": "ML", "llm": "LLM", "llms": "LLMs",
        "nlp": "NLP", "asr": "ASR", "stt": "STT", "tts": "TTS",
        "cpu": "CPU", "gpu": "GPU", "npu": "NPU", "ane": "ANE",
        "ram": "RAM", "ssd": "SSD", "os": "OS", "dns": "DNS",
        "ssh": "SSH", "tls": "TLS", "ssl": "SSL", "jwt": "JWT",
        "rest": "REST", "csv": "CSV", "pdf": "PDF",
        "png": "PNG", "jpg": "JPG", "jpeg": "JPEG", "svg": "SVG", "gif": "GIF",
        "wav": "WAV", "mp3": "MP3", "faq": "FAQ", "faqs": "FAQs",
        "eta": "ETA", "asap": "ASAP", "fyi": "FYI", "kpi": "KPI", "kpis": "KPIs",
        "roi": "ROI", "okr": "OKR", "okrs": "OKRs", "saas": "SaaS", "vpn": "VPN",
        "ios": "iOS", "macos": "macOS", "ipados": "iPadOS", "watchos": "watchOS",
        "github": "GitHub", "gitlab": "GitLab", "xcode": "Xcode",
        "swiftui": "SwiftUI", "typescript": "TypeScript", "javascript": "JavaScript",
        "postgresql": "PostgreSQL", "mongodb": "MongoDB", "graphql": "GraphQL",
        "kubernetes": "Kubernetes", "openai": "OpenAI", "anthropic": "Anthropic",
        "youtube": "YouTube", "linkedin": "LinkedIn", "whatsapp": "WhatsApp",
        "iphone": "iPhone", "ipad": "iPad", "macbook": "MacBook", "airpods": "AirPods",
        "vscode": "VS Code", "vs code": "VS Code", "next js": "Next.js", "node js": "Node.js",
    ]

    /// Contractions where ASR occasionally drops the apostrophe.
    private static let contractions: [String: String] = [
        "im": "I'm", "ive": "I've", "id": "I'd",
        "dont": "don't", "cant": "can't", "wont": "won't",
        "didnt": "didn't", "doesnt": "doesn't", "isnt": "isn't", "arent": "aren't",
        "wasnt": "wasn't", "werent": "weren't", "havent": "haven't", "hasnt": "hasn't",
        "shouldnt": "shouldn't", "wouldnt": "wouldn't", "couldnt": "couldn't",
        "youre": "you're", "theyre": "they're", "weve": "we've",
        "thats": "that's", "theres": "there's", "heres": "here's",
        "whats": "what's", "lets": "let's",
    ]

    public init(
        replacements: [String: String] = [:],
        removingFillers: Bool = true,
        cleanupLevel: CleanupLevel = .light,
        appBundleID: String? = nil
    ) {
        self.replacements = replacements
        self.removingFillers = removingFillers
        self.cleanupLevel = removingFillers ? cleanupLevel : .raw
        self.appBundleID = appBundleID
    }

    public func process(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return "" }

        let level = removingFillers ? cleanupLevel : .raw
        let context = Self.detectContext(appBundleID)

        // 1. User dictionary exact replacements (case-insensitive, whole word)
        for (from, to) in replacements {
            let pattern = "\\b" + NSRegularExpression.escapedPattern(for: from) + "\\b"
            s = s.replacingOccurrences(
                of: pattern,
                with: NSRegularExpression.escapedTemplate(for: to),
                options: [.regularExpression, .caseInsensitive]
            )
        }

        // 2. Phonetic fuzzy replacements for dictionary words not caught exactly
        s = applyPhoneticCorrections(s)

        if level == .raw {
            s = s.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !s.isEmpty else { return "" }
            s = s.prefix(1).uppercased() + s.dropFirst()
            return applyContextualPunctuation(s, context: context)
        }

        // 3. Spoken formatting commands (Smart mode, non-code apps)
        if level == .smart && context != .code {
            s = applySpokenCommands(s)
        }

        // 4. Remove Tier 1 hesitation markers + filler "oh"
        s = s.replacingOccurrences(of: Self.fillerPattern, with: "", options: [.regularExpression, .caseInsensitive])
        s = normalizeWhitespaceAndPunctuation(s)
        guard !s.isEmpty else { return "" }
        s = s.replacingOccurrences(of: Self.leadingOhPattern, with: "", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: Self.midOhPattern, with: ", ", options: [.regularExpression, .caseInsensitive])

        // 5. Smart mode: remove clause-bounded discourse markers & simple self-repairs
        if level == .smart {
            s = normalizeWhitespaceAndPunctuation(s)
            s = stripDiscourseMarkers(s)
            s = applySelfRepairs(s)
        }

        // 6. Collapse immediate word stutters ("I I want" -> "I want")
        s = removeStutters(s)

        // 7. Normalize spacing & orphan punctuation
        s = normalizeWhitespaceAndPunctuation(s)
        guard !s.isEmpty else { return "" }

        // 8. Grammar polish: standalone "i", contractions, a/an agreement
        s = applyGrammarFixes(s, context: context)

        // 9. Canonical acronyms & tech brand casing (skip user-overridden terms)
        if context != .code || level == .smart {
            s = applyAcronymCasing(s, skipKeys: Set(replacements.keys.map { $0.lowercased() }))
        }

        // 10. Auto-format spoken numbered/bulleted lists (Smart mode, non-code)
        if level == .smart && context != .code {
            s = formatSpokenLists(s)
        }

        // 11. Capitalize sentence starts and line/list-item starts
        s = capitalizeSentences(s)

        // 12. Context-aware trailing punctuation (Code vs Chat vs Document)
        s = applyContextualPunctuation(s, context: context)

        return s
    }

    // MARK: - Pipeline Steps

    private func applySpokenCommands(_ text: String) -> String {
        var s = text
        s = s.replacingOccurrences(of: "\\bnew paragraph\\b[,.:;]?\\s*", with: "\n\n", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: "\\bnew line\\b[,.:;]?\\s*", with: "\n", options: [.regularExpression, .caseInsensitive])
        s = s.replacingOccurrences(of: "\\bbullet point\\b[,.:;]?\\s*", with: "\n- ", options: [.regularExpression, .caseInsensitive])
        return s
    }

    private func stripDiscourseMarkers(_ text: String) -> String {
        var s = text
        // Loop so chained markers ("you know, basically, ...") all clear cleanly.
        for _ in 0..<3 {
            let before = s
            for pattern in Self.parentheticalMarkers {
                s = s.replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive])
            }
            s = normalizeWhitespaceAndPunctuation(s)
            if s == before { break }
        }
        return s
    }

    /// Handles simple backtracking/self-repair cues like "wait no," or "scratch that,".
    private func applySelfRepairs(_ text: String) -> String {
        var s = text
        let cues = [
            "\\s*[,;—–-]?\\s*(?:wait no|no wait|actually no|sorry I mean|I mean|scratch that)[,;:]?\\s+",
        ]
        // Only prune the immediately preceding 1-2 short tokens when the cue is
        // an explicit correction ("at 2, wait no, 3" -> "at 3").
        for cue in cues {
            let pattern = "\\b([\\w:]+)" + cue
            s = s.replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive])
        }
        return s
    }

    private func removeStutters(_ text: String) -> String {
        let pattern = "\\b([a-zA-Z]+)\\s+\\1\\b"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return text
        }
        var s = text
        // Loop up to 3 times to collapse triple stutters ("I I I want" -> "I want").
        for _ in 0..<3 {
            let range = NSRange(s.startIndex..<s.endIndex, in: s)
            var changed = false
            var output = ""
            var lastEnd = s.startIndex

            regex.enumerateMatches(in: s, range: range) { match, _, _ in
                guard let match,
                      let fullRange = Range(match.range, in: s),
                      let wordRange = Range(match.range(at: 1), in: s) else { return }
                let word = String(s[wordRange])
                if Self.stutterSkipWords.contains(word.lowercased()) { return }
                output += String(s[lastEnd..<fullRange.lowerBound]) + word
                lastEnd = fullRange.upperBound
                changed = true
            }

            if !changed { break }
            output += String(s[lastEnd..<s.endIndex])
            s = output
        }
        return s
    }

    private func normalizeWhitespaceAndPunctuation(_ text: String) -> String {
        var s = text
        // Collapse spaces/tabs per line without destroying intentional newlines.
        s = s.replacingOccurrences(of: "[ \\t]+([,.!?…;:])", with: "$1", options: .regularExpression)
        s = s.replacingOccurrences(of: ",\\s*,+", with: ",", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\.{2}(?!\\.)", with: ".", options: .regularExpression)
        s = s.replacingOccurrences(of: "[ \\t]{2,}", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "^[ \\t]*[,;…\\-–—]+[ \\t]*", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\n[ \\t]+", with: "\n", options: .regularExpression)
        s = s.replacingOccurrences(of: "[ \\t]+\\n", with: "\n", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\n{3,}", with: "\n\n", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func applyGrammarFixes(_ text: String, context: AppContext) -> String {
        var s = text

        // Standalone lowercase pronoun "i" -> "I"
        s = s.replacingOccurrences(of: "\\bi\\b", with: "I", options: .regularExpression)

        // Common dropped-apostrophe contractions (skip inside code context)
        if context != .code {
            for (wrong, right) in Self.contractions {
                let pattern = "\\b" + NSRegularExpression.escapedPattern(for: wrong) + "\\b"
                s = s.replacingOccurrences(of: pattern, with: right, options: [.regularExpression, .caseInsensitive])
            }
        }

        // Basic a/an agreement for clear vowel/consonant starts (skipping silent-h
        // and "yu"-sound exceptions like "a user", "a unique", "an hour").
        s = s.replacingOccurrences(
            of: "\\ba\\s+((?!(?:uni|use|usu|one|once|euro))[aeiou][a-z]*)\\b",
            with: "an $1",
            options: [.regularExpression, .caseInsensitive]
        )
        s = s.replacingOccurrences(
            of: "\\ban\\s+((?!(?:hour|honest|honor|heir|api|llm|sql|ssh|sdk|url|ui|ux|pr|ci|cd|qa|ai|ml|nlp|asr|stt|tts|os|ide|xml|html|http|https|pdf|svg|png|fps|mba))[bcdfghjklmnpqrstvwxyz][a-z]*)\\b",
            with: "a $1",
            options: [.regularExpression, .caseInsensitive]
        )

        return s
    }

    private func applyAcronymCasing(_ text: String, skipKeys: Set<String>) -> String {
        var s = text
        for (raw, canonical) in Self.acronyms where !skipKeys.contains(raw) {
            let pattern = "\\b" + NSRegularExpression.escapedPattern(for: raw) + "\\b"
            s = s.replacingOccurrences(
                of: pattern,
                with: NSRegularExpression.escapedTemplate(for: canonical),
                options: [.regularExpression, .caseInsensitive]
            )
        }
        return s
    }

    /// Turns spoken ordinal sequences like "first ... second ... third ..." or
    /// "number one ... number two ..." into a clean numbered list when at least
    /// two items are detected.
    private func formatSpokenLists(_ text: String) -> String {
        // Already formatted with newlines/bullets — leave as-is.
        guard !text.contains("\n") else { return text }

        let ordinalSets: [[String]] = [
            ["number one", "number two", "number three", "number four", "number five"],
            ["point one", "point two", "point three", "point four", "point five"],
            ["first", "second", "third", "fourth", "fifth"],
        ]

        for ordinals in ordinalSets {
            var ranges: [(index: Int, range: Range<String.Index>)] = []
            for (i, marker) in ordinals.enumerated() {
                let pattern = "(?:^|[,.!?]\\s+|\\s+)" + NSRegularExpression.escapedPattern(for: marker) + "[,.:;]?\\s+"
                let searchStart = ranges.last?.range.upperBound ?? text.startIndex
                if let range = text.range(of: pattern, options: [.regularExpression, .caseInsensitive], range: searchStart..<text.endIndex) {
                    ranges.append((i + 1, range))
                } else {
                    break
                }
            }

            guard ranges.count >= 2 else { continue }

            var lines: [String] = []
            let prefix = text[text.startIndex..<ranges[0].range.lowerBound]
                .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",;:")))
            if !prefix.isEmpty {
                var intro = prefix
                if let last = intro.last, !".!?:".contains(last) { intro += ":" }
                lines.append(intro)
            }

            for (pos, entry) in ranges.enumerated() {
                let start = entry.range.upperBound
                let end = pos + 1 < ranges.count ? ranges[pos + 1].range.lowerBound : text.endIndex
                var item = text[start..<end]
                    .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",;")))
                guard !item.isEmpty else { continue }
                item = item.prefix(1).uppercased() + item.dropFirst()
                if let last = item.last, !".!?…".contains(last) { item += "." }
                lines.append("\(entry.index). \(item)")
            }

            if lines.count >= 2 {
                return lines.joined(separator: "\n")
            }
        }

        return text
    }

    private func capitalizeSentences(_ text: String) -> String {
        var result = ""
        result.reserveCapacity(text.count)
        var shouldCapitalize = true

        for ch in text {
            if shouldCapitalize && ch.isLetter {
                result.append(contentsOf: ch.uppercased())
                shouldCapitalize = false
            } else {
                result.append(ch)
                if ".!?\n".contains(ch) {
                    shouldCapitalize = true
                } else if shouldCapitalize && (ch.isNumber || ch == "-") {
                    // Wait for the first letter after "1. " or "- ".
                } else if shouldCapitalize && !ch.isWhitespace {
                    shouldCapitalize = false
                }
            }
        }
        return result
    }

    /// Applies phonetic (Double Metaphone) corrections for words that sound like dictionary entries.
    private func applyPhoneticCorrections(_ text: String) -> String {
        guard !replacements.isEmpty else { return text }

        // Build metaphone index from replacements. Very short words produce
        // coarse phonetic keys that match half the language, so they are left
        // to the exact-match pass above.
        var metaphoneMap: [String: String] = [:]
        for (from, to) in replacements where from.count >= 3 {
            let keys = DoubleMetaphone.encode(from.lowercased())
            for key in keys where !key.isEmpty {
                metaphoneMap[key] = to
            }
        }
        guard !metaphoneMap.isEmpty else { return text }

        // Tokenize preserving punctuation boundaries
        let pattern = "(\\w+|[^\\w\\s]+|\\s+)"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        var result = ""
        var lastEnd = text.startIndex

        regex.enumerateMatches(in: text, range: range) { match, _, _ in
            guard let match = match,
                  let tokenRange = Range(match.range(at: 1), in: text) else { return }
            let token = String(text[tokenRange])

            // Only process word tokens (alphanumeric)
            if token.range(of: "\\w", options: .regularExpression) != nil {
                // Short tokens share phonetic keys with far too many real words.
                guard token.filter(\.isLetter).count >= 3 else { return }
                let lower = token.lowercased()
                let keys = DoubleMetaphone.encode(lower)
                var replacement: String?
                for key in keys {
                    if let found = metaphoneMap[key] {
                        replacement = found
                        break
                    }
                }
                // Never rewrite a token onto itself; that only churns the string.
                if let repl = replacement, repl.caseInsensitiveCompare(token) != .orderedSame {
                    // Preserve original casing
                    let finalRepl = token.first?.isUppercase == true ? repl.capitalized : repl
                    result += String(text[lastEnd..<tokenRange.lowerBound]) + finalRepl
                    lastEnd = tokenRange.upperBound
                }
            }
        }
        result += String(text[lastEnd..<text.endIndex])
        return result
    }

    /// Applies context-aware trailing punctuation based on active app category.
    private func applyContextualPunctuation(_ text: String, context: AppContext) -> String {
        switch context {
        case .code:
            // Code/terminal: never force a trailing period onto identifiers or commands.
            return text
        case .chat:
            // Chat/messaging: skip forced trailing period on short casual messages
            // (matches Wispr Flow's conversational style).
            let words = text.split(whereSeparator: \.isWhitespace).count
            if words <= 6 && !text.contains("\n") {
                return text
            }
            if let last = text.last, !".!?…:".contains(last) {
                return text + "."
            }
            return text
        case .document:
            // Prose/email/docs: ensure sentence ends with punctuation.
            if let last = text.last, !".!?…:".contains(last) {
                return text + "."
            }
            return text
        }
    }

    public static func detectContext(_ bundleID: String?) -> AppContext {
        guard let bundleID else { return .document }
        let lower = bundleID.lowercased()

        let codeBundles: Set<String> = [
            "com.apple.dt.xcode",
            "com.microsoft.vscode",
            "com.microsoft.vscodeinsiders",
            "com.vscode",
            "com.sublimetext",
            "com.panic.nova",
            "com.jetbrains.intellij",
            "com.jetbrains.pycharm",
            "com.jetbrains.webstorm",
            "com.jetbrains.goland",
            "com.jetbrains.rider",
            "com.jetbrains.clion",
            "com.apple.terminal",
            "com.googlecode.iterm2",
            "io.alacritty",
            "co.zeit.hyper",
            "net.kovidgoyal.kitty",
            "org.vim",
            "org.neovim",
            "com.github.wezterm",
            "dev.warp.warp",
            "com.figma.desktop",
            "com.postmanlabs.mac",
            "com.insomnia.app",
        ]
        if codeBundles.contains(lower) || lower.contains("vscode") || lower.contains("cursor") {
            return .code
        }

        let chatBundles: Set<String> = [
            "com.tinyspeck.slackmacgap",
            "com.hnc.discord",
            "com.apple.mobilesms",
            "net.whatsapp.whatsapp",
            "com.microsoft.teams",
            "com.microsoft.teams2",
            "ru.keepcoder.telegram",
            "org.whispersystems.signal-desktop",
        ]
        if chatBundles.contains(lower) {
            return .chat
        }

        return .document
    }
}

/// Double Metaphone implementation for phonetic matching.
/// Ported from the public domain algorithm by Lawrence Philips.
private enum DoubleMetaphone {
    static func encode(_ word: String) -> [String] {
        let primary = metaphone(word, alternate: false)
        let secondary = metaphone(word, alternate: true)
        var result: [String] = []
        if !primary.isEmpty { result.append(primary) }
        if !secondary.isEmpty && secondary != primary { result.append(secondary) }
        return result
    }

    private static func metaphone(_ word: String, alternate: Bool) -> String {
        let input = word.uppercased()
        var result = ""
        var index = 0

        // Skip these at start
        while index < input.count && "AEIOUY".contains(input[index]) { index += 1 }

        while index < input.count && result.count < 4 {
            let c = input[index]
            let next = index + 1 < input.count ? input[index + 1] : nil
            let next2 = index + 2 < input.count ? input[index + 2] : nil
            let prev = index > 0 ? input[index - 1] : nil

            switch c {
            case "A", "E", "I", "O", "U", "Y":
                if result.isEmpty { result += "A" }
                index += 1

            case "B":
                if prev != "B" { result += "P" }
                index += (next == "B" ? 2 : 1)

            case "C":
                if index == 0 && next == "A" && next2 == "R" {
                    result += "K"
                    index += 2
                } else if next == "H" {
                    if index > 0 && "AEIOU".contains(prev ?? " ") {
                        result += "K"
                    } else if index == 0 && next2 != nil && "AEIOU".contains(next2!) {
                        result += "K"
                    } else {
                        result += "X"
                    }
                    index += 2
                } else if next == "I" && (next2 == "A" || next2 == "O") {
                    result += alternate ? "X" : "S"
                    index += 3
                } else if next == "E" || next == "I" || next == "Y" {
                    result += "S"
                    index += 2
                } else {
                    result += "K"
                    index += 1
                }

            case "D":
                if next == "G" && (next2 == "E" || next2 == "I" || next2 == "Y") {
                    result += "J"
                    index += 3
                } else if next == "G" {
                    result += "TK"
                    index += 2
                } else {
                    result += "T"
                    index += (next == "D" ? 2 : 1)
                }

            case "F":
                result += "F"
                index += (next == "F" ? 2 : 1)

            case "G":
                if next == "H" {
                    if index > 0 && "BDH".contains(prev ?? " ") {
                        // silent
                    } else if index > 0 && "AEIOU".contains(prev ?? " ") {
                        result += "K"
                    }
                    index += 2
                } else if next == "N" && index + 2 == input.count {
                    result += "N"
                    index += 2
                } else if next == "N" && next2 != nil && "AEIOU".contains(next2!) {
                    result += alternate ? "KN" : "N"
                    index += 2
                } else if next == "E" || next == "I" || next == "Y" {
                    result += alternate ? "J" : "K"
                    index += 2
                } else {
                    result += "K"
                    index += (next == "G" ? 2 : 1)
                }

            case "H":
                if index == 0 && (next == "E" || next == "I" || next == "O" || next == "U") {
                    result += "H"
                    index += 1
                } else if index > 0 && "AEIOU".contains(prev ?? " ") && (next == nil || !"AEIOU".contains(next!)) {
                    result += "H"
                    index += 1
                } else {
                    index += 1
                }

            case "J":
                result += "J"
                index += (next == "J" ? 2 : 1)

            case "K":
                result += "K"
                index += (next == "K" ? 2 : 1)

            case "L":
                result += "L"
                index += (next == "L" ? 2 : 1)

            case "M":
                result += "M"
                index += (next == "M" ? 2 : 1)

            case "N":
                result += "N"
                index += (next == "N" ? 2 : 1)

            case "P":
                if next == "H" {
                    result += "F"
                    index += 2
                } else {
                    result += "P"
                    index += (next == "P" ? 2 : 1)
                }

            case "Q":
                result += "K"
                index += 1

            case "R":
                result += "R"
                index += (next == "R" ? 2 : 1)

            case "S":
                if next == "H" {
                    result += "X"
                    index += 2
                } else if next == "I" && (next2 == "O" || next2 == "A") {
                    result += "X"
                    index += 3
                } else if next == "C" && next2 != nil && (next2 == "H" || next2 == "E" || next2 == "I" || next2 == "Y") {
                    index += 2
                } else {
                    result += "S"
                    index += 1
                }

            case "T":
                if next == "I" && (next2 == "O" || next2 == "A") {
                    result += "X"
                    index += 3
                } else if next == "C" && next2 == "H" {
                    result += "X"
                    index += 3
                } else if next == "H" {
                    result += "0"
                    index += 2
                } else {
                    result += "T"
                    index += (next == "T" ? 2 : 1)
                }

            case "V":
                result += "F"
                index += (next == "V" ? 2 : 1)

            case "W":
                if next == "R" {
                    result += "R"
                    index += 2
                } else if index == 0 && (next == "A" || next == "O") {
                    result += alternate ? "A" : "F"
                    index += 1
                } else if index > 0 && "AEIOU".contains(prev ?? " ") {
                    result += "F"
                    index += 1
                } else {
                    index += 1
                }

            case "X":
                result += "KS"
                index += 1

            case "Z":
                result += "S"
                index += (next == "Z" ? 2 : 1)

            default:
                index += 1
            }
        }

        return String(result.prefix(4))
    }
}

private extension String {
    subscript(_ index: Int) -> Character {
        self[self.index(startIndex, offsetBy: index)]
    }
}
