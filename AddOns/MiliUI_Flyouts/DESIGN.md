# MiliUI_Flyouts 設計文件

米利的彈出快捷列：把技能／物品／巨集疊在一顆快捷列按鈕上，點按鈕（或按它的快捷鍵）展開選單，再按 1／2／3 挑選。
**戰鬥中照常開合、施法、加入、換位。**

> 構想受 *Fallen's Flyouts*（作者 justawower）啟發。那支插件保留所有權利：本插件**不含它的任何程式碼、字串或美術**，
> 只參考「使用者看到的行為」重新設計與實作。聲明寫在 TOC 的 Notes、README 與設定視窗的「關於」。
> ⚠ 程式註解不點名第三方插件（套組慣例）；要指涉時寫「同類插件」。

這份文件描述**現在的**架構與行為，改了實作就回來改這裡。取捨的來龍去脈記在 [DECISIONS.md](DECISIONS.md)；
實機要驗的事項在 [TESTING.md](TESTING.md)。外部參考：repo 根 `CLAUDE.md`（套組規矩）、
`.claude/notes/wow-secure-flyout-pattern.md`（secure 架構藍圖）、技能 `wow-121-migration`（12.x 秘密值）、
`.claude/notes/wow-1px-border-rules.md`。「功能對照表」「地雷 N」指同類插件的行為規格整理（不在 repo 裡），
本文件 §12 已把對照結果寫成自足的清單。

## 1. 需求

1. 名稱 `MiliUI_Flyouts`；指令 `/mfly`（長名 `/miliuiflyouts`）；SavedVariables `MiliUI_Flyouts_DB`；`Env.NAMESPACE = "MiliUIFly"`。
2. 同類插件的功能都要有，手把（gamepad）除外——這版不做，但留擴充點（§10）。
3. 「+」放置格：游標上有可放的東西並滑到快捷列按鈕時，旁邊（選單會伸出去那一側）出現一顆**跟按鈕一樣大**的「+」格。
4. 戰鬥中點按鈕展開選單，展開後各圖示有對應挑選鍵。
5. 正式服＋永恆版（TOC 帶 `16001`）；只支援暴雪內建快捷列。
6. 外觀三種可切：**1px 黑框直角（預設）**／職業色邊（套組 HUD 皮）／暴雪原生樣式。
7. 九種語系：enUS（原句 fallback）、zhTW、zhCN、koKR、jaJP、deDE、frFR、esES（esMX 共用）、ruRU。
8. 新手引導：不彈視窗；首次載入聊天印一行，設定視窗第一頁是圖文說明。
9. 精品完成品：效能與外觀第一；照 MiliUI 慣例切檔、用共用庫；有離線測試。
10. 資料不無聲消失：彈出列是帳號層的清單，從列上拿掉＝這個角色不再用、清單裡還在，可放回（§6.8）；真正刪除只在「你的彈出列」頁、要確認。
11. 設定檔只裝設定；彈出列整個帳號一份清單，每個角色記自己用哪幾個、掛在哪（§4）。角色之間可以各自一份（獨立）或同一份（同步，§6.15）。

## 2. 跟同類插件不同、刻意改進的地方

| 項目 | 我們的做法 |
|---|---|
| 找動作按鈕 | 明確名單（暴雪八條列＋存在性檢查），不走訪所有框架 |
| 讀宿主的鍵 | `GetBindingKey(指令)`＋`CLICK 按鈕名:LeftButton`，每顆兩次查詢，不掃上千個鍵組合 |
| 常駐輪詢 | **沒有常駐 ticker**。全事件驅動；輪詢只在「選單開著／游標上有東西／正在拖」時存在，走 `ns.Metro` |
| 高頻事件 | 冷卻、可用性、射程等只在**選單開著**（或有宿主在疊圖）時註冊 |
| 重新佈置 | 單一 flyout 變動只重排它；大小只重排位置；整套重排只在切設定檔、登入、脫戰結算、跟隨 |
| 挑選鍵存哪 | 存自己的 DB，**不寫進遊戲綁定**（不用 Bindings.xml） |
| 片段組織 | 具名子程序放在 root 的 attribute，`owner:RunAttribute("sub-名", …)`；不做多層字串互拼 |
| 存檔 | 只存玩家意圖；執行期衍生物不進存檔；有 `DB_VERSION` |
| 設定檔 | 自己的 `Core/Profiles.lua` 疊在 `MiliUIDB` 上 |
| 確認視窗、圖示視窗 | 自己的框，不用 StaticPopup、不呼叫暴雪圖示選擇範本 |
| 戰鬥中右鍵宿主 | 不開設定視窗（紅字說明） |
| 「+」 | 跟按鈕一樣大的格；停 0.15 秒才出現、會避開鄰居 |
| 自動 flyout 空了 | 宿主疊灰圖、提示寫「背包裡沒有」，點了不開空框 |
| 移除 | 從列上拿掉＝這個角色不再用（清單裡還在），`/mfly undo` 或「你的彈出列」頁放回；丟掉的技能之後放回列上自動接回一次（不限時，決策 M-7） |
| 彈出列與設定檔 | 分開：設定檔只裝設定；彈出列是帳號層清單＋每角色的使用記錄，換設定檔彈出列不變 |
| 跨角色 | 「你的彈出列」頁看得到所有角色的；拿別的角色的＝獨立一份或同步同一份，之後隨時切換 |
| 兩支同時載入 | 偵測到同類插件已載入就休眠，聊天說明（每次想開設定都再說一次） |
| 實機診斷 | `/mfly debug` 全文＋`/mfly trace` 追蹤模式（§6.10） |

## 3. 檔案切分

```
MiliUI_Flyouts/
├── MiliUI_Flyouts.toc  DESIGN.md  TESTING.md  DECISIONS.md
├── Api.lua                 斜線指令、收納選單、MiliUI_MenuEntries、對外 API
├── Core/
│   ├── Init.lua            ns、Print／Warn、啟動序、ns.CursorXY／ns.MouseFoci、衝突閘
│   ├── Media.lua           貼圖路徑、字型
│   ├── DB.lua              預設值、清洗（帳號層、設定檔、每角色；彈出列的那一份在 Store）、DB_VERSION
│   ├── Profiles.lua        設定檔（角色／職業／Default／自訂）、改名轉址；綁定 ns.store
│   ├── Model.lua           ★一個彈出列的內容操作
│   ├── Store.lua           ★帳號層的彈出列清單＋每角色的使用記錄（同步、獨立、刪除、清洗）
│   ├── Keys.lua            ★挑選鍵分配、修飾鍵版本、鍵名正規化、按鍵擷取
│   ├── Shape.lua           ★16 種形狀的幾何、自動方向、出界、落點命中
│   ├── AutoRules.lua       ★自動 flyout 的分類、排序、發牌、預設名稱、巨集識別行
│   ├── Actions.lua         動作種類層：身分、圖示、名稱、冷卻、數量、提示、拿起、施放屬性、巨集表
│   └── Bars.lua            宿主名單、列方向、格號與頁、宿主的鍵、鎖定快捷列
├── Secure/
│   ├── Snippets.lua        受限片段（一）：狀態、共用子程序（開合、綁定、挑選鍵、幾何、掛卸、換頁、換掛）
│   ├── Snippets_Edit.lua   受限片段（二）：內容增刪換、各 handler 的殼
│   ├── Root.lua            root 框、屬性、CallMethod 回呼、戰鬥閘
│   ├── Frames.lua          框池：menu／grip／entry／tail；只建不丟
│   └── Pager.lua           換頁狀態驅動器、自動收起的心跳框
├── Modules/
│   ├── Layout_Rules.lua    ★佈置的純函式（身分規則、層級、合併、緊貼的邊）；建 ns.Layout
│   ├── Layout.lua          佈置（Settle）、單一入口 Layout.Edit、Harvest
│   ├── Layout_Events.lua   佈置的時機：就緒序、片段回呼、遊戲事件、脫戰結算、登出、點外面關閉
│   ├── Follow.lua          跟著技能走：宿主偵測、拿在手上、丟棄判定、失聯、睡著
│   ├── Display.lua         圖示狀態：冷卻、明暗、數量、射程、鍵位文字
│   ├── Skin.lua            三種外觀、外觀數值
│   ├── HostOverlay.lua     宿主上的箭頭、外圈、名稱、疊圖
│   ├── Gap.lua             選單內的讓位（Drop／Move 共用）
│   ├── Drop.lua            游標上有東西時：「+」格、預覽、落點
│   ├── Move.lua            選單內拖曳重排、拖出移除
│   ├── Turn.lua            改方向的小把手
│   ├── Tooltip.lua         圖示與宿主的提示、提示行
│   ├── KeybindMode.lua     暴雪快速鍵位綁定模式整合
│   ├── Auto.lua            自動 flyout
│   ├── Diag.lua            /mfly debug、被擋動作監看、記錄
│   ├── Trash.lua           從列上拿掉、放回列上（Place）、最近拿掉的、自動接回
│   ├── Library.lua         「你的彈出列」的資料與操作、放下後小框的狀態與逾時
│   ├── Feedback.lua        成功回饋（閃一下）、第一次建立的教學
│   └── Trace.lua           追蹤模式
├── Options/                （視窗第一次開才建）Panel、Tab_Guide／General／Flyouts／Keys／Auto／Profiles／About、IconWindow、Confirm、Blizzard、
│                            SyncPrompt（放下後的小框）、SyncBox（右鍵視窗的同步那一列）
├── Locales/  Locale.lua ＋ 九個語系檔
├── Tests/    env.lua restricted.lua game.lua *_test.lua（不進 TOC）
└── Libs/     （vendor 共用層：MiliUIWidgets、Callbacks、MiliUIDB）
```

標 ★ 的**不呼叫任何 WoW API**，離線測試直接載入。單檔約 800 行內；撞 200 local／60 upvalue 之前先切檔或把常數收進表。

### 3.0 啟動序

`PLAYER_LOGIN` 一次：`DB.Init()` →（**戰鬥中登入＝戰鬥中 /reload：以下整段延到 `PLAYER_REGEN_ENABLED`**；這段期間
`ns.started` 為 false，各模組事件早退，會讀設定檔或開視窗的指令說明「戰鬥結束後才啟動」）→ 衝突閘（同類插件已載入 →
`ns.dormant`、`ns.conflict`、聊天說明、什麼都不啟動；之後每次想開設定都重印）→ `Profiles.Init()` → `ns.OnStart` 登記的函式 →
`ns.Fire("Init")` → 首次載入（`db.seen`）5 秒後聊天印一行引導。

```lua
ns.OnStart(stage, fn)   -- stage: "data" | "secure" | "layout" | "ui"，數字小的先跑、同階段照登記順序；各自 xpcall
```
`secure` 只建 root；pager 與對暴雪動作按鈕的包裝**延到第一次佈置出 ≥1 個 flyout**；`layout` 第一次佈置與就緒重試；
`ui` 外觀、提示、「+」格、自動 flyout、追蹤模式（`db.trace` 開著就重新打開）。
其他廣播：`ProfileChanged(reason)`、`CombatStarting`、`CombatEnded(flushed)`、`FramesCreated(f, set)`（只建零件）、`FramesBuilt(f, set)`（上色；一定在前者之後）、`Laid(reason, f?)`、
`Ready`、`SkinChanged`、`TrashChanged`（拿掉／放回／自動接回）、`Placed(fly, place)`（從頁面拿起來的放成了）、`LibraryChanged`（清單或使用記錄變了）、
`PromptChanged(why)`（放下後的小框出現／收掉）、`OptionsShown／Hidden／Laid`、`ShowOptionsTab(id)`。

