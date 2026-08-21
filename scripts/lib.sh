#!/usr/bin/env bash
# 共用：載入 lab.env、推導值、渲染 __PLACEHOLDER__、等待 HTTP。
# 用法：在每個 script 開頭  source "$(dirname "$0")/lib.sh"

set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

[ -f lab.env ] || { echo "缺 lab.env：cp lab.env.example lab.env 再改"; exit 1; }
# shellcheck disable=SC1091
source lab.env

# ── 推導 ──
if [ -z "${LAB_IP:-}" ]; then
  LAB_IP=$(ip route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src") print $(i+1)}' | head -1)
  [ -n "$LAB_IP" ] || { echo "偵測不到 LAB_IP，請在 lab.env 填"; exit 1; }
fi
HARBOR_HOST="$LAB_IP:$HARBOR_PORT"
GITEA_HOST="$LAB_IP:$GITEA_PORT"
HARBOR_DATA="${HARBOR_DATA/#\$HOME/$HOME}"
JENKINS_HOME_DIR="${JENKINS_HOME_DIR/#\$HOME/$HOME}"
JENKINS_URL="http://localhost:$JENKINS_PORT"
HARBOR_URL="http://localhost:$HARBOR_PORT"
GITEA_URL="http://localhost:$GITEA_PORT"
SECRETS_DIR="$ROOT/.secrets"; mkdir -p "$SECRETS_DIR"
export LAB_IP HARBOR_HOST GITEA_HOST HARBOR_DATA JENKINS_HOME_DIR

# oc：CRC 的 oc 不在 PATH 時自動補
if ! command -v oc >/dev/null 2>&1 && [ -x "$HOME/.crc/bin/oc/oc" ]; then
  export PATH="$HOME/.crc/bin/oc:$PATH"
fi
export KUBECONFIG="${KUBECONFIG:-$HOME/.crc/machines/crc/kubeconfig}"

# docker 指令：Harbor 的 prepare 要 docker，rootless 用 podman 頂
if ! command -v docker >/dev/null 2>&1; then
  mkdir -p "$ROOT/.secrets/bin"; ln -sf "$(command -v podman)" "$ROOT/.secrets/bin/docker"
  export PATH="$ROOT/.secrets/bin:$PATH"
fi

# ── 渲染：把 __X__ 換成值，輸出到 rendered/（保留相對路徑）──
render_file() {  # render_file <src> <dst>
  mkdir -p "$(dirname "$2")"
  sed -e "s|__HARBOR_HOST__|$HARBOR_HOST|g" -e "s|__GITEA_HOST__|$GITEA_HOST|g" \
      -e "s|__REGISTRY_HOST__|$HARBOR_HOST|g" -e "s|__LAB_IP__|$LAB_IP|g" \
      -e "s|__HARBOR_DATA__|$HARBOR_DATA|g" -e "s|__GITEA_USER__|$GITEA_USER|g" \
      -e "s|__JENKINS_ADMIN_PASSWORD__|$JENKINS_ADMIN_PASSWORD|g" \
      -e "s|__HARBOR_ADMIN_PASSWORD__|$HARBOR_ADMIN_PASSWORD|g" "$1" > "$2"
}
render_all() {
  rm -rf rendered; mkdir -p rendered
  while IFS= read -r -d '' f; do render_file "$f" "rendered/$f"; done \
    < <(find tekton platform/jenkins -type f -print0)
  render_file platform/harbor/harbor.lab.yml platform/harbor/harbor.yml
  if grep -rl '__[A-Z_]*__' rendered platform/harbor/harbor.yml; then
    echo "還有沒換到的 placeholder（上面列的檔案）"; exit 1
  fi
}

wait_http() {  # wait_http <url> <expect-code> [seconds]
  local i; for i in $(seq 1 "${3:-120}"); do
    [ "$(curl -s -o /dev/null -w '%{http_code}' "$1")" = "$2" ] && return 0; sleep 2
  done; echo "等不到 $1 回 $2"; return 1
}
log() { printf '\n==> %s\n' "$*"; }
