---
name: project-miliui-tooltip
description: MiliUI_Tooltip — 取代 TinyTooltip 的自製滑鼠提示重寫版（物品／法術／單位走重繪面板）：taint 接觸面清單、架構決策、接管名單（含 FriendsTooltip 與 MiliUITip_API.Adopt）、v1 刻意捨棄的功能、戰鬥中秘密值與 Leatrix 殘留兩次破案的規則
metadata: 
  node_type: memory
  type: project
  originSessionId: 629d19ba-309f-41f7-aa47-258c1bee5d39
  modified: 2026-11-02T13:56:34.898Z
---

**MiliUI_Tooltip**（2026-08-22 一次寫完，`c01f3fde0`）：取代 `TinyTooltip-Remake` 的全新滑鼠提示插件，只支援 12.1+。
`AddOns/MiliUI_Tooltip/`，SV `MiliUI_Tooltip_DB`，namespace `_G.MiliUITip`，指令 `/mtip`（`reset`／`debug`／`log`／`logdump`）。
已發佈多版、玩家回報兩輪破案（見下），寫完當下列的八項「待遊戲內驗證」已不再有意義——沒有針對性回饋的只剩比價風暴下的實測 CPU 與 forbidden 情境（UIWidget 光環行）。

**Taint 圍堵設計**（核心賣點，接觸面清單維護在 `Core/Hooks.lua` 檔頭，要碰暴雪物件的新程式碼必須先過那張表）：
- 裝飾全在自己的 skin frame（tip 的 child、frameLevel = tip−1、SetAllPoints）：背景 1 貼圖＋邊框 4 貼圖＋漸層 mask＋大陣營圖＋血條＋3D 模型全掛這上面。
  **純貼圖零 SetBackdrop** ⇒ 沒有跟暴雪 SetBackdropStyle 的攻防戰（TinyTooltip ~195ms 效能地板的根源直接消失）；上色一律 SetVertexColor（吃秘密分量）。
- 暴雪物件上**零欄位寫入**：per-tip 狀態在 `Skin.State[tip]`（frame 當 key）。
- 入口只有 TooltipDataProcessor post-call（Unit/Item/Spell/UnitAura/Macro）＋ hooksecurefunc（SetDefaultAnchor、AddInstructionLine、SetAction/SetMacro、
  ItemRefTooltip.SetHyperlink、InspectUnit）＋ HookScript(OnTooltipCleared)。不換函式、不 SetScript 暴雪物件；每個入口先 `IsForbidden()` 閘，失敗方向＝該次顯示原味樣式。
- **不碰 EmbeddedItemTooltip**（UIWidget 會借走變 forbidden 的大宗）。接管清單 `TRACKED`：GameTooltip、ShoppingTooltip1/2、ItemRefTooltip、ItemRefShoppingTooltip1/2、NamePlateTooltip、
  **FriendsTooltip**（2026-09-26；它不是 GameTooltip，是繼承 TooltipBackdropTemplate 的普通 Frame，只換外觀、內容不經過 post-call）。
- **`MiliUITip_API.Adopt(tip)`**（`Api.lua`，2026-09-21）：給套組裡其他插件自建的 tooltip「交給我接管」套同一套提示皮（[[project-miliui-hud-skin]]）。
  只有提示插件 ⇒ 沒人叫 Adopt、那些框維持暴雪原樣；只有外觀插件 ⇒ API 不存在、MiliUI_Skin 退回自己畫一層（[[project-miliui-skin]]「特例二」）。
  2026-10-18 加第二參數 `opts.keepScale`：Adopt 預設會 `SetScale(general.scale)`，對「自己 SetParent 到 GameTooltip 底下」的框（AppearanceTooltip 的預覽）會變成平方倍 ⇒ 那種要帶 keepScale，旗標存 state、`ApplyBase` 重跑也跳過。同一天 `NeutralizeTemplateBar` 補了秘密名字閘（`GetName` 在秘密錨點鏈上回秘密字串，查 `_G` 會炸）。
- 一次性視覺中和：`NineSlice:SetAlpha(0)`（skin OnShow 重申）、`GameTooltipStatusBar:SetAlpha(0)`（載入時壓一次不夠，單位提示流程會弄回來 → `Bar.Activate` 每次重申）。
- 血條／模型層級要明寫 tip+1（skin 是 tip−1，child 放著會被 tooltip 背景蓋掉文字半截）。血條是自己的：`UnitHealthPercent(unit, true, ScaleTo100)` → SetValue(秘密)。**顯示與否跟著引擎血條**（GameTooltip.StatusBar 的 IsShown；開關的是暴雪自己的 post-call `TooltipDataRules.HealthBar`（Unit／Object 型別）照提示資料的 `healthGUID` SetWatch／ClearWatch，給不給 healthGUID 是 C 端組資料時決定的；火盆／祭壇／補給品這種用生物做的互動物走 Unit 型別提示，但世界游標那份沒有 healthGUID）——2026-10-24 玩家回報物件底下多一條滿血條，Bar.Refresh 加閘＋HookScript 引擎條的 OnShow／OnHide 即時同步。
- **post-call 時序紅利**：行加在暴雪排版之前 ⇒ 不需要自我 Show()，比價重建風暴只剩重上色。Show() 只在 ProcessInfo 之外（目標行輪詢、非同步觀察刷新）呼叫。
- 輪詢走 `Skin.Poll`（`ns.Metro.New(0.05, ns.ReportError)`，共用層）並掛在「有沒有 tooltip 顯示中」上——沒有提示的時候 ticker 根本不存在。
  可見度判斷用**自己的 skin frame 的 OnShow/OnHide**（父層一藏子層就跟著發，零接觸面）。`Core/Secret.lua` 已刪，`ns.Secret` 由共用層提供（[[project-miliui-widgets-vendor]]）。

**設定介面**：MiliUIWidgets vendor，Panel 1000×520、左欄 340 固定放**即時預覽**、右欄捲動；分頁：樣式／玩家／NPC／物品與法術／錨點／設定檔（`fullWidth`，無預覽）／關於。
預覽＝自建 `CreateFrame("GameTooltip","MiliUITip_Preview",…,"GameTooltipTemplate")` 走 ns.TrackTip 進同一條管線（玩家預覽 SetUnit("player")、物品預覽 SetItemByID(19019)，NPC 預覽餵假 raw）；
設定改動 → ns.ApplyAll → Fire("SettingsApplied") → 重繪。顯示元素是**可拖曳方塊看板**（Tab_Unit.lua：列內排序／跨列搬移／拖到「不顯示」隱藏／點一下快速開關；列版面直接寫回 DB elements，DB 端 EnsureElementRows 健檢）。
法術的「按住修飾鍵顯示全部」要靠 MODIFIER_STATE_CHANGED 監聽補行＋Show——法術提示不像物品會被比價系統一直重建。
**成就點數不是秘密值**（先過 PlainNumber），colorfunc "achievement" 設為預設。**遷移鏈整個拔掉**（`DB_VERSION = 1`、`PROFILE_MIGRATIONS = {}`），預設值變動要使用者 `/mtip reset` 才吃到。
描邊 2026-10-03 起全套組統一五選一。

**v1 刻意捨棄**（要加回去時知道去哪找）：elements 的顏色/wildcard/filter 編輯 UI（DB 有、UI 只給 enable+icon 開關）、per-unit 錨點 UI（DB 有 inherit 結構、UI 只出全域）、
skinMoreFrames 大清單、BattlePetTooltip、LSM border、SavedVariablesPerCharacter、announcement、QuickFocus（使用者不要）、AutoSetTooltipWidth（賭 post-call 時序下引擎自己會量，實測沒出問題）。
設定介面說明不提 TinyTooltip（關於頁致謝除外，原作者 55510696）。

**切換**：TinyTooltip-Remake 整包從套組移除，`MiliUI/Enhance/LegacyAddons.lua` 的 REPLACED 加了 TinyTooltip-Remake → MiliUI_Tooltip（自動停用玩家殘留資料夾）。
**從套組移除插件時要同步列進 LegacyAddons**，不然解壓縮覆蓋的玩家永遠留著（Leatrix_Plus 與 MBB 就是漏列，2026-09-15 補上）。⚠ 2026-12-07 使用者要求把 Leatrix_Plus 從自動停用清單拿掉（玩家想留著用它的其他功能），改成只處理撞車的單項功能；它的提示增強（TipModEnable，按固定行號覆寫提示第 1–3 行）因此可能再跟米利的滑鼠提示同時跑；使用者選的處理方式是只提醒不代改：登入時 `LeaPlusDB.TipModEnable == "On"` 就在聊天視窗請玩家自己關（Api.lua 檔尾），不寫它的存檔、不讓路。

## 戰鬥中敵方顯示成上一個友方（2026-08-23 log 破案，兩層）

