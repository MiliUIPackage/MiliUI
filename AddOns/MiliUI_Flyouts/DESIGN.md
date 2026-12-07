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
│   ├── AutoRules.lua       ★純邏輯：自動 flyout 的分類、排序、發牌、預設名稱、巨集識別行、巨集改內文的比對（A4）
│   ├── Actions.lua         動作種類層：身分比對、圖示、名稱、冷卻、可用、數量、射程、提示、拿起、secure 屬性
│   └── Bars.lua            宿主名單、列方向、格號與頁、宿主的鍵、鎖定快捷列設定
├── Secure/
│   ├── Snippets.lua        受限片段（一）：狀態清單、共用子程序（開合、綁定、挑選鍵、幾何、掛卸、換頁、換掛）
│   ├── Snippets_Edit.lua   受限片段（二）：內容增刪換的子程序、各 handler 的殼
│   ├── Root.lua            root 框、屬性發佈（Publish）、CallMethod 回呼、戰鬥閘與 pending
│   ├── Frames.lua          框池：menu／grip／entry／tail「+」格；只建不丟
│   └── Pager.lua           換頁狀態驅動器
├── Modules/
│   ├── Layout.lua          佈置（Settle）：把 Model 的結果排到框上並發佈屬性；單一 flyout 與整套兩種
│   ├── Layout_Events.lua   佈置的時機（R1 拆出）：登入就緒序、片段回呼、遊戲事件、脫戰結算、登出存檔、「點外面就關閉」
│   ├── Follow.lua          「跟著技能走」：宿主偵測、拿在手上、丟棄判定、失聯、睡著
│   ├── Display.lua         圖示狀態：冷卻、明暗、數量、射程、鍵位文字；事件的註冊／取消
│   ├── Skin.lua            三種外觀
│   ├── HostOverlay.lua     宿主上的箭頭、名稱、自訂圖、「上次用的」
│   ├── Gap.lua             選單內的讓位：幾何（選單單位）、在畫出來的樣子上判斷落點、每幀的讓位動畫（Drop／Move 共用）
│   ├── Tooltip.lua         圖示與宿主的提示、底部提示行
│   ├── Drop.lua            游標上有東西時：「+」格、預覽、落點
│   ├── Move.lua            選單內拖曳重排、拖出移除
│   ├── Turn.lua            轉向握把
│   ├── KeybindMode.lua     暴雪快速鍵位綁定模式整合
│   ├── Auto.lua            自動 flyout（消耗品七種、法師傳送兩種、自訂組合）
│   └── Diag.lua            /mfly debug、被擋動作監看
├── Options/                （視窗第一次開才建）
│   ├── Panel.lua           視窗骨架、戰鬥中的處理（紅字條＋反灰）、ctx
│   ├── Tab_Guide.lua       說明頁（第一頁）
│   ├── Tab_General.lua     大小、背景、外觀、行為選項
│   ├── Tab_Keys.lua        格位鍵、每顆圖示的鍵；按鍵擷取覆蓋層（Options.CaptureKey，圖示視窗也用）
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

標 ★ 的四支**不得呼叫任何 WoW API**（輸入輸出都是普通 table／數字／字串），離線測試直接 `dofile`。
檔案大小目標：單檔不超過約 800 行；撞 200 local／60 upvalue 之前先切檔或把常數收進表。

### 3.0 啟動序（A1 定案）

`PLAYER_LOGIN` 一次：`DB.Init()` →（**戰鬥中登入＝戰鬥中 /reload：以下整段延到 `PLAYER_REGEN_ENABLED`**，R1／F1-9）→ 衝突閘（同類插件已載入 → `ns.dormant = true`、聊天說明、**什麼都不啟動**）→ `Profiles.Init()`（設好 `ns.profile`）→ 跑 `ns.OnStart` 登記的函式 → `ns.Fire("Init")` → 首次載入（`db.seen`）5 秒後聊天印一行引導。

```lua
ns.OnStart(stage, fn)   -- stage: "data" | "secure" | "layout" | "ui"（ns.STAGES），數字小的先跑、同階段照登記順序
                        -- 每支 xpcall(fn, ns.ReportError) 隔離；啟動後才登記的當場跑；休眠時一律不跑
```
各階段放什麼：`data` 只碰 DB（自動 flyout 的種類表）；`secure` 建 root（一定脫戰，見上）；pager 與對暴雪動作按鈕的包裝**延到第一次佈置出 ≥1 個 flyout**（決策 R1-3）；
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
    （main 不在清單時先算進上限再補回第一格、指定位置跟著往後挪一格；失敗時清單不動——R1 低-2）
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
A.MacroIndexOfAction(slot, id, sub) → 巨集編號（A2：子類型 "spell" 時 id 是法術編號，改用格子上的名稱找）
A.Icon(e)（永遠有值）/ Name(e) / Count(e)（可能秘密：SetText 包 pcall）
A.Cooldown(e, sp?, it?) → "duration", obj | "time", start, dur, modRate | nil；A.Charges(e, sp?) → durationObj
A.Usable(e, sp?, it?) → usable, noMana（nil＝不知道）；A.InRange(e, unit, sp?, it?) → bool|nil；A.Have(e) → bool|nil
  （sp／it＝呼叫端先算好的 SpellOf／ItemOf，false＝沒有、nil＝自己算；R1 效能 H1）
A.InvalidateMacros()：巨集索引快取失效（UPDATE_MACROS、我們自己建／改／刪巨集之後；巨集數量變了也自己重建）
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

### 3.7 Secure（A2 定案）
```
Snippets.SUBS[名] = 字串（裝成 root 的 "sub-<名>"）；Snippets.HOST_CLICK_PRE … PAGER_STATE（殼）、PAGER_DRIVER
Snippets.STATE = {}（片段允許的環境全域：刻意是空的）；Snippets.ST（跨呼叫狀態屬性名，reset 清的那張）
Snippets.MENU/GRIP/TAIL/ENTRY/ROOT/PAGER（框名前綴）；Snippets.GEOM（= Shape.M）；Snippets.ENTRY_ATTRS（"type;spell;…;ident;alias;ekey;help;harm"）

Root.Init()；Root.frame；Root.Get(name)；Root.Set(name, v) → bool（值沒變不寫；戰鬥中 false）；Root.writes（真的寫了幾次）
Root.Ref(label, frame)；Root.Run(body)；Root.Sub(名, …) → bool（脫戰叫子程序；參數只收數字／字串／布林／nil、最多 4 個；
  名稱與參數寫進 root 的 rs-call／rs-a1..4，Execute 同一條固定字串——受限環境照字串快取編譯，R1 效能 L5）
Root.Wrap(frame, script, pre, post) → ok（Root.wraps["名:script"] 記成敗；pcall 之外再看 script 有沒有換成暴雪的包裝，R1 secure L1）
Root.Guard(key, fn) → bool（戰鬥中記 pending，同 key 只留最後一個；脫戰依序結算）；Root.Pending() → { key… }
Root.On(method, fn)：片段 owner:CallMethod 的接收者。method ∈ Root.METHODS：
  OnOpen(f) OnShut(f) OnHome(f, 按鈕名) OnUnhome(f, 按鈕名, why) OnPlaced(f, side, run, scale)
  OnPicked(f, i) OnChanged(f, why) OnRefused(f, reason) OnHostMenu(f)
  OnDropRequest(f, where, i) OnDragRequest(f, i) OnEntryPlace(f, i) OnTailClick(f)
  why（OnUnhome）："carried"|"asleep"|"bumped"|"dissolved"|"lost"|"reset"；why（OnChanged）："add"|"replace"|"swap"|"remove"|"dissolved"
  ⚠ 接收者跑在片段執行中途：**不准同步 Root.Run／Sub**（要動屬性用 Layout.Later 延一幀）
廣播：ns.Fire("CombatStarting")（PLAYER_REGEN_DISABLED，同步）、ns.Fire("CombatEnded", flushedKeys)（reset、pending 結算之後）

Frames.Ensure(f) → set|nil；Frames.Get(f)；Frames.Entry(f, i)；Frames.count；Frames.EnableTail(on)
Frames.Art(frame) → 美術層（普通子框；外觀全畫在這，戰鬥中改位置不會被擋）
  set = { f, menu, grip, tail, entries = { [1..12] } }；建好廣播 ns.Fire("FramesCreated", f, set)
Pager.Init()（第一次佈置出 flyout 時由 Layout 叫）；Pager.Refresh()；Pager.frame；Pager.driver（狀態驅動器註冊成功沒）
```

### 3.8 Modules（A2 定案）
```
Layout.All(reason) → ok, real；Layout.One(f)（戰鬥中＝排整套）；Layout.Shut()；Layout.Soon(reason)（0.2 秒合併）；Layout.Later(fn, a, b, c)（延一幀）
Layout.Harvest(f, force) → "kept"|"changed"|"deleted"|nil（force＝登出時戰鬥中也讀）；Layout.EntryAt(f, i) → entry；Layout.IdentOf(e)；Layout.Delete(fly)
Layout.FlyKey(fly)（Model.FlyKey 的快取）；Layout.SaveChar(prune)（chars.hosts／last／laid）；Layout.SlotSig(slot)（便宜的動作格身分）
Layout.PublishButtons()／PublishGlobals(p)／CharRecord()；Layout.Wrapped()；Layout.OnClickOutside()；Layout.SAFE_ACTION_TYPES
（A2 的 Layout.DropFromCursor／TakeOut 在 A4 拿掉，Drop／Move 接手）
Layout.KeysChanged() → bool（逐一比上次發佈時 GetBindingKey 的原始回傳，不建表）；Layout.WrapButtons()
Layout.rt = { fly, host, hostOf, why, vis, byIdent, dirty, hostSlot, pageSlot, lostKeys, slotSig, combatDirty, nfly }
  ★純函式：Layout.LeadOf(kind, id, sub)、LeadFromEntry(e)、MenuLevel(levels)、Merge(full, vis, newVis)、KeyList(keys)、FromIdent(ident, macroInfo)
廣播：ns.Fire("Laid", reason, f?)（佈置完）、ns.Fire("Ready")（登入就緒序結束）；ns.ready

Follow.KeyOf(e)；Follow.Scan() → { [key] = { {name, shown, paged, slot, bar}… } }
Follow.Resolve(fly, scan, taken, remembered) → 按鈕名|nil, why（"asleep"|"carried"|"lost"|"discard"）, cand, moved
  （remembered＝chars.hosts 記的上次宿主，執行期沒有 hostOf 時當目前的宿主；moved＝這次算不算玩家搬了它——只有那時才改共用存檔的格號）
Follow.carry[fly] = { exclude, hidden, t, combat }；Follow.DISCARD_DELAY（0.2）、SLOT_DELAY（0.1）
  ★純函式：Follow.Pick(cands, current, exclude, taken)、Follow.AfterDrop(cands, exclude, hostHidden, taken)

Display.Refresh(f)；Display.Update(f)；Display.Range(f)；Display.KeyText(key)
  （片段回呼與佈置完只重畫**開著的**選單，關著的記過期、打開時整組重畫；R1 效能 M4）
  每顆 entry 上：mfIcon mfCooldown mfCharge mfHotkey mfCount mfEntry mfKey
Skin.Apply(f)；Skin.ApplyAll()；Skin.Current()；Skin.Relayout(f)；Skin.ShowTail(on)
  每顆 entry 上：mfBorder mfHover mfPushed mfFrame mfMask；menu：mfBg mfBorder；tail：mfBg mfBorder mfPlus
HostOverlay.Parts[f] = { art, arrow, ring, side, host, open, hover, down, under, icon, cd, count, name, plus, kind, what, entry, empty }
HostOverlay.Refresh(f)（箭頭、外圈、戰鬥中的「+」）；HostOverlay.Paint(f)／PaintAll()（名稱與疊圖）
  ★HostOverlay.Pick({ empty, pending, showLast, mode, last, lastIn, icon }) → "empty"|"entry"|"last"|"custom"|nil
  HostOverlay.Want(fly, p?, char?, empty?) → kind, entry|icon；HostOverlay.Shown(f) → kind, entry|icon
  HostOverlay.DropHint(on)；HostOverlay.SetEmpty(f, icon|nil)（A4 的 Auto 叫）
  HostOverlay.UseEntry(f, i) → bool（真的換格；戰鬥中先換圖、Root.Guard 脫戰補做）；HostOverlay.RestoreFirst(f) → bool
  HostOverlay.Watch()／UpdateCooldowns()（Display 的高頻事件閘）；HostOverlay.SetHover(f|nil)（Tooltip 的 SetAction 掛勾叫）
Display.SetWatch(key, on)（選單關著也要聽冷卻類事件的理由）；Display.Tint(e)
```

