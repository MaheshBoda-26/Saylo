import Foundation
import Testing
@testable import SayloCore

// MARK: - Chunking

@Test func chunkerKeepsShortAudioWhole() {
    let pcm = [Float](repeating: 0.1, count: 16_000 * 10)
    #expect(AudioChunker.chunk(pcm).count == 1)
}

@Test func chunkerSplitsAtQuietPointWithinLimit() {
    var pcm = [Float](repeating: 0.5, count: 16_000 * 50)
    for i in (16_000 * 27)..<(16_000 * 27 + 4_000) { pcm[i] = 0 }  // silence at ~27 s
    let chunks = AudioChunker.chunk(pcm)
    #expect(chunks.count == 2)
    #expect(chunks.allSatisfy { $0.count <= 16_000 * 30 })
    #expect(chunks.reduce(0) { $0 + $1.count } == pcm.count)
    #expect(abs(chunks[0].count - 16_000 * 27) < 4_000)
}

/// Regression: a search window at least as long as the chunk used to move the
/// cut behind `start`, so `start` walked backwards and the loop never ended.
@Test func chunkerTerminatesWithOversizedSearchWindow() {
    let pcm = [Float](repeating: 0.1, count: 16_000 * 70)
    let chunks = AudioChunker.chunk(pcm, maxSeconds: 30, searchSeconds: 60)
    #expect(chunks.reduce(0) { $0 + $1.count } == pcm.count)
    #expect(chunks.allSatisfy { $0.count <= 16_000 * 30 })
}

@Test func chunkerHandlesEmptyAndShortInput() {
    #expect(AudioChunker.chunk([]).flatMap { $0 }.isEmpty)
    #expect(AudioChunker.chunk([0.1, 0.2]).count == 1)
}

// MARK: - Text cleanup

@Test func postProcessorCleansText() {
    let p = TextPostProcessor(replacements: ["salo": "Saylo"])
    #expect(p.process("  hello from salo ") == "Hello from Saylo.")
    #expect(p.process("is it done?") == "Is it done?")
    #expect(p.process("   ") == "")
}

@Test func postProcessorRemovesFillers() {
    let p = TextPostProcessor()
    #expect(p.process("Um, I went uh to the store") == "I went to the store.")
    #expect(p.process("uhh let me think hmm yeah") == "Let me think yeah.")
    #expect(p.process("it is, err, finished") == "It is, finished.")
    #expect(p.process("UMM WHAT") == "WHAT.")
    #expect(p.process("uh um hmm") == "")
    // Real words containing filler spellings must survive.
    #expect(p.process("the drummer heard ahem") == "The drummer heard ahem.")
    // Affirmations are meaning, not filler.
    #expect(p.process("uh-huh that works") == "Uh-huh that works.")
    // Opt-out keeps the old behavior.
    #expect(TextPostProcessor(removingFillers: false).process("um hi") == "Um hi.")
}

@Test func postProcessorSmartCleanupHandlesDiscourseStuttersAndGrammar() {
    let smart = TextPostProcessor(cleanupLevel: .smart)
    // Multilingual hesitations + discourse markers + stutters
    #expect(smart.process("um, you know, I I want to ship this") == "I want to ship this.")
    #expect(smart.process("oh, uh, basically, it works great") == "It works great.")
    #expect(smart.process("ähm, euh, let us check the the api") == "Let us check the API.")
    // Content word "like" stays intact
    #expect(smart.process("I like swiftui on macos") == "I like SwiftUI on macOS.")
    // Contractions, standalone "i", and a/an agreement
    #expect(smart.process("i dont think im wrong about a apple") == "I don't think I'm wrong about an apple.")
    // Self-repair cue
    #expect(smart.process("meet at 2, wait no, 3") == "Meet at 3.")
    // Auto-numbered list
    let listOut = smart.process("things to do first check the api second update the ui third push the pr")
    #expect(listOut == "Things to do:\n1. Check the API.\n2. Update the UI.\n3. Push the PR.")
    // Spoken formatting commands
    #expect(smart.process("hello new line world") == "Hello\nWorld.")
    // Context-aware punctuation: chat skips trailing period on short messages
    #expect(TextPostProcessor(cleanupLevel: .smart, appBundleID: "com.tinyspeck.slackmacgap").process("sounds good thanks") == "Sounds good thanks")
    // Code context skips trailing period
    #expect(TextPostProcessor(cleanupLevel: .smart, appBundleID: "com.apple.dt.Xcode").process("run build") == "Run build")
}

