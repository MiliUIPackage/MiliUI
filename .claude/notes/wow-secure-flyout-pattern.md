---
name: wow-secure-flyout-pattern
description: 戰鬥中可開合、可施法、可改內容的自訂 flyout（快捷列彈出選單）怎麼做——SecureHandler 總管＋WrapScript 包暴雪動作按鈕＋片段內 SetBindingClick；讀 FallensFlyouts 1.2.1 原始碼整理的架構、片段寫法、限制與資源成本，給自製時當藍圖
metadata:
  node_type: memory
  type: reference
  originSessionId: 03c08048-8271-4d3d-b296-e7df9ba62341
  modified: 2026-12-07T19:00:00.818Z
---

2026-12-08 讀 FallensFlyouts 1.2.1（justawower）的原始碼整理，**只讀碼、沒有實機驗證**。
使用者打算自己開發一套（2026-12-08 說的）。⚠ 那支插件的 LICENSE 是「保留所有權利，不得複製／修改／散布」
——**只能學做法，不能搬程式碼，也不能放進公開 repo**；這篇只記技術，範例片段是自己寫的示意。

相關：[[wow-121-addon-code-in-secure-stack]]、[[project-miliui-infobar]]（secure 點擊轉發）、
[[wow-uiparent-inset-dock]]（secure snippet 裡動框）、[[wow-combat-drag-release]]、[[wow-actionbar-taint-blame]]。

## 一句話

戰鬥中的每一件事（開合、改綁定、施法、換掛點、加技能）都**不是插件 Lua 在跑**，
是脫戰時交給暴雪 RestrictedExecution 的「受限環境片段」在跑。插件 Lua 只負責脫戰時佈置、以及事後畫外觀。

## 四種框

| 框 | 模板 | 用途 |
|---|---|---|
| 總管 root | `SecureHandlerBaseTemplate`（隱藏） | 所有狀態存它的 attribute；所有片段的 `owner` 就是它 |
| 選單 menu（每個 flyout 一個） | `SecureHandlerBaseTemplate`，parent UIParent | 圖示的容器；`root:SetFrameRef("menu"..f, menu)` |
| 圖示 entry（每格一顆，預建滿 12 顆） | `SecureActionButtonTemplate`，parent menu | `type`＋`spell`／`item`／`macro`／`toy` attribute 施法 |
| 開關鈕 opener（每個 flyout 一顆） | `SecureActionButtonTemplate`，**不設 type** | 純粹當「可被按鍵點擊的靶」，點了只跑包裝片段；也兼當箭頭小握把（parent 到宿主按鈕） |
| 換頁 pager | `SecureHandlerStateTemplate` | `RegisterStateDriver` 追動作列換頁 |

全部**脫戰預建**（frame 刪不掉、戰鬥中不能 CreateFrame 受保護框 → 池化到上限）。

## 流程

**1. 掛到暴雪動作按鈕上（宿主）**
脫戰：`root:WrapScript(暴雪按鈕, "OnClick", 前置片段, 後置片段)`。
- 前置片段查 `owner:GetAttribute("host-"..self:GetName())` 知道這顆有沒有掛 flyout。
- 有掛：`return false` ＝吃掉這次點擊（暴雪原本的施法不跑），改成 Show 選單。沒掛：直接 `return`（照常施法）。
- 只在放開（`not down`）時開；右鍵留給插件 Lua 的 PostClick 開設定。
- WrapScript 是 secure handler 裝的包裝，**暴雪按鈕不會髒**；其餘只對它 `HookScript`（PostClick／OnEnter／OnSizeChanged），**不寫任何欄位**。
- `pcall(root.WrapScript, …)` 包起來並記成功與否——別家動作列的按鈕不一定包得上。

**2. 開合**
片段裡 `owner:GetFrameRef("menu"..f):Show()`／`:Hide()`，並把目前開著的編號記在 `owner` 的 `open` attribute。
受限環境拿到的是 frame handle，對受保護框 Show／Hide／SetPoint／SetParent／SetFrameLevel 在戰鬥中合法。

**3. 按鍵**
片段裡 `owner:ClearBindings()` 後重綁（插件 Lua 的 `SetOverrideBindingClick` 戰鬥中被鎖，片段版不會）：
- 平時：宿主按鈕的每個鍵 → `owner:SetBindingClick(true, key, opener名, "LeftButton")`。
  ⇒ 按宿主的快捷鍵其實是點 opener，由 OPENER 包裝開選單。（宿主的鍵要脫戰先用 `GetBindingKey` 讀好存成 attribute。）