① `tip:Show()` 會讓 tooltip **重新處理「儲存的上一份內容」**——目標行輪詢的 Show 把舊的 `unit="target"` 內容翻回來、重跑又把 `isUnitTip` 設回 true ⇒ 自我延續的舊資料迴圈。
規則：**任何會 Show 的輪詢都要先確認「目前內容是自己要更新的那個 token」**（`SafeValue(state.unit)=="mouseover"` 明文比對）。
② 世界游標的秘密 token 連 `UnitExists` 都回**秘密布林**（不能 truth-test）⇒ SafeBool 當 false 早退，敵方整個套不到文法。**存在性判斷要 fail-open**：只有明文 false 才退、秘密照畫。
診斷靠 `/mtip log`／`/mtip logdump`（Init.lua 的 ns.Log 記錄器，秘密值只標型別）。

**戰鬥中光環顯示法術 ID**：12.1 光環 tooltip 資料**不帶 `args`**（TinyTooltip 讀 `args[2].intVal` 是舊制）、`lines[1].tooltipID` 也是 nil，**spellId 在 `tooltipData.id`，戰鬥中是秘密數字**。
顯示走 format 傳遞（不可 tostring）；要明文的（坐騎查表、圖示 ID 解析）下游各自把關。`UnitInfo.JoinRow` 不可用 `table.concat`（秘密字串進去整列回 ""），已改逐段 format。

## 玩家回報「職業欄有時候不見」（2026-09-08～15，玩家 log 破案）

**成因在玩家端：殘留的 Leatrix_Plus（「Manage tooltip」）在我們寫完之後按固定行號就地覆寫第 1–3 行。** 本機重現不了。
現場指紋（`/mtip log` 的 pre/post 行掃描）：每行尾巴的 `|cffffffff|r` 是它的簽名；目標行有兩條——`選取目標: [名字]` 是**我們的**（暴雪 zhTW 的 `TARGET` 全域就是「選取目標」），`目標: 名字` 是 Leatrix 的。
⚠ 別把「選取目標」當成外來插件的指紋，一開始就判反過。第一輪 post 之後 0.06–0.15s 就被改、中間沒有 OnUnit/Apply（暴雪 ProcessInfo 一定先 ClearLines 再觸發 post-call，所以不是暴雪重建）；
只有觀察／成就資料到貨的 relayout 會把我們的行寫回去 ⇒ **快取過的玩家永遠壞**（玩家描述的「只出現一次」）。

**順帶修掉的自家 bug**：relayout 時行已經是自己寫的，`GetOriginalSpecLine` 找「含職業名的最短一行」會抓到自己的職業列 ⇒ 整列塞回職業欄、畫面重複一次。
規則：**relayout 不可從 FontString 文字推斷任何東西**，只吃第一輪（post-call）存下的快取。

**被否證的假設**：secret aspect（`SetText(秘密)` 讓行的 GetText 永久回秘密）——玩家 log 全行 `aspect=false`，脫戰同陣營時 name/class/guid 全明文。`HasSecretAspect("Text")`／`HasSecretValues()` 在 FontString 上回明文布林，探針可用。

## 重繪面板（2026-10-18，`Panel/`，commit 289a46807；plan `~/.claude/plans/miliui-tooltip-panel.md`）

**物品／法術／配方三型改走「重繪面板」，單位／光環／巨集維持就地改寫一行未動。** 參考對象是 WoW Forever 的 PrettyTooltip（MIT，本機 `Interface/tmp/PrettyTooltip/`）：
它鎖 enUS、資料表全是永恆版所以不能直接用，但它是照 12.x 引擎寫的、排版骨架可搬；法術係數／DPM／分解／剝皮那些是客戶端資料表硬編，正式服沒 API，**不搬**。

- **做法**：原生 tooltip 留著當替身——`SetAlpha(0)`、`SetPadding(right, bottom, left, top)` 撐到跟 panel 一樣大（暴雪的比價定位、夾邊、游標跟隨全照原生框算，一行定位都不用重寫），
  旁邊畫自有 panel（parent UIParent、strata 讀 tip 的、level = tip+5 並在輪詢裡跟著抬——ItemRefTooltip 是 toplevel，點了會抬層，不跟的話 alpha 0 的原生框會吃掉 panel 上 × 的點擊）。
  接觸面 #10（SetAlpha／SetPadding）、#11（`ItemRefCloseButton:Click()`）；**P0～P3 零 hooksecurefunc**，尺寸貼合走 `C_Timer.After(0)`＋`Skin.Poll` 0.1 秒。
- **退路＝退回現有樣式**：任何一行文字／型別／顏色／lineIndex 是秘密、GetPoint／GetLeft／GetWidth／GetPadding 回秘密、讀不出名字、render 出錯、內嵌物品框或 BottomFontString 顯示中（暴雪自己在用 padding）
  → 不藏原生、不顯示 panel。開關關掉時對 tooltip 零寫入。
- **同一件物品的重建當幀不重畫、延一幀 Reconcile**（實機第一輪抓到的閃爍，commit 98a430937）：比價框每次重建是 `ClearLines → ProcessInfo（我們的 post-call 在這裡）→ 同一幀再 AddLine 補「若你更換此裝備…」`
  （TooltipComparisonManager:SetItemTooltip 第 236～290 行），別家插件的 post-call 也排在我們後面同一幀加行 ⇒ post-call 當下畫一定少行；每秒二十幾次重建兩版交替＝閃爍。
  規則：key（型別＋明文 id）相同且 panel 顯示中 → 只重壓 alpha／Fit、排 `C_Timer.After(0)` 對帳；對帳重讀行比指紋；**行數比看過的最多還少＝部分版不准蓋完整版**，連續 0.3 秒才接受（修飾鍵放開、冷卻行消失要能變少）。
- **抖動的結構性規則**（實機第二、三輪，commit c96e0a5c1）：同一次停留裡內容本來就會變好幾次（暴雪第一版還沒載法術說明行、別家插件的「x1」、按 Shift 的 ID 行），背包每 0.2 秒重設讓它們輪流出現 ⇒
  個案修不完，改規則：**同一件停留期間 panel 寬與原生替身高只長不縮**（換一件歸零）；**行數變多立刻補齊，行數變少或同行數內容變了要連續 0.3 秒才採用**（A／B 輪流永遠到不了）；
  **panel 貼原生被錨定的那一角**（跟隨游標與固定右下都是下錨，原生高度暫時不對時下緣不動）；**padding 被 SetOwner／ClearLines／OnShow 清掉當幀補回上次的值不重算**（那一幀 GetHeight 是舊的）；
  暴雪的 `Show()`／`SetShown` 會把 alpha 改回 1 且在 post-call 之後 ⇒ `hooksecurefunc(tip,"Show"/"SetShown")` 後掛勾當幀壓回（接觸面 #12，只做 SetAlpha／SetPadding）。
  **比價面板不貼自己的原生、鏡射貼主提示的面板**（原生 `TOP→GameTooltip:TOP`／`RIGHT→GameTooltip:LEFT` 照同樣的點換成對方 panel）：主提示自然寬高每次重設短暫變動（別家插件的行晚一幀補回）
  會讓比價框原生跟著動，貼原生的面板就上下左右抖；主面板只長不縮、貼被錨定側，穩定性沿鏡射傳下去。**接管期間原生 `SetClampedToScreen(false)`、面板自己夾**（暴雪夾邊依原生總高切換會整組跳 16px；接觸面 #13）。
  掛在 GameTooltip 底下的別家框（AppearanceTooltip 預覽）會跟著原生 alpha 0 透明、只剩模型（模型不吃父層 alpha）⇒ `Adopt(..., { ignoreParentAlpha = true })`。
  聊天連結的 ×：**不可在自己的 OnClick 裡 `ItemRefCloseButton:Click()`**（HideUIPanel 整串在我們的執行裡跑會擴散 taint）；改成把原生鈕 SetPoint 疊到 × 上讓玩家點到原生鈕本人。`/mtip panel` 印錨點／尺寸／padding 診斷。