### 3.9 Modules（A3 定案）
```
Gap.M；Gap.Geom(f) → g｜nil（脫戰讀 root 屬性）
  ★Gap.Cell(g, k)、Gap.Rect(g, count)、Gap.Hit(g, n, gap, x, y) → "between"|"center"|"tail"|nil, i
  ★Gap.Dwell(st, where, i, now, delay)、Gap.Order(n, skip, gap)
  Gap.Begin(f, { skip, update = fn(sess, now), onDrop = fn(f) }) → sess；Gap.Target(sess, gap, hi, icon?, alpha?)
  Gap.Mouse(sess) → x, y；Gap.CellOnScreen(sess, k)；Gap.End(restore, deferred)；Gap.Step(elapsed)；Gap.sess
Drop.cur；Drop.plate；Drop.Active()；Drop.CommitPlate()；Drop.CommitMenu(f, where?, i?)；Drop.IsFull(f)（count ≥ cap）
Drop.GRACE／GAP_DWELL／CENTER_DWELL／PLATE_DWELL（0.15，R1-2）
  ★Drop.Verdict(fly, e, main, base?) → "new"|"add"|"full"|"dupe"|"auto"|"same"|"invalid"
  ★Drop.PlateAt(x, y, w, h, side, hosted, sw, sh) → cx, cy, side；★Drop.PlateAvoid(…, rects)；★Drop.Overlaps(cx, cy, w, h, rects)
  ★Drop.InUnion(…)；★Drop.FromSnippet(where, i)
Move.Start(f, i)；Move.Cancel(deferred)；Move.Active()；Move.LAND／GAP_DWELL／CENTER_DWELL／SHRINK
  ★Move.Result(n, from, gap, hi) → 新的顯示順序；★Move.Outside(g, n, x, y, margin)
Turn.Active()；Turn.Cancel()；Turn.IsMouseOver()；★Turn.Step(st, candId, candD2, curD2, now, hold?)；Turn.HOLD = 0.08、LINGER = 0.4
Tooltip.Entry(e)；Tooltip.Host(tip, f)
  ★Tooltip.Hints({ auto, locked, mod, last })、Tooltip.HostHints(combat)、Tooltip.Anchor(side, run, rightHalf)
KeybindMode.Active()；KeybindMode.EntryTip(e)；KeybindMode.Key(input)
  ★KeybindMode.Compose(input, alt, ctrl, shift, meta) → 鍵｜"clear"｜nil；★Snapshot(snap, fly)；★Restore(snap)
```
各模組自己的 `PLAYER_REGEN_DISABLED`（`CombatStarting`）收尾都是同步的：Gap 排回原位、Drop 收預覽、Move 取消、Turn 還原形狀、KeybindMode 收滾輪與輪詢。

