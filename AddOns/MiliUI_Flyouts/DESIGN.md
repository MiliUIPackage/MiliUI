# MiliUI_Flyouts 開發計畫與設計

米利的彈出快捷列：把技能／物品／巨集疊在一顆快捷列按鈕上，點按鈕（或按它的快捷鍵）展開選單，再按 1／2／3 挑選。
**戰鬥中照常開合、施法、加入、換位。**

> 構想受 *Fallen's Flyouts*（作者 justawower）啟發。那支插件保留所有權利：本插件**不含它的任何程式碼、字串或美術**，
> 只參考「使用者看到的行為」重新設計與實作。聲明寫在 TOC 的 Notes、README 與設定視窗的「關於」。
> ⚠ 程式註解不點名第三方插件（套組慣例）；要指涉時寫「同類插件」。

這份文件是**單一真相**：實作途中改了設計就回來改這裡。決策過程另記在 [DECISIONS.md](DECISIONS.md)。

## 0. 必讀

| 文件 | 內容 |
|---|---|
| repo 根 `CLAUDE.md` | 套組規矩 |
| `.claude/notes/wow-secure-flyout-pattern.md` | secure 架構藍圖（四種框、八段流程、片段規矩、12.2 影響） |
| 技能 `wow-121-migration`（`.claude/skills/wow-121-migration/SKILL.md`） | 12.x 秘密值規則；動任何顯示程式前先讀 |
| `/private/tmp/claude-501/s/819816681186/scratchpad/miliui-conventions.md` | 套組自製插件慣例（TOC、共用層、語系、檢查、測試、皮的數值）。**§0 速查、§1.2–1.5、§2、§3、§4、§5.3、§7、§8 必讀** |
| `/private/tmp/claude-501/s/819816681186/scratchpad/ff-spec.md` | 功能對照表（行為規格，745 行）。§13 的 55 條地雷每一條都要有對應處理或明確的「不適用」 |
| 範本 | `AddOns/MiliUI_Focus`（secure 鈕、按鍵擷取、設定視窗）、`AddOns/MiliUI_Merchant`（最小骨架） |

## 1. 需求（使用者拍板，2026-12-08）

1. 名稱 `MiliUI_Flyouts`；指令 `/mfly`（長名 `/miliuiflyouts`）；SavedVariables `MiliUI_Flyouts_DB`；`Env.NAMESPACE = "MiliUIFly"`。
2. **功能對照表上的功能都要有**，手把（gamepad）除外——這版不做，但留擴充點（§9）。
3. 「+」放置格：游標上有可放的東西並滑到快捷鍵時，旁邊（選單會伸出去那一側）出現一顆**跟快捷鍵一樣大**的「+」格，直覺、不易誤放。
4. 戰鬥中點快捷鍵展開選單，展開後各圖示有對應挑選鍵。
5. 正式服＋永恆版（TOC 帶 `16001`）；只支援暴雪內建快捷列。
6. 外觀三種可切：**1px 黑框直角（預設）**／職業色邊（套組 HUD 皮）／暴雪原生樣式。
7. 九種語系：enUS（原句 fallback）、zhTW、zhCN、koKR、jaJP、deDE、frFR、esES（esMX 共用）、ruRU。
8. 新手引導：不彈視窗；首次載入聊天印一行，設定視窗第一頁是圖文說明。
9. 精品完成品：效能與外觀第一；照 MiliUI 慣例切檔、用共用庫；寫離線測試。
10. 交件：只合進本機 master，不 push。TOC 不帶 `DefaultState: disabled`。

## 2. 跟同類插件不同、刻意改進的地方

| 項目 | 我們的做法 |
|---|---|
| 找動作按鈕 | 明確名單（暴雪八條列＋存在性檢查），不走訪所有框架 |
| 讀宿主的鍵 | `GetBindingKey(指令)`＋`CLICK 按鈕名:LeftButton`，不掃上千個鍵組合 |
| 常駐輪詢 | **沒有常駐 ticker**。全事件驅動；輪詢只在「選單開著／游標上有東西／正在拖」時存在，走 `ns.Metro` |
| 高頻事件 | 冷卻、可用性、充能、換目標等只在**選單開著**（或有宿主在顯示「上次用的」）時註冊，關了就取消 |
| 重新佈置 | 設定變動只重排受影響的那一個 flyout；整套重排只在切設定檔、登入、脫戰結算 |
| 挑選鍵存哪 | 12 個格位鍵存自己的 DB，**不寫進遊戲綁定**（不用 Bindings.xml） |
| 片段組織 | 具名子程序放在 root 的 attribute，`owner:RunAttribute("名字", …)` 呼叫；不做多層字串互拼 |
| 存檔 | 只存玩家意圖；執行期衍生物不進存檔；有 `DB_VERSION` |
| 設定檔 | 自己的 `Core/Profiles.lua` 疊在 `MiliUIDB` 上（共用層不做 profile） |
| 確認視窗 | 自己的確認框，不用 StaticPopup（會牽連暴雪彈窗） |
| 圖示選擇視窗 | 自己的框，不呼叫暴雪圖示選擇範本的處理器（同類插件在這裡踩過 taint） |
| 戰鬥中右鍵宿主 | 不開設定視窗 |
| 除錯記錄 | `if ns.DEBUG then` 包住，正式版不做字串格式化 |
| 「+」 | 跟快捷鍵一樣大的格（§6.3） |
| 自動 flyout 空了 | 宿主疊一張灰掉的種類圖示，提示寫「背包裡沒有」 |
| 兩支同時載入 | 偵測到同類插件已載入就停用自己並在聊天說明（兩支會包同一批按鈕） |

