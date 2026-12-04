---
name: project-miliui-uf-party-styles
description: MiliUI_UnitFrames 隊伍框架（party1-4，預設關）與樣式快速選擇（經典頭像／精簡條／頭像卡）的架構要點與待驗證
metadata:
  type: project
---

2026-11-27 加進 [[project-miliui-unit-frame]]：

**隊伍框架**（`7b0cbbe50`，使用者實機測過 OK 並已發佈）
- unitKey `party`、token party1-4、框名 `MiliUIUF_Party1..4`，不含自己、不做團隊（團隊交給 Cell）。`enabled = false`，新鍵靠 MergeDefaults 補，沒有遷移。
- **`uf.stackIndex` 是版面用的疊排索引**（所有 `MULTI_UNIT_KEYS` 的框都有）；`uf.bossIndex` 只剩 bossN 本身有，語意是「第幾隻首領」（Portrait 拿它對地城手冊 displayID）。新的多格單位一律讀 stackIndex。
- 顯示條件 `visGroup = "party"`：進團隊 party token 仍存在，靠閘框藏。被閘框藏住的框 IsShown 為真 ⇒ 距離與文字輪詢改看 `IsVisible`。
- 換人只靠 `GROUP_ROSTER_UPDATE` 比 GUID（`Core/Events.lua` 的 `RefreshPartyMembers`），換了才推 unitchanged 並 `Fire("PartyUnitChanged")` 重戳光環。
- 藏暴雪隊伍框：`PartyFrame` reparent、成員框與 `CompactPartyFrame` 只解事件；不 SetScript。
- 職責圖示 `icons.role`（只有 party 預設值有這個鍵），`UnitGroupRolesAssigned` 先 Desecret。
- 預覽：停用的單位不建孿生，勾起來時由 `Preview.Rebuild` 補建；party 四格固定假資料（`PARTY_SLOTS`）。

- 2026-11-27 使用者調整：光環比照目標框「上減益（開）、下增益（關）」，兩排 8×20＋7＝167 對齊框緣；格距 70。使用者說隊伍框「還沒發佈、不需要遷移」，改預設值直接改（自己的存檔用「恢復預設」或套「經典頭像」樣式吃到新值）。
- **隊伍的目標** `partytarget`（party1-4target，預設關）：90×22 短條、沒有頭像與光環，**錨定在對應的隊伍框上**（`frame.anchor = { on, to, side, x, y }`，永遠是表、不錨定是 `on = false`；第 n 格貼第 n 格；找不到宿主退回 frame.x/y；拖曳寫 anchor 的位移，見 `ns.AnchorHost`／`ns.DragDB`）。2026-11-28 起目標的目標／目標的目標的目標／專注的目標／寵物的目標／首領的目標也預設錨定在主框上：**DB v23 換算遷移**（`DB.ComputeAnchor`，預設值與遷移同一支；從兩框的座標、尺寸、縮放換算等價的 side＋位移，畫面位置不變；空隙超過 160 或首領兩排排法不同 ⇒ `on = false`；frame.x/y 不動當退路）。隊伍格距已改成容得下上下兩排光環（經典 93／精簡條 76／頭像卡 88）。隊友的 `UNIT_TARGET` 只在這種框生出來時才註冊（`ns.Events.WatchPartyTargets`），不進 `SCOPED` 的無條件名單。

