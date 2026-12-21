---
name: project-miliui-damagemeters
description: 自製傷害統計 MiliUI_DamageMeters —— 走 C_DamageMeter 渲染器路線，架構決策、標題列按鈕看板與發佈、遷移鏈（DB v5）、踩過的點、除錯分頁、預覽模式
metadata: 
  node_type: memory
  type: project
  originSessionId: bc14d1ba-6f88-47b5-925d-02454b87ba76
  modified: 2026-11-01T13:54:55.631Z
---

`AddOns/MiliUI_DamageMeters/`（2026-08-24 建立，2026-10-14 TOC 1.2.0）。SavedVariables=`MiliUI_DamageMeters_DB`，
指令 `/mdm`（`/mdm debug`、`/mdm resetall`），NAMESPACE=`MiliUIDM`，`ns.DB_VERSION = 5`。
本體約 1 萬行／440KB（不含 Libs）。

**設計哲學整包抄 `tmp/EUIStandaloneDamageMeters`**，通則寫在
[[wow-damagemeter-c-api-design]]（不解析戰鬥記錄、固定 bar 池、cacheKey、每列備忘、
可視剔除、分段判定的髒事件、秘密值紀律）。**動這支之前先看那份筆記。**

## 檔案分工

```
Core/     Init（啟動＋HAS_API 客戶端閘＋DB_VERSION）/ Media（字型、材質、職業色）/ DB（預設值＋遷移鏈）
Meter/    Data（C_DamageMeter 包裝＋秘密值守衛＋數字格式＋專精對照／圖示）
          ItemLevel（裝等：自己 GetAverageItemLevel、隊友觀察快取）  Card（頭像卡片）
          Combat（戰鬥狀態機＋共用 ticker＋假死逐筆判定）  Menu（視窗內選單）
          Window（視窗工廠）  Rows（熱路徑繪製）  Breakdown  Tooltip  Home
          Builtin（暴雪內建統計的唯一出口）  Move（拖曳／縮放／磁吸／編輯模式）
          Manager（視窗池、統一套用、選單內容、DAMAGE_METER_* 事件）
          Debug（/mdm debug 的位置診斷報告）  Publish（發佈到聊天）  AutoReset（進新副本自動重置）
Options/  Panel ＋ 七個分頁（一般／長條／文字／視窗／各視窗／設定檔／關於）
          ＋ 隱藏的「除錯」分頁（Tab_Debug，/mdm debug 後才出現）＋ ButtonBoard ＋ Specs（下拉清單）
Api.lua   /mdm、插件選單、MiliUI_MenuEntries（ESC 選單項目，往全域表塞不呼叫本體）
```

專精圖示／頭像卡片／裝等那一批見 [[project-mdm-spec-icons]]。

## 七個跟 EUI 不一樣的決定（都是刻意的）

1. **拆函式，不要頂 upvalue 天花板。** EUI 的 `CreateDMWindow` 是單一 2300 行函式，
   已經撞到 Lua 5.1 的 60 upvalue 上限，所以它到處在把 helper 從 `ns` 繞回來拿。
   這裡工廠只建 `W`（frame 樹＋池），繪製／拖曳／展開／首頁都是模組層級函式、`W` 當第一參數。
2. **視窗池化，不做 Destroy。** frame 在 WoW 刪不掉（[[wow-frame-lifecycle-costs]]），
   EUI 的 Destroy 是 Hide + SetParent(nil)，視窗數 3→1→3 來回調就留一堆孤兒。
   這裡 `_pool[idx]` 建一次，數量只決定「顯示到第幾個」（上限 `DB.MAX_WINDOWS = 10`）。
3. **unlock mode → 編輯模式覆蓋層。** EUI 為了自家的解鎖模式寫了 12871 行；
   這裡走 `EditModeSystemSelectionTemplate`（[[wow-editmode-draggable]] 技能），
   外加標題列直接拖曳。
4. **位置存 TOPLEFT 位移，不是編輯模式技能推薦的 CENTER 位移。**
   這是可縮放視窗——錨 CENTER 從右下角拉大會讓整個框往左上漂。
   **`Move.ApplyPosition` 只做型別檢查、不夾邊、不寫回 wdb**（2026-10-12 之前會照 UIParent
   尺寸夾回來再存，右下角的視窗每次登入都跑掉，根因與通則見 [[wow-login-screen-size-not-final]]）；
   留在畫面內是 `frame:SetClampedToScreen(true)` 的事。
5. **磁吸做成設定**（使用者要求）：`style.snapEnabled` ＋ 每視窗 `snapDisabled`（右鍵選單）。
   而且 **X/Y 兩軸都吸**，EUI 只吸 X 軸與寬高。拖曳自己算游標位移不用 `StartMoving`，
   因為磁吸要在拖的當下就吸住。
6. **標題職業色**（使用者要求）：`hdrTextUseClassColor` 預設開，用玩家自己的職業色
   ＝ `Media.Accent()` ＝ MiliUIWidgets 的 `Env.Accent()`，整包同一個來源。關掉走自訂色。
7. **細線樣式，而且是預設**（使用者要求）：`style.barStyle` = `line-bottom`（預設）／
   `line-top`／`fill`。細線**不是把填滿條變矮**，是另外一條 1~6px 的 StatusBar
   （`Win.ApplyBarStyle` 回傳「實際要餵值的那條」，呼叫端存 `bar._target`）。
   兩個關鍵：
   - 填滿條要留著當圖示與文字的容器 → 隱藏它要用 `SetStatusBarColor(0,0,0,0)`，
     **不能用 `SetAlpha(0)`**（那會連子物件一起隱形）。
   - 兩條都是 StatusBar，長度由引擎用同一套 min/max/value 算 → 不必去量填滿條的寬度，
     而那個寬度在秘密值下本來就量不得。
   副作用（好的）：細線模式下填滿條從來沒收過秘密值 → 它與掛在它身上的圖示／文字層
   幾何都是乾淨的。
   預設字級同時改成 12 ＋ `fontOutline = "OUTLINE"`（描邊 2026-10-03 起全套組五選一，含單色描邊）。

## 資產

- **材質 `miliui_satin.png` 是套組自製的 MiliUI Satin**（[[project-miliui-satin-texture]]，2026-10-16 取代 TukTex；五支插件各一份、md5 相同），
  預設 token `"satin"`（舊 `"tuktex"` 當別名、v6 值閘遷移），LSM 註冊名同樣是 `"MiliUI Satin"`。**不要指到 UnitFrames 的路徑**——插件是單體發佈的，
  玩家可能只裝這一支。同名註冊誰先載入誰成功，另一邊靜默失敗，但兩邊解析都走自己的
  `M.TEXTURES`，不受影響。做法見 [[project-miliui-widgets-vendor]] 的同一套邏輯。
