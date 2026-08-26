# ocp-pipeline-lab

> 在一台筆電上重現「Jenkins 帶參數建置 → Tekton 11 個 task → Harbor → GitOps repo」這條企業常見的 OpenShift 交付鏈，
> 含變更單號閘門、免 privileged 的 buildah、人工放行（待審區 → 手動 replication）、digest 追溯。
> 目的是**教學與演練**：按壞了重開就好。
>
> *A laptop-sized replica of an enterprise OpenShift delivery chain — Jenkins (manual entry) → Tekton (IBM Cloud-Native Toolkit
> style, 11 tasks) → Harbor → GitOps repo — with a change-request gate, unprivileged buildah, manual promotion and digest traceability.
> Built for teaching; everything is scripted and re-runnable.*

![overview](docs/overview.png)

## 這個 lab 在教什麼

| 你按的 | 背後發生的 | 你去哪裡看 |
|---|---|---|
| Jenkins「帶參數建置」：`service_choice / csp_git / git_revision / punch_no` | Jenkins 只做一件事：組一行 `tkn pipeline start … --showlog` 丟給 OpenShift 上的 Tekton，再把 log 轉播回來 | Jenkins Console Output（**轉播**）／OCP console › PipelineRuns（**比賽現場**） |
| 變更單號 `punch_no`（`CRQ` + 12 碼） | 第 0 個 task `gate` 檢查格式；之後一路帶到 image tag | PipelineRun 的 `gate` 格 |
| — | `setup → test → dockerfile-lint → build → deploy → health → tag-release → img-release → img-scan → helm-release → gitops` | 每格的 Logs；Harbor 的 tag；gitops repo 的 commit |
| 放行（`scripts/promote.sh`） | pipeline 只能放到待審區 `demo-tmp`；管理員手動觸發 replication 搬進 `demo`；Argo 不自動 sync | Harbor › Replications；三個 tag、一個 digest |

三個「學會了」的驗收題，也是這個 lab 的設計目標：

1. 從 Jenkins 按一次 build，在 OCP console 找到 PipelineRun，說出它卡在哪個 task。
2. 在 Harbor 找到剛建的 image，說出它有幾個 tag、為什麼 digest 一樣。
3. 說出「Jenkins 綠了但沒上線」要先看哪三個地方（提示：`--showlog` 不會把 Tekton 失敗變成非零 exit code）。

## 元件與替身

