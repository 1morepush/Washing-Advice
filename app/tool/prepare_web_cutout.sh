#!/usr/bin/env bash
# Puts what the browser needs to make cutouts on the phone into web/, before
# `flutter build web`:
#
#   web/ort/     ONNX Runtime Web, the wasm build only, at a pinned version,
#                checked against npm's published sha512 before it is used.
#   web/models/  the u2netp model, copied from the server, which ships it and
#                is where its licence and source are recorded.
#
# Neither is committed (see .gitignore): the runtime is 14 MB of someone
# else's binary, and the model already lives once in the repository. A build
# made without running this works; cutouts then go to the server, as before.
#
# Run from app/:  tool/prepare_web_cutout.sh
set -euo pipefail

cd "$(dirname "$0")/.."

version=1.30.0
integrity='sha512-q0y+JrrtukXSzsBWEMccVfqX25LRmosXHF+CaRJmg8pZClzcV7svNc4rKY3jL02Vb7QmRMDs1SigqR4CXAfKYQ=='
url="https://registry.npmjs.org/onnxruntime-web/-/onnxruntime-web-${version}.tgz"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

curl -fsSL "$url" -o "$work/ort.tgz"
actual="sha512-$(openssl dgst -sha512 -binary "$work/ort.tgz" | base64 -w0)"
if [[ "$actual" != "$integrity" ]]; then
  echo "error: onnxruntime-web $version does not match its published checksum" >&2
  exit 1
fi

mkdir -p "$work/x"
tar -xzf "$work/ort.tgz" -C "$work/x"
rm -rf web/ort
mkdir -p web/ort
for file in ort.wasm.min.js ort-wasm-simd-threaded.mjs ort-wasm-simd-threaded.wasm; do
  cp "$work/x/package/dist/$file" web/ort/
done
# The package carries no licence file; package.json says MIT.
cat > web/ort/NOTICE <<NOTICE
ONNX Runtime Web $version (https://github.com/microsoft/onnxruntime)
Copyright (c) Microsoft Corporation. Licensed under the MIT License.
NOTICE

mkdir -p web/models
cp ../server/app/services/images/models/u2netp.onnx web/models/u2netp.onnx

echo "web/ort: onnxruntime-web $version; web/models: u2netp.onnx"