- **標題列八款圖示是 Pillow 畫的**，腳本在 `miliui-damagemeter-icons` 技能。
  第一版用暴雪的 `Interface\Buttons\*`，使用者回報「好糊」——那些是 16~32px 的舊素材，
  而且六張來自三個不同年代，湊一排像雜牌軍。**也不要改用 atlas**（消失時是靜默失敗）。
- 40 張米利風格專精圖示在 `Media/Spec/`，見 [[project-mdm-spec-icons]]。

## 踩過 / 差點踩到的點

- **`{ [Enum.X.Y] = ... }` 在舊客戶端是載入時硬錯**（table index is nil）。
  類型名稱／圖示／排序三張表改成逐筆檢查再塞。
- **`header` 必須是 Button 不是 Frame**：右鍵選單走 `OnClick`，那是 Button 才有的腳本。
- **`Win.MakeBar` 建立時就要給字型**：沒有字型物件的 FontString 一 `SetText` 就丟錯，
  而不是每條路徑都會經過 `RelayoutBar`（展開頁的名次欄就不會）。
- **新檔案少一行 `local issecret = ns.Secret.IsSecret`，CI 抓不到**（a19103de1，`Meter/ItemLevel.lua`
  照 Data.lua 的寫法呼叫 `issecret(v)`，整檔沒宣告 → 滑過列與觀察回來時「attempt to call a nil value」）。
  `check_lua.py` 只掃**全域寫入**（SETTABUP），呼叫一個不存在的全域是**讀取**，靜態檢查放行。
  新開檔案時用 [[wow-luac-global-scan]] 的 `globals_read` 跟同插件既有檔比對一次，多出來的名字一眼就看得出。
- **選單裡的開關項目要「原地重畫」**：直接再呼叫 `Menu.Show` 會撞上「同一顆再按一次＝關閉」
  而把選單關掉。加了 `keepAnchor` 參數，並記住上次解出來的錨點。
- **`Move.UpdateEditState` 在開檔時就可能被呼叫**（編輯模式已經開著），
  而 `Manager.lua` 在 TOC 排在 `Move.lua` 之後 → 要 guard `if not ns.Windows then return end`。
- **標題不要放進每秒的刷新迴圈**：`FitTitle` 有一個 `GetStringWidth` 的截字迴圈。
  它只在切類型／切分段／改尺寸時會變，那三條路各自叫一次就好。
- **首頁蓋著的時候不要畫長條**（`Rows.Render` 的 `painting` 閘）：首頁自己就要為八種類型
  各問一次 API，是最貴的一頁。
- **細線與填滿條都錨在 `bar.row`**，不是「線錨在填滿條上」（EUI 是後者）。
  填滿條的幾何在秘密值下是髒的，不要讓它往下傳染。
- **確認彈窗一進「關於」分頁就自己跳出來**：`W.CreateConfirmPopup` 建完沒有 `Hide()`，
  而 `W.CreateFrame` 預設是顯示的。修在共用層，見 [[project-miliui-widgets-vendor]]。
- **`SetStatusBarTexture` 不會清掉 `SetStatusBarColor`。** 細線樣式把填滿條的頂點色
  設成 `(0,0,0,0)` 當隱形容器，換回實心時那個全透明**原封不動留著** —— 症狀是
  「選了實心填滿沒反應，要 /reload 才出現」（reload 後 bar 是全新建的，沒有殘留）。
  離開細線樣式時要 `SetStatusBarColor(1,1,1,1)` 把它救回來。EUI 的 `ClearThinLine`
  有一模一樣的註解，它也踩過。
- **外觀設定要在 `Win.ApplyStyle` 裡直接套，不能只交給繪製路徑。**
  `RelayoutBar` 只走「有資料而且在可視範圍內」的列 —— 改樣式的當下若沒有資料
  （剛登入、剛重置），就會留在舊樣式直到下一場戰鬥。
- **事件名稱猜錯 ＋ 被 pcall 吞掉。** 寫成 `COMBAT_SESSION_UPDATED`（漏了
  `DAMAGE_METER_` 前綴），`RegisterEvent` 拋錯被 pcall 吃掉 → 閒置時視窗永遠不更新，
  零徵兆。現在名稱照 EUI 抄，註冊失敗會記進 `ns.errors`（除錯分頁看得到）。
  **通則：包 pcall 可以，但不能讓失敗無聲。**
- **戰鬥中點別人的列會開出空白展開頁**：秘密 GUID 被 getter 拒收、錯誤被我們的 pcall
  吃掉。要在呼叫**之前**擋（只放行死亡與自己那一列），細節見
  [[wow-damagemeter-c-api-design]]。
- **拖曳／縮放進行中不能再 SetPoint / SetSize。** `Move.ApplyPosition` 與
  `Win.ApplyStyle` 都要看 `W._drag / W._resize` 早退，否則會跟逐幀的 SetPoint 打架
  （畫面上是視窗抽動）。EUI 也留了同一道守衛。
- **放字的列高／標題高不能寫死**（bd47e1561，NGA 回報）：滑過預覽的列高 16／標題 20、展開頁標題 18
  都是常數，玩家把字級調到 16 以上就溢出、上下兩列疊在一起。規則：**所有放文字的高度都從字級算**
  （`max(下限, 字級 + 6)`），展開頁標題再跟列高取大。主清單的列高是玩家設的 `barHeight`，
  次要檢視沒有那個設定可跟，就只能從字級算。
- **展開頁層級 `+45`**（c40d42dde）：`+30` 時實機看到第一名那列的字從標題列底下透出來，
  **原因未查明**（猜是拖曳／磁吸後層級被重排）；上限 `+50` 是視窗邊框，再高就蓋掉邊框。
- **語系稽核的兩個假警報**：類型名稱本來寫成 `L[D.TYPE_NAMES[t]]` 間接查表，
  被 `miliui-locale-audit` 報成「多餘 8 條」→ 改成在 `TYPE_DEFS` 就用字面字串查好。
  註解裡寫 `L["字面量"]` 也會被掃進去，別在註解裡寫這種形狀。

## 重置後第一場秒傷偏低：開打時再歸零一次（2026-11-24，**未實機驗證**）

NGA 回報：重置後第一場的秒傷只有該有的幾分之一（團本常見、鑰石幾乎沒有），脫戰一次後「目前」正常、
「總計」一直偏低。秒傷是暴雪 `amountPerSecond` 原樣顯示（內建統計也讀同一欄），**推測**暴雪的時長從重置
那一刻就起算，進本自動重置到第一波之間的空白全算進第一段。做法在 `Combat.lua` 的 `Rezero`：
脫戰時的重置記 `acc.rezeroPending`（全隊沒人在打才記、跨 /reload 不跨登入），下一次開打
（`BeginSegment` 或 UNIT_FLAGS 的隊友先開怪）再 `ResetAll` 一次。
沒驗證的兩件事：時長是不是真的從重置起算（木樁：脫戰重置、等一分鐘再打看計時器）、分段中途重置時鐘會不會歸零。
任一不成立就把這段拔掉重查。自己用總量除時長的路不通：團本戰鬥中是秘密值，不能除。