- 開著時追加：1/2/3… → 各顆 entry（`"Key"` 當虛擬按鍵名）、ESC／PAD2 → opener（`"tap"`＝關）。
- 每次開、關、換掛點都整份重綁（一個 `BIND` 片段字串，用 `..` 串進每個包裝的尾巴）。
- 第二個參數 `true`＝優先綁定，會蓋過玩家原本 1/2/3 的動作列鍵；關掉後 ClearBindings 就還回去。

**4. 施法**
entry 註冊 `RegisterForClicks("AnyDown","AnyUp")`，包裝片段決定哪一下才算：
- 滑鼠：按下時 `self:SetAttribute("useOnKeyDown", false)`、記 `armed = self:GetName()`、`return false`；放開時 armed 對得上才放行（`return` 不回 false ＝讓 SecureActionButton 照 attribute 施法）。
- 鍵盤：按下時 `useOnKeyDown = true` 直接放行。
- 放行後接 SHUT＋BIND 關選單（除非「按住宿主鍵不放」模式，見下）。
- 滑鼠指向施法：片段裡 `UnitExists("mouseover")`＋`PlayerCanAssist/PlayerCanAttack` 決定 `self:SetAttribute("unit", …)`；
  每顆的友善／敵對性（`IsSpellHelpful`…）在設內容時先存成 attribute。

**5. 按住開、放開關（hold）**
片段的區域變數跨次呼叫保留（同一個 handler 的環境）：`held`（哪個 flyout 被按住）、`picked`（按住期間有沒有選過）、`armed`、`own`。
opener 按下 → 開＋`held = mine`；opener 放開 → 若 `picked` 就關。這些狀態**只存在受限環境裡**，插件 Lua 讀不到，要清就 `root:Execute("armed, held, picked = nil, nil, nil")`（脫戰）。

**6. 戰鬥中換掛點／換頁**
- 動作列換頁：pager `_onstate-xxx` → `self:GetFrameRef("root"):RunAttribute("ffpage")`，片段存在 root 的 attribute 裡。
  片段用 `HasVehicleActionBar/HasOverrideActionBar/HasTempShapeshiftActionBar/HasBonusActionBar/GetActionBarPage` 算頁碼，
  `GetActionInfo(slot)` 看那格現在是什麼，再用 `"main-spell:12345" → flyout 編號` 這張 attribute 對照表決定掛／卸。
- 掛上去＝把 opener `SetParent(宿主)`＋`SetPoint`、menu `SetPoint` 到宿主旁；座標全是脫戰算好存成 attribute 的（`mp`／`mrp`／`mx`／`my`）。
- 玩家戰鬥中把技能拖走／放下：包宿主的 `OnDragStart`／`OnReceiveDrag`，後置片段用 `GetActionInfo` 重新判斷。
  ⚠ 受限環境對坐騎／寵物／套裝的 `GetActionInfo` 只給種類不給編號。

**7. 戰鬥中往 flyout 加技能**
包 `OnReceiveDrag`／`OnDragStart` 的片段會收到游標內容 `kind, value, ...`（法術的編號在 `...` 第二個）。
片段直接改下一顆預建 entry 的 `type`／`spell`、`Show()`、重綁；回傳 `"clear"` 清游標，回傳 `kind, value` 則是把東西放到游標上。
坐騎／寵物／套裝／外觀要查名字，片段做不到 ⇒ 戰鬥中拒收並 `CallMethod("Refused", …)` 告訴玩家。

**8. 通知插件 Lua 畫外觀**
片段結尾 `owner:CallMethod("Rehomed", …)`：root 上掛普通 Lua 函式（`root.Rehomed = function(_, ...) xpcall(…) end`）。
這條是**單向**的：跑在不安全環境，只能更新圖示貼圖、冷卻、箭頭、提示；不能回頭改 attribute（戰鬥中會被擋）。
entry 的 `PostClick`（普通 `SetScript`）同理。

## 戰鬥中的 secure 心跳（逾時自動關閉用；2026-12-09 對 12.1.7／12.2.0 的 `SecureStateDriver.lua` 查證）