### 3.1 Model（★）
```
Model.MAX = 12；Model.KINDS
Model.Valid(e) / Copy(e, withKey) / Same(a, b, base?) / Key(e) / FlyKey(fly) / Hash(s)
Model.Find(list, e, base?, skip?) → i
Model.New(main, add, base?) → fly | nil, "same"|"invalid"
Model.EnsureMain(fly, base?)
Model.Add(fly, e, pos?, { base, auto }?) → ok, err("invalid"|"auto"|"dupe"|"full"), at   失敗時清單不動
Model.Replace(fly, i, e, opts?) → ok, err("self"|"dupe"|…), old      新的接手那一格的鍵
Model.Swap(fly, i, j) / Move(fly, from, to)                         （測試用）
Model.Remove(fly, i, have?, hide?) → removed, dissolve               dissolve 看「可見」清單
Model.WouldDissolve / Visible(fly, have?, hide?) → { 原始索引 }
Model.SetKey(fly, i, key) → 被搶走鍵的舊主人
Model.SortRanks(fly, rankOf) → changed；Model.Dedupe；Model.Normalize(fly, base?) → 能不能用
Model.Canon(fly, base) → changed      法術換回基礎法術（冪等；拿不到資料不動；換完去重，決策 H-2）
```
`Key`：`"kind:id"`，巨集再接 `"#"..Hash(內文)`；`FlyKey`：main 的 Key，有 slot 再接 `"@"..slot`（舊模型的每角色記錄用它當鍵；
現在每角色的資料掛在使用記錄上，執行期不再用它，留給測試）。

### 3.1b Store（★，決策 J-1～J-8）
```
Store.Bind(sv, me) → st；Store.Active() → 目前角色在用的 { fly… }（ns.store 沒綁時是空表）；Store.Clean(sv, cleanFly)
Store.Content(fly) / SameContent(a, b) / CONTENT；RECENT_MAX = 10
st:Char(key?) / Get(id) / List() / UseOf(fly|id, key?) → use, i / Users(id) / Others(id) / Synced(x) / Mine(key?) / Characters()
st:New(fly) / Create(fly, use?) / Add(id, fields?, pend?) / Settle(x) / Unplace(x) / Pending(x) / Drop(x, why?, now?, again?) / Copy(id)
st:Detach(x) / SyncWith(x, target) / Delete(id) / Recent() / RecentOf(x) / UserCount(x)（快取）
st.list（Active 那張表，改動時就地重建）；st.uses[fly] = use（熱路徑查表）
```

### 3.2 Keys（★）
```
Keys.DEFAULT（1 … = 共 12）／Keys.CLOSE（{ "ESCAPE" }）／Keys.MODS
Keys.Normalize(key)；Keys.Split；Keys.Prefix；Keys.HasModifier；Keys.IsMouse（測試用）
Keys.Assign(n, own, spot, set?) → assigned；Keys.Plan(assigned, hostKeys) → plan, shared
Keys.Capture(input, alt, ctrl, shift, meta) → "cancel"|"clear"|鍵|nil
```
分配：自己的 → 設定檔的挑選鍵（`spotKeys`）→ 預設同號 → 預設裡第一個沒人用的。執行期只用片段的 `keys` 子程序，這兩支留給測試逐案比對。

### 3.3 Shape（★）
座標以宿主中心為原點；`Fits`／`Nearest`／`Auto` 的宿主與游標參數是 UIParent 座標。
```
Shape.LIST（16 種）／DIR／M（基準尺寸）；Valid / Equal / Id / FromId / Straight；Index / Resolve（測試用）
Shape.Auto(vertical, hostX, hostY, sw, sh)；Shape.Normalize(s, auto)（往外＋等於自動 → nil）
Shape.Metrics(hostW, size)；Shape.Layout(s, n, m, hostW, hostH, tail?) → lay；Shape.EndPoint；Shape.Fits
Shape.Dist2；SWITCH_RATIO = 0.6；ShouldSwitch；Nearest(…) → shape|nil, d2；HitTest(lay, x, y)；EDGE = 0.1
```
形狀 id：`"TOP"`（往外）、`"TOP>RIGHT"`（沿上邊往右）、`"TOP=MID"`（上方置中）。尾端「+」格＝第 n+1 格。
落點（`HitTest`）：圖示間的縫＋每顆圖示沿排列方向兩端各 `EDGE`（圖示的 10%）＝「之間」（插入），中間 80%＝「正中」（取代）；
兩顆之間的「之間」區一共 10 單位寬（3＋縫 4＋3）。戰鬥中片段 `ENTRY_DROP_PRE` 在載入時把同一個 `EDGE` 組進字串（決策 I-4）。

### 3.4 Actions
```
A.FromCursor() → entry | nil, "empty"|"unsupported"|"pet"|"secret"；A.CursorKind()
A.FromAction(slot) → entry | nil, reason
A.Accepts(kind, inCombat)（戰鬥中只收 spell／item／macro）；A.RejectText(reason)
   reason：combat full dupe auto secret pet autohost unsupported
A.BaseSpell / Same / IsToy / SpellOf / ItemOf；A.MacroIndex(e) → index, unique；A.MacroIndexOfAction(slot, id, sub)
A.Current(spellID)（目前的覆蓋）；A.Gone(e)（套裝被刪或改名）；A.BagsReady()（行囊 0 格＝背包還沒載入）
A.EachMacro(fn(i, name, icon, body))；A.MacroSlots() → 一般幾支, 角色幾支, 一般上限, 角色上限；A.InvalidateMacros()
A.Icon(e, sp?) / Name / Count；A.Cooldown(e, sp?, it?)；A.Charges；A.Usable；A.InRange；A.Have（背包沒載入回 nil）；A.Rank
   A.Usable：沒學的技能（A.Unlearned：基礎與目前的覆蓋每支 API 都說沒有、名稱也查不到編號）算不可用；只能裝備的物品算可用（決策 L-1、L-2）
A.Tooltip(tip, e)（存取器只認回傳 true；false／nil 退下一種畫法、記診斷、提示框接回擁有者）；A.Pickup(e) → bool（失敗記診斷）
A.Attributes(e) → 施放屬性表；A.ATTRS；A.RANDOM_MOUNT；A.MOUNT_TYPE（"mfmount"）；A.SummonMount(btn)（entry 的 rawget 欄位）
```

### 3.5 Bars
```
Bars.LIST／N；Each(fn(button, name, bar, index))；Info(name)；IsPaged(name)；Slot(button)（戰鬥中 nil）
Bars.AbsoluteSlot（測試用）；SplitSlot；PageFor(s)（★）；CurrentPage()
Bars.HostKeys(name)；Bars.KeysOf(…)（吃已拿到的 GetBindingKey 原始值）；Classify(neighbors)（★）
Bars.IsVertical(button)（由近到遠，第一顆看得到的鄰居決定）；Center(button) → x, y, w, h；Locked()；PickupModifier()
```

### 3.6 Profiles
`Profiles.Bind(sv, env) → mgr`（env 注入角色鍵、職業、戰鬥狀態等，離線可測）；`mgr:Use／Create／Copy／CopyFrom／Rename／Delete／Reset`
回 `ok, err`；`mgr:ActiveName／Active／List／Users／Resolve／Fixed／Choices／CanRename／Char`。
遊戲端：`Profiles.Init()`、`Profiles.mgr`、`Profiles.Do(method, …)`、`Profiles.ErrorText`、`Profiles.DisplayName`。

### 3.7 Secure
```
Snippets.SUBS[名]（裝成 root 的 "sub-<名>"）；殼 HOST_CLICK_PRE/POST … PAGER_STATE、PAGER_DRIVER
Snippets.STATE = {}（片段允許的環境全域：刻意是空的）；Snippets.ST（reset 清的跨呼叫狀態屬性）
Snippets.MENU/GRIP/TAIL/ENTRY/ROOT/PAGER（框名前綴）；Snippets.ENTRY_ATTRS
Snippets.GEOM（= Shape.M）；Snippets.GRIPG = { LONG 0.6, SHORT 0.3, TUCK 0.15, MIN_LEVEL 510, MLEVEL 520 }

Root.Init()；Root.frame；Root.Get；Root.Set(name, v) → bool（值沒變不寫；戰鬥中 false）；Root.writes
Root.Ref(label, frame)；Root.Run(body)；Root.Sub(名, …) → bool（固定一條 Execute 字串，參數走 rs-call／rs-a1..4）
Root.Wrap(frame, script, pre, post) → ok（Root.wraps 記成敗）
Root.Guard(key, fn) → bool（脫戰立刻 xpcall 跑；戰鬥中記 pending，同 key 只留最後一個，脫戰依序結算）；Root.Pending()
Root.On(method, fn)／Root.Off(method, fn)：片段 owner:CallMethod 的接收者（逐一 xpcall）
   OnOpen(f) OnShut(f) OnHome(f, 名) OnUnhome(f, 名, why) OnPlaced(f, side, run, scale, tuck)
   OnPicked(f, i) OnChanged(f, why, i) OnRefused(f, reason) OnHostMenu(f)
   OnDropRequest(f, where, i) OnDragRequest(f, i) OnEntryPlace(f, i) OnTailClick(f) OnTrace(殼名, …)
   why（OnUnhome）："carried"|"asleep"|"bumped"|"dissolved"|"lost"|"reset"|"error"
   why（OnChanged）："add"|"replace"|"swap"|"remove"|"dissolved"；i＝剛放進去的那一格
   reason（OnRefused）：A.RejectText 的那幾種＋"empty"（一顆都看不到：自動彈出列吃完，或一般的全用完又開著「隱藏用完的物品」）
   ⚠ 接收者跑在片段執行中途：不准同步 Root.Run／Sub（要動屬性用 Layout.Later 延一幀）

Frames.Ensure(f) → set|nil；Get(f)；Entry(f, i)；count；EnableTail(on)；Art(frame) → 美術層（普通子框）
Pager.Init()（先叫 InitBeat）；Pager.InitBeat()；Pager.Refresh()；Pager.frame；Pager.driver；Pager.beat
Snippets.BEAT（心跳框名）；Snippets.BEATS_PER_SEC = 5（單位監看管理器 0.2 秒一拍）；Snippets.BEAT_STATE（心跳框的 _onstate-unitexists）
```