## `/mdm debug`：設定視窗的「除錯」分頁（2026-10-12）

下過一次指令才出現（`TABS` 裡 `hidden = true`）。`ns.DebugText()` 把每個視窗的**存檔座標 vs 實際錨點與矩形**、
UIParent 尺寸／縮放／錨點、暴雪內建統計視窗的位置、套組磁吸註冊表（`ns.Snap.bars`）、`ns.errors` 全印成文字，
玩家全選複製貼給作者。**「位置跑掉」類回報先要這份**——2026-10-12 右下角跑掉的根因就是從兩份報告反推出來的
（存檔座標剛好等於夾邊公式）。

## 第一次擺放：接手暴雪內建統計視窗的位置

**暴雪內建的傷害統計視窗叫 `DamageMeterSessionWindow1` ~ `3`**（12.0 起，最多三個）。
是從本機的 `DamageMeterTools` 插件挖出來的 —— 那支是專門增強內建統計的，
要找內建統計相關的框架名稱先翻它。

沒有存過位置時的順序：內建視窗的位置 → 左上角（邊距 16）。**不放畫面中央**
（統計視窗擺中間會壓到施法條與角色）。同編號接手就原地照抄，只接到第一個就錯開 24px。

兩個實作要點：
- `wdb.autoPlaced` 記號：接不到時設 true，代表「這位置是我們挑的、玩家還沒碰過」。
  登入 3 秒後 `Move.RetryAdoptBlizzardPosition()` 再試一次（內建視窗可能比我們晚建好），
  **清掉座標後照編號順序整組重跑 `PlaceInitial`**，不是各自算各自的。
  記號存在 SV，這次沒接到下次登入還會再試。玩家一拖曳／一動設定頁就清掉。
- **不去猜 `Blizzard_DamageMeter` 這個插件名**配 `ContinueOnAddOnLoaded` —— 猜錯是靜默
  失效。直接延遲看 `_G` 比較實在。
- 讀內建視窗的 `GetLeft/GetTop` 要過 `D.IsSecret`：它會把秘密值餵給自己的長條，
  幾何有被污染的可能，讀到秘密就當作沒有這個位置。

## 內建統計：登入就主動關掉（使用者拍板，不要改回去）

`Meter/Builtin.lua` 是跟暴雪內建統計互動的唯一出口。

**開關是 CVar `damageMeterEnabled`** —— 出處是 `Blizzard_DamageMeter/DamageMeter.lua` 的
`DAMAGE_METER_ENABLED_CVAR`（Gethe/wow-ui-source 查到），對應「選項 → 遊戲體驗強化 →
傷害量表 → 啟用傷害量表」。
⚠ **一度誤判成「沒有官方開關、只能碰 Edit Mode」**。設定面板那一層幾乎都是 CVar 撐的，
下這種結論之前先去 `Blizzard_<系統>` 的原始碼找 `*_CVAR` 常數。

**行為：只要插件開著，每次登入就把它關掉**（`style.disableBuiltinMeter`，預設開）。

> 我提過「不要靜默改玩家的設定」，**使用者明確否決並要求照做** ——
> 理由是「效能和版面乾淨是我的天條」，代價（一個可還原的 CVar）非常低。
> 這是他的決定，**不要再自作主張改成「只是藏起來」或「跳出來問」**。
> 中間做過的 `SetAlpha(0)` 化妝版已經整個移除。

四個實作約束：
- **借了要還。** 關掉時記 `db.builtinRestore = true`；玩家取消那個勾選就把 CVar 還原成 1。
  沒動過就不還（否則等於替他開了一個他本來就沒開的東西）。
- **順序是硬的：先接手位置、再關掉。** 關掉之後那三個視窗就不存在了，
  第一次擺放要接手的位置永遠讀不到（新角色最明顯）。所以：沒有視窗在等接手就當場關，
  有的話排在位置接手（登入後 3 秒）之後。
- **戰鬥中不動 CVar**（部分 CVar 在戰鬥鎖定時受保護），而且這件事一點都不急。
- **只在第一次真的關掉時講一句**，之後每次登入靜靜地關。免得玩家莫名其妙發現內建統計不見了。

## 智慧顯示（2026-08-26，取代 autoCurrentOnCombat）

每視窗 `wdb.smartDisplay`（預設開）：**戰鬥中看「目前」、脫戰看「總計」**。
zhTW 的 Current 譯名同時從「本場」改成「目前」（使用者點名：本場會被讀成「這個副本」）。

- 只在兩個戰鬥邊界動手：`BeginSegment` → SmartApply(true)、`FreezeCombat` →
  SmartApply(false)。**FreezeCombat 是五個戰鬥結束路徑的唯一匯流點**（呼叫端都有
  `_combatEndTime` 守衛），掛這裡每分段最多跑一次；要在讀完 Current 時長之後才切走。
- **切總計前緩衝 `SMART_OVERALL_DELAY` = 3 秒**（使用者要求）：打完立刻跳走的話
  最後一下的數字來不及看。緩衝期間畫面本來就是靜止的（ticker 已因 `_combatEndTime > 0`
  停掉、時長也凍結），所以零成本。守衛照抄 `ScheduleStopTicker`：**世代不符就整個放棄**
  （M+ 連拉最常見 —— BeginSegment 已切到「目前」，排隊中的切換再跑會在新戰鬥中途
  跳去總計），世代沒動但又活過來的路徑（隊友先開怪、死著重載）看
  `_inCombat / _needsFinalRefresh`。緩衝只在這條路徑上，`Windows.SmartApply` 本身
  仍是立即的（登入 / Rebuild 要當場擺對）—— **Manager 管「切成什麼」，Combat 管「何時」**。
- **滑鼠在任一視窗上就先不切總計**（2026-09-05，使用者要求）：緩衝 3 秒過後先看游標，
  在任何一個視窗的矩形內（`frame:IsMouseOver()`，涵蓋列／展開頁／子按鈕）就等，離開所有視窗
  那一刻才 `SmartApply(false)`。`Windows.SmartApplyWhenMouseLeaves(gen)`：0.2 秒輪詢、只在等待
  期間存在、世代守衛同 Combat 的緩衝（等的時候又開打就整個放棄）。判的是「任一視窗」不是各視窗
  各判 —— 幾個視窗看的是同一場。用輪詢不用 OnLeave 的理由同標題列圖示（子框搶焦點）。
- **團隊裡一路釘「目前」，不切總計**（使用者要求）：團隊的總計是跨好幾個首領的
  一整晚，看不出東西；兩次拉怪之間要看的一定是剛剛那場。五人本相反 —— 那裡的
  總計就是整趟副本（有進副本自動重置撐著）。判斷 `PinCurrent()` = `IsInRaid()`
  **且 instanceType 不是 pvp/arena** —— 戰場也是團隊隊伍，但那裡的總計＝整場戰場，
  正是收尾要看的數字。只在戰鬥邊界求值，所以「出了團隊還沒再打過」會停在目前，
  下一場結束自己修正（良性）。
