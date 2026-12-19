# 米利UI套組 MiliUI Package

魔獸世界的整合 UI 套組。這個 repo **就是一份實際的 `Interface/` 資料夾** —— 改完存檔，遊戲
裡 `/reload` 就會生效，不需要另外部署。

repo 是**公開的**（github.com/MiliUIPackage/MiliUI），玩家會整包 clone 下來用。不要放個人
資料、對話記錄或任何跟套組無關的大檔。

## 分支

`master` 是唯一活著的分支 —— 正式服，玩家實際下載的版本。發佈＝push。

**agent 在工作分支上做完的修改，要主動合進 master 並 push，不用先問** —— 使用者是拉 master
進遊戲測試的，只推工作分支等於沒交件。合之前照常跑 `check-all.sh`。

**合進 master 並 push 之後，跑一次 `bash .claude/scripts/prune-merged-branches.sh`** —— 它會刪掉
已經合進 master、而且沒有 worktree 簽出中的 `claude/*` 本地分支（`git branch -d`，沒合併的刪不掉）。
自己這個 worktree 的分支 git 不准刪，會留給下一個工作階段掃掉，這是正常的。worktree 本身不要自己刪
（那是 app 在管的；堆在 `Interface/` 裡太多會拖垮 Battle.net 的權限檢查，2026-11 曾堆到 245 個）。

（`ptr-12.1` 在 2026-08-12 併回 master 之後就刪掉了；本機殘留的 `unitframes` 是
單位框架還在獨立 repo 時期的舊分支，跟 master 不同 root，已無用途。
下次改版要開工程分支再照 `ptr-<版本>` 的慣例開一條。）

## agent 資料在 `.claude/`

單一入口，全部跟著 git 走：

| 位置 | 內容 |
|---|---|
| [.claude/skills/](.claude/skills/) | 技能，會依情境自動觸發，附帶的腳本放各自的 `scripts/` |
| [.claude/notes/](.claude/notes/) | API 規則與各插件現況，索引在 [notes/README.md](.claude/notes/README.md) |
| [.claude/scripts/](.claude/scripts/) | 不屬於任何單一技能的工具：`check-all.sh`（提交前檢查，底下是 `check_lua.py`／`check_cell.py`／`check_toc.py`／`check_locales.py`／`check_skin.py`／`check_forks.py`／`run_tests.sh`，以及 `third-party-manifest.py --check`、`notes-index.py --check`）、`sync-notes.sh`（把 memory 匯出成 notes，順手重寫索引）、`sync-widgets.py`（把共用層從本體同步到各插件）、`third-party-manifest.py`（產生根目錄的 `THIRD_PARTY.md`：第三方插件的上游／版本／最近同步，`update:` 之後要重跑）、`prune-merged-branches.sh`（合併後清掉已合進 master 的 `claude/*` 分支）、`release-notes.sh`（給 `miliui-release-notes` 技能用）、`cell-pr.sh`（把 Cell 鏡像 repo 上的 PR 收進 `AddOns/Cell`）、`cell-mouse-icons.py`／`cell-target-arrow.py`（Cell 的圖示，用腳本畫） |
| [.claude/patches/](.claude/patches/) | 第三方插件本地修補的**重套腳本**（上游更新洗掉後跑一下就回來），慣例見裡面的 README |

`.claude/*.local.json` 是個人設定，不進版控。

**動任何跟 12.1 相關的程式碼之前，先看 `wow-121-migration` 技能。** 12.1 把大量 Unit／光環
API 改成 secret value，照舊寫法會直接崩潰，而且錯誤訊息不會指向真正的原因。

## AddOns/ 的構成

第三方插件和自製插件混在同一層：

- **自製**：`MiliUI`、`MiliUI_*`
- **第三方**：其餘大多是上游原封不動的插件
- **本地分支**：少數（如 `Cell`）帶有不會回上游的修改

### 改第三方插件的優先順序

1. **首選：從 MiliUI 掛勾。** `MiliUI/Fix/<插件>_<問題>.lua` 修壞掉的行為，
   `MiliUI/Enhance/<目標>_<功能>.lua` 加功能。這樣上游插件更新時修改不會被蓋掉。