### 3.8 Modules
```
Layout（★純函式在 Layout_Rules.lua）
  ★LeadOf(kind, id, sub)；LeadFromEntry(e)；SpellLeads(base, cur)；MenuLevel(levels)；Merge(full, vis, newVis)；KeyList(keys)；FromIdent(ident, macroInfo)
  ★TightSides(rects) → { [名] = ";TOP;LEFT;"|nil }；SAFE_ACTION_TYPES
  All(reason) → ok, real；One(f)（戰鬥中＝排整套）；Resize()（只發佈大小、重排掛著的）；Shut()
  Edit(fly, fn, opts) → fn 的回傳：改存檔的單一入口（opts = { all, reason, host, feedback, at }）
  IndexOf(fly) → f；Delete(fly, why?)（這個角色不再用；why＝"discard"|"dissolved" 記進最近拿掉的）；UseOf(fly) → use；SlotOf(fly) → 主列格號
  Harvest(f, force) → "kept"|"changed"|"deleted"|nil；EntryAt(f, i)；IdentOf(e)；SlotSig(slot)
  SaveChar(prune)；CharRecord()；PublishButtons()／PublishGlobals(p)；KeysChanged()；WrapButtons()；Wrapped()（測試用）
  Later(fn, a, b, c)；Soon(reason)；OnClickOutside()；SyncHold()（自動收起的 acpause，延一幀算）
  rt = { fly, host, hostOf, why, vis, byIdent, dirty, hostSlot, pageSlot, lostKeys, slotSig, combatDirty, nfly }
Follow
  KeyOf(e)；Scan() → { [key] = { {name, shown, paged, slot, bar}… } }
  Resolve(fly, scan, taken, remembered) → 名|nil, why（"asleep"|"carried"|"lost"|"discard"|"unplaced"）, cand, moved
  carry[fly]（place＝從頁面拿起來的）；Place(fly, place)；landed[fly]／dropped[fly]；DISCARD_DELAY 0.2；SLOT_DELAY 0.1；CombatSlotsChanged() → bool
  ★Pick(cands, current, exclude, taken)；★AfterDrop(cands, exclude, hostHidden, taken)
Display：Refresh(f)；Update(f)；Range(f)；KeyText(key)；SetWatch(key, on)；Tint(e)；BuildEntry(e)；SampleEntry(…)
  PaintCooldown(cd, how, a, b, c)；PaintCount(fs, text)（宿主疊圖共用）
Skin：Apply(f)；ApplyAll()；Current()；Relayout(f)；ShowTail(on)；TailState(f, state)；Cell(parent)；PaintCell(h, sizeFrame, state, icon?, alpha?)
  Mark(e, on)；Colors()；RingColor() → r, g, b；ATLAS；PALETTE；Sample／LayoutSample／PaintSample
HostOverlay：Parts[f]；Refresh(f)；Paint(f)／PaintAll()；★Pick(o)；Want(fly, p?, char?, empty?)；Shown(f)
  DropHint(on)；SetEmpty(f, icon)；UseEntry(f, i)；RestoreFirst(f)；Watch()／UpdateCooldowns()；SetHover(f)；Sample／PaintSample
Gap：M；Geom(f)；★Cell／Rect／Hit／Dwell／Order；Begin(f, opts)；Target；Mouse；CellOnScreen；End(restore, deferred)；sess
Drop：cur；plate；Active()；CommitPlate()；CommitMenu(f, where?, i?)；IsFull(f)；GRACE／GAP_DWELL／PLATE_DWELL
  ★Verdict(fly, e, main, base?) → "new"|"add"|"full"|"dupe"|"auto"|"same"|"autohost"|"invalid"
  ★PlateAt／PlateAvoid／Overlaps／InUnion／FromSnippet
Move：Start(f, i)；Cancel(deferred)；Active()；LAND／GAP_DWELL／CENTER_DWELL／SHRINK；★Result；★Outside
Turn：Active()；Cancel()；IsMouseOver()；★Step；HOLD 0.08、LINGER 0.4
Tooltip：Entry(e)；Host(tip, f)；★Hints(o)；★HostHints(combat)；★Anchor(side, run, rightHalf)
KeybindMode：Active()；EntryTip(e)；Key(input)；★Compose；★Snapshot；★Restore
Auto：Available／Name／Icon／Texture／EmptyText(code)；Pickup(code)；FromSlash(word)；Content(code)；Refresh(reason, noLayout)
  Adopt(scan) → bool（只認看得到的按鈕；接回這個角色自己的那一份）；MacroWindowOpen()；Mixes／CreateMix／DeleteMix／SetLook；PartName／PARTS()
  MacroOf(code) → index, name, icon, body；SyncMacros() → changed
  AnyClaimable() → bool（有待認領的 #mfly 巨集）；Claimable(e) → bool（這個動作格內容是待認領的 #mfly 巨集）
Diag：Note(kind, text)；Lines()；Summary()；blocked
Trash：Push(fly, why)；List()；Label(fly)；Place(fly, place?)；Restore(i)；Undo()；ReturnKeys()；AutoReturn(scan)；Invalidate()
Library：Chars()；Rows(key?)；CharName(key, plain?)；NameList(keys, max?)；CanUse(fly)；SyncInfo(fly, key?)；OnCursor(fly)；★PromptSpot(…)；
  Place(fly)；Detach(fly)；SyncWith(fly, target, confirmed?)；SyncWithSource(fly)；AskSync(fly, target?, after?)；Copy(fly)；Delete(fly)；DeleteText(fly)
  prompt；Choose("sync"|"separate")；ClosePrompt(why)；PROMPT_SECS = 8
SyncPrompt：Paint()；Frame()（測試用）　SyncBox：Build(win, anchor)；Paint(win, fly, draft)；Dirty(fly, draft)（草稿改過＝切換前先確認，K-9）
Feedback：Done(fly, kind, at)；Host(f)；Entry(f, i)；played（測試用）
Trace：on；Start(silent?)；Stop()；Add(text)；Lines()；Show()；HasLines()；MAX = 400
Options：Open(tab)／IsShown()／MakeCtx／PEACE／BACK／Refreshers／RefreshEverything；CaptureKey／CancelCapture／Capturing（測試用）
IconWindow：Open(f)／OpenMix(code)／Close()／Accept()；★Draft／SetDraftKey／Commit／Match
Confirm：Show(spec)／Accept()／Cancel()
ns.TipText(tip, text, r, g, b, wrap)：提示框第一行（ClearLines＋AddLine，不用 12.2 標成保護的 SetText）
ns.CursorXY()／ns.MouseFoci()；ns.Print／ns.Warn／ns.PrintConflict
全域 MiliUIFlyoutsAPI：Watch(fn) → 取消函式；FlyoutOf(按鈕名)（info 帶 id、synced）；KeyTarget(按鈕名, 鍵)；Toggle(按鈕名)；IsOpen()；version
```

## 4. 資料模型

```lua
MiliUI_Flyouts_DB = {
  dbVersion = 1,
  flyouts = { [id] = {                -- 整個帳號一份清單（決策 J-1）；id 單調遞增、不重用
      id, owner = 角色鍵,               -- 建立它的角色（頁面上「誰的」、沒人用時列在誰底下）
      src = id?,                       -- 從哪一份複製來的（獨立的複本；「跟來源同步」用。來源被刪就清掉）
      main    = { kind, id, text? },  -- 宿主格上那個動作的身分（flyout 認它，不認格子）
      entries = { { kind, id, text?, key? }, … },   -- 第一筆是 main 的複本；最多 12
      shape   = { side, run, mid }?,  -- 沒有＝自動
      name, icon, tipMode, tip,       -- 宿主的自訂
      hostIcon = "last"|"entry"|"custom"|nil, first = {…}?, showLast = true|false|nil,
      auto    = "food"|"mix3"|nil,
  } },
  nextFly = n,
  profiles = { [名稱] = {              -- 只裝設定（決策 J-1）
      size = 1, background = true, backAlpha = 1, skin = "black"|"class"|"blizzard",
      hideLacking = false, keepRanks = true, twice = false, showLast = false, closeOutside = true,
      rangeTint = false, autoBack = true,
      autoCloseOn = true, autoClose = 5,  -- 自動收起：開關＋秒數（1–10）。實際秒數＝DB.AutoCloseSecs（決策 I-2）
      spotKeys = { [1..12] = 鍵名 }?,     -- 沒有＝預設 1 2 3 4 5 6 7 8 9 0 - =
  } },
  chars  = { [角色鍵] = { profile, name, class,          -- class：頁面上角色名的職業色
               laid = { [宿主名] = { way, scale } },
               use = { { id, host?, slot?, last?, pend? }, … },  -- 這個角色在用哪幾個（順序＝佈置的編號）、掛在哪顆、主列格號、上次用的；
                                                         -- pend＝從頁面拿到游標上、還沒放成（{ temp?, ask? }；登入清洗退掉，決策 K-4）
               recent = { { id, t, why, again?, slot? }, … }? } },   -- 最近從列上拿掉的（新的在前，最多 Store.RECENT_MAX）
  moved  = { [舊名] = 新名 },
  hints = true, seen = false, taught = false, trace = false,   -- 帳號層
  mixes  = { list = { { id = "mix1", parts = { "food", "c8", … }, name?, icon? }, … }, next = n },   -- 最多 7
  diag   = { { line, t, n? }, … },        -- 診斷記錄（最近 60 行）
  optionsWindow = { x, y }, optionsTab = "guide"|…,
}
```

- **跟著彈出列走的**（`Store.CONTENT`）：內容與外觀——main、entries（含每顆專屬的鍵）、形狀（方向）、名稱、圖示、提示、按鈕圖示來源、showLast、auto。
  **跟角色走的**（`use`）：掛在哪顆（`host`）、主列格號（`slot`）、上次用的（`last`）；方向的最後實測（`laid`）。決策 J-4。
- **只出現在放過的角色**：佈置只看這個角色的 `use`。列上有同樣的技能，也不會長出別的角色的彈出列（決策 J-1）。
- **同步＝好幾個角色的 `use` 指著同一個 id；獨立＝各自一份**（複製成新 id，`src` 記來源）。沒有「共用旗標」：有沒有在同步就是看幾個角色在用。
  一邊改內容，另一邊下次登入（或下次佈置）就是新內容。§6.15。
- 從列上拿掉＝這個角色的 `use` 拿掉、清單裡還在；`discard`／`dissolved` 另外記進 `recent`（拿掉時的主列格號一起記，放回時那一格還是它就沿用）。
- 「隱藏用完的物品」不改存檔：`entries` 永遠是完整清單，可見子集執行期算。
- 宿主的自訂：`name`（≤16 字）、`icon`、`tipMode`＝`"name"`｜`"text"`｜`nil`、`tip`（≤200 字）、
  `hostIcon`＝`"last"`｜`"entry"`（宿主格真的換成選單裡某一顆，原本的 main 記在 `first`）｜`"custom"`｜`nil`。
  疊圖優先序（HostOverlay.Pick）：空了的灰圖 → 戰鬥中選的那顆 → 上次用的（還在選單裡才算）→ 自訂圖 → 原本的。
- 角色鍵：GUID；拿不到或是秘密值時用「名字-伺服器」。`/mfly debug` 與追蹤記錄都不印角色名與伺服器（同步只印人數）。
- 種類：`spell`／`item`（玩具執行期判斷）／`macro`（名稱＋內文）／`mount`／`battlepet`／`equipmentset`／`outfit`。
- 法術存**基礎法術**（會變成另一個法術的技能：存變身前的那個；施放它＝遊戲施放目前的覆蓋，同暴雪自己的彈出列）。舊資料裡變身後的編號在清洗與佈置時
  冪等校正（不是版本遷移，決策 H-2）。套裝存名稱（施放屬性也收名稱），改名或刪除後那一顆灰掉、提示說明，不自動刪。
- 自動 flyout 的記錄：`{ auto = 代號, main = { kind = "macro", id = 巨集名, text = "#mfly:代號" }, entries = 執行期填 }`。**一律獨立、不能同步**
  （宿主巨集與內容都是每個角色的；決策 J-5），每個角色每一種最多用一份。
- 清洗（`DB.Init` → `Store.Clean`＋`DB.CleanFly`）：代號不合法、Normalize 失敗的彈出列整筆丟；名稱與提示去掉 `|` 與引號；形狀、鍵正規化；
  `hostIcon` 缺對應資料就清。使用記錄：指著不存在的（別的角色刪掉的）、同一個 id 第二筆、型別壞的丟；`recent` 同理。
  **沒有任何人用的彈出列留著**（頁面上列在擁有者底下「沒在用」），不自動清。擁有者的角色記錄不在了：頁面寫「不明的角色」。
- 舊模型（彈出列在設定檔裡）的欄位：`profiles[*].flyouts`／`trash`、`chars[*].hosts`／`last` 在載入清洗時**直接丟，不轉換**（決策 J-7）。
- 新欄位靠 nil-merge 補預設；**改既有預設值要配遷移，寫遷移前先問使用者**（套組規矩）。

## 5. Secure 引擎

### 5.1 框