- **比價框第四輪（2026-10-19，J／K 批）**：
  **原生沒有點時不改錨**——比價框重建時 `TooltipComparisonManager` 先 `SetOwner(ANCHOR_NONE)` 清點、我們的 post-call 落在「已清、未重貼」那一刻；以前退到 `TOPLEFT 0,0`、下一幀又鏡射 ⇒ 兩個位置交替。現在沿用上次的錨點（`panel.anchorArgs`），第一次才放暫時錨點；`RenderView` 只 `Detach(panel, true)` 保留記憶。
  **對齊遲滯**：同一角、同一顆 tip，原生位置移動 ≤ 半像素就沿用上次的取整位移（`gridDX/DY`），四捨五入邊界上來回跳不再 1px 抖。
  **原生自然寬高也只長不縮**（`state.nativeMaxW/H`，換一件歸零）：暴雪 `AnchorShoppingTooltips` 的 slideAmount 用兩顆比價框原生的寬算，寬一變主提示就被推，鏈尾那顆比價面板抖最兇。
  **比價標籤照抄原生 `CompareHeader.Label` 的字**（zhTW「已裝備」／第二顆「同時裝備」），讀不到退 `EQUIPPED`、沒 header 就不畫；以前寫死 `CURRENTLY_EQUIPPED`「目前裝備」是錯的。標籤字進指紋。
  **面板之間的錨點會繞成圈（2026-10-21 修，`Frame.lua` 的 `Untangle`）**：每顆面板在自己的時機照原生當下的點重算 ⇒ 面板圖裡新邊舊邊並存。比價框換邊時暴雪把 `ShoppingTooltip1 TOPLEFT→2` 改成 `2 TOPRIGHT→1`，第二顆先重算要貼第一顆的面板、第一顆還照舊的點貼著第二顆 ⇒ `SetPoint` 報「Cannot anchor to a region dependent on it」。
  規則：`Apply` 前先讓錨在自己身上的對方照它的原生重算，還繞回來（自己手上的才是舊的：J3 沿用的記憶）就那一點改貼對方的**原生**（原生從不錨在面板上，必無環），sig 加 `|untangled` 讓下一次照常重算。依賴只走面板的 `anchorArgs` 記錄、不讀引擎錨點。`Restore` 找要當場重貼的面板也改用 `Panel.AnchoredOn`——`mirrorOf` 只記最後一個鏡射對象，放左邊的第二顆同時貼主面板與第一顆。離線測試的假 `SetPoint` 已會拒絕繞圈。
  位置遲滯（J2(b)）**沒做**：跟隨游標每幀合法移動，位置遲滯會讓面板落後游標；等實機用 `/mtip log` 證明是滑動造成的再說（`/mtip panel watch` 取樣器 2026-10-19 已拔：這類抖動發生在取樣之後、繪製之前，取樣看不到）。
- **夾邊與鏡射（2026-10-19，L1／L2）**：鏡射在別的面板上的面板**自己不夾**（`SetMirror` 關 clamp、改回貼自己原生時開回），由鏈的根替依附者預留（`Panel.UpdateClampInsets`：上緣／下緣取整條鏈 clampOwnTop／clampOwnBottom 的最大值，鏈可以串兩層）。
  實機成因：主面板沒標籤 inset 0、比價面板有標籤多留一份，原生錨在螢幕外時兩邊被夾到不同高度，身體錯開一個標籤高。
  四邊再多一圈 `LOOK.EDGE_MARGIN = 4`（換算後存 `panel.clampMargin`）：貼死螢幕邊時 1px 邊框看不見。方向：`SetClampRectInsets(-M, M, top+M, -(bottom+M))`＝範圍比面板大。
  **別家貼在原生旁的框改貼面板（L3）**：外觀預覽每 0.2 秒 `SetPoint(點, 原生 tooltip, 對方點)`，原生上緣隨自然高度變 ⇒ 預覽上下跳。`Adopt(..., { followPanel = true })` → `Panel.Follow`：後掛勾**它自己的框**的 SetPoint（接觸面 #14），對象有面板顯示中就同一幀改貼面板；面板退回時 `Panel.ReturnFollowers` 當場貼回原生。
  **O1（2026-10-19）：跟隨框不照它的點、由我們定位。** L3 只換對象、點照它的，但 AppearanceTooltip 的 positioner 是照**原生**幾何決定貼哪邊、放不放得下（`ComputeTooltipAnchors`：owner 的 GetCenter／GetLeft／GetRight 比游標與螢幕）；接管期間原生不夾邊（#13）又被 padding 撐大 ⇒ 原生超出螢幕（實機 dump 三顆 top 1280、螢幕 1175），它每 0.2 秒換邊（抖）、選「貼上方」時整個框在螢幕外（沒出現）。
  現在 `Place`：貼整條鏈（根＋`mirrorOf` 到根的、顯示中的面板）最外側那顆的外側、上緣對齊根、留縫；換邊遲滯＝這邊放得下就不換，另一邊要多 `LOOK.FOLLOW_HYST = 24` 餘裕且離上次換邊 ≥ `FOLLOW_DWELL = 0.3` 秒，兩邊都放不下選寬的；跟隨期間 `SetClampedToScreen(true)`（原值記 `rec.clamped`、放手還原）。
  `Panel.Align` 成功後叫 `Panel.PlaceFollowers(RootOf(panel))`（比價面板出現當幀跟上，不等它 0.2 秒）；`ReturnFollowers(gone)` 根還在就重貼到鏈上。它的 `anchor = "vertical"` 設定在面板顯示時不被尊重（一律左右）。
  **O1 第二輪（實機「左右閃」）**：第一版在掛勾裡幾何讀不到（剛重錨定、rect 未排版時 GetLeft 回 nil）就退回「點照它的」，這幀它的右側、下幀我們的左側＝每 0.2 秒閃。規則：**掛勾裡算不出位置就沿用 `rec.lastArgs` 再 `C_Timer.After(0)` 重算，絕不退回它的點**（`PlaceOrKeep`）；它要貼的是接管中的 tooltip 但此刻沒面板（比價框重建）也不放手、繼續跟 `rec.root`，只有對象根本沒接管才 Drop。
  配合它的偏好：從它的點讀出想貼左或右（`rec.want`），**只在第一次選邊、而且那邊放得下時**採用；之後它每 0.2 秒變的偏好不跟（它是照超出螢幕的原生算的）。`/mtip panel` 的「跟隨框」行多印幾何讀不到的次數與原因（鏈／框尺寸／螢幕）。
  **O1 第三輪（貼在比價面板右側時抖）**：貼著的比價面板每次重建被 Restore → `ReturnFollowers(sp)` 當場重算 → 縮到根的右緣 → 下一幀 sp 回來再貼回去＝每 0.2 秒左右抖一個比價面板寬。規則：**交棒不動位置**——`Place` 每次同時算好 `rec.rootArgs`（同一個螢幕位置改用「相對於根」表示），`ReturnFollowers` 根還在就 Reanchor 到 rootArgs、`holdUntil = now + FOLLOW_DWELL`；保留期內 `Place` 算出目標是根（鏈縮回）就不往內縮，sp 回來則照常貼回（位置一樣）。dump 多印「交棒 N 次」。
  **O1 第四輪（還是抖；兩份 dump 一份沒「跟隨框」行、一份「0.1 秒前剛掛勾」）**：跟隨狀態在交替。拍賣場刷新列表時 GameTooltip 先 Hide 再 Show ⇒ skin OnHide 立刻 Restore 主面板 ⇒ `ReturnFollowers(root)` 以前立刻把框還給它（貼回原生 ShoppingTooltip1 的右上，原生 top 在螢幕外）⇒ 它下一個 0.2 秒 tick 才又跟上 ⇒ 每次刷新上下跳一大截；面板本身 hide＋show 在同一幀、逐幀取樣看不出來。
  規則：**根退了先 Park**——讀跟隨框現在的 GetLeft／GetTop 改貼 `UIParent` BOTTOMLEFT（同一個螢幕位置）、夾邊不還、記 `parkedRoot`；`PlaceFollowers(root)` 看到 `parkedRoot == root` 就重新 Hold＋Place；它 tick 進來、對象是接管中的 tooltip 但沒面板 ⇒ 停著不放手；`Parked()` 超過 FOLLOW_DWELL 才 Drop。**Try.lua 的 Restore 要先叫 `ReturnFollowers` 再 `Native.Restore`**（Detach 之後面板沒點、跟隨框的位置就讀不到）。`Hold` 只在 `rec.clamped == nil` 時記原夾邊（停著再接回來不重記）、`Drop` 還原後清掉。dump：「停在原地等根回來（N 秒前停的，停過 M 次）」。
- **重複售價行（2026-10-19，M1）**：附屬框裡金額＝SellPrice price 的行藏掉（`Panel.IsDuplicatePrice`，設定 `panel.hideDuplicatePrice`）。語系無關：幣別圖示（|T…GoldIcon…|t、|A:coin-gold…|a 的英文檔名）換成**不含數字的記號**再加總；**一個幣別圖示都沒有一律不算**（售價 1 銅時「總計：1」「背包：1」的非零段也是 {1}，實機誤殺過），部分帶圖示才比非零段；`x%d+` 堆疊數先剝。
  真實資料：**SellPrice 的 price 是整疊的**（背包 16 瓶藥劑 → 46 80），別家的「商人」是單價 ⇒ M2 之後總價與單價都比，兩行都藏；fixture 全部只命中這兩種行。
  **M2 頁尾「單價 ×數量 = 總價」**：單價＝`C_Item.GetItemInfo` 第 11 回傳（`Game.itemSellPrice`）；數量＝`C_Item.GetStackCount(C_Item.GetItemLocation(data.guid))`（`Game.stackCount`），拿不到才總價÷單價整除；單價 ≥ 總價、0、nil ⇒ 只畫總價（`Panel.PriceText`）。