受限環境沒有計時器也沒有 `GetTime`，但可以借暴雪的**單位監看管理器**當週期來源：
- 一個隱藏的 `SecureHandlerAttributeTemplate` 小框，`unit = "player"`，用 `RegisterUnitWatch(框, true)`（狀態模式：只寫 `state-unitexists` 不顯隱）登記。
- 管理器是所有監看框共用的一張 OnUpdate，**每 0.2 秒**檢查一次；按修飾鍵、換目標／專注、換頁、變形、進出戰鬥等事件會提早一拍 ⇒ 秒數只是近似。
- `state-unitexists` **值不同才寫**：框的 `_onstate-unitexists` 收到 true 就自己寫回 false，下一拍又會被寫 ⇒ 每拍觸發一次片段。登記當下會同步跑一次。
- 受限環境白名單裡有 `RegisterUnitWatch`／`UnregisterUnitWatch`／`UnitWatchRegistered`（吃 frame handle），**戰鬥中由片段登記／取消都可以**。
- 片段裡數拍子、用 `IsUnderMouse` 看滑鼠在不在（遞迴版遇到第一個不中的子框就只往那底下找，不可靠——每個框各問一次）。
- 效能：只在需要時登記（選單開著），用完就取消；12.1.7 起暴雪 UI 自己已不用單位監看，登記表裡只有插件的框。
- ⚠ 片段跑在暴雪的監看迴圈裡：出錯會讓同一拍其他插件的監看框沒被檢查到。12.2 若對動作按鈕加存取限制，片段裡量它的範圍可能出錯（未實機）。
MiliUI_Flyouts 的實作在 `Secure/Pager.lua`（心跳框）與片段的 `zone`／`arm`／`beat`。

## 片段的寫法規矩

- 片段是**字串**，在 WrapScript／SetAttribute 當下交出去；裡面能用的變數：`self`（被包的框）、`owner`（root）、`button`、`down`，拖放類多 `kind, value, ...`。
- 沒有 upvalue、不能呼叫插件函式；共用邏輯用 Lua 字串常數 `..` 拼接（SHUT／SHOW／BIND／HOME 這種積木）。拼接時注意 `local` 重名與 200 local 上限。
- 前置片段回傳值：`false`＝取消原 handler；`nil`＝照常；`nil/其他, "message"` 會把 message 傳給後置片段（用來在後置判斷「點之前那格是什麼」）。
- 可用 API 是白名單：`GetActionInfo`、`PlayerInCombat`、`UnitExists`、`IsSpellHelpful/Harmful`、`IsModifiedClick`、`strmatch/strfind/strsub/tostring/tonumber`、上面那幾支動作列頁 API、handle 的 `GetAttribute/SetAttribute/GetFrameRef/Show/Hide/SetPoint/SetParent/GetName/IsShown/GetMousePosition/SetBindingClick/ClearBindings/CallMethod/RunAttribute`。
  沒有 table 可長期存（要存就攤平成 attribute：`pkey3_2`、`host-ActionButton5`、`slot-…`、`holds3 = ";spell:1;item:2;"` 用字串當集合）。
- 「這件事只在戰鬥中由片段做、脫戰由插件 Lua 做」：片段開頭 `if not PlayerInCombat() then return end`，避免兩邊各做一次。

## 插件 Lua 這一側的規矩

- 所有會碰 attribute／WrapScript／SetFrameRef／`root:Execute` 的函式開頭 `if InCombatLockdown() then return false end`；
  戰鬥中想做的事記成 pending，`PLAYER_REGEN_ENABLED` 再結算。
- `PLAYER_REGEN_DISABLED` 當下把「游標上有東西」這類暫態 attribute 清掉（進戰後就改不了）。
- 暴雪按鈕：只 `WrapScript`＋`HookScript`，不 `SetScript`、不寫欄位、不 `SetAttribute`。
- 自己的 entry 可以隨便 `HookScript`／`SetScript("PostClick")`——那是自己的框，髒了不牽連暴雪。
- 對外給別的插件的口：全域函式（查某顆按鈕的鍵該導到哪個 opener、排版完成的回呼）。自己做時留一個「排版完成」回呼，換皮才有掛點。

## 資源成本（讀碼判斷，沒有量）

結論：**閒置時幾乎不花**，設計上可以照抄的節流方式：
- 事件：`SPELL_UPDATE_COOLDOWN/USABLE/CHARGES`、`BAG_UPDATE_COOLDOWN`、`ACTIONBAR_UPDATE_COOLDOWN`、`PLAYER_TARGET_CHANGED` 這些高頻事件都有註冊，
  但處理器第一行是「有選單開著才更新那一個選單」；關著時只多更新 opener 上「上次用的那顆」的冷卻。
