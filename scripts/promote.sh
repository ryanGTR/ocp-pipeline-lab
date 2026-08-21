#!/usr/bin/env bash
# 放行（照參考環境的 prod 流程，全手動）：
#   1. pipeline 只能把 image 放到待審區  <project>-tmp（skopeo copy，tag = 變更單號）
#   2. 管理員在 Harbor 手動觸發 replication rule，搬進正式 project
#   3. 對 digest：三個 tag、一個 digest
# 用法：scripts/promote.sh <來源 tag（build 的 git sha 或時間戳）> <變更單號>
source "$(dirname "$0")/lib.sh"
SRC_TAG="${1:?來源 tag}"; PUNCH="${2:?變更單號}"
ROBOT_FILE="$SECRETS_DIR/harbor-robot.json"
RU=$(python3 -c 'import sys,json;print(json.load(open(sys.argv[1]))["name"])' "$ROBOT_FILE")
RP=$(python3 -c 'import sys,json;print(json.load(open(sys.argv[1]))["secret"])' "$ROBOT_FILE")
api() { curl -s -u "admin:$HARBOR_ADMIN_PASSWORD" -H 'Content-Type: application/json' "$@"; }

log "1. copy 到待審區：$HARBOR_PROJECT-tmp/$APP_NAME:$PUNCH"
skopeo copy --src-tls-verify=false --dest-tls-verify=false --src-creds "$RU:$RP" --dest-creds "$RU:$RP" \
  "docker://$HARBOR_HOST/$HARBOR_PROJECT/$APP_NAME:$SRC_TAG" "docker://$HARBOR_HOST/$HARBOR_PROJECT-tmp/$APP_NAME:$PUNCH" >/dev/null

log "2. 管理員手動觸發 replication rule"
POL="promote-$HARBOR_PROJECT-tmp-to-$HARBOR_PROJECT"
PID=$(api "$HARBOR_URL/api/v2.0/replication/policies?q=name%3D$POL" | python3 -c 'import sys,json;print(json.load(sys.stdin)[0]["id"])')
EXEC=$(api -X POST "$HARBOR_URL/api/v2.0/replication/executions" -d "{\"policy_id\":$PID}" -o /dev/null -w '%{redirect_url}')
for i in $(seq 1 60); do
  ST=$(api "$HARBOR_URL/api/v2.0/replication/executions?policy_id=$PID&page_size=1" | python3 -c 'import sys,json;print(json.load(sys.stdin)[0]["status"])')
  [ "$ST" = Succeeded ] && break; [ "$ST" = Failed ] && { echo "replication 失敗"; exit 1; }; sleep 2
done
echo "  replication：$ST"

log "3. 對 digest"
for p in "$HARBOR_PROJECT-tmp" "$HARBOR_PROJECT"; do
  api "$HARBOR_URL/api/v2.0/projects/$p/repositories/$APP_NAME/artifacts?page_size=20" | python3 -c '
import sys,json
for a in json.load(sys.stdin):
    print("  %-10s %s  tags=%s" % (sys.argv[1], a["digest"][:23], [t["name"] for t in (a.get("tags") or [])]))' "$p"
done
