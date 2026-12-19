import AVFoundation
import Foundation
import SayloCore

/// Small read-only facts the UI displays instead of hardcoded strings.
enum AppInfo {
    static var version: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
        if let build, !build.isEmpty { return "\(short) (\(build))" }
        return short
    }

    /// On-disk size of the cached Parakeet model, or `nil` when it has not been
    /// downloaded yet.
    static var modelSize: String? {
        guard let bytes = ParakeetEngine.modelSizeOnDisk else { return nil }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    static var defaultInputName: String {
        AVCaptureDevice.default(for: .audio)?.localizedName ?? "System Default"
    }
}
