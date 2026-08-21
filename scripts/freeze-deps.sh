#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

echo "==> Python wheels（在 ubi9/python-312 裡下載）"
mkdir -p vendor/wheels
# --userns=keep-id: UBI 預設 UID 1001，rootless podman 下映射成主機使用者才寫得進掛載目錄
podman run --rm --userns=keep-id:uid=1001,gid=0 -v "$PWD:/work:z" -w /work \
  registry.access.redhat.com/ubi9/python-312 \
  pip download -r services/api/requirements.txt -d vendor/wheels

echo "==> Node packages（在 ubi9/nodejs-20 裡下載）"
mkdir -p vendor/npm-packages
# UBI nodejs image 只有 npm/npx（無 yarn、無 corepack），用 npx 取 yarn classic
podman run --rm --userns=keep-id:uid=1001,gid=0 -v "$PWD:/work:z" -w /work/services/web \
  registry.access.redhat.com/ubi9/nodejs-20 \
  bash -c 'mkdir -p "$NPM_CONFIG_PREFIX/lib" "$NPM_CONFIG_PREFIX/bin" \
           && npx --yes yarn@1.22.22 config set yarn-offline-mirror /work/vendor/npm-packages \
           && npx --yes yarn@1.22.22 install --no-bin-links'

echo "==> yarn 本體（斷網建置時 image 裡沒有 yarn，要 vendor 進來）"
[ -f vendor/yarn-1.22.22.tgz ] || \
  curl -fsSL -o vendor/yarn-1.22.22.tgz https://registry.npmjs.org/yarn/-/yarn-1.22.22.tgz

echo "==> 結果"
echo "  wheels : $(ls vendor/wheels | wc -l) 個, $(du -sh vendor/wheels | cut -f1)"
echo "  npm    : $(ls vendor/npm-packages | wc -l) 個, $(du -sh vendor/npm-packages | cut -f1)"
