#!/usr/bin/env bash
# Generates the test fixture. Parakeet weights download on first run into
# ~/Library/Application Support/FluidAudio/Models and are cached afterwards.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p vendor
[ -f vendor/test.wav ] || { say -o /tmp/saylo_t.aiff "Hello from Saylo, this is a quick dictation test."; \
  afconvert -f WAVE -d LEI16@16000 -c 1 /tmp/saylo_t.aiff vendor/test.wav; }
echo "Saylo setup complete. First launch downloads NVIDIA Parakeet TDT 0.6B v3."
