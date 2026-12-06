---
name: miliui-uf-style-workflow
description: MiliUI_UnitFrames（MUF）新增或大改「樣式」的標準流程，以及不進遊戲就能看實際排版的離線出圖工具（scripts/preview.sh：跑真的 Styles.Build／BodyBounds／Ink.Geometry，畫出樣式 × 十二種單位的對照圖、玩家框四種資源組合的光暈範圍、照實際錨定擺的整個畫面；scripts/regress.py：確認原有樣式沒被動到）。當使用者說「樣式庫再加一款」「做一個像 XX 的單位框」「參考某某 UI 的樣子」「框的版面／對齊不對」「光暈／滑鼠框框的範圍」「有能量條又有魔力的職業」「圓相／名牌凸出去撞到東西」，或要動 Core/Styles.lua 的排法、Core/UnitFrame.lua 的 BodyBounds、樣式的錨定時使用。這裡是流程與檢查清單，照順序走一遍再交件。
---

# MUF 樣式的標準流程

2026-12-01 做水墨四款（[project-miliui-uf-ink-styles](../../notes/project-miliui-uf-ink-styles.md)）時整理的。
使用者實機看了說「效果非常好」，特別點名**交件前的離線出圖**（樣式 × 單位的對照圖、照錨定擺的整個畫面）很好用 ——
那兩張圖是這套流程的核心，**每次動版面都要出圖、給使用者看、再交件**。

```
0 參考與素材 → 1 草稿讓使用者挑 → 2 寫計畫（數字寫算式＋對齊清單）→ 3 實作（子代理）
→ 4 離線出圖驗收＋回歸比對 → 5 交件（check-all、合 master、push、提醒重開遊戲）
```

## 0. 參考與素材

- **參考別人的 UI**：先查授權。拿原始碼看它的材質與疊層（GW2UI 的水墨感其實只是「框後面墊一張墨跡圖」）。
  沒有授權檔＝保留所有權利 ⇒ **只參考做法，不拿檔案**（repo 是公開的）。
- **材質**：幾何的（漸層、遮罩、圓環、圖示）用 Pillow 腳本算；有機筆觸（毛筆、潑墨）用 AI 生圖＋腳本後製
  （[feedback-organic-strokes-ai-not-procedural](../../notes/feedback-organic-strokes-ai-not-procedural.md)）。
  範例：技能 `miliui-ink-textures`（原圖在 `source/`、`build.py` 產貼圖並印出 Lua 錨點表）。
  貼圖邊緣一定要透明（不然雙線性取樣拉出直線）、壓圖走 `wow-png-shrink`。

## 1. 草稿：先給使用者挑

進程式前用 Python 畫：**三種框大小（含最小的那種）× 淺色／暗色背景**，多款並排讓使用者選
（[feedback-watermark-mock-heights](../../notes/feedback-watermark-mock-heights.md) 同一個道理）。
這一步可以自由排；**選定之後的驗收一律用第 4 步的工具**（那是跑實際程式算出來的，草稿不是）。

## 2. 寫計畫：數字寫算式，照這張清單過一遍

樣式就是 `Core/Styles/` 底下的一個 builder（一包設定值，組裝在 `Core/Styles/Assemble.lua` 的 `BUILDERS`）。`Core/Styles.lua` 檔頭有座標語意；照最新那幾款（掛牌、水墨）的寫法。

### 2.1 十二種單位各怎麼排

| 單位 | 走哪條 | 注意 |
|---|---|---|
| 玩家／目標（大框） | `XxxBig` → `BigTail` | 目標側鏡像（`TARGET_SIDE`）；框下方那疊見 2.3 |
| 專注／寵物（窄框，`NARROW`） | 同上 | 專注的施法條浮在框**上方**（`FocusCastbar`）；寵物貼在玩家框左側 |
| 隊伍 | `XxxParty` → `PartyTail` | 直排格距 `frame.spacing` 要容得下上下兩排光環 |
| 首領 | 大框目標側 → `BossFix` | 施法條在框**下方**、留 2px 縫；之後還要讓位就再修一支（例：`InkBossFix`） |
| 「某某的目標」六種 | `MiniBuild` 照主框同一款 | 沒頭像、沒施法條；**高度與條的位置照抄主框**；主框的新長相（底板、墨跡）要在這裡帶過去 |

專注用到頭像要加進 `FOCUS_NEEDS_PORTRAIT`；目標框的觀察按鈕得放左邊外側的樣式加進 `STYLE_FORCE.target` 關掉清單。