| 框 | 模板 | 名稱 | 備註 |
|---|---|---|---|
| root | `SecureHandlerBaseTemplate` | `MiliUIFlyoutsRoot` | 隱藏；所有屬性與片段的 `owner`；綁定的擁有者 |
| menu×N | `SecureHandlerBaseTemplate` | `MiliUIFlyoutsMenu<f>` | parent UIParent；錨在宿主 CENTER、`SetScale`、strata 跟宿主、level＝`mlevel`；整塊吃滑鼠 |
| entry×12 | `SecureActionButtonTemplate` | `MiliUIFlyoutsEntry<f>_<i>` | parent menu；AnyDown＋AnyUp；拖 LeftButton |
| tail×N | `SecureActionButtonTemplate`（不設 type） | `MiliUIFlyoutsTail<f>` | 選單尾端外側的「+」格；平時不吃滑鼠 |
| grip×N | `SecureActionButtonTemplate`（不設 type） | `MiliUIFlyoutsGrip<f>` | home 時 `SetParent(宿主)`；宿主的鍵、關閉鍵的點擊靶；箭頭；戰鬥中的備用落點 |
| pager | `SecureHandlerStateTemplate` | `MiliUIFlyoutsPager` | 追主列換頁、變形、載具、寵物對戰 |
| beat | `SecureHandlerStateTemplate` | `MiliUIFlyoutsBeat` | 自動收起的心跳（`unit=player`、只在選單開著時登記單位監看）；開著時錨到那顆按鈕＝「滑鼠在按鈕上」的範圍；不吃滑鼠、沒有貼圖 |

全部脫戰建立、只建不丟。外觀一律畫在各框的「美術層」（`Frames.Art`：普通子框，不吃滑鼠）——子框不繼承保護，
戰鬥中換宿主／換方向時改貼圖位置不會被擋。

### 5.2 屬性（root 上；`Secure/Snippets.lua` 檔頭是同一份）

| 範圍 | 屬性 |
|---|---|
| 全域 | `acticks`（自動收起：幾拍沒人碰就關；nil＝功能關）`acpause`（插件脫戰設的「先別關」）`open` `size` `twice` `mousecast` `mousemod` `barslocked` `carrying`（脫戰游標有東西）`binding`（快速鍵位綁定模式）`plugindrag`（脫戰拖放交給插件）`trace`（追蹤模式）`nfly` `defkeys` `ckeys` `spot<i>` `mlevel` `page` `petbattle` `nobars` `rs-call` `rs-a1..4` |
| flyout f | `host<f>` `count<f>` `cap<f>`（戰鬥中最多看得到幾顆）`shape<f>` `lead<f>`（main 的動作格身分）`leads<f>`（法術 main：`";spell:<基礎>;spell:<目前的覆蓋>;"`）`anyspell<f>`（主列那一格脫戰確認過是 main）`auto<f>` `slot<f>` `gone<f>` `holds<f>` `lastid<f>` `side<f>` `run<f>` `ek<f>_<i>` `pk<f>_<j>`／`pe<f>_<j>`／`pkn<f>`／`pkb<f>`（挑選鍵計畫） |
| 按鈕名 | `host-<名>` `slot-<名>` `paged-<名>` `bkeys-<名>` `bw-`／`bh-<名>`（UIParent 單位）`way-<名>` `gw-`／`gh-<名>`（宿主自己單位）`bs-`／`bl-<名>`（strata／level）`gt-<名>`（緊貼別顆按鈕的邊：`";TOP;LEFT;"`）；frameref `b-<名>` |
| 格號 | `page-<絕對格號>`（→ f） |
| 跨呼叫狀態 | `st-held` `st-hkey` `st-picked` `st-armed` `st-carry` `st-setdown` `st-outf` `st-outi` `st-outid` `st-outkey` `st-ate` `st-sus` `st-acn`（自動收起連續幾拍沒人碰）`st-cid`（戰鬥中拖走宿主當下那一格的身分）（`reset` 清掉） |
| 框參照 | `menu<f>` `grip<f>` `tail<f>` `e<f>_<i>` `b-<名>` `beat`（心跳框） |
| entry 自己 | `fly` `idx` `ident` `alias`（法術：目前的覆蓋，去重用）`ekey` `help` `harm` ＋施放屬性（坐騎：`type=mfmount`＋`mountid`） |

片段**不讀宿主 handle 的任何讀取方法**（12.2 的存取限制會把碰過的框設成 forbidden）：寬高、strata、level 由插件脫戰發佈成屬性，
宿主 handle 只當 `SetPoint`／`SetParent` 的相對框。

身分有兩種：**ident**（選單內容；巨集是 `macro:<巨集編號>`）與 **lead**（動作格；受限版 `GetActionInfo` 的 `kind:id`）。
lead 規則（片段 `ident` 與插件側 `Layout.LeadOf` **同一套**，測試逐種比對）：受限環境只對 spell／companion／item／macro／flyout／outfit
給編號，其他只認種類；一鍵輔助只認 `assistedcombat`；巨集沒有子類型時是 `macro:<編號>`、帶子類型只認 `macro`。
`match`：兩邊都是巨集就當同一支（§5.5 假設 2）；也認 `leads<f>`；換頁（`page`）時 `anyspell<f>` 有值就「兩邊都是法術就認」——
會變成另一個法術的技能，動作格回報目前的覆蓋，受限環境沒有換回基礎的 API，變身又可能戰鬥中才第一次發生（決策 H-2）。
戰鬥中拖走有彈出列的宿主時記 `st-cid`（那一格當下的身分），放到別顆 `settle` 也認它。

### 5.3 片段

**子程序**（插件 Lua 脫戰也叫同一份，執行期只有這一份實作）：

| 名 | 做什麼 |
|---|---|
| `reset` | 清 `st-*` |
| `ident(slot)`／`match(f, id)`／`find(f, ident)` | 動作格身分、是不是 f 的 main、選單裡哪一格 |
| `shut(f?, nobind)`／`show(f)` | 開合（同時只開一個）；寵物對戰中、或一顆都沒有（`OnRefused "empty"`）時 show 不開。show 最後叫 `arm`；shut 關到沒有選單開著時取消心跳登記、清 `st-acn` |
| `zone(f)`／`arm(f)`／`beat` | 自動收起（§5.6）：心跳框疊到 f 的按鈕上／開始計（有 `acticks` 才 `RegisterUnitWatch`）／一拍（滑鼠在選單、尾端「+」、grip、按鈕上或暫停中歸零，數滿走 `shut(f)`） |
| `bind` | 整份重綁：宿主鍵 → grip；開著的：連按兩次、挑選鍵（修飾鍵版本按鍵名 `KeyMod`）、關閉鍵。寵物對戰一個都不綁；載具／覆蓋列時藏起來的不分頁列上的宿主不綁 |
| `keys(f)` | 挑選鍵分配＋計畫 |
| `place(f)` | 選單縮放／位置／大小、各格、「+」格、grip（緊貼的邊縮進宿主）、strata／level；開著的那個順手叫 `zone`；回報 `OnPlaced(…, tuck)` |
| `home(f, 名)`／`unhome(f, why)` | 掛上／卸下 |
| `page` | 主列換頁、寫 `petbattle`／`nobars`（變了重綁） |
| `settle(名)` | 戰鬥中拖走／放下／點一下放下之後對照格子重新判斷；有變動、或拿在手上的記號清掉時一併清 `st-ate`／`st-sus`（它們屬於「這一次拿在手上」） |
| `setentry`／`copy`／`rehold`／`changed(f, why, i)` | 寫一格、搬一格、重建 holds、變動收尾 |
| `insert`／`remove` | 插入（到 `cap<f>` 回 "full"）／移除（剩 ≤1 顆解散） |
| `refuse`／`drop`／`dragout` | 拒收、放下的判定與執行（鍵跟著圖示走）、拖出 |

**殼**：`HOST_CLICK_PRE/POST`、`HOST_DRAG_PRE/POST`、`HOST_DROP_PRE/POST`、`GRIP_CLICK_PRE`、`GRIP_DROP_PRE`（grip 與 tail 共用）、
`TAIL_CLICK_PRE`、`ENTRY_CLICK_PRE/POST`、`ENTRY_DRAG_PRE`、`ENTRY_DROP_PRE`、`PAGER_STATE`、`BEAT_STATE`（心跳框）。每個殼開頭讀一次 `trace`，開著才回報。

規矩：Lua 5.1 語法；片段字串裡（連註解）**不能出現 `function` 與大括號**；只用白名單 API；字串函式用全域版；
環境全域一個都不用（跨呼叫狀態全部走 root 屬性）；「脫戰由插件做」的殼開頭 `if not PlayerInCombat() then return end`；
插件的 SecureActionButton 拿不到「這是滑鼠」的旗標 ⇒ entry 的殼每次按下都設 `useOnKeyDown`。

### 5.4 插件 Lua 側

- 會碰屬性／WrapScript／SetFrameRef／Execute／保護框幾何的函式走 `Root.Guard`。
- `PLAYER_REGEN_DISABLED`（鎖定前最後窗口，同步）：清 `carrying`／`binding`、tail 開滑鼠、各模組收拖曳／預覽／轉向／排著的跟隨。
- `PLAYER_REGEN_ENABLED`：`reset` → pending 結算 → `CombatEnded` → 需要時整套重排。
- 對暴雪動作按鈕：只 `WrapScript`；**不 SetScript、不 HookScript、不寫欄位、不 SetAttribute**；`P.Size`／`P.Point` 不准用在暴雪框上。
- **戰鬥中插件 Lua 不讀宿主**：戰鬥中的外觀只用片段 CallMethod 傳來的資料與自己的框。
- 會在暴雪 secure 流程裡同步派送的事件（`CURSOR_CHANGED`、`ACTIONBAR_SLOT_CHANGED`、格線、冷卻類、`CVAR_UPDATE`、`UPDATE_MACROS`）：處理器只記旗標，下一幀做。
- CallMethod 接收者跑在片段中途：只畫外觀、記帳；要動屬性用 `Layout.Later`。
- 我們自己的覆蓋綁定也會觸發 `UPDATE_BINDINGS`：用 `GetBindingKey` 跟記下的原始值比，有變才重排。
- grip「按下」的樣子不掛 `OnMouseDown`／`OnMouseUp`（會染髒那次點擊），改聽 `GLOBAL_MOUSE_DOWN/UP`（只在滑過箭頭時）。
- 包裝範圍：第一次佈置出 ≥1 個 flyout 時才包（`OnClick`／`OnDragStart`／`OnReceiveDrag`）並掛換頁驅動器；全部刪光後到重載前仍包著
  （拆要 `UnwrapScript`；零 flyout 時殼只多讀幾個屬性就交還）。
- 碰到暴雪物件的地方（全部清單）：`hooksecurefunc(GameTooltip, "SetAction")`、`GameTooltip:HookScript("OnHide")`、
  `QuickKeybindFrame:HookScript("OnKeyDown")`＋`hooksecurefunc(QuickKeybindFrame, "CancelBinding")`、
  宿主的 `Name`／`Count`／`cooldown`／`chargeCooldown`／`lossOfControlCooldown` region 的 `SetAlpha`，以及三個冷卻框的
  `SetDrawBling`（疊圖期間關、拿掉照脫戰記下的原值還原；讀不到明文時照暴雪模板值：冷卻／失控 false、充能 true）（脫戰記下、可還原；失敗記診斷）、
  `PlaceAction`（宿主換成選單裡某一顆，脫戰）、`MacroFrame:IsShown`（只讀，開著時不動巨集）。
- 我們自己的 secure 框上掛的：entry／tail／grip 的 `OnEnter`／`OnLeave`（HookScript）、menu 的 `OnReceiveDrag`（SetScript）、
  快速鍵位綁定模式期間 entry 的 `OnMouseWheel`；entry 的欄位 `mfmount`（坐騎的自訂動作型別：暴雪 `PerformAction` 用 `rawget` 找到後
  `forceinsecure` 呼叫，裡面只叫不受保護的 `C_MountJournal.SummonByID`；決策 H-3）。