**樣式快速選擇**（`c58d2c127`，合進本機 master，**版面數字未實機看過**）
- **樣式基準與三方合併（2026-12-04，`Core/Styles/Rebase.lua`，使用者同意）**：改樣式的數字**不用再寫遷移**。套用時多存 `udb.styleBase`
  （`Styles.Base` ＝ Build 的輸出去掉 PRESERVE 路徑，照存進去的 styleOpts 算）；`DB.Activate` 在 **MergeDefaults 之前**叫 `Styles.Rebase`：
  舊基準≠新基準、而存檔那格還等於舊基準 ⇒ 換新值；玩家調過的不動；文字清單整串沒動才整串換、條數三邊一樣才逐欄併。
  沒基準的舊存檔第一次只建基準不改值；匯出字串帶著基準。**不會自動跟的**：PRESERVE 裡的路徑（含樣式自己帶的 anchor／STYLE_FORCE／frame.x）、
  沒套過樣式（style 為 nil）的舊玩家——這兩種改了仍要手寫遷移。⚠ 以後改樣式數字＝所有沒動過那格的人都會變，沒有「故意不跟」的開關。
  **版本簽章**：設定檔記 `p.styleSig`（插件版本＋DB 版本），沒變而且每個套過樣式的單位都有基準就整段跳過（啟用設定檔離線量 9ms→0.6ms）；版本號沒 bump 期間改樣式要等 bump 那次登入才跟，開發時用 `/muf rebase` 強制。`Styles.Fresh` 自帶基準。`/muf debug` 印「樣式跟上的格數」。測試 `Tests/Rebase_test.lua`。存檔每份設定檔約多 37KB。**未實機**。
- 樣式＝一包設定值，不是活的底層。（**2026-12-04 拆檔**：`Core/Styles.lua` 只留檔頭／PRESERVE／小工具／精簡條／頭像卡／共用收尾；各款 builder 在 `Core/Styles/`（Basic／Layout／Ink／Shape／Craft／Ow），選項、小號版、首領收尾、施法條排法、`BUILDERS`、`Build`／`Compose`／`ApplyMany` 在 `Core/Styles/Assemble.lua`。跨檔共用的原 file-local 掛在內部表 `Styles.Kit`，各檔開頭 `local X = Kit.X`。每支 main chunk local ≤ 97，200 上限不再是問題；新樣式開新檔或加進同家族那支，再到 Assemble 的 BUILDERS 接線。）原 `Core/Styles.lua`：`Build`（classic 就是 BuildDefaults）、`PRESERVE` 保留清單（唯一一張表）、`Compose`、`ApplyMany`／`Undo`（快照一層、只在記憶體）。支援 player／target／focus／pet／party（寵物 2026-11-30 加入，使用者要求；精簡條 120×27 同專注目標那一級、施法條蓋在框上，頭像卡 160×36 頭像在左——尺寸是我定的、未實機；永恆版快樂度表情的開關與 showWhen 進 PRESERVE）。**樣式可以自帶 `frame.anchor`**（`STYLE_ANCHOR[單位][樣式]`，2026-11-30）：頭像卡的寵物框貼玩家框左側（`LEFT`、x -10、y -4；寵物卡寬 160 照經典座標會蓋到玩家頭像，使用者回報）。anchor 在 PRESERVE 裡，但存檔的 anchor 還等於它目前樣式帶的那份（沒拖過、沒關）時不保留、換成新樣式自己的——`CopyPreserved(dst, src, unitKey, dstStyle)` 後兩個參數就是為這個。沒遷移：已套頭像卡的舊存檔要重套一次才會貼上去；試穿中拖寵物孿生寫的是存檔 frame.x/y，孿生不會動（套用後才拖得動）。同日 DB v28：寵物增益列離框底 1 → 4（層數頂緣高出圖示 4；值閘 `y == -(框高+1)`，三種樣式通吃）。
- 試穿：`Preview.SetOverride(unitKey, tbl, tag)` 讓孿生的 `uf.db` 指到臨時表；重指 uf.db 一律走 `TwinDB`。試穿中拖曳寫回存檔。
- 套用後寫 `udb.style`（不進預設值）。`BuildElements` 多一條：設定表裡沒有、框上卻建過的元件要收掉（專注目標的頭像卡借了頭像元件）。
- 使用者定案：樣式不改顏色方式；頭像卡在玩家與目標鏡像。我的決定（使用者未確認）：專注目標精簡條維持 120 寬、頭像卡 200×44；套用範圍只有「這個單位／四個支援的單位」。
- 設定頁按鈕用自己的 key `Apply style`（共用層的 `Apply` 在 zhTW 是「執行」）。