## 3. 檔案切分

```
MiliUI_Flyouts/
├── MiliUI_Flyouts.toc
├── DESIGN.md  DECISIONS.md
├── Api.lua                 斜線指令、收納選單、MiliUI_MenuEntries、對外 API
├── Core/
│   ├── Init.lua            ns、Print、Errors、PLAYER_LOGIN 啟動序、ns.DEBUG
│   ├── Media.lua           貼圖路徑、字型
│   ├── DB.lua              預設值、MergeDefaults、DB_VERSION、Normalize
│   ├── Profiles.lua        設定檔（角色／職業／Default／自訂）、改名轉址
│   ├── Model.lua           ★純邏輯：flyout 清單操作（新增／插入／取代／互換／移除／去重／上限／rank 排序）
│   ├── Keys.lua            ★純邏輯：挑選鍵分配（自己的鍵 → 格位鍵 → 預設鍵）、修飾鍵版本、鍵名正規化
│   ├── Shape.lua           ★純邏輯：16 種形狀的幾何、自動方向、螢幕邊界判斷、落點命中（之間／正中）
│   ├── Actions.lua         動作種類層：身分比對、圖示、名稱、冷卻、可用、數量、射程、提示、拿起、secure 屬性
│   └── Bars.lua            宿主名單、列方向、格號與頁、宿主的鍵、鎖定快捷列設定
├── Secure/
│   ├── Snippets.lua        所有受限片段字串（具名子程序＋各 handler 的殼）
│   ├── Root.lua            root 框、屬性發佈（Publish）、CallMethod 回呼、戰鬥閘與 pending
│   ├── Frames.lua          框池：menu／grip／entry／tail「+」格；只建不丟
│   └── Pager.lua           換頁狀態驅動器
├── Modules/
│   ├── Layout.lua          佈置（Settle）：把 Model 的結果排到框上並發佈屬性；單一 flyout 與整套兩種
│   ├── Follow.lua          「跟著技能走」：宿主偵測、拿在手上、丟棄判定、失聯、睡著
│   ├── Display.lua         圖示狀態：冷卻、明暗、數量、射程、鍵位文字；事件的註冊／取消
│   ├── Skin.lua            三種外觀
│   ├── HostOverlay.lua     宿主上的箭頭、名稱、自訂圖、「上次用的」
│   ├── Tooltip.lua         圖示與宿主的提示、底部提示行
│   ├── Drop.lua            游標上有東西時：「+」格、預覽、落點
│   ├── Move.lua            選單內拖曳重排、拖出移除
│   ├── Turn.lua            轉向握把
│   ├── KeybindMode.lua     暴雪快速鍵位綁定模式整合
│   ├── Auto.lua            自動 flyout（消耗品七種、法師傳送兩種、自訂組合）
│   └── Diag.lua            /mfly debug、被擋動作監看
├── Options/                （視窗第一次開才建）
│   ├── Panel.lua  Specs.lua
│   ├── Tab_Guide.lua       說明頁（第一頁）
│   ├── Tab_General.lua     大小、背景、外觀、行為選項
│   ├── Tab_Keys.lua        格位鍵、每顆圖示的鍵
│   ├── Tab_Auto.lua        自動 flyout
│   ├── Tab_Profiles.lua    設定檔
│   ├── Tab_About.lua       聲明、診斷文字
│   ├── IconWindow.lua      宿主的圖示／名稱／提示／方向／鍵
│   ├── Confirm.lua         自己的確認與輸入框
│   └── Blizzard.lua
├── Locales/  Locale.lua zhTW.lua zhCN.lua koKR.lua jaJP.lua deDE.lua frFR.lua esES.lua ruRU.lua
├── Media/
├── Tests/    env.lua restricted.lua *_test.lua
└── Libs/     （vendor，照慣例文件 §2.2）
```

標 ★ 的三支**不得呼叫任何 WoW API**（輸入輸出都是普通 table／數字／字串），離線測試直接 `dofile`。
檔案大小目標：單檔不超過約 800 行；撞 200 local／60 upvalue 之前先切檔或把常數收進表。

### 3.0 啟動序（A1 定案）

`PLAYER_LOGIN` 一次：`DB.Init()` → 衝突閘（同類插件已載入 → `ns.dormant = true`、聊天說明、**什麼都不啟動**）→ `Profiles.Init()`（設好 `ns.profile`）→ 跑 `ns.OnStart` 登記的函式 → `ns.Fire("Init")` → 首次載入（`db.seen`）5 秒後聊天印一行引導。

