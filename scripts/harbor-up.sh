#!/usr/bin/env bash
# Harbor（podman rootless、HTTP）：prepare → 修 compose → up → 建 project / robot / replication rule。可重複執行。
source "$(dirname "$0")/lib.sh"
render_all >/dev/null
H="$ROOT/platform/harbor"

log "prepare（rootless 要先有 common/config 與資料目錄）"
mkdir -p "$H/common/config" "$HARBOR_DATA"
( cd "$H" && ./prepare >/dev/null )

log "修 docker-compose.yml：拿掉 log service / syslog logging（rootless 起不來）"
python3 - "$H/docker-compose.yml" <<'PY'
import sys, yaml
p = sys.argv[1]; d = yaml.safe_load(open(p))
d['services'].pop('log', None)
for s in d['services'].values():
    s.pop('logging', None)
    if isinstance(s.get('depends_on'), list): s['depends_on'] = [x for x in s['depends_on'] if x != 'log']
    elif isinstance(s.get('depends_on'), dict): s['depends_on'].pop('log', None)
yaml.safe_dump(d, open(p, 'w'), sort_keys=False)
PY

log "podman-compose up"
( cd "$H" && podman-compose -p harbor up -d >/dev/null 2>&1 )
wait_http "$HARBOR_URL/api/v2.0/health" 200 150
for i in $(seq 1 60); do
  curl -s "$HARBOR_URL/api/v2.0/health" | grep -q '"status":"healthy"' && break; sleep 3
done

api() { curl -s -u "admin:$HARBOR_ADMIN_PASSWORD" -H 'Content-Type: application/json' "$@"; }
log "project：$HARBOR_PROJECT（正式）、$HARBOR_PROJECT-tmp（待審區）"
for p in "$HARBOR_PROJECT" "$HARBOR_PROJECT-tmp"; do
  [ "$(api -o /dev/null -w '%{http_code}' "$HARBOR_URL/api/v2.0/projects/$p")" = 200 ] \
    || api -X POST "$HARBOR_URL/api/v2.0/projects" -d "{\"project_name\":\"$p\",\"metadata\":{\"public\":\"false\"}}" >/dev/null
done

log "系統級 robot：robot\$pipeline（push/pull）"
ROBOT_FILE="$SECRETS_DIR/harbor-robot.json"
RID=$(api "$HARBOR_URL/api/v2.0/robots?q=name%3Dpipeline" | python3 -c 'import sys,json;r=[x for x in json.load(sys.stdin) if x["name"]=="robot$pipeline"];print(r[0]["id"] if r else "")')
PERM='[{"kind":"project","namespace":"*","access":[{"resource":"repository","action":"push"},{"resource":"repository","action":"pull"},{"resource":"artifact","action":"read"},{"resource":"tag","action":"create"},{"resource":"tag","action":"list"}]}]'
if [ -z "$RID" ]; then
  api -X POST "$HARBOR_URL/api/v2.0/robots" -d "{\"name\":\"pipeline\",\"level\":\"system\",\"duration\":-1,\"disable\":false,\"permissions\":$PERM}" > "$ROBOT_FILE"
  echo "  建好，secret 存 $ROBOT_FILE（只會給這一次）"
elif [ ! -s "$ROBOT_FILE" ]; then
  NEW=$(python3 -c 'import secrets;print(secrets.token_urlsafe(24))')
  api -X PATCH "$HARBOR_URL/api/v2.0/robots/$RID" -d "{\"secret\":\"$NEW\"}" >/dev/null
  printf '{"name":"robot$pipeline","secret":"%s"}\n' "$NEW" > "$ROBOT_FILE"
  echo "  robot 已存在但本機沒 secret → 已重設，存 $ROBOT_FILE"
else
  echo "  已存在，沿用 $ROBOT_FILE"
fi

log "replication：endpoint self ＋ 手動規則 promote-$HARBOR_PROJECT-tmp-to-$HARBOR_PROJECT"
REG_ID=$(api "$HARBOR_URL/api/v2.0/registries?q=name%3Dself" | python3 -c 'import sys,json;r=json.load(sys.stdin);print(r[0]["id"] if r else "")')
if [ -z "$REG_ID" ]; then
  api -X POST "$HARBOR_URL/api/v2.0/registries" -d "{\"name\":\"self\",\"type\":\"harbor\",\"url\":\"http://$HARBOR_HOST\",\"insecure\":true,\"credential\":{\"type\":\"basic\",\"access_key\":\"admin\",\"access_secret\":\"$HARBOR_ADMIN_PASSWORD\"}}" >/dev/null
  REG_ID=$(api "$HARBOR_URL/api/v2.0/registries?q=name%3Dself" | python3 -c 'import sys,json;print(json.load(sys.stdin)[0]["id"])')
fi
POL="promote-$HARBOR_PROJECT-tmp-to-$HARBOR_PROJECT"
if ! api "$HARBOR_URL/api/v2.0/replication/policies?q=name%3D$POL" | grep -q "\"name\":\"$POL\""; then
  api -X POST "$HARBOR_URL/api/v2.0/replication/policies" -d "{\"name\":\"$POL\",\"dest_registry\":{\"id\":$REG_ID},\"dest_namespace\":\"$HARBOR_PROJECT\",\"dest_namespace_replace_count\":1,\"trigger\":{\"type\":\"manual\"},\"filters\":[{\"type\":\"name\",\"value\":\"$HARBOR_PROJECT-tmp/**\"}],\"enabled\":true,\"override\":true,\"deletion\":false}" >/dev/null
fi
log "Harbor 就緒：$HARBOR_URL（admin / $HARBOR_ADMIN_PASSWORD）；叢集用 $HARBOR_HOST"