### 2.2 視覺框體：光暈、滑鼠框、選取框框什麼

三種提示都畫在 `BodyBounds`（`Core/UnitFrame.lua`）的**外面**，新樣式要明確決定每樣東西算不算框體：

- **收**：血條、能量條；**有外框而且跟條相連**的方形頭像（掛牌、橫幅、頭像方塊）；**跟條等高、排在條旁邊**的 `box` 文字（名冊）；
  開了底板就整個框架矩形；**相連（縫 ≤ 2）**的魔力小條 → 資源條（一條一條往下接）。
- **不收**：施法條（平常是藏的）、光環、團標、浮在框上的 3D 模型、凸出條外的名牌與小籤、**圓形頭像**、**墨跡／圓相這類「畫」**。
- 使用者給過的原則：光暈「框住血條、能量條之類的就夠了」。畫出來的裝飾不要撐大框體。

### 2.3 能量條＋魔力：四種資源組合都要對

只有玩家框掛「框下方那疊」（`Elements/ClassPower.lua`），它們**跟著能量條走**（`follow = "mpbar"`，`ns.FollowSpan`）：
左緣與寬＝能量條，y 從能量條底邊起算（魔力小條 `y = 2` ⇒ 壓著能量條底 2；資源條 `y = -6`）。
**魔力小條的長相也跟能量條**（`Core/UnitFrame.lua` 的 `ns.ManaBarLayout`，2026-12-01）：能量條是「1px 邊的矩形、高 ≥ 6」
就照舊（經典／精簡條／頭像卡，使用者指定不准動）；其餘變成能量條的雙胞胎——同形狀／外框／陰影／分格、不比它粗、
1px 邊的細條只壓 1、形狀與外框條改隔「血條→能量條的縫」、斜切順斜邊外挪；資源條與召喚物照它實際的底緣挪（縫維持 2）。
⇒ 新樣式只要把能量條擺對（含血條→能量條的縫），那疊自己跟上、長相自己搭好；**但光暈範圍要四種組合都驗**
（出圖的魔力小條照同一支 `ManaBarLayout` 畫形狀與外框，「三條都有」那列的資源條是替魔力小條讓過位的）：

| 組合 | 例子 | 光暈應該 |
|---|---|---|
| 只有能量條 | 多數職業 | 只框兩條 |
| ＋魔力小條 | 元素薩、平衡德、暗影牧、熊／貓德 | 往下框到魔力小條（壓著能量條、縫 0；雙胞胎隔樣式的縫，門檻跟著放寬） |
| ＋資源條、沒有魔力小條 | 增強薩（氣旋武器）、盜賊、懲戒騎 | **不框**資源條（隔 6，是另一塊） |
| 三條都有 | 魔力小條＋資源條 | 一路框到資源條（魔力小條下面隔 2，接得上） |

玩家框的增益列在框底往下 27（`BigTail`），給那疊讓位置。能量條不在框底（例：水墨的能量條底在 −38、框底 −46）也沒關係，
y 本來就從能量條底邊起算。**開了底板**的樣式起算點是面板底邊再往下 4。

### 2.4 凸出框外的東西要讓位

圓相、名牌、浮在頭像角上的觀察鈕這類會伸出框架矩形，算出凸出量（寫算式，例：圓相凸出 0.386R），然後逐一檢查：

- **光環列**：框上方的減益、框下方的增益（尤其伸到頭像底下的那排）往外讓。
- **直排格距**：隊伍、首領的 `spacing` 跟著加。
- **錨定**：寵物貼玩家左側、目標的目標貼目標右側、首領的目標貼首領右側……凸出物在相鄰的那一側就推開。
  一律寫在 `StyleAnchor`（`STYLE_ANCHOR`／`OwnAnchor`）——它是**唯一來源**，`Build` 與 `CopyPreserved`（判斷「舊樣式帶的貼法」）都問它。
- **框外側圖示**（`OuterIcons`）：目標框右邊外側、玩家框左邊外側不能放東西（那裡是目標的目標與寵物）。
- 長長拖出去的裝飾（墨跡筆尾）：看會不會跟對面的框交會、墊到相鄰框底下（第 4 步的整個畫面看得到）。

### 2.5 疊層

底板／墨跡 **0** ＜ 驅散光暈 **2**（holder 在 1）＜ 能量條（有 0 層的畫時墊到 2）＜ 頭像 3（圓相 ＝ 頭像 ＋ 1）＜ 血條 4
＜ 滑鼠／選取細線 19 ＜ 覆蓋層 21 ＋（文字 10／11、施法條 12（子框到 16）、觀察鈕與名牌 17、小圖示 21）。
光暈的原則是「壓到最底、誰都可以疊在它前面」；同層 frame 的前後不保證，別讓兩個東西同層又重疊。

