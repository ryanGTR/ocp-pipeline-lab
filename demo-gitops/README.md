# demo-gitops

GitOps repo：**線上應該長什麼樣**。沒有人登進叢集改東西——pipeline 的 `gitops` task 改這裡的檔、commit，
再由 Argo CD（本 lab 未裝；真實環境 OP 手動按 Sync）套到叢集。

目錄慣例：`<parentdir>/<app>/{Chart.yaml,requirements.yaml,values.yaml}`，`parentdir` 由 `tpipeline` 的 ConfigMap `gitops-repo` 決定（預設 `demo`）。

每一筆 commit 的作者都是 pipeline，所以 `git log` 就是部署歷史。
