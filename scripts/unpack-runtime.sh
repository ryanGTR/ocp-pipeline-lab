#!/usr/bin/env bash
# 自帶 runtime 路線（offline-design §4.4）的前置步驟：
# 原生 minimal image 裡連 tar/gzip 都沒有（實測 ubi9-minimal），
# 所以解壓要在擺渡前的環境做，image 端只 COPY 解開的目錄。
set -euo pipefail
cd "$(dirname "$0")/.."

DEST=vendor/runtime/unpacked
mkdir -p "$DEST"

echo "==> Node.js"
[ -d "$DEST/node" ] || {
	tar -xJf vendor/runtime/node-v20.19.0-linux-x64.tar.xz -C "$DEST"
	mv "$DEST/node-v20.19.0-linux-x64" "$DEST/node"
}

echo "==> Python (python-build-standalone install_only)"
[ -d "$DEST/python" ] || \
	tar -xzf vendor/runtime/cpython-3.12.10-x86_64.tar.gz -C "$DEST"
	# 解出來的頂層目錄就叫 python/

echo "==> 結果"
du -sh "$DEST"/node "$DEST"/python
