#!/usr/bin/env bash
# OpenShift 側：namespace、SA 權限、secret/configmap、Tekton task 與 pipeline。可重複執行（全用 apply）。
# 需要：已 oc login 成 cluster-admin（CRC：crc console --credentials 的 kubeadmin）、OpenShift Pipelines operator 已裝。
source "$(dirname "$0")/lib.sh"
render_all >/dev/null
ROBOT_FILE="$SECRETS_DIR/harbor-robot.json"
[ -s "$ROBOT_FILE" ] || { echo "缺 $ROBOT_FILE：先跑 scripts/harbor-up.sh"; exit 1; }
ROBOT_USER=$(python3 -c 'import sys,json;print(json.load(open(sys.argv[1]))["name"])' "$ROBOT_FILE")
ROBOT_PASS=$(python3 -c 'import sys,json;print(json.load(open(sys.argv[1]))["secret"])' "$ROBOT_FILE")

log "叢集信任 HTTP Harbor：$HARBOR_HOST"
oc patch image.config.openshift.io/cluster --type=merge -p "{\"spec\":{\"registrySources\":{\"insecureRegistries\":[\"$HARBOR_HOST\"]}}}" >/dev/null

log "namespace：$PIPELINE_NS（pipeline）、$APP_NS（app）"
for ns in "$PIPELINE_NS" "$APP_NS"; do oc get ns "$ns" >/dev/null 2>&1 || oc create ns "$ns" >/dev/null; done
for i in $(seq 1 30); do oc get sa pipeline -n "$PIPELINE_NS" >/dev/null 2>&1 && break; sleep 2; done
oc get sa pipeline -n "$PIPELINE_NS" >/dev/null || { echo "SA pipeline 沒出現：OpenShift Pipelines operator 裝了嗎？"; exit 1; }

log "權限：SA $PIPELINE_NS:pipeline → admin@$APP_NS（部署）、edit@$PIPELINE_NS（Jenkins 用同一個 SA 跑 tkn）"
oc create rolebinding pipeline-admin --clusterrole=admin --serviceaccount="$PIPELINE_NS:pipeline" -n "$APP_NS" --dry-run=client -o yaml | oc apply -f - >/dev/null
oc create rolebinding jenkins-pipeline-runner --clusterrole=edit --serviceaccount="$PIPELINE_NS:pipeline" -n "$PIPELINE_NS" --dry-run=client -o yaml | oc apply -f - >/dev/null

log "secret / configmap（照 IBM toolkit 的名字）"
oc create secret generic registry-access -n "$PIPELINE_NS" \
  --from-literal=REGISTRY_URL="$HARBOR_HOST" --from-literal=REGISTRY_USER="$ROBOT_USER" --from-literal=REGISTRY_PASSWORD="$ROBOT_PASS" \
  --dry-run=client -o yaml | oc apply -f - >/dev/null
oc create secret generic git-credentials -n "$PIPELINE_NS" \
  --from-literal=username="$GITEA_USER" --from-literal=password="$GITEA_PASSWORD" --dry-run=client -o yaml | oc apply -f - >/dev/null
oc create configmap gitops-repo -n "$PIPELINE_NS" \
  --from-literal=protocol=http --from-literal=host="$GITEA_HOST" --from-literal=org="$GITEA_USER" --from-literal=repo=demo-gitops \
  --from-literal=branch=main --from-literal=parentdir="$GITOPS_PARENTDIR" --from-literal=owner=gitops_cd \
  --dry-run=client -o yaml | oc apply -f - >/dev/null
# app namespace 拉 private project 要 pull secret（平台給的那把鑰匙）
oc create secret docker-registry harbor-pull -n "$APP_NS" --docker-server="$HARBOR_HOST" \
  --docker-username="$ROBOT_USER" --docker-password="$ROBOT_PASS" --dry-run=client -o yaml | oc apply -f - >/dev/null
oc secrets link default harbor-pull --for=pull -n "$APP_NS" 2>/dev/null || true

log "Tekton：11 個 task ＋ gate ＋ pipeline（先 server dry-run 再 apply）"
oc apply -n "$PIPELINE_NS" --dry-run=server -f rendered/tekton/tasks/ -f rendered/tekton/node-pipeline.yaml >/dev/null
oc apply -n "$PIPELINE_NS" -f rendered/tekton/tasks/ -f rendered/tekton/node-pipeline.yaml
log "OCP 就緒。手動跑一次：oc create -f rendered/tekton/node-pipelinerun.yaml；正規入口是 Jenkins（scripts/run-build.sh）"
