#!/usr/bin/env bash
# Gitea（代替 GitLab）：起容器 → 建管理員 → 建 demo-node / demo-gitops 兩個 repo → 推種子。可重複執行。
source "$(dirname "$0")/lib.sh"

log "Gitea 容器"
if ! podman container exists gitea; then
  podman volume create gitea-data >/dev/null 2>&1 || true
  podman run -d --name gitea -p "$GITEA_PORT:3000" \
    -e USER=git -e GITEA__database__DB_TYPE=sqlite3 -e GITEA__security__INSTALL_LOCK=true \
    -e GITEA__server__ROOT_URL="http://$GITEA_HOST/" \
    -v gitea-data:/data docker.io/gitea/gitea:1 >/dev/null
else
  podman start gitea >/dev/null
fi
wait_http "$GITEA_URL/api/healthz" 200

log "管理員 $GITEA_USER"
podman exec -u git gitea gitea admin user create --admin --username "$GITEA_USER" \
  --password "$GITEA_PASSWORD" --email "$GITEA_USER@example.com" --must-change-password=false 2>&1 \
  | grep -vE 'already exists' || true

api() { curl -s -u "$GITEA_USER:$GITEA_PASSWORD" -H 'Content-Type: application/json' "$@"; }
seed_repo() {  # seed_repo <repo> <local-dir>
  local repo=$1 dir=$2
  if [ "$(api -o /dev/null -w '%{http_code}' "$GITEA_URL/api/v1/repos/$GITEA_USER/$repo")" != 200 ]; then
    api -X POST "$GITEA_URL/api/v1/user/repos" -d "{\"name\":\"$repo\",\"private\":false,\"default_branch\":\"main\"}" >/dev/null
    echo "  建 repo $repo"
  fi
  if [ "$(api "$GITEA_URL/api/v1/repos/$GITEA_USER/$repo" | python3 -c 'import sys,json;print(json.load(sys.stdin).get("empty"))')" = True ]; then
    local tmp; tmp=$(mktemp -d); cp -r "$dir/." "$tmp/"
    ( cd "$tmp" && git init -q -b main && git add -A && git -c user.name=lab -c user.email=lab@example.com commit -qm "seed $repo" \
      && git push -q "http://$GITEA_USER:$GITEA_PASSWORD@localhost:$GITEA_PORT/$GITEA_USER/$repo.git" main )
    rm -rf "$tmp"; echo "  推種子 → $repo"
  else
    echo "  $repo 已有內容，跳過"
  fi
}
log "repo"
seed_repo demo-node   demo-node
seed_repo demo-gitops demo-gitops
log "Gitea 就緒：$GITEA_URL（$GITEA_USER / $GITEA_PASSWORD）；pipeline 用 http://$GITEA_HOST/$GITEA_USER/demo-node.git"