- **豁免是無狀態的**：玩家正在看特定歷史分段（`curSessionID ~= nil`）就不干預；
  他切回目前／總計的那一刻 curSessionID 歸 nil，自然恢復 —— 不需要「被暫停」旗標。
  唯一例外：重新打開智慧顯示（`Windows.SetSmartDisplay` 的 force）連豁免都拿掉，規格如此。
- **不走 `Win.SetSegment`**（它會沿 syncSegments 傳播）：智慧切換是每個開了的視窗
  各自處理，避免「一個開智慧、一個只開連動」被拖著走。也不清 `_barCacheKey`
  （換分段是資料不是版面，一場戰鬥切兩次、清版面快取等於每場整批重排兩回）。
- 開關唯一入口 `Windows.SetSmartDisplay`：右鍵選單直接呼叫；設定頁的通用 toggle
  不知道 off→on 的轉變，所以 Tab_Each 的 ctx.set **特例了 smartDisplay 這一個 key**。
- 舊的 `autoCurrentOnCombat` 整個移除。它「失效」的原因：guard 是
  `if not W.curSessionID then return end` —— 只救「正在看歷史分段」的視窗，
  玩家最常見的 Overall（無 ID）反而完全不動。

## 顯示條件「戰鬥中」看 `C.IsEngaged()`，不看 `IsInCombat()`（2026-12-21）

`_inCombat` 是**統計**的狀態，拿來決定視窗顯不顯示會錯兩次：
- 它變 false 的路有好幾條（ticker 收尾、首領擊殺、PvP 賽末），大多不伴隨 `PLAYER_REGEN_ENABLED`，沒人重算顯示
  ⇒ 隊友比自己晚一秒以上脫戰，視窗就一直留到換區／隊伍變動／下一場。
- 自己先死、團隊還在打王時，5 秒保險絲會先把它收成 false ⇒ **只補一次重算是錯的修法**，視窗會在打王途中消失。

所以 Combat.lua 另外記 `_engaged`（這場我有參戰、還沒真的打完）：`BeginSegment` 起一條 1 秒輪詢，統計從哪條路收尾都由它放下來。
副本裡等全隊脫離，副本外自己收尾就收。隊友先開怪、自己沒進戰時不出現（維持原行為）。
測試 `Tests/CombatVisibility_test.lua`（兩種事件框先後都跑；`RegisterCallback` 用 pairs，順序不保證）。未實機。

起因是玩家 Xeptor 在 CurseForge 給的修改版（1.3.19 為底：職業色邊框、脫戰延遲隱藏、小地圖按鈕）。
使用者看過比對後決定**三項都不收**，只修這個 bug。

## 標題列：類型 ＋ 狀態標籤 ＋ 右側計時器（2026-09-15，使用者從提案裡選的）

`▮ 傷害輸出  總計 ▾ …… 1:23 [圖示]`。舊的 `總計 X`／`X`／`分段 - X` 三種格式、「目前」沒有字、
前綴跟類型同色同字重（讀成「總計傷害輸出」一個名字）→ 使用者覺得不直覺。

- **狀態一律寫出來**（目前／總計／歷史分段的名字＝首領名，秘密就退「分段 N」），放類型名**後面**，
  同色相往標題列底色混暗（k=0.55，滑過 1）。文字來源 `Win.SegmentLabel`，右鍵選單讀數共用。
- **狀態標籤可點**（`W.segBtn`）開分段選單——右側分段鈕預設滑過才出現，等於看不到。一樣可拖、右鍵開視窗選單。
- **計時器獨立貼右邊**（使用者否決跟狀態併在一起），圖示出現時退到圖示左邊；錨點在 `FitTitle` 裡設，
  寬度保留量「00:00」。有字／沒字切換才重排（`W._timerHasText`，不看會被分段更新清掉的 `_timerSec`）。
- 截斷順序：先砍狀態（至少留約三字寬），再砍類型名。
- **智慧顯示自動切換時狀態標籤亮一下**（`Win.PulseStatus`，只有 Combat 邊界 `SmartApply(_, true)` 會閃，
  登入／重建不閃）；滑過提示寫智慧顯示現在的規則（`Windows.SmartDisplayNote`）。
- 使用者**不要**「連動的一組只標一次」。

## 反轉顯示（每視窗 `wdb.reverse`，2026-08-28）

標題列移到底部、長條由下往上排、第一名貼著標題列。版面上**就只是垂直翻面一件事**，
所以不要在各處寫 if —— 全部收斂成 `Win.Orient(W)` 回傳的一組錨點常數
（`O.topL/topR` ＝ 標題列那一端，`O.botL/botR` ＝ 另一端，`O.v` ＝ 位移正負號）。
呼叫端寫 `O.topL` 而不是字面 `"TOPLEFT"`，翻面時語意自動跟著走。
⚠ 兩張表是模組層級常數不是現配的：`RelayoutBar` 是每 tick 每列都會過的路。

- **`Win.ApplyOrientation`** 重貼會翻面的框：`frame.bg`／`header`／`bottomBorder`
  （語意是「面向清單的那一邊」）／`viewport`／首頁與展開頁／縮放把手。
  每次 `ApplyStyle` 都跑，而且**一定要先 ClearAllPoints** —— SetPoint 是逐個錨點
  覆寫，不清的話舊方向那組會留著，兩組打架把框拉長。
- **邏輯捲動 `Rows.GetScroll/SetScroll`**：0 永遠是「看得到第一名」那端。反轉時
  第一名在 content 底部而 ScrollFrame 的 0 是頂部，所以原始值 = `scrollMax - 邏輯值`。
  有這層之後可視剔除／釘住自己那列／滾輪三處算式都不必分兩種寫法。
  `RecalcViewport` 要**先用舊 scrollMax 解出邏輯值、換完高度再用新的貼回去**，
  否則反轉時列數一變畫面就自己跳。
- **反轉時 content 高度至少要一個可視高**（`max(totalH, viewH)`）：content 的底邊
  就是第一名的位置，內容比視窗矮的話它會浮在半空中（ScrollFrame 把 content 貼頂端）。
  因此高度備忘 `_contentH` 存的是算完的值而不是 totalH（viewH 也是輸入）。
- **縮放把手要換到離標題列最遠的角**：留在右下角會整個壓在標題列右側那排圖示鈕上。
  貼圖同時上下鏡射（`SetTexCoord(0,1,1,0)`），不然箭頭方向跟拖的方向相反。
  反轉時拖的是上緣、該不動的是下緣 —— 框永遠錨 TOPLEFT，所以要自己把
  `wdb.y` 補上高度差，不然視窗會從標題列那端往下長出去。