```lua
ns.OnStart(stage, fn)   -- stage: "data" | "secure" | "layout" | "ui"（ns.STAGES），數字小的先跑、同階段照登記順序
                        -- 每支 xpcall(fn, ns.ReportError) 隔離；啟動後才登記的當場跑；休眠時一律不跑
```
各階段放什麼：`data` 只碰 DB（自動 flyout 的種類表）；`secure` 建 root／pager、包宿主按鈕（登入一定脫戰）；
`layout` 第一次佈置（就緒重試放在模組自己的 Metro 裡）；`ui` 外觀、提示、「+」格等普通框。
其他廣播：`ns.Fire("ProfileChanged", reason)`（切換、新建、複製、改名、刪除使用中的、清空；reason 同方法名小寫）。

### 3.1 Model（★純邏輯）
```
Model.MAX = 12；Model.KINDS
Model.Valid(e) / Copy(e, withKey) / Same(a, b, base?) / Key(e) / FlyKey(fly) / Hash(s)
Model.Find(list, e, base?, skip?) → i
Model.New(main, add, base?) → fly | nil, "same"|"invalid"
Model.EnsureMain(fly, base?) → 補了沒
Model.Add(fly, e, pos?, { base, auto }?) → ok, err("invalid"|"auto"|"dupe"|"full"), at      pos nil＝最後
Model.Replace(fly, i, e, opts?) → ok, err("self"|"dupe"|…), old                     新的接手鍵
Model.Swap(fly, i, j) / Move(fly, from, to)
Model.Remove(fly, i, have?, hide?) → removed, dissolve      dissolve 看「可見」清單
Model.WouldDissolve(fly, i, have?, hide?) / Visible(fly, have?, hide?) → { 原始索引 }
Model.SetKey(fly, i, key) → 被搶走鍵的舊主人
Model.SortRanks(fly, rankOf) → changed      rankOf(e) → group, rank
Model.Dedupe(fly, base?) / Normalize(fly) → 能不能用
```
`have(e)` 回 true／false／nil（nil＝不知道，當成有）；`base(spellID)` → 基礎法術（`Actions.BaseSpell`）。
`Key`：`"kind:id"`，巨集再接 `"#"..Hash(內文)`；`FlyKey`：main 的 Key，主列再接 `"@"..slot`。

### 3.2 Keys（★純邏輯）
```
Keys.DEFAULT（1 … = 共 12）／Keys.CLOSE（{ "ESCAPE" }）／Keys.MODS（ALT CTRL SHIFT META）
Keys.Normalize(key) → 正規化鍵名 | nil（單獨修飾鍵、BUTTON1/2、空字串、只有前綴都回 nil）
Keys.Split(key) → mods, base；Keys.Prefix(key) → "ALT-SHIFT-"|""；Keys.HasModifier；Keys.IsMouse
Keys.Assign(n, own, spot, set?) → assigned[1..n]（可能有 nil：鍵用完了）
Keys.Plan(assigned, hostKeys) → plan = { {key, index}… }（含修飾鍵版本）, shared = { [鍵] = index }
```
分配：自己的 → 格位鍵 → 預設同號（先整排配完）→ 預設裡第一個沒人用的（DECISIONS A1-6）。
`shared`：宿主的鍵（或它的修飾鍵版本）同時是某格挑選鍵——A2 的按住邏輯要特別處理（對照表 §3.2、地雷 24）。

### 3.3 Shape（★純邏輯）
座標以**宿主中心為原點**（Fits／Nearest／Auto 的宿主與游標參數是螢幕座標，左下為原點）。
```
Shape.LIST（16 種，依邊分組：往外、沿邊 A、沿邊 B、置中）／Shape.DIR／Shape.M（基準尺寸）
Shape.Valid / Equal / Id / FromId / Index / Straight(side)
Shape.Auto(vertical, hostX, hostY, screenW, screenH) → shape
Shape.Resolve(s, auto) / Normalize(s, auto)（往外＋等於自動 → nil）
Shape.Metrics(hostW, size) → { icon, gap, lead, pad, overlap }
Shape.Layout(s, n, m, hostW, hostH, tail?) → lay = { cells[k]={x,y}, rect={l,b,r,t}, n, count, icon, step, run, tail }
Shape.EndPoint(lay) → x, y；Shape.Fits(lay, hostX, hostY, screenW, screenH)
Shape.Dist2；Shape.SWITCH_RATIO = 0.6；Shape.ShouldSwitch(curD2, newD2)
Shape.Nearest(n, m, hostW, hostH, hostX, hostY, px, py, screenW, screenH, tail?) → shape | nil, d2
Shape.HitTest(lay, x, y) → "between", i（插在 i 之前，i 可為 n+1）| "center", i | "tail", n+1 | nil
```
形狀 id：`"TOP"`（往外）、`"TOP>RIGHT"`（沿上邊往右）、`"TOP=MID"`（上方置中）。尾端「+」格＝第 n+1 格。

