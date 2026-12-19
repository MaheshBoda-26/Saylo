import FluidAudio
import Foundation

public struct Transcript: Sendable, Equatable {
    public let text: String
    public let language: String
    public let ttftMs: Double

    public init(text: String, language: String, ttftMs: Double) {
        self.text = text
        self.language = language
        self.ttftMs = ttftMs
    }
}

public enum ParakeetError: Error, LocalizedError, CustomStringConvertible, Sendable {
    case engine(String)

    public var errorDescription: String? {
        switch self {
        case .engine(let message): return "Parakeet engine error: \(message)"
        }
    }

    public var description: String {
        errorDescription ?? "Parakeet engine error"
    }
}

/// Swift wrapper around NVIDIA Parakeet TDT 0.6B v3, running on-device through
/// FluidAudio's Core ML / Apple Neural Engine pipeline. The underlying
/// `AsrManager` owns mutable model state, so all inference is serialized
/// through this actor.
public actor ParakeetEngine {
    public static let sampleRate = 16_000
    public static let modelVersion: AsrModelVersion = .v3

    /// FluidAudio caches downloaded weights here:
    /// `~/Library/Application Support/FluidAudio/Models/parakeet-tdt-0.6b-v3`.
    public static var modelDirectory: URL {
        AsrModels.defaultCacheDirectory(for: modelVersion)
    }

    /// Whether the Parakeet Core ML bundles and vocabulary are complete on disk.
    public static var isModelCached: Bool {
        AsrModels.modelsExist(at: modelDirectory, version: modelVersion)
    }

    /// Total on-disk size of the cached model folder, or `nil` when not cached.
    public static var modelSizeOnDisk: Int64? {
        let directory = modelDirectory
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey]
        ) else {
            return nil
        }

        var total: Int64 = 0
        for case let url as URL in enumerator {
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            if values?.isRegularFile == true, let size = values?.fileSize {
                total += Int64(size)
            }
        }
        return total > 0 ? total : nil
    }

    private let manager: AsrManager

    /// Downloads the Parakeet weights on first use (cached afterwards) and loads
    /// them into memory. Pass `modelDirectory` to load a pre-staged repo folder
    /// without touching the network.
    public static func load(
        modelDirectory: URL? = nil,
        progressHandler: ProgressHandler? = nil
    ) async throws -> ParakeetEngine {
        do {
            let models: AsrModels
            if let modelDirectory {
                models = try await AsrModels.load(from: modelDirectory, version: modelVersion)
            } else {
                models = try await AsrModels.downloadAndLoad(
                    version: modelVersion,
                    progressHandler: progressHandler
                )
            }
            let engine = ParakeetEngine()
            try await engine.manager.loadModels(models)
            return engine
        } catch let error as ParakeetError {
            throw error
        } catch {
            throw ParakeetError.engine(error.localizedDescription)
        }
    }

    private init() {
        self.manager = AsrManager(config: .default)
    }

    /// Warms up the Core ML / Neural Engine pipeline with a short slice of silence.
    public func warmUp() async throws {
        _ = try await transcribe(
            [Float](repeating: 0, count: Self.sampleRate),
            language: nil,
            keywords: []
        )
    }

    /// Transcribes 16 kHz mono PCM. Long recordings are handled by FluidAudio's
    /// windowed long-form pipeline; clips under 300 ms return an empty transcript.
    ///
    /// - Parameter language: ISO code ("en", "de", …) for script-aware token
    ///   filtering, or `nil` to let the multilingual model auto-detect.
    /// - Parameter keywords: Dictionary terms for decode-time vocabulary biasing.
    public func transcribe(
        _ pcm: [Float],
        language: String? = nil,
        keywords: [String] = []
    ) async throws -> Transcript {
        let resolvedLanguage = language ?? "auto"

        // Parakeet rejects clips shorter than 300 ms.
        guard pcm.count >= 4_800 else {
            return Transcript(text: "", language: resolvedLanguage, ttftMs: 0)
        }

        let languageHint = language.flatMap { Language(rawValue: $0) }
        await manager.setCustomVocabulary(keywords.map { CustomVocabularyTerm(text: $0) })

        let start = Date()
        do {
            var state = TdtDecoderState.make(
                decoderLayers: await manager.decoderLayerCount
            )
            let result = try await manager.transcribe(
                pcm,
                decoderState: &state,
                language: languageHint
            )
            return Transcript(
                text: result.text,
                language: resolvedLanguage,
                ttftMs: Date().timeIntervalSince(start) * 1000
            )
        } catch {
            throw ParakeetError.engine(error.localizedDescription)
        }
    }
}