**設定視窗寬 728**（2026-11-28，原 700）：單位分頁左欄加寬 28 讓「目標的目標的目標」一行放得下，表單區 520 不變。

**隊伍框直排步距自動算**（2026-11-28，使用者指定）：`frame.autoSpacing`＋`ns.AutoStackStep`＝框與血條／能量條的範圍＋**有開的**增益／減益列＋`frame.stackGap`（設定頁的「間距」，預設 4，代表剩下的空隙）。`frame.spacing` 對隊伍框只剩備用。預設 Y 180。

**「某某的目標」不提供驅散類型邊框**（2026-11-28，使用者定案，DB v24）：戰鬥中不能對光環容器 Hide/Show ⇒ 換目標後重掃不了、邊框停在上一個目標。`ns.INDIRECT_UNIT_KEYS` 六個單位在 `DispelHighlight` 的 `IsOn` 一律回 false、設定頁不出那一節、v24 把存檔寫成關。同一個限制也影響這些框的增益／減益列（未處理）。
**Ping 標記**見 [[wow-ping-unit-detection]]（`global.pingFlash`，一般分頁）。

**玩家框底下那一疊跟隨與遞補**（2026-11-29，DB v25，使用者定案；未實機）：魔力小條／資源條／召喚物各有 `follow`＝`mpbar`（預設）｜`hpbar`｜`frame`｜`none`。左緣與寬度由 `ns.FollowSpan(udb, follow)` 從目標算（目標停用依序退回能量條→血條→框）；`none` 才用元件自己的 x／寬度（數字一直留著——使用者提過「0 代表 auto」，我建議不用魔術值、改用明確選項，他同意）。召喚物只對齊左緣、圖示大小不跟，編輯模式拖過就改成 `none`。遞補 `ns.StackShift`：上面那樣沒顯示就往上補它的 y，只有 follow 不是 none 而且「被補的位置在自己上面」才補；觸發點是魔力小條顯示切換、資源條列數變動、`ApplySettings("player")`（`ns.RestackBelow`，資源條受保護時延到脫戰）。v25：x＝8 且寬 200（召喚物只看 x）→ `mpbar`，改過的 → `none`。**同日使用者改定：沒有魔力小條時資源條與召喚物都不動**（多數職業平常就沒有魔力小條，補位等於把資源條往上搬 8）。遞補只剩一種：資源條不在時召喚物補到資源條的位置；`StackShift` 對 classpower 一律 0。

**那一疊的 Y 也從對齊目標起算**（2026-11-30，DB v26；v25 已發佈所以另開）：`ns.FollowSpan` 第三個回傳值＝目標底邊相對框底的位移（經典能量條凸出 8 ⇒ −8，精簡條／頭像卡 0），元件的 y 從那裡往下算；`none` 才從框底。新預設：魔力小條 2、資源條 −6、召喚物 −17（經典落點仍是 −6／−14／−25）。起因是使用者回報精簡條／頭像卡的資源條離能量條太遠（同一個 y 多出 8）。v26：對齊中的元件，y 還是舊預設就換新預設，自己調過的扣掉當下目標底邊位移保畫面。

**文字一律單行、名字自動縮字**（2026-11-30，使用者回報頭像卡目標名字折成兩行；未實機）：`Elements/Texts.lua` 的文字框以前 `SetNonSpaceWrap(true)`、框夠高就折行，改成 `SetWordWrap(false)`（放不下引擎截斷加…）。含 `[name]`／`[firstname]`／`[fullname]`／`[surname]` 的條目先縮字級（最多到 70%、不低於 8）再截斷；量寬用獨立量尺（畫面上那顆寫過秘密字串後量寬永遠是秘密），**秘密名字不縮、直接截斷**。使用者的要求：MUF 盡量全部顯示、真的不行才 …；Tooltip 一律全部顯示（面板本來就照名字量寬、超過 MAX_W 才折行不截斷（MAX_W 同日使用者指定 440→480），只有身分受限單位的秘密名字是單行截斷）。