### 3.4 Actions
```
A.FromCursor() → entry | nil, "empty"|"unsupported"|"secret"；A.CursorKind()
A.FromAction(slot) → entry | nil, reason
A.Accepts(kind, inCombat)（戰鬥中只收 spell／item／macro）；A.RejectText(reason)
A.BaseSpell / Same / Key / IsToy / SpellOf / ItemOf / MacroIndex(e) → index, unique
A.Icon(e)（永遠有值）/ Name(e) / Count(e)（可能秘密：SetText 包 pcall）
A.Cooldown(e) → "duration", obj | "time", start, dur, modRate | nil；A.Charges(e) → durationObj
A.Usable(e) → usable, noMana（nil＝不知道）；A.InRange(e, unit) → bool|nil；A.Have(e) → bool|nil
A.Rank(e) → group, rank；A.Tooltip(tip, e)；A.Pickup(e)
A.Attributes(e) → { type=…, spell|item|toy|macro|macrotext|equipmentset|action|outfit-index = … } | nil
A.ATTRS（寫新屬性前先全部清掉的清單）；A.RANDOM_MOUNT
```

### 3.5 Bars
```
Bars.LIST（八條：prefix、command、paged）／Bars.N = 12
Bars.Each(fn(button, name, bar, index))；Bars.Info(name) → bar, index；Bars.IsPaged(name)
Bars.Slot(button)（戰鬥中 nil）；Bars.AbsoluteSlot(page, index)；Bars.SplitSlot(slot)
Bars.PageFor({ vehicle, override, temp, bonus, page })（純函式，片段照抄同一套順序）；Bars.CurrentPage()
Bars.HostKeys(name) → 正規化過的鍵；Bars.Classify(neighbors)（純函式）；Bars.IsVertical(button)
Bars.Center(button) → x, y, w, h（UIParent 座標；戰鬥中或秘密回 nil）；Bars.Locked()；Bars.PickupModifier()
```

### 3.6 Profiles
`Profiles.Bind(sv, env) → mgr`（env 注入 `charKey／charName／className／inCombat／newProfile／onChange`，離線可測）；
`mgr:Use／Create／Copy／CopyFrom／Rename／Delete／Reset` 回 `ok, err`；`mgr:ActiveName／Active／List／Users／Resolve／Fixed`。
遊戲端：`Profiles.Init()`、`Profiles.mgr`、`Profiles.Do(method, …)`（失敗時印出原因）、`Profiles.ErrorText(err)`、`Profiles.DisplayName(name)`。

## 4. 資料模型

```lua
MiliUI_Flyouts_DB = {
  dbVersion = 1,
  profiles = { [名稱] = {
      flyouts = { {                       -- 一個 flyout
          main    = { kind, id, text? },  -- 宿主格上那個動作的身分（flyout 認它，不認格子）
          slot    = number?,              -- 只有主快捷列（會換頁）才有：絕對格號
          entries = { { kind, id, text?, key? }, … },   -- 第一筆是 main 的複本；最多 12
          shape   = { side, run, mid }?,  -- 沒有＝自動
          name, icon, tipMode, tip,       -- 宿主的自訂
          hostIcon = "last"|"entry"|"custom"|nil, first = {…}?,
          showLast = true|false|nil,      -- nil＝跟全域
          auto    = "food"|"mix3"|nil,
      }, … },
      size = 1, background = true, backAlpha = 1, skin = "black"|"class"|"blizzard",
      hideLacking = false, keepRanks = true, twice = false, showLast = false, closeOutside = true,
      spotKeys = { [1..12] = 鍵名 }?,     -- 沒有＝預設 1 2 3 4 5 6 7 8 9 0 - =
  } },
  chars  = { [角色鍵] = { profile = 名稱, name = 顯示名, laid = { [宿主名] = { way, scale } }, last = { [flyout 身分] = entry } } },
  moved  = { [舊名] = 新名 },
  hints  = true,                          -- 提示底部提示行，帳號層
  mixes  = { list = {…}, next = n },      -- 自訂的自動 flyout，帳號層
  seen   = true,                          -- 首次提示印過沒
  optionsWindow = { x, y },               -- 設定視窗位置（A4）
}
```

- **不存 `host` 框名**：宿主由 `main`（＋`slot`）每次算出來；上次所在的按鈕只當「就緒前先用」的提示，放 `chars[…].laid`。
- 「隱藏沒有的物品」不改存檔：`entries` 永遠是完整清單，可見子集在執行期算（Model.Visible）。
- 「上次用的」是每角色的執行期狀態，存 `chars`，不進設定檔。
- 角色鍵：GUID；拿不到或是秘密值時用「名字-伺服器」。`chars[…].name` 是顯示名（設定檔頁列「還有誰在用」；只在本機 SV，`/mfly debug` 不印）。
- `flyouts[].shape` 存檔形狀同 `Shape`（`{ side, run, mid }`）；存檔裡的鍵一律是 `Keys.Normalize` 過的。
- 圖示種類：`spell`／`item`（玩具執行期判斷）／`macro`（名稱＋內文）／`mount`／`battlepet`／`equipmentset`／`outfit`。
- 新插件沒有舊資料，**不寫遷移表**；`dbVersion` 從 1 起。日後要遷移先問使用者（套組規矩）。

## 5. Secure 引擎

### 5.1 框

