#!/usr/bin/env bash
# 裝 OpenShift Pipelines operator（Tekton）。需要 cluster-admin。可重複執行。
set -euo pipefail
[ -x "$HOME/.crc/bin/oc/oc" ] && export PATH="$HOME/.crc/bin/oc:$PATH"
export KUBECONFIG="${KUBECONFIG:-$HOME/.crc/machines/crc/kubeconfig}"
oc whoami >/dev/null || { echo "先 oc login（kubeadmin）"; exit 1; }

if oc get crd pipelines.tekton.dev >/dev/null 2>&1; then
  echo "已安裝：$(oc get csv -n openshift-operators -o jsonpath='{range .items[?(@.spec.displayName=="Red Hat OpenShift Pipelines")]}{.metadata.name}{end}')"; exit 0
fi
echo "==> Subscription openshift-pipelines-operator-rh（channel latest, redhat-operators）"
oc apply -f - <<'EOF'
apiVersion: operators.coreos.com/v1alpha1
kind: Subscription
metadata:
  name: openshift-pipelines-operator-rh
  namespace: openshift-operators
spec:
  channel: latest
  name: openshift-pipelines-operator-rh
  source: redhat-operators
  sourceNamespace: openshift-marketplace
  installPlanApproval: Automatic
EOF
echo "==> 等 CSV Succeeded 與 Tekton CRD（約 3–5 分）"
for i in $(seq 1 120); do
  CSV=$(oc get sub openshift-pipelines-operator-rh -n openshift-operators -o jsonpath='{.status.installedCSV}' 2>/dev/null || true)
  if [ -n "$CSV" ] && [ "$(oc get csv "$CSV" -n openshift-operators -o jsonpath='{.status.phase}' 2>/dev/null)" = Succeeded ] \
     && oc get crd pipelines.tekton.dev >/dev/null 2>&1; then echo "✓ $CSV"; exit 0; fi
  sleep 5
done
echo "逾時：oc get sub,csv -n openshift-operators 看狀態"; exit 1