- **框間距與基底邊色（2026-10-19，N1／N2）**：`LOOK.FRAME_GAP = 6`（取代 EXTRAS_GAP 4）；鏡射與 followPanel 換成面板的點、而且點對是相鄰邊時用 `Panel.GapOffset` 往外推（右貼左 x−、左貼右 x+、底貼頂 y+、頂貼底 y−；同邊不動）。
  原生框照暴雪緊貼，只有面板之間有縫——夾邊與比價左右判斷照原生算，多出來的縫沒有進原生寬。
  三屬性（速度／汲取／迴避／不滅）跟次屬性同用 `LOOK.EFFECT` 綠、STAT_SHADE 同級（N3；原生也是同一個綠，以前畫成灰）。
  `Panel.BaseBorderColor()`：`general.borderClassColor`（預設開）＝玩家職業色（CUSTOM_CLASS_COLORS → RAID_CLASS_COLORS），a 照 general.borderColor；`Skin.ResetColors`、面板退路、附屬框都走它，品質／單位色由 SetBorderColor 蓋過。
- **真實 zhTW 行結構**（fixture `Tests/fixtures/real_zhTW.lua`、`real_zhTW_2.lua`（天賦面板：名字與「等級1/1」是後加行、data 從 lineIndex 3／4 起；雕紋段在描述後的 Blank 之後），17 筆，角色／伺服器／公會名已假名化；工具 `Tests/tools/export_real_fixture.lua`）：名字之後、ItemBinding／EquipSlot 之前的無型別行是**標題補充行**（難度「|cFF 0FF 0英雄難度|r」——暴雪自己的壞色碼夾空白、虛無鍛造、「已塑形為：」）；
  **DisabledLine 是灰字不是需求未達成**（其他專精的主屬性、套裝未擁有件）；SellPrice 行文字是空的（錢幣另外畫）、要在「空行＝分段」之前認走；同 lineIndex 會有重複空行；盾牌格擋 `SHIELD_BLOCK_TEMPLATE`、武器油 `ITEM_ENCHANT_TIME_LEFT_*`、寶石行帶 `gemIcon` 檔案編號（**SetTexture 要餵數字**）。
  配方／被動／天賦／充能法術仍沒有真實資料。
- **OnTooltipCleared（Release）與 skin OnHide（OnSkinHide，2026-10-19 起）都先不拆、下一幀沒被新 post-call 認領才 Restore**。不然比價風暴「清空再填同一件」每秒拆重畫二十幾次，指紋白做。
  OnHide 延一幀的原因：ScrollBox 類清單（Auctionator 購物結果 `UpdateTable → ScrollBox:SetDataProvider`、背包、任務）每次刷新都重新配置列，游標那一列先藏（GameTooltip:Hide）、**下一幀**引擎重判滑鼠焦點才 OnEnter 重設同一件 ⇒ 原生本來就閃一幀；面板當場拆再重畫＝跟著閃（實機：拍賣場滑過結果列整組框閃）。延一幀後同一件回來走「同一件的重建」認領，零重畫；這也讓跟隨框的 Park 幾乎用不到。`/mtip log` 開著時 OnSkinHide 記 `debugstack`（是誰藏的）。
  padding 只在「tooltip 還顯示、而且還是我們設的值」才寫回（`GameTooltip_OnHide` 第 419 行自己 `ClearPadding`、OnShow 走 CalculatePadding 沒內嵌框也清——wow-ui-source live 核過）。
- **先比指紋再解析**：指紋＝CollectLines 的原始行（文字＋顏色＋price）＋設定版本＋行數；相同連 reader 都不跑。
- **像素基準用 panel 自己的有效縮放**（panel 跟著 `general.scale` SetScale，拿 UIParent 基準整組偏）。量測與排版只讀自己記的 width／height，不讀 `panel:GetWidth()`（錨在 tooltip 上會沿鏈染到秘密幾何）。
- **語系 pattern 全部從 `_G` 的 GlobalStrings 反轉產生**（`Panel/Patterns.lua`），不寫任何語言字面；12.1.5 的 `TooltipDataLineType` 很多行有型別（ItemName／ItemBinding／EquipSlot／ItemLevel／FlavorText／ItemSpellTriggerOnUse…／SpellName／SpellPassive／SpellDescription／UsageRequirement／NestedBlock），
  **能用型別就用型別**，文字只留耗能（`_G` 掃 `*_COST`／`_COST_PER_TIME`／`_COST_LARGE`／`_COST_PCT` 族，排除 TRAINER_／REPAIR_／POWER_DISPLAY_ 等）、施法、冷卻、距離、屬性（`ITEM_MOD_*_SHORT`）、護甲、傷害、耐久、套裝、需求。
  數字型 conversion（%d／%.2g）只吃數字——用 `(.-)` 的話 zhTW「冷卻時間%.2g秒」會吞掉「冷卻時間尚有：12秒」。`|4a:b;` 展開單數／複數／原碼三條。三語 GlobalStrings CSV 在 `Interface/tmp/GlobalStrings/`（gitignored，wago.tools `db2/GlobalStrings/csv?locale=zhTW`）。
- **`lineIndex` 確實由 `TooltipDataHandlerMixin:ProcessLineData` 第 330 行寫回 lineData**；不在 data 裡的 `TextLeftN` 就是別人（含我們的 ID 行）`AddLine` 加的，全收進「其他」區，**一行不丟**。
- **描述數字只能上色不能加粗**（FontString 不能局部換字型）。zhTW 描述不切句、整段畫。
- **`/mtip record on|off|clear` 記錄模式**（使用者要求「滑的時候記錄，不要滑一次 dump 一次」）：post-call 自動記 data 整張＋當下 FontString 文字顏色＋語系，同 id＋型別＋行數去重、上限 60，存帳號層 `MiliUI_Tooltip_DB.dumps`，/reload 才落地。
  真實行結構（尤其配方「製造／材料」、屬性行形狀）**全部還是推定**，等 record 資料進來對 fixture；README 待實機驗證 1～14。
- 設定：`item.panel`／`spell.panel`（預設開）、`panel.{separators,strip,numberColor,numberCustom,statMarkers,levelBadge}`，靠 MergeDefaults 補，沒遷移。離線測試 `Tests/*_test.lua` 六支。

## 轉向：原生幾何真實化（2026-10-19 深夜，取代 #13 關夾邊、L1／L2 面板自夾、O1 整套）

四輪「外觀預覽抖」補到最後發現都是在補**下游症狀**：原生被 padding 撐大又關了夾邊 ⇒ 原生超出螢幕 ⇒ 所有讀原生幾何的東西（AppearanceTooltip 的 `ComputeTooltipAnchors`、暴雪的比價定位與夾邊）都被誤導。使用者點出「這樣修不是正確的」，改成：

- **原生照暴雪的夾邊**（`Native.Hide` 不再 `SetClampedToScreen(false)`）。當初關掉是因為原生高度一抖夾邊就切換；原生寬高「只長不縮」之後這個前提不在。
- **夾邊範圍設在原生上**（`Native.UpdateClamp`，每次 Fit；接觸面 #13 改成 `SetClampRectInsets`／`GetClampRectInsets` 記原值、Restore 寫回）：四邊呼吸 `EDGE_MARGIN`、上緣多留比價標籤（`Panel.ClampReserve`：自己的 `clampOwnTop` 加上鏡射在自己身上的面板的、沿鏈收到根）。附屬框已在原生撐高的總高裡，底邊不另留。面板本身不夾（`Create` 不再 `SetClampedToScreen`；`UpdateClampInsets`／`clampable`／`SetMirror` 的夾邊切換全拿掉）。
- **跟隨框退回 L3**：對象換成面板、點與位移原樣、相鄰邊留縫；`Place`／`Park`／交棒／換邊遲滯／`PlaceFollowers`／`FOLLOW_HYST`／`FOLLOW_DWELL` 全部刪除。它照真實的原生幾何做的判斷照單全收。
- 保留：鏡射（I1）、J3、半像素遲滯、原生寬高只長不縮、OnHide 延一幀（那是另一個獨立成因：ScrollBox 刷新）。
- 教訓：**替身的幾何必須是真的**。要騙暴雪的定位系統，就要騙到底（尺寸、位置、夾邊都跟真的一樣），只騙一半的話每個讀它的人都要另外修。
- **夾邊打開後暴露的時序問題（同晚，log 破案）**：提示頂到螢幕上緣時面板每 0.2 秒往下掉一幀，逐幀取樣 600 幀全穩。log：同一件重設的 post-call 當下 `Fit` 量到自然高 306.7（別家的行還沒加）→ padding 125.3 撐到 432；同一幀稍後行加進來（396.8）⇒ 原生總高 522 直到下一幀對帳改回 35.1。沒夾邊時多的往上長、面板貼下緣不動；**夾在上緣時上緣被釘住，多的變成下緣掉 90**。取樣看不到：對帳走 `C_Timer.After(0)`，在 OnUpdate 取樣之前就修回（取樣器 2026-10-19 已拔）。
  規則：**post-call 當下的內容已知不完整，padding 用上次對帳量到的自然尺寸算**（`Native.Fit(tip, state, partial)`：partial 取 `nativeSettledW/H` 與當下的大者；對帳／輪詢才記 settled）。效果：padding 每循環一個數字都不變、連 SetPadding 都省；真的變少頂多矮一幀。
  診斷工具教訓：**每幀取樣抓不到「計時器在取樣前修回」的一幀抖動**，要在寫入點記 log（`/mtip log` 現在記 SetPadding／補回／夾邊／alpha／重貼／對帳／重畫）。

