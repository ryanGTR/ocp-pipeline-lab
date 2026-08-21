# QUICKSTART — 從零到第一條綠的 pipeline

目標：**已經有 CRC 的人 15 分鐘內看到 Tekton 12/12**；完全從零約 1 小時（大部分在等 CRC 第一次啟動與拉 image）。

| 步 | 做什麼 | 指令 | 預估 |
|---|---|---|---|
| 0 | 檢查前置，缺什麼照提示補 | `make preflight` | 1 分 |
| 1 | （沒有 CRC 才做）下載 CRC＋pull secret：https://console.redhat.com/openshift/create/local（免費 Red Hat 帳號） | `crc setup && crc config set memory 16384 && crc start -p pull-secret.txt` | 20–30 分 |
| 2 | 登入叢集 | `eval $(crc oc-env) && oc login -u kubeadmin https://api.crc.testing:6443`（密碼：`crc console --credentials`） | 1 分 |
| 3 | （沒裝才做）OpenShift Pipelines operator | `make crc-pipelines` | 3–5 分 |
| 4 | 設定檔 | `cp lab.env.example lab.env`（通常不用改） | 1 分 |
| 5 | 起 Gitea、Harbor、叢集物件、Jenkins | `make up` | 5–10 分（首次拉 image） |
| 6 | 第一條 pipeline | `make build` | 4–8 分（首次要拉 1 GB 的 `ibmcloud-dev` tools image） |
| 7 | 看結果 | `make check`，再開 [docs/entry-points.md](docs/entry-points.md) 的四個入口 | — |

然後照 [README](README.md) 的三題驗收玩：

```bash
make build PUNCH=CRQ123                     # 故意填錯：Jenkins 第一個 stage 就擋
make build PUNCH=CRQ000000000200            # 正確：Jenkins 綠 = Tekton 綠
make promote SRC=<git sha tag> PUNCH=CRQ000000000200   # 放行：待審區 → 手動 replication → 同 digest
```

## 壞掉怎麼辦

- 任何一步都能重跑（`make gitea|harbor|ocp|jenkins` 各自冪等）。
- 換了網路、IP 變了：`make ocp jenkins`。
- 重開機：`crc start && podman start gitea jenkins && (cd platform/harbor && podman-compose -p harbor up -d)`。
- 想全部砍掉重來：`make clean`（容器）＋ `rm -rf ~/harbor-data ~/jenkins-home`（資料）＋ `oc delete ns tpipeline demo-node-dev`。
- 卡住先看 [docs/pitfalls.md](docs/pitfalls.md)，21 個坑都有解法。

## 給帶課的人

- 先在自己機器跑完一遍，把 `make check` 的入口表投影出來，學員照著開。
- 一台 CRC 給一組人共用也行：入口都是 HTTP，把 `lab.env` 的 `LAB_IP` 換成那台機器的 IP，學員從瀏覽器連 Jenkins/Harbor/Gitea/console 即可；`make build` 的 punch_no 用不同 CRQ 區分組別。
