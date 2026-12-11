---
name: project-miliui-perf-tab
description: MiliUI 設定視窗的「效能監控」分頁——插件 CPU/記憶體儀表板，Options/Tab_Perf.lua
metadata: 
  node_type: memory
  type: project
  originSessionId: 8a177b40-d970-4e2b-ae79-44e9ec6dde68
  modified: 2026-08-29T20:47:12.948Z
---

`AddOns/MiliUI/Options/Tab_Perf.lua`（2026-08-26 新增，08-29 拆成子分頁）。設定視窗
設定視窗的分頁之一（2026-10-09 排第四：插件總覽／便利功能／插件強化／效能監控／預設值匯入／關於），`/miliui perf` 或 `/miliui cpu` 直接開。SV 存在 `MiliUI_DB.perf`
（`metric` / `sort` / `desc` / `page` / `lagWatch` / `lagMs` / `leak` / `census`；`autoMem`／`growth` 已清掉，見下）。取樣層 `Options/HeapTrack.lua`（08-29 記憶體走勢圖）這篇沒展開。

版面（2026-08-29 定稿）：**CPU／記憶體兩個子分頁**（W.CreateButton + CreateButtonGroup，
跟視窗頂端分頁同視覺）。設計判準：CPU 講時間、記憶體講空間，兩個主題沒有互相解釋的
關係——之前記憶體散在卡片/表格欄/底部圖三處、控制按鈕又在別的角落，「零散」的根因是
主題被 widget 切散，不是空間不夠。
- **CPU 頁**：幀時間面板全寬（大數字＋插件佔比條＋FPS；右上角標當前指標，**單位跟著
  指標走**——尖峰指標下寫「最差的一幀」不是「每幀」，否則是在騙人）＋指標下拉＋
  卡頓記錄器勾選框＋原本的可排序清單（名稱/CPU 毫秒/佔遊戲/記憶體 MB，未動）。
- **記憶體頁**：總量面板（大數字＋**構成條**：亮段=插件歸戶、暗段=暴雪與未歸戶＋
  歸戶時間戳）→ 放大的趨勢圖（56px，標籤列左範圍右判決）→ 測量按鈕與自動測量 →
  記憶體清單：MB／長條／**變化欄**（跟上一次測量的差；持續＋=配置快的嫌疑犯、
  大筆−=GC 剛收走；快照在覆寫前**抄值不存參照**，否則差值永遠 0）／佔插件％。
  固定 MB 由大到小——記憶體只在測量時變，不需要動態排序，表頭是靜態標籤。
- 每個子頁只付自己的更新成本；面板骨架四列（標題+前提/大數字/圖形/註腳）共用
  `CreatePanel`。「已載入 63/68 資料夾」是靜態環境資訊，收在標題列右緣。
- 列工具提示：多資料夾明細、單幀尖峰、超過 10/50/100 毫秒的次數。

## 洩漏追蹤（2026-09-26，取代「每 5 秒自動測量＋累計成長」）

`Options/LeakTrack.lua`，記憶體頁控制列的「洩漏追蹤」勾選框＋下面三行結論區，
SV 在 `MiliUI_DB.perf.leak`（`on` / `sessions[]`，最多 4 次登入、每次 240 張）。
舊的 `autoMem`／`growth` 欄位在 DB() 裡直接清掉。

- **為什麼換掉舊的**：舊的量的是沒回收的堆，垃圾製造機跟洩漏混在一起。實測
  （09-26）：面板寫插件 322 MB，完整回收後只有 242；總量 875 → 848，證明曲線的
  「每小時 +359」是真洩漏，但分插件的數字無法分辨。
