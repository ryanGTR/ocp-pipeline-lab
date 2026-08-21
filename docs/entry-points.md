# 入口與帳號

值以 `lab.env` 為準；下面是預設值。`make check` 會把實際值印一遍並做健康檢查。

| 入口 | 網址 | 帳號 | 你在這裡做什麼 |
|---|---|---|---|
| **Jenkins** | http://localhost:8080 | `admin` / `labpass123` | 唯一要操作的入口：`node_build_pipeline` › 帶參數建置；`scale_deployment` 代理 `oc scale` |
| **OCP console** | `crc console --url`（通常 https://console-openshift-console.apps-crc.testing） | `kubeadmin` / `crc console --credentials` | Project `tpipeline` › Pipelines › PipelineRuns：看哪格紅、點格 › Logs |
| **Harbor** | http://localhost:8088 | `admin` / `Harbor12345` | Projects › `demo` / `demo-tmp` › Artifacts：看 tag 與 digest；Replications：手動放行 |
| **Gitea** | http://localhost:3000 | `lab` / `labpass123` | `demo-node`（程式）；`demo-gitops`（部署宣告，看 pipeline 的 commit） |
| **app** | `oc get route demo-node -n demo-node-dev` → `https://<host>/health`（Route 是 edge TLS，走 http 會 503） | — | `{"status":"UP"}` |

## 從叢集看主機

CRC 的 VM 連不到 `localhost`，所以 pipeline 裡的 Harbor／Gitea 位址是 `<LAB_IP>:8088`、`<LAB_IP>:3000`（`lab.env` 的 `LAB_IP`，留空自動偵測）。
換了網路（IP 變）就重跑 `make ocp jenkins`，會重新渲染並 apply。

## 叢集內的名字

| 物件 | 名稱 | 用途 |
|---|---|---|
| namespace | `tpipeline` | pipeline、task、PipelineRun 都在這 |
| namespace | `demo-node-dev` | app 部署到這（`<service>-dev` 慣例） |
| ServiceAccount | `tpipeline:pipeline` | Pipelines operator 自動建；Tekton 跑 task 用它，Jenkins 的 kubeconfig 也用它的 token |
| RoleBinding | `pipeline-admin`@`demo-node-dev`、`jenkins-pipeline-runner`@`tpipeline` | 部署權／跑 tkn 的權 |
| Secret | `registry-access`（`REGISTRY_URL/USER/PASSWORD`） | toolkit 的 Harbor 帳密（robot） |
| Secret | `git-credentials` | toolkit clone／push gitops 用 |
| Secret | `harbor-pull`@`demo-node-dev`（linked to `default` SA） | app namespace 從 private project 拉 image 的鑰匙 |
| ConfigMap | `gitops-repo`（protocol/host/org/repo/branch/parentdir/owner） | `gitops` task 要改哪個 repo |

## 重開機之後

```bash
crc start
podman start gitea jenkins
( cd platform/harbor && podman-compose -p harbor up -d )
make check
```