### 2.6 設定資料

- 新的設定鍵放預設值、由 MergeDefaults 補，**不遷移**；只有改了**已發佈**樣式的資料才要開 DB 版本遷移，而且**要不要遷移先問使用者**（哪些算已發佈由使用者判斷，[feedback-ask-before-migration](../../notes/feedback-ask-before-migration.md)）。
- **樣式要拿掉一個預設有值的鍵，寫 `false`、不寫 `nil`**：套用是整張表換掉（當下看起來對），下次載入 MergeDefaults 只補 nil 的鍵 ⇒
  `nil` 會被補回預設。2026-12-01 像素／霓虹／紋章的血條 `bgLevel = nil`，重載後補回 2、底色框跟填充同層，隊伍框整條看不到填充。
  讀的那一側要是 `if x`／`tonumber(x)` 這種把 false 當沒設的寫法。`muf_dump.lua` 會把補回來的鍵印成「⚠ 存檔來回」警告。
- **共用層的 `DeepCopy(nil)` 會報錯**（`pairs(nil)`）：可能是 nil 的欄位先判再拷（`x and DeepCopy(x)`）。MiniBuild 抄主框外框色時中過一次——大部分樣式沒有外框色，「全部套用」建迷你框時中斷、整批沒套。
- `PRESERVE`：位置、顏色、行為留玩家的；長相由樣式給。新鍵要決定進不進（例：墨色進、墨跡開關不進）。
- 樣式卡示意圖（`Options/StylePicker.lua` 的 `Skeleton`）只畫頭像與兩條的矩形 —— 長得只差裝飾的幾款，示意圖要把裝飾畫出來，不然卡片一模一樣。
- 語系九份、label 是 `L["…"]` 單一字面值；歐語標籤看一下有沒有比既有最長的（德文「Deckkraft des Hintergrunds」）還長。

### 2.7 對齊的老陷阱（都是實機回報過的）

- 貼在框邊的東西（光環列、小圖示）對齊的是**視覺框體**，不是框架矩形：經典的能量條往側邊與下方各露 8，
  所以同一個框上下兩排光環的 x 不一樣才是對的（[project-miliui-uf-visual-bounds](../../notes/project-miliui-uf-visual-bounds.md)）。
- 使用者說「差一點點」時先問對齊基準是哪條邊，**不要憑截圖加 1**（加過、是錯的）。
- 有底板的框：文字行上緣離面板頂 3、魔力小條從面板底下 4 起算；東西不要黏在面板邊框上。
- 名字在條上方那一行時，團標別放框頂正中（會壓到名字）；「某某的目標」的團標放框右邊外側。
- 1px 邊框、分隔線走 `P.Pixel`（[wow-1px-border-rules](../../notes/wow-1px-border-rules.md)）。

## 3. 實作

照 [feedback-plan-opus-verify-workflow](../../notes/feedback-plan-opus-verify-workflow.md)：計畫寫成檔案交給 Opus 子代理，
prompt 寫死「不 commit／不 push／不動 `## Version`／不改共用層 vendor／做完跑 check-all」，回報要列「自己做的決定」與「計畫的問題」。
子代理回報的「計畫可能有問題的地方」要逐條判斷，交件時轉告使用者。

## 4. 離線出圖驗收（不進遊戲先看實際排版）

```bash
bash .claude/skills/miliui-uf-style-workflow/scripts/preview.sh <樣式,樣式…> <輸出資料夾> [--castbar|--casting]
python3 .claude/skills/miliui-uf-style-workflow/scripts/regress.py --base master --ignore <這次新增的預設鍵,…>
```

- 有選項的樣式（`Styles.OPTIONS`，套用時彈窗挑的變體）：樣式寫成 `id:值`（例 `ow,ow:panel`）⇒ 把 `{ variant = 值 }` 當 choices
  傳給 builder，圖上的欄名寫成 id 接值（`owpanel`、`scene_owpanel.png`）。兩個變體都要出圖看。
