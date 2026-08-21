# 入口總表：make <target>。每個 target 都是 scripts/ 裡一支可重複執行的 shell。
.PHONY: help preflight crc-pipelines render gitea harbor ocp jenkins up build promote check clean

help:
	@printf '%s\n' \
	  'make preflight 前置檢查（crc/podman/RAM/oc login/Pipelines operator），缺什麼告訴你怎麼補' \
	  'make crc-pipelines 裝 OpenShift Pipelines operator（需 cluster-admin）' \
	  'make up        一次到位：gitea → harbor → ocp → jenkins（需 lab.env、CRC 已啟動、oc 已登入 kubeadmin）' \
	  'make build     從 Jenkins 觸發一次帶參數建置（PUNCH=CRQ000000000100 可改）' \
	  'make promote   放行：SRC=<build tag> PUNCH=<CRQ…>（copy 到待審區 → 手動 replication → 對 digest）' \
	  'make check     健康檢查＋入口與帳密總表' \
	  'make render    只渲染 rendered/（看最後 apply 的 YAML 長什麼樣）' \
	  'make clean     停掉並刪除 gitea / harbor / jenkins 容器（資料目錄保留）'

preflight:     ; scripts/preflight.sh
crc-pipelines: ; scripts/crc-pipelines.sh
render:  ; scripts/render.sh
gitea:   ; scripts/gitea-up.sh
harbor:  ; scripts/harbor-up.sh
ocp:     ; scripts/ocp-setup.sh
jenkins: ; scripts/jenkins-up.sh
up: preflight gitea harbor ocp jenkins check

PUNCH ?= CRQ000000000100
build:   ; scripts/run-build.sh $(PUNCH)
promote: ; scripts/promote.sh $(SRC) $(PUNCH)
check:   ; scripts/check.sh

clean:
	-podman rm -f gitea jenkins
	-cd platform/harbor && podman-compose -p harbor down