| 框 | 模板 | 名稱 | 備註 |
|---|---|---|---|
| root | `SecureHandlerBaseTemplate` | `MiliUIFlyoutsRoot` | 隱藏；所有屬性與片段的 `owner` |
| menu×N | `SecureHandlerBaseTemplate` | `MiliUIFlyoutsMenu<f>` | parent UIParent；strata 跟宿主 |
| entry×12 | `SecureActionButtonTemplate` | `MiliUIFlyoutsEntry<f>_<i>` | parent menu；用到第 f 個 flyout 才建整組 |
| tail×N | `SecureHandlerBaseTemplate`＋拖放包裝 | `MiliUIFlyoutsTail<f>` | 選單尾端的「+」格，parent menu（§6.3） |
| grip×N | `SecureActionButtonTemplate`（不設 type） | `MiliUIFlyoutsGrip<f>` | 宿主邊上的箭頭；按鍵的點擊靶；戰鬥中的備用落點 |
| pager | `SecureHandlerStateTemplate` | `MiliUIFlyoutsPager` | 追主列換頁 |

全部脫戰建立、只建不丟。flyout 數量沒有上限（用到才建）。

### 5.2 屬性命名（root 上）

扁平、可預測、文件化在 `Secure/Root.lua` 檔頭。原則：
- 以 flyout 編號 `f` 為主鍵：`open`、`units`、`count<f>`、`room<f>`、`holds<f>`（`;spell:1;item:2;` 字串集合）、`grip<f>`、`host<f>`（宿主名）、`lead<f>`（main 身分字串）、`auto<f>`、`still<f>`。
- 以宿主名為鍵：`host-<名>`（→ f）、`slot-<名>`、`bkeys-<名>`、`bkey-<名>_<i>`。
- 以身分為鍵：`main-<kind>:<id>`（→ f）、`page-<格號>`（→ f）。
- 幾何（脫戰算好）：`mp<f>`／`mrp<f>`／`mx<f>`／`my<f>`、`gp<f>`…、每格 `sp<f>_<i>`…。
- 鍵：`okeys<f>`／`okey<f>_<i>`／`obtn<f>_<i>`（開關鍵）、`pkeys<f>`／`pkey<f>_<i>`／`pentry<f>_<i>`（挑選鍵）、`ckeys`／`ckey<i>`（關閉鍵）。
- 全域旗標：`twice`、`mousecast`、`mousefree`、`barslocked`、`carrying`、`binding`、`adrift`。

### 5.3 片段

`Secure/Snippets.lua` 匯出一張表。兩類：

**子程序**（`root:SetAttribute("sub-<名>", 字串)`，片段裡 `owner:RunAttribute("sub-<名>", …)`）——單一職責、可單獨測：
`shut`、`show`、`bind`、`home`（把 flyout 掛到某宿主）、`unhome`、`grow`／`shrink`（選單長度）、`slide`（圖示讓位）、`setentry`（寫一顆的施法屬性）、`keysof`（重算挑選鍵）、`carried`（游標內容 → 種類／編號／可否收）、`where`（落點：之間／正中／第幾格）、`page`。

**殼**（WrapScript 的前置／後置、`_onstate`）——只做參數解讀與呼叫子程序：
宿主 `OnClick` 前後置、宿主 `OnDragStart`／`OnReceiveDrag` 前後置、grip `OnClick`、grip／tail `OnReceiveDrag`、entry `OnClick`、entry `OnDragStart`／`OnReceiveDrag`、pager。

規矩：
- **Lua 5.1 語法**（遊戲用 5.1）：不准 `goto`、`//`、位元運算子、`<const>`、整數／浮點分別。測試 harness 用字串掃描擋。
- 受限環境的跨呼叫狀態（`held`、`picked`、`armed`、`own`、`setdown`…）是 root 環境的全域變數：**集中宣告在 Snippets.lua 檔頭的清單**，並提供 `reset` 子程序；佈置時由 `root:Execute` 呼叫。
  ✅ 已對原始碼查證（A1，`RestrictedFrames.lua`／`RestrictedInfrastructure.lua`）：`RunAttribute` 的子程序與 WrapScript 的殼**共用同一張工作環境**（`GetManagedEnvironment(header)`，內含 `owner`、`_G`；`control` 另外查）。設計上仍不依賴它跨片段傳值：跨片段要共享的狀態走 root 的 attribute（`st-held` 之類），環境全域只當暫存，並**全部列進 harness 的 `state` 清單**（沒列的讀寫在離線測試會丟錯）。
- 片段字串裡（連註解、字串字面）**不能出現 `function` 這個字與 `{` `}`**：暴雪照原字串比對後拒絕建構（`RestrictedExecution.lua`）。建表用 `newtable(…)`。
- 只用受限環境白名單裡的 API。白名單以暴雪原始碼為準（`Blizzard_RestrictedAddOnEnvironment`，用技能 `wow-ui-source-lookup` 查），抄一份到 `Tests/restricted.lua` 當測試環境。
- 「脫戰由插件 Lua 做、戰鬥中由片段做」的事，片段開頭 `if not PlayerInCombat() then return end`。
- 片段結尾用 `owner:CallMethod("On<事>", …)` 通知插件；插件那側整支包 `xpcall`，只畫外觀與記帳（寫回 Model 等脫戰）。

### 5.4 插件 Lua 側