## 單位也改走重繪面板（2026-10-20，worktree prettytooltip-new-layout；`Panel/ReadUnit.lua`、`ViewUnit.lua`）

使用者拿 PrettyTooltip 的六張單位截圖要「比照物品做法也做成新版面」，附帶三條要求：**關掉不吃效能、注意 taint、注意效能**，以及「間距要等距、要有質感」。
推翻了 10-18 plan 裡「單位一行都不要動」那條——做法是**面板接手時根本不改寫暴雪的行**（舊樣式那條只在退回時跑），反而比舊樣式少碰暴雪物件。

- 入口 `Panel.TryUnit`（Hooks 的 OnUnit 先問 `Panel.UnitWanted()`＝兩個開關一次查表，都關就零成本）：GetUnit 的 token 可能秘密／過期 ⇒ 用 data.guid 驗證、`UnitTokenFromGUID` 反查明文 token；
  `C_Secrets.ShouldUnitIdentityBeSecret` 為真（或秘密布林）就不接。成功時 OnUnit 只設 state.unit／isUnitTip、跑模型與血條，**不跑 UnitLines／Target**。
- 跟物品共用 Try.lua：key＝`unit:<guid>`；指紋多一段**動態簽章**（目標 GUID、死亡、離開、PvP、觀察快取、修飾鍵），輪詢比到變了就排對帳，**行指紋一樣只差動態＝立刻重畫**（換目標不等 SETTLE）。
- 面板路徑的 Restore 若不在 post-call 裡（對帳讀到秘密、設定改了）⇒ 原生是暴雪原樣的行 ⇒ `Panel.UnitFallback` 用 `tip:Show()` 讓暴雪重跑內容；對帳退回的同一 key 封鎖 1 秒（不然來回），`RestoreAll`（設定改了）不封鎖。
  `inUnitPostCall` 旗標擋「post-call 裡的退回又 Show」——**xpcall 失敗的 Fail 也要在旗標還在時叫**。
- 目標輪詢（Target.lua）與 RefreshUnitTip 看到 `state.native` 就讓開（不然 AddLine＋Show 會讓暴雪重跑內容）；觀察資料到貨改 `Panel.Poke`。
- 血條（Bar.SetHost：reparent 到面板，有附屬框貼附屬框下）、3D 模型（Model.SetHost：改錨點，模型不吃父層 alpha）跟著面板；RaiseAccents 貼面板時抬到 tip+6。
- 新接觸面 #15 `hooksecurefunc(tip,"FadeOut")`：世界單位滑開的 C 端淡出只淡原生（已在 alpha 0）⇒ 面板自己的 AnimationGroup 淡；#16＝單位面板不改寫行。
- `Eligible` 加 `tip.insertedFrames`（GameTooltip_InsertFrame 的 UIWidget／進度條）有顯示中的就不接，對帳時再查一次（物品也受惠）。
- 秘密的目標名字（單位明文、它的目標受限）是唯一畫秘密值的地方：自訂段落不量不讀、`SetText(秘密)`、輪詢重交；每次 RenderView 放掉 `state.panelTargetFS`。
  **那一顆是 `Panel.SecretText` 專用、不進池**（2026-10-20 修）：原本跟池借，寫過秘密字串的字之後 GetStringHeight 永遠回秘密（[[wow-121-secret-values]]），還回池裡被物品面板借去畫換行段落 ⇒ `PlainNumber or 0` 只留一行高 ⇒ 下一段疊上去（實機：團本裡滑過單位後，骰裝寶箱的說明黃字被「內含下列任一物品」蓋住，直到 /reload）。Tests/helpers.lua 的假 FontString 已模擬這個黏著行為。
- 版面數值（照 PrettyTooltip、色照提示皮）：頭像 40、等級底板在頭像**下方**（徽章其他型別在上方，`view.badgeBelow`）、底板難度色（邊×0.8／底×0.14／字往白收 0.55）；名字 title+3；標題區各行 `UNIT_HEADER_GAP = 3` 等距；最小寬 250；
  浮水印（`panel.unitWatermark`）＝PrettyTooltip 的陣營徽記 PNG（MIT，`Media/LICENSE-PrettyTooltip.txt`，關於頁致謝已改寫）＋自繪龍剪影（2026-10-24 換掉模糊的暴雪目標框 atlas：Gemini 出四格白底黑圖→亮度轉 alpha、同一裁切框切成 `Media/dragon-{elite,rare,boss,rareelite}.png` 512 方圖，程式用 BADGE 色上金／銀；稀有帶星、首領帶翼＋骷髅），裁在面板內。
- 標籤一律用暴雪全域：`STATUS_TEXT_TARGET`「目標」（`TARGET` 是「選取目標」）、`AFK`「離開」、`MAP_LEGEND_RARE(ELITE)`「稀有（精英）」。
- **視野外的隊友**（2026-10-23，使用者問截圖底部「憤怒之印」是什麼）：暴雪的單位提示資料（C 端，FrameXML 沒有 AddLine）在最後多一行**地名**（type 0 None、白字、沒標籤），
  同時 `GetGuildInfo` 拿不到 ⇒ 標題區沒有公會、那行地名掉進「其他」被當成謎之文字。對方走近後兩樣都恢復，dump 不到。
  現在 `f.zoneLine`（UnitInfo.GetZone＝名冊 `GetRaidRosterInfo` 第 7 值；target／focus 照名字在名冊找）比字 ⇒ `model.zone` ⇒ 細節列「區域」（`_G.ZONE` zhTW 是「區域」不是「地區」）。
  **兩邊地名一致是推測、未實機**（README 待驗 37）；對不上時退回原狀（留在其他），不會更糟。
- `Tests/Unit_test.lua` 連間距一起驗（標題等距、◆ 上下等距、四邊內距）；scratchpad 有過一支把假框幾何畫成 PNG 的 mock 腳本，看版面很有用（Lua 5.3 的 `%02x` 不收小數，測試裡 `Colors.Hex` 要墊取整版）。
- 未實機：README 待驗 30～36（尤其哪些戰鬥情境身分受限、專精行認法、FadeOut 秒數 0.3 是猜的）。

## 身分受限的單位也走面板（2026-10-21，worktree secret-value-retraction-copy；探針 `_MiliProbe_SecretUnit`）

使用者看到副本首領的提示是「暴雪原樣＋皮」而問起。**更正當時的判斷**：那不是舊樣式改寫的——秘密 token 餵 `UnitLevel` 這些會被擋（Usage 錯誤），
`UnitInfo.GetUnitInfo` 整張空、`UnitLines` 一行都改不到；「等級??（首領）」「變異怪」分兩行是 12.x 暴雪自己的格式。
探針實測（[[wow-121-unit-api-secrets]] 有全表）推翻了原本「原生幾何一定秘密 ⇒ 替身架構不能用」的擔心：**原生幾何明文**，替身照常撐、照常對齊。
- 入口：`UnitToken` 回第三值 restricted（data.guid 是秘密）；秘密 token ⇒ `"mouseover"`。`TryUnit` 設 `state.panelRestricted`；GUID 明文但 C_Secrets 說受限也走這條。
- 讀：`Panel.UnitFactsRestricted`（只叫明文 API，名字原封不動帶著；不走 GetUnitInfo；類型不從 API 畫）；行用 `Panel.CollectRestrictedLines`（認 type）→ `ReadRestrictedUnitRows`：
  **名字後第一個 None 行＝等級行丟掉（底板＋分類徽章畫了），其餘 None 行照順序進標題區（secretHeader）**——M+ 小怪多兩行、類型行只有部分生物有；任務一段、主人／仇恨／進度(50＝敵軍部隊)一段。
  有頭銜的 NPC 頭銜會被當等級行吃掉（副本裡極少）。別人後加的行用 `Panel.CollectAppended(..., lenient)`，讀到秘密只跳那一行。Key 是 nil ⇒ 每次 post-call 都重畫（分不出是不是同一隻）。
- 畫：header 的 `secret` 項＋`Panel.SecretLine`（專用字 `Panel.SecretText(panel, style, slot)`，slot：name／info<i>／target／other<i>／quest<i>；不進池、單行、不量寬）；
  寬度 `view.secretHint` ⇒ `Native.ContentWidth`（原生自然寬扣自己撐的 padding、扣左右內距 20）÷ 標題字級 × 該行字級——原生最寬的行不一定是名字，只會留多。