### 5.5 引擎假設與退路

原始碼看不出來、只能實機驗的三個引擎行為。每一個都設計成「假設不成立時仍可用」，追蹤模式（§6.10）的記錄能分辨是哪一種。

**假設 1：按鍵的放開送到哪。** 假設放開送給「當下綁著那個鍵的目標」或「按下時的目標」都行——按住宿主鍵期間那個鍵不改綁別處
（`bind` 跳過 `st-hkey`），挑選鍵的按下與放開之間也不重綁，所以兩種派送方式結果相同。
- 若放開**根本沒送到**（例：按下時 `bind` 清掉又重設了同一個鍵）：`st-held` 卡著。退路：再按一次宿主鍵＝按下時 `open == f` → `shut`
  （同時清 `st-held`）；ESC 不受影響（只有和按住的鍵同一個時才跳過）；挑選鍵照綁（只少了被按住的那一個）；點宿主、點外面也都關得掉。
  卡住時唯一的差別是「鍵盤挑完不自動關」。宿主鍵每次 `bind` 都重新綁，不會失效。
- 追蹤裡看：`grip … down` 之後沒有對應的 `grip … up`、`held=` 一直有值。

**假設 2：受限版 `GetActionInfo` 對沒有子類型的巨集給的是巨集編號。** 插件側用它分辨兩支巨集。
- 若不是（例：給它施放的法術編號）：`match` 已改成**兩邊都是巨集就當同一支**，巨集／自動彈出列不會被當成換掉而一掛就卸。
  代價：戰鬥中兩支巨集 flyout 互換位置會認錯，脫戰的整套佈置照實際格子校正。
- 追蹤裡看：`host … snippet=macro:<數字> plugin=macro:<數字>` 兩個數字不同。

**假設 3：「游標拿著東西點一下放下」時先 `OnReceiveDrag`、後放開的 `OnClick`。** 放下時記 `st-setdown`，只吃同一顆的「放開」那一下。
- 記號殘留不會吃到正常點擊：真的新點擊一定先有按下，任何框的按下都先清掉記號。
- 若順序相反：放開先到 → 那一下照常處理（脫戰有 `carrying` 會交還給遊戲；戰鬥中可能把選單打開一次），之後的放下照常；狀態不會卡住，
  下一次點擊照常開關。
- 戰鬥中拿在手上（`st-carry`）時點一下放到有 flyout 的宿主：按下被吃掉並記 `st-ate`（不施放那顆宿主的技能）；那次放開沒變動只標
  `st-sus`、記號留著；已可疑再一次沒變動才清。丟到地上的情況最多多吃一次按下；點一下放失敗的情況記號還在、之後放到別處照樣跟。
- 追蹤裡看：`hdrop` 與 `host … up` 的先後、`host-post … moved=`。

### 5.6 自動收起的心跳（戰鬥中也能關）

受限環境沒有計時器、沒有 `GetTime`。借暴雪的單位監看（`Blizzard_RestrictedAddOnEnvironment/SecureStateDriver.lua`，12.1.7／12.2.0 相同）：
- 管理器只有一個（`SecureStateDriverManager`，一張 OnUpdate 管所有監看框與狀態驅動器），每 `STATE_DRIVER_UPDATE_THROTTLE`＝0.2 秒檢查一次；
  `MODIFIER_STATE_CHANGED`、換目標／專注目標、換頁、變形、潛行、進出戰鬥、`UNIT_PET`、隊伍變動、進入世界會把計時歸零＝提早一拍。
- `RegisterUnitWatch(框, true)`（狀態模式）：每拍算 `UnitExists(unit) or UnitIsVisible(unit)`，跟框的 `state-unitexists` **不同才寫**；登記當下同步檢查一次。
- 受限環境的白名單有 `RegisterUnitWatch`／`UnregisterUnitWatch`／`UnitWatchRegistered`（收 frame handle，轉成框再交給全域那支），戰鬥中由片段叫可以。
- 心跳框的 `_onstate-unitexists` 收到 true 就把自己寫回 false（再進來一次、newstate＝false 直接回），下一拍又不同 ⇒ 每拍呼叫一次 root 的 `beat`。
- 只在選單開著時登記（`show`→`arm`；`shut` 到沒有開著的就取消）；`acticks` 沒值（功能關掉）連登記都不做。
  `acticks`＝`DB.AutoCloseSecs(設定檔)`×5，開關與秒數合起來算；設定頁改開關或秒數只重發佈這一個屬性（決策 I-2）。
- 「滑鼠在上面」：`IsUnderMouse()`（只看框自己的矩形）問選單、尾端「+」、grip、心跳框（錨在按鈕上，片段不讀宿主 handle）。
  不用 `recursive`：暴雪那支遇到第一個不中的子框就只往它底下找，不可靠。
- 暫停：`st-held`（按住宿主鍵）、`st-carry`（戰鬥中拿在手上）、`carrying`（脫戰游標有東西）、`binding`（快速鍵位綁定）、`acpause`
  （插件：選單內拖曳、改方向〔拖著或滑在小把手上〕、設定視窗、圖示視窗；`Layout.SyncHold` 在狀態變的點延一幀寫，進戰當下清）。
- ⚠ `beat` 跑在管理器的迴圈裡（別的插件的監看框也在同一圈）：只讀屬性、盡早回、不能出錯；回呼插件只經 `CallMethod`（securecall 隔開）。

## 6. 行為

### 6.1 開合與施法
- 左鍵放開點宿主＝切換；宿主自己的技能是第一格（之後點按鈕是開選單、不再直接施放）。按宿主鍵＝開；按住期間可連挑；ESC 關。
- 鍵盤挑選按下即施放、放開才關；滑鼠放開施放並關（才能從按下轉成拖曳）。
- 蓄力法術（喚能師）用滑鼠點：按下就施放、放開交給按鈕；這幾顆要按住「拿起動作」修飾鍵才拖得動。
- 游標拿著東西（脫戰）：滑鼠點圖示＝取代；鍵盤照常施放。
- 自動補的修飾鍵版本（宿主鍵 `ALT-Q` 時的 `ALT-1`…）不做自我／專注施法判斷。
- 寵物對戰期間宿主的鍵一個都不綁、選單不開。
- 一顆都看不到（自動彈出列吃完；一般的全是物品、全用完又開著「隱藏用完的物品」）：點宿主或按鍵都不開空框，紅字「背包裡沒有」。
- 快速鍵位綁定模式中滑鼠點圖示不施放（跟暴雪自己的按鈕一樣）。
- ESC 等關閉鍵放開時關；grip 滑鼠左鍵按下時切換、右鍵放開＝開圖示視窗（同宿主右鍵）。
- 連按兩次（`twice`）：開著、沒在按住時，宿主的鍵改綁到上次那顆。
- 宿主鍵同時是某格的挑選鍵（主列的 3 號按鈕、選單 ≥3 顆）：開著再按 3＝施放第 3 顆，不是關閉；關閉用 Esc 或再點一下。
- 「點選單外面就關閉」（預設開、僅脫戰）：`GLOBAL_MOUSE_DOWN` 落點沿父框往上找不到我們這個 flyout 的框就關；禁用框當成外面；
  戰鬥中打開、脫戰時還開著的，脫戰後補聽。
- 右鍵宿主：脫戰開圖示視窗；戰鬥中不開、紅字說明。
- 自動收起（預設開、5 秒，可關、關掉時秒數留著；戰鬥中也有效，§5.6）：滑鼠不在選單、尾端「+」、箭頭、按鈕上連續 N 秒就關，跟 Esc 同一條 `shut`。
  滑回來從頭算；按住按鈕的鍵、游標上有東西、拖曳／改方向、快速鍵位綁定、設定視窗或圖示視窗開著時暫停（暫停結束從頭算）。
  秒數是心跳拍數（一秒五拍），換目標、按修飾鍵等會多一拍，實際可能略短。
- 滑鼠指向施法：增益對可協助、傷害對可攻擊、兩種都是的看游標下能打或能幫；兩種都不是不改目標。

### 6.2 挑選鍵
- 預設 `1 2 3 4 5 6 7 8 9 0 - =`；順序：圖示專屬的鍵 → 設定檔的挑選鍵 → 預設鍵（被佔就取下一個沒人用的）。
- 只在選單開著時以優先覆蓋綁定存在；宿主的鍵帶修飾鍵時一併綁修飾鍵版本。自動彈出列的鍵照順序固定、不能各自設定。
- 設定：「按鍵」頁（列出所有彈出列，沒掛著的標灰字「在快捷列的另一頁」「不在快捷列上」，鍵照樣能先設）＋快速鍵位綁定模式。

### 6.3 「+」放置格（Drop＋Gap）
- **脫戰、選單關著**：游標上有可收的東西、在名單上的按鈕（格子裡有可當宿主的動作）停 0.15 秒，旁邊出現「+」格（淡入 0.1 秒），
  貼在 flyout 會開出去那側；蓋住另一顆看得到的按鈕就換到對側。放上去：沒有 flyout＝新建〔原動作, 新的〕；有＝加在最後。
  放在按鈕本身仍是遊戲原生的替換。自動彈出列的宿主巨集不出「+」（多半是要放到列上）。
- **有選單開著**：游標在選單上＝讓位預覽。**畫面上亮的是什麼，放開就是什麼**（決策 I-3）：
  - 移到某顆的正中（中間 80%）＝立刻亮起取代；尾端「+」立刻亮；第一次進選單的落點也立刻生效。
  - 空位移動（兩顆之間：縫＋兩端各 10%）停 0.08 秒才移，掃過時不沿路抖；停留期間畫面維持舊狀態，放開也照舊狀態。
  - 空位開著時移到某顆正中：空位留著（空的、不畫預覽圖）、那顆亮起取代——不收空位，圖示就不會移位、亮的永遠是游標底下那顆。
  - 放開時照畫面顯示的狀態做（`Drop.CommitMenu` 讀預覽的 where／i），沒有預覽才用片段算的落點。
  離開選單（含寬限）就照常給別顆按鈕出「+」（開著的那一顆除外：要加進去用尾端「+」）。尾端「+」＝加在最後；自動彈出列的宿主巨集放進來紅字拒收。
- **戰鬥中、選單關著**：不能新建。grip 箭頭換成「+」、外圈亮；放上去＝加在最後。
- 「+」的樣子跟目前外觀同一套框；滑入時換成游標那顆的圖；`full`／`dupe`／`auto`／`same` 變紅。

### 6.4 選單內拖曳（Move）／改方向（Turn）
- 脫戰拖圖示：浮起跟著游標，其餘讓位；放開滑 0.12 秒到落點才寫存檔。拖出選單＝當下拿到游標上、從選單拿掉；只剩一顆就解散（這個角色不再用、內容留著，§6.8）。
- 鎖定快捷列時要按住「拿起動作」修飾鍵；沒按時紅字說一次（同一次開著只說一次）。
- 改方向的小把手：脫戰、選單開著、滑鼠在附近（離開多留 0.4 秒）時出現在選單遠端外面（淡入 0.1 秒）；拖曳取最近且不出界的形狀
  （距離平方 < 目前 × 0.6、停 0.08 秒才換），放開才寫存檔；切外觀時跟著重塗；進戰同步還原。

### 6.5 提示（Tooltip）
- 圖示：原生提示＋灰字提示行（`db.hints`）。倒數第二顆另寫「拿掉這一顆，這個彈出列就會解散」；自動的只寫「內容會自動填入」。
  法術提示跟目前的覆蓋、帶副標；套裝用編號叫（存的是名稱，先換）、查不到寫「找不到這個裝備設定」；暴雪存取器沒資料或出錯時退到名稱（決策 H-1、H-6）。