// MARK: - Corrections

/// The regression this guards: a "word" entry maps a phrase onto itself, and the
/// old `firstMatch` loop replaced it with itself forever — freezing the app.
@Test func correctionsTerminateWhenReplacementMatchesPattern() {
    let pairs = [CorrectionPair(pattern: "\\bSaylo\\b", replacement: "Saylo")]
    let result = CorrectionEngine.apply(pairs, to: "saylo saylo saylo")
    #expect(result.text == "Saylo Saylo Saylo")
    #expect(result.applied.count == 3)
}

@Test func correctionsReplacePhrase() {
    let pairs = [CorrectionPair(pattern: "\\bkubernetes\\b", replacement: "Kubernetes")]
    let result = CorrectionEngine.apply(pairs, to: "i deployed kubernetes today")
    #expect(result.text == "i deployed Kubernetes today")
}

@Test func correctionsNeverReapplyToTheirOwnOutput() {
    // If the output were fed back through the rules this would become
    // "the cat dog dog sat".
    let pairs = [CorrectionPair(pattern: "\\bcat\\b", replacement: "cat dog")]
    let result = CorrectionEngine.apply(pairs, to: "the cat sat")
    #expect(result.text == "the cat dog sat")
}

@Test func correctionsPreferTheLongestMatch() {
    let pairs = [
        CorrectionPair(pattern: "\\bClaude\\b", replacement: "C"),
        CorrectionPair(pattern: "\\bClaude Code\\b", replacement: "Claude Code"),
    ]
    let result = CorrectionEngine.apply(pairs, to: "open Claude Code now")
    #expect(result.text == "open Claude Code now")
}

@Test func correctionsPreserveCapitalisation() {
    let pairs = [CorrectionPair(pattern: "\\bsaylo\\b", replacement: "Saylo")]
    #expect(CorrectionEngine.apply(pairs, to: "Saylo is saylo").text == "Saylo is Saylo")
}

@Test func correctionsIgnoreInvalidPatterns() {
    let pairs = [CorrectionPair(pattern: "(", replacement: "x")]
    #expect(CorrectionEngine.apply(pairs, to: "unchanged").text == "unchanged")
}

// MARK: - Silence rejection

/// Room tone at roughly -52 dBFS, the level a quiet room produces with no speech.
private func roomTone(seconds: Double, rms: Float = 0.0025, seed: UInt64 = 42) -> [Float] {
    var rng = SplitMix64(seed: seed)
    return (0..<Int(seconds * 16_000)).map { _ in (Float(rng.next() % 2_000) / 1_000 - 1) * rms }
}