- 展開頁與首頁**內部維持由上往下**：那是另一個檢視，不是主排行的延伸。
- 開關唯一入口 `Windows.SetReverse`（右鍵選單與設定頁都走它）：翻面同時動到框與
  每一列的錨點，要 `stickyPinned = false` ＋ `_barCacheKey/_stickyCacheKey/_contentH`
  歸零。`_barCacheKey` 也把 `reverse` 算進去當自動安全網。

## 合併檢視「打斷和驅散」（2026-09-15，使用者要求）

統計類型多一項，選了之後清單區左右切兩欄：左打斷、右驅散，各自排行、各自捲動、各自釘住自己。

- **兩欄各自排行，不做「一人一列、兩個數字」。** 合併要照人配對，戰鬥中 GUID／名字都是
  秘密值（不能當 key、不能比較），最需要看打斷的 M+ 剛好整個做不出來。使用者再提要合併時先講這點。
- 類型值是**字串** `"InterruptsDispels"`（`Data.lua` 的 `SPLIT_DEFS`），存進 `wdb.curDMType`。
  不會跟 Enum 撞號；**改名＝洗掉玩家的選擇**。`D.SplitTypes(t)` 回左右兩個真類型。
- **pane 抽象**：主欄就是 `W` 本身（欄位本來就長在 W 上），右欄 `W.split` 懶建、欄位同名。
  清單內所有錨點改貼 `pane.area`（不直接貼標題列／視窗），切欄只改 area 兩個錨點。
  Rows 的 `GetScroll/SetScroll/RecalcViewport/UpdateSticky` 都多了 pane 參數。
  ⚠ **不要用 metatable `__index = W` 做右欄**：nil 欄位會穿透讀到主欄的 `_barCacheKey`、`scrollMax`，
  右欄就永遠不重排。
- 開關不靠各入口記得叫：`Rows.Render` 每次比 `W._splitOn`，不同才 `SetSplit`；`split` 也進 cacheKey。
  兩欄共用一個版面判決，右欄自己的 `_stickyCacheKey/_contentH` 在 fullRebuild 時一起清。
- **API 看列不看視窗**：`PaintBar` 記 `bar._dmType`，展開頁存 `W.srcDMType`、滑過預覽讀 `bar._dmType`
  —— 視窗的 curDMType 是合併類型本身，丟給 `C_DamageMeter` 只會被 pcall 吃掉變空白。
- 半寬欄的名字右緣改追數值左緣（`Win.AnchorBarLabel` compact），一般清單仍固定留 70px。
- **沒資料的欄保持空白**（使用者否決了「打斷  沒有資料」的提示，跟一般清單一致）。別再加回來。
- 順手：展開頁的次數型（打斷／驅散）只印整數，不再印「3 (1)」。

## 標題列按鈕看板 ＋ 發佈（2026-09-20）

兩件事一起做：按鈕的「顯示」從三個勾選框改成一個方塊看板（順帶得到排序），
並新增一顆「發佈」把目前的排行貼到聊天頻道。

### 資料模型：`style.hdrButtons`

```lua
hdrButtons = { publish = { enabled, order }, segments =, reset =, settings =, lock = }
```

`order` 是**畫面上由左到右**的順序（小的在左），看板拖放後整條重編 10、20、30…。
`DB.HDR_BUTTON_IDS = { "publish", "segments", "reset", "settings", "lock" }` 是有序的 id 清單，
看板與 `Win.LayoutHeaderButtons` 都用它列舉（**不要 `pairs`** —— 兩邊都需要穩定順序）。
`DB.HdrButton(id)` 是防呆存取器：缺表／缺項／型別不對就當場補成預設值再回傳，
匯入的字串與手改的 SV 才不會讓排版迴圈炸掉。
五個 id 是**存檔內容**，改名＝洗掉玩家調好的顯示與排序。

⚠ `Win.LayoutHeaderButtons` 是**從右緣往左貼**的（舊的就是），所以排好序之後要
**反著走**那個序列，最後一顆才落在最右邊。

### v4 遷移的判準：缺鍵＝當時的預設＝藏

三個舊旗標的預設值都是 `true`（藏），所以 **`true` 或缺鍵都當藏，只有明確的 `false`
才是「玩家把它叫出來過」**。order 給 20/30/40/50，保留舊版由左到右的
「分段、重置、設定、鎖定」相對位置 ⇒ 老玩家升上來排列一模一樣，只在最左邊多一顆發佈（10）。
**預設順序是發佈第一、分段第二**（使用者指定；第一版是反過來的，沒發佈出去就直接改了 v4，沒有另寫遷移）。
遷移跑在 `MergeDefaults` **之前**，所以 `st.hdrButtons ~= nil` 就是「已經遷過」的早退條件。

### 發佈的三道閘（圖示狀態只是提示）

1. **圖示**：封鎖中換成打叉的大聲公＋壓暗（強調色三個分量各乘 0.45，
   套組慣例「狀態只換明暗不換色」）。靠事件同步，而事件永遠有漏接的可能。
2. **點擊當下**重問一次 `BlockedReason()`。
3. **送出當下**再問一次 —— 從按下選單到真的送出之間玩家可能已經開打了。

封鎖＝`InCombatLockdown()` 或 `ns.Combat.IsInCombat()`（戰鬥中名字與數字是秘密值），
或聊天封鎖（`C_ChatInfo.InChatMessagingLockdown()`，再 OR 一道
`C_ChallengeMode.IsChallengeModeActive()` —— 使用者點名鑰石要擋，不賭 API 的涵蓋範圍）。
`ns.IsChatRestricted` 那段是從 MiliUI_Focus **抄一份**過來的，不跨插件呼叫（單體發佈）。
`ADDON_RESTRICTION_STATE_CHANGED` 派送當下讀不到終值 ⇒ 除了 `PLAYER_REGEN_DISABLED`
（要當場生效，並收掉**發佈自己開的**選單 —— 用 `Menu.IsOpenFor(發佈鈕)` 認，分段／視窗選單
戰鬥中照樣能用，不要連坐），其餘事件一律延後：`PLAYER_REGEN_ENABLED`／`ENCOUNTER_END`
延 `LATE_RECHECK` = 1.5 秒（`ns.Combat.IsInCombat()` 的結束比 REGEN 晚），其他 `C_Timer.After(0, …)`。
`ns.Combat.IsInCombat()` 的起訖跟 `PLAYER_REGEN_*` 不同步（隊友先開怪、自己死了團隊還在打、
5 秒保險絲），那些轉折沒有遊戲事件可聽 ⇒ `Combat.lua` 的 `BeginSegment`／`FreezeCombat`
直接叫 `ns.Publish.Refresh()`。沒有這兩個掛點的話，圖示會在「死著等團隊打完」之後一直卡在打叉。
點擊時也一律先補一次狀態。