2. **次選：直接改插件檔案。** 只在掛不上勾的時候這樣做（例如要註解掉某段程式）。這種修改
   在下次更新該插件時會消失，心裡要有數。

## 慣例

- **`.toc` 的 Interface 版本號不要手改**，用 `wow-toc-interface-bump` 技能的腳本。
  正式服是 6 位數、經典服是 5 位數，手改很容易把多版本相容的插件弄壞。
- **改共用層（`Libs/MiliUIWidgets/`，以及單檔 vendor 的 `MiliUIGlow`／`MiliUISnap`／`MiliUIStats`／`MiliUIDB`／`MiliUIEditMode`／`MiliUIMinimapButton`／`MiliUIMedia`／`Callbacks.lua`）只改本體那一份**，然後跑
  `python3 .claude/scripts/sync-widgets.py` 同步到各消費者（二十來份，以 `ls -d AddOns/*/Libs/MiliUIWidgets` 為準）。那是 vendor 複製不是
  函式庫，改錯地方會被下次同步蓋掉。⚠ 共用層的語系契約只有四個 key
  （`Apply`／`Okay`／`Cancel`／`Can't change settings during combat`），**不要擴充** ——
  用 AceLocale ＋ token key 的那三支會當場洗版。
- **自製材質的命名照 [project-miliui-media-naming](.claude/notes/project-miliui-media-naming.md)**：LibSharedMedia 登記名
  `MiliUI <英文名>` 永遠不翻（它是存檔值），中文客戶端的下拉顯示 `米利UI: <譯名>`（繁簡各一份），而且排在下拉最上面。
  名冊與譯名**只有一份**在 `MiliUI/Libs/MiliUIMedia/`——新材質加在那裡再跑 `sync-widgets.py`，不要寫進各插件的語系檔。
  **材質下拉的選單本身要看得到材質**（照 Cell 的樣式：每一列鋪那張圖）：清單一律用
  `ns.MiliMedia.TextureItems(list, always, nil, 解析函式)` 拿，第四個參數（存檔值 → 圖檔路徑）不要省，共用層的下拉會自己畫。
- **畫 1px 邊框、分隔線、髮絲線照 [wow-1px-border-rules](.claude/notes/wow-1px-border-rules.md)**：粗細走 `P.Pixel`、
  顯示時才換算、自己建的貼圖過 `P.NoSnap`。漏一條就是「某些玩家邊框不見／變 2px」，而裝著 Cell 的我們自己看不到。
- **改完跑一次 `bash .claude/scripts/check-all.sh`**（語法、可疑的全域寫入、Cell 的 local／upvalue
  上限、TOC 載入清單與 Interface 版本、語系缺鍵／格式符、共用層有沒有漂移、Skin 契約、
  `MiliUI_CooldownManager` 的離線測試、第三方插件的本地修補有沒有被上游更新洗掉、`THIRD_PARTY.md` 與筆記自動索引有沒有過期、`.claude/notes` 有沒有落後 memory）。
  遊戲裡沒有測試可跑，這幾樣都是「不報錯但會壞」的類型。同一批腳本由
  [.github/workflows/checks.yml](.github/workflows/checks.yml) 在 push 時再跑一次。
- **Cell 對外的 repo 是鏡像**（github.com/MiliChang/Cell-Fan-Update）：`AddOns/Cell` 的 commit 與 `Cell-r*` tag 由
  [.github/workflows/cell-mirror.yml](.github/workflows/cell-mirror.yml) 單向鏡射過去，那邊不直接改。那邊的 PR 用
  `bash .claude/scripts/cell-pr.sh <編號>` 收進這裡，細節見 [project-cell-fan-update-mirror](.claude/notes/project-cell-fan-update-mirror.md)。
- **commit 訊息**：`feat:` / `fix:` / `update:` / `chore:` 開頭，後面接中文或英文簡述，
  通常點名插件（例：`fix: Platynator 翻譯`、`update: Cell`）。
- **回報用語**：使用者用繁體中文，回覆也用繁體中文。