| 角色 | lab 用 | 備註 |
|---|---|---|
| 叢集 | [CRC（OpenShift Local）](https://developers.redhat.com/products/openshift-local) 4.22 ＋ OpenShift Pipelines operator | 任何有 Pipelines operator 的 OCP 都可以 |
| Git | Gitea（podman，:3000） | 代替 GitLab；兩個 repo：`demo-node`（程式＋chart）、`demo-gitops`（部署宣告） |
| Registry | Harbor 2.15（podman-compose rootless，HTTP :8088） | project `demo`（正式）、`demo-tmp`（待審區）、robot `robot$pipeline`、手動 replication rule |
| 入口／權限代理 | Jenkins LTS（podman，:8080，JCasC） | job `node_build_pipeline`（tkn pipeline start）、`scale_deployment`（oc scale 代理） |
| Pipeline | Tekton；task 改自 IBM Cloud-Native Toolkit v2.7.7 `java-maven-pipeline` 的 Node 版 | 見 `tekton/`；改動列在 [NOTICE](NOTICE) |
| 範例 app | `demo-node/`：零相依 Node.js，`/health` 回 `{"status":"UP"}`，UBI minimal base，附 Helm chart | |

## 需求

- Linux 主機（實測 Arch，16 GB RAM 給 CRC、另外 4 GB 給 Harbor/Jenkins 比較舒服）
- `crc`（已 `crc start`、`oc login` 成 kubeadmin）、`podman`、`podman-compose`、`skopeo`、`curl`、`python3`（含 PyYAML）、`git`
- 主機對外網卡有一個 CRC VM 連得到的 IP（NAT 下 `127.0.0.1` 不行；`lab.env` 的 `LAB_IP`，留空自動偵測）

## 快速開始

完整步驟與時間預估在 [QUICKSTART.md](QUICKSTART.md)（有 CRC 的人 15 分鐘內看到 12/12）。

```bash
make preflight                  # 前置檢查：缺什麼、怎麼補
cp lab.env.example lab.env      # 看一眼，通常不用改
make up                         # = scripts/gitea-up.sh → harbor-up.sh → ocp-setup.sh → jenkins-up.sh → check.sh
make build                      # 從 Jenkins 觸發一次（punch_no 預設 CRQ000000000100）
make build PUNCH=CRQ123         # 故意填錯：Jenkins 第一個 stage 就擋
make promote SRC=<build 出來的 git sha tag> PUNCH=CRQ000000000200
make check                      # 入口、帳密、最近的 PipelineRun、app 的 /health
```

每支 script 都可以重複執行（已存在就跳過或 `apply`）。第一次 `make up` 要下載 Harbor/Jenkins/toolkit 的 image，
其中 `ibmcloud-dev:v2.0.4` 約 1 GB，第一次 PipelineRun 的 `gate` 會等它拉完。

入口與帳密整理在 [docs/entry-points.md](docs/entry-points.md)。

## 一次 build 會發生什麼

```
Jenkins  node_build_pipeline（驗 ^CRQ[0-9]{12}$ → tkn pipeline start node-pipeline … -s pipeline --showlog → 查 PipelineRun 狀態）
   └─ Tekton node-pipeline @ tpipeline
        gate ─ setup ─ test ─ dockerfile-lint ─ build ─ deploy ─ health ─ tag-release ─ img-release ─ img-scan ─ helm-release ─ gitops
                                               │        │                   │             │                                   │
                                               │        └ helm → demo-node-dev            │                                   └ commit demo-gitops:
                                               │                                          └ 同 digest 多一個 tag                   demo/demo-node/{Chart,requirements,values}.yaml
                                               └ buildah（SETFCAP + vfs，免 privileged）→ Harbor demo/demo-node:<git sha>
```

| # | task | 做什麼 | 成功看到 | 常見失敗 |
|---|---|---|---|---|
| 0 | `gate` | 檢查 `punch-no` 格式 | `punch-no OK` | 不是 CRQ＋12 碼 |
| 1 | `setup` | clone、算 image 名稱 | `results.image-url=…` | repo／branch 錯 |
| 2 | `test` | `npm test`（toolkit 的 `ibm-nodejs-test`） | 測試框架的 pass | 測試沒過 |
| 3 | `dockerfile-lint` | hadolint | 沒有 warning | base image 沒釘版本（DL3006） |
| 4 | `build` | buildah 建＋推 Harbor | `COMMIT … pushed` | Dockerfile 錯；推不上 Harbor |
| 5 | `deploy` | `helm template \| oc apply` 到 app namespace | `rollout … successfully` | SA 沒權限；沒 pull secret（`ImagePullBackOff`） |
| 6 | `health` | 打 Route 的 `/health` | `HTTP 200` | 沒回 200；Route 沒通 |
| 7 | `tag-release` | 決定版本號：有 `punch-no` 用它，否則時間戳 | `tag 2026…` | 少傳參數 |
| 8 | `img-release` | skopeo 再打一個 tag | 同 digest 多一個 tag | Harbor 帳密；目標 project 不存在 |
| 9 | `img-scan` | trivy | `CRITICAL … not found` | 有 CRITICAL |
| 10 | `helm-release` | 打包 chart | `helm-url=…` | chart repo 憑證 |
| 11 | `gitops` | 改 gitops repo、commit | `Updates demo-node to <版本>` | gitops repo 權限 |

## 目錄

```
QUICKSTART.md        從零到第一條綠的 pipeline，每步預估時間
lab.env.example      所有可調的值（IP、port、帳密、namespace）；複製成 lab.env
Makefile             入口總表（make help）
scripts/             preflight / crc-pipelines / gitea-up / harbor-up / ocp-setup / jenkins-up / run-build / promote / check / render
tekton/
  node-pipeline.yaml        pipeline（gate + 11 task）
  node-pipelinerun.yaml     手動跑一次的範本
  workspace-template.yaml   tkn -w 用的 PVC 範本
  tasks/                    lab-*（改自 ibm-*）＋ ibm-nodejs-test 原版
platform/
  harbor/              Harbor online installer（prepare/common.sh）＋ harbor.lab.yml（渲染成 harbor.yml）
  jenkins/             Containerfile（下載 oc/tkn）、casc.yaml（JCasC＋兩個 job）、Jenkinsfile.*（同 casc 內嵌版，給人讀）
  quota.yaml           namespace 層 ResourceQuota/LimitRange（平台組 apply，不進 chart）
demo-node/           範例 app（推進 Gitea 當 pipeline 的輸入）
demo-gitops/         gitops repo 種子
build/ charts/ services/ scripts/freeze-deps.sh   Part A：離線相依（見下）
docs/                entry-points.md、pitfalls.md、overview.svg
```

`tekton/` 與 `platform/` 裡的 `__HARBOR_HOST__` 之類是 placeholder，`scripts/render.sh` 依 `lab.env` 渲染到 `rendered/`（不進 git）；
要看最後 apply 的 YAML 就看那裡。

## Part A：離線相依（另一條線，可獨立用）

企業內網常沒有 npm／PyPI。`build/Dockerfile.*` 示範兩條路：**UBI base ＋ vendor 進來的 wheels／npm offline mirror**，
以及**自帶 runtime**（image 裡連 tar 都沒有時，把 Node／Python 可攜版解開後 COPY 進去）。

```bash
scripts/freeze-deps.sh      # 在 UBI 容器裡把 services/ 的相依下載到 vendor/（不進 git）
scripts/fetch-runtime.sh && scripts/unpack-runtime.sh   # 自帶 runtime 路線
podman build -f build/Dockerfile.web -t web:offline .
```

`services/`（api：FastAPI；web：Express）與 `charts/app` 是這條線的範例，與 Part B 的 `demo-node` 無關。
這條線本次整理時**沒有重跑**，以原始實驗紀錄為準。

## 踩過的坑

二十一個真的踩過、每個都會讓你多花半天的坑（rootless Harbor、JCasC、`--showlog` 假綠、toolkit 的 registry 啟發式、SCC…），整理在 [docs/pitfalls.md](docs/pitfalls.md)。

## 延伸閱讀

- [tkn pipeline start --showlog 會讓 Jenkins 永遠綠](https://ryangtr.github.io/2026/08/tkn-showlog-false-green/)
- [OpenShift 上的 Tekton buildah 不需要 privileged：SCC、SETFCAP 與 vfs](https://ryangtr.github.io/2026/08/buildah-without-privileged-on-openshift/)
- [用 CRC 在筆電上重現一條企業 OpenShift 交付鏈](https://ryangtr.github.io/2026/08/ocp-pipeline-lab-tour/)
- [儀表板全綠，四件事還是錯的：OpenShift AI 驗收實錄](https://ryangtr.github.io/2026/08/four-green-lights-that-lie/) — 同一台 lab，換成 Open Data Hub + KServe
- 全部文章：<https://ryangtr.github.io>

相關 repo：[llm-from-scratch](https://github.com/ryanGTR/llm-from-scratch)（同一套交付鏈紀律套到模型上）　·　[supply-chain-trust](https://github.com/ryanGTR/supply-chain-trust)（簽章與信任鏈的書）

## 授權

MIT（見 [LICENSE](LICENSE)）。Tekton task 改自 IBM Cloud-Native Toolkit（Apache-2.0）、Harbor installer 檔案來自 goharbor（Apache-2.0），詳見 [NOTICE](NOTICE)。
所有主機名、帳密都是 lab 用的預設值，出了自己的筆電請改 `lab.env`。