**送法照頻道分（2026-10-29）**：「說」／自訂頻道在野外要硬體事件 ⇒ 必須同步逐列送；隊伍／團隊／副本
經遊戲伺服器、連送順序會保留，也走同步。**公會／幹部頻道走社群（Club）服務，同一幀連送的訊息到達順序
不保證**（玩家回報貼出來是「2、1、5、3、4、標題」，視窗排序本身沒錯）⇒ `SPACED` 表的頻道改走佇列，
`SPACED_GAP` = 0.5 秒一條（官方論壇驗過的間隔），第一條立刻送；佇列存的是 `BuildLines` 緩衝的**複本**，
每一條送之前再問一次 `ChatRestricted()`（排程期間可能進首領戰，12.x 被擋是彈對話框不是回失敗碼）。

頻道清單：團隊裡「隊伍」照樣列（送給自己那一小隊）；用不了的頻道**不列出來**
（共用層的選單沒有 disabled 項目，不為此改共用層）。
**社群頻道在 `GetChannelList()` 裡的名字是 `Community:<社群ID>:<頻道ID>`**（f85458d5c，實機才看到一串數字），
要用 `C_Club.GetClubInfo`／`GetStreamInfo` 換成聊天框顯示的名字：一般頻道只報社群名、其餘「社群 - 頻道」，
查不到就退回原字串。設定頁那一節叫「按鈕」不叫「標題列按鈕」
—— 「視窗」分頁已經有一節同名的（管大小與滑過顯示）。

### 同步送出，所以行數上限是 10

訊息**在點擊的那一趟同步逐列送完**，不排進 `C_Timer`：「說」與自訂頻道在野外需要
硬體事件，延後一幀就不算數了（症狀是「隊伍貼得出去、說話貼不出去」）。
代價是一次送 2~22 條，因此行數只給 3/5/10。

### 兩條內容規則

- **秘密值一票否決**：任何要進訊息的值（名字、總量、每秒、死亡秒數、分段標籤、時長）
  先過 `D.IsSecret`，**只要有一個是秘密就整份放棄**並請玩家稍後再試。
  戰鬥閘擋掉絕大多數情況，但脫戰後 API 還要約 0.5 秒才解密，那段空窗靠它。
  不要對秘密值做 `..`／`format`／比較／`tostring`。
- **訊息裡不能有 `|`**：那是跳脫字元，帶著送出會被伺服器拒收（整條不見、沒有錯誤）。
  每一列組好之後 `gsub("|", "")`，並以 UTF-8 字元為界截到 255 bytes（`MAX_BYTES`）。

死亡類型的假死過濾共用 `ns.Rows.FilterDeaths(holder, sources)`（原本是 Rows 內部的
local，改成吃一個「緩衝掛在誰身上」的 holder；清單、發佈、首頁卡片都走它）—— **不要複製一份**，
判準兩套的話清單裡看不到的人會出現在貼進聊天的排行裡。

## 遷移鏈

`ns.DB_VERSION = 5`（`Core/Init.lua`）。`PROFILE_MIGRATIONS[v]` 一條一版，**值閘**：只動還等於舊預設
的欄位。v2「懸停預覽 `breakdownAnchor` row → right」（使用者要求）；
v3「剛好貼在前一個正下方、沒有 snapTo 的視窗補吸上去」（幾何閘，見下）；
v4「三個 `hide*Button` 旗標 → `style.hdrButtons` 一張表」（見上面的按鈕看板那節）；
v5「`iconStyle` 還是舊預設 `spec` 的改成 `mili`」（[[project-mdm-spec-icons]]）。

### 預設擺放要真的吸上去（2026-09-15）
使用者回報「預設 2 個，傷害輸出和治療沒有上下磁吸好」：`StackBelowPrevious` 以前只給座標，
**看起來貼著、但沒有 `snapTo`** → 拖第一個時第二個留在原地。現在 `AttachDefault` 記一份跟玩家
拖過去貼上時 MiliUISnap 會記的一模一樣的 `snapTo`（往下疊 BOTTOM/LEFT、另起一欄 RIGHT/TOP），
由 `ApplyPosition` 的 `Snap.Restore` 錨定。`PlaceInitial` 開頭清 `snapTo`（會走到那裡的都是我們
自己挑的位置）。key 收斂成 `DB.SnapKey(idx)`，**是存檔內容不能改名**。
⚠ 第二個坑（刪 SV 實測才抓到，使用者一度以為是資訊列擠壓）：**內建統計本來就上下疊著兩個時，
兩個上緣各自照抄** → 內建視窗比我們矮（上緣相距 171、我們高 200），第二個壓進第一個 29，
而且錨在 UIParent 上不吸。現在 `Builtin.StackedUnderPrevious(idx)`（同一欄、上緣貼著或壓進前一號
下緣，容差 8）為真就改走 StackBelowPrevious。資訊列內縮 UIParent 會把所有視窗一起推，不會造成錯位。
診斷法：除錯分頁（或 `/run` 印 `b:GetPoint()`）—— relativeTo 是 UIParent 就是沒吸上。
上限 10 之後疊到超出畫面底部會另起一欄；3～7 號視窗有預設類型（只在第一次建立時生效）。

- **`DB.Init` 真的會跑遷移**。三個順序是硬的：
  1. 舊版本號要在蓋掉**之前**先讀進 `fromVersion` —— 蓋完就分不出這份 SV 從哪來。
  2. 遷移跑**每一份**設定檔，不是只有現在這隻角色用的那份 —— 別份等切過去才補的話，
     切過去的當下畫面已經用舊值畫過一輪。
  3. 全部跑完才 `db.schemaVersion = ns.DB_VERSION`。
- 沒有戳記（真新安裝）當 1 看：遷移全是值閘，對剛灌好的預設值是無操作。
- 匯入路徑（`Tab_Share`）另外呼叫 `DB.MigrateProfile(profile, data.schemaVersion)`，
  帳號層的版本號**不能**跟著匯入字串降下去 —— 降了遷移會在所有設定檔上重跑。
- 值閘的固有代價：刻意選了「剛好等於舊預設」的人會被一起改到。分不出「沒動過」與
  「動過但選了同一個值」，要分得出來得養一張「碰過沒」的旗標表，不值得。
- **這支從 tag 20260824 起就是已發佈的**，改任何 `BuildDefaults()` 的值都要寫一條遷移。
  自己這台的 SV 留著舊值，要看新預設得 `/mdm resetall`（整包還原並重載）或到設定頁手動調。

## 效能：熱路徑的現況與一條硬不變式（2026-08-25）

主清單（`Rows.PaintBar`）本來就有三層快取，沒什麼可挖。成本集中在兩個沒被照顧到的地方，
兩個都已經修掉：

1. **展開頁每 tick 對每一列跑完整版面**（12 個 setter 含兩次 `SetFont`，而 `SetFont`
   內部又重查設定與字型路徑）。20 條法術 ≈ 每秒 480 次 setter，主清單 40 列全開才 80。
   `LayoutSpellBar` 加了 `(y, iconOffset, W._srcLayGen)` 三元組備忘 → 約 40。
   **y 與 iconOffset 一定要進鍵**，不能只看世代：y 隨資料筆數變（「打了誰」那段接在
   法術列後面），iconOffset 逐列不同（查不到圖示的那列是 0）。
   世代由 `Win.ApplyStyle` 與 `B.Open` 遞增。