- 所有會碰屬性／WrapScript／SetFrameRef／Execute／保護框幾何的函式走 `Root.Guard`：戰鬥中記 pending 回 false，`PLAYER_REGEN_ENABLED` 結算。
- `PLAYER_REGEN_DISABLED`（鎖定前最後窗口）：清 `carrying`／`binding`、收掉拖曳／預覽／轉向／等待按鍵、tail 格開滑鼠（§6.3）、最後跟一次。
- 對暴雪按鈕：只 `WrapScript`（`pcall` 並記成敗）＋`HookScript`；**不 SetScript、不寫欄位、不 SetAttribute**；`P.Size`／`P.Point` 會寫欄位，不准用在暴雪框上。
- **戰鬥中插件 Lua 不讀宿主**（12.2 的 `DenyTaintedAccessInCombatLockdown` 可能讓讀取被拒）：戰鬥中的外觀更新只用片段經 CallMethod 傳來的資料與自己框的狀態。
- 包裝範圍：登入就緒後對名單上每顆按鈕包一次（戰鬥中補不了，所以不能等到「當上宿主才包」）。

## 6. 行為

完整行為以功能對照表為準（§2 建立與編輯、§3 開合與施法、§4 排版、§5 顯示、§6 自動、§7 圖示視窗、§8 快捷鍵、§9 設定）。
以下只列**跟對照表不同或要特別說明**的。

### 6.1 開合與施法（預設跟對照表一致）
- 左鍵放開點宿主＝切換；宿主自己的技能是第一格。按宿主快捷鍵＝開；按住期間可連挑；ESC 關。
- 鍵盤挑選按下即施放、滑鼠放開施放（才能從按下轉成拖曳）。
- **新增選項「點選單外面就關閉」**（預設開，僅脫戰有效：`GLOBAL_MOUSE_DOWN` 落點不在選單／宿主／grip 上就 `Shut`；戰鬥中插件關不了保護框，維持原行為並在選項說明寫明）。
- 右鍵宿主：脫戰開圖示視窗；**戰鬥中不開**。

### 6.2 挑選鍵
- 預設 `1 2 3 4 5 6 7 8 9 0 - =`；分配順序：圖示自己的鍵 → 設定檔的格位鍵 → 預設鍵（被佔就取下一個沒人用的）。
- 只在選單開著時以優先覆蓋綁定存在。宿主的鍵帶修飾鍵時，一併綁修飾鍵版本。宿主的鍵同時是挑選鍵時的按住處理（對照表 §3.2、地雷 24）。
- 設定：設定視窗「按鍵」頁（按鍵擷取控件照 `MiliUI_Focus` 的 `BuildHotkeyRow`）＋暴雪快速鍵位綁定模式（滑鼠停在圖示上按鍵）。

### 6.3 「+」放置格
- **脫戰、選單關著**：游標上有可收的東西、滑到名單上的按鈕（格子裡有可當宿主的動作）時，在它旁邊（flyout 會開出去的那一側，貼齊、同尺寸）顯示「+」格（普通框，`Modules/Drop.lua`）。同時間只顯示一顆（目前滑到的那顆）；滑鼠從按鈕移到「+」格途中不消失（按鈕∪格的聯集範圍＋0.25 秒寬限）。
  放上去：按鈕沒有 flyout＝以現有動作為 main 新建〔原動作, 新的〕；已有 flyout＝**加在最後**。放在按鈕本身仍是遊戲原生的替換。
- **選單開著（脫戰或戰鬥中）**：選單尾端外側一格就是「+」（`tail` 框，secure，parent menu）。游標上有東西時畫出來（只動貼圖 alpha，戰鬥中可做）；放上去＝加在最後。要插在特定位置就放在兩顆圖示之間（對照表 §2.2）。
  tail 格平時不吃滑鼠（脫戰由插件依游標狀態開關；`PLAYER_REGEN_DISABLED` 時一律打開，脫戰再照游標狀態收回）。
- **戰鬥中、選單關著**：不能新建。grip 是備用落點（放上去＝加在最後）；提示行告知「先點開選單，再放到尾端的 +」。
- 「+」的樣子：跟目前外觀同一套框（黑框／職業色邊／原生），中央用 `CreateLine` 畫十字（線粗 `P.Scale`），滑入時提亮；滿了變紅並提示。層級跟宿主同 strata，不穿透蓋在列上的視窗。

### 6.4 外觀（`Modules/Skin.lua`）
- `black`（預設）：選單底 0.06 灰、alpha 0.85、1px 純黑邊；圖示直角、`SetTexCoord(0.08, 0.92, 0.08, 0.92)`、1px 純黑邊；滑過＝白色 ADD 薄膜（明暗），按下＝壓暗；不用職業色。
- `class`：套組 HUD 皮（黑透明底＋1px 職業色邊；數值照慣例文件 §2.8）。
- `blizzard`：圓角遮罩＋原生框美術。atlas 一律先 `C_Texture.GetAtlasInfo` 確認存在，沒有就退回 `black`。**不讀內建 SpellFlyout 的框**（12.2 改版）。
- 1px 邊一律照 `.claude/notes/wow-1px-border-rules.md`：`P.Pixel`、顯示時換算、自建貼圖過 `P.NoSnap`。選單會被縮放（跟宿主大小），這正是規則要防的情況。
- 冷卻轉圈、鍵位文字（右上）、數量（右下）、射程（鍵位文字變紅／沒有鍵位時畫點）、可用性（缺能量偏藍、不可用灰）。
- 選單大小 50%–200%；「跟宿主一樣大」按鈕。背景可關、可調透明度。
- 切外觀不需要重載、不需要脫戰（只動貼圖）。

