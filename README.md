# Saylo

Push-to-talk dictation for macOS. Hold a key anywhere, speak, release — the
cleaned-up text lands at your cursor. Speech recognition runs entirely on your
Mac with NVIDIA **Parakeet TDT 0.6B v3** via FluidAudio's Core ML / Apple
Neural Engine pipeline, so audio never leaves the machine.

## Requirements

- Apple Silicon Mac (Parakeet runs on the Neural Engine)
- macOS 14 (Sonoma) or later
- Swift 6.0 toolchain (the package declares `swift-tools-version:6.0`)
- Xcode 16 **or** the standalone Swift 6 toolchain — `#Preview` macros are not
  used anywhere, so Command Line Tools alone are enough to build

## Setup

Generate the test fixture once:

```sh
./scripts/setup.sh
```

Parakeet's Core ML weights are not bundled in the repo. On first launch Saylo
downloads them from Hugging Face into
`~/Library/Application Support/FluidAudio/Models/parakeet-tdt-0.6b-v3`
and caches them for later launches.

## Build and run

```sh
swift build                 # both executables
swift run Saylo             # the app (grant mic + Accessibility when asked)
swift run saylo-cli --file vendor/test.wav
```

Build a double-clickable app bundle:

```sh
./scripts/bundle.sh
open .build/Saylo.app
```

## Permissions

Saylo asks for two:

- **Microphone** — to capture dictation.
- **Accessibility** — to detect the global hotkey and to send ⌘V. Without it the
  hotkey does nothing and text insertion fails with a visible error.

`scripts/bundle.sh` signs ad-hoc with a pinned designated requirement
(`identifier "com.saylo.app"`) so rebuilding does not invalidate the
Accessibility grant.

## Usage

- **Hold Fn** (or Right Option) and speak; release to transcribe and paste.
- **Double-tap** the hotkey to latch hands-free; tap once to stop.
- Change the key, language, pill position, and history retention in Settings.
- Parakeet supports 25 European languages; pick one to constrain script
  detection or leave Auto-detect on.
- The dictionary biases recognition and corrects spellings afterwards.

## Where data lives

Dictation history and dictionary entries are stored in
`~/Library/Application Support/Saylo/store.json` with `0600` permissions. Turn
off **Save dictation history** in Settings to stop writing entries, and
**Clear History** (⇧⌘⌫) to delete them.

## Tests

```sh
swift test
```

The integration tests need the cached Parakeet model and `vendor/test.wav`;
they are reported as skipped, not passed, when either is missing.

## Layout

```
Sources/SayloCore  Parakeet engine wrapper, audio capture, chunking, correction engine, text cleanup
Sources/SayloApp   SwiftUI app: windows, stores, services
Sources/SayloCLI   record → transcribe → clean pipeline, for development
```
