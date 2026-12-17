#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .local
# Extract native SDK from official wheels. No Python interpreter runs inside the app.
if [[ ! -f .local/sdk/sherpa_onnx/lib/libsherpa-onnx-c-api.dylib ]]; then
  uv pip install --target .local/sdk --python 3.11 --no-deps --only-binary :all: sherpa-onnx==2.0.1 sherpa-onnx-core==2.0.1
fi
for file in LICENSE ThirdPartyNotices.txt; do
  if [[ ! -s ".local/ort-$file" ]]; then
    curl -fLsS --retry 2 "https://raw.githubusercontent.com/microsoft/onnxruntime/v1.28.2/$file" -o ".local/ort-$file"
  fi
done
shasum -a 256 -c Scripts/sdk.sha256