private struct SplitMix64 {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

@Test func silenceIsNotSpeech() {
    #expect(!SpeechActivity.containsSpeech([Float](repeating: 0, count: 16_000 * 2)))
    #expect(!SpeechActivity.containsSpeech(roomTone(seconds: 2)))
    #expect(!SpeechActivity.containsSpeech([]))
}

@Test func quietSpeechIsStillSpeech() {
    // Quiet speech at about -34 dBFS must survive the gate; rejecting it would
    // break the low-volume dictation this normalization exists to support.
    var pcm = roomTone(seconds: 2)
    for i in 6_000..<10_000 { pcm[i] = 0.02 }
    #expect(SpeechActivity.containsSpeech(pcm))
}

/// A short utterance inside a long silent clip still registers: whole-clip RMS
/// would average this below any threshold that admits background noise.
@Test func briefSpeechInLongClipIsDetected() {
    var pcm = roomTone(seconds: 20)
    for i in 100_000..<104_000 { pcm[i] = 0.02 }
    #expect(SpeechActivity.peakWindowRMS(pcm) > SpeechActivity.peakWindowRMS(roomTone(seconds: 20)))
    #expect(SpeechActivity.containsSpeech(pcm))
}

/// The regression this guards: normalizing each capture buffer separately lifted
/// silence to speech level, so a recording with nothing but room tone reached the
/// model and came back as an invented phrase.
@Test func normalizingPerBufferUsedToAmplifySilence() {
    let noise = roomTone(seconds: 1)
    var once = noise
    SpeechActivity.normalize(&once, reference: SpeechActivity.peakWindowRMS(once), maxGain: 10)
    #expect(!SpeechActivity.containsSpeech(once), "normalizing must never lift room tone over the gate")

    // Same audio, boosted per 1024-frame buffer the way the tap used to do.
    var perBuffer = noise
    var i = 0
    while i < perBuffer.count {
        let end = min(i + 341, perBuffer.count)
        let slice = Array(perBuffer[i..<end])
        var s = Array(slice)
        let g = min(SpeechActivity.targetRMS / max(SpeechActivity.rms(s), 0.0001), 10)
        for k in s.indices { s[k] *= g }
        perBuffer.replaceSubrange(i..<end, with: s)
        i = end
    }
    #expect(SpeechActivity.peakWindowRMS(perBuffer) >= SpeechActivity.speechThreshold,
            "per-buffer gain is what pushed room tone over the gate")
}

/// Normalizing once against the loudest window brings quiet speech up without
/// lifting the surrounding silence with it.
@Test func wholeClipNormalizationScalesSpeechOnly() {
    var pcm = roomTone(seconds: 3)
    for i in 8_000..<12_000 { pcm[i] = 0.02 }
    let noiseBefore = SpeechActivity.peakWindowRMS(roomTone(seconds: 3))
    SpeechActivity.normalize(&pcm, reference: SpeechActivity.peakWindowRMS(pcm))
    let window = SpeechActivity.peakWindowRMS(Array(pcm[0..<8_000]))
    #expect(window > noiseBefore)
    #expect(SpeechActivity.containsSpeech(pcm))
}

@Test func meterReadsSilenceAsSilence() {
    #expect(SpeechActivity.meterLevel(rms: 0) == 0)
    #expect(SpeechActivity.meterLevel(rms: 0.0025) < 0.3, "room tone must not look like a live signal")
    #expect(SpeechActivity.meterLevel(rms: 0.1) > 0.6)
}

// MARK: - Engine integration
//
// These need the vendored model and clip. `vendor/` is not checked in, so the
// tests are skipped (not silently passed) when setup.sh has not been run.

private let fixturesAvailable = ParakeetEngine.isModelCached
    && FileManager.default.fileExists(atPath: "vendor/test.wav")

@Test(.enabled(if: fixturesAvailable))
func transcribesRealClip() async throws {
    let clip = URL(fileURLWithPath: "vendor/test.wav")
    let engine = try await ParakeetEngine.load()
    let t = try await engine.transcribe(
        try AudioRecorder.load(url: clip),
        language: "en",
        keywords: ["Saylo"]
    )
    #expect(t.language == "en")
    #expect(t.text.lowercased().contains("dictation test"))

    let silence = try await engine.transcribe([Float](repeating: 0, count: 16_000 * 2))
    #expect(silence.text.isEmpty)
}

/// The other half of the gate: real speech must still clear it. `silenceIsNotSpeech`
/// only proves noise is rejected; if the threshold sat above a normal recording the
/// app would silently drop real dictation.
@Test(.enabled(if: fixturesAvailable))
func realSpeechClearsTheGate() throws {
    let clip = URL(fileURLWithPath: "vendor/test.wav")
    let pcm = try AudioRecorder.load(url: clip)
    #expect(SpeechActivity.containsSpeech(pcm))
    #expect(SpeechActivity.peakWindowRMS(pcm) > SpeechActivity.speechThreshold)
}
