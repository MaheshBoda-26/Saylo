#!/usr/bin/env bash
# Downloads the Whistle engine + model into vendor/ and installs the C header. Idempotent.
set -euo pipefail
cd "$(dirname "$0")/.."
# Match the engine ABI and model used by the last successful release build.
engine=https://huggingface.co/Cactus-Compute/needle3/resolve/2ae11323dc000f5e70c49f7403efa6af12ba9e67/macos-arm64
model=https://huggingface.co/Cactus-Compute/whistle/resolve/b358ddadd89b7a713b5aa131f23032d3cca1b251
mkdir -p vendor/macos-arm64
fetch() {
  local url=$1 dest=$2 tmp
  [ -s "$dest" ] && return 0
  tmp=$(mktemp "$dest.XXXXXX")
  if curl --fail --location --retry 3 --output "$tmp" "$url"; then
    mv "$tmp" "$dest"
  else
    rm -f "$tmp"
    return 1
  fi
}
fetch "$engine/libneedle.a" vendor/macos-arm64/libneedle.a
fetch "$engine/needle.h" vendor/macos-arm64/needle.h
fetch "$model/whistle.cact" vendor/whistle.cact
cp vendor/macos-arm64/needle.h Sources/CNeedle/include/needle.h
[ -f vendor/test.wav ] || { say -o /tmp/saylo_t.aiff "Hello from Saylo, this is a quick dictation test."; \
  afconvert -f WAVE -d LEI16@16000 -c 1 /tmp/saylo_t.aiff vendor/test.wav; }
echo "Saylo setup complete."
