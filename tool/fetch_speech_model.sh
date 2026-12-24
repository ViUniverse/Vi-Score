#!/usr/bin/env bash
# Tải model nhận dạng tiếng Việt (60 MB) vào assets/speech.
set -euo pipefail

name=sherpa-onnx-zipformer-vi-int8-2025-04-20
url=https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/$name.tar.bz2
sha256=48d0fdc9b3515eb9b00c4dfec2883207ee5ebe5c95b1959e7afce87fc3391938

target=$(cd "$(dirname "$0")/.." && pwd)/assets/speech
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

curl -fL --retry 3 -o "$work/model.tar.bz2" "$url"
echo "$sha256  $work/model.tar.bz2" | shasum -a 256 -c -
tar xjf "$work/model.tar.bz2" -C "$work"

cp "$work/$name/encoder-epoch-12-avg-8.int8.onnx" "$target/encoder.int8.onnx"
cp "$work/$name/decoder-epoch-12-avg-8.onnx" "$target/decoder.onnx"
cp "$work/$name/joiner-epoch-12-avg-8.int8.onnx" "$target/joiner.int8.onnx"
echo "Xong: $target"
