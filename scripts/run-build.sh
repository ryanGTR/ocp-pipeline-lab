#!/usr/bin/env bash
# 從 Jenkins 觸發一次「帶參數建置」（= 使用者在 UI 按的那顆鈕），等結果，印出 PipelineRun 與狀態。
# 用法：scripts/run-build.sh [punch_no]     例：scripts/run-build.sh CRQ000000000123
source "$(dirname "$0")/lib.sh"
PUNCH="${1:-$DEFAULT_PUNCH_NO}"
JOB=node_build_pipeline
CJ=$(mktemp)
auth=(-u "admin:$JENKINS_ADMIN_PASSWORD")

# CSRF crumb 要跟 session cookie 同一個 session（-c / -b 同一個 jar），否則 403
CRUMB=$(curl -s -c "$CJ" "${auth[@]}" "$JENKINS_URL/crumbIssuer/api/json" | python3 -c 'import sys,json;d=json.load(sys.stdin);print(d["crumbRequestField"]+":"+d["crumb"])')
QUEUE=$(curl -s -b "$CJ" "${auth[@]}" -H "$CRUMB" -o /dev/null -w '%{redirect_url}' -X POST "$JENKINS_URL/job/$JOB/buildWithParameters" \
  --data-urlencode service_choice="$APP_NAME" --data-urlencode csp_git="http://$GITEA_HOST/$GITEA_USER/$APP_NAME.git" \
  --data-urlencode git_revision=main --data-urlencode punch_no="$PUNCH")
log "已送出：punch_no=$PUNCH → queue $QUEUE"

NUM=""
for i in $(seq 1 60); do
  NUM=$(curl -s "${auth[@]}" "${QUEUE}api/json" | python3 -c 'import sys,json;d=json.load(sys.stdin);print(d.get("executable",{}).get("number",""))' 2>/dev/null || true)
  [ -n "$NUM" ] && break; sleep 2
done
[ -n "$NUM" ] || { echo "排隊逾時"; exit 1; }
echo "build #$NUM 開始：$JENKINS_URL/job/$JOB/$NUM/console"

RESULT=null
for i in $(seq 1 600); do
  RESULT=$(curl -s "${auth[@]}" "$JENKINS_URL/job/$JOB/$NUM/api/json" | python3 -c 'import sys,json;print(json.load(sys.stdin).get("result"))')
  [ "$RESULT" != None ] && [ "$RESULT" != null ] && break; sleep 5
done
CONSOLE=$(curl -s "${auth[@]}" "$JENKINS_URL/job/$JOB/$NUM/consoleText")
PR=$(printf '%s\n' "$CONSOLE" | sed -n 's/^PipelineRun started: //p' | head -1)
printf '\nJenkins build #%s：%s\n' "$NUM" "$RESULT"
if [ -n "$PR" ]; then
  echo "PipelineRun：$PR"
  oc get pipelinerun "$PR" -n "$PIPELINE_NS" -o custom-columns='NAME:.metadata.name,SUCCEEDED:.status.conditions[0].status,REASON:.status.conditions[0].reason,TASKS:.status.conditions[0].message' 2>/dev/null || true
else
  printf '%s\n' "$CONSOLE" | tail -5
fi
rm -f "$CJ"
[ "$RESULT" = SUCCESS ]
