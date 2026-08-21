# platform/ — 平台層（平台組管的東西）

| 目錄 | 內容 | 怎麼起 |
|---|---|---|
| `quota.yaml` | namespace 層 ResourceQuota/LimitRange | `oc apply -n <app-ns> -f quota.yaml`（平台組做；放進 chart 會被 Argo 拒絕：`resourcequotas is forbidden`） |
| `harbor/` | Harbor v2.15.2 online installer（`prepare`、`common.sh`）＋ `harbor.lab.yml`（HTTP :8088、無 https；渲染成 `harbor.yml`） | `scripts/harbor-up.sh` |
| `jenkins/` | `Containerfile`（jenkins:lts-jdk21 ＋ plugins ＋ 下載 oc/tkn）、`casc.yaml`（JCasC：帳號、兩個 job）、`Jenkinsfile.build`／`Jenkinsfile.scale`（同 casc 內嵌的 pipeline，給人讀） | `scripts/jenkins-up.sh` |

`casc.yaml` 裡的 `__GITEA_HOST__`、`__JENKINS_ADMIN_PASSWORD__` 由 `scripts/render.sh` 依 `lab.env` 填。
