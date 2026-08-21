#!/usr/bin/env bash
# Part A「自帶 runtime」路線的前置：下載 Node / Python 的可攜 runtime 到 vendor/runtime/（不進 git）。
# 之後再跑 scripts/unpack-runtime.sh 解開給 build/Dockerfile.*-native 用。
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p vendor/runtime
NODE=node-v20.19.0-linux-x64.tar.xz
PY=cpython-3.12.10+20250409-x86_64-unknown-linux-gnu-install_only.tar.gz
[ -f "vendor/runtime/$NODE" ] || curl -fL -o "vendor/runtime/$NODE" "https://nodejs.org/dist/v20.19.0/$NODE"
[ -f vendor/runtime/cpython-3.12.10-x86_64.tar.gz ] || \
  curl -fL -o vendor/runtime/cpython-3.12.10-x86_64.tar.gz "https://github.com/astral-sh/python-build-standalone/releases/download/20250409/$PY"
ls -la vendor/runtime