- **只在乾淨時機拍快照**：`gc`＝每秒讀 count，大幅下降後回升 2MB＝一輪收完
  （最短 3 分鐘一張）；`load`＝讀取畫面／登入 PEW 強制完整回收（凍結藏在讀取畫面）；
  `afk`＝暫離旗標亮起時強制回收；`start`＝勾選當下。戰鬥中不拍；首領戰／整趟鑰石／PvP 中
  連 AFK 旗標都不讀（`UnitIsAFK` 是 SecretInChatMessagingLockdown，2026-10-15 首領戰中炸過，先問 `C_ChatInfo.InChatMessagingLockdown()`）。
  強制回收會觸發卡頓記錄器 → `ns.LagWatch.Suppress(sec)` 先壓掉。
- **比對全自動**：總量／插件合計／其他三條最小平方斜率（MB/h）、每資料夾斜率
  （清單「每小時」欄，有結論時照它排）、成長最多的兩個區間＋當時事件、事件伴隨
  成長倍率（≥1.8 倍且出現在 ≥2 個區間才點名）。本次登入不夠資料就顯示上次登入的結論。
- **事後分析直接讀 SV**：snap = `{t, k, tot, m=[folder idx]=KB, ev={label=n, "@區域"=n}, z, inst}`，
  資料夾名在 `session.folders`。不用叫玩家貼數字。
- 手動診斷的指令（完整回收前後比較）：`collectgarbage("collect")` 後量——
  **回收後掉回登入時的量＝沒洩漏**，這是第一步要分辨的。

### 實測結論與堆普查（2026-09-27）

- 洩漏追蹤數據：reload 後 366 MB，**站著不動 3 分鐘就 713 MB**（強制回收後），
  +336 在暴雪與未歸戶、插件只 +9；之後停在 800 上下，兩小時 +35 MB/h。不是持續
  洩漏，是登入後幾分鐘的一次性暖機。→ 分析改成**登入基準點不進斜率、暖機另報**。
- 為了找暖機是誰：`Options/HeapCensus.lua`，記憶體頁「reload 後普查」一次性勾選
  （`perf.census.armed`／`last`）。PEW 時爬 `_G`＋`EnumerateFrames`（無名框依具名
  祖先歸類），180 秒後再爬，差值依頂層名與第二層鍵排；同期間掛勾 CreateFrame／
  CreateFromMixins／CreateTexture／CreateFontString 記呼叫點。盲區是檔案區域變數，
  報告附「堆長多少 vs 普查看到長多少」。結果在 SV 的 `perf.census.last`。

## 幾個刻意的決定

- **成本紀律**：CPU 走 `C_AddOnProfiler`（讀值免費），記憶體總量走
  `collectgarbage("count")`，只有分插件歸戶才叫昂貴的 `UpdateAddOnMemoryUsage()`
  —— 開分頁時一次、按鈕、或自己勾自動（預設關，戰鬥中不量）。細節見
  [[wow-addon-profiler-cost]]。
- **分頁一關就完全停擺**：`OnUpdate` 掛在分頁 frame 上，`Hide` 之後引擎不派送；
  沒打開過連 frame 都不建。
- **數字每秒重讀、順序每 5 秒才重排**。每秒重排的話列會一直上下跳，玩家根本
  認不出自己剛剛在看哪一行。順序沒動的那幾秒直接改欄位文字，不走 `list:Update`
  （那支每列都 `ClearAllPoints` ＋兩次 `SetPoint`，六十列每秒重錨是白花的）。
- **條目沿用「插件總覽」的名冊**：helper 從 `Tab_Addons.lua` 匯出成 `ns.AddonInfo`
  （`GetInstalled` / `EntryMeta` / `EntryTitle` / `StripCodes`），HandyNotes 的九個
  資料夾算成一列。只列**這次真的載入了**的（停用的一律 0，列出來是雜訊）。
- **排序比較函式一定要有名稱決勝條件**：條目有一部分來自 `pairs(installed)` 走訪，
  順序本來就不固定，沒有決勝的話同為 0 的那一大票每次重排都換位置。
- **戰鬥遮罩不蓋這一頁**。`Options/Panel.lua` 多了 `READ_ONLY_TABS`，`ShowTab` 會
  重跑 `SetCombatLocked`。這頁是唯讀的，而且「首領戰平均」那個指標本來就是要在
  戰鬥中看的 —— 蓋住等於那個指標白做。
