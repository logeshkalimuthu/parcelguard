#!/usr/bin/env bash
set -euo pipefail
mkdir -p dist
cp web/* dist/
cp "$(go env GOROOT)/lib/wasm/wasm_exec.js" dist/
sed 's|<script src="app.js"|<script src="wasm_exec.js"></script><script src="app.js"|' web/index.html > dist/index.html
GOOS=js GOARCH=wasm go build -trimpath -ldflags='-s -w' -o dist/pricing.wasm ./cmd/browser
