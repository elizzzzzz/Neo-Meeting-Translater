#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
base=https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models
name=sherpa-onnx-sense-voice-zh-en-ja-ko-yue-int8-2024-07-17
mkdir -p .local
folder=${1:-"$HOME/Library/Application Support/NeoMeetingTranslater/Models/SenseVoice"}
if [[ -e "$folder" ]]; then echo "目标文件夹已存在，未改动 $folder"; exit 1; fi
curl -fLsS --retry 3 "$base/$name.tar.bz2" -o .local/speech.tar.bz2
curl -fLsS --retry 3 "$base/silero_vad.onnx" -o .local/silero_vad.onnx
shasum -a 256 -c <<'HASH'
7d1efa2138a65b0b488df37f8b89e3d91a60676e416f515b952358d83dfd347e  .local/speech.tar.bz2
9e2449e1087496d8d4caba907f23e0bd3f78d91fa552479bb9c23ac09cbb1fd6  .local/silero_vad.onnx
HASH
mkdir -p "$folder"
tar -xjf .local/speech.tar.bz2 -C "$folder" --strip-components=1 "$name/model.int8.onnx" "$name/tokens.txt" "$name/LICENSE" "$name/README.md"
cp .local/silero_vad.onnx "$folder/"
echo "识别模型已安装到 $folder"
