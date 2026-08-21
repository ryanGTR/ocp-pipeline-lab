# 踩過的坑

每一條都是實際撞到、查出原因、寫進 scripts 的。分三組：平台容器、Jenkins、Tekton／toolkit。

## Harbor（podman rootless）

1. **`prepare` 直接 statfs 失敗** — podman 不會幫你建 bind-mount 來源目錄；先 `mkdir -p common/config <HARBOR_DATA>`。
2. **`log` service 起不來** — compose 要掛 `/var/log/harbor`（root 路徑）且其他服務用 `syslog` driver。rootless 下刪掉 `log` service、`depends_on` 裡的 `log`、所有 `logging:` 區塊（`scripts/harbor-up.sh` 用 PyYAML 處理）。
3. **Harbor 的 registry 容器也叫 `registry`** — 會頂掉你原本跑的 `registry:2`。
4. **project 是 private，app namespace 拉不到 image（`ImagePullBackOff`）** — build 推得上去是 robot 的事，**拉**是 app namespace 的事：`oc create secret docker-registry harbor-pull` ＋ `oc secrets link default harbor-pull --for=pull`。真實環境這把鑰匙通常是平台組建 namespace 時給的。

## Jenkins（容器）

5. **`Permission denied` on JENKINS_HOME** — rootless 下容器 uid 1000 ≠ 主機使用者 → `--userns=keep-id`。
6. **JCasC `jobs:` 裡 `readFileFromWorkspace()` NPE、Jenkins 起不來** — 沒有 workspace 可讀。Jenkinsfile 內嵌進 job-dsl 的 `script('''…''')`（Groovy 三引號內 `\` 仍是跳脫，tkn 指令寫成一行）。
7. **容器內 `api.crc.testing` 解成 127.0.0.1** — CRC API 只綁主機 loopback → `--network=host`。
8. **REST 觸發 403** — CSRF crumb 要跟 session cookie **同一個 session**（`curl -c/-b` 同一個 jar）；URL 含 `[]` 要 `curl -g`。
9. **`tkn pipeline start` 在 Jenkins 裡 `Error: EOF`** — 沒給的 optional 參數會**互動式詢問**，Jenkins 沒 TTY。所有參數明傳，再加 `--use-param-defaults` 保險。
10. **`--showlog` 假綠（最重要，真實環境也會中）** — `tkn pipeline start --showlog` **不會把 PipelineRun 失敗轉成非零 exit code**，Jenkins 永遠綠。修法：從輸出抓 `PipelineRun started: <name>`，再 `oc get pr <name> -o jsonpath='{.status.conditions[0].status}'` 自己判。`awk '{print $3}'` 在 Groovy 字串裡 `$3` 會被吃掉，用 `sed -n 's/^PipelineRun started: //p'`。

## Tekton／IBM toolkit

11. **`PodAdmissionFailed`** — 上游 `ibm-build-tag-push`、`ibm-img-release`、`ibm-img-scan` 都是 `securityContext.privileged: true`，一般 SA 沒 privileged SCC。build 改 `capabilities.add: [SETFCAP]` ＋ `STORAGE_DRIVER=vfs`（pod 會落在 `pipelines-scc`）；skopeo 兩個 task 的 privileged 根本不需要，拿掉。
12. **`buildah login` 對 HTTP／自簽 Harbor：`server gave HTTP response to HTTPS client`** — toolkit 的 `setup-docker-auth` step 沒帶 `--tls-verify`（`TLSVERIFY` 參數只給 bud/push）。shim 補上。
13. **`img-release`／`img-scan` 匿名拉 private project → unauthorized** — toolkit 有個啟發式：registry host 含 `:`（有 port）就當成 OpenShift 內建 registry、不帶帳密。有 port 的 Harbor 會中；shim 拿掉這段。
14. **`img-release` 推到不存在的 project** — 上游預設 release namespace = pipeline 的 namespace（`tpipeline/`）。shim 的 setup 改成 = `image-namespace`。
15. **`tag-release` 的 `npm i -g release-it` 要 Node 20** — toolkit 的 `js-image` 是 Node 16 → ESM 語法錯。shim 改成：有 `punch-no` 用它當 tag，否則時間戳。
16. **`helm-release` 沒 Artifactory 就不輸出 `helm-url` → `gitops` 的輸入解不開（`PipelineValidationFailed`）** — shim 給一個佔位 `helm-url`。
17. **`URL using bad/illegal format`** — `git-url` 已含帳密，setup 又把 `git-credentials` 塞一次。做法：**git-url 不帶帳密，靠 secret**。
18. **hadolint DL3006** — `FROM ubi9/nodejs-20-minimal` 沒釘版本。這是正確的擋法，釘 `@sha256:` digest。
19. **RoleBinding 綁錯 SA** — `oc create rolebinding … -z pipeline -n demo-node-dev` 綁到的是 `demo-node-dev:pipeline`，不是 `tpipeline:pipeline`。要 `--serviceaccount=tpipeline:pipeline`。
20. **`ibm-nodejs-test` 只認 repo 根目錄的 `package.json`** — `app-source-folder` 對它無效，範例 app 放在 repo 根。
21. **CRC console › PipelineRun › Logs 分頁整頁炸 `reading 'metadata'`**（12 個 task 的 run；1 個 task 的正常）— 改看 TaskRun 自己的 Logs 分頁，或 `tkn pr logs`。