### 3.10 A4 定案
```
AutoRules（★）：ITEM_KINDS／MAGE_KINDS／BUILTIN／MAX_MIXES(7)／MAX_NAME(16)／SUB／EXTRA_SUBS
  IsBuiltin／IsMix／IsMage／IsPart；Classify(info) → 成分|nil；Fits(info, level)；Less(a, b)；Deal(parts, byPart, max) → { info… }
  Utf8Len／Utf8Sub；DefaultName(names, max)；MixKey(parts)；Body(code)／Parse(body)；MacroName(base, taken)
  Bodies(list)／MacroEdits(before, after)；SpellOrder(flyouts)
Auto：CODES；Available／Name／Icon／Texture／EmptyText(code)；Pickup(code)；FromSlash(word)；Content(code)；Refresh(reason, noLayout)
  MacroWindowOpen()（巨集視窗開著時不建／改／刪巨集，紅字請玩家先關，R1 secure M5）
  Mixes()／CreateMix(parts) → code, err("empty"|"exists"|"max")／DeleteMix(code)／SetLook(code, name, icon)；PartName／PARTS()
  MacroOf(code) → index, name, icon, body；SyncMacros() → changed
Diag：Note(kind, text)；Lines()；Summary()；blocked
Keys.Capture(input, alt, ctrl, shift, meta) → "cancel"|"clear"|鍵|nil（★）
Profiles：mgr:Choices("use"|"copyfrom"|"delete")、mgr:CanRename()
DB：NAME_MAX(16)／TIP_MAX(200)／TIP_MODES／HOST_ICONS；ValidAuto(code)；CleanText(s, max)；NormalizeLook(fly)
Skin：Sample(parent)／LayoutSample(set, host, n, shape, { tail, size })／PaintSample(set)；TailState 也收 set
Display：BuildEntry(e)（＝實際零件）／SampleEntry(e, icon, key, state)
HostOverlay：Sample(parent, host)／PaintSample(part, side, open, w, h)；SetEmpty 值沒變不重畫
Options：Open(tab)／IsShown()／panel／FORM_W／PANEL_W／MakeCtx(apply)／PEACE／BACK／Refreshers(list)／RefreshEverything()
  CaptureKey(prompt, done, ended)／CancelCapture()／Capturing()／KeyText(key)
Confirm：Show(spec)／Accept()／Cancel()／current／Build()
IconWindow：Open(f)／OpenMix(code)／Close()／Accept()；LoadIcons() → 張數；Frame()（測試用）
  ★Draft(fly, vis)／SetDraftKey(d, orig, key)／Commit(fly, d) → ops／Match(icon, q)
ns.TipText(tip, text, r, g, b, wrap)：提示框第一行（ClearLines＋AddLine，不用 12.2 標成保護的 SetText）
全域 MiliUIFlyoutsAPI：Watch(fn) → 取消函式；FlyoutOf(按鈕名)；KeyTarget(按鈕名, 鍵)；Toggle(按鈕名)；IsOpen()；version
廣播（A4）：ns.Fire("SkinChanged")、"OptionsShown"／"OptionsHidden"／"OptionsLaid"
```
A2 的 `Layout.DropFromCursor`／`TakeOut`／`Layout.takeover` 在 A4 拿掉（決策 A4-8）。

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
      rangeTint = false,                  -- A3：超出射程整顆染紅（預設只染鍵位文字，跟暴雪快捷列一樣）
      spotKeys = { [1..12] = 鍵名 }?,     -- 沒有＝預設 1 2 3 4 5 6 7 8 9 0 - =
  } },
  chars  = { [角色鍵] = { profile = 名稱, name = 顯示名, laid = { [宿主名] = { way, scale } }, last = { [flyout 身分] = entry },
               hosts = { [flyout 身分] = { [第幾個同身分的 flyout] = 按鈕名 } } } },   -- hosts：R1（決策 R1-1）
  moved  = { [舊名] = 新名 },
  hints  = true,                          -- 提示底部提示行，帳號層
  mixes  = { list = { { id = "mix1", parts = { "food", "c8", … }, name?, icon? }, … }, next = n },   -- 自訂的自動 flyout，帳號層，最多 7
  diag   = { { line, t, n? }, … },        -- 診斷記錄（最近 60 行；A4）
  seen   = true,                          -- 首次提示印過沒
  optionsWindow = { x, y },               -- 設定視窗位置（A4）
  optionsTab = "guide"|…,                 -- 上次看的設定分頁（R1；沒有＝第一次開，停在說明頁）
}
```

- **宿主框名存每角色**（R1 推翻原設計，決策 R1-1）：`chars[…].hosts` 記「這個角色上次把它掛在哪顆」，同一個技能放兩顆時挑宿主才不會
  跳到列順序第一顆；不進設定檔（可能被列配置不同的角色共用）。宿主仍以 `main`（＋`slot`）為準，框名只是「目前的宿主」的提示。
  同一個 FlyKey 的 flyout 照在設定檔裡的出現順序各記一筆。`slot` 只在「這個角色知道它在哪、或剛從手上放下」時才改（共用設定檔不被被動改寫）。
  每次佈置後重建（只留目前設定檔的 flyout）；登入就緒與登出時順手清掉 `last`（看所有設定檔）與 `laid` 的孤兒。
- 「隱藏沒有的物品」不改存檔：`entries` 永遠是完整清單，可見子集在執行期算（Model.Visible）。
- 「上次用的」是每角色的執行期狀態，存 `chars`，不進設定檔。
- 宿主的自訂（A3 讀、A4 的圖示視窗寫）：`name`（宿主上的名稱，蓋在原生巨集名稱的位置）、`icon`（自訂圖；疊圖不換動作）、
  `tipMode`＝`"name"`（只顯示名稱，沒取名＝不出提示）｜`"text"`（名稱＋`tip`）｜`nil`（技能本身；疊著上次用的就是那一顆）、
  `hostIcon`＝`"last"`（＝這個 flyout 的 showLast 開）｜`"entry"`（宿主格**真的換成**選單裡某一顆，原本的 main 記在 `first`）｜`"custom"`｜`nil`。
  優先序（HostOverlay.Pick）：空了的灰圖 → 戰鬥中選的那顆（待補做）→ 上次用的（還在選單裡才算）→ 自訂圖 → 原本的。
  選「自訂圖」時 A4 要順手把 `showLast` 設成 false（不然全域開著時上次用的會蓋過它）。
- 角色鍵：GUID；拿不到或是秘密值時用「名字-伺服器」。`chars[…].name` 是顯示名（設定檔頁列「還有誰在用」；只在本機 SV，`/mfly debug` 不印）。
- `flyouts[].shape` 存檔形狀同 `Shape`（`{ side, run, mid }`）；存檔裡的鍵一律是 `Keys.Normalize` 過的。
- 圖示種類：`spell`／`item`（玩具執行期判斷）／`macro`（名稱＋內文）／`mount`／`battlepet`／`equipmentset`／`outfit`。
- 新插件沒有舊資料，**不寫遷移表**；`dbVersion` 從 1 起。日後要遷移先問使用者（套組規矩）。
- 自動 flyout 的記錄：`{ auto = 代號, main = { kind = "macro", id = 巨集名, text = "#mfly:代號" }, entries = 執行期填 }`；
  `entries` 不含宿主巨集本身（它不施放任何東西）。代號不合法的整筆丟（DB.ValidAuto）；組合被刪了，下次重整清掉。
- A4 的清洗（DB.NormalizeLook）：`name` ≤16 字、`tip` ≤200 字（拿掉 `|` 與引號、換行換空白）；`tipMode`／`hostIcon` 只收合法值；
  `hostIcon="entry"` 沒有 `first`、`"custom"` 沒有 `icon` 就清掉。

## 5. Secure 引擎

### 5.1 框

| 框 | 模板 | 名稱 | 備註 |
|---|---|---|---|
| root | `SecureHandlerBaseTemplate` | `MiliUIFlyoutsRoot` | 隱藏；所有屬性與片段的 `owner`；綁定的擁有者 |
| menu×N | `SecureHandlerBaseTemplate` | `MiliUIFlyoutsMenu<f>` | parent UIParent；錨在宿主 CENTER、`SetScale`、strata 跟宿主、level＝`mlevel`（片段 place 設）；整塊吃滑鼠（圖示間的縫不穿透） |
| entry×12 | `SecureActionButtonTemplate` | `MiliUIFlyoutsEntry<f>_<i>` | parent menu；AnyDown＋AnyUp；拖 LeftButton；`fly`／`idx` 屬性；`checkselfcast`／`checkfocuscast` |
| tail×N | `SecureActionButtonTemplate`（不設 type） | `MiliUIFlyoutsTail<f>` | 選單尾端外側的「+」格，parent menu；平時不吃滑鼠（§6.3） |
| grip×N | `SecureActionButtonTemplate`（不設 type） | `MiliUIFlyoutsGrip<f>` | 建立時 parent UIParent，片段 home 時 `SetParent(宿主)`；宿主的鍵、關閉鍵的點擊靶；戰鬥中的備用落點 |
| pager | `SecureHandlerStateTemplate` | `MiliUIFlyoutsPager` | 追主列換頁（`Snippets.PAGER_DRIVER`） |

全部脫戰建立、只建不丟（用到第 f 個 flyout 才建第 f 組）。外觀一律畫在各框的「美術層」（`Frames.Art`：普通子框，不吃滑鼠）——
子框不繼承保護，戰鬥中換宿主／換方向時改貼圖位置不會被擋；保護框本身只有片段在動。

### 5.2 屬性命名（root 上）

以 `Secure/Snippets.lua` 檔頭為準，這裡是同一份：

| 範圍 | 屬性 |
|---|---|
| 全域 | `open`（開著的 f）`size` `twice` `mousecast` `mousemod` `barslocked` `carrying`（脫戰游標有東西）`binding`（A3 快速鍵位綁定模式）`plugindrag`（A3 接手脫戰拖放）`nfly` `defkeys`（`";1;2;…;"`）`ckeys`（`";ESCAPE;"`）`spot<i>` `mlevel` `page` `petbattle`／`nobars`（R1：寵物對戰／載具・覆蓋列・附身，page 子程序寫）`rs-call` `rs-a1..4`（Root.Sub 的固定呼叫口） |
| flyout f | `host<f>`（掛在哪顆）`count<f>`（選單上看得到的顆數）`cap<f>`（R1：戰鬥中最多看得到幾顆＝12 減「隱藏沒有的」藏著的）`shape<f>`（形狀 id；沒有＝自動）`lead<f>`（main 的動作格身分）`auto<f>` `slot<f>`（主快捷列的絕對格號）`gone<f>`（戰鬥中解散）`holds<f>`（`";spell:1;item:2;"`）`lastid<f>`（R1：佈置時照 chars.last 換算）`side<f>` `run<f>` `ek<f>_<i>`（第 i 顆分到的鍵）`pk<f>_<j>`／`pe<f>_<j>`／`pkn<f>`（挑選鍵計畫：鍵 → 第幾顆，含修飾鍵版本）`pkb<f>`（R1：計畫前幾條是本來的鍵，之後是自動補的修飾鍵版本，綁成按鍵名 `KeyMod`） |
| 按鈕名 | `host-<名>`（→ f）`slot-<名>`（目前的絕對格號；主列由 page 子程序更新）`paged-<名>` `bkeys-<名>`（`";F;SHIFT-3;"`）`bw-<名>`／`bh-<名>`（UIParent 單位）`way-<名>`（自動方向的形狀 id）`gw-<名>`／`gh-<名>`（宿主自己單位的寬高）`bs-<名>`／`bl-<名>`（strata／level）——R1：片段不讀宿主 handle 的任何讀取方法（12.2 的存取限制會把碰過的框全設成 forbidden），宿主 handle 只當 SetPoint／SetParent 的相對框；frameref `b-<名>` |
| 格號 | `page-<絕對格號>`（→ f） |
| 跨呼叫狀態 | `st-held` `st-hkey` `st-picked` `st-armed` `st-carry` `st-setdown` `st-outf` `st-outi` `st-outid` `st-outkey`（R1：拖出那顆自己的鍵）（`reset` 清掉） |
| frameref | `menu<f>` `grip<f>` `tail<f>` `e<f>_<i>` `b-<名>` |
| entry 自己身上 | `fly` `idx` `ident`（`spell:1`／`item:2`／`macro:<編號>`／`mount:3`…）`alias`（基礎法術 `spell:<id>`）`ekey` `help` `harm` ＋施放屬性 |

身分有兩種，別混：**ident**（選單內容；巨集是 `macro:<巨集編號>`）與 **lead**（動作格；受限版 `GetActionInfo` 的 `kind:id`）。
lead 的規則（R1，片段的 `ident` 子程序與插件側 `Layout.LeadOf` **同一套**，測試逐種比對）：受限環境只對 spell／companion／item／macro／flyout／outfit
給編號（照抄暴雪的 safeActionTypes），其他（坐騎、戰寵、套裝…）插件側拿得到編號也只認種類；一鍵輔助（spell＋assistedcombat）只認 `assistedcombat`；
巨集沒有子類型時是 `macro:<巨集編號>`、帶 spell／item 子類型時只認 `macro`——`match` 對巨集寬鬆：有一邊只知道「是巨集」就當同一支。

### 5.3 片段

`Secure/Snippets.lua`＋`Snippets_Edit.lua` 匯出 `ns.Snippets`。

**子程序**（`root` 的 `sub-<名>`；片段裡 `owner:RunAttribute("sub-<名>", …)`，插件 Lua 脫戰用 `Root.Sub(名, …)`——**執行期只有這一份實作**，
`Shape.Layout`／`Keys.Assign`＋`Plan` 留給設定頁與測試逐格比對）：

| 名 | 做什麼 |
|---|---|
| `reset` | 清 `st-*` |
| `ident(slot)`／`match(f, id)`／`find(f, ident)` | 動作格身分、是不是 f 的 main、選單裡哪一格 |
| `shut(f?, nobind)`／`show(f)` | 開合（同時間只開一個）＋重綁＋通知；show 換開另一個時舊的 shut 不重綁（只綁一次）；寵物對戰中 show 不開 |
| `bind` | 整份重綁：宿主鍵 → grip；開著的：連按兩次 → 上次那顆、挑選鍵 → entry（自動補的修飾鍵版本按鍵名 `KeyMod`）、關閉鍵 → grip。寵物對戰中一個都不綁；載具／覆蓋列／附身時，不分頁的列上 grip 看不到（列藏了）的宿主不綁 |
| `keys(f)` | 挑選鍵分配＋計畫（含修飾鍵版本） |
| `place(f)` | 選單縮放／位置／大小、各格、「+」格、grip 的位置大小層級、選單 strata／level |
| `home(f, 名)`／`unhome(f, why)` | 掛上（grip SetParent、keys、place）／卸下 |
| `page` | 主列換頁：更新 `slot-ActionButtonN`、卸下別頁的、掛上這頁的；寫 `petbattle`／`nobars`（變了就重綁；進寵物對戰時關掉開著的選單） |
| `settle(名)` | 戰鬥中拖走／放下／點一下放下之後對照格子重新判斷（擠出來的跟著走、拿在手上的掛過去） |
| `setentry(f, i, kind, id, base)`／`copy(f, from, to)`／`rehold(f)`／`changed(f, why)` | 寫一格、搬一格、重建 holds、變動收尾 |
| `insert(f, pos, …)`／`remove(f, i)` | 插入（到 `cap<f>` 回 "full"）／移除（遞補；剩 ≤1 顆解散） |
| `refuse(f, why)`／`drop(f, where, i, kind, value, …)`／`dragout(f, i)` | 拒收通知、放下的判定與執行、拖出。R1：鍵跟著圖示走——拖出記 `st-outkey`；放回同一個選單的正中＝互換（兩顆各帶自己的鍵）、之間＝帶回自己的鍵；取代＝新的接手那一格的鍵（同脫戰的 Model.Replace） |

**殼**：`HOST_CLICK_PRE/POST`、`HOST_DRAG_PRE/POST`、`HOST_DROP_PRE/POST`、`GRIP_CLICK_PRE`、`GRIP_DROP_PRE`（grip 與 tail 共用）、`TAIL_CLICK_PRE`、
`ENTRY_CLICK_PRE/POST`、`ENTRY_DRAG_PRE`、`ENTRY_DROP_PRE`、`PAGER_STATE`。行為細節寫在各殼的註解。

規矩：
- **Lua 5.1 語法**；片段字串裡（連註解、字串字面）**不能出現 `function` 這個字與 `{` `}`**；只用白名單 API；字串函式用全域版（`strmatch`、`gmatch`），不用冒號方法。
- ✅ 已對原始碼查證（A1）：`RunAttribute` 的子程序與 WrapScript 的殼共用同一張工作環境。**A2 定案：環境全域一個都不用**（`STATE` 是空的），
  跨呼叫、跨片段的狀態全部走 root 的屬性（`st-*`），由 `reset` 清（脫戰結算時 Root 叫）。
- 「脫戰由插件 Lua 做、戰鬥中由片段做」的（宿主被拖走的跟隨）：殼開頭 `if not PlayerInCombat() then return end`。
- 片段結尾用 `owner:CallMethod("On<事>", …)` 通知插件（§3.7 的清單）。
- ⚠ 插件的 SecureActionButton 拿不到「這是滑鼠」的旗標（暴雪 `SecureActionButton_OnClick` 的 `isSecureAction` 只有暴雪自己的按鈕有），
  `useOnKeyDown` 屬性對滑鼠鍵盤一樣生效 ⇒ entry 的殼每次按下都要設（鍵盤 true、滑鼠 false）。

### 5.4 插件 Lua 側

- 所有會碰屬性／WrapScript／SetFrameRef／Execute／保護框幾何的函式走 `Root.Guard`：戰鬥中記 pending 回 false，脫戰結算。
- `PLAYER_REGEN_DISABLED`（鎖定前最後窗口，同步）：清 `carrying`／`binding`、tail 開滑鼠、排著還沒跑的跟隨整理當場做完（A3：收拖曳／預覽／轉向／等待按鍵）。
- `PLAYER_REGEN_ENABLED`：`reset` → pending 結算 → `CombatEnded` → Layout 整套重排（讀回戰鬥中改過的內容、拿在手上的判定）。
- 對暴雪按鈕：只 `WrapScript`（`pcall` 並記成敗）；**不 SetScript、不 HookScript、不寫欄位、不 SetAttribute**（A2、A3 都一個 HookScript 都沒掛）；
  `P.Size`／`P.Point` 會寫欄位，不准用在暴雪框上。我們的框錨到宿主、grip 掛成宿主的子框（單向，不讓暴雪的框多受限制）。
- **戰鬥中插件 Lua 不讀宿主**（12.2 的 `DenyTaintedAccessInCombatLockdown`）：戰鬥中的外觀只用片段 CallMethod 傳來的資料與自己的框。
- ⚠ **會在暴雪 secure 流程裡同步派送的事件**（`CURSOR_CHANGED`、`ACTIONBAR_SLOT_CHANGED`、`PLAYER_TARGET_CHANGED`、冷卻類、格線、`CVAR_UPDATE`）：
  處理器裡只記旗標，事情排到下一幀做（`.claude/notes/wow-121-addon-code-in-secure-stack.md` 入口 2）。
- ⚠ **CallMethod 接收者跑在片段執行中途**：只畫外觀、記帳；要動屬性一律 `Layout.Later` 延一幀（同一個 header 的工作環境還在用，也順便離開暴雪的點擊派送）。
- ⚠ 我們自己的優先覆蓋綁定（每次開合都重綁）也會觸發 `UPDATE_BINDINGS`：用 `GetBindingKey`（只看一般綁定）跟已發佈的 `bkeys-*` 比，有變才重排。
- grip「按下」的樣子不掛 `OnMouseDown`／`OnMouseUp`（排在 secure 點擊前面的插件 Lua 會染髒那次點擊，入口 7），改聽 `GLOBAL_MOUSE_DOWN/UP`（只在滑過箭頭時聽）。
- 包裝範圍（R1 改，決策 R1-3）：**第一次佈置出 ≥1 個 flyout 時**才對名單上每顆按鈕包一次（`OnClick`／`OnDragStart`／`OnReceiveDrag`），換頁驅動器也是那時才掛。
  沒建任何 flyout 的玩家一顆都不包。戰鬥中補不了，但新建只會發生在脫戰（「+」格、自動 flyout、斜線指令），佈置本身也只在脫戰跑（戰鬥中走 Root.Guard），
  所以「第一次需要」時一定來得及；設定檔切回零 flyout 時已包的不拆（拆了反而要再包）。
- **A3 碰到暴雪物件的地方（全部清單）**：`hooksecurefunc(GameTooltip, "SetAction")`（宿主提示改寫，A3-6）、
  `QuickKeybindFrame:HookScript("OnKeyDown")`＋`hooksecurefunc(QuickKeybindFrame, "CancelBinding")`（快速鍵位綁定，A3-7）、
  宿主的 `Name`／`Count`／`cooldown`／`chargeCooldown` 這幾個 region 的 `SetAlpha(0／1)`（脫戰記下 region、可還原，A3-8）、
  `PlaceAction`（宿主換成選單裡某一顆，脫戰，A3-15）。暴雪**動作按鈕**本身仍然一個掛勾都沒有。
  R1 加的：`GameTooltip:HookScript("OnHide")`（宿主疊圖的「滑過亮」熄掉，F1-11）。巨集視窗（`MacroFrame`）只讀 `IsShown`，開著時不建／改／刪巨集。
- **plugindrag 登入後一直開著**（Drop 的 ui 階段）：脫戰時 entry／tail／grip 的拖放殼只 `CallMethod`（`OnDropRequest`／`OnDragRequest`）並吃掉事件，
  `st-setdown` 照記（放開那一下照樣吃掉）；Drop／Move 做預覽與存檔（A2 的最小版在 A4 拿掉）。戰鬥中照舊全由片段做。
- 我們自己的 secure 框上 A3 掛的：entry／tail／grip 的 `OnEnter`／`OnLeave`（HookScript）、menu 的 `OnReceiveDrag`（SetScript；接住落在縫裡的放下）、
  快速鍵位綁定模式期間 entry 的 `OnMouseWheel`。**沒有** `OnMouseDown`／`OnMouseUp`／`PreClick`（會排在 secure 點擊前面）。

## 6. 行為

完整行為以功能對照表為準（§2 建立與編輯、§3 開合與施法、§4 排版、§5 顯示、§6 自動、§7 圖示視窗、§8 快捷鍵、§9 設定）。
以下只列**跟對照表不同或要特別說明**的。

### 6.1 開合與施法（預設跟對照表一致）
- 左鍵放開點宿主＝切換；宿主自己的技能是第一格。按宿主快捷鍵＝開；按住期間可連挑；ESC 關。
- 鍵盤挑選按下即施放、放開才關（按下就關的話，放開會落到玩家原本綁在那個鍵上的快捷列）；滑鼠放開施放並關（才能從按下轉成拖曳）。
- R1：**蓄力法術**（喚能師，`pressAndHoldAction`）用滑鼠點：按下就施放、放開交給按鈕（遊戲照 `typerelease` 放開蓄力）；這幾顆不能從按下直接拖，
  要按住「拿起動作」修飾鍵（按著修飾鍵的點擊不施放），提示行照「鎖定快捷列」那句寫（決策 R1-6、F1-5）。
- R1：游標拿著東西（脫戰）時，**滑鼠**點圖示＝取代；**鍵盤**照常施放（順手按 2 不換掉第 2 格）。
- R1：自動補的修飾鍵版本（宿主鍵 `ALT-Q` 時的 `ALT-1`…）按鍵名 `KeyMod`，不做自我／專注施法的修飾鍵判斷（F1-7）。
- R1：**寵物對戰**期間宿主的鍵一個都不綁、選單不開（主快捷列的 1–6 讓給寵物技能，決策 R1-5）。
- R1：戰鬥中拿起宿主的技能後丟到地上：之後點**有 flyout 的宿主**時「按下」吃掉（不施放那顆宿主的技能）、放開交還給遊戲並自我修復（F1-6）。
- ESC 等關閉鍵：放開時關（按下就關的話，放開會落到遊戲選單）。grip 滑鼠左鍵：按下時切換。
- 連按兩次（`twice`）：開著、沒在按住時，宿主的鍵改綁到上次那顆 → 再按＝施放上次那顆（按下施放、放開關）；那個鍵同時是挑選鍵時仍是挑選鍵。
- **新增選項「點選單外面就關閉」**（預設開，僅脫戰有效：`GLOBAL_MOUSE_DOWN` 落點不在我們這個 flyout 的框上就 `Shut`——選單**與它的子孫**（圖示、尾端「+」、轉向握把、讓位的空位格）、grip、宿主、「+」放置格；
  R1 改成沿滑鼠焦點的父框往上找，原本只看三個框自己的矩形，握把與尾端「+」在選單矩形外會被當成外面；戰鬥中插件關不了保護框，維持原行為並在選項說明寫明）。
- 右鍵宿主：脫戰開圖示視窗；**戰鬥中不開**。
- 滑鼠指向施法（R1 改，審查 secure L2）：增益對可協助、傷害對可攻擊、兩種都是的看游標下能打或能幫；**兩種都不是**（自我增益、地面法術、多數消耗品）不改目標，跟暴雪的快捷列一樣。

### 6.2 挑選鍵
- 預設 `1 2 3 4 5 6 7 8 9 0 - =`；分配順序：圖示自己的鍵 → 設定檔的格位鍵 → 預設鍵（被佔就取下一個沒人用的）。
- 只在選單開著時以優先覆蓋綁定存在。宿主的鍵帶修飾鍵時，一併綁修飾鍵版本。宿主的鍵同時是挑選鍵時的按住處理（對照表 §3.2、地雷 24）。
- 設定：設定視窗「按鍵」頁（按鍵擷取控件照 `MiliUI_Focus` 的 `BuildHotkeyRow`）＋暴雪快速鍵位綁定模式（滑鼠停在圖示上按鍵）。

### 6.3 「+」放置格（A3 實作：Drop.lua＋Gap.lua）
- **脫戰、選單關著**：游標上有可收的東西、滑到名單上的按鈕（格子裡有可當宿主的動作）**停 0.15 秒**時，在它旁邊（flyout 會開出去的那一側，貼齊、同尺寸）顯示「+」格（普通框，`Modules/Drop.lua`）。同時間只顯示一顆（目前滑到的那顆）；滑鼠從按鈕移到「+」格途中不消失（按鈕∪格的聯集範圍＋0.25 秒寬限）。
  R1（決策 R1-2、F1-10）：預設那一側會蓋住另一顆看得到的動作按鈕時換到對側（兩側都蓋住才留在預設側；剛好貼齊的鄰居不算）。放到「+」格而那就是它自己＝只清游標。
  放上去：按鈕沒有 flyout＝以現有動作為 main 新建〔原動作, 新的〕；已有 flyout＝**加在最後**。放在按鈕本身仍是遊戲原生的替換。
- **選單開著（脫戰或戰鬥中）**：選單尾端外側一格就是「+」（`tail` 框，secure，parent menu）。游標上有東西時畫出來（只動貼圖 alpha，戰鬥中可做）；放上去＝加在最後。要插在特定位置就放在兩顆圖示之間（對照表 §2.2）。
  tail 格平時不吃滑鼠（脫戰由插件依游標狀態開關；`PLAYER_REGEN_DISABLED` 時一律打開，脫戰再照游標狀態收回）。
- **戰鬥中、選單關著**：不能新建。grip 是備用落點（放上去＝加在最後）；提示行告知「先點開選單，再放到尾端的 +」。
- 「+」的樣子：跟目前外觀同一套框（黑框／職業色邊／原生），中央用 `CreateLine` 畫十字（線粗 `P.Scale`），滑入時提亮；滿了變紅並提示。層級跟宿主同 strata，不穿透蓋在列上的視窗。
- A3 定案的細節：
  - 「+」格貼在 flyout 會開出去那側（有 flyout 看 `side<f>`，沒有看 `way-<名>`），間距 2；已有 flyout 的再讓開 grip 露在外面的那一截（宿主寬 × 0.15）；出界就換到對面。
    滑入時底亮一階、十字換成游標那顆的圖（預覽）；`full`／`dupe`／`auto`／`same`（放它自己）變紅，提示說明原因；放下被拒時紅字。
  - 開著的選單（脫戰）：游標滑進選單＝讓位預覽（Gap）。空位停 0.08 秒才移動、停在某顆正中 0.15 秒亮起「取代」；空位兩側都算「留在原地」（不來回跳）。
    放下＝插在空位（空位上的殘影格與選單底都接得住）／正中＝取代、舊的回游標／尾端「+」＝加在最後。滿了不讓位、尾端紅；自動 flyout 全紅。
  - 戰鬥中游標上有可收的東西（法術／物品／巨集）：所有掛著、沒滿、不是自動的 grip 把箭頭換成「+」、外圈亮；滑上去的提示寫「放在這裡加到最後面；要放在別的位置，先點開選單」。

### 6.3.1 選單內拖曳（A3：Move.lua）
- 脫戰拖選單裡的圖示：浮起（TOOLTIP strata、0.9 倍）跟著游標，其餘讓位；停在兩顆之間 0.12 秒空位移過去、停在正中 0.2 秒＝互換（目標亮起、空位顯示它的半透明殘影）；
  放開後浮起的圖示滑 0.12 秒到落點才寫存檔（畫面不跳）。拖出選單（含尾端與空位的範圍再寬半顆）＝**當下**從選單拿掉、真的拿到游標上，
  之後交給 Drop（放到快捷列、放回選單照落點加回、放在空地＝就此移除）；只剩一顆就解散。
- 「鎖定快捷列」時要按住「拿起動作」修飾鍵（提示行跟著寫「Shift-拖曳」）；自動 flyout 不能拖。

### 6.3.2 轉向握把（A3：Turn.lua）
- 脫戰、選單開著、滑鼠在選單／宿主／grip／握把附近（離開多留 0.4 秒）、游標空、沒在拖或預覽、不在快速鍵位綁定模式時，選單遠端外面出現一顆小握把（≡）。
- 按住拖：取離游標最近且整條不出界的形狀；要「距離平方 < 目前 × 0.6」而且同一個候選停 0.08 秒才換。拖的過程只改 `shape<f>`＋片段 place；放開才寫存檔
  （`Shape.Normalize`：直直往外＋等於自動方向＝清成 nil）。進戰同步還原原本的形狀。

### 6.3.3 提示（A3：Tooltip.lua）
- 圖示：原生提示＋灰字提示行（`db.hints`，帳號層）：「（Shift-）拖曳可以移動，拖出選單就移除」；倒數第二顆另寫「拿掉這一顆，這個彈出列就會解散」；自動的只寫「內容會自動填入」。
  提示放在不擋住其他圖示的那一側（橫排放上下、直排放左右）。游標上有東西、拖曳／預覽／轉向中不出。
- 宿主：照 `tipMode` 改寫；疊著上次用的＝那一顆的提示；底部灰字「右鍵：圖示、名稱與滑鼠提示」（戰鬥中不寫）「提示可以在 /mfly 關掉」。

### 6.3.4 快速鍵位綁定模式（A3：KeybindMode.lua）
- 照對照表 §8.3：滑過宿主自動開選單；滑到圖示上按鍵（含修飾鍵、側鍵、中鍵、滾輪）＝這顆自己的鍵；Backspace／Delete＝還原成格位鍵；
  取消＝這次改過的全部還原（第一次改某個 flyout 前快照）；自動 flyout 的鍵跟著格位，不收。

### 6.4 外觀（`Modules/Skin.lua`）
- `black`（預設）：選單底 0.06 灰、alpha 0.85、1px 純黑邊；圖示直角、`SetTexCoord(0.08, 0.92, 0.08, 0.92)`、1px 純黑邊；滑過＝白色 ADD 薄膜（明暗），按下＝壓暗；不用職業色。
- `class`：套組 HUD 皮（黑透明底＋1px 職業色邊；數值照慣例文件 §2.8）。
- `blizzard`：圓角遮罩＋原生框美術（`UI-HUD-ActionBar-IconFrame` 系列四張）。atlas 一律先 `C_Texture.GetAtlasInfo` 確認存在，缺任何一張就整套退回 `black`。
  選單底只鋪半透明黑（α0.55）、不畫邊。**不讀內建 SpellFlyout 的框**（12.2 改版）。
- 「+」格：同一套框、底比選單亮一階（0.15）、白十字（`CreateLine`，`P.Scale(2)`）；游標上有東西時才看得到（只動美術層 alpha，戰鬥中可以）。
- grip 箭頭：兩條 `CreateLine` 的 V（`P.Scale(2)`），指向開出去的方向、開著時反指；閒置 α0.75、滑過／開著 1、按下 0.6 並下移 1。
  宿主外圈 1px（`P.Pixel(1, 美術層)`）：滑過 grip 或開著時亮；黑框／原生用金色、職業色邊用職業色。
- 1px 邊一律照 `.claude/notes/wow-1px-border-rules.md`：`P.Pixel`、顯示時換算、自建貼圖過 `P.NoSnap`。選單會被縮放（跟宿主大小），這正是規則要防的情況。
- 冷卻轉圈、鍵位文字（右上）、數量（右下）、射程（鍵位文字變紅／沒有鍵位時畫點）、可用性（缺能量偏藍、不可用灰）。
- 選單大小 50%–200%；「跟宿主一樣大」按鈕。背景可關、可調透明度。
- 切外觀不需要重載、不需要脫戰（只動貼圖）。

### 6.5 設定視窗（A4）
- 共用層 `W.CreateOptionsWindow`（700×500）；分頁：說明（預設）／一般／按鍵／自動／設定檔／關於。框全部第一次開才建；檔案層只登記回呼。
- 控件說明照套組規矩（下一列灰字、不用 hint；按鈕文字不加刪節號；主按鈕一塊最多一顆）。
- **戰鬥中**（A4-3）：視窗照開；分頁標題列右側一條紅字「戰鬥中：反灰的設定要脫離戰鬥才能改」（R1：插件自己的字串，不蓋到標題底線與內容；進戰時順手收下拉）；會動 secure 狀態的控件反灰（requires＝`Options.PEACE`）。
- 每次開 `/mfly`（R1）：第一次停在說明頁，之後停在上次看的那一頁（`db.optionsTab`）。
  一般頁戰鬥中仍可改：外觀、背景與透明度、顯示上次用的、點外面關閉、射程染色、提示行；反灰：大小、跟快捷鍵一樣大、連按兩次、隱藏沒有的、等級排序。
  按鍵／自動／設定檔三頁整頁反灰。按鍵擷取進戰同步取消。
- **說明**：四步（拖到「+」→ 點開 → 按 1／2／3 → 拖曳重排／移除／加入），示意走實際的繪製函式（A4-4），切外觀立刻跟著變；
  下面一張「戰鬥中可以／只能在非戰鬥中」的對照表。
- **一般**：大小滑桿 50–200%（5%）＋「跟快捷鍵一樣大」（150%）；外觀三選一＋小預覽；背景開關與透明度；連按兩次（開之前自己的確認框，A4-12）；
  宿主顯示上次用的；隱藏沒有的物品；等級排序（只在永恆版出現）；點外面關閉（說明寫明僅脫戰）；射程整顆染色；提示行（帳號層）。
- **按鍵**：12 個格位鍵（點一下等按鍵；右鍵或「預設」鈕還原）；每個掛在列上的 flyout 展開成各顆圖示的列（自己的鍵／灰字的格位鍵；右鍵或「清除」還原）。
  自動 flyout 的列只顯示（A4-7）。擷取規則：Keys.Capture（鍵盤＋修飾鍵、滑鼠第 3 鍵以上、滾輪；單獨修飾鍵不算；ESC／左右鍵取消；Backspace／Delete 還原）。
  擷取用蓋滿畫面的覆蓋層 Show／Hide（照 MiliUI_Focus 的 BuildHotkeyRow），不在按鈕上開關鍵盤。
- **自動**：內建種類一排（點＝拿到游標、拖＝直接拖到快捷列）；自訂組合：勾成分（勾的順序＝選單順序，即時寫出來）→ 建立；
  下方已建的：拿到游標、「名稱與圖示」（圖示視窗只有名稱與圖片，巨集一起改）、刪除（確認，連巨集一起刪）。
- **設定檔**：下拉切換＋「也在用的角色」；新建／複製成新的／改名（輸入框即時驗證）；從別的複製／刪除（下拉選對象＋確認）；重置（紅鈕＋確認）。
- **關於**：聲明、版本、指令、/mfly debug 的全文（W.CreateCopyBox，可全選複製）。
- 暴雪「選項 > 插件」有一張捷徑頁（Options/Blizzard.lua）。

### 6.5.1 圖示視窗（A4，Options/IconWindow.lua）
- 宿主右鍵（片段 OnHostMenu，延一幀；**戰鬥中不開**）。自己的框（DIALOG、toplevel、ESC 關），不用暴雪圖示選擇範本、不用 StaticPopup。
- 左：名稱（16 字）；宿主圖示來源（上次用的＋選單裡每一顆）；搜尋（數字＝法術／物品編號；文字＝這個 flyout 各顆、法術書、背包的名稱，再加舊式字串圖示的檔名）；
  圖片格（9 欄 × 6 列捲動重用，點了＝自訂圖；選中的那張職業色邊＋右上角的勾；找不到時中間灰字「找不到符合的圖示」）。
  R1（決策 R1-4）：圖示清單不借暴雪的 IconDataProviderMixin（它的 Init／Release 會改暴雪檔案層的區域變數），直接叫四支 C API 填自己的表＋自己掃法術書；
  標題放進標題列、右上角紅色關閉鈕；左欄的兩句說明限在左欄裡換行。
- 右：提示三選一＋自訂文字（200 字）；開啟方向 16 種（出界的灰字且選了不收，旁邊紅字說明；自動那項標「（預設）」）；各顆圖示的鍵（左鍵設、右鍵還原）。
  自訂組合（從「自動」頁開）右欄全部不顯示（R1 修：原本留著輸入框與 12 顆空按鈕）。
- 底：還原預設圖示（＝RestoreFirst）、確定、取消。確定才寫回、取消全部丟掉（A4-5）。自訂組合從設定頁開：只有名稱與圖片。

### 6.5.2 確認框與輸入框（A4，Options/Confirm.lua）
- 皮照設定視窗；掛 UIParent、FULLSCREEN_DIALOG；同時只一扇（開新的＝舊的取消）；Enter＝確定、ESC＝取消（純確認框靠一顆看不見的輸入框拿焦點）；
  輸入驗證失敗不關、紅字寫原因；破壞性動作確定鈕用紅色。

### 6.6 自動 flyout（A4，Modules/Auto.lua＋Core/AutoRules.lua）
- 種類：食物、飲料、藥水、藥劑、精煉藥劑、卷軸、繃帶（消耗品 classID 0＋子分類；食物與飲料同一個子分類，用使用法術跟「喝水」法術 430 的圖示或名稱比）；
  法師：傳送門、傳送（遊戲內建 flyout 1／8、11／12，哪一組 known 就排前面、只列學會的）；自訂組合最多 7 個（成分＝上面九種＋其他有使用效果的消耗品子分類 0／6／8／9／10／11）。
- 背包（0 到 NUM_TOTAL_EQUIPPED_BAG_SLOTS）不重複的物品，需求等級高於角色的排除；排序：物品等級 → 需求等級 → 編號，都大的在前；最多 12。
  自訂組合輪流發牌、再照勾選順序排在一起。預設名稱：一種＝它、兩種放得下＝「甲/乙」、其餘＝「甲 +N」，16 字。
- 宿主是一支巨集，內文 `#mfly:<代號>`（A4-2）；一般巨集滿了建角色專用，兩邊都滿紅字說明。玩家改巨集名／加內文都認得（UPDATE_MACROS 對回 main）。
- 物品資料欠帳：GET_ITEM_INFO_RECEIVED 只在欠帳時註冊，0.3 秒合併。
- 重整：BAG_UPDATE_DELAYED、PLAYER_LEVEL_UP（新等級先記住）、SPELLS_CHANGED（只有法師種類時）、設定檔切換、脫戰；**沒有自動 flyout 時一個都不註冊**。
  戰鬥中內容變了＝Root.Guard("auto") 脫戰重算。
