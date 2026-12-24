#!/usr/bin/env bash
# Tải các model giọng nói (khoảng 90 MB) vào assets/speech.
set -euo pipefail

releases=https://github.com/k2-fsa/sherpa-onnx/releases/download
name=sherpa-onnx-zipformer-vi-int8-2025-04-20

target=$(cd "$(dirname "$0")/.." && pwd)/assets/speech
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

fetch() { # đường dẫn, sha256, tên file
  curl -fL --retry 3 -o "$work/$3" "$releases/$1"
  echo "$2  $work/$3" | shasum -a 256 -c -
}

fetch "asr-models/$name.tar.bz2" \
  48d0fdc9b3515eb9b00c4dfec2883207ee5ebe5c95b1959e7afce87fc3391938 model.tar.bz2
fetch asr-models/silero_vad.onnx \
  9e2449e1087496d8d4caba907f23e0bd3f78d91fa552479bb9c23ac09cbb1fd6 vad.onnx
fetch speaker-recongition-models/3dspeaker_speech_campplus_sv_zh_en_16k-common_advanced.onnx \
  53cab20ba8f2eb2f6e2d89ecc18e88ef3222169b61b4419cbc13666744a4574b speaker.onnx

tar xjf "$work/model.tar.bz2" -C "$work"

cp "$work/$name/encoder-epoch-12-avg-8.int8.onnx" "$target/encoder.int8.onnx"
cp "$work/$name/decoder-epoch-12-avg-8.onnx" "$target/decoder.onnx"
cp "$work/$name/joiner-epoch-12-avg-8.int8.onnx" "$target/joiner.int8.onnx"
cp "$work/vad.onnx" "$work/speaker.onnx" "$target/"
echo "Xong: $target"