**寵物框也能貼在玩家框上**（2026-11-30，DB v29——v28 被同一天另一個 session 的「寵物增益列間距」用掉；那個 session 同時做了頭像卡自帶的 `STYLE_ANCHOR`，我這邊改成「樣式沒列的就用預設值那份錨定」，沒動過的預設貼法換樣式時跟著樣式走；使用者問「寵物錨定怎麼沒有選項」；未實機）：`ANCHOR_PAIRS` 加 `pet → player`，預設換算結果是 LEFT、x −10、y 0。v23 與 v28 共用 `MigrateAnchors(profile, hostOf)`。鏈變成 寵物的目標 → 寵物 → 玩家。

**錨定重做：每個單位都能選目標＋雙九宮格**（2026-11-30，DB v30，Opus 實作、我驗收；離線數學驗證過、**未實機**）：`frame.anchor = { on, to, point, relPoint, x, y }`（`side` 拿掉，v30 無損轉換；`DB.AnchorPoints` 對沒遷移到的舊表有退路）。不錨定時多了 `frame.point／relPoint`（預設 CENTER）＝框的哪一點貼畫面的哪一點。設定頁「錨定到」下拉（無（畫面）＋其他單位；多格只能貼多格；排除成環）。**使用者定案的位置規則**：切換目標、「無」時改九宮格 → 換算、畫面位置不變；錨在單位上時改九宮格 → 位移不動、框貼過去（同 MCDM）。換算一律用 `ns.UnitScreenRect` 純算、不讀即時幾何。寵物預設與三種樣式一律 `DB.PET_ANCHOR`（RIGHT→LEFT、−10、0，自動垂直置中）。雙九宮格是共用層選用模組 `MiliUIWidgets/AnchorPicker.lua`（`W.CreateAnchorPicker`，零語系 key、文字全由呼叫端給；使用者選的「B2」版面：兩格等大＋真名標題＋結果示意圖＋一句話，自己職業色、目標灰），MUF 與 MCDM 都帶（MCDM 的錨定視窗同日換掉舊的疊合雙九宮格，`Options/AnchorWindow.lua` 的 `GridRow`；示意圖尺寸讀容器／目標框現在的大小，讀不到給預設；未實機）。

**MCDM 選「無」也能貼畫面**（2026-11-30，Opus 實作、我驗收；未實機）：錨定視窗不錨定時照樣出選擇器，右格讀寫 `pos.point`（改的時候 `EM.RepointPos` 換算、畫面位置不變、偏移留兩位小數），**左格鎖住只顯示**（`selfLocked`，共用控件的新 opt；那個點是排列方向決定的 `ns.Bars.AnchorPoint`，我的決定、使用者沒反對）。新檔沒載入（沒重開遊戲）時那一列顯示黃字而不是整張表單壞掉——當天使用者就踩到一次（兩張表單疊在一起的截圖，重開就好）。測試 `Tests/AnchorWindow_test.lua`。

