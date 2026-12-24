#!/usr/bin/env bash
# Tải các model giọng nói (khoảng 90 MB) vào assets/speech.
# Bản sao nằm ở trang Releases của repo này để không phụ thuộc nơi khác.
# Nguồn gốc và giấy phép: assets/speech/NOTICE.txt
set -euo pipefail

url=https://github.com/ViUniverse/Vi-Score/releases/download/models-1/vi-score-speech-models-1.tar.gz
sha256=be8e866a40c8853e94eb8aee88b9a094cfbf24d72f5928a14ea1b544c2a3f9ef

target=$(cd "$(dirname "$0")/.." && pwd)/assets/speech
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

curl -fL --retry 3 -o "$work/models.tar.gz" "$url"
echo "$sha256  $work/models.tar.gz" | shasum -a 256 -c -
tar xzf "$work/models.tar.gz" -C "$target"
echo "Xong: $target"