2. **隱藏的視窗照樣全額刷新** → `W.Refresh` 開頭 `IsShown()` 早退。

### ⚠ 不變式：「藏著就不畫」⇒ 每一條讓視窗現身的路徑都要補畫一次

沒補的話會停在藏起來那一刻的畫面，而且**脫戰時根本沒有下一個 tick 會補**，
症狀是「切回來是一個空框，要等下一場戰鬥」。目前的出口有兩條，加第三條時記得一起補：

- `Win.UpdateVisibility` —— 全部分支收斂成一個 `Set(shown)` 閉包，由隱藏轉顯示時
  `W._barCacheKey = nil` ＋ `W.Refresh()`。
- `Move.UpdateEditState` —— **它是繞過 `UpdateVisibility` 直接 `frame:Show()` 的**，
  所以另外補了一份。這種繞過的路徑是這條不變式最容易漏的地方。

### 刻意沒做的三項（不要再提案）

- **cacheKey 改成世代序號**：每 tick 重建那條字串只花 ~40 µs/秒，而它現在是一張
  **自動安全網**（16 個外觀欄位任一變動都必然被抓到）。換成手動 bump 等於買進
  「漏 bump 就靜默留在舊版面」的風險。不划算。
- **`P.Scale` 快取**：同上，20 次 C 呼叫/秒換一個要手動失效的快取。
- **展開頁圖示 `SetTexture` 備忘**：還有 ~15%，但要對 `spellID` 做 `~=` 比較，
  那是秘密值會丟錯的地方。要做得先套「是秘密就直接寫、清備忘」那個形狀。

其餘都是拿掉純浪費、行為不變：`ctx` 表與 `FilterDeaths` 緩衝改每視窗重用、
`RecalcViewport` 用 `totalH` 備忘、歷史分段時長快取進 `W._segDur`
（失效點：`SetDMType` / `SetSegment` / `InvalidateData` / `Tab_Each.Apply`）、
`M.Font` 記住解出來的路徑（**只快取問到的** —— 註冊那支字型的插件可能比我們晚載入）。

## 假死：逐筆判定（2026-11-01，取代 GUID 標記）

使用者回報假死會被算進死亡統計。舊做法（聽 5384 記 GUID、清單裡濾掉這個人）跟 EUI 9.6.9 一模一樣，
五個洞：戰鬥中 GUID 秘密濾不了、受限時 spellID／GUID 秘密根本記不到、開新分段清標記所以總計與歷史分段
會冒回來、記在人身上分不開同一人的假死和真死、首頁卡片沒過濾。**照抄 EUI 解不了，它也有這些洞**
（它的 `UnitHealth <= 0` 清標記在 UnitHealth 秘密下還不會生效）。

現在 `Meter/Combat.lua`「假死：逐筆判定」那段：
- **判定記在 `deathRecapID`**（NeverSecret、一次死亡一個），開新分段不清，`DAMAGE_METER_RESET` 才清。
- **判準**：新的 HUNTER 列（`classFilename` 也是 NeverSecret）第一次出現時，隊上真的死著的獵人
  （`UnitIsDeadOrGhost and not UnitIsFeignDeath`）比 `_accountedDead` 多 ⇒ 真死、帳 +1；否則 ⇒ 假死。
  比人數才擋得住「假死已經站起來」與「別的獵人早就死著」。
- **複查**：假死接著真死時旗標可能殘留（註解的說法，未驗證）⇒ 那筆先被判成假死。之後多出一個沒有對應列的死人，
  等 `RECHECK_HOLD` 2 秒還沒有新列，就把最後一筆假死改回真死（`RECHECK_WINDOW` 30 秒內）。
  假死之後另開一個 1Hz 的 ticker 複查，因為脫戰時沒有戰鬥 ticker。
- **判不出來一律當真死**（fail-open，寧可多顯示）：基準期（登入／換區／獵人剛入隊 5 秒）內看到的舊列、存活狀態秘密、PvP。
- **只掃「目前」分段**，不掃總計與歷史 —— 舊列在那兩邊第一次被看到時無從判定，會把 /reload 前的真死判成假死。
- **掃描時機**：`RefreshAll`（畫之前）、`BeginSegment`、`DAMAGE_METER_*_SESSION_UPDATED` 去抖後。隊上沒獵人（`_hunterUnits` 空）整個不掃、不問 API。
- **拿掉 `UNIT_SPELLCAST_SUCCEEDED`**：判準用不到它，而它是最高頻事件之一。
- 離線測試 `Tests/FeignDeath_test.lua`（`run_tests.sh` 有跑）。

**已知限制**：判定只在記憶體，`/reload` 後舊的假死會回到清單；多獵人時一個真死、一個同時假死，藏的可能是另一個人（筆數還是對的）。

**待實機確認**（`/mdm debug` 的 `[deaths]` 有 verdict log、各分段的列與回顧最後一筆）：
1. 同一次死亡在目前／總計／歷史是不是同一個 `deathRecapID`。不是的話總計與歷史濾不到。
2. 假死的回顧跟真死差在哪（`currentHP`／`overkill`）。如果分得開，可以換成無狀態判定，順便解掉 /reload。

**通則**：「這個高頻事件只為某個職業／某個情境服務」時，閘要下在**註冊面**而不是
處理器裡的早退。早退省的是 Lua 執行，註冊省的是整個派送（2026-08-28 假死監看學到的，事件後來整個拿掉了）。

## 定位框／內容框、收合、點擊穿透（2026-10-20，玩家要求「視窗擋到怪點不到」）

**一個視窗是兩個框**（`Meter/Window.lua` 的「定位框與內容框」那段）：
- `W.anchor`＝純定位框，拿走全域名 `MiliUI_DamageMeters_Window<N>`。沒貼圖、不開滑鼠。位置、大小、MiliUISnap 註冊與錨定**只**落在它身上。
- `W.frame`＝內容框（`…Window<N>Content`），parent UIParent、`SetAllPoints(anchor)`，所有可見與可點的東西都在這裡。