### 6.5 設定視窗
- 用共用層 `W.CreateOptionsWindow`；分頁：說明／一般／按鍵／自動／設定檔／關於。視窗第一次開才建。
- 控件說明照套組規矩（說明放下一列灰字，不用 hint；按鈕文字不加刪節號；黃字說明用 `W.fontEmphasis`）。
- 戰鬥中可以開視窗看，但會動 secure 狀態的控件反灰並在頂端顯示「戰鬥中無法變更設定」（共用層語系契約的那個 key）。
- 說明頁：四步圖文（拖上去建立 → 點開 → 按數字 → 拖出移除），用實際的皮畫示意，不用擷圖。

### 6.6 自動 flyout
- 種類與判斷照對照表 §6。宿主是一支通用巨集（內文只有一行識別註解）；巨集欄滿了要明確告知。
- 背包空了：宿主疊灰掉的種類圖示，提示「背包裡沒有 X」。
- 指令 `/mfly food` 等（代號用英文；另接受各語系的種類名）。

### 6.7 診斷
- `/mfly debug`：印（並可複製）版本、遊戲 build、flyout 清單與狀態、每顆按鈕包裝成敗、待辦、被擋動作記錄。不含角色名與伺服器。
- `ADDON_ACTION_BLOCKED`／`FORBIDDEN` 只記算在自己頭上的。

## 7. 效能預算

| 狀態 | 允許的成本 |
|---|---|
| 閒置（沒有選單開著、游標空） | **零 OnUpdate、零 ticker**。事件只有：`ACTIONBAR_SLOT_CHANGED`（有 flyout 才處理，0.1 秒合併）、`UPDATE_BINDINGS`（合併）、`CURSOR_CHANGED`、`PLAYER_REGEN_*`、`UPDATE_MACROS`、背包類（只在有自動 flyout 或有物品圖示時） |
| 選單開著 | 冷卻類事件註冊中；射程 0.2 秒一次（Metro，掛在選單可見度上） |
| 游標上有東西 | 「+」格的滑入偵測；層級對齊 0.1 秒 |
| 拖曳／轉向中 | 每幀 |
| 登入 | 就緒重試最多 3 秒（0.25 秒一次，成功就停），之後不再輪詢 |

- 沒有任何 flyout 時，除 `CURSOR_CHANGED`（要顯示「+」）外的處理全部早退。
- 不在熱路徑配置 table、不做字串格式化；除錯記錄包在 `if ns.DEBUG then`。
- 宿主是否還在＝事件驅動（動作格變動、列顯示／隱藏的 `HookScript`、編輯模式結束 `EventRegistry`、宿主 `OnSizeChanged`）。

## 8. 測試（`Tests/`，Lua 5.5 跑，不進 TOC）

- `env.lua`：最小 WoW stub。`restricted.lua`：受限環境 harness——白名單環境（未列名字丟錯）、假 frame handle（屬性、frameref、Show/Hide、SetPoint、SetBindingClick／ClearBindings 記錄、CallMethod、RunAttribute）、WrapScript 前置→原 handler→後置的執行器、5.1 語法掃描、`SetAttribute` 拒收 table／function、戰鬥旗標。
- 必有的測試：
  - `Model_test`：新增／插入／取代／互換／移除、去重（含巨集內文、基礎法術）、上限 12、只剩一顆就解散、rank 排序只動那幾格、可見子集。
  - `Keys_test`：分配順序、被佔時取下一個、修飾鍵版本、宿主鍵＝挑選鍵、鍵名正規化。
  - `Shape_test`：16 種形狀的座標、自動方向、出界判斷、落點命中（之間／正中的四分之一規則）。
  - `Profiles_test`：建立、複製、改名轉址（最多 10 跳）、刪除退回、清空。
  - `Auto_test`：分類、排序、自訂組合的輪流分配、預設名稱（含 UTF-8 截斷）。
  - `Snippets_test`：每支片段編得過且通過 5.1 掃描；情境——點宿主開／關、按鍵開＋挑選＋關、按住連挑放開關、連按兩次用上次的、ESC、戰鬥中加入（成功／滿了／重複／坐騎被拒）、戰鬥中拖出只剩一顆解散、換頁掛／卸、宿主被拖走換掛、放下後那一下點擊被吃掉。每個情境檢查屬性、綁定清單、CallMethod 記錄。
  - `Locale_test`：九個語系檔載入不報錯、格式符一致。
- `run_tests.sh` 加 glob；每支結尾印 `名字: N passed, M failed`。
- A1 另加：`Actions_test`（假 API：游標／動作格 → entry、秘密值、施放屬性、Bars 純函式）、`Init_test`（照 TOC 載入、送 PLAYER_LOGIN：階段順序、衝突閘、首次提示、斜線指令）、`Restricted_test`（用假片段走一遍 harness 每一項能力）。