- 宿主：照 `tipMode` 改寫；疊著上次用的＝那一顆的提示；底部灰字（右鍵說明脫戰才寫）。改寫出錯照一般錯誤回報。

### 6.6 跟著技能走（Follow）
- 主快捷列的 flyout（`slot`）：那格還是 main → 目前頁就掛，別頁睡著；換了東西＝被搬走，照一般規則找。
- 一般：目前的宿主看得到而且還放著 main → 留著；否則照 `Follow.Pick` 挑（同技能兩顆只掛一顆）。
- 宿主格子變了、游標上正是 main → 拿在手上；離開游標 0.2 秒後判定放到哪，都沒有＝丟棄（這個角色不再用、記進最近拿掉的）。都找不到＝失聯（之後出現就掛回）。
- 只看這個角色在用的（`use`）：別的角色的彈出列不會因為這個角色的列上有同樣的技能就長出來（決策 J-1）。這個角色在用、但還沒有掛的那顆記憶的
  （剛放回、失聯）照 `Follow.Pick` 找第一顆看得到的——那是這個角色自己的彈出列。
- `moved`（才改這個角色的 `use.slot`）：真的換了一顆（照記憶找到同一顆不算），或還沒有格號而找到的是主快捷列。
- 從頁面拿起來的（`Follow.Place`，carry 帶 `place`）：放到一顆**新的**按鈕＝接上（`landed`，佈置完廣播 `Placed`）；沒放成＝這次才開始用的當作沒發生
  （`unplaced`：不再用，為這次複製的那份一起刪），本來就在用的照舊失聯。
- 戰鬥中由片段做（`settle`、`page`）；戰鬥中宿主格的 `ACTIONBAR_SLOT_CHANGED` 只記格號，脫戰比便宜的身分（巨集看名稱）真的換了才整套結算。

### 6.7 外觀（Skin）
- `black`（預設）：選單底 0.06 灰 α0.85、1px 純黑邊；圖示直角裁邊、1px 純黑邊；滑過白色 ADD 薄膜 α0.18、按下黑 α0.35。
- `class`：套組 HUD 皮（底 0.102 α0.80、1px 職業色邊）。
- `blizzard`：圓角遮罩＋原生框美術；atlas 缺任何一張就退回 `black`。選單底只鋪半透明黑（α0.55）。grip 箭頭用暴雪彈出箭頭的三張 atlas（照方向轉、開著反指），缺圖退回白線 V。
- 數值都在 `Skin.PALETTE`，各模組讀同一份。遮罩建一次留著、用旗標掛卸。
- grip 箭頭：兩條 `CreateLine` 的 V（`P.Scale(2)`），閒置 α0.75、滑過／開著 1、按下 0.6 並下移 1；grip 縮進宿主時箭頭照畫在邊上。
- 宿主外圈 1px（`P.Pixel`）：顏色 `Skin.RingColor()`＝黑框白、職業色邊職業色、原生金；只換明暗（開著 1、戰鬥中可放 0.85、滑過 0.6）。
- 宿主疊圖的滑過／按下薄膜跟疊圖同一個圓角遮罩。
- grip 一半伸出宿主外；那一邊緊貼別顆看得到的按鈕（間距小於伸出去的長度）時，grip 變窄、整條縮進宿主裡（`gt-<名>`），不吃隔壁按鈕的點擊。
- 1px 邊一律照 `.claude/notes/wow-1px-border-rules.md`；切外觀不需要重載、不需要脫戰。
- 鍵位字與數量字：快捷列同一組字型物件（`NumberFontNormalSmallGray`／`NumberFontNormal`）抄成自己的兩個字型物件、字級 × 30／45
  （`Display.TEXT_SCALE`）——選單整個被 `SetScale`，100%（縮放 1.5）時實際像素＝快捷列，調大調小時跟圖示等比縮放；離角落的位移也乘同一個比例。
  快捷列字型物件被別的插件換掉：打開選單、佈置完、設定頁示意時比對來源，有變才重抄（決策 I-5）。冷卻倒數數字是 Cooldown 內建的，沒動。
- 選單大小：存檔值是相對遊戲內建彈出列的倍率（1＝內建大小、1.5＝跟快捷列按鈕一樣大，預設 1.5）；設定頁顯示成相對快捷列按鈕的百分比（100%＝存檔 1.5），範圍 50%–150%。按鈕在「跟快捷列一樣大」與「跟遊戲內建彈出列一樣大」之間切換。

### 6.8 從列上拿掉、放回列上（Trash）
- 會讓這個角色不再用的兩條路：`discard`（按鈕上的技能被丟掉）、`dissolved`（拖到只剩一顆：脫戰 Move、戰鬥中解散後脫戰讀回）。
  **彈出列留在清單裡**，內容維持拿掉前的樣子（解散的也是；別的角色跟它同步的照樣在用，決策 J-8）；這個角色的 `recent` 記一筆（最多 10 筆，新的在前）。聊天印一行含怎麼放回去。
- 不記的：自動彈出列（它的巨集一放回列上，`Auto.Adopt` 就接回這個角色原本那一份）；從頁面拿起來沒放成的。
- 放回（`Trash.Place`）：`/mfly undo`（最新一筆）、「你的彈出列」頁的「放到快捷列」或把那一列拖到快捷列。游標上已經有東西＝先拒絕、什麼都不動。
  開始用（使用記錄帶 `pend`，最近拿掉的那筆先留著）→ 整套佈置；技能已經在看得到的按鈕上就直接接上，否則把 main 拿到游標上、交給 Follow 當成拿在手上判定。
  放成才 `Settle`（清 pend 與那筆 recent）；沒放成、拿不起來＝`Unplace`（recent 原樣，決策 K-1）。拿掉時在主列、那一格現在還是它：沿用格號（F3-5）。
- 自動接回：只限 `discard`、還在 `recent` 裡（最多 10 筆；不限時，決策 M-7）、技能又出現在**看得到的**按鈕上、這個角色沒有同身分的彈出列在用、`autoBack` 開著（設定檔；開關在「你的彈出列」頁）——
  接回一次並聊天說明；接回後又被丟掉的那筆記成 `again`，不再自動接回（「接回過」與「同身分」都比 `Follow.KeyOf(main)`）。
- `Trash.ReturnKeys()` 有快取（拿掉／接回、開關、切設定檔、`LibraryChanged` 時清），Follow 判斷「這格值不值得整理」時用。

### 6.9 成功回饋（Feedback）
- 新建／還原／加到關著的選單：宿主四周一圈（`RingColor`，2px）＋圖示上白色薄膜，0.45 秒淡掉；加到開著的選單：剛放進去的那一顆白色薄膜 0.35 秒。
- AnimationGroup 淡出，播完或被停（框變不可見時遊戲會停掉動畫）都藏起來、不掛 OnUpdate；戰鬥中片段的 `OnChanged(f, "add"|"replace"|"swap", i)` 也會閃。
- 第一次建立（`db.taught`）聊天教下一步：點按鈕或按它的鍵打開，再按 1、2、3。

### 6.10 追蹤模式（Trace）
- `/mfly trace` 切換（也收 `on`／`off`）、`/mfly trace show` 打開「關於」頁（診斷全文後面接追蹤記錄，可全選複製）。開關存 `db.trace`，跨重載保留。
- 開著：root 的 `trace` 屬性讓各殼與 `bind`／`page`／`settle` 回報（哪個框、按鍵名、down／up、片段算的動作格身分、entry 的身分與種類、綁了幾個鍵）；
  插件側補上跨呼叫狀態、插件側的動作格身分與 `lead`、選單那一格插件以為是什麼；另聽全域滑鼠、游標、動作格、進出戰鬥、開合掛卸。
  環狀緩衝 400 行、只在記憶體；表頭有版本、按鍵 CVar、每個宿主的鍵、開著時的挑選鍵計畫。不含角色名與伺服器。
- 關著：片段只多讀一個屬性；插件側一個接收者（`Root.Off`）、一個事件都不留。

### 6.11 佈置與穩健性
- 整套佈置（Settle）四段：讀回 → 發佈（全域、按鈕、各 flyout）→ 掛卸 → 收尾（換頁、綁定、角色記錄、`Laid`）。發佈與掛卸逐筆 xpcall：
  一筆出錯只讓那一個掛不上（`why = "error"`、記診斷），最後的綁定一定跑。`Root.Guard` 脫戰也 xpcall。
- 改存檔一律經 `Layout.Edit`：脫戰檢查、照數量決定 One 或 All、記新建的宿主框名、成功回饋。
- 看得到的按鈕上有 `#mfly:代號` 巨集、這個角色卻沒在用這一種（別的角色建的帳號巨集被拖上列、巨集清單晚到）：`Auto.Adopt` 接回這個角色自己的那一份
  （沒有就建一份），不留按了沒反應的按鈕。只在藏起來的列上不算（F3-7a／Z2 解掉，決策 J-5）。
- 切設定檔：只換設定，彈出列不變；Layout 的 `ProfileChanged` 整套重排一次（大小、挑選鍵、隱藏用完的、外觀都可能變；輸入沒變的那幾個不重掛，決策 J-9）。
- 戰鬥中 /reload：整個啟動序延到脫戰，那場戰鬥中 flyout 不存在（按鈕是原本的技能）。

### 6.12 設定視窗
- 共用層 `W.CreateOptionsWindow`；分頁：說明（第一次）／一般／你的彈出列／按鍵／自動／設定檔／關於；之後停在上次看的那頁。框第一次開才建。
- 戰鬥中：視窗照開；標題列右側紅字條（放不下時換成兩行）；會動 secure 狀態的控件反灰。
- 說明：四步（拖到「+」→ 點一下打開 → 按 1、2、3 → 拖曳整理），示意走實際的繪製函式；補充：按鈕上要先有東西、之後點按鈕是開選單、
  小把手改方向、丟掉按鈕上的技能＝從列上拿掉但能放回；下面「戰鬥中可以／只能在非戰鬥中」對照；再一段「你的彈出列」頁的流程（拉別的角色的、獨立／同步、之後在哪切換）。
- 一般（三節）：
  - 大小與外觀：大小（只重排位置）＋在「跟快捷列一樣大」與「跟遊戲內建彈出列一樣大」之間切換的按鈕、外觀與預覽、背景與透明度。
  - 行為：連按兩次（確認框）、顯示上次用的、隱藏用完的、等級排序（只永恆版，照 key 插在「隱藏用完的」說明之後）、射程染色、提示行。
  - 關閉選單（決策 I-1）：自動收起（勾選框＋秒數滑桿 1–10；勾選框顯示實際有沒有效，滑桿在關掉或戰鬥中反灰；決策 I-2）、點外面關閉。
- 你的彈出列（§6.15）：左欄角色、右欄那個角色的彈出列；底下「技能放回快捷列時自動恢復」（`autoBack`）。
- 按鍵：12 個挑選鍵；每個彈出列各顆專屬的鍵。自動頁、設定檔頁（只裝設定：複製、從別的複製、清空、刪除都不動彈出列）、關於頁（聲明、指令、可複製的診斷＋追蹤）。
- 圖示視窗：宿主右鍵開；確定才寫回；開著期間重排過照 flyout 表找回編號，真的不在了紅字說明。底部一列是同步狀態與切換（`SyncBox`，跟頁面同一套；
  切換當下生效，切完照新的那一份重開視窗）。
  圖示表與名稱索引留到過期（法術書、巨集、設定檔變了；名稱索引另看背包），下次開窗才重建；第一次分幀建（決策 H-5）。