- 退回封鎖用 `Panel.UNIT_BLOCK_RESTRICTED` 一把。原生寬讀到秘密（戰鬥中？）⇒ Fit 失敗、post-call 裡就退，不閃。
- M+ 探針（戰鬥、首領戰）：原生幾何一直明文 ⇒ 不會退回；第一版「None 行全丟」會丟掉 M+ 小怪的兩行 ⇒ 改成上面的照順序傳遞。待實機：頭像有沒有畫出來、整體樣子。
- **「面板有時候好長、有點隨機」（2026-10-22 修，worktree mtip-length-debug）**：首領同一隻有時 ~335、有時頂到 MAX_W 440。
  成因：`ContentWidth` 在 **post-call 當下**讀原生的寬，但暴雪 `InternalProcessInfo` 是 `ClearLines → 加行 → post-call → Show()`，**尺寸到 Show 才照新內容重排**——
  那一刻的寬是上一份內容排的：同一隻刷新時＝被我們撐到面板寬的那個（ClearLines 又已把 padding 清掉、扣不掉）⇒ 面板寬被當成名字寬，
  名字字級 title+3 再放大 ×(t+3)/t、加頭像與內距，每刷新一次寬 50～90；剛顯示時＝上一個提示（物品）的寬。受限單位 Key 是 nil ⇒ 每次 post-call 都重畫，所以刷新幾次就頂到上限。
  規則：**post-call 裡不能讀原生的尺寸當「這份內容」的量測**（Native.Fit 的 RestoreClearedPadding／partial 是同一件事的另外兩面）。
  現在：`Try.lua` 的 `NewSecretWidth` 只在對帳／輪詢量，存 `state.secretContentW`；post-call 畫的時候用上次量的（同一隻刷新同一個數字、不閃），第一次沒有就只靠 minWidth（第一幀 250、下一幀補寬）；
  每次 post-call 後第一次量可以變窄（換了一隻），之後同一輪只長不縮。`ContentWidth` 在「padding 剛被清、我們設過別的值」時回 nil。`/mtip panel` 印「受限單位」行、`/mtip log` 記秘密字寬的變化。
  離線重現：`Tests/Unit_test.lua` 的 `Refresh`（padding 清 0、尺寸不動 → post-call → 才照新內容重排），舊程式 289→440。

## 戰鬥中隱藏 vs 重繪面板（2026-10-24 玩家回報「對 Bartender 沒用」）

「戰鬥中隱藏滑鼠提示」只做在 `Modules/Anchor.lua` 的 `GameTooltip_SetDefaultAnchor` 後掛勾：`SetOwner(ANCHOR_NONE)`（＝清錨點）＋`Hide()`。
暴雪 `InternalProcessInfo` 在 post-call 之後會呼叫 `Show()`（快捷列：SetDefaultAnchor → SetAction），但 **`GameTooltip:Hide()` 會把 owner 清成 nil，沒有 owner 的 tooltip 呼叫 `Show()` 是空操作**
（2026-10-24 實機 log：post-call 之後原生 shown=false、`GetOwner()`=nil）⇒ 原生藏了就不會回來，ElvUI 在 SetDefaultAnchor 掛勾裡只 `tt:Hide()` 就夠也是這個原因。
「在固定的那個點閃一下」是**面板**：第一版的過期判斷把 `GetOwner()==nil` 當成「owner 換了」⇒ 旗標被清、面板照畫，下一輪才被 Release 拆掉。
規則：**owner 過期只認非 nil 且不同的 owner**；推理不出來的顯示問題先用 `/mtip log` 拍「下一幀誰還看得見」（原生／面板／skin 的 shown＋原生錨點），別再猜錨點行為。
`/mtip logdump` 2026-10-24 起開視窗（Api.lua 的 ShowLogWindow，可全選複製），聊天視窗貼不下 400 條。
**CVar `UberTooltips`（介面選項「進階提示資訊」）=0 時快捷列不走 SetDefaultAnchor**：暴雪 ActionButton:SetTooltip 與 LibActionButton（Bartender4／Dominos）都改走
`SetOwner(self, "ANCHOR_RIGHT")`＋SetAction，SetDefaultAnchor 掛勾完全不跑（玩家「Bartender 沒隱藏」、作者自己的暴雪快捷列正常＝作者是 1、玩家是 0；ElvUI 安裝時硬設成 1）。
同一天再回報 Bartender 的微型選單／背包欄／載具列／佇列狀態列／狀態追蹤列／姿勢列／寵物列／額外快捷鍵／獎勵動作列**全部都要藏**：
九種列五種路徑（SetDefaultAnchor、SetOwner＋SetAction、SetOwner＋SetText／SetInventoryItem／SetSpellByID、QueueStatusFrame 自己的面板），一條一條掛 Set* 掛不完
⇒ **定案：一個判斷＋一張網**。判斷 `Anchor.ShouldHideNow(tip)`（戰鬥中、`ResolveHideAnchor` 依游標下的單位挑單位錨點或全域、修飾鍵沒按）；
網是 `GameTooltip:HookScript("OnShow")`（接觸面 #3）：該藏就當場 `Panel.Restore` 再 `Hide`。SetDefaultAnchor 掛勾的提早藏只是省定位；旗標機制（combatHidden／IsCombatHidden）與 SetAction 後掛勾全拔。
`QueueStatusFrame` 不是 GameTooltip，另掛它的 OnShow 照全域設定藏。`Tests/Try_test.lua` #19 stub 換成 ShouldHideNow。
**比價框也要進網**（同日實機：戰鬥中滑快捷列上的飾品，兩顆「已裝備」卡在畫面上）：ShoppingTooltip1／2 是暴雪在 GameTooltip 的物品 post-call 裡
（TooltipComparisonManager）SetCompareItem＋Show 的，GameTooltip 早被我們藏了、它的 OnHide（平常負責收比價框）已經發過 ⇒ 之後才出現的比價框沒人收。
`COMBAT_HIDE_TIPS`＝GameTooltip＋ShoppingTooltip1／2，三顆都掛 OnShow、ShouldHideNow 都認。
**重繪面板是獨立的框（父層 UIParent）**，post-call 照畫、而且 J3「原生暫時沒有點 ⇒ 沿用上次的貼法」讓它停在上一次的位置 ⇒ 玩家戰鬥中看到的是面板。
Bartender（LibActionButton）跟暴雪快捷列走的是同一條 `GameTooltip_SetDefaultAnchor` → `SetAction`（UberTooltips=1），跟 Bartender 無關。
修法：藏的時候 `state.combatHidden`／`combatHiddenOwner` 記在 Skin.State，`Panel.Try` 先問 `Anchor.IsCombatHidden`（還在戰鬥、錨點型別仍 ANCHOR_NONE、owner 沒換才算；
秘密值當還藏著）⇒ Restore、不接；每次 AnchorFrame 重新定位先清旗標。`Tests/Try_test.lua` #19。
Bartender 自己也有「工具提示：戰鬥中停用」（LAB 的 `config.tooltip = "nocombat"`），可當玩家端的替代方案。
**修飾鍵叫回來要照世界游標那份（2026-10-25 玩家回報：戰鬥中按修飾鍵，補給品底下冒出血條、滑開後提示一路跟著游標飛）**：watcher 對世界單位用 `SetUnit("mouseover")` 重建（12.x 已經沒有 `SetMouseoverUnit`，舊分支是死碼），那是 GetUnit 那份資料，跟暴雪 `SetWorldCursor` 的 GetWorldCursor 那份差兩件：①補給品在 GetUnit 那份有 healthGUID ⇒ 引擎條開、我們的條跟著；②getterName 是 "GetUnit"，`SetWorldCursor` 離開時只收 "GetWorldCursor" 的內容（Default 淡出、其他藏）⇒ 沒人收。
**不能改呼 `GameTooltip:SetWorldCursor`**：一般 mixin，從插件呼叫整段 ProcessInfo 帶污染，遇到秘密行（副本裡戰鬥中）一行都畫不出來（暴雪在 SetWorldCursor 裡的註解自己寫的）；`SetUnit` 這類 accessor 是 `CreateSecureDelegate` 包過的，污染的呼叫也安全。
修法：叫回時先讀 `C_TooltipInfo.GetWorldCursor()` 記 healthGUID 有無（秘密只看 `type`）與淡出規則（最近一次 `WORLD_CURSOR_TOOLTIP_UPDATE` 的 anchorType），`Bar` 的引擎血條閘先問 `Anchor.ReviveHealth`；自己聽 `WORLD_CURSOR_TOOLTIP_UPDATE`，叫回來那份還在（`GetPrimaryTooltipInfo()` 還是同一張表，只比身分）且游標下沒東西 ⇒ 照暴雪規則 FadeOut／Hide。`Tests/Anchor_test.lua`。未實機：GetUnit 那份對補給品有沒有等級行（有的話叫回來的面板又會畫等級）。

