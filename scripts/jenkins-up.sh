#!/usr/bin/env bash
# Jenkins（人工入口＋權限代理）：建 image（下載 oc/tkn）→ SA token 寫 kubeconfig → JCasC → 起容器。可重複執行。
source "$(dirname "$0")/lib.sh"
render_all >/dev/null

log "建 image localhost/lab-jenkins:lts（第一次要下載 oc、tkn、plugins，幾分鐘）"
podman build -q -t localhost/lab-jenkins:lts platform/jenkins >/dev/null

log "JENKINS_HOME：$JENKINS_HOME_DIR（kubeconfig 用 SA $PIPELINE_NS:pipeline 的 token，效期一年）"
mkdir -p "$JENKINS_HOME_DIR/casc"
TOKEN=$(oc create token pipeline -n "$PIPELINE_NS" --duration=8760h)
SERVER=$(oc whoami --show-server)
cat > "$JENKINS_HOME_DIR/kubeconfig" <<EOF
apiVersion: v1
kind: Config
clusters: [{name: lab, cluster: {server: $SERVER, insecure-skip-tls-verify: true}}]
users: [{name: pipeline, user: {token: $TOKEN}}]
contexts: [{name: lab, context: {cluster: lab, user: pipeline, namespace: $PIPELINE_NS}}]
current-context: lab
EOF
chmod 600 "$JENKINS_HOME_DIR/kubeconfig"
cp rendered/platform/jenkins/casc.yaml "$JENKINS_HOME_DIR/casc.yaml"
cp rendered/tekton/workspace-template.yaml "$JENKINS_HOME_DIR/casc/workspace-template.yaml"

log "起容器（--userns=keep-id：rootless 權限；--network=host：容器要連得到 CRC 的 api.crc.testing）"
podman rm -f jenkins >/dev/null 2>&1 || true
podman run -d --name jenkins --userns=keep-id --network=host \
  -v "$JENKINS_HOME_DIR:/var/jenkins_home:Z" localhost/lab-jenkins:lts >/dev/null
wait_http "$JENKINS_URL/login" 200 150
log "Jenkins 就緒：$JENKINS_URL（admin / $JENKINS_ADMIN_PASSWORD）；job：node_build_pipeline、scale_deployment"
