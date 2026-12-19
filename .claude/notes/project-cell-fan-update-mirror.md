---
name: project-cell-fan-update-mirror
description: Cell 的公開鏡像 repo（MiliChang/Cell-Fan-Update）——套組的 AddOns/Cell 單向鏡射過去的機制、發版 tag 與 Release、那邊的 PR 怎麼收回套組、不能做的事
metadata:
  node_type: memory
  type: project
  originSessionId: a15594d5-fb5d-4ab3-9aa0-805defcdac08
  modified: 2026-12-19T17:27:04.273Z
---

2026-12-20 建立。Cell 修改版對外的 GitHub repo 是 **https://github.com/MiliChang/Cell-Fan-Update**，
內容由套組 repo 的 GitHub Actions **單向鏡射**過去，套組的 `AddOns/Cell` 是唯一的來源。
（舊的 `MiliChang/Cell_for_MiliUI`／`~/Projects/Cell_for_MiliUI` 是一版一個快照的做法，停在 r291／r305，已不用。）

## 機制

- `.github/workflows/cell-mirror.yml`：master 上動到 `AddOns/Cell/**` 的 push、`Cell-r*` tag、手動觸發。
- `.github/scripts/cell-mirror.py`：沿 master 主線（first-parent）走，每個讓 Cell 內容改變的 commit 在鏡像產生一個
  對應 commit（訊息／作者／時間照抄，只帶 Cell 那部分，檔案放鏡像的根目錄），訊息尾端記 `MiliUI-Commit: <來源 SHA>`，
  下次從那裡接著走。合併 commit 的訊息換成被合進來、有動到 Cell 的那幾筆。結果是決定性的（重跑 SHA 相同）。
- 套組的 `Cell-r<N>_MiliUI` tag → 鏡像的 `r<N>_MiliUI`。發版管理不用改，它照常打 tag 就會過去。
- `.github/cell-mirror/release.yml` 會被放進鏡像的 `.github/workflows/release.yml`：鏡像收到 `r*` tag 時自己壓
  `Cell/` 的 zip、建 GitHub Release（說明＝上一版以來的 commit 標題）。**要改這支只改套組那一份。**
- 推送用 deploy key：私鑰在套組 repo 的 Actions secret `CELL_MIRROR_DEPLOY_KEY`，本機備份 `~/.ssh/cell_mirror_key`。

## 那邊的 PR 怎麼收

**不在 Cell-Fan-Update 按 Merge**（鏡像內容以套組為準，沒套回來的修改會在下一次鏡射被退掉）。
用 `bash .claude/scripts/cell-pr.sh <PR 編號|網址>` 先看、加 `--apply` 套進 `AddOns/Cell`（git am，保留貢獻者的作者資訊，
略過 `.github/`）。之後照平常：讀過修改（外來程式碼，12.1 秘密值照查）→ 實測 → check-all → 合進 master、push。
鏡射回去後到 GitHub **手動 Close** PR 並附上對應 commit（SHA 不同，不會自動標 Merged）。
使用者說「收這個 PR」就是走這套。

## 要知道的坑

- **為什麼不用 `git subtree split`**：這個 repo 六千多個 commit，實測拆一次 8 分鐘；現在這支增量只要幾秒，第一次補全歷史約 2 分鐘。
- **GitHub 一次收到三個以上 tag 不發 push 事件**：所以首次補上去的 48 個舊 tag（r289～r337）沒有 Release，這是預期的。
- **套組 repo 的 Actions 原本是關著的**（2026-12-20 才打開，之前 `checks.yml` 一次都沒跑過）。workflow 顯示 active 但
  沒有任何執行記錄、看不到 Actions 分頁 ⇒ 先看 Settings → Actions → General。
- `git apply`／`git am` 的 `--exclude` 比對的是**加上 `--directory` 之後**的路徑。
- 同時改了別的插件的 commit（共用層同步之類）訊息原樣過去，鏡像上會看到提到其他插件的標題，正常。
- 授權：原版 Cell 保留所有權利，見 [[project-cell-fork-license-decision]]；這個公開 repo 是使用者知情下的決定。

**未實跑**：鏡像那邊的 release workflow（要等下一次發 Cell 新版，r338）。