**世界游標有兩條定位路（2026-10-25 玩家回報：錨點設固定位置，滑過補給品還是跟著游標，其他地方都正常）**：暴雪 `SetWorldCursor(anchorType)` 照 `WORLD_CURSOR_TOOLTIP_UPDATE` 的 anchorType 分岔——Default（一般單位）走 `GameTooltip_SetDefaultAnchor`，我們的掛勾接得到；**Cursor（補給品、礦、草這類物件；地上的戰利品物件是 `ANCHOR_CURSOR_RIGHT`）直接 `SetOwner(UIParent, "ANCHOR_CURSOR")`，完全不經過 SetDefaultAnchor**，所以只掛 SetDefaultAnchor 的錨點設定對它無效（log 指紋：面板每 0.1 秒「重貼 own:BOTTOMLEFT」、位移跟著游標變；滑開時 OnHide 的堆疊停在 `SetWorldCursor` 的 `self:Hide()`＝非 Default）。
修法：`hooksecurefunc(GameTooltip, "SetWorldCursor")` 後掛勾，anchorType＝Cursor、顯示中、錨點型別還是暴雪設的那兩個才動，照同一套 `AnchorFrame` 重新定位。這時 ProcessInfo 已跑完（內容、面板都在）⇒ **不再 SetOwner，改 `SetAnchorType`**（`keepOwner` 旗標讓 AnchorFrame 的 SetOwner 換成 SetAnchorType、AnchorStatic 先換 `ANCHOR_NONE` 再 SetPoint、略過「還錨在預設容器上」檢查）——錨點型別不換掉，引擎每幀把框拉回游標，SetPoint 留不住。面板錨在原生的角上，原生搬了就跟著。「暴雪預設」照舊不動。`Tests/Anchor_test.lua` #6。未實機：`SetAnchorType("ANCHOR_NONE")` 是否真的停掉引擎的游標跟隨（`/mtip log` 會印「世界游標 Cursor 分支 重新定位 X → Y」）。

相關：[[project-miliui-unit-frame]]、[[wow-121-secret-values]]、[[project-121-addon-migration]]、[[project-tinytooltip-perf]]、[[project-local-addon-forks]]、[[project-miliui-hud-skin]]

## 隨行框的補償歸提示插件自己（2026-10-29，玩家回報「搭配 AppearanceTooltip 背景全透明、看不到是否已收藏」）

成因：外觀預覽框每次顯示都 `SetParent(GameTooltip)`，重繪面板把原生壓 alpha 0 ⇒ 它跟著透明（只剩不吃父層 alpha 的 3D 模型；底、邊、「已收藏／未收藏」兩行全不見）。
補償（`SetIgnoreParentAlpha(true)`＋`followPanel`）10-18～19 時只寫在 **MiliUI_Skin 的委派**裡（`ThirdParty/AppearanceTooltip.lua` → `MiliUITip_API.Adopt`），
而那條路只在 Skin 開著、「其他插件」的 AppearanceTooltip 那格開著時才跑 ⇒ 沒裝 Skin／關掉的玩家就是回報的樣子。
修法：`Panel/Frame.lua` 的 `Panel.AdoptSidecar`／`AdoptKnownSidecars`（已知全域名單 `SIDECARS = { "AppearanceTooltipTooltip" }`），`Core/Hooks.lua` PLAYER_LOGIN 時自己套；接觸面 #18。
同一天使用者追問「Skin 有需要存在這個修正嗎」：**沒有**——用別的提示插件的玩家沒有這個副作用，Skin 帶著只是多一份要同步維護的知識 ⇒
`Adopt` 的 `ignoreParentAlpha`／`followPanel` 兩個 opts 連同 Skin 那邊的旗標一起拿掉，Skin 只剩 `keepScale`（那是換皮本身的事：Adopt 會 SetScale）。
`Panel.Follow` 本身（留縫 N1、ReturnFollowers、秘密閘、每顆一次）一行沒動，只是入口從 Adopt 旗標換成 AdoptSidecar。
規則：**換皮歸 Skin 去找，「看得見」不能歸 Skin 去找**——是我們壓原生 alpha 0 造成的副作用，補償就要在我們這邊、不能依賴另一支插件有沒有開。

## 世界任務獎勵的比價框（2026-11-02，使用者實機 log＋截圖；不閃已實機，面板版未實機）

世界地圖滑過有裝備獎勵的世界任務，每 0.2 秒閃一次。主提示因為內嵌物品框（`ItemTooltip` 顯示中）本來就走原生，閃的是**比價框**。
log 指紋：每 0.2 秒「Try 新件（之前 nil）→ 重貼 provisional → 重畫 → Try 同一件 → 下一幀 對帳 行數 28（完整 22）指紋不同」，對帳之後**沒有「重畫」也沒有「重貼」**，下一輪 panelKey 又是 nil。
刪去法：RenderView 永遠回 true、Render 之後的路全部會記 log ⇒ 只剩 `Panel.Align` 回 false（讀到秘密的錨點／位置）→ Restore。**具體哪個值秘密是推論，當時的 log 沒記**，暴雪 TooltipComparisonManager 檔尾註解自己提到比價有 secret anchors 的問題。
機制：`QuestUtils_AddQuestRewardsToTooltip` 用 `tooltip.ItemTooltip.Tooltip` 叫 `GameTooltip_ShowCompareItem`，`Initialize` 把比價框 `SetOwner(內嵌框, ANCHOR_NONE)`＋ClearAllPoints；post-call 當下沒有點 ⇒ `Keep` 暫貼一定成功 ⇒ 面板畫一幀；下一幀有點才失敗、拆回原生；地圖標記 `UpdateTooltip = OnMouseEnter` 每 0.2 秒重建 ⇒ 面板 1 幀、原生 9 幀輪流。
第一版修法（`Eligible` 擋掉、整顆走原生）不閃了但使用者退件：原生的上緣錨在提示中段的內嵌框（`TOP→內嵌框`）、標籤也是暴雪的樣式，要跟一般比價一樣（面板、上緣對齊、小標籤）。
現在的做法（`Panel/Frame.lua` 的 `AlignBesideHost`）：比價框照常走面板，但 owner 是內嵌框（`owner.IsEmbedded`，主提示＝`owner:GetParent():GetParent()`，同暴雪 `sideAnchorFrame`）時**面板不貼原生**，直接 `TOPLEFT→主提示:TOPRIGHT`（或左邊）留縫、第二顆貼第一顆的面板。
原生只拿來看放哪一邊；點讀不到（sig 帶 `|guess`）就照暴雪的選邊規則自己判斷，主提示位置也讀不到就看游標；`Native.Fit` 讀不到尺寸也不退回（`panel.besideHost`）——所以不管當初秘密的是哪個值都不會再退回閃爍。
原生的夾邊管不到這種面板 ⇒ **只有這條路面板自己夾**（`ClampBesideHost`：兩顆範圍一樣高，被推時一起動），換回一般比價或 Restore 時還原。`Tests/Try_test.lua` #20。
通則：**比價框的 post-call 永遠沒有點，暫貼的成功不代表對得齊**；對帳才失敗的退回沒有封鎖，遇到會重建的來源就是閃爍。要是別條路再出現同樣指紋，再考慮比照單位加同 key 的退回封鎖。
log 補強：`面板 Restore tip=… 來源：debugstack`（誰拆的）、`面板 對齊失敗：錨點／位置讀不到`、`Try 不接`、`面板 重貼 host:…|guess`。`/mtip debug` 只印 Lua 錯誤清單，退回不是錯誤所以永遠沒訊息；時序一律走 `/mtip log`＋重現＋`/mtip logdump`。

## 永恆版玩家回報兩題（2026-12-06，worktree player-issue-diagnosis；兩題都不是永恆限定、未實機）
- **舊版排版拖過的「職業／成就點數／所在區域」重載後跳回預設位置**：`DB.Activate` 的 `MergeDefaults(p, ProfileDefaults())` 遞迴進
  `unit.<kind>.elements` 的數字鍵列——拖短的列被補回預設那列的尾巴、拖空刪掉的列（成就點數、區域預設各自獨佔第 7、8 列）整列補回，
  `EnsureElementRows` 去重「後面那份贏」⇒ 預設位置贏過玩家拖的。修法：存檔已有 elements 表就從預設值拿掉數字鍵（`ProfileDefaultsFor`），
  新元素照舊由 EnsureElementRows 依預設列號補。**混合表（字串鍵設定＋數字鍵版面）不能交給 nil-merge**，MiliUIDB 的 userSized／atomic 都不對口。
  測試 `Tests/DB_test.lua`（修正前掛 3 條）。不需遷移：玩家重拖一次就記住。
- **3D 模型有時候不顯示**：舊寫法違反 [[project-miliui-unit-frame]] 的「model 隱藏時 SetUnit 落空」——每次換單位 OnTooltipCleared 先 `Hide`、
  再對藏著的 model SetUnit；第一次指上去時 skin（tooltip）本身也還沒顯示。改成 model 永遠 Show、清空只 `ClearModel`、
  SetUnit 延到 model 看得見的第一幀（OnUpdate），回 false 隔 0.25 秒重試至多 4 次、`PORTRAITS_UPDATED` 還是空的補一次；
  每次試前確認 mouseover 還是同一個 GUID（離開後 SetUnit 會退回畫自己）。**設計上只畫 mouseover**（頭像框／團隊框上不畫），
  不畫的原因都寫進 `/mtip log`（「Model」開頭）。測試 `Tests/Model_test.lua`。這條是照 MUF 的教訓推的，玩家那邊沒確認是不是同一個成因。