- 空了：宿主疊灰掉的種類圖示（HostOverlay.SetEmpty），滑鼠提示紅字「背包裡沒有。」／法師「你還沒學會任何一個。」
- 指令 `/mfly food|drink|potions|elixirs|flasks|scrolls|bandages|portals|teleports`，也收單數、各語系種類名、自訂組合名稱。
- 一般巨集改了內文（地雷 2）：同一份 UPDATE_MACROS 比對前後快照，同名下剛好少一種多一種內文＝改了，所有設定檔裡那支跟著換。

### 6.7 診斷（A4，Modules/Diag.lua）
- `/mfly debug`：聊天印摘要＋全文；同一份在「關於」頁可全選複製。內容：版本、遊戲版本／build／介面編號／語系、解析度與 UI 縮放、職業與等級、
  設定檔**種類**與數量、跟預設不同的設定、每個 flyout 一行（main 種類、各種類幾顆、看得到幾顆、宿主按鈕名、沒掛的原因、形狀、自己的鍵幾顆、自動、主列格號、開著）、
  包裝成敗（失敗的列出名字）、待辦、拿在手上的、開著時的挑選鍵計畫、這次登入被擋的動作、錯誤、記錄。**不含角色名與伺服器**（A4-10）。
- 被擋動作：ADDON_ACTION_BLOCKED／FORBIDDEN 只記點名我們的（時間、哪種、函式、是否戰鬥中），也寫進記錄。
- 記錄（db.diag，60 行）：被擋動作、脫戰結算了哪些待辦、巨集建不出來。
- 其他指令：`/mfly` 開設定（說明頁）、`/mfly help`、`/mfly profile [名稱]`、`/mfly <種類>`。A2 的 new／skin／dump 收掉（A4-9）。

