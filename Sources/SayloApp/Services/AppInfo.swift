import AVFoundation
import Foundation
import SayloCore

/// Small read-only facts the UI displays instead of hardcoded strings.
enum AppInfo {
    private static var cachedModelSize: String?
    private static var cachedDefaultInputName: String?

    static var version: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
        if let build, !build.isEmpty { return "\(short) (\(build))" }
        return short
    }

    /// On-disk size of the cached Parakeet model, or `nil` when it has not been
    /// downloaded yet. Cached once present so SwiftUI renders do not repeatedly
    /// walk the ~469 MB model directory on the main thread.
    static var modelSize: String? {
        if let cachedModelSize { return cachedModelSize }
        guard let bytes = ParakeetEngine.modelSizeOnDisk else { return nil }
        let formatted = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
        cachedModelSize = formatted
        return formatted
    }

    /// Default audio input name, cached so repeated SwiftUI renders do not
    /// query CoreAudio synchronously on the main thread.
    static var defaultInputName: String {
        if let cachedDefaultInputName { return cachedDefaultInputName }
        let name = AVCaptureDevice.default(for: .audio)?.localizedName ?? "System Default"
        cachedDefaultInputName = name
        return name
    }

    static func refreshDefaultInputName() {
        cachedDefaultInputName = AVCaptureDevice.default(for: .audio)?.localizedName ?? "System Default"
    }
}