- **2026-12-07 同一位玩家回報兩件事，推翻上一條的一半**：
  ① 滑過某個角色之後，模型卡在他身上，連任務日誌按鈕這種非單位提示、別的 NPC 提示都掛著他——**「永遠 Show、清空只 ClearModel」不成立**，
  ClearModel 清不乾淨（為什麼沒抓到；可能 SetUnit 綁的是 "mouseover" token、引擎之後照它重讀）。改回**不畫就 Hide**（Clear、放棄、離開），
  要畫時 OnUnit 先 `Show` 再等可見幀 SetUnit——「藏著 SetUnit 會落空」那條照樣避開。MUF 頭像沒這個問題是因為它永遠有單位可畫。
  ② 滑世界單位一半沒模型：世界游標提示的 GetUnit token 是**秘密字串**，Model 一律當「不是 mouseover」不畫（Bar／ReadUnit 早就照
  [[wow-121-unit-api-secrets]] 的規則換成 "mouseover"，Model 漏了）。改成秘密 token＋mouseover 存在＝mouseover。
  玩家的 `/mtip logdump` 視窗是空的：W.CreateFrame 建出來就是顯示的，ShowLogWindow 裡 `EditBox:SetText` 一炸，視窗開著但沒字。
  兩個嫌疑都修了（沒拿到玩家的錯誤訊息確認是哪個）：記錄混進秘密字串（format／tostring 碰到秘密產出秘密，EditBox:SetText 是
  AllowedWhenUntainted）⇒ ns.Log 統一洗參數；DescribeLine 用 `sub(1, 50)` 切中文留半個字 ⇒ `ns.Utf8Cut`。SetText 另包 pcall，失敗把原因寫進視窗。
  ③ 同日使用者實機記錄推翻②的「大宗」：**GetUnit 的 token 不代表游標下**——滑世界上的玩家拿到 `"nameplate2"`、滑選為目標的 NPC 拿到 `"target"`
  （游標下那隻身上有別的 token 就給別的，沒有才是 "mouseover"）。Model 從 8 月起只認字面值 "mouseover"，有名條／選為目標的全部不畫——「一半沒模型」主要是這條。
  先改成「跟 mouseover 比 GUID」又被實機推翻：**指在目標框上，提示是 "target"、mouseover 跟它對不起來**（當下沒更新或框不設 mouseover，沒分）。
  定案 `DrawToken`：**明文 token 就拿它本身 SetUnit**，秘密的才換 "mouseover"；重試前驗的是「want.unit 還是同一個 GUID」（名條會回收）。
  **頭像框／團隊框上也畫——2026-12-07 使用者決定保留，別再改回只畫場景裡的單位**。字面值比 "mouseover" 的還有 Target.lua（輪詢刻意只認 mouseover）、Anchor.lua（修飾鍵叫回）。
- **2026-12-07 3D 模型拆成兩個槽（使用者選方案 B：兩個獨立勾選）**：玩家／NPC 分頁各有「3D 模型」標題下的
  `showModel`（右上角全身，沿用舊鍵不遷移）＋ `portraitModel`（新版排版的方形頭像改畫 3D 頭部特寫，新鍵預設 false，`requires = { key = "panel" }` 反灰）。
  Model.lua 的 `state.modelSlots.body／face`：face 是底色框（掛在面板底下——面板一藏就跟著藏；`SetAllPoints(面板.icon)`，tip+6）夾著 PlayerModel（tip+7，Skin.RaiseAccents 抬），
  **底色載好才顯示**，載入中／放棄／面板退場（SetHost nil）都整個藏、露出 2D 頭像；鏡頭 SetPortraitZoom 1、正面；Ctrl／Alt 旋轉只給全身。
  設定頁預覽也畫：玩家頁走真管線（Drawable 收 `MiliUITip_Preview`），NPC 頁假資料由 Preview 叫 `Model.ShowSample`（訓練假人 displayID 16074，未實機）。勾了全身時預覽提示往下讓 `Model.BodyOverhang()`（84），不然模型疊到預覽上面那排切換按鈕（使用者實機回報）。
  已知沒做：頭像 3D 不跟著「死亡／被搶怪轉灰」。
- **2026-12-08 指著自己時 3D（全身＋頭像）持續閃、不會停，別人正常**（玩家回報，確認是持續不是載入閃一下）：
  暴雪會對同一個單位一直重跑提示——資料更新 `TOOLTIP_DATA_UPDATE` → `RefreshDataNextUpdate`（下一個 0.2 秒 tick 重建）、
  暴雪頭像框 `UnitFrame_UpdateTooltip` 每 0.2 秒 `SetUnit`、我們自己的 `tip:Show()`（目標行／重排會讓暴雪重處理上一份內容）。
  每次都是 OnTooltipCleared → post-call 同一個呼叫堆疊；舊寫法 OnTooltipCleared 當場 `Model.Clear`、post-call 再 SetUnit，
  而同一個單位再 SetUnit 也會重新串流空一兩幀（[[wow-playermodel-setunit-restreams]]）⇒ 規律閃。自己的提示為什麼重跑得特別勤沒實機確認（推測是自己的資料一直在變）。
  修法照 Panel.Release：`Skin.ClearTransient` 改叫 `Model.Release`（延一幀，沒被 OnUnit／ShowSample 認領才 Clear）；
  `Start` 遇到同一個來源（`SameSource`：GUID＋指著自己時的 `GetShapeshiftFormID`；範例模型比 displayID）已載好或正在等就沿用、只換 token；
  重試到上限放棄的來源記 `slot.gaveUp`，同一輪重跑不再重試（Release 沒人認領才清）。離線測試 13～18。未實機。

## 多段串成的提示（2026-12-19，玩家回報巔峰天賦每 2～3 秒閃一次；離線測試 22，未實機）
巔峰天賦（`TalentButtonCapstoneWithTrackMixin`）的提示是 `SetOwner → 標題 → 每個階段一次 ProcessInfo(append)（各自的法術 ID）→ 操作說明行 → Show`
⇒ 同一次建構 post-call 進來好幾次、key 都不同。以前每段都當「換了一件」當幀重畫，而「點擊這裡學習」是最後一段之後才加的 ⇒ 每次重建少那幾行一幀。
一般天賦只有一段（或兩段同法術 ID）所以沒事。規則：**上一段之後沒被清過（沒有等著認領的 releasePending／hidePending）的不同 key＝接在同一份後面**，
當幀照畫、記進 `state.panelKeys`、幾何不歸零、`panelKey` 留第一段；重建時名單裡的 key 都走「同一件」。
同一則回報的另一半（物品說明很長時小幅上下閃）2026-12-20 拿到 log 破案（離線測試 23，未實機）：提示很長、原生被夾在螢幕上緣（top 不動），
背包每 0.2 秒重設，post-call 當下內容還沒加完、高度偏矮 ⇒ **下緣跟著高度跑**（同一幀 562→495→353）。面板貼原生的下緣角，
`Native.Fit(partial)` 當下照那個暫時的下緣重算像素修正（log：`重貼 own:BOTTOMLEFT…|274.464（之前 274.260）`，下一幀對帳又改回），差 0.2 單位、每 0.2 秒一次。
既有的遲滯只擋半像素內的移動，擋不住這種。規則：**partial 時同一個角沿用上次的像素修正、不記這次的位置**（`Panel.Align(panel, tip, transient)` → `StableGrid`），真的移動由對帳／輪詢重算。
指紋：log 裡「Try 同一件」後面緊跟一筆「面板 重貼」、對帳後再一筆改回原值。

**錨點設定只管走 `GameTooltip_SetDefaultAnchor` 的提示**（單位、快捷列、世界游標）；自己 `SetOwner(…, "ANCHOR_RIGHT")` 的（背包、專業、天賦）不動——
2026-12-19 玩家回報「選左卻在右、上中下沒差」就是這個，是設計範圍不是 bug；要不要擴大由使用者決定（當下未定）。

**自訂方向的游標跟隨要自己留在螢幕內（2026-12-20 玩家回報：滑底部快捷列的法術，提示下半截掉到螢幕外、背包物品不會；離線測試有、未實機）**：
`StartCursorFollow` 那條路錨點型別還是 `ANCHOR_CURSOR`、位置是我們每幀 SetPoint 的，提示長在游標下方／側邊的方向（下方、右下、左下、左側、右側）靠近螢幕底就出去。
`PlaceAtCursor` 先過 `KeepOnScreen`（照原生當下的 `GetClampRectInsets` 範圍算，讀不到秘密值就照原位）。原因是從截圖幾何推的（提示左緣＝游標＋24、垂直置中 ⇒ 「右側」），
**沒有實機確認引擎對 ANCHOR_CURSOR 型別不夾邊**；預設的原生游標錨點（上方／右上）沒動。若玩家用的是預設還出去，下一步要 `/mtip panel` 的輸出。