**樣式從三款變十款**（2026-11-30，使用者從十三款 HTML 草稿裡挑的；**全部未實機**，尺寸是我定的）：加了名條 `nameline`／橫幅頭像 `banner`／雙條 `twin`／徽章 `badge`／大數字 `bignum`／厚條 `block`／對戰 `versus`。共用收尾 `BigTail`／`PartyTail`（施法條、光環、小圖示照精簡條的規則，只代框高與「條那一欄」）。設定頁樣式卡改成每列三張往下換列。同日再改（使用者嫌十張卡在表單裡太佔空間，四案裡選「一列＋彈出樣式庫」）：表單只剩一列（目前樣式小示意圖＋名字／「自訂」＋「更換樣式」「復原上一次」），卡片、套用範圍、「套用樣式」與灰字說明搬進獨立視窗 `MiliUIUF_StyleGallery`（UIParent、strata FULLSCREEN、不開 toplevel、貼設定視窗空位多的那一邊）；樣式庫一關就脫掉試穿，表單那一列的按鈕 OnHide 就收樣式庫；**未實機**。
- **樣式可以自帶填充方向** `STYLE_FILL[單位][樣式]`（對戰的玩家框血條／能量條 `rtl`，血量往畫面中央扣）：`fillDirection` 在 PRESERVE 裡，所以 `CopyPreserved` 比照 anchor 的做法——新樣式自己帶方向就用它的；存檔還等於上一個樣式帶的方向就還原，玩家自己改的才留。
- **對戰套用時問要不要搬位置**（使用者指定：選是才搬；2026-12-01 起併進下面的套用選項彈窗，預設「留在原位」）。搬＝玩家／目標 `point = relPoint = "TOP"`、x ＝ ∓(半個框寬×縮放＋8)、y −48、錨定關掉。對戰只有玩家與目標是長條，專注／寵物／隊伍用精簡條；名字在條**上方**（放下面會被玩家框底下那疊資源條壓到）。
- **套用選項彈窗**（2026-12-01 使用者要求：「OW 的兩套設定，入口是同一個，套用時再讓玩家挑選」，以後還要加施法條樣式這類）：`Styles.OPTIONS[樣式] = { { key, label, desc, default, choices = { { value, label, desc } }, units, apply } }`。builder 簽章 `function(u, unitKey, choices)`，choices 一律先過 `Styles.ResolveChoices`（每個 key 都有合法值）；`Styles.Build／Compose(unitKey, id, choices)`、`ApplyMany(keys, id, { choices })`；MiniBuild 的主框用同一份 choices。沒有 apply 的選項存進 `udb.styleOpts`（不進預設值，跟 udb.style 一樣），apply 是套用當下的動作（對戰搬位置）、不存、不記。`Styles.OptionsFor(id, keys)` 照 units 過濾（搬位置只在範圍有玩家／目標時問）；有東西要問樣式庫的「套用樣式」就跳 `BuildOptionsPopup`（Options/StylePicker.lua：標題＝樣式名、每節白字小標＋一排按鈕選中 primary＋灰字說明、底部套用 primary／取消 normal、Esc＝取消；會改長相的選項一按就換預覽孿生的試穿；挑過的記在 lastChoices 只活在這次登入）。表單那一列：名字後面灰字接變體名、小示意圖照 styleOpts 畫。樣式卡示意圖畫預設那個變體。離線測試 17 項（OptionsFor／ResolveChoices／ApplyMany／MiniBuild 傳遞）；**彈窗未實機**。
- **每款共用的「施法條」選項**（2026-12-01 使用者定案）：`Styles.CASTBAR_OPTION` 由 `Styles.OptionList(id)` 接在每款自己的選項後面（OptionsFor／ResolveChoices／ChoiceSummary／彈窗都走 OptionList，別再直接讀 `Styles.OPTIONS[id]`）。三個值 `separate` 不重疊／`overlap` 重疊／`hidden` 不顯示（值進存檔，別改名）；問的單位＝有施法條的六種（玩家、目標、專注、寵物、隊伍、首領）。
  - **沒有預設值**：沒給＝nil＝每個單位照樣式原本的排法（`Styles.CastbarNatural`：施法條矩形跟框有交集＝重疊）⇒ regress 不變、不用遷移；選的跟原本一樣也不動。
  - **反灰**（`allow`＝`Styles.CastbarModes`）：「重疊」在首領（一直在施法，蓋框擋名字）與膠囊／水彩／頭像牌（使用者特地把施法條搬離血條；頭像牌只有 56 寬）不能用；這次套用範圍裡**全部**單位都不能用才反灰，部分不能用的那些單位照原本排法。
  - **不重疊**＝`Styles.FloatCastbar`：浮在框頂上方、條那一欄寬、長相照抄血條（pips→slant、pill→RoundCastbar）；角落小圖示（隊長、狀態、觀察鈕）讓位靠 `Styles.ClearCorners`（膠囊／水彩的目標原本的施法條也走它）、團標搬框外遠端、減益列往上（縫至少 2、不低於原 y）、隊伍格距＋`AutoStackStep`、寵物的目標往上抬（`Styles.CastbarAnchor`，StyleAnchor 也問它）。專注的**重疊**＝`Styles.OverlapCastbar`（條那一欄，不到 14 高就蓋到框頂；跨在頂邊上超過 2 的名牌（掛牌）一起蓋到名牌頂；法術名寬不到 30（名冊、徽章）就撐到整個框寬，2026-12-02）。專注／首領的不重疊＝原樣。
  - **開關只在玩家親手點過施法條那一題才動**：點過 ⇒ 不顯示＝關、重疊／不重疊＝開（`Compose(…, castbarTouched)` 在表上掛 `u.castbarForce`，CopyPreserved 最後套、Preview.Rebuild 也吃得到，ApplyMany 寫存檔前拿掉）；接受預選或卡片試穿都不動開關。理由：預選只看開彈窗那個單位，「全部套用」會把預設關的隊伍施法條順手打開。「不顯示」不存進 styleOpts（事實是開關本身）；預選：開彈窗的單位施法條關著⇒不顯示，否則存過的、再不然原本的樣子。灰字摘要的「不顯示」只在預設是開的單位才列。灰字摘要在設定頁「目前樣式」那一列是名字**底下自己一行**（fontSmall；接在名字後面時德文／法文會被截斷）。
  - 施法條從關變開：`ns.ApplySettings` 對玩家／寵物補叫一次 `ns.HideBlizzardFrames()`（以前要 /reload 暴雪那條才藏）。
  - 出圖：`preview.sh 'slant:castbar=separate,ow:variant=panel+castbar=separate' <out> --casting`。離線測試 203 項、碰撞檢查 2031 項（腳本在當天 session 暫存區，沒進 repo）；**全部未實機**。