**為什麼要拆（探針實測過）**：帶 secure 按鈕的框（爆發藥水列）磁吸錨在視窗上，視窗就被隱式保護，而且沿錨點鏈往回傳 ——
藥水列貼視窗 3 ⇒ 視窗 3、2、1 全部 `IsProtected()=true`。被牽連後戰鬥中本體 `SetShown`／`SetHeight`／`EnableMouse` 全被擋
（「只在戰鬥中顯示」因此壞掉，ADDON_ACTION_BLOCKED 點名 `Window1:SetShown()`），**直接子框全部不受影響**。
保護是「錨在別人身上的」傳給「被錨的目標」⇒ 內容框是錨過去的那一方，不會被牽連。
- 戰鬥中定位框被保護時：尺寸／位置／顯示同步一律跳過、記 `W._anchorPending`，`Windows.FlushAnchors()` 脫戰補。判斷在 `Win.CanMoveAnchor`。
- 定位框的 IsShown 要跟內容框同步（脫戰時）：MiliUISnap 拿它判斷「能不能當磁吸目標」。
- 拖曳／縮放在定位框被保護時不開始；拖到一半進戰由 PLAYER_REGEN_DISABLED 強制放手。
- ⚠ 之後加任何「戰鬥中要動的東西」都放內容框；動定位框的一律過 `CanMoveAnchor`。

**收合（`Meter/Collapse.lua`）**：`wdb.collapsed`。定位框不動，內容框改錨成只剩標題列那一截（反轉時貼下緣）；
騰出的區域只剩不吃滑鼠的定位框 ⇒ 點得到後面的怪。貼在下面的框**刻意不跟著移**。收合時 `W.Refresh`／`Rows.Render`／`ScrollPane` 早退，
展開時作廢 `_barCacheKey` 補畫。編輯模式／設定視窗開著一律展開。標題列按鈕 id `collapse`（預設顯示、order 60 最右邊）＋右鍵選單一項。
圖示是 −／+（使用者從六款提案拍板，第一版「橫線＋V」被嫌不直覺）。

**點擊穿透（`Meter/ClickThrough.lua`）**：`wdb.clickThrough` = off／combat／always、`clickThroughHeader`、`clickThroughModifier`（預設 ALT，按住暫時可點）。
只用 `EnableMouse`／`EnableMouseWheel`（不准 SetPassThroughButtons／SetPropagate*，[[wow-hasrestrictions-mouse-apis]]）；
`W._mouseOn`／`W._hdrMouseOn` 備忘、值沒變不呼叫。combat 看 PLAYER_REGEN_* 自己記的旗標。`MODIFIER_STATE_CHANGED` 只在有人需要時註冊。
首頁／展開頁維持可點。設定在「各視窗」分頁的「滑鼠」小節。

## 預覽模式（2026-10-21，使用者要求「像內建那樣，玩家才知道調整的樣式」）

`Meter/Preview.lua`。設定視窗或編輯模式開著時，`W.Refresh` 把範例 session 餵給 `Rows.Render`，**其餘繪製原封不動**
（暴雪內建的做法一樣：`DamageMeterSessionWindowMixin:GetCombatSession` 編輯中回傳寫死的 `EDIT_MODE_SESSION`）。
- **人物借暴雪的 GlobalStrings `DAMAGE_METER_EDIT_MODE_SOURCE_1～7`**（阿薩斯／珍娜／古爾丹／索爾／烏瑟／伊利丹／希瓦娜斯，各語系官方譯名，不必自己翻），
  再加玩家自己（`isLocalPlayer`，排第三名附近）。專精圖示走 `D.SpecIconFor(classFile, i)`（暴雪專精順序），米利風格圖照樣看得到。
  每種類型一張排行表：敵方承受傷害沒有職業（跟真資料一樣不畫圖示）、死亡「最近的在前」交給 FilterDeaths 翻。
- **範圍只在 W.Refresh**：首頁、展開頁、滑過預覽、發佈照舊讀 API。範例 source 帶 `isPreview`、不給 `sourceGUID`，展開頁與滑過預覽看到就不開。
- 狀態三條件：forced（跟收合／點擊穿透「一律展開／可點」同一個）＋ `_wanted`（**每次打開重置成開、不存檔**——存檔的話關過一次就永遠關著）＋ 不在戰鬥。
  **預覽中碰上戰鬥 → `_wanted=false` 維持關閉**（打完要看剛剛那場）；戰鬥中／剛打完狀態機還沒收尾才打開設定的不算，脫戰的 `RefreshAll` 經過 Check 自己開起來。
- 入口：Panel OnShow/OnHide、`Move.UpdateEditState`、`Combat.BeginSegment`（隊友先開怪沒有 REGEN）、自己掛的 `PLAYER_REGEN_DISABLED`；
  **`W.Refresh` 每次 `Preview.Check()` 自癒**，跟記住的不一樣就當場 Sync —— 漏一個入口就會在戰鬥中畫假資料，這條是保險。
- 畫面：標題狀態標籤寫「預覽」（兩欄都釘住的也顯示）、進入時 PulseStatus 亮一下；計時器顯示 `Preview.DURATION`（2:30）不分目前／總計；
  死亡在總計也印時間（`RenderPane` 看 `session.isPreview`）。
- 設定視窗分頁列右側「預覽: ON／OFF」（格線開關左邊、寬度照 ON/OFF 取大定死、開＝primary），**顯示 `IsActive()` 不是 `_wanted`**（戰鬥關掉時要跟著變 OFF）。
  為了塞下它 `TAB_MIN_W` 72→64：除錯分頁出現時八顆分頁 + 兩顆 74 寬的開關要在 700 內排完。

## 實機狀態（2026-10-14 整理）

09-05 起多輪實機，NGA 玩家在用。**已上過實機、有回報或後續修正**：`C_DamageMeter` 欄位名、
發佈選單（09-20 社群頻道名稱是實機看到才修）、按鈕看板（09-20 當天就改過預設順序）、
磁吸（09-15 預設擺放回報）、位置存檔（10-12 右下角根因）、頭像卡片與裝等（10-13～14 三個修正）。

**仍沒有證據的**（沒人回報不等於對）：
- 收合／點擊穿透／定位框拆分（2026-10-20）整套還沒上實機；被牽連時的 FlushAnchors 有沒有跳位
- 預覽模式（2026-10-21）整套還沒上實機：分頁列擠不擠、範例資料各類型的觀感、戰鬥進出的切換
- 標題列十張圖示在遊戲內 22px 的實際觀感（只在 Pillow 端看過模擬）
- 發佈：「說」／自訂頻道在野外的硬體事件要求實際送得出去沒
- 秘密值路徑：受限內容裡的名字／數字／GUID 有沒有漏掉的 guard
- 細線樣式在 18px 列高 ＋ 12pt 描邊字下的實際觀感
- 分段判定的各種邊界（連拉、滅團、PvP 回合間）
- 顯示條件「戰鬥中」的 `IsEngaged`（2026-12-21）：副本裡隊友晚脫戰會不會收、自己先死時會不會一直在
- 假死逐筆判定（2026-11-01）整套還沒上實機，待確認項見「假死：逐筆判定」那節

相關：[[wow-damagemeter-c-api-design]]、[[project-mdm-spec-icons]]、[[wow-login-screen-size-not-final]]、
[[project-miliui-widgets-vendor]]、[[wow-121-secret-values]]、[[wow-frame-lifecycle-costs]]、[[wow-luac-global-scan]]