## 7. 效能預算

| 狀態 | 允許的成本 |
|---|---|
| 閒置（沒有選單開著、游標空） | **零 OnUpdate、零 ticker**。事件只有：`ACTIONBAR_SLOT_CHANGED`（有 flyout 才處理；宿主格比便宜的身分＝種類＋編號、巨集看名稱，真的換了才 0.1 秒後整理）、`UPDATE_BINDINGS`（零 flyout 或戰鬥中直接不看；其餘 0.2 秒合併、逐一比原始值不建表）、`CURSOR_CHANGED`、`PLAYER_REGEN_*`、`UPDATE_MACROS`（沒有任何巨集 entry／自動 flyout 就不掃）、背包類（只在有自動 flyout，或「隱藏沒有的」而且有物品圖示時）、`CVAR_UPDATE`（只認兩個 CVar）、格線顯示／隱藏（有 flyout 才 0.2 秒後重算層級一次）、UI 縮放（有 flyout 才排） |
| 選單開著 | 冷卻類事件註冊中（下一幀合併畫一次，一顆圖示一次只解析一次代表的法術／物品）；射程 0.2 秒一次（Metro，心跳 0.2，掛在選單可見度上） |
| 游標上有東西 | 「+」格的滑入偵測（0.05 秒 Metro＋`GetMouseFoci` 查表，不走訪按鈕；按鈕矩形一次拿起只量一次）；選單預覽時每幀（Gap） |
| 拖曳／轉向中 | 每幀（Gap／Turn 的 OnUpdate 只在這段期間掛上） |
| 選單開著（脫戰） | 再加轉向握把的附近偵測 0.1 秒 |
| 快速鍵位綁定模式（脫戰） | 「滑過宿主就開」0.1 秒；`GLOBAL_MOUSE_DOWN`（側鍵） |
| 有宿主在疊圖（上次用的／自訂圖） | 只聽疊圖用得到的四個事件（`SPELL_UPDATE_COOLDOWN`／`_CHARGES`、`BAG_UPDATE_COOLDOWN`、`BAG_UPDATE_DELAYED`），只更新那幾顆宿主；`GLOBAL_MOUSE_DOWN/UP`（疊圖上的「按下」樣子，只看自己的框） |
| 「隱藏沒有的」或自動 flyout 有物品 | `BAG_UPDATE_DELAYED`（0.2 秒合併）：「隱藏沒有的」由 Display 重算可見清單；自動 flyout 由 Auto 一次分類背包、所有自動 flyout 共用 |
| 登入 | 就緒重試最多 3 秒（0.25 秒一次只發佈按鈕幾何，有變才整套重排，成功就停；戰鬥中也照樣計次），之後不再輪詢 |
| 脫戰 | 戰鬥中真的有事（內容變了、拿起放下、待辦）才整套結算；只是開合、施法、換頁睡醒不算 |