- OnUpdate：射程檢查掛在 **menu 的子框**上（menu 隱藏時引擎不派 OnUpdate），而且 0.2 秒一次；拖曳／轉向／手把綁鍵的 driver 平時 Hide。
- 一個 1 秒 ticker：脫戰時巡一遍 flyout 清單看宿主還在不在、要不要重綁（戰鬥中直接 return）。flyout 數量是個位數，成本可忽略。
- 登入：0.25 秒一次、連跑 11 次追動作列就緒，3 秒後才算 ready。
- 記憶體：約 1.4 萬行 Lua 全部登入載入（含 300 多句更新說明字串），沒有 LoadOnDemand；自己做時設定頁與說明可以拆 LoD。
- 小瑕疵：除錯 log 函式在正式版是空函式，但呼叫處的 `string.format` 參數照樣先算（產生垃圾）——自己做時用 `if DEBUG then` 包。

## 12.2 的影響（2026-12-08 比對 wow-ui-source `12.1.7..12.2.0`，PTR 快照、未實機）

- **核心機制沒動**：`Blizzard_RestrictedAddOnEnvironment`、`SecureHandlers.lua`、`SecureTemplates.lua` 不在差異裡（只有 XML 檔頭的 schema 宣告被拿掉）。
  WrapScript／片段內 SetBindingClick／SecureActionButton 這條路照文件看 12.2 一樣能用。
- **暴雪沒有做「自訂內容的 flyout」**：新增的是編輯模式五個快捷列設定（`EditModeActionBarSetting` 10–14：`FlyoutOrientation`／`FlyoutsStride`／
  `FlyoutsIconSize`／`FlyoutsIconPadding`／`CustomizeFlyouts`），只調**內建** `SpellFlyout`（傳送門、寵物技能那種）的方向、每排幾顆、大小、間距。內容仍由遊戲決定 ⇒ 自製的需求還在。
  自己做的可以考慮讀同一組設定（`bar:GetSettingValue(Enum.EditModeActionBarSetting.FlyoutsIconSize)`）讓外觀跟著玩家的編輯模式走。
- `SpellFlyout` 從 `ResizeLayoutFrame` 改成 `GridLayoutFrame`（可多排）、多一個 `EditModeInputBlocker` 子框、動作按鈕 `popupOffset` −4→9、`Toggle` 內自己 `SetBorderColor`。
  ⇒ **不要抄／借內建 flyout 的美術與尺寸常數**（那支插件會讀 `SpellFlyout.Background.Start` 等的 atlas，12.2 要實機看還對不對）；自己畫就沒這個問題。
- 動作按鈕的事件派送加了「只派給顯示中的按鈕」（`RegisterShownFrame`）——跟包裝無關，但說明隱藏的宿主收不到冷卻事件，自己別依賴宿主的狀態。
- 新 `Region:Signal`＋`SetOverrideBindingSignal(owner, isPriority, key, frameName, argument)`：按鍵直接對框發訊號。用途文件沒寫、受限環境有沒有對應方法未知；
  有可能成為比「綁到一顆隱形 opener 再包 OnClick」更直接的開關方式，上 PTR 再看。
- 手把綁定堆疊整組改寫（`Blizzard_GamepadInputStack`）：要支援手把的話等 12.2 定案再做。
- [[wow-122-api-changes]] 的 `DenyTaintedAccessInCombatLockdown`（哪些框被掛上未知）：若動作按鈕中招，插件 Lua 戰鬥中連讀宿主（`GetName`／`IsVisible`／`action`）都會被拒
  ⇒ 設計上本來就該「戰鬥中插件 Lua 不碰宿主，只靠片段 CallMethod 傳進來的資料畫外觀」。
- 圖示上的冷卻／充能／層數顯示受 Quantity 標記影響（層數、充能數不能餵長條；`Cooldown:SetCooldownFromDurationObject`、`SetText` 照舊）。

## 自己做時的取捨建議（我的判斷）

- 最小可用版只需要：root＋menu＋entry＋宿主 OnClick 包裝＋BIND 片段（流程 1～4）。hold 模式、戰鬥中拖放、換頁追蹤、手把是後面 80% 的程式量。
- 先決定「flyout 跟著技能走」還是「跟著格子走」：前者才需要 `main-種類:編號` 對照與換頁片段。
- 外觀從一開始就走套組的 HUD 皮（[[project-miliui-hud-skin]]、[[wow-1px-border-rules]]）：貼圖建在自己的受保護框上沒問題，貼圖方法不受戰鬥鎖。
- 12.x 的 secret value 不影響這條路（片段只碰 attribute 與動作列 API），但冷卻／層數顯示那半照 [[wow-121-duration-objects]]、[[wow-122-api-changes]]（Quantity 標記）。
