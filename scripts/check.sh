#!/usr/bin/env bash
# 健康檢查＋入口總表。
source "$(dirname "$0")/lib.sh"
ok() { printf '  %-8s %-38s %s\n' "$1" "$2" "$3"; }
st() { curl -s -o /dev/null -w '%{http_code}' "$1"; }

log "入口（本機）"
ok "Gitea"   "$GITEA_URL"                               "$( [ "$(st "$GITEA_URL/api/healthz")" = 200 ] && echo "✓ $GITEA_USER / $GITEA_PASSWORD" || echo "✗")"
ok "Harbor"  "$HARBOR_URL"                              "$( curl -s "$HARBOR_URL/api/v2.0/health" | grep -q healthy && echo "✓ admin / $HARBOR_ADMIN_PASSWORD" || echo "✗")"
ok "Jenkins" "$JENKINS_URL"                             "$( [ "$(st "$JENKINS_URL/login")" = 200 ] && echo "✓ admin / $JENKINS_ADMIN_PASSWORD" || echo "✗")"
ok "OCP"     "$(oc whoami --show-console 2>/dev/null)"  "$( oc whoami >/dev/null 2>&1 && echo "✓ $(oc whoami)（CRC：crc console --credentials）" || echo "✗ 沒登入")"

log "叢集內"
printf '  tasks@%s: %s\n' "$PIPELINE_NS" "$(oc get task -n "$PIPELINE_NS" -o name 2>/dev/null | wc -l)"
printf '  pipeline: %s\n' "$(oc get pipeline node-pipeline -n "$PIPELINE_NS" -o name 2>/dev/null || echo 無)"
printf '  最近 PipelineRun:\n'; oc get pipelinerun -n "$PIPELINE_NS" --sort-by=.metadata.creationTimestamp 2>/dev/null | tail -3 | sed 's/^/    /'
R=$(oc get route "$APP_NAME" -n "$APP_NS" -o jsonpath='{.spec.host}' 2>/dev/null || true)
[ -n "$R" ] && printf '  app /health: %s → %s\n' "https://$R/health" "$(curl -sk -m 5 -w ' [HTTP %{http_code}]' "https://$R/health" | tr -d '\n' | head -c 120)"

log "從叢集看主機：Harbor=$HARBOR_HOST  Gitea=$GITEA_HOST"
