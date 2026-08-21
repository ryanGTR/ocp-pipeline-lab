#!/usr/bin/env bash
# 前置檢查：缺什麼、怎麼補，一次列完。有 ✗（blocker）就 exit 1；△ 是警告。
# 不需要 lab.env 也能跑（有的話會順便檢查 LAB_IP）。
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"; cd "$ROOT"
[ -x "$HOME/.crc/bin/oc/oc" ] && export PATH="$HOME/.crc/bin/oc:$PATH"
export KUBECONFIG="${KUBECONFIG:-$HOME/.crc/machines/crc/kubeconfig}"
FAIL=0; WARN=0
ok()   { printf '  ✓ %-26s %s\n' "$1" "${2:-}"; }
bad()  { printf '  ✗ %-26s %s\n    → %s\n' "$1" "$2" "$3"; FAIL=$((FAIL+1)); }
warn() { printf '  △ %-26s %s\n    → %s\n' "$1" "$2" "$3"; WARN=$((WARN+1)); }

echo "== 指令 =="
for c in crc podman podman-compose skopeo curl git make python3; do
  if command -v "$c" >/dev/null 2>&1; then ok "$c" "$(command -v "$c")"; else
    case $c in
      crc) bad crc 缺 "https://console.redhat.com/openshift/create/local 下載（需 Red Hat 帳號，免費）；放進 PATH" ;;
      podman-compose) bad podman-compose 缺 "pacman -S podman-compose / dnf install podman-compose / pip install podman-compose" ;;
      *) bad "$c" 缺 "用套件管理器裝" ;;
    esac
  fi
done
if python3 -c 'import yaml' 2>/dev/null; then ok "python3 PyYAML"; else bad "python3 PyYAML" 缺 "pacman -S python-yaml / dnf install python3-pyyaml / pip install pyyaml（harbor-up 改 compose 用）"; fi
if command -v oc >/dev/null 2>&1; then ok oc "$(command -v oc)"; else bad oc 缺 "eval \$(crc oc-env)，或 crc 還沒 setup 過"; fi

echo "== 主機資源 =="
RAM=$(free -g | awk '/Mem/{print $2}'); DISK=$(df -BG --output=avail "$HOME" | tail -1 | tr -dc 0-9)
[ "$RAM" -ge 20 ] && ok "RAM ${RAM}G" || warn "RAM ${RAM}G" "少於 20G" "CRC 要 12G 以上、Harbor+Jenkins 約 3G；crc config set memory 12288 可壓低"
[ "$DISK" -ge 60 ] && ok "磁碟可用 ${DISK}G" || warn "磁碟可用 ${DISK}G" "少於 60G" "CRC 約 35G + image 快取 + Harbor 資料"
if [ -z "${LAB_IP:-}" ] && [ -f lab.env ]; then LAB_IP=$(grep -E '^LAB_IP=' lab.env | cut -d= -f2); fi
IP=${LAB_IP:-$(ip route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src") print $(i+1)}' | head -1)}
[ -n "$IP" ] && ok "LAB_IP" "$IP（CRC VM 會用這個 IP 連 Harbor/Gitea）" || bad "LAB_IP" "偵測不到對外 IP" "lab.env 填 LAB_IP=<主機網卡 IP>"

echo "== 連接埠（已是本 lab 的容器就算 OK）=="
for p in 3000:gitea 8088:nginx 8080:jenkins; do   # nginx = Harbor 的 proxy 容器
  port=${p%%:*}; name=${p##*:}
  if ss -ltn 2>/dev/null | awk '{print $4}' | grep -qE "[:.]$port\$"; then
    if podman ps --format '{{.Names}}' 2>/dev/null | grep -qx "$name"; then ok "port $port" "已被本 lab 的 $name 佔用（可重跑）"; else warn "port $port" "被別的程式佔用" "停掉它，或改 lab.env 的 port（Jenkins 固定 8080）"; fi
  else ok "port $port" 空閒; fi
done

echo "== CRC / OpenShift =="
if command -v crc >/dev/null 2>&1; then
  ST=$(crc status 2>/dev/null | awk '/OpenShift:/{print $2}')
  if [ "$ST" = Running ]; then ok "crc" "OpenShift Running"; else bad "crc" "OpenShift 不是 Running（$ST）" "第一次：crc setup && crc config set memory 16384 && crc start -p pull-secret.txt（20–30 分）；之後：crc start"; fi
fi
if oc whoami >/dev/null 2>&1; then
  ok "oc login" "$(oc whoami) @ $(oc whoami --show-server)"
  if oc auth can-i '*' '*' >/dev/null 2>&1; then ok "cluster-admin" "ocp-setup 要 patch 叢集的 insecureRegistries"; else bad "cluster-admin" "目前帳號不是" "oc login -u kubeadmin -p \$(crc console --credentials | sed -n \"s/.*-p \\([^ ]*\\).*/\\1/p\" | tail -1) https://api.crc.testing:6443"; fi
else
  bad "oc login" "沒登入" "eval \$(crc oc-env) && oc login -u kubeadmin https://api.crc.testing:6443（密碼：crc console --credentials）"
fi
if oc get crd pipelines.tekton.dev >/dev/null 2>&1; then
  ok "OpenShift Pipelines" "$(oc get csv -n openshift-operators -o jsonpath='{range .items[?(@.spec.displayName=="Red Hat OpenShift Pipelines")]}{.spec.version}{end}' 2>/dev/null)"
else
  bad "OpenShift Pipelines" "operator 沒裝（沒有 Tekton CRD）" "make crc-pipelines（約 3–5 分）"
fi

echo
if [ "$FAIL" -gt 0 ]; then echo "✗ $FAIL 個 blocker、△ $WARN 個警告：先照 → 補，再跑 make up"; exit 1; fi
echo "✓ 前置齊全（△ $WARN 個警告）。下一步：cp lab.env.example lab.env && make up"