- 還沒做、使用者也選了的第二批（各要先加一個新功能）：頁籤（文字底板）、名冊（名字欄底板）、面板（框的底板與邊框）、刻度條（血條刻度線）、頭像方塊（隊伍橫排）。中軸直條（直式長條）使用者沒選。
- 名條／徽章／大數字的血量數字掛在 `hpbar.texts`、y 給正值浮在條的上方（跟經典專注目標框同一招）。

**樣式涵蓋全部十二種單位框**（2026-11-30，使用者要求「更統一」；未實機）：`Styles.UNITS` 加了目標的目標／目標的目標的目標／專注的目標／寵物的目標／隊伍的目標／首領／首領的目標，設定頁每個單位都有「樣式」那一節，範圍下拉只剩「只套用這個單位／套用到全部單位」（使用者指定的兩個選項）。
- 六種「某某的目標」走 `MiniBuild`：沒有頭像與施法條、寬度維持各自經典的寬。**使用者定的設計標準（2026-11-30 實機回報隊伍的目標條沒對齊）：高度與血條／能量條的位置照抄主框**——`MINI_HOST`（目標的目標與目標的目標的目標→目標、專注的目標→專注、寵物的目標→寵物、隊伍的目標→隊伍、首領的目標→首領），直接 `Styles.Build(主框, 同一款樣式)` 讀它的 hp／mp 的 y 與高，新樣式不必另外寫小號版本。主框血條上方有一行就把名字放那一行最底下 14 高，沒有就壓在條裡。
- 首領照該樣式「目標側」的排法（`TARGET_SIDE.boss`，寬 200）再過 `BossFix`：施法條放框**下方**（首領一直在施法，蓋框會擋名字）、減益在框上方右對齊、增益與團標在框左邊外側、格距＝框高＋43。