- **警語要住在自己的 frame 裡**。分析器被關掉時的紅字如果掛在分頁上，會被清單的
  列（子 frame）蓋掉，見 [[wow-frame-vs-texture-layering]]。
- **欄位幾何全用原始單位**（`SetWidth`/`SetSize`），因為 `SetPoint` 位移是原始單位。
  `P.Scale` 只留給 1px 細線與圖示。兩種單位混在同一排，非像素完美縮放下會互相疊到。

## 卡頓記錄器（2026-08-29 新增，Options/LagWatch.lua）

儀表板回答「誰平常吃最多」，記錄器回答「**剛剛那一下是誰**」。常駐（預設開）：
每幀一次 `collectgarbage("count")` 讀取＋一次門檻比較（等於零成本）；某幀超過門檻
（預設 250ms）才掃全部已載入資料夾各讀一次 `LastTime`（**上一幀的逐插件毫秒帳單**，
這是 C_AddOnProfiler 唯一能做到「事件當幀歸因」的指標）。記錄 15 筆、聊天提示 30 秒
冷卻、讀取畫面/過場後 5 秒靜默。開關與門檻在 `MiliUI_DB.perf.lagWatch/lagMs`，
入口：分頁勾選框與 `/miliui lag`（on/off/<毫秒>/clear）共用 `ns.LagWatch.SetEnabled`。

**判決三分法與帳單形狀（實測 2026-08-29）**：
- 插件合計佔幀一半以上 → 點名榜首。**單一插件獨大＝它自己的鍋**。
- 記憶體單幀掉 ≥10MB → GC 大回收。**GC 步伐記在「正在配置的插件」頭上**，所以
  GC 幀的帳單長相是「一大群插件雨露均霑」（手動 full collect 5309ms 那幀：
  Platynator 500／Cell 233／百寶箱 217…）——別把攤派誤讀成集體發瘋。
- 兩者皆無 → 引擎側（讀圖/串流/shader），Lua 看不到。實測案例：1788ms 的幀
  插件合計只有 8ms —— 插件無罪的大頓真的存在。
- ⚠ GC 偵測要**往回多看一幀**取較深的下跌：回收若落在凍結幀採樣點之前，
  一幀差值跨錯邊界（實測漏掛過 100MB 的標籤）。用完歸零，免得餘震幀重複記帳。

相關背景：644MB 堆 = 544 活資料 + 100 浮動垃圾（2026-08-29 實測）；
「每 5 秒自動測量」的 UpdateAddOnMemoryUsage 全堆掃描在這種堆上是數十 ms 級，
打勾時聊天提醒一次＋工具提示橘字警告，帳會記在 MiliUI 頭上（判讀時要認得）。

## 還沒實測（2026-08-29 寫；09-26／27 已有實測結論，版面疊字類已過，剩「GetApplicationMetric 數量級」沒對）

寫完當下沒進遊戲驗過，要看的是：欄位在不同 UI 縮放下有沒有疊到、表頭跟資料列
對不對得齊、`GetApplicationMetric` 算出來的「佔遊戲％」數量級對不對
（`每幀毫秒` 那格應該要 ≈ 1000 ÷ FPS，對不上就是那個指標的語意跟預期不同）。

相關：[[project-miliui-widgets-vendor]]、[[feedback-ui-visual-style]]。

## 首領戰記錄器（2026-12-01，Options/BossTrace.lua，`/miliui trace`）

「某個首領的某一招會卡、沒幾次機會打」用的：整場首領戰錄進 `MiliUI_DB.perf.trace.runs`
（最多六場，開戰就掛進存檔、每秒補寫），打完 /reload 直接讀 SV 分析，不用叫玩家貼數字。
起因是伐許尼克「瘟疫泡沫」上身後 2 秒跳 `insecure scripts exceeded execution limit`
（BugGrabber 被點名、沒有堆疊，11/26 與 11/30 兩次都一樣）。