### 6.13 自動 flyout
- 種類：食物、飲料、藥水、藥劑、精煉藥劑、卷軸、繃帶；法師傳送門／傳送；自訂組合最多 7 個。
- 宿主是一支巨集（內文 `#mfly:<代號>`）；一般巨集滿了建角色專用，兩邊都滿紅字說明；巨集視窗開著時不建／改／刪巨集。
- 重整：背包、升級、法術變動（只有法師種類時）、物品資料到貨（欠帳時，`GET_ITEM_INFO_RECEIVED`／`ITEM_DATA_LOAD_RESULT`）、切設定檔、脫戰；
  沒有自動 flyout 時一個都不註冊。登入：PLAYER_LOGIN 一次＋進入世界（`PLAYER_ENTERING_WORLD`，聽一次就取消）一次。
- 登入時序（G-2）：行囊回 0 格＝背包還沒載入 → 用到背包的不重算（留著上次的內容、不畫成「沒有」）；物品資料沒快取好（`C_Item.IsItemDataCachedByID`）
  或連分類都問不到 → 欠帳、請伺服器送、不進快取；「喝水」法術資料沒到時分出的食物／飲料不進快取。
- 法師兩組：候選編號（傳送 1／8、傳送門 11／12，wago.tools 查證）執行期用 `GetFlyoutInfo` 驗（有格子才算），一個都不過記診斷。
- 認領（G-1）：別的角色建的 `#mfly` 巨集（帳號共用）放上列——登入時已經在列上、巨集清單晚到（`UPDATE_MACROS`）、或之後才從巨集視窗拖上去
  （動作格事件；一個彈出列都沒有時 Follow 也為「有待認領的」而看）——都經 `Auto.Adopt` 接上這個角色自己的一份。
- 巨集同步只動這個角色自己的那幾份，而且目前指著的那支巨集還在就不換：一般巨集滿了改用角色專用巨集的角色，不會因為別的角色後來建了帳號巨集而被改指過去（決策 J-5）。
  內容變了只重排變了的那幾個；數量變了才整套。戰鬥中內容變了＝脫戰重算。
- 指令 `/mfly food|drink|potions|elixirs|flasks|scrolls|bandages|portals|teleports`，也收單數、各語系種類名、自訂組合名稱。

### 6.14 診斷與指令
- `/mfly`（設定）、`/mfly help`、`/mfly debug`（摘要＋全文，同一份在關於頁）、`/mfly profile [名稱]`、`/mfly undo`（把最近拿掉的放回列上）、`/mfly trace [on|off|show]`、`/mfly <種類>`。
- 診斷全文：版本、遊戲版本與語系、解析度與縮放、設定檔種類、跟預設不同的設定、清單總數／同步中幾個／這個角色沒在用幾個／最近拿掉幾個、
  每個 flyout 一行（`id=`、同步人數 `sync=`、這個角色的 `slot=`）、包裝成敗、待辦、拿在手上的、
  挑選鍵計畫、被擋的動作、錯誤、記錄（`db.diag` 60 行：被擋動作、結算的待辦、巨集建不出來、移除、佈置出錯、提示／拿起失敗）。不含角色名與伺服器。

### 6.15 你的彈出列、同步與獨立（決策 J-10～J-15）
- **頁面**（`Options/Tab_Flyouts.lua`，資料與操作在 `Modules/Library.lua`）：左欄第一列固定「這個角色」，其下是存檔裡有彈出列的其他角色（用的或建立的；名字帶職業色、附數量）。
  右欄＝選中角色的彈出列：圖示、名稱（沒取名用主技能名）、顆數、狀態（「獨立」或鏈結記號＋「與 X、Y 同步」，人多截斷、完整名單在提示）。
  「這個角色」另外標「在快捷列上／不在快捷列上（在用但失聯）／沒在用」：在用的照使用順序在前，沒在用的在後、最近拿掉的排在那群最上面、其餘照編號新的在前。
  別的角色的：那個角色在用的＋它建立而它沒在用的。
- 每列：拖曳或「放到快捷列」（同一條 `Library.Place`）、同步切換、複製一份、刪除。用不了主動作（別的職業的技能、沒有的巨集／坐騎／寵物／裝備設定、
  只限法師的自動種類、被刪的自訂組合）整列反灰、提示說原因；戰鬥中所有操作反灰（打開不報錯）。資料變動（`LibraryChanged`、`OptionsLaid`）時開著就重畫。
  列池第一次建頁時預建 24 列；戰鬥中不多建（超過的脫戰重畫補上）。
- **拉出來**：「我的」（在用但失聯、我建立的、在我的最近拿掉的）＝`Trash.Place` 接回同一個 id、不問（K-8）。自動彈出列＝`Auto.Pickup`（在用的 → 自己的 → 才建，K-3）。
  這個角色已經有同一種在用（同 main、或同一個自動代號）的不給放（K-3、K-7）；正在游標上的那一份，同步／改成獨立／複製／刪除都不給（K-2）。
  別的角色的＝先照「獨立」複製一份接上（`place.temp`、`place.ask＝來源 id`），
  放成了在那顆按鈕旁邊（上、下、右、左找不蓋到別顆按鈕的一側，`Library.PromptSpot`）出現小框（`Options/SyncPrompt.lua`）「獨立」（預設、primary）「同步」：不選 8 秒收掉＝獨立、進戰鬥立刻收掉＝獨立、
  按「同步」＝改成引用來源那一份、剛複製的那份沒人用就刪掉。不選、進戰鬥、重載都不會留下半套狀態。自動彈出列一律獨立、不問。
  小框是普通框（不 secure、不用 StaticPopup、不搶鍵盤），照按鈕在 UIParent 的座標放（不錨在暴雪按鈕上）、strata HIGH；HUD 皮。
- **事後切換**（頁面每列、右鍵視窗底部同一套）：同步中＝「改成獨立」（自己得一份複本、`src` 記原本那份，其他人不受影響）；
  獨立而且有來源（來源還在、不是自動的）＝「同步」（狀態寫「獨立（複製自 X）」，X＝正在用來源的角色，沒人用時是來源的擁有者）；獨立沒有來源＝只顯示獨立
  （別的角色要同步它，是從他們那邊拉出來時選）。
- **改成同步以對方為準**：內容一樣直接改；不一樣先 `ns.Confirm` 確認（這個角色改用對方的內容、原本那份留在清單裡）。使用記錄的 host／slot 留著，
  `last` 在新內容裡沒有就清掉；原本那份留在清單（沒人用）。
- **列圖示**：這個角色在用的＝快捷列上宿主疊的那張（`HostOverlay.Want`＋`Texture`：顯示上次用的、自訂圖；決策 M-6），其餘＝自動種類的圖／自訂圖／主技能。
- **刪除**：只在頁面、確認框；有別的角色在用時列出名單、說明他們那邊也會消失。所有角色的使用記錄當下就清（別的角色登入時清洗也會清懸空的）；
  這個角色自己的自動彈出列、刪掉後沒有同一種在用：這個專精所有動作格（含藏起來的列、別頁）上的 `#mfly:代號` 巨集一併拿下（確認框多一句；游標上有東西時拒絕），
  不然 `Auto.Adopt` 下一次佈置又認回一份（決策 M-5）。巨集本身不刪；別的專精的列讀不到、不管。
  從它複製來的那幾份不再有來源。**複製一份**＝清單裡多一份獨立的（`src` 記來源），不放到列上。

## 7. 效能預算

| 狀態 | 允許的成本 |
|---|---|
| 閒置 | **零 OnUpdate、零 ticker、零單位監看登記**。事件：`ACTIONBAR_SLOT_CHANGED`（有 flyout 或有可自動接回的才處理；宿主格比便宜的身分）、`UPDATE_BINDINGS`（零 flyout 或戰鬥中不看）、`CURSOR_CHANGED`、`PLAYER_REGEN_*`、`UPDATE_MACROS`、背包類（只在有自動 flyout 或「隱藏用完的」而且有物品時）、`CVAR_UPDATE`（只認兩個）、格線（0.2 秒重算層級一次）、UI 縮放 |
| 選單開著 | 冷卻類事件與換圖事件（`SPELL_UPDATE_ICON`、修飾鍵、形態；下一幀合併畫一次）；有物品資料還沒到時多聽兩個到貨事件（到齊就取消）；射程 0.2 秒一次；自動收起的心跳（受限片段，0.2 秒一拍：讀 ≤8 個屬性＋4 次矩形檢查；功能關掉時不登記） |
| 游標上有東西 | 「+」格偵測 0.05 秒 Metro＋`GetMouseFoci` 查表；選單預覽時每幀（Gap） |
| 拖曳／改方向中 | 每幀（OnUpdate 只在這段期間掛上） |
| 選單開著（脫戰） | 小把手的附近偵測 0.1 秒 |
| 快速鍵位綁定模式 | 「滑過宿主就開」0.1 秒；`GLOBAL_MOUSE_DOWN` |
| 有宿主在疊圖 | 四個冷卻／背包事件＋`SPELL_UPDATE_ICON`；`GLOBAL_MOUSE_DOWN/UP` |
| 彈出列裡有套裝 | `EQUIPMENT_SETS_CHANGED` |
| 圖示視窗建過之後 | 過期偵測：`SPELLS_CHANGED`／`UPDATE_MACROS`／`BAG_UPDATE_DELAYED`，收到一次就取消；圖示表常駐約 0.5 MB |
| 登入 | 就緒重試最多 3 秒（只發佈按鈕幾何，有變才整套重排）；自動彈出列進入世界時多算一次 |
| 脫戰 | 戰鬥中真的有事（內容變了、拿起放下、宿主格身分真的換了、待辦）才整套結算 |
| 追蹤模式 | 關著：片段每個殼多讀一個屬性；開著：每次點擊／按鍵記幾行字串 |
| 成功回饋 | AnimationGroup 播完就停，不掛 OnUpdate |

- 彈出列清單：執行期只用 `Store.Active()`（快取的陣列，改動時就地重建）與 `st.uses[fly]`（施放時記「上次用的」查這張表，不掃陣列）；
  帳號層清單與別的角色的記錄只在頁面、診斷、巨集同步時走訪。「你的彈出列」頁只在開著時重畫；放下後的小框沒在問時零成本（一個 8 秒的一次性計時）。
- 零 flyout：動作按鈕不包、換頁驅動器不掛；建過又全部刪掉的，到下次重載前仍包著（殼只讀屬性就交還）。
- 每次佈置的固定成本：每顆按鈕兩個綁定指令各查一次（原始值同時給 `KeysChanged` 比）；列方向只量到第一顆看得到的鄰居；
  緊貼的邊只在按鈕位置／大小／顯示變了時重算（O(n²)）；輸入沒變不重掛；外觀只在切設定檔時整套重塗；
  大小滑桿只發佈大小、重排掛著的（`Layout.Resize`）；自動內容變了只 `One` 那幾個。
- 不在熱路徑配置 table、不做字串格式化；除錯記錄包在 `if ns.DEBUG then`；FlyKey 有快取；`Root.Sub` 是同一條 Execute 字串。
- 宿主是否還在＝事件驅動，不對暴雪的列或按鈕掛 `HookScript`：列被別的方式藏起來、或按鈕在編輯模式以外改大小，要等下一個事件才重排。

## 8. 測試（`Tests/`，`lua` 跑，不進 TOC；`run_tests.sh` 照 glob 全跑）

- `env.lua`：最小 WoW stub。`restricted.lua`：受限環境 harness（白名單環境、假 frame handle、WrapScript 前置→原 handler→後置、5.1 語法掃描、
  `SetAttribute` 拒收 table／function、戰鬥旗標、CallMethod 接收者同步 Execute＝錯誤）。`game.lua`：整合底座，照 TOC 載入真的模組跑在 harness 上
  （計時器照延遲、背包與玩具、游標、`g.fired`、寵物對戰、`time()` 跟著 `g.now`；覆蓋法術 `g.override`、套裝 `g.sets`、坐騎日誌 `g.mounts`、
  物品資料晚到 `g.uncached`、背包載入 `g.bagSlots`、照暴雪回傳值的提示框存取器）。