- 沒有任何 flyout 時：動作按鈕一顆都不包、換頁驅動器不掛（R1-3）；`UPDATE_BINDINGS`、UI 縮放、`UPDATE_MACROS`、動作格事件全部早退；
  剩下 `CURSOR_CHANGED`（要顯示「+」）與進出戰鬥的一次 `reset`。
- 不在熱路徑配置 table、不做字串格式化；除錯記錄包在 `if ns.DEBUG then`。從選單施放一次：上次用的沒換就不換表、FlyKey 有快取、
  宿主沒在顯示上次用的就不重畫；`Root.Sub` 是同一條 Execute 字串（受限環境照字串快取編譯）。
- 佈置的扇出：輸入沒變（`Root.writes` 沒動、宿主沒換）就不重掛（keys／place／OnHome 全省）；`Layout.One` 只重畫那一個；關著的選單只記過期，打開才畫。
- 宿主是否還在＝事件驅動：動作格變動、換頁驅動器（換頁／變形／載具／寵物對戰）、編輯模式結束 `EventRegistry`、UI 縮放、脫戰結算、設定檔切換。
  **不**對暴雪的列或按鈕掛 `HookScript`（R1 從原計畫拿掉，F1-12）：列被別的插件／指令藏起來，或按鈕在編輯模式以外改大小，要等下一個上述事件才重排——
  受影響的只有「同一個技能放兩顆、其中一顆的列被藏了」（藏著的宿主原地等，Follow.Pick 規則 4）；為了這種少見情況在 96 顆按鈕上掛勾，成本與風險都不划算。

R1 對帳（效能審查 §三的 12 列）：閒置 ✓（巨集宿主換圖示不整理、UPDATE_BINDINGS 戰鬥中／零 flyout 早退）；選單開著 ✓（巨集查表、心跳 0.2）；
游標上有東西 ✓；拖曳／轉向 ✓；選單開著脫戰 ✓；快速鍵位綁定 ✓；疊圖 ✓（四個事件）；背包 ✓（不重複算）；登入 ✓（只發佈按鈕、戰鬥中計次）；
零 flyout ✓（不包、不掛驅動器）；熱路徑配置 ✓（施放不配置、KeysChanged 不建表；開選單時的 range 閉包改成常數函式）；宿主是否還在 ✓（文件改成實況）。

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
- A2 另加：`Layout_test`（純函式＋整合：照 TOC 載入真的模組跑在 harness 上，佈置、開合、戰鬥中加入／拖出後脫戰讀回、解散刪除、脫戰跟隨、換頁睡著、失聯、
  點外面關閉、綁定事件不迴圈、戰鬥閘）、`Follow_test`（Pick／AfterDrop＋同技能兩顆、藏著的按鈕、戰鬥中拿起脫戰收尾）。
  `Tests/game.lua`＝整合底座：`CreateFrame` 建出 harness 的框、補插件側的 widget 方法（外觀物件是空殼），`g.Boot()` 照 TOC 載入並送 PLAYER_LOGIN。
  `Init_test` 不再載 `Secure/`、`Modules/`（它的假 frame 撐不住；那兩層由 `Layout_test` 照 TOC 載入）。
  harness 擴充：`DefaultClick` 照 `useOnKeyDown`（沒設看 `W.keyDownCVar`，預設開）決定哪一下施放。
- A3 另加：`Edit_test`（純函式：Gap.Hit／Dwell／Order、Move.Result／Outside、Drop.Verdict／PlateAt／InUnion、Turn.Step、Tooltip.Hints／Anchor、
  KeybindMode.Compose／Snapshot／Restore、HostOverlay.Pick）、`EditFlow_test`（整合：「+」新建／加在最後／被拒、片段落點、讓位插入、拖出移除、
  移到最後、互換、解散、進戰取消、戰鬥中尾端加入後寫回、快速鍵位綁定設鍵／取消還原、宿主名稱與提示、上次用的、地雷 17、換成選單裡某一顆／還原）。
  `game.lua` 擴充：HookScript 疊起來（`g.Hook`）、`g.RunTickers`、GameTooltip／hooksecurefunc／EventRegistry／游標位置／游標下的框／PlaceAction 的假實作。