- **標準**（`trace on`）：每幀幀時間＋插件合計（`fr`／`fa`）、每秒每插件合計（`ad`，索引對 `folders`）、
  每秒事件計數（`es`）、慢幀全插件帳單＋前後兩幀事件（`slow`）、每則 LUA_WARNING 的時間點（`warn`）、
  ADDON_ACTION_BLOCKED／FORBIDDEN（`blocked`，BugGrabber 把這兩個吃掉了）、
  `C_AddOnProfiler.CheckForPerformanceMessage`（`perfMsg`）、整場每插件統計（`addon`）。
- **深度**（`trace deep on` ＋ /reload，設 `scriptProfile=1`）：`GetFunctionCPUUsage`（12.0.7 加回來的）
  查每個框的 script 處理函式與插件全域表裡的函式，0.25 秒一格（`fb`，索引對 `fn`）、整場前 200 名（`fnTop`）、
  `GetEventCPUUsage` 每種事件整場耗時（`evCpu`）。區域函式、C_Timer callback、hooksecurefunc 掛勾看不到。
- 入口：CPU 頁控制列「首領戰記錄」「函式級」兩顆勾選框（卡頓記錄器左邊），跟指令共用 `ns.BossTrace.SetEnabled`／`SetDeep`；
  「函式級」顯示的是 CVar 的值（勾了等 /reload），實際生效與否看工具提示的狀態行。
- 時間都是開戰後秒數，`startDate` 對戰鬥記錄的 ENCOUNTER_START 就能對到招式。
- 自保：任何報錯整台停到重載；每幀量自己，超過 1.2ms 平均就砍深度掃描。
- **2026-12-04 實機六場（盤蛇祭壇／烏拉特克／克希斯，29 人，函式級）跑通**：資料完整、沒自停、記錄器自己 0.44ms／幀。
  分析腳本沒進 repo：`lua` 把 SV 的 `runs` 轉 JSON 再用 python 算（`fr`／`fa` 逐幀、`ad` 每秒、`slow` 帳單對 `fb` 0.25 秒格）。
  當晚結論：插件合計只佔幀時間 13～16%（40fps 基準是引擎）；頓點是每 20～27 秒一輪 GC（一輪 100～320MB、連續數幀 40～110ms，誰產生的沒錄）、
  MCDM 每場十來次 21ms＋盤蛇祭壇固定時間點 72～89ms（函式級對不到＝在掛勾／計時器裡，**來源未抓到**）、Platynator 一幀建 28 個名條 529ms（`Display/Initialize.lua:15`）。
- **探針 `MiliUITraceProbe`（2026-12-05）**：`AddRoot(名字, ns)` 把插件私有命名空間交進函式名冊（三層）、`AddFunc(fn, 標籤)` 單顆、`Site(level)` 取呼叫點、`Wanted()`。
  只登記不包裝。MCDM 已接：登入時交 ns、`ns.Guard` 的包裝逐顆登記（標籤 `MCDM.Guard@檔:行`，上限 4000）、`FlushDefer`。要在記錄器開著且函式級生效的狀態下 /reload 才會登記。
  別的插件要查同類盲區照抄那三行。計時器的匿名 callback 仍看不到（只看得到它呼叫的模組函式）。