- 純邏輯：`Model_test`、`Keys_test`、`Shape_test`、`Profiles_test`、`Store_test`（兩個角色綁同一份存檔：各自一份、同步、改成獨立、改回同步、刪除、清洗）、
  `Auto_test`（前半）、`Edit_test`、`Actions_test`。
- 跨角色整合：`Library_test`（同一份存檔兩個角色輪流登入：只出現在放過的角色、拉出來＋小框的逾時／同步／進戰鬥、一邊改另一邊看、確認框兩個分支、
  刪除、主列格號、切設定檔、舊存檔、自動彈出列的角色專用巨集、頁面的列資料與反灰）。底座：`g.F`（目前角色在用的陣列視圖）、`g.Use(fly)`、`g.Recent()`、`g.SetChar`。
- 片段：`Snippets_test`（每支編得過＋情境）、`Restricted_test`（harness 本身）。
- 整合：`Layout_test`、`Follow_test`、`EditFlow_test`、`Auto_test`（後半）、`Init_test`。
- 設定介面：`Options_test`、`OptionsSmoke_test`；語系：`Locale_test`（九語載入、格式符、原始碼用到的 key、官方用語抽查）。
- 回歸：`Review7_test`（彈出列搬出設定檔的審查，DECISIONS K 節）、`Review1_test`、`Review2_test`、`Review3_test`、`Review4_test`（每段對應一筆，修之前紅；含引擎假設不成立時的退路、拿掉與放回、成功回饋、追蹤模式；
  Review4＝1.3.0 對照的三個問題與法師編號；Review5＝1.4／1.5 對照的 bug 批，DECISIONS H 節；Review6＝1.4／1.5 對照的行為批，
  DECISIONS I 節——設定頁的分節與自動收起的勾選框在 `OptionsSmoke_test`）。
  1.8.2 對照的兩項可用性判斷（DECISIONS L 節）在 `Actions_test` 最後一段。
- 自動收起：`AutoClose_test`（harness 的單位監看：`W:UnitWatchTick()` 推進一拍、`W.watch`／`W.watchRegs` 看登記、`W.mouse[框]` 放滑鼠）。

```lua
local R = dofile(here .. "/restricted.lua")
local W = R.New({ state = Snippets.STATE })
local root = W:Frame("MiliUIFlyoutsRoot", { header = true })
local host = W:Frame("ActionButton1", { button = true })
root:SetAttribute("sub-shut", Snippets.SUBS.shut)
root:WrapScript(host, "OnClick", pre, post)
W.api.GetActionInfo = function(slot) … end              -- 受限版的種類過濾 harness 自己做
W:Click(host, "LeftButton", false); W:Press("1", true)
W.cursor = { "spell", idx, "spell", 133 }; W:Drag(host, "OnReceiveDrag")
W:SetState(pager, "page", 3); W:SetCombat(true)
-- 斷言：f.attrs、f.shown、f.points、W:BindingsOf(root)、W.calls、W.actions、W.violations、W.softErrors
```

## 9. 用語表（玩家看得到的字）

| 用語 | 指什麼 | 不用 |
|---|---|---|
| 彈出列 | 整個東西（一顆按鈕＋它的選單與內容） | 彈出選單、flyout |
| 選單 | 打開的那一排圖示 | |
| 按鈕 | 快捷列上放彈出列的那一顆（程式裡叫宿主） | 宿主、快捷鍵（指按鈕時） |
| 挑選鍵 | 選單開著時挑第幾顆的鍵 | 格位鍵、格位 |
| 專屬的鍵 | 某一顆自己設的挑選鍵 | 自己的鍵 |
| 技能 | 玩家看得到的 spell | 法術（只在程式與註解講 spell ID 時用） |
| 改展開方向／小把手 | 選單往哪邊開、尾端那個 ≡ | 轉向、握把 |
| 從列上拿掉／放回 | §6.8（舊稱「最近移除／還原」） | 回收區、垃圾桶、刪除（刪除只指頁面上真的刪） |
| 你的彈出列 | 帳號裡所有彈出列的那一頁（§6.15） | 彈出列庫 |
| 同步／獨立 | 好幾個角色用同一份／各自一份 | 共用、連結 |
| 追蹤 | §6.10 | |
| 自動彈出列 | 內容由插件填的彈出列 | |

zhTW 用暴雪官方詞彙（快捷列、巨集、坐騎、裝備設定、造型設定）；其他語系用各自客戶端的官方詞。

## 10. 手把擴充點（這版不做）

- `Keys` 的分配器吃「鍵集合」參數；`Shape.Layout` 回傳每格座標（環狀排法可另加排版器）；圖示記錄保留 `pad`／`spot` 欄位名；關閉鍵清單是資料。

## 11. 功能清單

✅ 做了　➖ 刻意不做（理由）　🔜 這版不做（手把）

| 範圍 | 項目 | 狀態 | 說明 |
|---|---|---|---|
| 資料 | main、entries、形狀、name、icon、tipMode／tip、first、showLast、auto | ✅ | §4，跟著彈出列（帳號層清單） |
| 資料 | 宿主框名、主列格號、上次用的 | ✅ | 每角色 `chars.use`；宿主仍以 main（＋這個角色的 slot）為準 |
| 資料 | 彈出列與設定檔分開、跨角色獨立／同步 | ✅ | §4、§6.15 |
| 資料 | 隱藏前的完整清單另存 | ➖ | entries 永遠完整，可見子集執行期算 |
| 資料 | 舊欄位遷移 | ➖ | 彈出列搬出設定檔時不轉換，使用者重新擺（決策 J-7） |
| 動作 | 七種圖示、玩具執行期判斷、拒收說明（含寵物技能、自動宿主巨集） | ✅ | |
| 設定檔 | 三個固定＋自訂、32 字、改名轉址、刪除退回、戰鬥中拒絕 | ✅ | |
| 建立 | 游標上有東西時出現「+」 | ✅ | 跟按鈕一樣大、停留、避開鄰居；有選單開著時別顆照樣出 |
| 建立 | 戰鬥中有 flyout 的按鈕上「+」 | ✅ | grip 換成「+」；開著的選單尾端一格 |
| 建立 | 各種落點（新建、之間、正中取代、點一下取代、宿主本身、滿了） | ✅ | |
| 建立 | 有 flyout 的按鈕上的「+」插在第一格 | ➖ | 改成加在最後，戰鬥與脫戰一致；要插中間放在兩顆之間 |
| 建立 | 上限 12、去重、放自己＝清游標、自動拒收、戰鬥中拒收坐騎類 | ✅ | 戰鬥中上限扣掉藏著的 |
| 編輯 | 脫戰重排、互換、拖出移除、落位動畫、只剩一顆解散 | ✅ | |
| 編輯 | 戰鬥中拖出／放回／互換 | ✅ | 鍵跟著圖示走 |
| 編輯 | 右鍵點圖示＝施法 | ✅ | |
| 刪除 | 丟掉宿主、拖到剩一顆 | ✅ | 從列上拿掉、清單裡還在，可放回／自動接回（§6.8） |
| 刪除 | 頁面上刪除、刪自訂組合 | ✅ | 有確認框；重置設定檔不動彈出列 |
| 清單 | 「你的彈出列」頁、拖到列上、放下時問獨立／同步、事後切換、複製 | ✅ | §6.15 |
| 跟隨 | 搬家、丟棄判定、同技能兩顆、藏起來、失聯、換頁睡著、戰鬥中即時 | ✅ | 藏起來等下一個事件（§7） |
| 編輯 | 鎖定快捷列要按修飾鍵拖、提示行跟著寫 | ✅ | 沒按時紅字說一次 |
| 開合 | 點宿主放開切換、grip 按下切換、按鍵開、按住連挑、ESC、同時只開一個 | ✅ | |
| 開合 | 右鍵宿主開圖示視窗 | ✅ | 戰鬥中不開、紅字 |
| 開合 | 點外面不關 | ✅ | 改進：「點外面就關閉」選項（預設開、僅脫戰） |
| 鍵 | 預設挑選鍵、設定檔挑選鍵、專屬的鍵、修飾鍵版本、宿主鍵＝挑選鍵 | ✅ | |
| 鍵 | 挑選鍵寫進遊戲綁定 | ➖ | 存自己的 DB，不佔遊戲綁定 |
| 施法 | 鍵盤按下施放、滑鼠放開施放、自我／專注施法、滑鼠指向施法、蓄力法術 | ✅ | |
| 施法 | 再按一次用上次的＋開啟前確認 | ✅ | 自己的確認框 |
| 宿主 | 顯示上次用的、三種圖示來源＋還原 | ✅ | |
| 排版 | 自動方向、16 種形狀、改方向小把手、圖示視窗方向下拉 | ✅ | 下拉沒有每四個一組的分隔 |
| 排版 | 大小（100%＝跟快捷列按鈕一樣大，50–150%）、一鍵切回內建大小、背景開關與透明度 | ✅ | 預設跟快捷列一樣大 |
| 排版 | 借內建 flyout 的底條美術 | ➖ | 12.2 改版會走樣；三種自己的外觀 |
| 排版 | 箭頭、滑過、按下、外圈、宿主的子框、strata／level、格線後重算 | ✅ | 緊貼別顆時 grip 縮進 |
| 顯示 | 圖示、冷卻、巨集代表的法術、可用性、數量、射程、鍵位文字、缺貨灰掉／隱藏、提示、宿主提示、名稱 | ✅ | |
| 顯示 | 數量 >999 顯示「*」 | ➖ | 數量可能是秘密值，比較會炸 |
| 顯示 | 模仿快捷列的整顆射程染色 | ➖ | 戰鬥中讀暴雪按鈕是 12.2 會拒絕的事；改成自己的選項 |
| 自動 | 七種消耗品、法師兩種、自訂組合 7 個、掃背包、等級過濾、排序、欠帳、發牌、預設名稱 | ✅ | |
| 自動 | 佔一支巨集、識別行、改名也認得、欄滿了告知、別的設定檔自動認回 | ✅ | |
| 自動 | 空了的灰圖示＋提示、點了不開空框 | ✅ | |
| 圖示視窗 | 名稱、搜尋、圖片格、還原、確定才套用、提示、方向、各顆的鍵 | ✅ | 自己的框 |
| 圖示視窗 | 圖示類型下拉、拖進來的區域 | ➖ | 那是暴雪範本的部件 |
| 按鍵 | 快速鍵位綁定模式（滑過開、按鍵設、側鍵滾輪、取消還原） | ✅ | 自動彈出列不收單顆的鍵 |
| 設定 | 各選項分頁、戰鬥中能開能看 | ✅ | 會動 secure 的反灰 |
| 指令 | `/mfly`、種類、profile、debug、undo、trace | ✅ | |
| 診斷 | 狀態文字（可複製、不含角色名）、被擋動作監看、追蹤模式 | ✅ | |
| 診斷 | 開 issue 網址、What's New、歡迎視窗、版本更新提示 | ➖ | 套組走網站與公告；新手引導是聊天一行＋說明頁 |
| 時機 | 事件、計時器、登入時序 | ✅ | 沒有常駐 ticker |
| 範圍 | 第三方動作條 | ➖ | 只支援暴雪八條列 |
| 開合 | 逾時自動收起 | ✅ | 預設開、5 秒，勾選框＋秒數、戰鬥中也有效（§5.6） |
| 對外 | KeyTarget、Watch、收納區、具名框架 | ✅ | `MiliUIFlyoutsAPI` |
| 對外 | 修飾鍵層的提供者介面、Layers | 🔜 | 留了 `KeyTarget` |
| 手把 | 手把功能整份 | 🔜 | 擴充點見 §10 |
