#!/usr/bin/env bash
# 只做渲染：tekton/、platform/jenkins/ → rendered/；platform/harbor/harbor.lab.yml → platform/harbor/harbor.yml
source "$(dirname "$0")/lib.sh"
render_all
log "渲染完成（LAB_IP=$LAB_IP）"
find rendered -type f | sort; echo platform/harbor/harbor.yml