**第二批五款與三個新功能**（2026-11-30，同一天；**全部未實機**）：頁籤 `tab`／名冊 `roster`／頭像方塊 `token`／面板 `panel`／刻度條 `segmented`，共十五款。
- **文字底板**：文字條目多 `box`（半透明黑底＋1px 邊）、`boxAccent`（邊用自己職業色）、`boxAlpha`、`boxPadL`（左邊多讓，給壓在底板左端的小圖示）；`Elements/Texts.lua` 的 BuildOne，字左右內縮 3、FitName 的可用寬要扣。底板跟文字同層（覆蓋層），只能放在不壓條的位置。頁籤的名牌、名冊的名字欄都是它。
- **框的底板** `frame.panel`／`frame.panelAlpha`（`ns.ApplyPanel`，在 `BuildElements` 開頭叫，真實框與預覽孿生都走到）：層級 0，所以開底板的樣式要把能量條 `level` 墊到 2。邊色＝`ns.AccentColor()`（自己職業色）。
- **血條刻度線** `hpbar.ticks`＝切成幾格（0 不畫），固定位置的 1px 線、不碰秘密值，層級同邊框。
- 三個都有設定頁選項（文字條目兩個勾選、框架分頁「底板」一節、血條「刻度線」滑桿），都不在 PRESERVE（是長相）。
- **`STYLE_FILL` 併成通用的 `STYLE_FORCE`**（樣式自帶、平常在保留清單裡的欄位，路徑＋值）：對戰玩家框的填充方向、頭像方塊隊伍的 `growth = "RIGHT"`／`hSpacing = 8`。隊伍橫排本來就支援（`frame.growth`），我先前跟使用者說要加新功能是錯的。
- 頭像方塊：名字在牌的**上方**（下面是玩家的資源條）、施法條是浮在牌上方的寬細條、首領框改用徽章的排法、隊伍的目標貼在每格正下方（`STYLE_ANCHOR.partytarget.token`）而且不照主框高（`TOKEN_PT_HOST`）。

**框外側圖示的位置規則**（2026-11-30，使用者實機回報兩次；`Core/Styles.lua` 的 `OuterIcons`）：目標框右邊外側不能放東西（目標的目標貼在右緣外 10，觀察按鈕 25 寬放那裡整顆壓上去）、玩家框左邊外側不能放東西（寵物框貼在左緣外 10）。觀察按鈕放目標框**左邊**外側垂直置中，頭像在右端的樣式浮在頭像右上角（只凸出 5）；PvP 玩家放右邊外側、目標放左邊外側（排在觀察按鈕外面）；對戰兩框朝中央只隔 16，PvP 放頭像正上方。「某某的目標」的團標放框**右邊外側**（放框頂正中會壓到條上方那一行的名字）。新樣式一律走 `OuterIcons`，不要各寫各的。
- **觀察按鈕得放左邊外側的樣式一律預設關**（2026-11-30 使用者定案：「想要讓玩家自己開」）：`STYLE_FORCE.target[樣式]` 帶 `inspect.enabled = false`，頭像卡／徽章／對戰（按鈕浮在右端頭像角上）照常開。玩家自己打開的換樣式會留著，重新套用同一款回到關。