- **慢幀門檻 2026-12-05 改成 50ms／插件 15ms／回收 8MB**（原 33／8：團本兩成幀都算慢幀，500 筆額度三分鐘用完、後半場沒錄到）；另加 `gc` 時間線（`t:MB:幀ms`，不管幀慢不慢都記）。
- **2026-12-11 實機四場（尼札利／埋葬衛哨／伐許尼克，28～29 人，函式級）＋分析流程**：存檔在 `WTF/Account/<帳號>/SavedVariables/MiliUI.lua`
  （上一次登出的在 `.bak`，一場六筆會被擠掉的可以去那裡撈）。流程：`lua` 載入 SV → 把 `MiliUI_DB.perf.trace.runs` 倒成 JSON → python。
  先看 `slow` 裡 ms ≥ 150 的幀與它的 `bill` 榜首，再拿那個時間點去 `fb` 找同一格與**之後兩秒內**的函式
  （冷的函式輪到才讀，耗時會記在晚一兩格），`fnTop` 的「合計÷次數」直接看得出單次很貴的函式。
  ⚠ 名冊裡 `MCDM.Anchor.G.*` 是全域函式（MCDM 的 ns 裡有一顆指到 `_G`），不是 MCDM 的；`pcall`／`xpcall`／`securecall*` 是包裝，耗時含子呼叫。
  ⚠ 同一個處理函式給很多框共用時只會掛在其中一顆的名字下（`CellRaidFrameHeader6UnitButton4 …:OnEvent`＝全部 Cell 按鈕）。
- **當晚結論**：
  1. **4 王伐許尼克的卡頓＝MCDM 專注目標施法條的開唱震動**：整場 8 次 1.03～1.15 秒的凍結全是 `MCDM.FlushDefer → FocusCastbar.GoShakeOn → PlayShake`
     （[[wow-unit-spellcast-burst-same-frame]]＋[[wow-animgroup-many-steps-play-cost]]）。11/26、11/30 的 `insecure scripts exceeded execution limit`
     （點名 BugGrabber）就是它。**12-04 沒抓到來源的「MCDM 每場十來次 21ms」也是它**（每次專注目標開唱 PlayShake 17～22 毫秒）。
     已修（`fc4556a9a` MCDM、`2db546c75` MiliUI_Focus），**未實機**：下次看 `MCDM.FocusCastbar.PlayShake` 單次還剩多少。
  2. **暴雪藏起來的團隊框還在每幀重畫**：每個被標成主坦克／主助攻的團員，暴雪的 `CompactRaidFrameContainer:AddFlaggedUnits` 會多建
     「他的目標」「目標的目標」兩顆框並開 `CompactUnitFrame_SetUpdateAllOnUpdate`（每幀 `CompactUnitFrame_UpdateAll`，原始碼註解自己寫
     「框藏著也照跑」）。兩位主坦＝4 顆、三位＝6 顆；函式級量到佔戰鬥時間 5.6～9.3%（每幀 1.8～2.6 毫秒，含 scriptProfile 的膨脹）。
     把容器藏起來不會停掉它。**同一晚已在 Cell 處理**（`bacfb94e8`，藏容器時把那幾顆框的計時框藏起來；使用者指定放 Cell：
     藏團隊框的是 Cell，停用跟著它才一致）——細節與驗證法在 [[wow-compactraid-flagged-target-updateall]]，**未實機**。
  3. **Cell 每場四五十幀 15～30 毫秒、來源未抓到**：成群出現（每 50～60 秒一群、群內間隔固定約 1.5／0.3／1.5 秒，三場不同的王都一樣 ⇒ 不是王的技能），
     跟回收輪、`GateSweep` 都對不上；名冊裡看得到的 Cell 函式在那幾格都只有 1～3 毫秒 ⇒ 在掛勾／計時器／區域函式裡。
     已知的線索：重幀 59～91% 的**前一幀**帶 `UNIT_FLAGS`（其他慢幀 1～3%），同時有 `SPELL_UPDATE_COOLDOWN`、`ACTIONBAR_SLOT_CHANGED`、
     `UNIT_SPELLCAST_SENT` 等玩家自己的動作，MCDM／MUF 同一幀也小幅升高 ⇒ 觸發點是玩家自己的某個動作（變形／切形態一類），不是團隊事件。
     Cell 自己聽 `UNIT_FLAGS` 的只有單位按鈕（逐單位登記）與 BuffTracker（重排 3 秒計時器），都不重。
     最大嫌疑是 `AuraDisplay.lua`：`Handle` 是區域 metatable、`Build`／`AddGroups` 是區域函式、由 ticker 進來（框第一次顯示才建光環群組，一次十顆框）。
     **已接探針（`c44481414`）**：下一場看 `Cell.AD.Handle.*`、`Cell.AD.Build`、`timer@Cell/…`／`ticker@Cell/…` 哪一顆在重幀那一格冒出來。
     ⚠ **`slow` 的 `bill` 是前一幀的帳單（`LastTime`），所以找觸發事件要看 `ev0` 不是 `ev`**——這次一開始看 `ev` 什麼都對不上。
  4. 基準沒變：平均幀 33 毫秒、插件合計佔 15%；回收每 20～25 秒一輪、一輪 300～350MB。