- A4 另加：`Auto_test`（AutoRules 全部純函式＋Auto 跑在 harness 上：建巨集與記錄、等級過濾、背包重整、戰鬥中記待辦、欠帳、巨集改名、
  一般巨集改內文、巨集欄滿了、自訂組合建立／重複／上限／改名換圖／刪除、指令代號、空了的灰圖）、`Options_test`（圖示視窗草稿／確定／取消、
  四種來源、名稱清洗、Confirm 單例、設定檔頁的選單、/mfly debug 不含角色名）、`OptionsSmoke_test`（共用層＋Options 載入、每頁、圖示視窗、確認框、
  按鍵擷取都建一次不拋錯）；`Keys_test` 加 Keys.Capture；`Locale_test` 加「原始碼用到的 key 在 zhTW 都有」與官方用語抽查。
  `game.lua`／`Init_test` 的開機不載 `Options\`（萬用假框只在冒煙測試用）。
- R1 另加：`Review1_test`（第一輪審查每一筆重現出來的 bug 一段，修之前全紅、修之後全綠；外加片段與插件側身分規則逐種比對）。
  底座補到跟遊戲對齊（審查指出的五處）：`game.lua` 的計時器照延遲排（`g.Advance(dt)`／`g.RunTimers()`／`g.Linger()`）、
  `g.bag`／`g.toys`（`C_Item.GetItemCount`／`PlayerHasToy`／`C_ToyBox`）、`g.cursor`＝`W.cursor`、`g.fired`（照 `ActionButtonUseKeyDown` 真的會施放的那一下）、
  `g.petbattle`、片段與插件側共用修飾鍵；`restricted.lua` 的 CallMethod 接收者同步 Execute＝錯誤（`W.reentry`）、拖放放上游標照 `GetCursorInfo` 的形狀、
  蓄力法術的放開（`W.actions[...].release`）、一鍵輔助的編號換成「目前建議的法術」（`W.assistedSpell`）、WrapScript 包上後 script 換成新的閉包。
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
| A2 ✅ 2026-12-08（未實機） | Secure 引擎（Snippets／Root／Frames／Pager）、Layout、Follow、Display、Skin、HostOverlay 的箭頭；片段測試；暫時指令 `/mfly new｜skin｜dump` | 可開合、施法、戰鬥中加入／拖出／換頁 |
| A3 ✅ 2026-12-08（未實機） | Gap（讓位引擎）、Drop（「+」格、預覽）、Move、Turn、Tooltip、HostOverlay 其餘、KeybindMode、射程整顆染色、隱藏沒有的執行期、等級排序 | 編輯體驗完整 |
| A4 ✅ 2026-12-08（未實機） | Auto（＋AutoRules）、Options 全部、IconWindow、Confirm、Diag、Api 定稿、九語系、README／Roster／CHANGELOG 登記 | 功能對照見 §12 |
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
- 九語譯文（zhTW／zhCN 以外）未經母語玩家校對。（zhTW「外觀方案」R1 已改成官方的「造型設定」，GlobalStrings 對過）

A2 記下的（全部未實機）：
- **按鍵的放開送到哪**（R1 註：secure 審查讀過殼的流程，按下時的目標與放開時綁著的目標在所有路徑都相同，兩種引擎行為下都能用）：設計假設「按鍵放開送給**當下**綁著那個鍵的目標」（同類插件的地雷 24 暗示如此）：按住宿主鍵期間那個鍵不綁成挑選鍵，放開才綁回去。
  若實際上放開會送回按下時的目標，按住模式照樣能用，只是 grip 收不到放開 → 「放開就關」改成要再按一次或 ESC。
- **useOnKeyDown 對 CLICK 綁定**：鍵盤挑選按下施放靠 entry 的 `useOnKeyDown = true`；滑鼠放開施放靠按下時設 false（插件按鈕拿不到 isSecureAction）。
- **按住施放的法術**（喚能師蓄力）：entry 設了 `typerelease`／`pressAndHoldAction`，放開交給按鈕；`ActionButtonUseKeyHeldSpell` 的互動沒驗。
- **放下後那一下點擊**：假設遊戲在「游標拿著東西、點一下放下」時先 OnReceiveDrag 再送放開的 OnClick；只吃「放開」那一下（真的新點擊一定先有按下）。
- **戰鬥中點一下放下**（地雷 20）：拿在手上的期間點宿主交還給遊戲；沒放下任何東西（游標其實空了）會照常施放一次宿主的技能，之後自我修復。
- **GetActionInfo 對巨集**：子類型 "spell" 時 id 是法術編號（暴雪 ActionButton.lua 拿它跟法術比）→ `Actions.FromAction` 改用 `C_ActionBar.GetActionText` 的名稱找回巨集；
  沒有子類型時當成巨集編號。片段的動作格身分對巨集只認種類（戰鬥中兩個巨集 flyout 互換位置會認錯——極少見）。
- **戰鬥中收進來的玩具**：受限環境分不出物品是不是玩具，一律 `type=item`；玩具大概用不出來，脫戰重排後改成 `type=toy`。
- **狀態驅動器的條件字串**（`[bar:n]`、`[bonusbar:n]`、`[possessbar]`…）在 12.x／永恆都還在；換頁時受限環境的頁碼 API 已經是新值。
- **grip 掛成暴雪按鈕的子框**：暴雪的按鈕程式有沒有走訪子框的地方會碰到它（同類插件也這樣掛）。
- **選單 SetScale＋錨在宿主 CENTER 的位移以選單自己的單位計**（`.claude/notes/wow-setscale-offset-units.md`）；`place` 的數字照這個前提算。
- **美術層（普通子框）上的貼圖錨到保護框／暴雪按鈕**，戰鬥中改位置不被擋（保護只往父層與被錨定的框傳）。
- **12.2**：`DenyTaintedAccessInCombatLockdown` 若掛到動作按鈕，片段的 handle 方法不受影響（受限環境），插件 Lua 戰鬥中本來就不讀宿主。
- 「點選單外面就關閉」用 `GLOBAL_MOUSE_DOWN`＋`IsMouseOver`；點到其他宿主時先關舊的、放開才開新的。

A3 記下的（全部未實機）：
- **「+」格的偵測**：`GetMouseFoci()` 在游標拿著技能時回的第一個是不是那顆快捷列按鈕（格線顯示時按鈕之上有沒有別的框）；回的是新表（20 次／秒，只在拿著東西期間）。
- **一整格大小的「+」會蓋住隔壁**：上下疊兩條列時，「+」可能正好蓋在另一條列的按鈕上；從宿主滑進「+」的途中想放到被蓋住的那顆，要先離開兩者 0.25 秒再回來（A3-4）。
- **拖放的落點**：放在選單底（圖示之間的縫、讓位出來的空位）靠 menu 的 `OnReceiveDrag`（SetScript）與空位殘影格接；「點一下放下」在空位上靠殘影格的 `OnMouseUp`。
  游標是用點的拿起（不是拖著）時，遊戲會不會對普通框送 `OnReceiveDrag` 未驗。
- **Move 的拖出**：`OnDragStart` 回 false 之後按著滑鼠，插件 `PickupSpell` 等把東西放上游標，放開在快捷列按鈕上會不會走那顆的 `OnReceiveDrag`（照常放上去）；
  放在空地時游標上的東西會留著還是消失（我們在拖出當下就已經從選單拿掉，兩種結果都不會壞）。拖曳結束後那一下放開不應該送 OnClick（就算送了，armed 已清，不會施放）。
- **讓位動畫移動保護框**：脫戰每幀 SetPoint entry／tail／menu、SetWidth／SetHeight menu；`PLAYER_REGEN_DISABLED` 同步 `place` 排回。
- **宿主提示**：`hooksecurefunc(GameTooltip, "SetAction")` 後 `ClearLines`／`SetSpellByID`／`Show`；跟套組提示插件的重繪面板一起時，我們加的行會不會被收進「其他」區、會不會閃。
- **快速鍵位綁定模式**：`QuickKeybindFrame` 的 OnKeyDown 在滑鼠不在快捷列按鈕上時不做事（照原始碼讀的）；`HookScript` 在它後面收鍵；
  側鍵走 `GLOBAL_MOUSE_DOWN` 的按鈕名（"Button4"／"MiddleButton"）；滾輪靠模式期間在 entry 上 `EnableMouseWheel`＋`SetScript("OnMouseWheel")`。
  按下「取消」走 `CancelBinding`（ESC 也是）；「確定」不還原。
- **宿主疊圖**：疊圖層（grip 的子框）`SetFrameLevel(宿主＋2)`＋`SetFixedFrameLevel(true)`——子框 level 低於父框（grip ≥ 510）是否照畫、grip 換 level 時會不會被帶上去；
  遮罩與框用 `UI-HUD-ActionBar-IconFrame(-Mask)`：換過皮的快捷列（別的外觀插件）會對不齊。原生 `Name`／`Count`／`cooldown`／`chargeCooldown` 的 SetAlpha(0) 會不會被暴雪改回來
  （暴雪只 SetText／Show／Hide，看起來不會）。戰鬥中換宿主時對記下來的 region SetAlpha 是否被 12.2 的 DenyTaintedAccessInCombatLockdown 擋（pcall 包著）。
- **PlaceAction**：脫戰從插件呼叫把游標上的動作放進格子（交換）不會被擋；坐騎、玩具、外觀的拿起都走 Actions.Pickup。
- **地雷 17 的游標交換**：拿起宿主（還按著滑鼠拖著）時 `ClearCursor`＋`Pickup` 換成上次用的那顆，拖曳是否照常延續。
- **轉向握把**：普通框掛在選單美術層（選單的子孫），`OnMouseDown`／`OnMouseUp` 在它身上；拖曳中 `Bars.Center(宿主)` 每幀讀（脫戰）。

A4 記下的（全部未實機）：
- **設定視窗的戰鬥處理**：清掉骨架的 `combatMask` 欄位後，骨架真的不蓋遮罩；紅字條的位置不擋到分頁內容；`requires` 閘在進出戰鬥時跟著反灰／恢復（靠 PLAYER_REGEN_* 的 HookScript 重跑 refresher）。
- **說明頁與一般頁的示意**：普通框上的 `Skin.Sample`（SetScale＋錨在假宿主中心）畫出來跟實際選單一樣；原生外觀的 atlas、1px 邊在設定視窗裡（DIALOG、toplevel）有沒有被壓扁或變 2px；
  `Display.SampleEntry` 用 `SetButtonState("PUSHED")` 畫按下的樣子。
- **按鍵擷取覆蓋層**：FULLSCREEN_DIALOG 蓋在設定視窗（DIALOG）與圖示視窗之上；滾輪、側鍵收得到；進戰同步取消。
- **圖示視窗**：（R1 改成直接叫 `GetLooseMacroIcons` 等四支 C API＋自己掃法術書，不再碰 IconDataProviderMixin）四支 API 在 12.x 都在、填的是檔名或 fileID；
  幾千張圖的過濾（每次打字 0.25 秒後掃一次）不卡；ScrollFrame 的 `OnVerticalScroll` 重排一屏按鈕；開過圖示視窗之後戰鬥中從快捷列拖技能**不會**被擋（地雷 51 的反面驗證，`/console taintLog 2`）。
- **方向下拉**：出界判斷用 `Bars.Center` 的宿主中心與 UIParent 尺寸；下拉沒有「反灰項目」，出界的是灰字、選了不收。
- **自動 flyout**：
  - 消耗品子分類值（藥水 1、藥劑 2、精煉藥劑 3、卷軸 4、食物與飲料 5、繃帶 7）照 wiki 的正式服表；**永恆版的子分類可能不同**（wiki 註明經典版的列舉值錯位）——永恆沒把握，可能分錯類。
  - **卷軸在正式服幾乎是空的**：子分類 4 已標「廢棄」，現行的卷軸多半歸在「其他」。照分類判斷就是空著（不靠名稱猜）。要的話可以改成自訂組合勾「其他」。
  - 飲料判斷：使用法術的圖示（或名稱）跟法術 430「喝水」一樣。新版本的飲料若用別的圖示會被分成食物。
  - 法師 flyout 編號 1／8（傳送）、11／12（傳送門）與 `GetFlyoutInfo`／`GetFlyoutSlotInfo` 的回傳順序；永恆版的編號。
  - `CreateMacro(name, icon, body, perCharacter)` 的 icon 收圖示名稱字串；`EditMacro(index, name, icon)` 不帶內文時不動內文。
  - 巨集名稱 16 字上限在中文客戶端是「字」還是位元組（我們照字算）。
  - 背包空了時點宿主會開一個空的選單（count 0）；只有灰圖示與提示，沒擋住開啟。
  - `GET_ITEM_INFO_RECEIVED` 的 arg1 是物品編號。
- **Confirm**：看不見的輸入框拿焦點收 Enter／ESC，關掉時 ClearFocus 把鍵盤還回去；跟聊天輸入框同時存在時誰拿焦點。
- **API**：`MiliUIFlyoutsAPI.KeyTarget` 回 grip 名＋按鍵名，接管按鍵的插件 `SetBindingClick(鍵, grip, 鍵)` 之後片段的「哪個宿主鍵被按住」判斷照常。
- **九語譯文**：zhTW／zhCN 以外都未經母語玩家校對；zhTW「一般巨集」、zhCN「通用宏」、「精煉藥劑」「合剂」以官方客戶端為準待對。

R1（第一輪審查後的修正，全部未實機；風險：高＝出錯會讓核心功能壞掉或染髒暴雪流程、中＝某個情境壞、低＝外觀或少見情況）：
- 【高】**巨集與坐騎類的 lead**（F1-1）：巨集沒有子類型時受限版的編號是巨集編號——用它分辨兩支巨集；若實際上是別的會變的值，主列的巨集 flyout 會被當成換掉而睡著。
  驗：主快捷列放一個自動 flyout（巨集）與一個坐騎 flyout，換頁、變形、戰鬥中拖放別的東西到旁邊，兩個都還掛著。
- 【高】**寵物對戰**（F1-4）：`[petbattle]` 驅動器在對戰開始時換值、page 子程序收掉綁定；寵物技能 1–6 按得出來，對戰結束鍵綁回來。
- 【高】**蓄力法術的滑鼠點**（F1-5）：按下開始蓄力、放開釋放（`releasePressAndHoldAction`＋`typerelease`）；鍵盤放開時再 `CastSpellByID` 一次是否等於放開（原始碼看不出來）。
- 【高】**戰鬥中 /reload**（F1-9）：登入時已在鎖定中 → 啟動序延到脫戰；那場戰鬥中 flyout 不存在（按宿主是原本的技能）。
- 【中】**戰鬥中丟到地上後點宿主**（F1-6）：有 flyout 的宿主「按下」吃掉；若遊戲「點一下放下」是在按下那一下放，戰鬥中點一下放到**有 flyout 的**宿主上會放不上去
  （拖著放開不受影響）；`ActionButtonUseKeyDown` 關掉的玩家放開那一下仍會施放一次。
- 【中】**載具／覆蓋列時的鍵**（F1-4）：page 子程序在驅動器換值時看 grip 的 IsVisible——列被藏起來的時機若晚於驅動器，那次不會收；下一次換值才對。
- 【中】**宿主疊圖的滑過／按下**（F1-11）：滑過靠 `GameTooltip:SetAction` 的後掛勾＋提示框 OnHide——戰鬥中關掉快捷列提示的玩家滑過不會亮；姿態勾選、技能提醒的閃光不補。
  疊圖的原生框照抄宿主 `NormalTexture` 的位置（46×45 左上）、冷卻內縮 3 照暴雪——換過皮的快捷列可能對不齊。
- 【中】**12.2**：片段不再讀宿主 handle（strata／level／寬高改走屬性）；`GameTooltip:SetText` 全換成 ClearLines＋AddLine——12.2 上 PTR 先 `/dump ActionButton1:HasAccessConstraints()` 戰鬥中看一次。
- 【中】**PlaceAction 與巨集 API 是否同步派送事件給暴雪處理器**（審查 secure M5）：巨集視窗開著時不動巨集（紅字請玩家先關）；`PlaceAction`（換成選單裡某一顆）照舊——
  `/console taintLog 2` 換一次之後戰鬥中按快捷列巨集、拖技能，看有沒有點名本插件。
- 【中】**Root.Wrap 的成敗判斷**：包上之後 `GetScript` 換成暴雪的包裝閉包；若暴雪的包裝重用同一個函式，會把成功誤判成失敗（只影響 /mfly debug 的顯示）。
- 【低】「+」格的停留 0.15 秒與換邊（R1-2，參數）；設定視窗紅字條在標題列右側的位置（長分頁名＋歐語可能擠）；圖示視窗名稱搜尋（法術書＋背包，第一次打字才建索引）的手感；
  自動頁內建那排名稱字截斷；說明頁第 4 步的修飾鍵名（`SHIFT_KEY_TEXT`）。
- 【低】`C_ActionBar.GetActionText`（巨集宿主的便宜身分用名稱）在 12.x 回的是巨集名稱。
- secure 審查列的其他「只能實機驗」（併進來）：
  【中】`GetCursorInfo()` 對法術的第 3 個回傳是字串 `"pet"` 還是書種數字（寵物技能拒收靠它）；
  【中】綁定點擊對**藏起來**的 grip 是否照樣送達（宿主列被藏、或載具時）；
  【中】「游標拿著東西點一下」時 OnReceiveDrag 與 OnClick 的先後（`st-setdown`／戰鬥中 place 路徑靠它）；
  【中】`[shapeshift]`、`[possessbar]` 在正式服／永恆的語意，附身時 page 子程序算的頁碼是否等於暴雪的；
  【低】隨機最愛坐騎走 `macrotext="/run C_MountJournal.SummonByID(0)"`：12.x 副本內 `/run` 會不會被擋。

## 12. 功能對照（逐條過功能對照表 §1–§12）

✅ 做了　➖ 刻意不做（理由）　🔜 這版不做（手把＝需求 2 指定不做，留擴充點）

| 對照表 | 項目 | 狀態 | 說明 |
|---|---|---|---|
| §1.1 | main、entries、slot、形狀、name、icon、tipMode／tip、first、showLast、auto | ✅ | DESIGN §4 |
| §1.1 | `host` 框名存檔 | ✅ | R1 改：存每角色的 `chars.hosts`（不進設定檔，決策 R1-1）；宿主仍以 main（＋slot）為準，框名是「上次在哪顆」的提示 |
| §1.1 | `all`（隱藏前的完整清單） | ➖ | entries 永遠是完整清單，可見子集執行期算，登出不必還原 |
| §1.1 | `last` 存在 flyout 裡 | ✅ | 改存每角色 chars.last（上次用的是角色的狀態，不是設定檔的） |
| §1.1 | 舊欄位遷移（number、lost／have） | ➖ | 新插件沒有舊資料 |
| §1.1 | cross／face | 🔜 | 手把 |
| §1.2 | 七種圖示、玩具執行期判斷、拒收說明 | ✅ | |
| §1.3 | 三個固定設定檔＋自訂、32 字、改名轉址、刪除退回、戰鬥中拒絕 | ✅ | 轉址鏈不變長（A1-5） |
| §1.4 | 帳號層 SV、提示行帳號層、自訂組合帳號層 | ✅ | |
| §1.4 | welcome／seenVersion | ➖ | 沒有歡迎視窗與更新提示（見 §9.5） |
| §2.1 | 游標上有東西時出現「+」 | ✅ | 改成跟快捷鍵一樣大的一整格（U2） |
| §2.1 | 戰鬥中有 flyout 的宿主出現「+」 | ✅ | grip 換成「+」；開著的選單尾端一格 |
| §2.2 | 各種落點（新建、之間、正中取代、點一下取代、宿主本身、滿了） | ✅ | |
| §2.2 | 有 flyout 的按鈕上的「+」＝插在第一格／空位跟著游標 | ➖ | 改成「加在最後」，戰鬥與脫戰一致（D7）；要插中間就放在兩顆之間 |
| §2.3 | 上限 12、去重（巨集內文、基礎法術）、放自己＝清游標、自動拒收、戰鬥中拒收坐騎類 | ✅ | R1：「+」格放自己也清游標；戰鬥中上限扣掉「隱藏沒有的」藏著的 |
| §2.4 | 脫戰拖曳重排、互換、拖出移除、落位動畫、只剩一顆解散 | ✅ | A3 |
| §2.4 | 戰鬥中拖出／放回／互換 | ✅ | 片段；R1：鍵跟著圖示走 |
| §2.4 | 右鍵點圖示＝施法 | ✅ | |
| §2.4 | 刪掉的四種方式（丟掉宿主、拖到剩一顆、清空、刪自訂組合） | ✅ | |
| §2.5 | 跟著技能走（搬家、丟棄判定、同技能兩顆、藏起來、失聯、換頁睡著、戰鬥中即時） | ✅ | A2；R1：同技能兩顆在建立與重載時也對（chars.hosts）；「藏起來」等下一個事件（§7） |
| §2.6 | 鎖定快捷列要按修飾鍵拖、提示行跟著寫 | ✅ | |
| §2.7 | 戰鬥中能／不能 | ✅ | 說明頁有對照表 |
| §3.1 | 開關、點宿主放開切換、grip 按下切換、按鍵開、按住連挑、ESC、同時只開一個 | ✅ | |
| §3.1 | 右鍵宿主開圖示視窗 | ✅ | 戰鬥中不開（改進） |
| §3.1 | 點外面不關 | ✅ | 改進：「點外面就關閉」選項（預設開、僅脫戰，D8） |
| §3.2 | 預設挑選鍵、格位鍵、自己的鍵、修飾鍵版本、宿主鍵＝挑選鍵 | ✅ | |
| §3.2 | 格位鍵寫進遊戲綁定 | ➖ | 存自己的 DB，不佔遊戲綁定（D4） |
| §3.3 | 鍵盤按下施放、滑鼠放開施放、自我／專注施法、滑鼠指向施法 | ✅ | R1：蓄力法術滑鼠按下施放；滑鼠指向「兩種都不是」不改目標 |
| §3.4 | 再按一次用上次的＋開啟前確認 | ✅ | 自己的確認框 |
| §3.5 | 宿主顯示上次用的（全域＋每個覆寫） | ✅ | |
| §3.6 | 宿主圖示三種來源＋還原 | ✅ | |
| §4.1 | 自動方向、就緒前用上次的 | ✅ | |
| §4.2 | 16 種形狀、等於自動清成沒指定 | ✅ | |
| §4.3 | 轉向握把（停留＋明顯更近）、圖示視窗下拉（出界反灰、標預設） | ✅ | 下拉沒有每四個一組的分隔（共用下拉不支援分隔項） |
| §4.4 | 大小 50–200%、跟宿主一樣大、跟著按鈕縮放 | ✅ | |
| §4.5 | 背景開關與透明度 | ✅ | |
| §4.5 | 借內建 flyout 的底條美術 | ➖ | 12.2 改版會走樣；三種自己的外觀（U5） |
| §4.6 | 握把（箭頭、滑過、按下、外圈、宿主的子框） | ✅ | |
| §4.7 | strata／level 規則、格線後重算 | ✅ | |
| §5 | 圖示、冷卻（duration 物件）、巨集代表的法術、可用性、數量、射程、鍵位文字、缺貨灰掉／隱藏、提示、提示行、宿主提示、宿主名稱 | ✅ | |
| §5 | 數量 >999 顯示「*」 | ➖ | 數量可能是秘密值，比較會炸；原樣交給 SetText（A1-10） |
| §5 | 模仿快捷列的整顆射程染色 | ➖ | 戰鬥中讀暴雪按鈕是 12.2 會拒絕的事；改成自己的「超出射程整顆染色」選項（A3-9） |
| §6.1 | 七種消耗品、法師兩種、自訂組合最多 7 個 | ✅ | |
| §6.2 | 掃背包、食物飲料分法、等級過濾、排序、欠帳、輪流發牌、預設名稱 | ✅ | |
| §6.3 | 佔一支巨集、識別行、改名也認得、欄滿了告知 | ✅ | 另：滿了改建角色專用巨集 |
| §6.4 | 設定頁拖／點、`/mfly <種類>`、第一次用才建、自訂組合建立／不重複／改名換圖／刪除 | ✅ | 改名換圖用「名稱與圖示」按鈕，不是右鍵 |
| §6.4 | 歡迎視窗裡的那排 | ➖ | 沒有歡迎視窗（U8） |
| §6.5 | 重整時機、只在需要時註冊、戰鬥中待辦、玩家不能增刪 | ✅ | |
| §6 改進 | 背包空了的灰圖示＋提示 | ✅ | |
| §7 | 名稱、搜尋、上方那排、圖片格、還原、確定才套用／取消還原、提示、方向、各顆的鍵、自訂組合只有名稱與圖片 | ✅ | 自己的框（D10） |
| §7 | 搜尋比對法術書名稱、背包物品名、巨集名 | ✅ | R1：法術書與背包的名稱、編號、這個 flyout 各顆、檔名（決策 R1-4）；巨集名不比（巨集圖示是玩家自己選的，名稱找不到圖） |
| §7 | 圖示類型下拉、把圖示拖進來的區域 | ➖ | 那是暴雪範本的部件，不用範本（地雷 51） |
| §7 | 手把：挑選用哪組十字鍵 | 🔜 | 手把 |
| §8.1 | Bindings.xml 的 12 列與說明列 | ➖ | 不寫遊戲綁定（D4） |
| §8.2 | 格位鍵 12 列、每個 flyout 展開、等待提示、ESC／點別處／進戰／離開頁面取消、可設的鍵 | ✅ | |
| §8.2 | 「這個鍵原本綁著某功能」的紅字 | ➖ | 不佔遊戲綁定，平常的鍵不受影響，沒有要提醒的 |
| §8.2 | 手把鍵 | 🔜 | 手把 |
| §8.3 | 快速鍵位綁定模式（滑過開、按鍵設、側鍵滾輪、取消還原、宿主滑鼠鍵放行） | ✅ | A3；自動 flyout 不收單顆的鍵（A4-7） |
| §9.1 | 主頁各選項 | ✅ | 分到一般／按鍵／設定檔三頁；等級排序只在永恆版出現（A3-11） |
| §9.1 | 戰鬥中打不開 | ➖ | 改進：能開能看，只有會動 secure 的反灰（A4-3） |
| §9.1 | Controller 分頁 | 🔜 | 手把 |
| §9.2 | `/mfly`、`/mfly <種類>` | ✅ | 名稱不撞 /ff（D1） |
| §9.2 | `/ff status`、`/ff feedback` | ✅ | 對應 `/mfly debug`＋「關於」頁 |
| §9.3 | 收納區點擊 | ✅ | 另加米利UI選單項目 |
| §9.4 | Status 狀態文字（可全選複製、不含角色名） | ✅ | |
| §9.4 | 開 GitHub issue 的網址 | ➖ | 套組的回報管道是網站留言；複製框就夠 |
| §9.4 | What's New 視窗 | ➖ | 更新說明走套組的 CHANGELOG 與公告（技能 miliui-release-notes） |
| §9.5 | 首次安裝歡迎視窗 | ➖ | 使用者拍板 U8：聊天一行＋說明頁 |
| §9.5 | 版本更新聊天提示、HoldWelcome | ➖ | 套組統一發佈公告；沒有歡迎視窗就不需要 |
| §10 | 事件、計時器、登入時序 | ✅ | 更省：沒有常駐 ticker（D6） |
| §10.4 | 設定頁 LoadOnDemand | ➖ | 同一支插件內不拆 LoD；框全部第一次開才建，載入只有函式定義 |
| §11.1 | 走訪所有框架找動作按鈕、第三方列 | ➖ | 只支援暴雪八條列（U4／D5） |
| §11.1 | 宿主的鍵（綁定指令、CLICK 綁到宿主） | ✅ | GetBindingKey，不掃上千組合 |
| §11.1 | 包裝 pcall 記成敗、對外回呼包保護 | ✅ | |
| §11.1 | 修飾鍵層插件的介面 | 🔜 | 留了 `MiliUIFlyoutsAPI.KeyTarget`；層的提供者介面等有需要的插件再做 |
| §11.2 | 版本差異用存在性檢查 | ✅ | |
| §11.3 | 秘密值防護 | ✅ | |
| §11.3 | 「這次登入碰過哪幾類秘密值」記給診斷 | ➖ | 秘密值在共用層 Secret 裡一律轉成「不知道」，不另外記帳 |
| §11.4 | 被擋動作監看 | ✅ | 另存進記錄 |
| §11.5 | 戰鬥閘、進戰清暫態屬性、片段狀態重排時清空 | ✅ | |
| §12 | KeyTarget、Watch、收納區函式、斜線指令、具名框架 | ✅ | `MiliUIFlyoutsAPI` |
| §12 | Layers／LayersChanged | 🔜 | 同 §11.1 修飾鍵層 |
| §12 | 提示改寫函式放全域、AttachDevTools | ➖ | 不開放替換內部函式；除錯走 /mfly debug（`MiliUIFlyouts` 全域命名空間仍在） |
| §12 | HoldWelcome、綁定用全域字串、三個 StaticPopup、聊天連結 | ➖ | 沒有歡迎視窗／不寫綁定／自己的確認框（D10）／沒有更新說明視窗 |
| §15 | 手把功能整份 | 🔜 | U3；擴充點見 §9 |