**harness（`Tests/restricted.lua`）用法**——A2 的 `Snippets_test` 照這個寫：
```lua
local R = dofile(here .. "/restricted.lua")
local W = R.New({ state = Snippets.STATE })            -- 片段允許讀寫的環境全域（Snippets.lua 檔頭那張清單）
local root = W:Frame("MiliUIFlyoutsRoot", { header = true })
local host = W:Frame("ActionButton1", { button = true })   -- { protected=false } 做普通框、{ parent = f }、{ shown = false }
root:SetAttribute("sub-shut", Snippets.shut)           -- 插件 Lua 側：SetAttribute／SetFrameRef／Execute／WrapScript（戰鬥中記違規）
root:WrapScript(host, "OnClick", pre, post)
W.api.GetActionInfo = function(slot) … end             -- 白名單 API 的假實作（受限版的種類過濾 harness 自己做）
W:Click(host, "LeftButton", false)                     -- 派送：前置 → 原 handler（SecureActionButton 記進 W.actions）→ 後置
W:Press("1", true)                                     -- 按鍵：找綁定 → 點擊目標框
W.cursor = { "spell", idx, "spell", 133 }; W:Drag(host, "OnReceiveDrag")
W:SetState(pager, "page", 3)                           -- 狀態驅動器
W:SetCombat(true)                                      -- 之後 PlayerInCombat() 為真、插件側寫入記 W.violations
-- 斷言：f.attrs、f.shown、f.points、W:BindingsOf(root)、W.calls（CallMethod）、W.actions、W.violations、W.softErrors、W:Peek(root, "held")
R.Check(body, signature)                               -- 單純檢查片段編得過（function／{}／5.1 語法）
```

## 9. 手把擴充點（這版不做）

- `Keys.lua` 的分配器吃「鍵集合」參數（現在只有鍵盤那組），不寫死。
- `Shape.lua` 的排版器回傳每格座標，環狀排法之後可加成另一個排版器。
- 圖示記錄保留 `pad`／`spot` 欄位名不使用。
- 關閉鍵清單是資料（現在只有 `ESCAPE`）。

## 10. 階段

| 階段 | 內容 | 產出 |
|---|---|---|
| A1 ✅ 2026-12-08 | 骨架、vendor 共用層、DB／Profiles、★純邏輯三支、Actions／Bars、測試 harness 與純邏輯測試、語系骨架 | check-all 通過；純邏輯測試全綠 |
| A2 | Secure 引擎（Snippets／Root／Frames／Pager）、Layout、Follow、Display、Skin、HostOverlay 的箭頭；片段測試 | 可開合、施法、戰鬥中加入／拖出／換頁 |
| A3 | Drop（「+」格、預覽）、Move、Turn、Tooltip、HostOverlay 其餘、KeybindMode | 編輯體驗完整 |
| A4 | Auto、Options 全部、IconWindow、Diag、Api、九語系、README／Roster／檢查腳本登記 | 功能對照表逐項打勾 |
| R1…Rn | 多面向審查（secure 正確性／效能／慣例與外觀／對照表覆蓋）→ 修正 → 再審，直到沒有實質問題 | 審查記錄進 DECISIONS.md |

每階段結束：`bash .claude/scripts/check-all.sh` 全過、把途中的決策寫進 DECISIONS.md、本文件同步。**實作代理不 commit**（由主工作階段驗收後 commit）。

## 11. 未實機清單（交件時列給使用者）

實作途中凡是「只能實機驗」的事記在這裡（taint、override binding 優先序、`useOnKeyDown` 與 AnyDown／AnyUp 的互動、坐騎類的 `GetActionInfo`、永恆版的列名與 API、12.2 的行為…）。

A1 記下的：
- **坐騎的游標值**：`GetCursorInfo()` 回 `"mount", X` 的 X 是 mountID 還是 mountActionID（wiki 兩頁矛盾）；`Actions.FromCursor` 當成 mountID。「隨機最愛坐騎」的 268435455 是 wiki 記載。
- **坐騎拿起**：`C_MountJournal.Pickup` 收「目前篩選下的顯示索引」——坐騎日誌篩掉的坐騎拿不起來。
- **動作格的種類字串**：`summonmount`／`summonpet`／`equipmentset`（值是名稱還是編號）／`outfit`，以及「穿著的裝備」外觀要問 `C_ActionBar.IsEquippedGearOutfitAction`。
- **`/summonpet GUID` 巨集指令**仍然存在、`/run C_MountJournal.SummonByID(0)` 從 secure 按鈕執行沒有被擋。
- **外觀**：`type=outfit` 的 `action=change` 與 `outfit-index`（玩家看到的序號）；外觀的冷卻要看哪個法術（目前不畫）。
- **提示**：`GameTooltip:SetSpellByID` 第四個參數顯示等級副標、`SetToyByItemID`／`SetMountBySpellID`／`SetCompanionPet`／`SetEquipmentSet` 在 12.x 都在。
- **`C_Spell.GetSpellDisplayCount` 的簽章**：文件是 `(spellID, maxDisplayCount, replacementString)`，我們只傳第一個。
- **永恆版**：八條列的按鈕名、`C_ActionBar` 頁碼函式、`lockActionBars` CVar 跟正式服一樣（推論自「Mainline 檔照載＋Camelot 覆寫層」）。
- 九語譯文（zhTW／zhCN 以外）未經母語玩家校對；zhTW「外觀方案」是否為官方譯名。