- **記錄器 2026-12-11 補的兩個盲區（`c44481414`，假環境測過、未實機）**：
  - **計時器回呼**：函式級生效時對 `C_Timer.After`／`NewTimer`／`NewTicker` 掛後置勾（登入時裝），錄製中把插件排進來的 callback 登記進名冊，
    標籤 `timer@檔案:行號`（排它的那一行）、ticker 是 `ticker@…`（不分場次都收）。同一行一場最多 8 顆、一場 2000 顆、每秒最多取 40 次呼叫點；
    一次性的收場時放掉、名冊格回收（`deep.free`）；被排第二次的算具名函式、跨場保留。暴雪排的不收。場次多一欄 `timerFns`（這場登記幾顆）。
    勾不到：載入時把 `C_Timer.After` 存成 local 的、勾子裝上前就建好的 ticker（Cell 比 MiliUI 早載入）。
  - **慢幀事件清單 20 → 60**（`SLOW_EVENTS`）：照次數排，原本被截掉的正好是只來一次、最能指認觸發點的那幾種。
  - 別的插件要交私有函式：照 Cell 的做法——模組各自寫 `X._TraceProbe(probe)`（`AddRoot` 私有方法表、`AddFunc` 區域函式），
    `Cell/Core.lua` 檔尾一顆 PLAYER_LOGIN 的小框在 `probe.Wanted()` 時逐個叫（比 MiliUI 早載入的插件，載入當下探針還不存在）。
- **2026-12-11 23:29 克希斯（30 人、257 秒、滅團）驗收：當晚的修正全部生效，記錄器的新勾子沒出事**（沒自停、沒有被擋的動作、沒有 LUA 警告，
  自己每幀最高 0.65 毫秒，登記了 255 顆計時器 callback）。
  - 開唱震動：`PlayShake` 28 次、**單次 0.35～0.62 毫秒**（原本 17～22）；MCDM 整場沒有超過 5 毫秒的幀（原本每場 26～34 幀）。六段循環的推測成立。
  - 主坦克目標框：`CompactUnitFrame_UpdateAll` **918 次／100 毫秒**（原本 39,475 次／17.9 秒），那幾顆 OnUpdate 從名冊前段消失。
  - 幀時間：平均 22.1 毫秒、p99 42、最大 180（同一隻王 12-04 的 23 人場是 20～22／38～39／94～249，人數不同只能粗比）。
  - **Cell 那群 20～30 毫秒破案**：不在 Cell 的任何 Lua 裡（探針與計時器登記都沒點到），是暴雪的光環容器在玩家自己的 `UNIT_FLAGS` 時
    全體重掃——[[wow-auracontainer-unitflags-full-rebuild]]。這場 20 幀、合計 0.5 秒。要不要重整 Cell 的容器還沒決定。
  - 計時器登記順手抓到 **洩漏追蹤在首領戰中拍快照**（`ticker@MiliUI/Options/LeakTrack.lua:181` 一格 154 毫秒；人死了 `InCombatLockdown` 是 false）
    ⇒ `Snapshot` 加 `C_ChatInfo.InChatMessagingLockdown()` 閘（首領戰／鑰石／PvP 期間不拍），未實機。
  - 另外看到 `Cell.AD.Handle.SetUnit`／`ReassertEnable` 一場各被叫 34 萬次（每秒 1300 次，每次光環更新逐容器叫、同單位直接返回），
    合計 0.4 秒，不急。