**第三批三款**（2026-11-30，使用者看過 HTML 草稿後說三款都做；**未實機**，共十八款）：刊頭 `masthead`（名字 16 號、血條是底線、百分比小籤＝血條文字的 box）／儀表 `gauge`（面板＋方形讀數窗＋十格刻度；讀數窗 32 寬放不下「100%」所以數字不帶 %；窄框沒有讀數窗、直接用面板的窄框排法）／掛牌 `plaque`（橫幅頭像＋凸出框外的名牌＋壓著血條邊的黑邊小籤；框上方的減益列與玩家的狀態／隊長圖示都要讓開名牌）。**樣式庫的卡片順序是使用者排的**（`Styles.LIST`）：第一列經典／精簡條／頭像卡，第二列刊頭／儀表／掛牌，第三列從大數字起。`MiniBuild` 的面板內距改取條兩側留白較小的那邊（儀表的條欄一側讓給讀數窗）。
- 設定頁樣式那一節的「更換樣式／復原上一次」在名字的**下一列靠左**（使用者指定）；那一節的版面（一列＋彈出樣式庫）是同一天另一個 session 做的。
- **有底板的框，東西不能黏在面板邊框上**（2026-11-30 實機回報兩處）：(1) `ns.FollowSpan` 對 `frame.panel` 的框把 Y 起算點壓到「面板底邊再往下 4」——條收在面板裡，照條底起算的話魔力小條落在內距裡貼著邊框；(2) 文字那一行的上緣離面板頂一律 3（窄框原本只留 1），`MiniBuild` 同規則。文字底板的內距可用 `boxPad` 改，置中的數字小籤給 0（儀表讀數窗 32 寬內縮後「100」被截成「1…」）。
- **樣式庫視窗的套用行為**（2026-11-30 使用者指定）：按「套用樣式」**不關視窗**（表單會在下一幀重建、舊那一列的 OnHide 會叫 `CloseGallery(unitKey)`，所以套用後 0.5 秒內不收）；沒在試穿但範圍選「套用到全部單位」時按鈕也要亮＝把這個單位目前的樣式套到全部（`ApplyTarget`）。

## 施法條預設不重疊（2026-12-04 使用者定案）

- `Styles.CASTBAR_DEFAULT = "separate"`：彈窗預選（關著 ⇒ 不顯示 → 存過的 → **不重疊** → 原本的樣子）、樣式庫點卡片試穿（`InitialChoices` 的退路）、全新設定檔的種子（`Styles.Fresh`／`DB.BuildFresh`：經典＋不重疊，`style`／`styleOpts` 照 ApplyMany 寫）。
- **不遷移**（使用者明講）：`ResolveChoices` 對施法條照舊沒有 default、`BuildDefaults` 不動 ⇒ 已套用的存檔與 regress 一筆不變。要改這個預設別去動那兩處。
- 第一次安裝、從預設值新增設定檔、全部恢復預設、單位恢復預設都走 `DB.BuildFresh`。表單那一列的灰字改成「實際排法不是不重疊才列」。
- **隊伍框增益列預設（2026-12-04，DB v40，使用者定案＋同意遷移）**：開、過濾「全部」、只看自己放的（以前關＋重大減傷）；減益列本來就開。v40 值閘：enabled==false＋filterMode=="bigdef"＋onlyMine==nil 才整組換；動過的只把 onlyMine 明寫成 false（它是這版才有預設值的鍵，不寫會被 MergeDefaults 補成 true）。未實機。
- **全新預設樣式＝鬥陣特攻（六角頭像）ow2＋施法條不重疊（2026-12-05，DB v41，使用者定案＋要求遷移）**：`Styles.FRESH_STYLE`（`Styles.Fresh` 用它；
  `BuildDefaults` 仍是經典版面＝每款樣式的底）。v41 → `Styles.AdoptFresh(units)`（Core/Styles/Assemble.lua）：**還是原廠經典**的舊設定檔整份換過去。
  判定（使用者選「只看長相」）：每個樣式管的單位去掉 PRESERVE 路徑後，存檔有的每一格都等於經典原樣（預設值／經典＋不重疊／存檔自己的 styleOpts 三份都算，
  缺鍵不算改過）；**整份一起判**，任一單位改過或套著別款就整份不動。換法同手動套用（Build＋CopyPreserved），存檔缺的單位一起補成新樣式。
  測試在 Migration_test 第 7 節；全新設定檔那組「步驟不動全新安裝」只查 v41 之後的步驟（`FRESH_SINCE`）。未實機。