- 每款共用的施法條選項（`Styles.CASTBAR_OPTION`：`separate` 不重疊／`overlap` 重疊／`hidden` 不顯示）或多個選項一起：
  寫成 `id:鍵=值+鍵=值`（例 `slant:castbar=separate`、`ow:variant=panel+castbar=separate`），欄名是 id 與各值用 `-` 接（`slant-separate`）。
  第三個參數給 `--casting`：施法條畫成施法中（形狀、圖示、法術名、秒數；開關關著的外面描紅虛線），小圖示（團標 R、隊長 L、狀態 S、
  PvP P、觀察鈕 I…，關著的畫虛線框）與關著的減益列也畫出來，看讓位。整個畫面（scene）有擺寵物的目標（寵物選不重疊時要往上抬）。
- 第三個參數給 `--off`（或直接跑 `muf_render.py … --off`）：**預設關的文字也畫出來**（青色），看玩家打勾之後會落在哪、撞不撞名字。
- `preview.sh` 產兩種圖（輸出資料夾給自己的暫存區，不進 repo）：
  - `grid.png`：樣式 × 十二種單位，淺色／暗色背景上下接；**玩家框拆四列＝2.3 的四種資源組合**。
    紫色外圈＝光暈範圍，是**遊戲的 `BodyBounds` 算出來的**；白色虛線＝框架矩形；`--castbar` 加畫施法條範圍（黃色虛線）。
  - `scene_<樣式>.png`：玩家＋寵物、目標＋目標的目標、專注＋專注的目標照**實際的錨定與畫面位置**擺在一起（看 2.4）。
  - `scene_party_<樣式>.png`：隊伍整排（照 growth／hSpacing 或自動步距排開；`includeSelf` 開 ⇒ 五格、自己那格標「自己」）＋
    每一格的隊伍的目標（錨定時第 n 格貼第 n 格）。看格與格、目標條有沒有撞、框內的光環列有沒有疊。
    每一格的假名字不同（六個中文字、超長、永恆版的「名 姓」）：看名字欄放不放得下、`clip`（過長直接裁掉）的條目有沒有裁乾淨、沒有「…」。
    直排：`MUF_PARTY_VERTICAL=1 lua muf_dump.lua … party,partytarget` 再餵 muf_scene.py ⇒ `scene_party_<樣式>-vertical.png`
    （隊伍改直排＋自動步距、隊伍的目標啟用；看貼在每一格下方的目標條有沒有算進步距）。
  - 光環列的顏色：減益紫、增益綠、重要減益紅、減傷藍；顆數畫實際上限（重要減益／減傷 ＝ num，照 centerOn 擺）。
- 看圖的清單：條與文字對齊（名字行、百分比在哪一側）、鏡像、四種資源組合的光暈、凸出物有沒有撞到光環列或隔壁的框、
  暗色背景還看不看得到、最小的框擠不擠。**出圖給使用者看**（使用者明講這兩張圖很棒）。
- `regress.py`：拿 base 版本的程式跑同一份資料，逐筆比 `Styles.Build`。原有樣式一筆都不該變（`changed: none`）；
  這次刻意新增的預設鍵用 `--ignore` 排除。
- 原理：`muf_dump.lua` 用本機 Lua 5.5 載入真的 `Core/Media、DB、Styles、UnitFrame、Ink、Shapes` 與 `Elements/Texts`，
  魔獸 API 全用「什麼都回自己」的假物件頂著，只呼叫純設定表運算的函式（`Styles.Build`、`BodyBounds`、`FollowSpan`、`Ink.Geometry`）。
  新的 Core 檔有純運算要給出圖用就加進 `FILES`（兩支腳本各一份清單）。共用層 `Libs/MiliUIDB.lua` 載入**真的**那份（以前用自己寫的寬鬆 DeepCopy，吃得下 nil，遮掉了上面那個中斷）。stderr 有「⚠ 存檔來回」或載入錯誤都要處理掉再交件。限制：文字是近似字型、3D 模型畫成灰塊、光環只畫第一排（重要減益 num ＋ 4、減傷 num ＋ 1 的換行不畫）、
  數值是假資料；**它證明的是數字與規則，不是最終觀感**——觀感還是要實機。

## 5. 交件

- `bash .claude/scripts/check-all.sh` 全過（`THIRD_PARTY.md` 過期就在 worktree 重產，主 checkout 會把私人插件列進去）。
- commit ＋ 合進 master ＋ push（CLAUDE.md、[feedback-merge-worktree-branch](../../notes/feedback-merge-worktree-branch.md)）。
- 告訴使用者：**新的 .lua 檔或新貼圖要重開遊戲**（/reload 不讀新檔）；列出子代理與出圖看到、需要實機確認的地方。
- 專案筆記記下：新樣式的架構要點、錨定與讓位的數字、哪些未實機。
