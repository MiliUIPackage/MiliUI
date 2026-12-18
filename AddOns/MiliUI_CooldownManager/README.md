# 米利的冷卻管理器 MiliUI_CooldownManager

接手暴雪 12.1 冷卻管理器的四條檢視器（核心技能、輔助技能、增益圖示、增益長條），
重新排版、換樣式、加文字與發光，外加自訂群組、追蹤項目、資源條與施法條。
設定視窗 `/mcdm`（或 `/miliuicdm`、小地圖按鈕、插件選單）。

## 第一次啟用（給玩家）

1. **停用舊的冷卻管理器插件**（插件清單裡的 `Ayije_CDM` 與 `Ayije_CDM_Options`）。兩支都開著的話，登入時本插件會跳出視窗，
   按「停用 … 並重新載入」就是這一步；想把它的設定帶過來就按「從 … 匯入」（見「從 Ayije_CDM 匯入」）。
2. `/reload`。
3. 要用套組調好的樣子：`/miliui` →「預設值匯入」→ 匯入 `MiliUI_CooldownManager` 再 `/reload`；
   不匯入也可以，本插件自己的內建預設值就能直接用。
4. 進**編輯模式**（Esc → 編輯模式）拖四條檢視器、資源條、施法條擺位置；細節在 `/mcdm` 設定視窗裡調。
5. 單位框架的資源條與征戰聖擊助手不用另外設定：預設就會改跟本插件（單位框架那邊取消「跟隨冷卻管理器的顏色」就改用自己的）。

## 現況

> **第一版完成，待實機驗證。** 四條暴雪檢視器認領重錨到自己的容器上（版面、兩列尺寸、固定格位、長條、
> 邊框／縮放／轉圈色／文字樣式、顯示條件）；編輯模式裡每條都拖得動；設定視窗每條一頁（預覽即編輯器＋表單）、
> 主題、設定檔（含匯出匯入）、自訂群組；自訂項目（光環格、自訂法術／物品冷卻）、觸發／就緒發光、無損刷新、
> 按鍵文字、音效（就緒／光環出現／消失）；資源條與玩家施法條；套組裡的單位框架、征戰聖擊助手、本體設定頁都認得本插件。
> 程式裡沒有實機跑過的假設全部列在最後的「待實機驗證」。
> `/mcdm debug` 印引擎與編輯模式現況，`/mcdm aura` 印每個光環格的保護狀態與最近錯誤，
> `/mcdm release` 把冷卻管理器還給暴雪（除錯用，/reload 接回來），`/mcdm perf` 印引擎的效能計數（見「效能計數」）。
> `/mcdm px` 印像素稽核：每條容器、前三顆 item 與四條邊框的矩形換算成實體像素，落在非整數像素上的邊標 ⚠
> （「邊框少一條／多一塊」「格距粗細不一」先要這份；成因見 `Core/Bars.lua`「半像素補正」）。
> 稽核全在整數像素上卻還是缺邊／偏一格 ＝ 引擎的像素貼齊在畫的時候各自四捨五入：自己畫的細線、邊框、圖示貼圖
> 一律過 `ns.NoSnap`（`Core/Media.lua`，關 SetSnapToPixelGrid／SetTexelSnappingBias；2026-10-16 回報 0.64／36 缺邊、0.71／35 偏移）。
> `/mcdm glow`（`all` 印全部冷卻格）印觸發／就緒發光的逐格現況（procActive、事件 id、暴雪 HasAlert、各 id 的 `IsSpellOverlayed`、
> 探針武裝時的 `isOnGCD`／`isActive`）＋最近 80 筆發光狀態轉換，全文放設定視窗的「除錯」分頁（全選、Ctrl+C；「重新整理」重抓現況），
> 同時存進 `diag.glow`——「沒觸發也一直亮」請玩家在亮著的當下打，**別先 /reload**（轉換記錄只在記憶體）。
> `/mcdm charge` 印核心／輔助每個充能格的回充長相（主題／條／逐法術的「隱藏回充倒數」各是多少、生效的從哪來；暴雪這次用充能／光環／冷卻哪個來源畫；
> 我們判的回充、倒數字的 alpha（戰鬥中倒數文字是秘密值，alpha 讀回來也是秘密 ⇒ 改看我們寫過的 `chargeDim`）、圖示去飽和；
> 最後一欄「判讀」寫第一個擋下來的原因：0 充能／充能滿／只有一次照常倒數，「⚠」才是該藏沒藏或「還有充能、暴雪卻沒走充能來源」），
> 不是充能技能的格擠在最後一行。
> 跟 `/mcdm glow` 一樣放除錯分頁、存進 `diag.charge`——「隱藏回充倒數對某條沒效」請玩家在倒數還看得到的當下打。
> `/mcdm cs` 印懲戒征戰聖擊鏡射列的現況（戰鬥／副本／光環受限、天賦閘、驅動是每幀還是探針、在不在暴雪追蹤量條、來源值是不是秘密值、
> 掃描／換人／被收回／閒置／恢復的次數）＋手上的來源與增益長條池子每顆 item（layoutIndex、身分、顯示／可見、暴雪的 `isActive`、
> 有沒有光環資料、在不在暴雪的逐幀表、Pip 亮不亮——後三個看暴雪那條自己有沒有在跑）＋最近 40 筆轉換（閒置／恢復連續的併成一筆）。
> 同樣放除錯分頁、存進 `diag.cs`——「打木樁正常、實戰不動」請玩家在條不動的當下（或剛脫戰、別 /reload）打。

⚠ 跟另一支同樣接管冷卻管理器的插件**不能同時啟用**：偵測到時登入會跳出視窗二選一，
本插件在那次登入裡什麼都不做。

## 架構

一支單體發佈的插件，共用層全部 vendor 在 `Libs/`（`MiliUIWidgets` 設定介面、`MiliUIGlow`
發光、`MiliUISnap` 磁吸），唯一 source 在 MiliUI 本體，改了跑
`python3 .claude/scripts/sync-widgets.py` 同步；只有 `Libs/MiliUIWidgets/Env.lua` 是本插件自己的。
另外內嵌三支通用函式庫 `LibStub`、`CallbackHandler-1.0`、`LibSharedMedia-3.0`（原封不動，TOC 最前面載入）：
字型／材質／音效的名稱都走 LibSharedMedia，單獨安裝本插件時也要有它。

超過 2500 行的檔案順著裡面的段落切成 `<原名>_<段落>.lua`（2026-10-18：`DB_Custom`、`Decorate_Bars／Rings／Tooltip`、
`SpellPopover_Tabs／Popups`、`Resources_Defs／Rows`、`Custom_Aura`），TOC 緊接在原檔後面載入；切出去的那支跟原檔共用
同一張模組表（`ns.DB`、`ns.Decorate`、`ns.SpellPopover`、`ns.Resources`、`ns.Custom`），跨檔用到的 local 升成那張表的欄位
（原檔 `D.Plain = Plain` 這樣掛上去、新檔檔頭 `local Plain = D.Plain` 取回；原檔回頭叫新檔的一律寫 `D.ApplyRing(...)`，
載入時還沒有）。會變的狀態（逐法術面板的 `Pop.cur`、`Pop.buildTab`，資源條的 `R.condCurveGen`）兩邊都直接讀寫表上的欄位。
純搬家、不改行為；離線測試的 loader 照 TOC 順序補載新檔。

| 位置 | 內容 |
|---|---|
| `Core/Init.lua` | 命名空間、`ns.Guard`（掛勾的 xpcall 包裝）、`ns.Defer`（下一幀）、`ns.Write`（容器層寫入的唯一出口：戰鬥中碰保護框就記帳、脫戰補做）、事件註冊表、互斥偵測、登入流程 |
| `Core/DB.lua`、`Core/DB_Custom.lua` | 預設值（套組現值）、遷移鏈、設定檔／專精綁定、`ns.Setting`／`ns.SpellSetting`；自訂項目的資料層（四層範圍、生效清單、新增／刪除／搬層／複製到其他專精）在 `DB_Custom.lua` |
| `Core/Import.lua` | 從 `Ayije_CDM` 匯入：純函式 `Convert`（對方的一份設定檔 → 本插件的一份）、互斥彈窗的匯入流程 `FromAyije`、別的專精的 spellID 等目錄建好再對表（`ResolvePending`，`Core/Catalog.lua` 叫），見「從 Ayije_CDM 匯入」 |
| `Core/Media.lua` | 字型／材質 token → 路徑（名稱問 LibSharedMedia） |
| `Media/Sounds/` | 內建音效 106 個＋`Sounds.lua`（載入時註冊進 LibSharedMedia，別的插件的音效下拉也選得到）。**這個資料夾是 GPL-2.0**，出處與授權見裡面的 `README.md`、`LICENSE`；跟本體其餘程式分開，本體的程式不要搬進去、裡面的東西也不要搬出來混用 |
| `Core/Style.lua` | HUD 皮數值與職業色強調色 |
| `Options/` | 700×520 設定視窗、左欄導覽、條頁／主題頁／設定檔頁、預覽、逐法術面板、點擊層、暴雪選項入口頁、小地圖按鈕（見「設定介面」） |
| `Core/Catalog.lua` ～ `Core/Visibility.lua`、`Core/Cursor.lua`、`Core/Glow.lua`、`Core/StackGate.lua`、`Core/Keybinds.lua`、`Core/Assist.lua`、`Modules/Custom.lua`、`Modules/Custom_Aura.lua` | 引擎，見下一節 |
| `Core/Presets.lua` | 挑選器「常用預設」的資料（種族技能、防禦技能、藥水與治療石、團隊增益）＋純函式，**每季要對一次**，見「常用預設＋複製到其他專精」 |
| `Core/MasqueShape.lua` | 從我們交給 Masque 的框讀回皮套上的形狀（圖示矩形、遮罩、皮外框），光環格與按鍵鏡射的閃光共用 |
| `Core/Masque.lua` | 圖示外觀＝Masque：登入時的模式快照、單一 Masque 群組、交格子／重套皮（見「圖示外觀：Masque」） |
| `Core/Shape.lua` | 內建圖示形狀（方／圓角／圓）＋陰影：遮罩、邊框襯底、陰影的畫法與幾何（見「圖示形狀與陰影」） |
| `Modules/Resources.lua`（＋`Resources_Defs.lua` 資源定義表與純函式、`Resources_Rows.lua` 一列的更新：符文／氣漩摺疊／精華回充／征戰聖擊鏡射／血量與門檻曲線／條件色曲線）、`Modules/Pips.lua`、`Modules/AuraBar.lua`、`Modules/ResourceConditions.lua`、`Modules/Castbar.lua`、`Modules/Interrupt.lua` | 資源條、自訂格子、引擎寫層數與剩餘時間的光環條（AuraContainer ＋ SetApplicationBar／SetDurationBar／SetDurationText）、條件規則求值（純邏輯）、玩家施法條、斷法就緒，見「資源條與施法條」 |
| `Modules/AssistIcon.lua` | 下一招圖示（面板 `assistIcon`），見「戰鬥輔助」 |
| `Modules/FocusCastbar.lua` | 專注目標施法條（面板 `focuscast`，2026-10-15），見「專注目標施法條」 |
| `Modules/Skyriding.lua`、`Options/Tab_Skyriding.lua`、`Options/SkyridingSettings.lua` | 天空騎術的四列（速度條、旋轉急衝、活力、重新振作）＋旋轉急衝圖示（面板 `skyriding`；接力／獨立擺放、藏起冷卻管理器、每列一個設定視窗），見「天空騎術」 |
| `Options/SettingsWindow.lua` | 「一列一個設定小視窗」的共用殼（資源條每種資源的設定、天空騎術每一列的設定、錨定視窗共用）：框、標題、捲動、貼在設定視窗旁、表單照形狀快取；`configKey` 省略＝每一列自己的 key（錨定視窗） |
| `Options/AnchorWindow.lua` | 錨定視窗（每條／每個面板「錨定」列的「設定」鈕開的）：跟著哪條走、目前接到哪一家、雙九宮格（目標的點＋這條的點）、偏移，見「錨到單位框與具名框」 |
| `EditMode/` | 編輯模式整合：`Geometry.lua`（純函式：放手位置換算回 pos、格線吸附、條對齊）、`Frames.lua`（覆蓋層、選取框、暴雪 Selection 接線）、`EditMode.lua`（拖曳、進出訊號、暴雪設定對話框） |
| `Modules/Timers.lua` | 內建冷卻計時：暴雪不公開的內建冷卻（目前只有薩滿的自然守護者）收觸發訊號自己計時，畫成一格自訂格（`kind = "timer"`），見「內建冷卻（kind = "timer"）」 |
| `Modules/EchoWindow.lua` | 事件視窗：施放後 N 秒才發生的效果畫在那個技能格上（目前只有鮮血的沸點），見「事件視窗（沸點）」 |
| `Modules/ProcDeck.lua`、`Modules/ProcDeckRows.lua`、`Options/ProcDeck.lua` | 觸發牌堆：增強薩四個「洗好的一疊牌」型觸發，疊在冷卻格上或排成資源條下方的列（面板 `procdeck`，2026-10-16），見「觸發牌堆」 |
| `Api.lua` | slash（含 `/mcdm debug`、`/mcdm aura`、`/mcdm glow`、`/mcdm charge`、`/mcdm shortcd`、`/mcdm cs`、`/mcdm echo`、`/mcdm timer`、`/mcdm deck`、`/mcdm release`、`/mcdm perf`、`/mcdm px`）、插件選單、公開 API `MiliUI_CooldownManager`（見「公開 API」） |
| `Tests/` | 離線測試，不進 TOC：`DB_test.lua`、`Layout_test.lua`、`Catalog_test.lua`、`EditMode_test.lua`、`Settings_test.lua`（設定介面的寫入路徑與匯出匯入）、`AuraFlow_test.lua`（只有光環格的條的引擎補位：成立條件六項、forced 新定義、flow 參數與每列的像素預算（照暴雪的換列判準模擬）、group 參數表、簽章與池化、戰鬥中延後、補踢、Relayout 交給 PlaceFlow）、`Custom_test.lua`（自訂項目的新增／刪除挪 id／清單排序（光環格照 order 排；含長條類的條）、依條的 kind 取框（圖示框／長條框／光環持有框各一顆、搬條換框）、長條框的形狀、清條的兩條路、光環長條的 initializeFrame、EndFlush 不收長條、光環格的 Masque（獨立占位框、探針的錨點與 regions、讀回形狀與皮外框進簽章、烘遮罩與外框、外框讀不到退米利邊、讀不到形狀退方形、疊層照冷卻格的皮）、`SPELL_UPDATE_USABLE` 只重算顏色、事件動態註冊的集合）、`Keybinds_test.lua`（按鍵縮寫、動作條格 → 綁定指令；按鍵鏡射：綁定指令參數 → 格號全表、格號登記／撤銷／整張重建、按下／放開的狀態機、2 秒保險、載具與寵物對戰、快捷列插件的按鈕（掃 LibStub、PostClick、OnButtonCreated、後載入的函式庫）、閃光跟著 Masque 皮的遮罩）、`Resources_test.lua`（條件規則求值、資源清單依專精、法力縮寫、面板的 DB 與顯示條件（含自訂格子的面板與「核心 → 自訂格子 → 輔助」的預設錨定）、施法條的時間文字／截字／刻度查表、自訂格子的清單／規劃／容器高度／顯示時機／閘門算式、補齊的職業資源與 AuraBar 的幾何與簽章、列的順序（`ApplyOrder`／`MergeOrder`）、血量列與門檻曲線的點、施法條的暴雪材質、光環／生命事件依列註冊的集合）、`Clickable_test.lua`（可點擊群組：動作判定、簽章去重、收鈕、戰鬥中不建鈕）、`Sound_test.lua`（音效的節流、讀取畫面靜音、「消失又出現」合併抵消、AddAuraSound 對帳（含層數增加：暴雪增益 item 的法術展開、節流進簽章）、充能滿音效的三態轉變與監看表、音效覆寫的讀寫與分組、自訂語音的路徑正規化／增刪改排序／刪除時清掉各設定檔的引用）、`Masque_test.lua`（圖示外觀：設定值的繼承、沒裝 Masque 退回米利、登入快照與重載判斷、交格子／重套皮／戰鬥中補做；皮的形狀與公開 API 的貼圖查詢；發光跟著形狀：沒裝不問形狀、米利模式／方形皮照舊、圓形／六角形皮 × 四種樣式、換皮停乾淨、池化閃光框換回暴雪貼圖、API 讀不到退方形）、`CooldownState_test.lua`（冷卻狀態效果：模式×狀態 → 兩個 alpha、預覽格的 alpha、「真的在冷卻」的判斷順序、ApplyItemAlpha 的明文／秘密／判不出來／編輯模式、自訂框的 ApplyState；法術索引的建表、事件參數分類、同一幀合併、精準重算只跑命中的格；冷卻事件的單一處理器與消費者派送、沒事做不排批次、GCD 開始的精準分類、`cdWork` 的維護）、`Presets_test.lua`（常用預設：過濾、自訂項目的形狀與陣營換主 ID、表的健全性）、`EchoWindow_test.lua`（沸點的狀態機：觸發、重複事件、發光排下一段、接續與結束）、`Timers_test.lua`（內建冷卻：秒數 × 自然和諧 × 專精、觸發去重與重新起算、存檔讀回的過期／重開機檢查、事件與到期的一輪 stub）、`ProcDeck_test.lua`（觸發牌堆：定義表、超幾何機率與顯示格式、翻牌與觸發視窗、跨疊歸屬與漂移、存檔讀回、設定解析、氣漩武器的花層偵測）、`StackGate_test.lua`（層數門檻：閘的算式、外擴量、門檻與換色清單的清洗、設定組合與簽章、假框餵秘密 sentinel 原樣轉交、讀層數的順序與退路、生效狀態只在該看時看、沒設定的格掛勾立刻走、停放與重新放格、長條換色的疊層與暴雪條透明／還原、無損刷新後重調、跟生效發光互斥、預覽走層數樣式）、`Assist_test.lua`（戰鬥輔助：預設值與面板登記、下一招圖示的顯示條件、該不該輪詢、API 回傳的清洗、要亮的格、輪詢與醒目標示的流程（假 ticker／API／索引／Glow）、Glow 的第四種發光、就緒時一直亮的明文／秘密分支、無損刷新掛勾的無事路徑、圖示尺寸）、`Extras_test.lua`（小項：自訂法術的距離／可用上色、自訂圖示的判讀與暴雪 item 的貼圖掛勾、跟著游標的資格／排開／OnUpdate 開關、語音播報要念的字與觸發、長條火花的預設與簽章、增益持續時間換色的三態×條層開關、兩段顏色、`SetUseAuraDisplayTime` 後掛勾與換色、增益持續中不顯示持續時間的三態×條層開關、蓋掉的順序（餵物件／探針／去飽和／充能三種狀態／裝備欄與秘密旗標不蓋）、設定切換）、`Visibility_test.lua`（條的顯示條件：`Vis.Evaluate` 的時機 OR／限制優先與淡出、有敵對目標／飛行騎乘時隱藏／在房屋裡隱藏／休息中隱藏／載具中隱藏的成立與組合（載具中隱藏跟騎乘時隱藏的差別）、五個判斷的秘密值與 API 不在、快照形狀、事件只在客戶端認得時註冊、`PLAYER_UPDATE_RESTING`、寵物對戰全藏（快照的四種回傳、條與每個面板 0、編輯模式不套、三個事件））、`Overflow_test.lua`（格數上限＋溢出：成立條件、截斷位置、接收條順序、兩條溢到同一條、自訂項目與占位計數、佔位判斷（含逐法術占位）、Receivers／Pairs）、`Skyriding_test.lua`（天空騎術：預設值與面板登記、顯示判斷（秘密值／讀不到／德比賽跑／地面上充能全滿／專用動作條／舊插件還載著）、四列照 order 的版面、order 清洗與上下移、活力／重新振作格數、活力底層與文字來源、旋轉急衝秒數與圖示設定、發佈前的欄位搬家（`SR.Upgrade`：每個舊欄位的對應、圖示一律關、冪等）、速度換算／地區最高速度／平滑／換色狀態、旋轉急衝的顯示時機、接力的錨定決定與 Bars 的實際錨點（資源條正常／關掉／收合／沒錨定）、接力不參與排開、獨立擺放照常排開、hideCdm 對條與面板 alpha 的影響）、`Import_test.lua`（從 `Ayije_CDM` 匯入：四條檢視器的位置換算、尺寸與文字、淡出、發光、資源條與條件規則、施法條、自訂群組與跨專精 pending、光環格、覆寫、報告、取名；夾具是使用者存檔去掉角色名的縮小版），用 `lua AddOns/MiliUI_CooldownManager/Tests/<名字>` 直接跑（`check-all.sh` 與 CI 也會全部跑一遍） |

套組裡哪些插件認得本插件、透過哪支 API：見「套組接線」。

引擎的硬規則（對暴雪框不 SetParent／不 Hide、不寫暴雪框的欄位、只後掛勾、秘密值只當傳遞者…）
寫在實作計畫的「引擎契約」一節，動 `Core/` 之前先看。

## 引擎

| 檔案 | 職責 |
|---|---|
| `Core/Catalog.lua` | cooldownID → 法術資料；四條檢視器各自的有序清單。玩家在暴雪面板排的順序自己解 `C_CooldownViewer.GetLayoutData()`（不問暴雪的 DataProvider，那會寫它的快取欄位）；解不開就無感退回類別集合順序。`Bar(key)` 回套好本專精 `order`／`groupOf`／`hidden`、再套格數上限＋溢出的清單（`BarBase(key)` 是不套溢出的那一層）。暴雪設定面板開著時 `IsPaused()`；`CheckFresh` 輪詢版面字串最多每秒一次，**戰鬥中不輪詢**（面板鎖著、專精換不了；標髒的事件路徑照做） |
| `Core/Overflow.lua` | 純函式：格數上限＋溢出到別條的成立條件與截法（`Target`／`Resolve`／`Receivers`），見「格數上限＋溢出到別條」 |
| `Core/Layout.lua` | 純函式 `Compute(items, layout, kind)` → 每格 (x, y, w, h)、容器寬高、容器錨點；`AnchorOf`／`AnchorSide`／`StackTarget` ＝ 錨定的排開（跟著同一條同一邊的往外排，見「錨定的排開」）。不碰任何 WoW API，離線可測 |
| `Core/Anchor.lua` | 錨到外部的框（單位框、具名框）：`anchor.to` 的 `"unit:*"`／`"frame:<名字>"` 解析成框（提供者表、快取、`ADDON_LOADED`／`PLAYER_ENTERING_WORLD` 作廢重算）、解析不到時的備用位置，見「錨到單位框與具名框」 |
| `Core/Viewers.lua` | 四條暴雪檢視器的後掛勾與 item 追蹤（弱鍵表 `frames[item]`）。登入退避重試等檢視器與 `CooldownViewerSettings`；戰鬥外一次把 `cooldownViewerEnabled` 打開；item 的縮放鎖 1。取出（`Track`）**不清樣式簽章**，只標 `rec.reacquired`（`CHEAP_REACQUIRE`，見「進場、換專精」） |
| `Core/Bars.lua` | 一條一個容器 `MiliUICDM_Bar_<key>`，錨定（pos 或錨在別條上；實際貼在誰身上由排開決定，一條變了整疊兩段式重貼）、重排排程、停放、固定格位的占位貼圖、把暴雪檢視器本體釘在容器上；`ReleaseAll` 全部還給暴雪 |
| `Core/SpellIndex.lua` | 法術 → 格子的索引（明文 spellID → 認領中的暴雪 item／放好的自訂法術；目錄變了當場重建，`Bars` 排版結尾只在認領變了（`Bars.claimsChanged`）或 `SI.dirty`（目錄重建、收養、自訂法術換覆寫）時重建），與「這次 `SPELL_UPDATE_COOLDOWN` 只要重算哪幾格」的判斷（純函式 `Classify`／`ClassifyGCD`；讀不懂一律全掃）。**`SPELL_UPDATE_COOLDOWN` 唯一的處理器**在這裡：分類一次、合併、延一幀交給消費者（`SI.Subscribe`：Decorate、Custom），全部消費者都沒事做（`wants`）時連分類都不做，見「冷卻狀態效果」 |
| `Core/Decorate.lua`（＋`Decorate_Bars.lua` 長條的名字與版面／暴雪樣式／漸層、`Decorate_Rings.lua` 圓環顯示、`Decorate_Tooltip.lua` 滑鼠提示） | 邊框（自己的 overlay 框上）、圖示縮放、轉圈色、GCD 轉圈、去飽和、長條外觀、冷卻狀態效果（暴雪 item 的 alpha 唯一出口 `ApplyItemAlpha`）；每 item 一個簽章，同簽章跳過；簽章之前先比**前置鍵**（八個純量，見「設定讀取的 memo 與前置鍵」），八欄全等連 `SpellStyle`／簽章都不算；剛重新取出而簽章（或前置鍵）相同 ⇒ `Reattach` 只補暴雪取出時會重設的那一樣（倒數數字開關）。`SetCooldown` 後掛勾的倒數色＋formatter 照「樣式那包＋哪一段」去重，轉圈色與邊緣暴雪每次都重寫、照舊每次蓋 |
| `Core/Text.lua` | 倒數／充能／層數：改暴雪自己那幾顆 FontString 的樣式，從不寫字（為什麼見檔頭）。字型分兩層：通用字型（`font`，主題／條）＋每段文字自己的 `font`（倒數、充能、層數、按鍵文字、長條的 `bar.nameFont／timeFont`、施法條 `castbar.font`、資源條與自訂格子 `resources.textFont`），值 `"INHERIT"`／沒存＝跟隨通用字型（`ns.Media.ElementFont`） |
| `Core/Visibility.lua` | 顯示條件與淡出，一律 `SetAlpha`；容器與每個認領中的 item 一起套（自訂項目的框是容器的子框，跟著容器的 alpha）。判斷快照（`Snapshot`）一輪只建一次往下傳；`Refresh` 只套容器、`Apply` 再加 item、`ApplyPanels` 只套面板。條件模型見「顯示條件」 |
| `Core/Glow.lua` | 觸發發光接管（`ActionButtonSpellAlertManager` 後掛勾）、就緒發光（探針）、無損刷新邊框色；發光一律畫在 overlay 底下自己的宿主框上。無損刷新的兩支後掛勾是「本體一律 `ns.Guard`」的唯一例外（每幀叫，無事路徑只查表＋比布林；狀態變了才進 Guard） |
| `Core/StackGate.lua` | 層數門檻：增益「層數到 N 才發光」與增益長條「層數到 N 換色」（閘＋裁切框，秘密層數也成立），見「層數門檻發光＋長條層數門檻換色」 |
| `Core/Sound.lua` | 音效：就緒音效（吃就緒探針的訊號）、充能滿音效（跟充能滿了發光同一套判斷、自己的監看表）、暴雪增益 item 的出現／消失（暴雪警示呼叫點的後掛勾＋下一幀合併）、光環格與暴雪增益 item 的 `C_UnitAuras.AddAuraSound` 登記對帳（出現／消失／層數增加）；節流、讀取畫面靜音 |
| `Core/Keybinds.lua` | 法術／物品 → 動作條格 → 綁定鍵 → 縮寫，畫在 overlay 一角；按鍵鏡射（綁定指令的後掛勾 → 格號 → 那幾格亮一層白；快捷列插件的按鈕走 PostClick 後掛勾，見「按鍵鏡射」） |
| `Core/Assist.lua` | 戰鬥輔助：自己輪詢下一招建議（`C_AssistedCombat.GetNextCastSpell`），醒目標示畫在索引查到的格子上；建議變了廣播 `AssistSpellChanged`（見「戰鬥輔助」） |
| `Core/Cursor.lua` | 跟著游標的自訂圖示群組：資格判斷、共用 driver 框的 OnUpdate（只在有這種條而且看得到時掛），見「小項」 |
| `Core/Clickable.lua` | 可點擊的自訂圖示群組：每格蓋一顆透明的 secure 鈕（屬性戰鬥外寫好、寫入走 `ns.Write`＋簽章去重），見「可點擊的自訂群組」 |
| `Modules/Custom.lua`（＋`Custom_Aura.lua`：光環格的持有框／容器／按鈕樣式、飾品欄增益、光環格的 Masque、引擎補位） | 自訂項目：光環格（持有框＋AuraContainer）、自訂法術／物品的圖示框；放在長條類的條上時換成長條框／長條版的光環按鈕；每一格都是 Bars 的一個 entry。冷卻／數量／可用／距離事件依生效清單動態註冊（`CU.SyncEvents`，沒有非光環項目就一個都不聽）；`SPELL_UPDATE_USABLE` 只重算顏色（`rec.colorDirty`） |

登入流程：`PLAYER_LOGIN` → DB → `Loaded` → Catalog → Viewers → Custom → Glow → Sound → Keybinds → Bars
→ Interrupt → Resources → Pips → Castbar → FocusCastbar → Assist → AssistIcon → Skyriding → Visibility → Cursor（`Core/Init.lua` 的 `ns.StartEngine`）。
換設定檔／專精：清樣式簽章、重讀目錄、全部重排、重套 alpha，不需要 /reload。
任何一步 `Init` 拋錯 ⇒ `ns.EngineFailed`：`Bars.ReleaseAll` 把冷卻管理器還給暴雪，聊天框印一行。

### 訊號流

```
暴雪：取出 item／RefreshLayout／Layout／SetCooldownID／ClearCooldownID／光環上下
  └─ Viewers 的後掛勾（ns.Guard）：更新弱鍵表上的身分，丟訊號
       ├─ Layout 後掛勾：當場用上次的格子快取把 item 放回去（Bars.Reapply，不重算，避免閃一幀；
       │    alpha 用這條上次套的 Visibility.Current，不再每顆建一次 Snapshot）
       └─ Bars.RequestSource → 受影響的條標髒（取最高等級）：來源條、認領著它的 item 的條、
            從它拉法術的條（groupOf）；設定變了才 RequestAll。目標集合快取到下一輪 Flush（gen ＝ Bars.flushes；
            RequestAll 與設定頁 ApplyEngine 當場作廢；Flush 執行中不寫）
            └─ 排程：同一幀合併成一次 C_Timer.After(0)；兩次排版至少隔 0.1 秒
                 └─ Flush（暴雪設定面板開著就等它關）
                      Catalog.CheckFresh（最多每秒讀一次版面字串，戰鬥中不輪詢）→ Visibility.Snapshot 一次
                      → 每條：Catalog.Bar ∩ 作用中的 item → Layout.Compute → Visibility.Refresh（容器 alpha）
                      → item ClearAllPoints＋SetPoint(TOPLEFT, 容器, x, -y)＋SetSize → Decorate.Apply（前置鍵 → 簽章）→ ApplyItemAlpha
                      → 認領序列（id／框／停放）跟上一輪比，變了才記 claimsChanged
                      → 沒被認領的 item 停到畫面外（alpha 0、錨 UIParent (-10000, 10000)）
                      → 認領變了或 SI.dirty 才 SpellIndex.Rebuild
                      → Visibility.ApplyPanels（只剩面板：這一輪沒排的條顯示條件沒變——條件一變 Visibility 自己會 ApplyAll）
```

### 髒標記三級

| 等級 | 內容 | 戰鬥中 |
|---|---|---|
| membership | 哪些 item 在哪條（清單、收合、隱藏） | 照做 |
| layout | 格位座標（設定值變了） | 照做 |
| structure | 容器的錨點、strata、顯示 | **記帳**，`PLAYER_REGEN_ENABLED` 補做 |

前兩級做的事其實一樣（重取清單很便宜），分開只為了讓呼叫端講清楚意圖。item 不是保護框，
戰鬥中照樣 SetPoint；容器層的 SetPoint／SetSize／Show／Hide 一律走 `ns.Write`。

### 進場、換專精：暴雪正在顯示的才是真相

冷卻管理器的毛病多半「不報錯但畫面壞了」，而且集中在**進副本、被系統換專精（排隨機隊伍自動換成補師／坦克專精）、
天賦切換**這幾個時刻：暴雪會重套編輯模式版面、把整條檢視器的框放掉重取（可能生出全新的框），
而 `C_CooldownViewer` 的 API 在那幾幀回的東西不一定是最後的樣子。四道防線：

| 防線 | 位置 | 做什麼 |
|---|---|---|
| 收養 | `Catalog.Adopt(live)`，`Bars` 每次排版前叫 | 作用中、有 cooldownID 的 item 就是暴雪正在顯示的東西（暴雪只替已學會、屬於該類別的 id 設身分）。我們自己重建的清單漏了它 ⇒ 收進那條檢視器的清單尾端（照暴雪的順序），**不會因為清單過期就整格停到畫面外**；同時排 0.5／1.5／3 秒的重讀，乾淨的一輪之後額度還原 |
| 整套重來 | `Bars.Resync(reason)` | `PLAYER_ENTERING_WORLD`、`LOADING_SCREEN_DISABLED`、`ACTIVE_TALENT_GROUP_CHANGED`、`PLAYER_TALENT_UPDATE`、`TRAIT_CONFIG_UPDATED`、`EDIT_MODE_LAYOUTS_UPDATED`、專精變了 ⇒ 0／0.5／1.5／3 秒各做一輪：樣式簽章清掉、清單重讀、結構級重排。同一波事件合併成一組；事件處理器只排計時器 |
| 縮放稽核 | `Viewers.EnsureScale`，排版與同步放回時叫 | 讀一次 item 的縮放，不是 1 就壓回去並記一筆（後掛勾理論上擋得住，擋不住的那次要留下紀錄） |
| 套皮插件讓位 | `Core/Compat.lua` | 見下 |

**取出時不沿用舊身分**：`Viewers.Track` 讀 item 當下的 cooldownID（池子回收時暴雪已清掉，通常是 nil，同一輪的
`SetCooldownID` 後掛勾補上）。沿用上一輩子的身分的話，檢視器藏著時（`RefreshLayout` 不叫 `RefreshData`）那顆框會頂著舊身分被認領。

**取出時不整套重裝飾**（`Viewers.CHEAP_REACQUIRE = true`，2026-10-04）：暴雪每次 `RefreshLayout`（增益上下就有）把整條池子放掉重取，
以前 `Track` 會清樣式簽章 ⇒ 每顆都走完整 `Decorate.Apply`。現在 `Track` 只標 `rec.reacquired`；身分後掛勾在這個旗標下也不清簽章
（池子回收把 cooldownID 清成 nil、同一輪再設回來，永遠是「nil → id」——真的換了法術時簽章裡的 id 不同，照樣完整重套）。
`Decorate.Apply` 簽章命中而且 `reacquired` ⇒ `Decorate.Reattach`：只補暴雪取出時（`CooldownViewerMixin:OnAcquireItemFrame` 的
`SetTimerShown`）重寫、我們又沒有後掛勾的**倒數數字開關**（`SetHideCountdownNumbers`）。其他取出時的重設——縮放（SetScale 後掛勾）、
長條內容（SetBarContent 後掛勾）、長條寬（Bars 放格的 SetSize）、錨點（放格）、滑鼠與顯示（不歸我們管）——各有接手的地方，
查證清單寫在 `D.Reattach` 上面。`CHEAP_REACQUIRE = false` 回到舊行為；`/mcdm debug` 印它的值與 Reattach 次數。

**圖示套皮插件（`Core/Compat.lua`）**：另一支插件會在每次 `RefreshLayout` 把還沒套過的 item 交給皮膚函式庫（重設遮罩／
texcoord、補外框圖，尺寸照套皮當下的 item），item 尺寸變了會重套，但戰鬥中與插件限制生效時跳過。兩邊在同一批框上
輪流蓋：登入那批相安無事，之後暴雪生出的新框就成了「它的皮＋我們的格子」的混合體（圖示比格子大、外面一圈深色框、
數字是原生字型）。圖示的長相是本插件的主題在管，所以四條檢視器都請它跳過：item 一取出就蓋上它自己的「已套皮」印記。
這是「暴雪框上一個欄位都不寫」的**唯一例外**（那個欄位只有它讀，而且它有載入才寫）；它改印記名字這裡就靜默失效。

**順序保護：暴雪換專精時會自己把順序洗成預設（`Core/Catalog.lua`「順序保護」那節，2026-10-20）**：暴雪的資料提供者
（`CheckBuildDisplayData`）每次重建都拿當下的類別集合去對作用中版面的存檔順序——集合沒有的刪掉、集合有的照預設接後面，
**寫回版面、下一次 SaveLayouts 就存檔**。被系統換專精的那段時間集合還是另一個專精的（上面收養那條、`/mcdm debug` 的
「暴雪清單(API)」），一對就把新專精排好的順序洗成預設；暴雪自己的檢視器一樣中招，插件也寫不回去（`SetLayoutData` 只准 untainted）。
實例：惡魔獵人用復仇排追隨者地城、職責選輸出，進本被換成噬滅（那時暴雪的冷卻管理器本身就是壞的）、出本換回復仇，復仇的核心與增益整排變回預設順序。
做法是**記住玩家排的順序**（SV `layoutGuard[角色][specTag]`）：面板外暴雪只會接新的、刪不存在的，不會動既有 id 的先後，
所以「面板外先後變了或少了 id」就沿用記住的；面板裡拖過（`CooldownViewerSettings.BeginOrderChange`）、換了版面（layoutID）、
這次登入第一次看到而且 id 沒少只差先後（同一隻角色在別台電腦排過）才照收。沿用中打開暴雪面板會提示一次（面板裡是洗過的那份，
在那裡拖任何一格就改回以面板為準）。`/mcdm debug` 的「順序保護」那行與 `[order]` 診斷記錄看得到。
**已經被洗掉的救不回來**（這版之前沒有記），玩家要重排一次；之後才受保護。被換專精期間集合本身是錯的（只看得到兩個專精共有的技能），
這個擋不了。

**診斷記錄（`Core/Diag.lua`）**：上面每一道防線出手都記一行（`[adopt]`／`[resync]`／`[scale]`／`[order]`／`[viewer]` 檢視器被暴雪
藏起來或顯示回來），存在 `MiliUI_CooldownManager_DB.diag.log`（最近 120 行，跨登入保留）。`/mcdm debug` 印最近 6 行，
並把整份輸出＋**每顆 item 的現況**（身分、顯示、alpha、縮放、尺寸、錨在誰身上、誰認領）存進 `diag.dump`——
畫面壞掉時打一次 `/mcdm debug` 再 `/reload`，事後可以直接從 SavedVariables 讀。
打過 `/mcdm debug` 之後設定視窗多一個**「除錯」分頁**（這次登入期間一直在、打完直接切過去）：同一份輸出＋完整診斷記錄放在
可捲動的唯讀文字框，「全選」→ Ctrl+C 就能貼給作者，玩家不必去翻存檔；「重新產生」不印聊天框。item 那幾行另帶
法術／覆寫 ID、充能（「充能旗標」＝暴雪資料說可以有、現在只有一次）、**冷卻框 alpha、藏GCD、增益中（改餵冷卻）**——
「就緒發光會亮、倒數不顯示」看這幾欄。

**充能旗標不等於有充能**：暴雪資料的 `charges` 是「這招可以有充能」，天賦給第二次的技能（武器戰法術反射）沒點也是 true。
隱藏 GCD 轉圈與「增益期間改餵冷卻」原本照旗標問 `GetSpellChargeDuration`，單次的回充永遠是零 ⇒ 冷卻框一直透明
（2026-10-04 回報，匯入 Ayije 帶進 `hideGCDSwipe` 才踩到）。現在一律過 `Decorate.IsChargeSpell`（問 `maxCharges > 1`，秘密時沿用同一招上次的明文）。

### 設定讀取的 memo 與前置鍵（效能修整 E2，2026-10-04）

一輪排版裡同一份設定會被讀很多次（每條的 `Catalog.Bar`、`BarHasAuraSlot`、`CustomEntry` 在迴圈裡、每顆 item 的 `SpellStyle`＋簽章）。
四個快取，規矩一樣：**作廢點放在寫入的出口**（世代計數），另加 `GetTime()` 每幀戳記當第二道保險（漏一個作廢點最多錯到這一幀結束）；
讀不到 `GetTime`（離線測試）就不 memo。回傳的表**呼叫端不准改**（同一幀的其他呼叫拿到同一張；現有呼叫端都只讀）。

| 世代 | 作廢點（寫入出口） | 誰在讀 |
|---|---|---|
| `DB.overrideGen` | `SpecSpells`／`OverrideTable` 的 `create=true`、`SetOverride`（含清掉那條）、`DropOverrideTable`、`ClearOverrides`、`ResetOverrides`；自訂項目的每一個寫入（`TouchCustom` 一併 +1）；`Activate`（換設定檔）、`ResetProfile`、`ImportProfile`、換專精；直接改表的 `Sound.CustomRemove`、`Import.ResolvePending` 自己叫 `DB.TouchOverrides` | `Catalog.Replacements`、Decorate 的前置鍵 |
| `DB.customGen` | `CustomList`／`ScopeList` 的 `create=true`（`AddCustom`／`AddCustomTo`）、`RemoveCustom`、`MoveCustomScope`、`CopyCustomEntry`、`SetCustomBar`、`DeleteBar`、`Activate`、`ResetProfile`、`ImportProfile`、換專精；設定頁直接改 `hideUnknown` 叫 `DB.TouchCustom` | `DB.EffectiveCustom`、`Catalog.CustomInfo` |
| `Catalog.buildGen` | `Build` 成功（`C.info`／`C.placed` 換新）、`Adopt` 收養（原地改） | `Catalog.Replacements` |
| `Bars.flushes` | 每輪 `Flush` 開頭 | `Catalog.Overflow`（溢出結果一輪算一次；見「格數上限＋溢出到別條」） |
| `Decorate.styleGen` | `InvalidateAll`（`resolved[barKey]` 只靠 generation 作廢，沒有單獨清的地方） | Decorate 的前置鍵 |

- `DB.EffectiveCustom`：鍵＝customGen＋戳記＋專精＋設定檔。`Catalog.CustomEntry` 改查跟著它的那張 `byID` 表（不再線性掃）。
- `Catalog.CustomInfo`（自訂項目的 `Info`）：同一組鍵，換了就整張丟掉重建。
- `Catalog.Replacements`：鍵＝overrideGen＋buildGen＋戳記＋這個專精的表；`hidden` 寫入都經過 `SpecSpells(true)` ⇒ 也作廢。
- `DB.OverrideTable` 只回表（以前第二個回傳值是閉包，每讀一次覆寫配置一個）；整張拿掉走 `DB.DropOverrideTable`。
- **前置鍵**（`D.PreKeyMatch`／`D.PreKeyStore`，存在 rec 上）：styleGen、overrideGen、cooldownID、寬、高、`rec.replacing`、barKey、
  `Masque.Active()`；`rec.decorated` 是 nil（任何強制重套）一律不中。命中 ⇒ `applyPre`＋（剛重新取出就 `Reattach`）＋return；
  不中照舊算簽章，簽章命中或套完都把八欄寫回。預覽格不走前置鍵。條層設定（`SpellStyle` 退回 `ns.Setting` 的值）不在八欄裡：
  條層設定變了一律經過 `InvalidateAll`（設定頁 0.2 秒合併後的 `ApplyEngine`、換設定檔／專精、Masque 變了、整套重來）。
- **倒數色去重**（`AfterCooldown`）：`rec.acStyle`（上次套的 `rec.style` 參照）＋`rec.acAura`（增益那一段與否）都沒變就不再
  `ApplyPhaseColor`。暴雪 `RefreshSpellCooldownInfo` 每次都 `SetSwipeColor`、`CooldownFrame_Set` 每次都 `SetDrawEdge` ⇒ 這兩樣不去重；
  倒數字色與 formatter 整個檢視器沒有一處寫 ⇒ 可以去重。作廢：`Apply` 換了 `rec.style`、增益旗標變了、`Reattach`。
- 長條名字的秘密字串那一支 diag 每個 cooldownID 只記一次，`PLAYER_ENTERING_WORLD` 清掉重記。

### 效能計數（`/mcdm perf`，`Api.lua`）

計數器是各模組表上的整數（熱路徑只有 `+ 1`，不配置、不新增 OnUpdate／輪詢），`Api.lua` 只負責讀、相減、印：

| 計數 | 加在哪 |
|---|---|
| `Bars.flushes`／`relayoutBars`／`requestSource`／`requestSourceHit`／`reapplyItems` | `Flush`／`Relayout`（條，面板不算）／`RequestSource` 入口／目標快取命中／`Reapply` 放回一顆 |
| `Visibility.snapshots` | `Snapshot()` |
| `Decorate.applyCalls`／`applySkipped`／`applyPre`／`applyReattach` | `D.Apply` 入口／簽章命中／前置鍵命中（連簽章都沒算；跟 `applySkipped` 不重疊）／簽章或前置鍵命中而且剛重新取出（`D.Reattach`） |
| `Decorate.setCooldownHooks`／`afterCooldownWrites` | `OnSetCooldown` 入口／`AfterCooldown` 的倒數色＋formatter 真的重寫（去重沒擋下；轉圈色與邊緣每次都蓋，不算） |
| `Glow.pandemicCalls`／`pandemicChanges` | `OnShowPandemic`／`OnHidePandemic` 入口／狀態真的變了 |
| `Custom.updates`／`colorOnly` | `UpdateSpell`／`SPELL_UPDATE_USABLE` 只重算顏色的那條（`Flush` 的 `colorDirty` 分支，跟 `updates` 不重疊） |
| `Resources.mirrorTicks`／`valueFlushes` | `MirrorTick`／事件 Flush 只重畫值的那一支 |
| `SpellIndex.gcd` | 精準的批次裡帶「GCD 開始」的次數（`SI.GCD_PRECISE`） |
| 既有：`SpellIndex.rebuilds／precise／full`、`StackGate.feeds`、`Cursor.ticks`；現況值：`Glow.Counts()` | — |

- `/mcdm perf`：每個計數「自上次重設以來」的總數、每秒、子計數佔母計數幾 %；最上面一行是 `C_AddOnProfiler.GetAddOnMetric`
  （近期平均／本次登入平均／首領戰平均／單幀尖峰，欄位沒有就跳過，全部 `pcall`）與記憶體（**只有這支手動指令**叫
  `UpdateAddOnMemoryUsage`：全堆掃描）。輸出存進 `diag.perf`（`/reload` 後可讀；另一個欄位，`/mcdm debug` 不會洗掉它）。
- `/mcdm perf reset`：**記基準、印的時候相減**，不把計數器歸零——`Bars.flushes` 同時是排版世代（`rec.claimGen`），歸零會撞號。
- `/mcdm perf log`：切換 `MiliUI_CooldownManager_DB.perfLog`（預設關）。進戰鬥記一份基準（重用同一張表），
  開著時脫戰印一行「這一場 N 秒：Flush N、Apply N（跳過 N）、SetCooldown N（寫 N）…」。
- 格式化是純函式 `ns.PerfLines(counters, elapsed)`／`ns.PerfSummary`（`Tests/Extras_test.lua` 第 8 節）。

## 編輯模式

進暴雪的編輯模式，每條容器上蓋一層**自己的覆蓋層**（1px 職業色邊、左上角條名、
需要時一行黃字提示），底下是藍色選取框，拖選取框就是拖整條。

| 條 | 選取框 | 拖的是什麼 |
|---|---|---|
| 四條暴雪檢視器 | 暴雪自己的 `viewer.Selection`（編輯模式勾了「冷卻管理器」才顯示）；沒顯示時改用我們自己的 | 我們的**容器**（檢視器本體釘在容器上，跟著走） |
| 自訂條 | 自己借 `EditModeSystemSelectionTemplate` 建的（容器一建好就建、`pcall`＋自畫藍框備援、`OnMouseDown` no-op） | 容器 |

- **拖曳**：手動游標差值（不用 `StartMoving`）。放手時把容器**錨點那一邊**（`Bars.AnchorPoint(key)`，
  版面算出來的 TOP／BOTTOMLEFT…）換算回 `bars[key].pos = { point = 原本的 pos.point, x, y }`
  （`EditMode.ReadPos`，`Tests/EditMode_test.lua` 覆蓋六種錨點 × CENTER／BOTTOM），
  `SetUserPlaced(false)`，排結構級重排讓 `ApplyStructure` 照存檔重貼。拖曳中 `ns.dragging = key`，
  重排與 `PinViewer` 跳過那條；放手、離開編輯模式、進戰鬥一律清掉。
  放手後廣播 `BarMoved(key)`（之後的設定頁用）。
- **吸附**：拖曳中離吸附點 4（UIParent 座標，固定、不隨格距放大）以內才吸。先對齊本插件其他條的邊／中心（左貼左、右貼右、並排、中心對中心，上下同理；跟著拖的這條走的不算）；那一軸沒得對，而且暴雪編輯模式的格線**看得到**時，才把容器的錨點那一邊吸到格線上。開關照暴雪編輯模式的「吸附」，設定視窗開著時一律開；Shift 按著不吸。
- **方向鍵微調**：滑鼠停在條的選取框／點擊層上按方向鍵移 1、Shift＋方向鍵移 10；跟著別條的改錨定偏移。設定頁「錨定」一節沒跟隨時有「位置 X／Y」數字框。
  放手時再走 MiliUISnap 跟套組其他框對齊（`cdm:<key>`，只做 align、同組互不對齊）。
- **拖了就脫離錨定**：錨在別條上的條（`anchor` 是表）一開始拖就把現況換算成 pos、`anchor = false`。
  進編輯模式時這種條的條名後面有一顆白色「!」記號（方框＋驚嘆號的貼圖 `Media/hint-mark.png`，不吃滑鼠），滑過這條本來就有的 tooltip
  （暴雪選取框的系統名／點擊層的操作說明）最下面接一行黃字「拖曳會解除跟隨「核心技能」」，前面是同一顆記號染黃；放手後消失。
  （原本是蓋在條底部的一整行黃字；疊在一起的條會互相蓋住、也擋住樣式，2026-10-19 改成記號＋tooltip。）
- **暴雪的系統設定對話框**：點到四條檢視器時藏掉（它的尺寸／方向／間距跟我們的設定不同步）。
  **不 Hide**（Hide 會從我們的執行跑暴雪的 OnHide、寫 `attachedToSystem`）：後掛勾 `AttachToSystemFrame`
  當場 `SetAlpha(0)`＋`EnableMouse(false)`，對話框與每個吃滑鼠／滾輪的子孫都關、記下來；下一次
  `AttachToSystemFrame` 的系統不是四條之一、或離開編輯模式時照記錄還回去。第一次藏時聊天框印一行
  「冷卻管理器的設定在 /mcdm，或點一下藍框開那條的設定」。對話框的內容、欄位與 `Settings` 列不碰。
- **編輯模式裡每條全亮**：顯示條件（沒目標淡出、騎乘隱藏…）在編輯模式中不生效，離開後恢復。
- **空條**：沒 buff 的條容器可能只有 1×1，覆蓋層與選取框至少一格（`layout.size`）大，照樣拖得動；
  樣板內容（假圖示）留給 D／E 階段的預覽。
- **進出訊號**：三重（管理視窗 OnShow/OnHide、`EnterEditMode`／`ExitEditMode` 後掛勾、
  `EventRegistry` 的 `EditMode.Enter`／`Exit`），全部冪等，處理器只改旗標、工作延一幀；
  再加暴雪「冷卻管理器」勾選框的 `RefreshCooldownViewer` 後掛勾（決定四條用哪個選取框）。
  覆蓋層／選取框的顯示收起走 `ns.Write`（容器在保護鏈上就記帳，脫戰照**當下**狀態重跑）。
  進戰鬥那一刻（`PLAYER_REGEN_DISABLED`，鎖定還沒生效）拖曳中就當場收掉、容器放回存檔位置、不寫 db。

### 為什麼暴雪的 Selection 用 SetScript

引擎契約是「只後掛勾」。唯一例外是四條檢視器 `Selection` 的 `OnDragStart`／`OnDragStop`：
暴雪原本的腳本會叫系統框自己 `StartMoving`，放手後把位置寫進暴雪的編輯模式版面。後掛勾只能多做、
不能讓它不做——讓它做了，檢視器會被拖離容器、位置進暴雪版面，下一幀又被 `PinViewer` 釘回來。
所以整條換掉，改拖容器。`OnMouseDown`（暴雪的 `SelectSystem`）不動。
暴雪 Selection 上**其他**東西一律不碰：不呼叫它的 `ShowHighlighted`／`Hide`（會寫它的欄位），
只 `SetAllPoints` 到覆蓋層。

## 設定介面

`/mcdm` 開 700×520 的設定視窗。左欄：條（四條檢視器＋自訂群組＋「＋ 新增群組」）、資源條、施法條、戰鬥助手、
全域（主題／設定檔／關於）。**所有選項即時生效，沒有一個要 /reload。**

| 檔案 | 內容 |
|---|---|
| `Options/Panel.lua` | 視窗殼、頁面登記（懶建、頁面快取不丟）、`SyncBarPages`（自訂群組跟著設定檔登記頁面）、`ApplyEngine`（真實條 0.2 秒合併套用）、換設定檔／專精時重讀目前那頁 |
| `Options/Sidebar.lua` | 左欄（自訂群組多時滾輪捲）、新增群組（選類型→取名）、右鍵改名／刪除、預覽拖曳的放置目標 |
| `Options/Specs.lua` | 表單規格（版面／圖示／文字／效果／顯示條件／錨定）與接線：ctx、跟隨遮罩、右鍵重設、覆寫數 |
| `Options/Tab_Bar.lua` | 一條一頁（四條檢視器與自訂群組共用）：標題列、預覽、說明、表單；開暴雪面板 |
| `Options/Preview.lua` | 預覽即編輯器（見下） |
| `Options/Picker.lua` | 預覽最右邊「＋」的挑選器；自訂項目的「適用範圍」下拉列（`Picker.ScopeRow`，新增彈窗與逐法術面板共用文字） |
| `Options/SpellPopover.lua`（＋`SpellPopover_Tabs.lua` 音效分頁的三件／沸點／自訂文字／文字分頁／圖示分頁、`SpellPopover_Popups.lua` 複製到其他專精與自訂圖示彈窗） | 逐法術面板（自訂項目多「適用範圍」與「未學會時不顯示」）；目前那一格是 `Pop.cur`、建列時的分頁游標 `Pop.buildTab／buildSub／buildGroup`（三支共用） |
| `Options/Tab_Theme.lua` | 全域主題（跟條頁同一支 builder） |
| `Options/Tab_Profile.lua` | 設定檔：切換／新增／複製／改名／刪除／恢復預設、依專精切換、匯出／匯入（審閱後建成新的一份） |
| `Options/Tab_Resources.lua`、`Options/ResourceSettings.lua`、`Options/ResourceConditions.lua`、`Options/HealthThresholds.lua`、`Options/ResourcePreview.lua` | 資源條頁、每種資源自己的設定視窗（頁上每列「設定…」開的）、視窗裡的條件規則編輯器、血量門檻彈窗、自訂格子／自訂列分頁上方的預覽框 |
| `Options/Tab_Castbar.lua` | 施法條頁（頁首「預覽」、「材質」上方的內嵌樣本條） |
| `Options/Tab_FocusCast.lua` | 專注目標施法頁（頁首「預覽」：十秒假施法、當重要法術；「材質」上方的內嵌樣本條＋六顆狀態按鈕） |
| `Options/Tab_Assist.lua` | 戰鬥助手頁：下一招醒目標示（主題層）＋下一招圖示（面板 `assistIcon`），見「戰鬥輔助」 |
| `Options/ClickLayer.lua` | 視窗開著時畫面上每條蓋一層透明點擊層，點了切到那條的頁面並閃職業色邊 |

### 條的頁面

- **預覽即編輯器**：自己的假框、真實尺寸（`ns.Layout.Compute`），外觀走 `ns.Decorate.ApplyPreview`
  （跟真實條同一套邊框／縮放／轉圈色／文字樣式，簽章函式共用）。奇數格冷卻中（轉圈、「15」、去飽和），
  技能印充能「2」、增益印層數「2」；長條跑十五秒循環。太寬水平捲動、太高垂直捲動（上限 170）。
  - 左鍵：逐法術面板。中鍵：**移除**（`Preview.Remove`，不問）。對使用者只有「移除」這一個動作——
    設定面板上有什麼，畫面上就有什麼；他不在意東西有沒有從暴雪的冷卻管理器拿掉（使用者 2026-09-30 定案）。
    暴雪清單上的法術記進 `spells[spec].hidden`（暴雪那邊不動、逐法術設定留著），自己用「＋」加的項目整筆刪掉
    （`hidden` 對自訂項目無效，`Catalog.Bar` 不看）。**移除的不畫在預覽上**，加回來一律走「＋」：挑選器第一區
    把被移除的（不分原本在哪條）灰階列在後面，點一下還原並放進這條（`Picker.PutInto`）。
    逐法術面板的按鈕是「從這條移除」＋「還原此法術」。
  - **天賦沒點的**（2026-10-21，NGA 回報：治療武僧團隊本點青龍、傳奇鑰石點朱鶴，換天賦後新出的永遠排到最後）：
    暴雪的類別集合兩套天賦的法術都給、`isKnown` 標出沒學的；暴雪自己的檢視器只替學會的建框，它的設定面板把沒學會的畫灰、照樣佔位。
    我們照做：真實條（`Catalog.Bar`）照舊不收，設定頁那份（`withHidden`，來源是 `Catalog.allLists`）連沒學會的一起列、照完整順序排在它的位置，
    預覽圖示**去飽和**（`Catalog.Unlearned`；同暴雪面板、同沒學會的自訂法術；不加暗 0.35——暗格是「設定讓它不上畫面」，灰是「沒學會」），
    提示寫「目前的天賦沒點…點了這個天賦就出現在這裡」，不拿來演示效果；照樣能拖、能移除。挑選器「已在暴雪冷卻管理器」那區不列別條的灰格。
    以前的根因：拖曳寫回只寫預覽上看得到的格，沒學會的被洗出 order ⇒ 換回天賦時「沒列到的接在後面」。現在寫回一律
    `Catalog.MergeOrder(舊, 新)`：預覽上沒列到的（別的範圍的自訂項目、拉去別條的）錨在舊順序的鄰居後面、不丟。
    已經被洗掉的舊 order 救不回來：玩家要在設定頁把灰格拖回想要的位置一次。
  - 拖曳（3px 門檻）：職業色插入線、其他格變暗 0.5，放手寫 `spells[spec].order[key]`（完整清單，跟舊的合併）；
    拖到左欄的自訂群組上＝`groupOf`，拖回原本的檢視器上＝清 `groupOf`（可放的按鈕亮職業色邊）。
    長條只能拖進長條群組、圖示只能進圖示群組。光環格跟其他格一樣，可以拖到條上任何位置、任何格也能插到它前面。自訂項目拖到左欄任何一條上（圖示類、長條類都收）＝改它的 bar。
  - 「＋」：挑選器（已在暴雪冷卻管理器的別條項目，點了拉進來；要先去暴雪面板加的候選池＋開面板鈕；
    自訂 ID：光環格／法術／物品／裝備欄位，見「自訂項目與效果」；第五顆「背包物品」開清單彈窗，見下）。暴雪面板開著時整個鎖住，`CatalogResumed` 自動重讀。
  - **適用範圍**（自訂項目，見「四層範圍」）：
    - 新增時（自訂 ID 的光環／法術／物品輸入彈窗、裝備欄位彈窗、常用預設的清單彈窗）底部一列「適用範圍」下拉：
      戰隊（所有角色）／這個職業／這個角色／這個專精，下一列灰字說明（戰隊：用這份設定檔的每個角色、每個專精都看得到，設定只有一份；
      職業：這個職業的所有專精都看得到；角色：這個角色的所有專精都看得到，其他角色看不到；專精：只有這個專精）。每次開回到那一種的預設：藥水與治療石、團隊增益、裝備欄位、種族技能＝戰隊；
      防禦技能＝職業；手動輸入 ID（光環／法術／物品）＝專精；背包物品＝戰隊。
    - 逐法術面板（自訂項目才有）「一般」分頁最上面同一個下拉＋灰字，切換走 `DB.MoveCustomScope`；**往窄搬**（戰隊 → 職業／角色／專精、
      職業 → 角色／專精、角色 → 專精）先跳確認窗（其他專精／其他角色會看不到；字由 `Pop.NarrowScopeText` 照起訖挑，角色 → 專精另有一句，
      見「四層範圍」）。寬層（戰隊／職業／角色）的法術多一列勾選「未學會時不顯示」（`hideUnknown`）＋灰字。
      底部說明照範圍換字（「這裡的設定是這個職業的所有專精共用的同一份」「這裡的設定只給這個角色用，每個專精共用同一份」等），「複製到其他專精」只給專精層。
    - 預覽格：職業層／戰隊層的自訂項目右上角 10×10 的範圍記號（黑底；職業層＝盾牌、染職業色，戰隊層＝兩個人像、白色；
      `Media/scope-*.png` 由 `.claude/skills/miliui-cdm-scope-icons` 的 Pillow 腳本產生，沒用暴雪 atlas），滑過提示多一行「適用範圍：…」。
    - 預覽格的**類別角標**（2026-10-12，學 YUI_Halo 設定頁）：圖示格底部一條 12px 黑底白字——飾品（13／14 欄）／裝備（其他欄）／種族／防禦／斷控／光環。
      判斷順序：裝備欄（暴雪 `equipSlot`、自訂 `slot`／飾品欄增益）→ 種族（`racial` 那一筆或 `Presets.IsRacial`）→ 防禦（`Presets.IsDefensive`，
      加暴雪 `C_UnitAuras.AuraIsBigDefensive` 當補充：暴雪會漏標，所以以表為準）→ 斷控（`Presets.IsControl`）→ 自訂光環格（增益條上不標）。只畫在設定頁，真實條不畫；
      圓環格與長條格不畫。**待實機驗證**：角標不蓋住倒數／充能字、窄格（< 36px）英文字會不會溢出、BIG_DEFENSIVE 補到的有沒有誤標。
    - 刪除職業層／戰隊層的一筆（中鍵、逐法術面板「從這條移除」）先跳確認窗：看得到它的每個專精都會一起拿掉。
- **表單**：版面（每列上限、間距、成長方向（橫向：往右／往左／從中間往兩側長，向下／向上換列；直向：往下／往上長，向右／向左換列）、圖示尺寸、第二列尺寸、固定格位／長條的寬高圖示材質顏色）、
  圖示、文字、效果（含淡出）、顯示條件、錨定。圖示／文字／效果／淡出各有「跟隨全域主題」：勾著時整節蓋
  半透明遮罩、顯示的是主題的值。標題右側「本條 N 個法術有覆寫［清除覆寫］」。每一列的標籤右鍵
  「重設為預設」（條上的主題欄位＝清掉、回到跟主題；條自己的欄位＝預設值／自訂群組的預設）。
- **套用兩層**：值寫進去的當下只重畫預覽；真實條（`Decorate.InvalidateAll`＋`Bars.RequestAll("structure")`
  ＋`Visibility.ApplyAll`）合併 0.2 秒一次。滑桿拖動由共用層再合併成 0.05 秒一次。
- **表單照形狀快取**（第二列尺寸開關、有沒有錨定、條清單）：有列要出現／消失時換一份表單，
  變回來就拿舊的（frame 刪不掉，不能每次重建）。
- **分頁**（2026-10-05，J）：預覽與說明固定在上面，底下一排分頁鈕（跟逐法術小窗同款，放不下換行）：
  條頁＝版面（含錨定）｜顯示條件｜圖示｜文字｜效果（含淡出）｜音效；主題頁＝圖示｜文字｜效果｜音效。
  表單引擎不動：頂層 header 帶 `tab` 欄位，`Specs.SplitTabs` 照它把 spec 切成幾份，每份各自 `BuildForm`
  （各自一個 ctx），頁面只顯示目前那一張；同一個形狀的每個分頁第一次切過去才建。上次看的分頁每頁各記一個（只存執行期）。
  切分頁捲動歸零；形狀變了（同分頁）維持捲動位置。`TabBar.RefreshForm` 只刷目前那一張，其他張切過去時刷。
  沒分頁的頁（施法條、資源條、戰鬥助手、資源設定視窗）照舊一張表單，`tab` 欄位不看。
  跟隨遮罩改成「同一個 section 連續的一段一個」（以前一節一個矩形）：文字節裡夾著一列歸圖示管的（增益持續時間變色顏色）。
- **子分頁**（2026-10-05，K）：文字分頁的倒數那段，共用的列（字型、字級、顏色）在上面，從小數門檻開始分「冷卻｜增益持續時間」
  兩個子分頁（各四列：小數門檻、低秒變色、變色顏色、變色秒數，標籤不帶前綴）。做法是分頁往下一層：spec 帶 `subTab`，
  `Specs.FilterSubTab` 挑出那個子分頁的列、每個子分頁各自 `BuildForm` 一張（快取 key「分頁/子分頁」）；子分頁鈕那一列
  （`SubTabRow`，custom 列）點了叫 `ctx.onSubTab`，頁面換表單、捲動位置不動。子分頁鈕那一列帶 `breakMask`：跟隨遮罩在那裡
  斷開、鈕本身不蓋（文字跟隨著也切得過去看增益持續時間那組的變色顏色，它歸圖示的跟隨管）。長條類的條整組（含鈕）不出現。
  選哪個只存執行期（每頁一個）。
- **子分頁的卡片**（2026-10-06，L）：子分頁鈕＋底下一張卡片（共用層 `W.CreateTabCard`），卡片包住那個子分頁的全部列，
  選中的鈕跟卡片同底、底邊打通。卡片是畫在表單 content 上的貼圖（不是 frame）⇒ 列、跟隨遮罩、停用遮罩、右鍵接收框都在它上面，
  不用排層級。`SubTabRow` 建卡片、記在 `ctx.tabCard`；`BuildForm` 排完拿最後一個帶 `subTab` 的列補卡片底。
  逐法術小窗一樣（`frame.subCard`）：Layout 排到鈕列開卡片、碰到第一個不屬於子分頁的列收底。沒鈕（沒有增益持續時間的格）就沒卡片。
  頂層分頁不套（卡片會包住整頁）。

### 寫入路徑

條頁的主題欄位**讀**繼承後的值（`ns.Setting`），**寫**進條自己的子表（`DB.OwnSet`，照 `THEMED` 決定
子表）。顏色若直接回主題那張表，色票會就地改掉主題 —— 所以條頁的主題顏色回代理表：讀照繼承、
第一次寫才複製進條自己的子表。自訂群組、覆寫、設定檔改名／匯入、匯出字串都在 `Core/DB.lua`
（`CreateBar`／`DeleteBar`／`SetOverride`／`CountOverrides`／`RenameProfile`／`ImportProfile`／
`EncodeProfile`／`DecodeProfileString`），`Tests/Settings_test.lua` 全部覆蓋。

### 顯示條件（`Core/Visibility.lua`、`Options/Specs.lua` 的 `Specs.Visibility`）

條自己的欄位 `bars[key].visibility`（不繼承主題）。模型照單位框架：**時機 OR、限制優先**，條件不成立 ⇒ alpha 0（不 Hide）；
成立時再套淡出（`fade`）。純函式 `Vis.Evaluate(vis, fade, s)`，狀態快照 `Vis.Snapshot()`，`Tests/Visibility_test.lua` 覆蓋。

| 欄位 | 歸類 | 判斷 |
|---|---|---|
| `showCombat` | 時機 | 戰鬥中（`PLAYER_REGEN_*` 自己記，脫戰緩衝 0.1 秒） |
| `showTarget` | 時機 | 有目標 |
| `showEnemy`（2026-10-03） | 時機 | 有目標而且 `UnitCanAttack("player", "target")`；**秘密值當成立**（寧可多顯示）、API 不在／拋錯不算 |
| `hideMounted` | 限制 | 騎乘或坐載具 |
| `hideSkyriding`（2026-10-03） | 限制 | 騎著能飛行騎乘的坐騎：`C_PlayerInfo.GetGlidingInfo()` 的**第二個**回傳 `canGlide`（回傳順序 isGliding, canGlide, forwardSpeed，warcraft.wiki.gg 查過）；明文 true 才算，秘密／API 不在＝不成立。在地面上也是 true（只要是飛行騎乘的坐騎、在能飛行騎乘的區域），跟暴雪自己換快捷列的規則同一個訊號 |
| `hideHousing`（2026-10-03） | 限制 | 在房屋或房屋地塊上：`C_Housing.IsInsideHouseOrPlot()`（11.2.7 起有）；明文 true 才算，API 不在＝不成立 |
| `hideResting`（2026-10-04，F5） | 限制 | 休息中（旅館／主城）：`IsResting()`；明文 true 才算，秘密／拋錯／API 不在＝不成立 |
| `hideVehicle`（2026-10-04，F5） | 限制 | 坐載具：`UnitHasVehicleUI("player")` 或 `UnitInVehicle("player")`，任一明文 true 才算（秘密／拋錯／API 不在＝那一支不成立）。**騎馬不算**——跟 `hideMounted`（騎乘或坐載具都算）是兩個獨立條件，`hideMounted` 不改 |
| `onlyInstances` | 限制 | 不在副本 ⇒ 不顯示 |
| `group` | 限制 | any／solo／party／raid 不符 ⇒ 不顯示 |

- 時機都沒勾＝一直顯示；勾了任一個＝任一成立才顯示。限制任一成立就不顯示，蓋過時機。
- **寵物對戰中一律全藏**（2026-10-15）：`Snapshot.petBattle`（`C_PetBattles.IsInBattle()` 明文 true 才算）成立時 `Vis.Alpha`
  每一條與 `Vis.PanelAlpha` 每個面板（含天空騎術）都 0，不寫進任何設定、沒有開關。暴雪自己的檢視器那時本來就不在，但資源條／自訂格子／
  施法條是我們自己畫的框、不會跟著消失（玩家回報：對戰中法力條還掛在畫面上）。`PET_BATTLE_OPENING_START`／`PET_BATTLE_OVER`／
  `PET_BATTLE_CLOSE` 三個都標髒、下一幀重算。
- 三個新欄位 `IconBar` 預設 false；舊存檔沒有＝false，不遷移、`DB_VERSION` 不動。
- 重算時機：事件處理器只標髒、下一幀套。多聽三個事件：`UNIT_FACTION`（只看 target：中立怪被打成敵對、決鬥開始）、
  `PLAYER_CAN_GLIDE_CHANGED`、`HOUSE_PLOT_ENTERED`／`HOUSE_PLOT_EXITED`（後兩個 wiki 標 12.1.5／11.2.7 起有）。後三個**客戶端認得才註冊**
  （`C_EventUtils.IsEventValid`）；`ns.Events` 的註冊本身也改成 pcall（不認得的事件名 `RegisterEvent` 會拋錯，以前會拖垮那個模組的 Init）。
  房屋事件沒有的客戶端靠既有的 `PLAYER_ENTERING_WORLD`／`ZONE_CHANGED_NEW_AREA` 重判；上下坐騎本來就聽 `PLAYER_MOUNT_DISPLAY_CHANGED`。
- 設定頁：「顯示時機」三個勾選（戰鬥中／有目標時／有敵對目標時）＋一列灰字；「限制」騎乘時隱藏、**天空騎術時隱藏**（＋灰字：
  騎著能使用天空騎術的坐騎時，在地面上也算）、**在房屋裡隱藏**（＋灰字）、只在副本中顯示、隊伍＋灰字「限制條件優先」。
- `/mcdm debug` 的「顯示條件快照」多印敵對目標、飛行騎乘、房屋。
- 匯入：另一支插件沒有飛行騎乘／房屋的對應設定，`Core/Import.lua` 不動。
- 面板（資源條、自訂格子、施法條、下一招圖示）走自己的載入條件（`Vis.EvaluatePanel`），這三個不適用。
- **休息中隱藏／載具中隱藏（2026-10-04，F5）**：`IconBar` 預設（長條沿用）多兩欄 false，舊存檔沒有＝false，不遷移、`DB_VERSION` 不動。
  `Snapshot` 多 `resting`、`vehicle`（判斷共用一支「明文 true 才算」的 pcall 包裝）；`Vis.Init` 多聽 `PLAYER_UPDATE_RESTING`，
  載具本來就聽 `UNIT_ENTERED_VEHICLE`／`UNIT_EXITED_VEHICLE`（只看 player）。設定頁「限制」節在房屋之後加兩列，各帶一列灰字：
  「在旅店或主城裡時。」「只在坐載具時；騎坐騎不算。『騎乘時隱藏』兩者都算。」`/mcdm debug` 快照多印「休息中」「載具」。
  匯入不動：另一支插件的 Resting／In Vehicle 是「顯示／隱藏」兩道各自一個開關，對不上我們「時機 OR、限制優先」的模型
  （它的「休息時顯示」在我們這裡沒有對應的時機），硬轉會改掉玩家原本的意思。面板同樣不適用。

## 自訂項目與效果

### 自訂項目（`Modules/Custom.lua`）

資料分四層（見下面「四層範圍」）：專精層在 `spells[specID].custom`，一筆 `{ kind, spellID|itemID, filter, placeholder, bar }`
（＋兩個選用欄位：物品的 `alts`、光環格的 `spellIDs`，見「常用預設＋複製到其他專精」；舊存檔沒有＝行為不變），
在順序／隱藏／覆寫裡的 id 是 `"c:<index>"`；職業層、角色層與戰隊層的 id 是 `"k:<uid>"`／`"p:<uid>"`／`"w:<uid>"`。挑選器（預覽最右邊的「＋」）的「自訂 ID」區三顆鈕：
**光環**（輸入 ID → 選增益／減益）、**法術**、**物品**；驗證 `C_Spell.GetSpellInfo`／`C_Item.GetItemInfoInstant`，
同專精不收重複。圖示類、長條類的條都收自訂項目（長條上畫成長條，見下面「放在長條類的條上」）。

**背包物品**（F6，2026-10-04）：「自訂 ID」區第五顆鈕，開常用預設那個清單彈窗（`Picker.AskPreset("bag")`，列樣式相同：圖示＋名字＋
數量「×N」＋「已加入」）。列的是包包 0～4（`Enum.BagIndex` 的 Backpack～Bag_4，不含材料包）裡 `C_Item.GetItemSpell` 有回傳的物品——
**玩具有使用效果的也會列進來**，玩家自己決定。去重、依名字排序（名字還沒載入的先畫 `#id` 排在最後，`GET_ITEM_INFO_RECEIVED`／
`ITEM_DATA_LOAD_RESULT` 到了重畫）；數量 `GetItemCount(id, false, true)`。包包內容變了（`BAG_UPDATE_DELAYED`）自動重掃，另有「重新掃描」鈕。
三個事件都只在彈窗開著時註冊。點一下加成 `{ kind = "item", itemID = id }`（跟手動輸入物品 ID 同一種），預設範圍戰隊。全部只讀、`pcall`＋明文才收，
戰鬥中照常。純函式 `Picker.BagRows(scan, hasSpell, nameOf, countOf, added)`（去重／排序／已加入），測試在 `Tests/Extras_test.lua` 第 12 節。

| 種類 | 框 | 冷卻／顯示 | 秘密值下 |
|---|---|---|---|
| 光環格 `aura` | **持有框**（自己的 Frame，parent 條容器，一個 spellID＋filter 一顆、永不改用）＋底下一顆 `AuraContainer`（`AddAuraSlot`＋`includeSpellIDs`、unit player） | 暴雪自己畫圖示、倒數、層數；樣式在 `initializeFrame` 裡烘 | 插件零讀取，照常 |
| 法術 `spell` | 自己的圖示框（`.Icon`／`.Cooldown`／`.ChargeCount.Current`，跟暴雪 item 同形狀，`Decorate.Apply` 同一套樣式） | `C_Spell.GetSpellCooldownDuration(id, ignoreGCD)` 的 duration 物件；回充另一顆只畫邊緣的 Cooldown；去飽和走 `EvaluateRemainingDuration(階梯曲線)` → `SetDesaturation` | 引擎給的 duration 物件照用；充能數字秘密時走 `C_StringUtil.TruncateWhenZero` |
| 物品 `item` | 同上 | `C_Item.GetItemCooldown` 明文才建 duration（`SetTimeFromStart`）；數量 `GetItemCount` 寫在充能位置，0 去飽和 | 讀不到就不動（已經 arm 的由引擎繼續跑） |
| 內建冷卻 `timer` | 同上（圖示框／長條框，跟物品同一種） | `Modules/Timers.lua` 自己計時的起點／秒數建 duration（`SetTimeFromStart`），見下面「內建冷卻」 | 起點與秒數是自己的明文數字，不受影響 |

光環格的硬規則（每條都是 12.1 限制推出來的，細節在檔頭）：

- **任意位置**：光環格跟其他格走同一張 `order` 表，拖到哪就在哪（可以夾在暴雪的增益格之間；沒有 order 時照清單順序接在後面）。
- **兩條路**（「增益不在時」能不能往前補，判準 `Catalog.BarAuraFlow`／`Bars.BarEmptyMode`）：
  1. **固定格位**（條上混了別的東西、或六個條件有一個不成立）：一格一顆持有框＋一顆 AuraContainer（`AddAuraSlot`）。
     「增益不在時」**不能選往前補**（`layout.emptyMode` 的值不動；設定頁那一項灰掉並照原因代號寫原因，見「增益不在時（三態）」）——
     每一格的位置都不動，其他增益收合也不會讓光環格的 x 變，戰鬥中不必動持有框，所以光環格放哪一格都一樣，
     不需要再固定排在最前面（2026-10-03 拿掉「固定前綴」）。
     接受的代價：戰鬥中暴雪的清單本身變了（例如學到／失去技能讓整段索引位移），持有框要等脫戰才動得了，
     那一場光環格的位置可能不對（不在最前面時才會被擠到）。條層選留空位／暗圖示的「只有光環格的條」也走這條。
  2. **引擎補位**（條上**只有**光環格、條層選往前補）：每格的持有框收起來，整條一顆 AuraContainer、每格一個 group，
     不在的光環不佔位、後面的往前補，排法交給暴雪的 flow layout，戰鬥中 Lua 不動任何框。見下面「只有光環格的條：引擎補位」。
- **持有框整條鏈是保護框**：持有框的 SetParent／SetPoint／SetSize／Show／Hide 一律走 `ns.Write`
  （戰鬥中記帳、脫戰補做）；條容器本來就走 `ns.Write`。
- **簽章池**：影響外觀的設定（邊框、縮放、轉圈色、字型／字級／顏色／錨點、倒數小數與低秒變色、
  隱藏倒數／層數覆寫）進簽章；變了換一顆容器，舊的 Hide 留在池子裡，改回來直接拿回去。
  尺寸不進簽章（按鈕 `SetAllPoints` 到容器、容器 `SetAllPoints` 到持有框，跟著走）。
- **戰鬥中不建容器**（會不可攔截地報錯）：記旗標，`PLAYER_REGEN_ENABLED` 再建；占位圖示先頂著。
- `initializeFrame` 整段 `xpcall`、不 `CreateColor`、不掛 script；formatter 與低秒變色的色彩曲線在建容器前先建好。
- 持有框 `OnShow`（`ns.Defer`）時戰鬥外補踢容器（Hide→Show→SetEnabled），戰鬥中記旗標。**只踢現在該顯示的那顆**（`h.shownC`）：
  列是池化的，列換成別的資源（`HideContainer`）之後 Hide→Show（換型態、面板顯示條件）不能把上一個資源的容器踢回畫面
  （守護德魯伊把鐵鬃排在怒氣上面、人形換回熊形之後怒氣列上疊一條鐵鬃的時間條，NGA 回報 2026-10-16；脫戰補踢 `KickPending` 同一條規矩）。
- 減益只收 `C_Secrets.GetSpellAuraSecrecy(id) == NeverSecret`（新增時就擋並說明）。
- 光環格的發光只有生效發光與層數發光（都烘在按鈕底下，見 `Modules/Custom.lua` 檔頭）；觸發／就緒發光不提供（沒有冷卻）。
- 方形光環格的轉圈方向跟暴雪的增益圖示一致（`SetReverse(true)`：剛拿到是亮的、暗色隨時間長滿；2026-10-18 前是模板預設、剛拿到整格全暗）。
- 占位（不在時的灰圖示）是條容器上的獨立普通框（跟暴雪增益的占位同一種，層級在持有框底下），不在保護鏈上；
  圖示外觀＝Masque 時另有一顆看不見的探針（讀皮的形狀與外框），見「圖示外觀：Masque」。

#### 只有光環格的條：引擎補位（`Core/Catalog.lua`、`Core/Bars.lua`、`Core/Layout.lua`、`Modules/Custom.lua`、`Options/Specs.lua`、`Options/SpellPopover.lua`，2026-10-10，H1）

**成立條件**（`Catalog.BarAuraFlow(barKey)` → `ok, why`；全部成立才能選往前補，不成立時 `why` 是設定頁的原因代號）：

| # | 條件 | why | 設定頁原因（`Specs.EMPTY_FORCED_WHY`） |
|---|---|---|---|
| 1 | 不是圓環條（圖示類、長條類都可以） | `rings` | 圓環條上的光環格固定在自己那一圈 |
| 2 | 每一格都是光環格（含多法術、飾品欄增益）；判斷用 `BarBase`（不套溢出，理由同 `BarHasAuraSlot`） | `mixed` | 點名這條的光環格（最多 3 個，超過「等 N 格」）＋解法「移到別條、或這條只留光環格」；這條自己沒有光環格、是被溢出來源條的光環格鎖住 ⇒ 點名來源條＋「移走那條的光環格、或取消它的溢出」 |
| 3 | 沒勾可點擊 | `clickable` | 沿用可點擊那句 |
| 4 | 不是溢出的來源也不是接收條 | `overflow` | 有光環格又設了溢出 |
| 5 | 沒有任何一格的逐法術「增益不在時」是留空位／暗圖示（逐格存往前補沒關係） | `spell` | 點名是哪幾格＋「改回跟隨條」 |
| 6 | 沒開第二列起的尺寸（長條類不看） | `row2` | 有光環格又設了第二列起的尺寸 |

- **forced 新定義**：`Bars.BarEmptyMode` 的 forced ＝ `(BarHasAuraSlot and not BarAuraFlow) or 可點擊`。
  **真的在補位 ⇔ BarAuraFlow 成立而且條層生效值是收合**（`Bars.AuraFlow`）；條層選留空位／暗圖示照舊走固定格位。
- **設定頁能不能選往前補 ≠ forced**（2026-10-15）：`Bars.CollapseLocked` ＝ `可點擊 or (BarHasAuraSlot(key, true) and not BarAuraFlow)`，
  問的是「選了之後會不會成立」。第二參數 `ignoreOwnOverlays` 把這條的三種疊層（自己的飾品欄／自訂物品／代畫格、溢過來放在這條的）
  當不疊——選了往前補疊層就關（下一條）。`EmptyModeRow` 的灰掉與原因用它，顯示的選中值仍是 `BarEmptyMode` 的生效值。
  forced 不變（它管生效值：存著留空位時疊層活著 ⇒ forced，對的）。逐法術那一列照舊用 `SpellEmptyForced`（單格選往前補不會關疊層，
  鎖是生效值）；條只被自己的疊層逼成固定格位時，原因改指向條層（「把整條設成往前補，這一格也就能往前補」）。
- **條層選往前補 ⇒ 疊層自動關**（`Catalog.BarOverlaysSuppressed`，使用者 2026-10-15 拍板「排版優先於疊層」）：成立 ⇔
  存的 `layout.emptyMode == "collapse"` **而且** `layout.collapseChosen == true`、不是圓環條、沒勾可點擊、這條自己沒有光環格形狀的格、
  溢到這條的來源條都沒有光環格（`Catalog.OverflowAuraSources`）。三支疊層判準（`SlotOverlayIDs`／`ItemOverlayIDs`／`SlotProcOverlayIDs`）
  最後問它 ⇒ `BarHasAuraSlot`、疊層建立／收起（`Custom.PlaceOverlay`／`PlaceProcOverlay` 的判準變 nil ⇒ 持有框 `ns.Write` Hide、容器留池、
  音效撤登記）、游標資格、逐法術面板全部跟著。三支都多一個 `raw` 參數＝不看這一條（`Catalog.BarHasOverlayCandidates` 與設定頁用）。
  - ⚠ **為什麼要 `collapseChosen`**：每條的預設存值就是 `collapse`（`Core/DB.lua`），以前有疊層的條被強制退成暗圖示、存的照舊是 collapse；
    只看存值會讓所有人的飾品增益與觸發發光在更新後一起消失。標記只由設定頁寫：`EmptyModeRow` 選往前補寫 `true`、選別的清掉。
    舊存檔／預設沒有標記 ⇒ 疊層照舊、條照舊被逼成暗圖示，但往前補那一項能選（選了才關疊層）。
  - **溢出**：`BarHasAuraSlot(接收條)` 對來源條的格子，疊層判準改照**接收條**問（evalKey）——溢過去的格子由 `Custom.Place(…, 接收條)`
    照接收條的設定決定疊不疊，這裡要跟放格同一個答案（否則來源條選往前補、接收條沒選時，接收條會被當成沒有保護框而收合）。
    所以接收條只會被來源條的**光環格**鎖住；來源條的疊層溢過來時跟著接收條的往前補一起關。
  - **重入守衛**：`BarOverlaysSuppressed` 正在算的 key 直接回 false。現在的判準只掃生效清單與溢出對、不回頭問疊層判準，結構上不會遞迴
    （`Overflow.Target` 也不允許連鎖／互指）；守衛防之後有人改成問 `BarHasAuraSlot`。離線測試塞了一對互指確認不當掉。
  - **黃字提示**（`Specs.EmptyModeHint`，`W.fontEmphasis`，在那列灰字說明正上方）：往前補沒被鎖、疊層還在、而且有候選（`BarHasOverlayCandidates`）
    ⇒「選了往前補，這條飾品與藥水的增益疊層會關掉」；已經 suppress 而且有候選 ⇒「這條設了往前補，飾品與藥水的增益疊層不顯示」。
    出不出現進 `Specs.BarSignature`（列高在建表單時定，變了換一張表單）。
  - 逐法術面板：飾品欄／自訂物品／代畫中的裝備欄格，「顯示增益持續時間」那一段與「觸發發光」那一列在 suppress 時停用（alpha 0.4）＋
    黃字「這條設了往前補，所以不疊增益」（`Pop.OverlaySuppressed`；暴雪自己畫的裝備欄格不算，那是暴雪的增益持續時間）。
- **逐法術那一列**：`Bars.SpellEmptyForced`：條層 forced 之外，「只有光環格、但條層沒選收合」時單格也不能選往前補
  （光環格只有整條補位這一種收法），灰字原因「光環格只有整條設成往前補時才會往前補」。補位中單格選往前補＝跟著條；
  選留空位／暗圖示會讓條件 5 不成立、整條退回固定格位（條層的往前補也跟著灰掉並寫原因）。
- **做法**（`Modules/Custom.lua` 的「引擎補位」那一節）：
  - `Bars.Relayout` 照舊算「全部都在」的格位與條容器尺寸（錨點、排開、貼在它身上的條都不會因光環出現／消失而動）；
    每格 `Custom.Place(…, flow = true)`：記帳照做（`placedBar` ⇒ 音效登記照舊、`EndBar` 不收；Masque 探針照讀形狀），自己的持有框
    收起來（`ns.Write`）、不畫占位、不建自己的容器。然後 `Custom.PlaceFlow(條, 條容器, 格子, Layout.FlowParams(…), gen)`。
  - **補位持有框**：一條一顆普通 Frame、parent 條容器、`SetAllPoints`、層級 c＋2，寫入走 `ns.Write`（底下掛 AuraContainer ⇒ 保護框）；
    `OnShow`（`ns.Defer`）補踢容器，戰鬥中記旗標。
  - **一顆 AuraContainer**：`SetUnit("player")` → 每格一個 `AddAuraGroup("g<順序>", filter, { maxFrameCount = 1,
    candidateFilters.includeSpellIDs, initializeFrame, layout })` → flow setter（各自 pcall、結果記下來給 `/mcdm aura`）→ `SetEnabled(true)`。
    `initializeFrame` 用**那一格自己的** `AuraStyle`（樣式、生效發光、Masque 讀回的形狀全部照舊）；按鈕只 `SetSize(格子)`，位置交給 flow layout。
  - **group 的間距**（照暴雪 `AnchorUtil.ApplyFlowLayout` 確認）：`elementSpacing ＝ 條的間距、groupSpacing ＝ 0`、
    `lineSpacing ＝ groupLineSpacing ＝ 條的間距`。每放一個元素游標前進「元素＋elementSpacing」，下一個 group 開始時另加 groupSpacing
    （只在 > 0 時）——兩個都給會變兩倍。沒有元素的 group（光環不在）整個跳過、不佔位也不加間距，這就是補位。
  - **對齊交給容器自己的錨點**：暴雪排完會把容器設成內容大小（`OnLayoutComplete` → `SetSize(secretwrap(…))`），所以容器用
    `fp.point`（＝ `Layout.Compute` 的錨點：置中 `TOP`／`BOTTOM`、靠左／靠右帶 LEFT／RIGHT）單點錨在補位持有框的同一個點，
    元素一律從 `fp.flowPoint` 那個角往右（直排往伸展方向）長。容器大小是秘密值：不讀、也沒有任何框錨在容器上。
  - **每列的像素預算**（`SetFlowLayoutMaximumLineSize`）：`每列上限 × 主軸尺寸 ＋ (每列上限 − 1) × 間距 ＋ 半格`；沒設每列上限 ⇒ nil（不換列）。
    長條一列一條（每列上限 1）。
  - **簽章**：`Layout.FlowSig(fp)` ＋ 每一格的 `AuraStyle` 簽章，照順序串。換專精、增刪格子、改順序、改樣式、改尺寸／間距／每列上限都是簽章變更 ⇒
    從池子拿或建新的（舊的 Hide 留池）；**戰鬥中只記旗標，脫戰建**（`CU.OnRegen`）。
  - 這一輪沒補位的條（改成留空位、加了別的格、條被刪）：補位持有框收起來（`EndBar`／`EndFlush`），每格回固定格位重新顯示自己的持有框。
- **限制**：
  - 多列時每一列在容器裡都靠左（暴雪的 flow layout 沒有逐列對齊）：置中／靠右的條只有最寬那列對得準，最後一列不滿時靠左。
  - 置中的條內容寬度是秘密值，容器中心可能落在半像素上（米利 1px 邊可能糊一點；`HalfPixelFix` 對秘密尺寸無能為力）。
  - **成本**：`AddAuraGroup` 一律先建一批 10 顆按鈕（`CustomAuraContainerConstants.FrameCreationBatchSize`，跟 `maxFrameCount` 無關；
    `AddAuraSlot` 只建 1 顆），每顆跑一次 `initializeFrame` ⇒ 一顆補位容器 ≈ 格數 × 10 顆按鈕，每個新簽章再一批（frame 刪不掉，靠簽章池重用）。
  - 跟著游標照舊不允許（補位條仍然有保護框，`Cursor.Eligible` 不改）。編輯模式的外框照條容器（全部都在的尺寸）；設定頁預覽是假框，不受影響。
- `/mcdm aura`：每條補位印狀態、格數、容器池、IsProtected、flow 參數與每個 setter 的結果。

#### 放在長條類的條上（增益長條、長條型自訂群組）

挑選器在長條頁一樣有「常用預設」四組與「自訂 ID」四顆鈕，kind 照舊（`aura`／`spell`／`item`／`slot`），不另做長條專用的清單。
放進長條類的條時畫成**長條**，外觀跟暴雪的增益長條同一套（`Decorate.Apply` 的長條分支一行沒改：高、圖示在哪一邊、間距、
材質、顏色、底色、火花、名字／秒數字型字級、顯示名字／秒數／層數全部照吃）。

- **框依條的 kind 換**：同一個 rec、同一個身分 key，`rec.frames = { icons = 圖示框, bars = 長條框 }`，第一次放進那種條才建、之後池化
  （`Custom.UseFrame`）。搬條（圖示↔長條）時舊框收起來、Decorate 的 overlay（邊框、提示、發光宿主、按鍵文字的父框）搬到新框、
  樣式／貼圖／名字／武裝快取作廢重來。光環格的持有框也是一種 kind 一顆，容器池掛在各自的持有框上（`h.containers`）。
- **法術／物品／裝備欄的長條框**（`NewBarFrame`）形狀照設定頁預覽的長條格：`.Icon`（Frame；`.Icon` 貼圖、`.Applications`）、
  `.Bar`（StatusBar；`.Name`／`.Duration`／`.BarBG`／`.Pip`＋`ownPip`）。
  - 條身：`StatusBar:SetTimerDuration(物件, nil, Enum.StatusBarTimerDirection.RemainingTime)`，用掉時滿、轉好時空，值與上限不經 Lua。
    法術吃 `GetSpellCooldownDuration(id, true)`（充能法術吃 `GetSpellChargeDuration`：有充能但沒轉滿時也在跑）；物品／裝備欄吃明文時
    自己 arm 的那顆（已 arm 的不重 arm）。清掉時先餵零長度物件、被拒才 `SetValue(0)`（`CU.clearPath` 記走了哪條）。
  - 秒數：條上另一顆只開倒數數字的 Cooldown（`.Bar.Timer`，不畫轉圈／邊緣／閃光、毫秒門檻 0 ＝ 整數）吃同一顆物件，倒數 FontString 照
    「長條」節的秒數字型／字級排在條的右邊（`.Bar.Duration` 留空）；「顯示秒數」關或逐法術「隱藏倒數」⇒ 不印。
  - 名字：明文的法術名（覆寫後的）／物品名／裝備欄的物品名，我們自己寫。充能數、物品數量寫在圖示右下（層數的位置與樣式）。
  - 去飽和、距離／可用上色照圖示那套，套在左邊的圖示上。冷卻狀態效果不套（跟暴雪的長條一樣）。
  - **長條不畫發光**（`rec.noGlow`，`Glow.Start` 擋掉）；探針照樣武裝，就緒音效照常。按鍵文字長條本來就不畫。
- **光環長條**：同一顆持有框＋AuraContainer（`AddAuraSlot`＋`includeSpellIDs`，多法術照舊），`initializeFrame` 走 `InitAuraBarButton`：
  圖示 h×h（條的「長條」節決定哪一邊）＋整格寬的 StatusBar 交給 `SetDurationBar(bar, { direction = RemainingTime, interpolation = Immediate })`、
  秒數 `SetDurationText(fs, { textFormatter = 整數 formatter })`、層數 `SetApplicationCount(fs, {})`（不給格式器）、名字自己寫
  （`C_Spell.GetSpellName(主 spellID)`）、底色與火花烘進去、1px 邊圍住圖示與條身；生效發光畫在圖示那一格。長條的外觀全部進簽章
  （`AuraStyle(…, "bars")` 的 `|bars,…` 那一段）。占位：去飽和圖示＋空條（底色）＋灰名字畫在持有框上（排法變了才重排，走 `ns.Write`）；
  「增益不在時」是留空位時什麼都不畫但位置照佔。
- 條上有光環格 ⇒ 固定格位強制打開（`Catalog.BarHasAuraSlot`，長條一樣）；暴雪增益長條不在時的占位只畫圖示那一格（`Core/Bars.lua`），不拉滿整條。
- 逐法術面板：放在長條上的冷卻類藏掉觸發／就緒發光與冷卻狀態那幾列（用原本的 `when` 閘）；「所在條」列出每一條。

逐法術面板對自訂項目：「所在條」改的是它自己的 bar（任何一條，圖示類、長條類都收）；光環格藏掉觸發／就緒發光與去飽和、
多一列「增益不在時」；「從這條移除」對自訂項目是整筆刪掉（後面的 id 往前挪：
`DB.RemoveCustom` 同步改順序、隱藏、覆寫）。刪自訂群組時，上面的光環格回增益圖示、法術／物品回核心技能。
未學會的自訂法術顯示問號（預覽、挑選器、真實條都是），滑鼠提示寫「尚未學會」。

#### 飾品格自己畫：增益持續時間、代畫、飾品欄增益（`Core/Catalog.lua`、`Modules/Custom.lua`、`Core/Bars.lua`、`Options/Picker.lua`，2026-10-05）

起因與限制在 `.claude/notes/wow-cdm-equipslot-stale-cache.md`：暴雪的飾品冷卻格常常整場不給框、插件又不能叫它重建；
增益的剩餘時間不能自己讀（`GetAuraDuration` 在首領戰／M+ 會拋錯），一律走 AuraContainer＋`includeSpellIDs`，插件端零讀取。

- **增益法術**：`Catalog.SlotBuffIDs(slot, N)` ＝ 暴雪 `EquipSlotTracked` 裡 `equipSlot == slot`、`buffSlot == N` 那筆的
  `linkedSpellIDs`（暴雪沒給框照樣讀得到；第 1 個讀不到退 `C_Item.GetItemSpell`）。`SlotBuffIndices(slot)` ＝ 這件飾品解得出的
  N（挑選器畫幾顆鈕）。換裝／暴雪資料重載／熱修正／進場作廢快取並重排。
- **飾品欄冷卻格的增益持續時間**（自訂 `slot` 與代畫格）：冷卻格上疊一顆光環格形狀的增益按鈕（`rec.buffOverlay`），持有框
  parent／錨點都是條容器（不錨冷卻格）、層級在冷卻轉圈之上、Decorate 的 overlay（按鍵文字、邊框）之下。吃 `showAuraTime`
  （條層／逐法術）與增益那一段的四個顏色欄位；有疊層的條固定格位強制打開（`BarHasAuraSlot`）。
- **自訂物品（藥水那類）也疊**（2026-10-10，玩家回報「藥水只顯示冷卻、不顯示喝了之後的增益」）：同一套 `rec.buffOverlay`，
  認的增益是 `Catalog.ItemUseBuffIDs`（主＋替代品合併）：常用預設認得的組照 `Presets.AURAS` 同 key 的增益＋每件的
  `C_Item.GetItemSpell`；`Presets.ITEM_NO_BUFF`（治療藥水、治療石、法力藥水）整組沒有 ⇒ 不疊、不強制固定格位。
  判準 `Catalog.ItemOverlayIDs` 跟飾品欄一樣吃 `showAuraTime`、進 `BarHasAuraSlot`（**放了有增益的藥水的條，固定格位被強制打開**，
  使用者 2026-10-10 拍板預設開）；逐法術面板的「顯示增益持續時間」等列在有增益的自訂物品上出現。
- **代畫**：清單上有、暴雪沒給框的裝備欄冷卻格（`Catalog.ProxySlotOf`）由 `Custom.Proxy` 照飾品欄畫在原位置，暴雪恢復給框就換回去。
- **飾品欄增益**（`{ kind = "slotbuff", slot = 13|14, buff = N, bar }`，N 不設上限、缺 ＝ 1）：只在那件飾品第 N 個增益生效時出現。
  引擎當光環格（`rec.kind = "aura"`＋`rec.slotBuff`），持有框、占位（飾品圖示）、長條、發光、音效、固定格位全照光環格；
  身分 `slotbuff:<slot>:<N>`（判重、窄蓋寬、範圍搬移都認）。解不出增益（空格、那件沒有、存的第 N 個這件沒有）⇒
  不建容器、設定頁問號格，不報錯。`Catalog.Info` 回 `kind = "aura"`＋`slotBuff`，名字「飾品名（增益 N）」。
- **挑選器**：「自訂 ID」的裝備欄那顆在增益圖示列／增益長條／長條群組上換成「飾品欄增益」（`Picker.WantsSlotBuff`）：
  兩格飾品各一列，一個增益一顆鈕（池化、一顆一列、整列寬），鈕上是增益圖示＋名字；零個 ⇒ 灰字原因。
  滑過的提示是共用的 `Catalog.SlotBuffTooltip(tooltip, slot, buff, refresh)`（照暴雪飾品增益格：飾品名品質色、增益名、
  `GetSpellDescriptionForItemLocation` 的裝等說明；資料沒載入先畫標題、`ContinueOnSpellLoad` 後在提示還開著且擁有者沒換時重畫），
  預覽格與逐法術面板左上角圖示用同一支。
- **真實條上的提示**（2026-10-15，玩家回報「增益組裡的飾品增益滑過去是整顆飾品」）：`Decorate` 的 `ShowTip` 照暴雪
  `RefreshTooltipInternal` 的「增益不在身上」那一支，飾品的增益也走 `SlotBuffTooltip`：自訂飾品欄增益（`rec.slotBuff`）排在 `rec.spellID`
  之前（多個增益全部列出，不再只有第一個）；暴雪的裝備欄追蹤項目（`Catalog.EquipTrackedOf`：資料帶 `equipSlot`，而且帶 `buffSlot`——
  `Catalog.Info` 現在帶出來，只收明文正整數——或資料類別是 `EquipSlotTracked`）先判、再看 spellID。飾品的冷卻格（EquipSlotEssential）照舊
  `SetInventoryItem`。資料沒載入時 refresh 重跑同一顆的 `ShowTip`（`SlotBuffTooltip` 自己擋擁有者與序號；第二次資料已在快取，不會再等）。
  **增益在身上時畫光環本身**（2026-10-16，玩家回報「飾品增益的提示是效果說明、不是增益本身」）：照暴雪 `RefreshTooltipInternal` 的順序，
  aura instance 排在裝備欄／法術提示之前。暴雪在安全端掃 player／target；我們走 spellID 路線（`C_UnitAuras.GetPlayerAuraBySpellID`／
  `GetUnitAuraBySpellID`，AllowedWhenTainted）拿 auraInstanceID 再交給 `GameTooltip:SetUnitAuraByAuraInstanceID`（`Decorate` 的 `ShowAuraTip`）。
  問哪些法術（`D.TipAuraIDs`）照暴雪 `GetAssociatedAuraSpellPriority`：linkedSpellIDs → overrideTooltipSpellID → overrideSpellID → spellID；
  飾品增益格是那個增益的法術、飾品冷卻格是使用效果的增益（`SlotUseBuffIDs`）、自訂物品是用掉之後的增益（`ItemUseBuffIDs`）；自訂法術不問。
  光環受限時（首領戰／M+／PvP）auraInstanceID 是秘密值、tooltip 那支不收（AllowedWhenUntainted）⇒ 先擋、退回原本的提示。
  ⚠ 玩家 1.6.0 回報「戰鬥外對了、戰鬥中還是描述」＝就是這條退路 ⇒ **暴雪的 item 一律讓它自己畫**（2026-10-17，`D.TipPass`）：
  overlay 在「提示開著、是暴雪的 item、看得到、item 自己收滑鼠（暴雪的「顯示提示」開著）」時 `SetMouseMotionEnabled(false)`，
  滑鼠落到暴雪 item 上、它自己的 OnEnter 在安全環境裡跑 `RefreshTooltipInternal`（秘密的 auraInstanceID 它讀得到）——跟官方檢視器一模一樣。
  overlay 照舊自己攔的：提示關著（擋掉暴雪的）、自訂框（沒有暴雪的 OnEnter，`ShowAuraTip` 退路只在脫戰有效）、明文 alpha 0（冷卻狀態藏了、
  整條 alpha 0：暴雪不知道我們把它藏了）、讀不到 item 的滑鼠旗標。秘密值 alpha（不知道藏了沒）照舊讓。每次 `ApplyItemAlpha`（放格、
  淡出、冷卻狀態變了）重判；放格時 Apply 之後一定跟一次 ApplyItemAlpha，重取出（暴雪 `SetTooltipsShown` 重設 item 的滑鼠）也接得到。
  提示的錨點因此是暴雪 item 自己的 `SetTooltipAnchor`（同樣走 `GameTooltip_SetDefaultAnchor`）。
- **條層選往前補時疊層自動關**：見「只有光環格的條：引擎補位」那節的 `BarOverlaysSuppressed`。飾品／藥水的增益疊層與觸發發光疊層都關，
  條不再被它們逼成固定格位，真的往前補。
- 逐法術面板：自訂飾品欄的「增益持續時間」分頁（顯示增益持續時間＋換色＋三個顏色）打開；解不出增益時整段停用＋黃字原因。
  ⚠ 「增益出現／消失音效」的列還沒對自訂飾品欄開（疊層的引擎認得那組欄位，介面沒給）。生效發光的列 2026-10-12 已開（`ActiveGlowWhen`）。

#### 飾品欄的觸發發光（`Core/Catalog.lua`、`Modules/Custom.lua`、`Options/SpellPopover.lua`，2026-10-12）

飾品沒有 `SPELL_ACTIVATION_OVERLAY_GLOW_SHOW`（自訂法術的觸發發光只認 kind "spell"），以前逐法術面板乾脆把飾品欄的
「觸發發光」藏起來。玩家心中的「飾品觸發」＝身上多一個增益，所以**沿用同一個開關**（`procGlow`：條層 `glow.proc` ＋逐法術覆寫，
使用者拍板不另開選項），對飾品欄格子（自訂 `slot` 與代畫格）的意思改成「這件飾品的觸發增益在身上時發光」。
條層 `glow.proc.enabled` 預設開 ⇒ **有觸發增益的飾品預設就會亮**。

- **認哪些增益**：`Catalog.SlotProcIDs(slot)` ＝ 這一格全部的增益（每個 buffSlot 的 `linkedSpellIDs`）扣掉使用效果那幾個
  （`SlotUseBuffIDs`，增益疊層已經在倒數）。⚠ `SlotUseBuffIDs` 在沒有使用效果時會退回第 1 個增益——純被動飾品的第 1 個增益就是觸發，
  所以先判「有沒有使用效果」，判準跟「被動飾品不顯示」同一個（物品資料載入了、`C_Item.GetItemSpell` 有沒有法術）：有 ⇒ 扣；
  沒有 ⇒ 全部都是觸發；資料還沒到 ⇒ 空、不快取（寧可這一輪不亮，不把使用效果當觸發）。純函式 `SlotProcIDsFrom(all, use, hasUse)` 有離線測試。
  兩個以上的觸發增益全部放進**同一個** `AddAuraSlot` 的 `includeSpellIDs`：任一個在就亮、同時在也只有一圈。
- **觸發發光疊層**（`rec.procOverlay`）：跟增益疊層同一套（光環格形狀的子 rec、持有框錨條容器、容器池、簽章、戰鬥中延後），
  `procOf` 指回冷卻格。按鈕**全透明**（圖示照給引擎、子框 alpha 0；不建轉圈、倒數、層數、邊框、陰影、占位），只有 `AttachGlow`；
  樣式讀條層 `glow.proc`、形狀跟冷卻格自己的發光一樣（`Glow.GlowShape`），全部進簽章（`Custom.ProcStyle`）。
  層級：持有框容器＋8 → 按鈕＋10 → 發光＋11，在增益疊層（生效發光＋10）之上、Decorate overlay（＋12）之下 ⇒ 使用效果的增益疊層蓋住冷卻格時發光仍看得到。
  按鈕點擊與滑過都關（底下冷卻格的提示與點擊照常；設在 initializeFrame 裡、只在戰鬥外跑）。不登記音效。只有圖示類的條（長條、圓環條不疊）。
- **固定格位**：`Catalog.SlotProcOverlayIDs` 成立的飾品欄／代畫格算進 `BarHasAuraSlot`（持有框是保護框）。
- **設定面板**：觸發發光列對飾品欄（含代畫格）出現、對自訂物品與暴雪自己畫的裝備欄格不出（永遠不會亮）；下一列灰字說明，
  解不出觸發增益時改成黃字原因。兩句都寫明**退路**：暴雪沒登記的觸發，玩家沒辦法在暴雪的冷卻管理器裡補登記，只能改用我們的
  光環格（挑選器「自訂 ID」→「光環」輸入增益的法術 ID）；那兩個名字用挑選器按鈕自己的語系字串（`L["Custom ID"]`、`L["Aura"]`）代入，不另取名。「脫戰也亮」照舊不給飾品欄／物品。`/mcdm aura` 多一段「觸發疊層」。

#### 沒有物品時隱藏／被動飾品不顯示（`Core/Catalog.lua`、`Core/Bars.lua`、`Core/Layout.lua`、`Options/Specs.lua`、`Options/SpellPopover.lua`、`Options/Preview.lua`，2026-10-05，G）

- **設定**：條層 `icon.hideNoItem`（沒有物品時隱藏，**預設關**）／`icon.hidePassiveTrinket`（被動飾品不顯示，**預設開**；舊存檔
  合併預設值補成開——使用者拍板，不套「舊存檔行為不變」），在 THEMED 的 `icon` 節（主題可繼承）。逐法術 `overrides[id].hideNoItem`／
  `hidePassiveTrinket` 三態（nil 跟隨條；`SPELL_FALLBACK` 指到條層、`OVERRIDE_GROUP` 歸 `"icon"`：條頁「清除圖示覆寫」一起清）。
  逐法術小窗的「一般」分頁：自訂物品只有前者、自訂飾品欄與暴雪的裝備欄冷卻格（`Catalog.ProxySlotOf`）只有後者；右鍵清除＝回條層。
- **判準**（`Catalog.HideReason(barKey, id)` → 理由, 要聽什麼；純函式 `ItemsGone`／`PassiveOf` 離線可測）：
  自訂物品＝主＋替代品的 `GetItemCount(id, false, true)` **全部明文 0**；飾品欄／代畫格＝那一格有裝東西、物品資料已載入
  （`IsItemDataCachedByID` 明文 true）、`GetItemSpell` 明文沒有使用效果。讀不到（秘密、資料沒到、API 不在）一律不收；
  資料沒到時 `RequestLoadItemDataByID` 一次並聽 `GET_ITEM_INFO_RECEIVED`。空格（沒裝東西）不屬於這條，照舊畫空格圖；
  飾品欄增益（slotbuff）不受影響。
- **不顯示的飾品（名單，2026-12-13）**：`profile.hiddenItems = { [itemID] = true }`（`DB.IsItemHidden`／`SetItemHidden`／
  `HiddenItemList`，跟著設定檔、不分條）。那一格**現在裝的東西**在名單上 ⇒ `HideReason` 回 `"listed"`（自訂飾品欄、代畫格、
  飾品欄增益；不看「被動飾品不顯示」的開關）。暴雪**自己給框**的裝備欄冷卻格不走 `HideReason`：
  `Catalog.EquipCellListed(id)` 成立時 `Bars.Relayout` 不放、不認領（停放掃描收走），`Occupancy` 同判準。
  名單上的**固定格位也不佔格**（`Layout.HiddenSlot("listed", …)` 一律 `"skip"`，使用者 2026-12-13）。
  入口兩個：逐法術小窗「一般」分頁的「不顯示這件」（`Pop.BuildTrinketRow`，勾的是那一格現在裝的物品）與條頁「圖示」節的
  名單視窗（`Options/HiddenItems.lua`：移除、補物品 ID、加入現在裝著的飾品）。
- **數量太多時不顯示（2026-12-13）**：`icon.hideCountOver`（預設關）＋`icon.countOverMax`（預設 99）；自訂物品的數量文字
  超過門檻就不寫（純函式 `Custom.CountText`）。逐法術只蓋開關，門檻照條層。暴雪自己的消耗品格的數字不歸這裡管。
- **放在哪一層**：決定 entries 的那一層（`Bars.Relayout`），不是 Catalog 的清單、也不是 alpha 0。理由：數量在戰鬥中會變、
  固定格位要看條（Catalog 的 `BarHasAuraSlot` 又會回頭讀 `BarBase`，放進清單層會繞回自己）；天賦條件放在清單層是因為它只在
  戰鬥外隨目錄事件變。排法 `Layout.HiddenSlot(理由, fixed)`：非固定 ⇒ `"skip"` 讓位（不放、後面的往前補）；固定格位（自己開、
  或光環格／飾品疊增益／可點擊強制）⇒ `"blank"` 空格（佔一格、什麼都不放，位置不動）。`Bars.Occupancy` 同一支判準
  （讓位的不佔、不算顆數，溢出跟著重算；空格照佔）。被收的自訂框／代畫格沒被 `Place` ⇒ `Custom.EndBar` 收起來（代畫格收掉時
  不拿 rec；`IsProxied` 照記，預覽才知道它是代畫）。暴雪自己給框的裝備欄格不歸這兩個開關管。
- **戰鬥中**：被收的是普通框（自訂物品／飾品欄的圖示框），`Hide` 照做；不在保護鏈上的條即時讓位。保護鏈上的條本來就是固定格位
  ⇒ 沒有物品的只會留空格、位置不動，不對保護框做結構寫入（被動飾品／沒有可追蹤增益的飾品跟著裝備走、戰鬥中不會變 ⇒ 固定格位也讓位，不留空格）；飾品欄增益疊層的持有框與可點擊的 secure 鈕照舊走 `ns.Write` 記帳到脫戰
  （那段期間空格上的鈕還點得到，點了沒有東西可用）。
- **事件**：每輪 `Relayout` 重記 `hideWatch[條]`（要聽的格與「理由:watch」簽章），`Flush` 結尾 `SyncHideEvents`：有開著的自訂物品格
  才註冊 `BAG_UPDATE_DELAYED`、有資料沒到的飾品才註冊 `GET_ITEM_INFO_RECEIVED`，沒有就一個都不聽。事件只排下一幀重算，
  簽章變了才把每一條都標 membership 重排（溢出可能跟著變）。換裝由 Catalog 的 `PLAYER_EQUIPMENT_CHANGED` 全部重排，不另聽。
- **預覽**：被收的格照樣列出、標暗（同天賦條件），提示寫原因；收掉的集合變了 `Fire("MissingChanged")` 通知預覽。
- **暴雪的消耗品格（戰鬥藥水、治療藥水、治療石）不做**：暴雪的格本身沒有「這一類有哪些物品」的清單，只記最後用掉的那件
  （`C_Spell.GetLastCategoryCooldownSource`，用過才有）與兩個寫死在它檔案裡的治療石預設物品，藥水類連預設都沒有。
  插件判不出「包包裡還有沒有這一類任何一件」；拿最後用掉那件的數量當判準，換別種藥水就會誤收。

#### 四層範圍：戰隊／職業／角色／專精（`Core/DB.lua`、`Core/Catalog.lua`、`Modules/Custom.lua`，2026-10-03 三層 P8、2026-10-12 加角色層）

設定檔本來就是帳號層（任何角色可選同一份），條、主題、資源條已經是「戰隊共用」，自訂項目與覆寫原本只到「同專精」。
現在多三層：**戰隊（用這份設定檔的每個角色、每個專精）＞職業（這個職業的所有專精）＞角色（這個角色的所有專精）＞專精**，**窄的蓋寬的**。
不做「同步」（改一筆就複製到別的專精）：共用的項目只有一份，改了每個地方都變。

**角色層（2026-10-12，使用者拍板所有種類都開）**：`profile.customChar[DB.CharKey()]`（「名字 - 伺服器」），同設定檔的兩隻角色各自一份。
排序上放在職業與專精之間，但要知道角色與專精其實是**正交的兩個維度**：專精層存在設定檔裡（`spells[specID]`），**同設定檔、同專精的每個角色共用**。
所以「角色 → 專精」不是單純變窄：這個角色的其他專精看不到了，但同設定檔的其他角色在這個專精反而看得到。逐法術面板的確認字照實寫這件事
（「只有這個專精會留著它，你的其他專精不再顯示；用這份設定檔的其他角色在這個專精也會看到。」）；同一筆同時在角色層與專精層時，專精層那筆生效。

- **資料形狀**：

  ```
  profile.spells[specID].custom       專精層（不動）           id "c:<index>"（陣列位置，刪中間一筆後面往前挪，照舊）
  profile.customChar[charKey]         角色層 { 一筆, … }      id "p:<uid>"（charKey ＝ DB.CharKey()，「名字 - 伺服器」）
  profile.customClass[classFile]      職業層 { 一筆, … }      id "k:<uid>"
  profile.customShared                戰隊層 { 一筆, … }      id "w:<uid>"
  profile.customNextUID               uid 流水號（三個寬層共用一個號碼空間、掃所有職業與所有角色的表；比現有最大的 uid 小就從最大的下一號接）
  ```

  寬層的一筆跟專精層同形狀，另外多 `uid`（穩定，刪別筆不會變、不用挪位）、`overrides`（**覆寫跟著那一筆走**，所有看得到它的專精讀同一份）、
  `hideUnknown`（這個角色沒學會那個法術時整格不列；預設開，`false` ＝ 照舊畫問號格）。種類多一個 `racial`（種族技能，不帶 spellID，
  每個角色照自己的種族解析成學會的那一個：`Presets.ResolveRacial(UnitRace 的英文 token, 學了沒)`，解不到 ＝ 不列）。
  三張寬層表**沒有預設值**：沒有 ＝ 只有專精層，舊存檔一切照舊（不遷移、`DB_VERSION` 不動；加角色層時也一樣）。
  寬層的特殊處理（uid、覆寫跟著那一筆、沒學就不列、刪除要問、不給「複製到其他專精」）一律走 `DB.IsWideScope(scope)`，角色層照寬層辦。
- **順序、隱藏、群組仍存在專精層**：`spells[specID].order[bar]` 可以放 `"k:3"`／`"w:7"`／`"p:9"`，所以同一筆在每個專精可以排在不同位置。
  專精表是同設定檔、同專精的角色共用的 ⇒ 別隻角色的 `"p:<uid>"` 會留在順序表裡；這隻角色的角色層沒有那個 uid ＝ 不存在（排版照常略過），
  號碼空間共用所以不會撞到自己的。
- **角色 key 讀不到**（`UnitName`／`GetRealmName` 還沒有值、離線測試）⇒ 角色層當不存在、也不能寫（`DB.ScopeList("char")` 回 nil），不會落到 `"? - ?"` 那一格。
- **id 解析只有一個出口** `DB.ParseCustomID(id) → "spec"|"char"|"class"|"shared", 編號`（前綴 `c`／`p`／`k`／`w`；組 id 走 `DB.ScopedCustomID`）；
  `DB.CustomIndex`／`Catalog.CustomIndex` 是它的薄包裝（只認 `c:`）。
- **生效清單** `DB.EffectiveCustom()` → `{ { id, key, entry, raw, scope }, … }`（戰隊 → 職業 → 角色 → 專精的順序接）：
  `Catalog.Bar`／`Info`／`BarHasAuraSlot`、`Custom.Sync`、設定頁都吃它。合併是純函式 `DB.ResolveScopes(shared, class, char, spec, resolve)`
  （2026-10-12 多了第三個參數 `char`；呼叫點只有 `EffectiveCustom` 與 `DB_test`）：
  同一個身分（同種類＋同主 ID，光環還要同 filter；`DB.CustomIdentity`）在多層都有時只有最窄那層生效，寬的那筆對這個專精當不存在
  （條上不列、設定頁清單不列、挑選器「已在…」區也不列）。`resolve` 是 `DB.CustomView`：種族技能換成那個法術的唯讀視圖
  （metatable 讀原本那筆：`bar`、`placeholder`、`overrides` 都是原本的）、寬層沒學的不列。每次現算不快取（寫入路徑太多），
  2026-10-04 起 memo（customGen＋每幀戳記，見「設定讀取的 memo 與前置鍵」），「學了沒」與種族技能的解析本來就是同一幀共用。框照身分池化：同一個法術換了層（id 換了）拿的是同一顆框。
- **覆寫的唯一分流點** `DB.OverrideTable(id)`（只回表；整張拿掉走 `DB.DropOverrideTable(id)`，同一套分流）：寬層 → `entry.overrides`，其餘 → `spells[specID].overrides[id]`。`ns.SpellOverride`／`SpellSetting`、
  `SetOverride`、`CountOverrides`、`ClearOverrides`、`ResetOverrides`（還原此法術）、`HasOverrides`、天賦條件（`Catalog` 的 `TalentCondOf`）、
  刪自訂語音時清音效（`Sound.CustomRemove`）都走它或照它分流。
- **範圍切換** `DB.MoveCustomScope(id, newScope) → 新 id`：那一筆連覆寫搬到目標層、配新 id。專精 → 寬層：目前專精的順序／隱藏／群組裡換新 id，
  專精層那筆照 `RemoveCustom` 拿掉（後面的 `c:j` 往前挪）；寬層 → 專精：**只搬到目前專精**（追加到尾端），目前專精換新 id、其他專精的舊 id 清掉；
  寬層 ↔ 寬層：所有專精換新 id。目標層已經有同身分的 ⇒ 不動、回 `"exists"`。往寬搬時其他專精若已有同身分的自己那筆，照窄蓋寬自然不重複（不自動刪）。
- **刪除**：寬層的一筆刪掉 ＝ 看得到它的每個專精都沒了；`RemoveCustom` 對 `k:`／`p:`／`w:` 不挪位，清掉**所有專精**順序／隱藏／群組裡的那個 id。
  設定頁先跳確認窗（專精層照舊不問）。刪自訂群組時寬層上的那幾筆一樣回增益圖示（光環）／核心技能（其他）。
- **複製到其他專精**只給專精層（寬層本來就每個專精都看得到，`CopyCustomEntry` 對 `k:`／`p:`／`w:` 回 false）。
- **匯出／匯入、複製設定檔**：三個寬層都在設定檔裡，`CopyProfile`（整份深複製）與匯出字串自然帶著；`DecodeProfileString` 補形狀檢查
  （`customShared` 不是表、`customClass`／`customChar` 裡不是表的那個職業／角色、`customNextUID` 不是數字 ⇒ 丟掉那一項，不擋整份）。
  角色層照 key（「名字 - 伺服器」）原樣帶：匯入到同名同伺服器的角色看得到，給別人的字串裡就是幾筆用不到的資料（也等於帶著角色名字）。
  從 Ayije 匯入只產生專精層。「恢復預設」整份清空，寬層一起沒了（跟以前一樣）。
- **重排的時機**：學會／忘掉技能（`SPELLS_CHANGED`、換天賦）讓寬層的「沒學就不列」結果變了 ⇒ 目錄簽章帶著寬層的生效結果（`CustomSig`）⇒ 廣播
  `CatalogChanged` ⇒ 整套 membership 重排。
- `/mcdm debug`：自訂項目每筆印 id、範圍（戰隊／職業／角色／專精）、種類與 ID、所在條；寬層裡這個角色看不到的筆數另印一行（角色層只算這隻角色的）。
- ⚠ 已知限制：
  - 「沒學就不列」只看法術（含種族技能）；物品、裝備欄、光環格沒有「這個角色用不到」的判斷（包包裡沒有照樣列、數量 0）。
  - 「學了沒」讀不到時當學了（跟自訂法術同一支 `Catalog.SpellKnown`），種族技能那時解析成表裡的第一個。
  - 在某個專精被「沒學就不列」藏掉的寬層項目，在那個專精的預覽上點不到（要到看得到它的專精去改／刪），或把那一筆的「未學會時不顯示」關掉。
  - 手動加自訂 ID 時，這個專精已經看得到同一個（任何一層）就不收；想要「這個專精另外一份」要用範圍切換，不是再加一次。

### 內建冷卻（kind = "timer"，`Modules/Timers.lua`、`Modules/Custom.lua`，2026-10-17）

暴雪不公開的內建冷卻，收觸發訊號、自己用 `GetTime()` 計時，畫成一格自訂格。目前只有**薩滿的自然守護者**
（天賦 30884：血量掉到 35% 以下自動補血，之後 45 秒不能再觸發）。
`C_Spell.GetSpellCooldownDuration(30884／31616)` 都拿不到東西，所以「追蹤法術冷卻」的自訂格畫不出來；遊戲只給觸發那一刻
`SPELL_UPDATE_COOLDOWN` 的 spellID／baseSpellID 帶 **31616**（治療效果的 ID，不是天賦本身）。秒數與起點都是自己的明文數字，
畫圖與算術在任何場合都安全（`wow-121-duration-objects` 筆記的「施放後固定秒數」那一條路，對外照實標示「內建冷卻」）。

- **一筆的形狀**：`{ kind = "timer", key = "naturesGuardian", bar }`（寬層照舊多 `uid`／`overrides`／`hideUnknown`），沒有 spellID。
  身分 `"timer:<key>"`（判重、窄蓋寬、池化）。key 不認得（定義拿掉了、匯入別人的設定）⇒ `DB.CustomView` 回 nil、當不存在；
  寬層照 `hideUnknown` 問天賦點了沒（`opts.talentKnown` ＝ `Catalog.TalentKnown`——天賦被動問 `SpellKnown` 會誤判沒學），
  沒點就不列；專精層與 `hideUnknown = false` 畫問號格。定義表 `TM.DEFS` 由呼叫端注入（`opts.timerDef`），DB 仍是純函式。
- **秒數**：45；先知英雄天賦「自然和諧」（443442）點了 ⇒ 元素 35、恢復 30、其他專精扣 fallback 10（觸發那一刻才問，數字待實機驗）。
- **規則**：0.05 秒內重複派送的事件不算新的一次；冷卻跑到一半又觸發 ⇒ **重新起算**（不是延長）。
  `PLAYER_ENTERING_WORLD`（與登入）之後 2 秒內的觸發不算（讀取時暴雪一次派一大串冷卻更新）。天賦明文沒點不起算。
  **不清除**：讀取畫面、死亡、換專精都不清（內建冷卻是角色身上的狀態）；首領戰開始會不會重置待驗。
- **到期**：一個 `C_Timer.After(剩餘 + 0.05)`＋世代號，中間不輪詢；轉圈／條身由格子上的 Cooldown 框自己畫。
- **存檔**：`MiliUI_CooldownManager_DB.timers[角色]["naturesGuardian"] = { s = 起點, d = 秒數 }`，角色層、不在 profile
  （追蹤狀態不是設定，同 `procdeck`）。`"Loaded"`（PLAYER_LOGIN、DB.Init 之後）讀回：剩餘 ≤ 0、起點在現在之後或剩餘比秒數長
  （重開機 `GetTime()` 歸零）就丟掉。冷卻中 /reload 會接著倒數。
- **畫法**（`Modules/Custom.lua` 的 `UpdateTimer`，照 `UpdateItem` 的明文分支）：圖示與名字問定義的 `icon` 法術（逐法術自訂圖示優先），
  起點／秒數跟上次 arm 的不一樣才重 arm（`SetTimeFromStart` → 轉圈或條身＋秒數 → `Glow.CooldownStarted`＋`ArmProbe`），
  `rec.cdOnCD` 給冷卻狀態效果與「就緒時一直亮」、去飽和照逐法術 `desaturate`。天賦沒點 ⇒ `rec.known = false`、問號、不套冷卻狀態效果。
  起算／到期／天賦事件由 Timers 叫 `Custom.TimerChanged(key)` 只標那幾格；冷卻／數量事件不聽（`CU.WantedEvents` 與 `activeNonAura` 只算
  spell／item／slot）。滑鼠提示畫天賦本身（`Decorate` 的 ShowTip）。
- **`rec.spellID` 刻意留 nil**：SpellIndex、按鍵文字、可點擊、觸發發光、施放後提醒、資源檢查的法術路徑都靠它與 `kind == "spell"`
  判「能施放的法術」，內建冷卻一律不進去。逐法術面板因此只剩一般（範圍、未學會時不顯示、所在條、天賦條件）、圖示（自訂圖示）、
  文字（倒數）、外觀（去飽和、冷卻狀態）、發光（就緒發光）、音效（就緒音效）；觸發發光與按鍵文字那幾列對 timer 另外藏掉。
- **挑選器**：常用預設「防禦技能」在法術後面接這個職業**天賦有點**的內建冷卻，一列「自然守護者（內建冷卻）」，預設範圍職業層。
  圓環條不收（`RingRefuses` 只收光環格）。
- **探針** `/mcdm timer`（字串不進語系檔）：天賦／自然和諧有沒有點、現在觸發的秒數、剩幾秒；觸發參數明文／秘密次數（戰鬥中、脫戰）、
  進場抑制掉幾次、最近 5 次起算、最近 20 筆事件。

### 戰鬥藥水代畫（kind = "potion"，`Modules/PotionWindow.lua`、`Core/Bars.lua`、`Core/Catalog.lua`、`Modules/Custom.lua`，2026-10-20）

喝了戰鬥藥水，暴雪的「戰鬥藥水」增益格常常不出現——那一格**不知道你喝的是哪一瓶**：它的 spellID 只在 `OnCooldownIDSet` 那一刻問
`C_Spell.GetLastCategoryCooldownSource(4)`，增益檢視器又不聽 `SPELL_UPDATE_COOLDOWN`，喝下去之後沒有路徑更新它。
實機（關掉本插件的原版暴雪）：流光藥劑 30 秒，前 23 秒整格不出現，脫戰後才補上最後 7 秒。插件不能替暴雪重建（污染，戰鬥中碰秘密值就炸）。
所以照同類插件的做法自己計時：`UNIT_SPELLCAST_SUCCEEDED`（player）對上戰鬥藥水 ⇒ 從施放那一刻起算固定秒數，暴雪那一格**沒生效**的期間由我們的框代畫在原位置；
暴雪自己生效了照舊放暴雪的 item。**刻意簡單**：沒有設定、沒有存檔、不讀光環、不猜新藥水。

- **認哪些**：`Presets.ITEMS` 裡不在 `ITEM_NO_BUFF`／`ITEM_NOT_COMBAT`（隱形）的組 → 同 key 的 `Presets.AURAS` 增益 ID（施放事件帶的就是增益 ID，流光 1295132 實機對過）。
  每季換藥水改 Presets 就好。秒數：`Presets.AURAS` 那一組的 `secs`，沒寫＝30。
- **視窗**：同一時間一個（共用冷卻），新的一瓶取代、重新起算；50ms 內同一個法術的重複派送不算。收掉：到期（`C_Timer.After`＋世代號）、死亡。
- **放格**（`B.PotionProxyHere`，Relayout 與 Occupancy 共用）：視窗開著＋`Catalog.PotionProxyOf`（暴雪的數字 id、物品冷卻類別 4、來源是增益圖示／增益長條，
  搬進自訂群組的照算）＋不是「不顯示」的格＋不是圓環條。暴雪那一格 `AuraPresent` 為 false 或沒給框 ⇒ 放 `Custom.PotionProxy(id, 條)`，暴雪的 item 不認領（停放掃描收走）。
  核心／輔助那一格戰鬥藥水是冷卻格（暴雪有 `SPELL_UPDATE_COOLDOWN`），不代畫。
- **畫法**（`UpdatePotion`，照內建冷卻的明文路徑）：框的形狀照所在的條（長條／圖示）。起點／秒數 → `C_DurationUtil` 物件 → 長條條身 `SetTimerDuration(RemainingTime)`＋秒數、
  圖示轉圈（reverse，跟暴雪增益圖示一樣）。圖示是類別圖示 `INV_Potion_114`（跟暴雪那一格一致），長條名字是喝的那瓶的增益名；逐法術覆寫照那一格的 cooldownID 走。
  增益不是冷卻：`rec.spellID` 留 nil、不武裝探針、不去飽和、不寫 `cdOnCD`、不疊增益／觸發疊層。滑鼠提示：光環讀得到畫光環，否則畫那瓶的法術說明。
- **生效發光**：`Glow.SyncActive` 對代畫框判「視窗開著」，開關照那一格的逐法術 `activeGlow`（圖示形狀才畫，長條本來就不畫發光）。
- **出現／消失音效與語音**：視窗開／關（到期、死亡）時 `Sound.OnPotionWindow` 照那一格的 `gainSound`／`loseSound`／`gainSpeak`／`loseSpeak` 送進同一個批次；
  視窗開著、收掉後 1.5 秒內，暴雪那一格自己的出現／消失掛勾不排（暴雪那格常在後段才補上生效，不擋會再響一次、結束時疊兩次）。
  視窗開之前同一幀暴雪先響的那一次，跟視窗的出現同一個節流 key，只響一次。
- **已知限制**：喝到一半 `/reload` 那一瓶不再代畫；戰鬥中被取消照計時跑完（消失音效也照計時響）；秒數文字照自訂框的字樣（不是增益持續時間那組）。
- **除錯**：`/mcdm debug` 一行「戰鬥藥水視窗」：視窗（法術、剩餘）、代畫中幾格、開過幾次、秘密 spellID 幾次、認得幾個法術、最近開、最近收（含理由）。

### 可點擊的自訂群組（`Core/Clickable.lua`）

自訂的**圖示**群組（`bars.g<n>`，`kind == "icons"`、`source == "custom"`）的版面節多一個勾選「可點擊」
（`bar.clickable`，nil 當 false，不做遷移；判準只有 `DB.BarClickable`）。勾了之後每一格點下去就施放那個法術／
使用那件物品，跟快捷列按鈕一樣；提示、發光、按鍵文字、淡出都照舊。

- **做法：每一格上面蓋一顆透明的 `SecureActionButtonTemplate` 鈕**（parent 與錨點都是條的容器、座標＝那一格的
  rect、層級容器 +40、沒有任何貼圖）。屬性（`type`／`spell`／`item`／`slot`）在戰鬥外寫好，戰鬥中由引擎處理
  點擊，我們的 Lua 不碰施法 API。暴雪的 item 不能變成按鈕（不能 SetParent、不能寫欄位）；自製圖示框每次重排都
  SetPoint／SetSize／Show，也不能換成 secure 模板。
- 動作：自訂法術 `spell`＝**基底 id**（引擎自己放覆寫後的；覆寫戰鬥中會變、屬性卻鎖著）、自訂物品
  `item = "item:<id>"`（照身分不照包包格）、飾品欄 `item`＋`slot`、從核心／輔助拖進來的暴雪技能（有裝備欄就
  `slot`，否則基底 `spellID`）。光環格、增益類來源、物品冷卻類別（藥水那種一格代表一整類）、占位格、秘密值 ⇒
  那一格的鈕收起來（留著沒屬性的鈕會搶 hover，光環格的暴雪提示就出不來）。判斷是純函式 `Clickable.Resolve`。
- **強制固定格位**：鈕錨在容器上 ⇒ 容器變成隱式保護框，格子在戰鬥中不能動，鈕才跟得上。跟「條上有光環格」
  同一套（`Bars` 的 `fixed`、設定頁那一列停用＋黃字原因）。
- 寫入：鈕的 SetPoint／SetSize／Show／Hide／SetAttribute／ClearAllPoints 一律走 `ns.Write`，三種各自簽章去重
  （`place`／`action`／`shown`），沒變不寫 ⇒ 戰鬥中重排沒有保護呼叫；變了就記帳到脫戰。鈕只在戰鬥外建：戰鬥中
  需要新鈕 ⇒ 記 pending，`PLAYER_REGEN_ENABLED` 一次性要求那條重排補建。不可點擊／被刪的條 `Release`（Hide＋
  ClearAllPoints、簽章清空），已經收過的不再排寫入。
- 鈕只掛 `OnEnter`／`OnLeave`（轉給 `Decorate.HoverEnter／HoverLeave`，提示照樣錨在 overlay 上）；**不准**
  PreClick／PostClick／OnClick／OnMouseDown（同一次點擊派送裡排在 secure 動作前面的插件 Lua 會把施放染髒）。
  鈕身上不寫 Lua 欄位，狀態放 `Clickable.lua` 的弱鍵表。
- overlay 的滑鼠旗標不動，兩種疊層順序都成立：鈕在上 ⇒ hover 由鈕轉提示、點擊到鈕；item 在上（群組 strata 比
  檢視器低）⇒ hover 照舊由 overlay 收、點擊穿到底下的鈕（待實機驗證暴雪 item 自己收不收點擊）。
- **編輯模式中鈕全部收起來**（`EditModeChanged` → 有鈕的條重排、`Place` 照 `EditMode.active` 當作沒有動作）：暴雪的
  選取框模板是 MEDIUM／層級 1000，群組 strata 設得比 MEDIUM 高（或模板建不出來、用自製選取框）時鈕會蓋在
  選取框上面，拖曳變施放。戰鬥中進出編輯模式 ⇒ 收／放照 `ns.Write` 記帳到脫戰。
- ⚠ 已知限制：顯示條件／淡出是容器 `SetAlpha`，**淡到 0 的群組鈕還在、照樣收點擊**（看不見但點得到、擋住點世界）。
  鈕是保護框，戰鬥中不能跟著條件 Show／Hide；要做得用 secure 狀態驅動把能寫成巨集條件的那幾種搬過去，先看實機回報再說。
- **內建條（核心／輔助／增益／增益長條）與長條型群組不做**：內建條的格子是暴雪的框、本來就由暴雪排，等玩家
  真的有需求再說。拖曳法術進群組、右鍵／修飾鍵另外指定動作也不做。
- 離線測試：`Tests/Clickable_test.lua`（Resolve 每一列、簽章去重、EndBar／Release、戰鬥中不建鈕）、
  `Tests/DB_test.lua` 第 10 節（預設值與判準）。

### 效果（`Core/Glow.lua`、`Core/Keybinds.lua`）

- **觸發發光**：後掛勾 `ActionButtonSpellAlertManager:ShowAlert／HideAlert`，frame 是我們認得的 item 就在 overlay
  上畫 MiliUIGlow（pixel／autocast／button／proc），暴雪的 `SpellActivationAlert` 熄 alpha（不 Hide）。
  條層「觸發發光」開著（或法術覆寫成開）才接管；都關時還給暴雪。自訂法術聽 `SPELL_ACTIVATION_OVERLAY_GLOW_SHOW／HIDE`。
  **暴雪的冷卻格也自己聽那兩個事件**（2026-10-05，`G.OnOverlayEvent`）：暴雪的 `NeedSpellActivationUpdate` 拿事件 id 比
  `item:GetSpellID()`，目標身上有這格追蹤的減益時它回減益 id ⇒ 事件被丟掉、晚 3～5 秒才亮（血魄心臟打擊的緩速＋薩萊因吸血鬼打擊）。
  比對基本法術／目錄的覆蓋／當下的 `FindSpellOverrideByID`，認到的 id 記 `rec.procEventID`（熄的時候覆蓋已換回也認得）；
  暴雪 RefreshData 拿減益 id 問出來的 `HideAlert` 在那個 id 還 `IsSpellOverlayed` 時擋掉。只改我們接管的發光，暴雪自己的
  `SpellActivationAlert` 不碰（要它亮得在暴雪框上建欄位）。⚠ 待實機驗證：戰鬥中事件 id／`IsSpellOverlayed` 是不是明文
  （讀不到 ⇒ 退回原本只靠 manager 掛勾的行為）。
- **充能滿了發光**（2026-10-05，`G.SyncFull`，參考 EUI 的 Max Stacks Glow）：充能技能每一層都回滿時一直亮。開關與繼承跟觸發／就緒
  同一套：條層 `glow.full`（**預設關**，樣式／顏色／線條／粗細／預覽）＋逐法術 `overrides[id].fullGlow`（小窗「發光」分頁，下一列灰字）。
  判斷只讀明文：`Decorate.IsChargeSpell`（maxCharges > 1）＋ `GetSpellCharges().isActive` 明文 false；不讀 currentCharges；
  isActive 讀不到 ⇒ 不亮。法術：暴雪冷卻格＝目錄基本法術＋當下 `FindSpellOverrideByID`，自訂法術＝ overrideID／spellID；
  裝備欄／物品／增益條不做。時機：排版＋ `SPELL_UPDATE_CHARGES`（只有開著的充能格進 `fullWatch`，有人看才註冊事件）。
  ⚠ 待實機驗證：戰鬥中 `isActive` 是不是明文；最後一層回滿那一刻有沒有派 `SPELL_UPDATE_CHARGES`。
- **生效發光**：暴雪增益格（增益圖示列、增益長條、搬進自訂群組的增益）與自訂光環格在光環生效期間一直亮。
  **開關與繼承跟觸發／就緒同一套**（2026-10-03 使用者改回）：條層（或跟隨主題）`glow.active` 有啟用（**預設關**）、
  樣式、顏色、線條數、粗細與預覽；逐法術只蓋開關（`overrides[id].activeGlow`，小窗「發光」分頁一列勾選框＋「（跟隨…）」）。
  玩家多半是條層關著、在個別法術上打開。舊存檔的 `activeGlowColor`／`activeGlowType` 不再讀（算在 glow 組，「清除發光覆寫」會清掉），
  從 Ayije 匯入也只帶開關不帶顏色。「脫戰也亮」（`activeGlowOutOfCombat`，預設真、只存 false）：小窗下一列；
  `PLAYER_REGEN_*` 時四條全部重對一次；自訂光環格不提供（發光烘在受保護的按鈕裡，戰鬥中切不了）。
  同一格開了**層數發光**（見「層數門檻發光＋長條層數門檻換色」）時生效發光不畫（互斥，層數的為準）。
  覆寫分組是 `glow`（跟觸發／就緒一起清）。從 Ayije 匯入 `spellRegistry[spec].glowEnabled`。
  **暴雪的冷卻格（核心／輔助，含搬進自訂群組的）也有**（2026-10-03，反魔法護罩使用中要亮）：「生效」＝暴雪正在倒增益持續時間，
  訊號是 `Cooldown:SetUseAuraDisplayTime(旗標)` 的後掛勾（`rec.auraFlag`，值變了就 `Glow.SyncActive`）。實機 log 確認：
  按下去 true、增益掉了 false、戰鬥中是明文。冷卻格的 `IsActive()`／item 的 `cooldownUseAuraDisplayTime` 欄位／`IsExpired()`
  在 12.1 都不能用（各自跟著重排翻、永遠 false、永遠 true）。自訂法術／物品沒有「先倒增益」那段，不提供。
  自訂光環格吃同一個開關：發光在 `initializeFrame` 裡用 MiliUIGlow 的 Attach 系列建在引擎按鈕底下（按鈕只在光環存在時顯示），
  樣式／顏色／格子尺寸進容器簽章，改了換容器、戰鬥中改等脫戰。
- **就緒發光**：探針（見「與計畫不同」第 28 條）；亮 `glow.ready.duration` 秒（預設 3），期間技能用掉（進了新的冷卻，GCD 不算）就提早熄；回充中的多充能技能不提早熄（暴雪每次 GCD 都重設充能計時，分不出來）。
  「就緒時一直亮」（`whileReady`）明文判得出冷卻中時**真的 Stop**、宿主 alpha 還原 1，就緒才 `Start`（效能修整 E3 #12：以前是發光照開、宿主 alpha 0，
  MiliUIGlow 的共用 driver 照樣每幀算）；`rec.readyWhile` 仍是「這格開著這個模式」。秘密值時照舊發光一直開著、交給宿主的 `SetAlphaFromBoolean`。
  「觸發」樣式在裝了 Masque 時改用 Masque 的方形循環圖（`Masque/Textures/Square/SpellAlert-Loop-Modern`，6×5、每格 84px，沒有入場動畫），
  沒裝就是暴雪的圓角圖集；只換貼圖，不碰 Masque、不讀它的設定。
  皮是非方形（圓形、六角形）時發光跟著皮的形狀（2026-10-05，F）：形狀從交給 Masque 的框上唯讀 `_MSQ_CFG.Shape`
  （`ns.Masque.ShapeOf`，唯一讀 Masque 內部資料的例外），貼圖走它的公開 API——觸發用 `GetSpellAlertFlipBook("Modern", 形狀)`
  的循環圖、快捷鍵閃光用 `GetSpellAlert(形狀)` 的 Glow／Ants（拿不到就改畫該形狀的觸發）、像素與自動施法改畫該形狀的觸發
  （顏色照設定）。形狀進發光簽章：換皮、群組停用就照記下的樣式停掉重畫。格子沒交給 Masque（沒裝、米利模式、長條）第一行就短路。
  光環格家族的生效發光同一套映射，形狀從探針／疊層底下的冷卻格讀、進容器簽章，`initializeFrame` 裡 Attach 之後換貼圖。
  設定頁的觸發／就緒發光各有一顆「預覽」樣本圖示，常亮目前的樣式與顏色（`ns.Glow.PaintOn`／`StopOn` 與格子共用）。
- **無損刷新**：後掛勾 item 的 `ShowPandemicStateFrame／HidePandemicStateFrame`，邊框換 `pandemic.color`，
  `pandemic.bars` 時長條條身也換色、圓環條換整圈填色（`rec.pandemicSwipe`，AfterCooldown 照它蓋回）；Hide 換回。
  暴雪自己的紅框（`item.PandemicIcon`，框池借的）**一律熄**（alpha 0，借到的記在 `rec.pandemicFX`，收回與 `/mcdm release` 時還 1），
  提示只有我們這一套，「邊框換色」關掉就完全不變色；粗細 0 的圖示／米利長條平常沒邊框，排法記進 `rec.hiddenEdges`，期間亮 1 像素。
  暴雪判定靠 `C_UnitAuras.GetRefreshCarryOverDuration`（伺服器說重放能延續幾秒），不看冷卻 ⇒ 實際刷不到的增益（血族之裔）也會亮。
  暴雪在 OnUpdate 裡每幀叫這兩支 ⇒ 掛勾本體**不包** `ns.Guard`
  （無事路徑只有弱鍵表查詢＋布林，不可能拋錯），狀態真的變了才進 Guard 包著的套用（效能修整 E3 #13，全插件唯一的例外）。
  圖示外觀＝Masque 時平常不畫我們的邊框，無損刷新期間才把那圈彩色邊框亮出來（粗細照設定、至少 1），Hide 藏回去。
- **按鍵文字**：`FindSpellActionButtons`（覆寫法術優先）→ 格號 → 綁定指令（主動作條目前那一頁／左下右下右側／
  動作條 6–8，照暴雪 `MultiActionBars.xml` 的 actionpage 與按鈕模板的 buttonType）→ `GetBindingKey` → 縮寫
  （Shift→s、Ctrl→c、Alt→a、滑鼠鍵→M4、數字鍵盤→N5…）。物品掃動作條格子。綁定／動作條事件 0.2 秒合併重算。
- 發光宿主是 overlay 底下自己的框，尺寸由排版給（不從 item 讀）；停放時發光一律熄。

### 冷卻狀態效果（`Core/Decorate.lua`、`Core/SpellIndex.lua`、`Modules/Custom.lua`）

核心／輔助技能與自訂法術／物品／飾品欄的圖示照「是不是在冷卻」改變顯示。設定 `icon.cdState`（主題 → 條的繼承，跟「圖示」那一節的跟隨）：
`"none"`（預設，不變）｜`"dim"` 冷卻中變暗（`icon.cdStateAlpha`，預設 0.4）｜`"hideOnCD"` 冷卻中看不到｜`"hideReady"` 轉好時看不到。
逐法術覆寫 `overrides[id].cdState`（`SPELL_FALLBACK` 指到條的值、`OVERRIDE_GROUP` 歸 `"icon"`：條頁圖示節的「清除覆寫」會清掉它）；
透明度逐法術不另給控件（覆寫欄位有登記，吃條的值）。舊存檔沒有這兩欄 ＝ 合併預設值補成 `"none"`／0.4，不遷移、`DB_VERSION` 不動。

- **設定頁**：主題頁與條頁的「圖示」節一列下拉「冷卻狀態」＋滑桿「變暗後的透明度」（10%～90%，只在「冷卻中變暗」時能動）＋一列灰字。
  增益兩條（內建）與長條類的條不顯示這幾列。**逐法術面板**（冷卻類才有）一列下拉，第一項「跟隨這一條」＝清掉覆寫，右鍵清掉。
- **判斷「真的在冷卻」**（`Decorate.CooldownState`）：裝備欄項目沿用 `EquipRealCooldown`；有法術的先讀 `C_Spell.GetSpellCooldown`
  的 `isActive`／`isOnGCD`（兩個都是明文才算，`isActive and not isOnGCD`）；讀不到改問 `GetSpellCooldownDuration(id, true):IsZero()`
  （可能是秘密布林）；沒有法術的類別項目讀暴雪 item 的 `isOnActualCooldown`（`rawget`，只讀）；都判不出來 ⇒ 不動（只跟條的 alpha）。
  GCD 不算冷卻；充能法術還有充能＝不算冷卻中（兩支 API 在有充能時都是「沒在冷卻」）。
- **alpha 的唯一出口** `Decorate.ApplyItemAlpha(item, rec, barAlpha)`：`Bars` 放格與 `Reapply`（同步放回）、`Visibility.Apply`、
  `SetCooldown` 後掛勾、就緒探針全走這支。模式 × 狀態 → 兩個 alpha 是純函式 `StateAlphas`（dim：條 × x／條；hideOnCD：0／條；hideReady：條／0），
  所以淡出（顯示條件）＋變暗是兩者相乘。明文 ⇒ `SetAlpha`；秘密 ⇒ `SetAlphaFromBoolean(zero, 轉好的, 冷卻中的)`（交給引擎挑，之後不讀回那顆框的 alpha，
  `rec.alphaSecret` 記著、`/mcdm debug` 印「秘密」）。編輯模式中不套（全亮）。模式快取在 `rec.style.cdState`（`Decorate.Apply` 寫，兩個欄位都進簽章）；
  長條與增益類一律 nil。
- **什麼時候重算**：排版、顯示條件、`SetCooldown` 後掛勾（暴雪每次刷新冷卻都會經過）、`SPELL_UPDATE_COOLDOWN` 延一幀（跟隱藏 GCD 轉圈同一輪，
  `Decorate.OnCooldownBatch`）、**轉好的那一刻**（就緒探針：`Glow.ReadyOn` 把「這格設了冷卻狀態」也算進來，探針照建照武裝；`Fire` 與暴雪 `Clear` 的後掛勾
  在發光／音效判斷之前先 `Decorate.RefreshState`，`Fire` 那次 0.1 秒後再補算一次，蓋過探針與本尊到期差的那幾毫秒）、進出編輯模式。
- **自訂法術／物品／飾品欄**（`Custom.ApplyState`）：框是容器的子框，條的淡出由容器帶 ⇒ 這裡的條 alpha 當 1。物品／飾品欄用 `UpdateItem` 算好的明文
  `onCD`（`rec.cdOnCD`）；法術用同一組明文旗標，讀不到改 `rec.dur:IsZero()` → `SetAlphaFromBoolean`。未學會（問號）、空的飾品欄、編輯模式中 ⇒ 1。
  `Custom.Update` 結尾與 `Place` 都叫；進出編輯模式另外延一幀重套一次（`Visibility.ApplyAll` 不碰自訂框）。
- **提示**：明文判得出「這格現在看不到」（`rec.stateHidden`）時滑過不冒提示；秘密值路徑不知道藏了沒，照舊顯示。
- **預覽**：假冷卻的格（奇數格）照設定畫：變暗用設定的透明度、兩種隱藏畫成 0.25（完全看不到就點不到了），`Decorate.PreviewStateAlpha`。
- **精準重算**（`Core/SpellIndex.lua`）：`SPELL_UPDATE_COOLDOWN` 的參數（11.1.5 起 `spellID, baseSpellID, category, startRecoveryCategory`，12.1 加 `itemID`）
  裡 `spellID` 是明文數字、`category`／`startRecoveryCategory`／`itemID` 都是 nil、而且 `spellID` 或 `baseSpellID` 查得到索引 ⇒ 只跑那幾格
  （`Decorate` 只重算命中的暴雪 item、`Custom` 只標命中的那幾筆 `rec.dirty`，`Custom` 的 Flush 也改成只更新標髒的）。其餘一律全掃——
  暴雪自己的檢視器對共用冷卻（category）、GCD 開始（startRecoveryCategory）、物品（itemID）都會刷新別的格，我們沒有那些對照，全掃才不會漏。
  同一幀的多次事件合併（任何一次是全掃就全掃）。`/mcdm debug` 的「法術索引」一行印索引大小與精準／全掃次數。
  - **處理器只有一支**（效能修整 E3 #8，2026-10-04）：`Core/SpellIndex.lua` 分類一次、合併、延一幀，`SI.Subscribe` 的消費者各拿同一份
    `(all, entries, gcd)`。消費者的 `wants()`（Decorate：`D.cdWork` 非空；Custom：生效中有非光環項目）全部回 false ⇒ 事件來了直接走。
  - **全掃只走 `Decorate.cdWork`**（弱鍵表 rec → item）：認領中、沒停放、開了隱藏 GCD／冷卻狀態／就緒時一直亮的暴雪 item。
    維護點：`Decorate.Apply` 結尾（簽章命中與完整套用時重算 `rec.cdNeed`／`rec.cdReady`，前置鍵命中只重判認領／停放）、
    `Glow.OnParked`（移除）、`Glow.ApplyReadyState` 翻 `rec.readyWhile`（重判）。迴圈裡照舊檢查身分／認領／停放。
  - **GCD 開始精準**（`SI.GCD_PRECISE = true`）：`startRecoveryCategory` 有值、`spellID` 明文、`category`／`itemID` 是 nil ⇒
    命中的格整套重算＋`cdWork` 裡其餘開了隱藏 GCD 的格只重算 GCD 轉圈（GCD 不影響「在不在冷卻」；暴雪每次 GCD 對每一格
    `SetCooldown`，冷卻狀態與就緒發光另有後掛勾補算）。查不到也算精準（施放沒追蹤的法術）。**自訂項目在 GCD 開始時照舊全標**
    （自訂框沒有那個後掛勾當安全網）。`GCD_PRECISE = false` ⇒ 回到帶 GCD 類別一律全掃。
- ⚠ 已知限制：
  - 可點擊群組：隱藏的格鈕還在、照樣點得到（跟淡出同一個限制）。
  - 秘密值下判不出來的類別項目（藥水那種，暴雪的欄位讀不到時）維持顯示。
  - 隱藏的格上面的發光（觸發／就緒）、按鍵文字跟著看不到（都是 item 的子框）；「轉好時看不到」配就緒發光沒有意義。
  - 精準重算的條件很保守：施放技能那一下的事件幾乎都帶 GCD 類別（`GCD_PRECISE` 關掉時 ⇒ 全掃）；精準的多半是冷卻結束／重置那種只帶 spellID 的事件。

### 隱藏暴雪的就緒閃光（`Core/Decorate.lua`、`Core/Bars.lua`、`Core/DB.lua`、`Options/Specs.lua`，2026-10-14，玩家要求）

暴雪的核心／輔助 item 模板帶一個 `CooldownFlash` 子框（圖集 `UI-HUD-ActionBar-GCD-Flipbook` 的翻頁動畫，0.75 秒 22 格）：
`RefreshSpellCooldownInfo` 在 `cooldownPlayFlash and not isExpired` 時把 `FlashAnim` 的 startDelay 設成「剩餘時間 − 0.75」再 Play ⇒
冷卻結束前 0.75 秒在圖示上閃一下。`cooldownPlayFlash` 來自 `isOnActualCooldown`（法術／裝備欄：GCD 不播）、充能路徑一律 true、
增益與編輯模式一律 false。增益圖示／長條模板沒有這個子框。跟 Cooldown 自己的 bling（`SetDrawBling`，圓環／自訂框早就關了）是兩回事。

- **資料**：主題 `icon.hideReadyFlash = false`（圖示節，走 `follow.icon` 繼承到條）。沒有逐法術欄位。舊存檔沒有 ＝ 合併預設補成關、
  行為不變、`DB_VERSION` 不動。進 `Decorate.Resolve` 的條層簽章（`r.hideReadyFlash`）。
- **做法**（`Decorate.DimReadyFlash`，跟 `DimDebuffBorder` 同一招、EllesmereUI 與 Yui 也都這樣做）：`item.CooldownFlash:SetAlpha(0)`。
  暴雪只對它 Show／Hide、`FlashAnim` 只動子貼圖 `Flipbook` 的 alpha ⇒ 框的 alpha 0 一直有效，不必擋動畫、不 Hide、不寫欄位。
  `D.Apply` 每次整套重套時照設定寫 0／1；停放（`Bars` 收格）寫回 1 還給暴雪。
- **設定頁**：主題頁與條頁「圖示」節，「隱藏 GCD 轉圈」下面一列「隱藏就緒閃光」勾選＋灰字。增益兩條的條頁不出現（`CD`）。

### 增益持續時間的倒數換色（`Core/Decorate.lua`、`Core/Text.lua`、`Options/SpellPopover.lua`）

核心／輔助技能用掉之後，暴雪的格子**先倒增益的持續時間、增益掉了才改倒冷卻**（例：20 秒增益、2 分鐘冷卻的招，前 20 秒倒的是增益）。
兩段的數字原本一模一樣；現在前半段換一個顏色，主題預設黃色，逐法術可以改色或關掉。

- **訊號**：暴雪 `RefreshSpellCooldownInfo` 每次刷新都是先 `cooldownFrame:SetUseAuraDisplayTime(item.cooldownUseAuraDisplayTime)`
  再 `CooldownFrame_Set`（→ `SetCooldown`）。旗標是暴雪 Lua 的字面布林（`CacheCooldownValues` 那幾支寫：圖騰或自身增益還在 ＝ true，
  充能／法術冷卻／裝備欄／編輯模式／沒有來源 ＝ false）。我們在 Cooldown 的 `SetUseAuraDisplayTime` 後掛勾裡**只記** `rec.auraTime`
  （`Plain` 讀不到／秘密值 ＝ false ＝ 不換色），換色交給緊接著的 `SetCooldown` 後掛勾（`ns.Text.ApplyPhaseColor`）與重新裝飾
  （`Text.ApplyIcon` 末尾）。掛上的當下先問一次 C 端 getter `GetUseAuraDisplayTime()`（pcall、過 `Plain`），`/reload` 時增益還在也不用等下一次刷新。
  `CooldownFrame_Clear` 不會再設旗標，但 Clear 之後數字本來就不顯示，下一次 `SetCooldown` 之前一定會再設一次。
- **換色**：倒數數字是暴雪 Cooldown 內建的那顆（`GetCountdownFontString()`），本來就只改它的樣式；換色＝多叫一次 `SetTextColor`，零讀取。
  兩個顏色由 `Decorate.Apply` 算好放在 `rec.style.cdColor`（倒數原色）／`rec.style.durColor`（nil ＝ 這格不換色），純函式
  `Decorate.PhaseColors`／`Decorate.DurationColorOf`。
- **設定**：主題 → 條的 `icon.colorDuration`（預設開）＋ `icon.durationColor`（預設黃 1, 0.85, 0.1）——放在「圖示」節，
  跟「顯示增益持續時間」開關同一組（2026-10-03 從 `cooldownText` 搬過來，釋出前搬的、沒有遷移）。
  **舊存檔沒有這兩欄 ＝ 合併預設值補成開**（使用者拍板：要的就是主題黃色，不套「舊存檔行為不變」）。
  **逐法術五個欄位跟條層同一套、同一套連動**（2026-10-03，DB v4）：`overrides[id].colorDuration` 三態（nil 跟隨條／true 換色／false 不換色）、
  `durationColor`／`durationLowColor`／`durationSwipeColor` 各自 nil 跟隨條或色表。全部登記在 `SPELL_FALLBACK`（指到條的同名欄位）、
  `OVERRIDE_GROUP` 歸 `"icon"`。引擎只讀 `SpellSetting`（沒覆寫自然退回條層），`Decorate.SpellStyle` 解成生效值交給
  `PhaseColors(style, spell)`／`DurationColorOf(on, color)`。**v4 遷移**（`MIGRATIONS[4]`）把舊的三態 `durationColor`
  （`false` 不換色／色表 條層關著也換）拆開：`false` → `colorDuration=false`、顏色清掉；色表 → `colorDuration=true`、顏色留著。
- **設定頁**：「圖示」節「顯示增益持續時間」開關正下方：勾選框「持續時間換色」＋三顆色票「持續時間顏色／低秒顏色／背景色」
  （勾選框關著時停用）＋一列灰字。增益兩條（內建）與長條類的條不顯示這幾列（沒有那一段）。**逐法術面板**（暴雪的冷卻類才有；
  自訂項目與增益類沒有）同樣五列：「持續時間換色」下拉「跟隨這一條／換色／不換色」（「顯示增益持續時間」生效是不顯示時停用）；
  三個顏色各一列勾選框「自訂」＋色票（跟邊框顏色同一套：勾了才寫覆寫、初值＝目前生效的顏色；換色生效是關時停用）。每列右鍵清掉那一格。
- **預覽**：假冷卻的格每隔一格（`i % 4 == 1`，自訂項目除外）標 `cell.auraPhase`，倒數用生效的持續時間顏色（條層開關＋逐法術覆寫都照套）。
- **範圍**：暴雪核心／輔助兩條的 item（含被搬進自訂圖示群組的）。增益圖示整條都是增益持續時間（暴雪只在 OnLoad 設一次 true）、
  自訂法術（`Modules/Custom.lua`）只餵 `GetSpellCooldownDuration` 沒有增益階段、長條只收增益長條 ⇒ 都不適用（`rec.style.cdColor` 是 nil，換色那支直接走）。
  Masque 模式不影響（文字一直是我們管）。編輯模式暴雪寫 false ⇒ 原色。
- **低秒變色兩段各自一色、背景色也分開**（2026-10-03 使用者要的）：`icon.durationLowColor`（預設粉 0.95/0.45/0.70，比聖騎粉重一點）
  是增益持續時間「低於 lowBelow 秒」的字色；`icon.durationSwipeColor`（預設淡黃 1/0.9/0.5，a 0.5）是增益那一段的轉圈背景色。
  **2026-10-05（I）起增益持續時間的小數與低秒變色獨立（小數預設 0、低秒變色 2026-10-06 起預設開）**（見下一節），增益持續時間低秒顏色只在「增益持續時間低秒變色」開著時才看得到。
  做法：暴雪冷卻格的 `rec.style` 一律存兩顆 formatter（`cdFmt`＝冷卻倒數那一組、`durFmt`＝增益持續時間那一組，同一個快取）＋
  換色開著時的 `durSwipe`，`ApplyPhaseColor` 換字色時順便 `SetCountdownFormatter`，`AfterCooldown` 的 `SetSwipeColor` 照段挑。

### 增益持續時間的小數門檻與低秒變色（`Core/Text.lua`、`Core/Decorate.lua`、`Modules/Custom.lua`、`Options/Specs.lua`、`Options/SpellPopover.lua`，2026-10-05，I）

- **設定**：`cooldownText.buffDecimalsBelow`（拉桿 0～10，預設 0 ＝ 不顯示小數）、`cooldownText.buffLowColor`（勾選，預設開——2026-10-06 改，還沒發佈過所以不遷移）、
  `cooldownText.buffLowBelow`（J，拉桿 1～30，預設 5）。THEMED（跟「文字」節）；舊存檔沒有這幾欄 ＝ 合併預設值補成 0／開／5
  （使用者拍板，不套「舊存檔行為不變」）。冷卻倒數的 `decimalsBelow`／`lowBelow`（預設 3／5）不變、也不受這幾欄影響。
  **J 起增益持續時間不借冷卻的 lowBelow**：門檻只讀 `buffLowBelow`、顏色用 `icon.durationLowColor`（沒有退倒數的低秒色）。
  `icon.durationLowColor` 的資料路徑不變（跟圖示節的跟隨、`OVERRIDE_GROUP` 仍是 `"icon"`），只有控件搬到文字節。
- **逐法術**：覆寫 key 跟條層同名（`buffDecimalsBelow`／`buffLowColor`／`buffLowBelow`），`SPELL_FALLBACK` 指回條層、`OVERRIDE_GROUP` 歸 `"text"`；
  合併照 `Text.SpellText` 的 `cooldownText` 段（`OverrideSig` 自動帶上）。
- **三種格的接法**（解法只在 `Text.BuffTiming(c, lowColor)` 一處 → 小數門檻, 低秒門檻（關 ＝ 0）, 低秒顏色）：
  - 暴雪增益圖示（增益圖示列／自訂群組裡的增益格）：`Text.ApplyIcon` 看 `rec.barKey` 是 `Viewers.AURA_KIND`（自訂框、預覽格不算）
    就用 `Text.BuffFormatter`，否則 `CountdownFormatter`。不讀暴雪欄位。
  - 技能格倒增益那一段：`Decorate.Apply` 的 `durFmt` 改成 `BuffFormatter`（跟換色開關無關）；以增益取代頂著 A 的增益格同樣
    （低秒色用 A 的）。
  - 光環格家族（手動光環格、飾品欄增益、飾品疊層）：`Custom.AuraStyle` 的 `decimals`／`lowBelow`／`lowColor` 改照
    `BuffTiming`，formatter（`PlainFormatter`）與色彩曲線照舊依值快取；值進簽章 ⇒ 改了換容器（戰鬥中等脫戰）。
  - 長條（暴雪增益長條、光環長條）的秒數不受影響（暴雪寫的字串／整數 formatter）。
- **formatter 快取**：`Text` 裡一張表，key ＝（小數門檻, 低秒門檻, 色碼）；不變色時門檻記成 0。增益與冷卻同值時拿同一顆。
- **設定頁**（J 改版）：條頁「文字」節倒數那段：冷卻三列標「技能冷卻低秒變色／變色顏色／變色秒數」，接著增益持續時間四列排在一起
  「增益持續時間小數門檻／低秒變色／變色顏色／變色秒數」＋一列灰字；變色顏色與秒數只在增益持續時間低秒變色開著時可改。
  變色顏色那一列的 section 是 `icon`（條頁勾著圖示跟隨時蓋圖示的遮罩）。逐法術小窗「文字」分頁同樣的標籤與四列，
  只在有增益持續時間的格（增益類、暴雪冷卻格、飾品欄；長條除外）出現。預覽的「增益持續時間」演示照這幾個值畫。
  **K 改版**：「增益時間」一律改叫「增益持續時間」（跟「增益期間發光」分開）；冷卻／增益持續時間兩組改成子分頁（見「表單」的子分頁），
  標籤拿掉「技能冷卻」「增益持續時間」前綴，那段灰字說明拿掉。逐法術小窗同樣做子分頁（`buildSub`／`curSub`，Layout 照子分頁鈕那一列
  有沒有出現決定挑哪組）：那一格沒有增益持續時間（`BuffTimeRows` 不成立：自訂法術／物品）不出子分頁鈕、只有冷卻那組；長條兩組都沒有。

### 倒數的時間格式（`Core/Text.lua`、`Core/Decorate.lua`、`Modules/Custom_Aura.lua`、`Options/Specs.lua`，2026-10-21，DB v13）

玩家回報「1:59 也顯示 1m，到 1:30 直接跳 90」，想要 1:59 那種寫法。

- **原本那條是 bug**：分／時兩段把無條件進位寫在 components 上（`{ div = 60, rounding = up }`、沒給 step）。暴雪 API 文件
  （`NumericRuleFormatterSharedDocumentation`）的 rounding 是「step 的取法」，沒有 step 就不取 ⇒ 商數交給 `%d` 截掉：91～119 秒印 1m。
  改成**在規則層進位**（`step = 60, rounding = Up`）再 `div = 60`：文件沒講 div 的商是整數還是帶小數，先進位成 60 的倍數，兩種解讀除出來一樣。
  同一個寫法也在 `MiliUI_UnitFrames/Elements/Auras.lua` 與 Cell 的 `AuraContainerCore.lua`（光環倒數），同一天一起改了。
- **設定** `cooldownText.timeFormat`：`"mmss"`（**預設**，DB v13 起：2:00 以內印分:秒 1:59、59 秒以下印秒數；超過 2:00 照 `"minutes"` 那一套：3m、5401 秒起印時）｜
  `"minutes"`（原本的寫法：91 秒起 2m、5401 秒起印時、都無條件進位；90 秒以下印秒數）。
  THEMED（跟「文字」節），冷卻倒數與增益持續時間共用一個，**沒有逐法術覆寫**。
  （當天第一版的 `"mmss"` 是 60 秒起一路印分:秒到 59:59、3600 秒起印時；玩家回報想要「兩分鐘以內才分:秒、以上照分鐘」，
  說這樣才跟暴雪自己的倒數一樣 ⇒ 同一個值改行為，沒有另開選項。）
  **預設改成分:秒（使用者指定，同一天）**：第一版預設 minutes、合併預設已經寫進每個人的存檔 ⇒ `MIGRATIONS[13]` 值閘把主題與條自己倒數表裡的
  `"minutes"` 翻成 `"mmss"`（選項只活了不到一天，刻意選分鐘的人重選一次）。不認得的值一律當預設 mmss（`Text.TimeFormatOf`）；
  但 `PlainFormatter(d)` 沒給格式 ＝ 分鐘（長條、層數列不看時間格式），自訂列的冷卻類也明給 `"minutes"`（`Modules/CustomBars.lua`），
  不吃預設。套組的頭像（MiliUI_UnitFrames）、Cell、爆發水（MiliUI_BurstPotionHelper）同一天各自加了同一套規則與選項，預設也是分:秒。
- **讀法**：`Text.TimeFormat(barKey)` 逐格問 `ns.Setting(barKey, "cooldownText.timeFormat")`——條沒跟隨文字時 `ns.Setting(barKey, "cooldownText")`
  回的是條自己那張表、可能只存了字級幾格，表上讀不到的不會退主題。`Decorate.Resolve` 解成 `style.timeFormat`（進簽章），
  `CountdownFormatter(c, timeFormat)`／`BuffFormatter(c, lowColor, timeFormat)`／`PlainFormatter(d, timeFormat)` 第二（三）個參數帶進去，沒給才讀表上的。
  formatter 快取 key 多一段時間格式。
- **升位點**：照「顯示出來的整數秒」到 n 就換寫法，門檻比的卻是原始秒數 x ⇒ 整數段往上取（沒有小數段）時門檻放 n − 1 + ε、往下取時放 n
  （`Edge`）。照字面放 91 的話往上取時 (90, 91) 那一秒先印 91。分:秒改回整分鐘的點同理放 `Edge(121)`（`wholeAt`）：顯示到 2:01 就改印 3m，
  不會閃一下 2:01。改印時的點兩種格式都看「分鐘數（原始秒數進位）會不會超過 90」＝ x > 5400，跟有沒有小數段無關。
- **套到哪**：圖示類的冷卻倒數與增益持續時間（暴雪的冷卻格／增益圖示、技能格倒增益那一段、自訂格子、光環格家族的圖示形）。
  長條的秒數（暴雪寫的字串、光環長條、自訂列、層數列）照舊分鐘格式——只修了 bug。設定頁預覽的假倒數最長三十幾秒，兩種格式看起來一樣。
- **離線測試** `Tests/TimeFormat_test.lua`：照 API 文件寫一顆假的規則格式器「印」出字（div 的商兩種解讀各跑一次），逐秒對邊界。

### 冷卻倒數的低秒變色：開關與秒數分兩欄（`Core/Text.lua`、`Core/DB.lua`、`Options/Specs.lua`、`Options/SpellPopover.lua`，2026-10-06，DB v5）

- **為什麼拆**：以前 `cooldownText.lowBelow` 兼作開關（0 ＝ 關），取消勾選「低秒變色」就寫 0，玩家調好的變色秒數被洗掉、
  勾回來只剩預設 5（拉桿從 1 起之後甚至顯示 1）。改成跟增益持續時間那組（`buffLowColor`＋`buffLowBelow`）同一個形狀：
  `cooldownText.lowColorOn`（勾選，預設開）＋ `cooldownText.lowBelow`（拉桿 1～30，預設 5）。取消勾選只寫開關，秒數不動。
- **生效門檻**只在 `Text.CdLowBelow(c)` 一處算：`lowColorOn == false` ⇒ 0，否則 `lowBelow`。**開關只認 false 是關**，
  沒存（nil）＝ 開——跟預設一致，也讓只帶幾格的倒數表（條自己的子表、測試的假表）照舊。讀的人：`CountdownFormatter`
  （formatter 快取鍵用生效門檻 ⇒ 關著跟「不變色」同一顆）、設定頁預覽（演示秒數、假倒數變色）。條頁的停用遮罩 `CdLowOff` 同一個判準。
- **逐法術**：`overrides[id].cooldownTextLowColorOn`，`SPELL_FALLBACK` 指回 `cooldownText.lowColorOn`、`OVERRIDE_GROUP` 歸 `"text"`；
  `Text.SpellText` 的 `CD_KEYS` 多一對（`OverrideSig` 自動帶上）。小窗「冷卻」子分頁的勾選改走通用的 `ToggleRow`
  （以前是自己一列、寫 `cooldownTextLowBelow` 0／5），變色秒數拉桿從 1 起。
- **DB v5 遷移**（`MIGRATIONS[5]`，1.2.7 已發佈，舊存檔真的有 `lowBelow = 0`）：每份設定檔走
  主題 `theme.cooldownText`、每條自己的 `bars[k].text.cooldownText`：存著 `lowBelow ≤ 0` ⇒ `lowColorOn = false`、`lowBelow = 5`；
  存著 ＞ 0 ⇒ `lowColorOn = true`（成對明寫：條自己的子表沒寫開關的話，設定頁讀單格會退到主題的開關、跟引擎讀整張表對不上）；
  沒存 `lowBelow` 的表不寫。逐法術覆寫（`spells[spec].overrides` 與寬層自訂項目身上的 `entry.overrides`）：
  `cooldownTextLowBelow ≤ 0` ⇒ `cooldownTextLowColorOn = false`、秒數覆寫拿掉；＞ 0 ⇒ 補 `cooldownTextLowColorOn = true`
  （以前逐法術有秒數＝這一招開，條層關著也變色；拆開後不明寫就會跟著條層變成關）。已經有開關的表不碰 ⇒ 重跑不變。
  匯入設定字串照字串帶的版本號走同一步。
- **匯入 Ayije**：對方的 `cooldownColorThresholdEnabled` 寫進 `lowColorOn`，秒數兩種情況都寫（對方沒給 ＝ 5），不再寫 `lowBelow = 0`。

### 增益持續中不顯示持續時間（開關）（`Core/Decorate.lua`、`Options/Specs.lua`、`Options/SpellPopover.lua`）

上一節那種「先倒增益、增益掉了才倒冷卻」的格，有的玩家只想看冷卻（用掉那一刻就直接倒冷卻）。主題 → 條的 `icon.showAuraTime`
（預設 true ＝ 顯示，暴雪原本的行為；舊存檔沒有這欄 ＝ 合併預設值補成 true，行為不變、不遷移）＋逐法術 `overrides[id].showAuraTime`
三態（nil 跟隨條／true 顯示／false 不顯示；`SPELL_FALLBACK` 指到 `icon.showAuraTime`、`OVERRIDE_GROUP` 歸 `"icon"`）。
引擎讀 `SpellSetting` 的布林（跟隨自然退回條層），面板的三態讀 `ns.SpellOverride`。關掉時增益期間那一格照「冷卻中」畫：
轉圈、倒數數字、去飽和都是技能真正的冷卻；技能沒在冷卻就什麼都不轉。

- **做法：蓋掉顯示**。讓暴雪不用增益做不到（`CanUseAuraForDisplay` 讀的是暴雪資料表的旗標），所以在 `SetCooldown` 後掛勾裡把那顆
  Cooldown 改餵技能自己的冷卻。暴雪下一次刷新（`UNIT_AURA`、`SPELL_UPDATE_COOLDOWN`…）又餵增益、我們又蓋一次——每次幾個 C 呼叫；
  增益結束暴雪旗標變 false，正常路徑接手。
  1. `SetUseAuraDisplayTime` 後掛勾：記暴雪的明文旗標 `rec.auraFlag`（秘密值／讀不到 ＝ false），旗標 true＋這格設成不顯示＋法術類
     ⇒ `rec.auraHidden`，倒數換色當冷卻那段（`rec.auraTime` ＝ false）。
  2. `SetCooldown` 後掛勾看到 `rec.auraHidden` ⇒ `FeedRealCooldown`，**順序**：
     先 `SetUseAuraDisplayTime(false)` → 引擎給的 duration 物件原封轉交 `SetCooldownFromDurationObject(dur, true)`
     （充能法術而且還有充能 ⇒ `GetSpellChargeDuration`＋`SetDrawSwipe(false)`＋`SetDrawEdge(true)`；其餘 ⇒ 畫含 GCD 的 `GetSpellCooldownDuration(id)`（暴雪正常路徑也畫 GCD；
     隱藏 GCD 由 `ApplyGCDAlpha` 管；去飽和／探針用 `GetSpellCooldownDuration(id, true)`）＋`SetDrawSwipe(true)`；拿不到物件 ⇒ `Clear`）→ 去飽和 → 就緒探針走 `Glow.ArmProbe(rec, dur)`（同一個物件；**不叫**
     `Glow.OnItemSetCooldown`——它看到增益旗標就直接走，探針永遠不會武裝、就緒發光就不會在真正的冷卻結束亮）→
     原本的尾巴（轉圈色、邊緣、倒數換色、GCD 轉圈、冷卻狀態，`AfterCooldown`，正常路徑共用）。
  3. 沒有遞迴：`SetCooldownFromDurationObject` 不是 `SetCooldown`；我們自己叫的 `SetUseAuraDisplayTime(false)`／`Clear` 會進後掛勾，
     `overriding` 守衛讓那兩支直接走（不清掉記號、不把自己的 Clear 當成「轉好了」）。
- **探針**：明文確認「沒在冷卻／只是 GCD」（`GetSpellCooldown` 的 `isActive`／`isOnGCD`）或充能已滿就不武裝——零長度的物件會被
  clearIfZero 清掉、卻留著「武裝中」的記號，下一次暴雪 Clear 就會被當成轉好（2026-10-01「幾乎全部發光」同一個坑）。讀不到 ⇒ 武裝。
  明文確認進了冷卻 ⇒ `Glow.CooldownStarted`（正常路徑在 `OnItemSetCooldown` 做，這條路不經過它）。
- **去飽和**（冷卻中去飽和開著時，蓋掉的那一格也要灰）：暴雪增益期間寫 `SetDesaturated(false)`。蓋的時候、以及
  `SetDesaturated` 後掛勾看到 `rec.auraHidden` 時（傳進來的值不比較），`dur:EvaluateRemainingDuration(階梯曲線)` →
  `Icon:SetDesaturation(v)`（秘密值由引擎求值；pcall；包 `desatGuard`）。曲線是 `Decorate.DesatCurve()`（從 `Modules/Custom.lua` 搬來，
  兩邊共用一顆）。沒有冷卻物件、曲線建不出來、求值失敗 ⇒ 不動、不報錯。物件一律是「不含 GCD 的技能冷卻」
  （`GetSpellCooldownDuration(id, true)`），不跟著回充那條走：有充能時引擎給零（＝不去飽和，暴雪回充時也不去飽和）、0 充能才有長度
  （2026-10-12 以前回充那條把物件設成 nil，充能數戰鬥中是秘密值 ⇒ 0 充能也被當回充、永遠不去飽和）。「還有充能／0 充能」改看
  `GetSpellCooldown` 的明文旗標（`isActive` 且不是 `isOnGCD` ＝ 0 充能），不讀 `currentCharges`；滿不滿看 `GetSpellCharges.isActive`。
  ⚠ 這是全功能最可能實機翻車的一段（`EvaluateRemainingDuration` 是求值當下的值，冷卻轉好那一刻靠暴雪的刷新再算一次）。
- **充能技能的去飽和：一般的格照暴雪的（2026-12-13 改）**：2026-10-12 曾為了繞過暴雪的充能快取過期（當時檢視器不聽
  `SPELL_UPDATE_CHARGES`），在 `SetDesaturated` 後掛勾照引擎的「不含 GCD 的技能冷卻」重算充能技能的去飽和。**已拿掉**：
  (1) 12.1.7（live 71423 原始碼）暴雪自己聽 `SPELL_UPDATE_CHARGES`，每一格 `OnSpellUpdateChargesEvent` → 重讀充能資料、有變就
  `RefreshCooldownOnly`；(2) 那個重算不準——不佔 GCD 的充能技能兩次施放之間有自己的短冷卻（閃光術 0.5 秒，
  `SpellCooldowns.RecoveryTime`；`GetSpellBaseCooldown` 回這個毫秒數），還有充能時那顆物件不是零、`GetSpellCooldown` 也是
  `isActive` 且不是 `isOnGCD`，轉完又沒有事件 ⇒ 用掉一層就灰、放別的技能才回彩色（奧法回報）。
- **「還有充能在手」以暴雪那一格為準（`Decorate.ChargesInHand`）**：暴雪 item 的 `HasVisualDataSource_Charges()`／`wasSetFromCharges`
  是 secure 端算的「回充中而且 `currentCharges > 0`」（`CacheCooldownValues` 第一個判，倒光環時照算；明文布林），幾層上限、
  短冷卻那一小段都準（EUI 的去飽和同一招）。用它的地方：蓋掉增益那一段的格（`ChargeState` 畫轉圈還是邊緣；
  在手 ⇒ `rec.auraInHand` 一律不灰、不在手 ⇒ 照物件算準到零）、冷卻狀態（`D.CooldownState`）。判法 `RealCooldown(id, active, gcd, item)`：
  旗標成立時，暴雪說在手 ⇒ 不是真冷卻；說沒有 ⇒ 是；**讀不到**（不是暴雪 item、12.2 戰鬥中拒絕存取）才退回 `ns.ShortCD`。
  `SPELL_UPDATE_CHARGES` 延一幀把蓋掉增益的格重餵一次（`D.SyncAuraHide`）。
- **自訂法術沒有暴雪格 ⇒ `ns.ShortCD` 的推斷（Core/SpellIndex.lua）**：`ShortCD.Real(id, active, gcd)`——
  脫戰直接看明文充能數；戰鬥中看「施放前回充有沒有在跑」（`GetSpellCharges.isActive`，明文；每次判斷與 `SPELL_UPDATE_CHARGES` 取樣，
  只認上一幀以前記的）：滿的 ⇒ 還有剩 ⇒ 是間隔；在回充而且上限 2 層 ⇒ 0 充能；上限 3 層以上判不出來（nil）。旗標成立超過
  「短冷卻＋0.1 秒」一律是 0 充能；到期有計時器再判一次並通知（`OnSettle`），`UNIT_SPELLCAST_SUCCEEDED` 把這一小段重新起算。
  消費者：自訂法術的去飽和（`Decorate.DesatCurveFor`：確認 0 充能用原本的階梯、其餘用挪到「短冷卻＋0.1 秒」的階梯）、
  `CU.CooldownState`、「用掉了收就緒發光」；到期通知 Custom 全標。> 3 秒的不當間隔（天賦才給充能的技能底下記的是沒充能時的冷卻）。
  **實機 2026-12-13（`/mcdm shortcd`：奧法閃光術脫戰、武僧翻滾 3 層戰鬥中）**：同一幀內依序 `UNIT_SPELLCAST_SUCCEEDED`
  （冷卻旗標與充能資料都還是施放前的）→ `SPELL_UPDATE_CHARGES`（兩者一起換新，暴雪格的旗標也是新的）→ `SPELL_UPDATE_COOLDOWN`；
  沒有跨幀。暴雪格的旗標戰鬥中讀得到、3 層也準（前兩次「在手」、第三次「沒有」）。另外量到：間隔裡 `isOnGCD` **欄位不在**（nil）、
  0 充能是明文 false（兩招都是）⇒ 上限 3 層以上、施放前在回充而其他判法答不出來時，用它分（`SCFieldGuess`；只看過兩招、文件沒寫，
  所以只當最後一招，到期的計時器照樣重判）。**第三份（自訂的翻滾、3 層、戰鬥中）驗了自訂法術的推斷路徑**：
  滿的施放 ⇒ 間隔（施放前回充沒在跑）；回充中再施放 ⇒ 間隔（欄位不在）；用完那次 ⇒ 0 充能（欄位 false）；每一筆都跟暴雪格的旗標一致，
  間隔過完計時器也有把狀態清掉。**還沒驗的**：畫面本身（記錄只有判斷結果）、兩層的自訂法術在戰鬥中（走「施放前在回充＋上限 2」那條）。
  量法：`/mcdm shortcd` 開始錄 → 放幾次 → 再打一次（事件當下＋之後三幀，每招一行：冷卻旗標、回充旗標、層數讀不讀得到、
  暴雪那一格說的、ShortCD 自己記的；只讀不寫）。沒接的：Core/Glow.lua 暴雪格的「用掉了」判斷（只走非充能路徑）、CustomBars 的冷卻列。
- **設定切換**：簽章多了 `showAuraTime`，改了就重新裝飾；`Decorate.Apply` 末尾 `SyncAuraHide` 照暴雪最後一次的旗標重判：
  增益中改成不顯示 ⇒ 當場蓋（`/reload` 時增益還在也一樣：掛上時先問 getter）；改回顯示 ⇒ 不做事，等暴雪下一次刷新餵回增益
  （不另加計時器；這之前數字照原色，不會黃字倒冷卻）。
- **圖示也不跟增益**（2026-10-05）：暴雪 `GetSpellTexture` 在 `PreferAuraDataOverSpellData` 成立時直接回光環的圖；主動施放的冷卻格
  只要目標身上有它追蹤的減益就成立 ⇒ 減益期間圖示鎖成減益圖、覆蓋法術完全不看（血魄心臟打擊的緩速掛著時，薩萊因觸發的吸血鬼打擊
  不換圖；暴雪內建一樣）。`rec.auraHidden` 的格改走暴雪「沒有光環」那條：`overrideTooltipSpellID` 或基本法術交給
  `C_Spell.GetSpellTexture`（它自己套覆蓋，有動態圖示用第三個回傳），`D.ApplyHiddenIcon`。掛點跟自訂圖示共用 Icon 貼圖的
  `SetTexture` 後掛勾（暴雪 `RefreshData` 先冷卻後貼圖 ⇒ 同一次刷新讀得到新的 `auraHidden`；觸發換招走 `SPELL_UPDATE_ICON`
  也只叫 `RefreshSpellTexture`），`FeedRealCooldown` 每次再補一次。自訂圖示優先；身分對不上不動；回傳值不比對、原樣交給 SetTexture。
  冷卻那邊 `HideTarget` 也改成當下問 `C_SpellBook.FindSpellOverrideByID`（EUI 同招），不等目錄被覆蓋事件延後重建。
  ⚠ 待實機驗證：戰鬥中 `GetSpellTexture` 交給 SetTexture 不報錯；血魄＋薩萊因對假人打心臟打擊、等吸血鬼打擊觸發，圖示要跟著換。
- **範圍**：跟上一節同一個條件（核心／輔助的 item，含被搬進自訂群組的；增益兩條、長條、自訂法術沒有那一段）。
  **只做法術類**（明文 spellID）；**裝備欄項目（飾品）不做**，照暴雪顯示增益——要做得走 `GetInventoryItemCooldown` 明文＋
  `C_DurationUtil.CreateDuration` 自己建物件，秘密值時沒輒，留到有人要再說。
- **設定頁**：「圖示」節「冷卻狀態」那三列之後一個勾選框「顯示增益持續時間」＋一列灰字（增益兩條與長條類的條不顯示）；
  緊接在下面的「持續時間換色」那幾列在它關著時停用（沒有那一段可換色）。**逐法術面板**（暴雪的冷卻類才有）在「冷卻狀態」與
  「持續時間換色」之間一列下拉「跟隨這一條／顯示／不顯示」，右鍵整列清；生效的值是不顯示時「持續時間換色」那列變暗停用
  （連帶三個顏色列）。
- **預覽**：`cell.auraPhase` 的格，條層或逐法術說不顯示 ⇒ 當普通冷卻格畫（倒數原色，不黃）。

### 戰鬥輔助：下一招醒目標示＋下一招圖示（`Core/Assist.lua`、`Modules/AssistIcon.lua`、`Options/Tab_Assist.lua`）

暴雪的戰鬥助手會算出「下一招建議」（`C_AssistedCombat.GetNextCastSpell`）。兩個功能，**都預設關**，左欄「戰鬥助手」一頁設定。
用語照暴雪 GlobalStrings：頁名＝`ASSISTED_COMBAT_LABEL`（zhTW「戰鬥助手」、zhCN「战斗辅助」），醒目標示＝`ASSISTED_COMBAT_HIGHLIGHT_LABEL`
（zhTW「輔助醒目標示」、zhCN「辅助标亮」）；九個語系的這兩個字都照暴雪的值。舊存檔沒有 `theme.assist`／`profile.assistIcon` ＝ 合併預設值補成關著，
不遷移、`DB_VERSION` 不動。

- **訊號來源**（`Core/Assist.lua`）：暴雪自己的管理器（`AssistedCombatManager`）只在玩家開了「輔助醒目標示」CVar 時才用 OnUpdate 輪詢並廣播。
  我們**不掛它、不改 CVar，自己輪詢**：0.1 秒的 `C_Timer.NewTicker`，`GetNextCastSpell(false)`（pcall；秘密值／不是正數當沒有）。
  - ticker 只在「功能有開（醒目標示，或下一招圖示而且不受『只在戰鬥中』限制）**而且**（戰鬥中或目標可攻擊）」時存在（純函式 `ShouldPoll`），
    其餘時間取消、建議清成 nil。每一拍也重判（目標死了、脫戰那一拍自己停）。進出戰鬥、換目標（`PLAYER_TARGET_CHANGED`，一律 `ns.Defer`）、
    設定變了 ⇒ `Assist.Refresh`。拍子裡拋錯 ⇒ 停掉、記下來（不每 0.1 秒刷錯誤），下次 Refresh 再試。
  - 建議變了才通知：`Assist.Reapply`（醒目標示）＋廣播 `AssistSpellChanged`（下一招圖示）。
  - API 不存在（`C_AssistedCombat` 是 nil）⇒ 整個功能停用，設定頁最上面一行灰字說明。
- **醒目標示**：建議的那一招在任何一條上（暴雪技能或自訂法術）那一格亮一圈。設定在主題層（不逐條、不進 `THEMED`）：
  `theme.assist = { highlight, type, color, lines, thickness, frequency }`，一律 `ns.Setting("theme", "assist.…")`。
  - 找格子：`SpellIndex.Lookup(spellID)`（索引收了 spellID 與 overrideSpellID）→ `Assist.Targets` 濾掉增益類（暴雪增益兩條的 item、
    自訂光環格／物品）、停放中、收起來的。換建議時舊的熄、新的亮。
  - 畫法：`Core/Glow.lua` 的第四種發光 `"assist"`（宿主在 overlay 底下、層級在觸發發光之上；預設色 (0.25, 0.75, 1)）。
    `G.Sync` **不碰它**（不屬於觸發／就緒／生效的對帳）；`Bars` 每輪排版結尾（法術索引該重建時已重建）與目錄變了之後叫 `Assist.Reapply` 重接；
    停放（`OnParked`）一律熄。設定頁有一顆常亮的樣本（`Specs.GlowSampleRow("assist", "assist")`）。
- **下一招圖示**（`Modules/AssistIcon.lua`，面板 `assistIcon`）：獨立的一顆圖示＋按鍵文字＋公共冷卻轉圈，純顯示、不收滑鼠。
  `profile.assistIcon = { enabled = false, pos = { CENTER, 0, -120 }, anchor = false, size = 44, onlyCombat = true, showKeybind = true, showGCD = true, strata = "MEDIUM" }`。
  - 走既有的面板機制（`Bars.RegisterPanel("assistIcon", { anchorPoint = "CENTER", … })`）⇒ 編輯模式覆蓋層、拖曳、磁吸、方向鍵微調、
    錨定候選、設定視窗的點擊層都自動有。`PANEL_ORDER` 排最後；排開順序也排最後（`STACK_RANK` 900，在自訂群組之後）。
  - 圖示：`C_Spell.GetSpellTexture`（明文才用，讀不到畫問號）；縮放、邊框、轉圈色照主題（`icon.zoom`、`border`、`icon.swipeColor`；
    邊框跟格子同一支 `Decorate.LayoutBorder`）。**不交給 Masque**。
  - 按鍵：`Keybinds.TextForSpell`（`C_Spell.GetBaseSpell` 拿基礎法術，覆寫法術優先），樣式照主題的 `keybind`；`Keybinds.RefreshAll` 會叫它重畫。
  - 公共冷卻：`C_Spell.GetSpellCooldownDuration(61304)` → `SetCooldownFromDurationObject`。只在圖示看得到時才聽 `SPELL_UPDATE_COOLDOWN`（延一幀合併）。
  - 顯示（`Vis.EvaluatePanel` 的 `assistIcon` 分支，多一個參數 `suggestion`）：關著 → 0；只在戰鬥中且不在戰鬥 → 0；沒有建議 → 0；
    編輯模式中全亮，沒有建議時畫問號。
- **設定頁**（`Options/Tab_Assist.lua`）：一張表單讀寫兩處——ctx 用 `mode = "theme"`＋`key = "assistIcon"`：root `"theme"` 直接讀寫主題
  （右鍵重設回主題預設），root `"bar"` 走 `DB.ConfigTable("assistIcon")`（右鍵重設回面板預設）。最上面一行「沒有反應的話到遊戲設定開啟『輔助醒目標示』」
  （選項名執行時讀暴雪的 `ASSISTED_COMBAT_HIGHLIGHT_LABEL`）；「下一招醒目標示」節：開關、樣式、顏色、說明、樣本；「下一招圖示」節：開關、尺寸、
  只在戰鬥中、顯示按鍵、顯示公共冷卻、說明、錨定（`Specs.Anchor("assistIcon")`）；最後「恢復預設」（兩邊一起）。
- **`/mcdm debug`** 多兩行：
  `戰鬥輔助：API 有／沒有  醒目標示 開／關  下一招圖示 開／關  輪詢 進行中／停（開過 N 次、輪詢 N 次）  目前建議 <spellID（名字）>／無  亮著 N 格  換建議 N 次`
  （ticker 有沒有在跑、目前建議、亮了幾格；拍子裡拋錯停掉時尾巴多「最近錯誤（已停）」），以及
  `下一招圖示：開／關  尺寸  只在戰鬥中  公共冷卻訂閱 是／否  alpha`。
- ⚠ 已知限制：
  - 「沒開暴雪的輔助醒目標示 CVar 時自己呼叫 `GetNextCastSpell` 有沒有值」沒有實機驗過（見待實機驗證）；沒有的話要玩家自己去開那個選項。
  - 圖示的按鍵文字只認動作條上的法術（跟格子同一套查法）；建議的招放在巨集裡查不到。
  - 下一招圖示不套 Masque 皮。

### 常用預設＋複製到其他專精（`Core/Presets.lua`、`Options/Picker.lua`、`Options/SpellPopover.lua`）

挑選器（預覽最右邊的「＋」）在「自訂 ID」上面多一區**常用預設**（只有圖示類的條），六顆鈕各開一個清單彈窗；
逐法術面板對專精層的自訂項目多一顆**「複製到其他專精」**。加進去的都是普通的自訂項目（照彈窗底部的「適用範圍」加到
戰隊／職業／角色／專精那一層，見「四層範圍」），之後的設定、移除、搬條跟手動加的一樣。

| 鈕 | 清單 | 加成什麼 | 預設範圍 |
|---|---|---|---|
| 種族技能 | **一列**：這個角色的種族解析出來的那一個（圖示與名字用它） | 動態的種族技能 `kind = "racial"`（每個角色照自己的種族解析，見「四層範圍」） | 戰隊 |
| 防禦技能 | 這個職業（整個職業一張表）、目前學了的；後面接天賦有點的內建冷卻（自然守護者，見「內建冷卻」） | 自訂法術／內建冷卻 | 職業 |
| 斷法與控場 | 同上（`Presets.CONTROLS`） | 自訂法術 | 職業 |
| 藥水與治療石 | `Presets.ITEMS` 每一組一列（治療、治療石、法力、四種爆發藥水＋狂熱、誘人靈藥、隱形），圖示與名字用包包裡有的那件 | 自訂物品，帶 `alts` | 戰隊 |
| 團隊增益 | 嗜血類（含戰鼓）、時間螺旋（13 個逐職業的增益）、灌注、激活、藥水增益 | 光環格（增益），帶 `spellIDs` | 戰隊 |
| 個人增益 | `Presets.SelfAuras(專精)`：黎明之光（懲戒）、賽季效果、這個專精的套裝效果。**賽季與套裝的 ID 照 YUI_Halo 的候選表、待實機驗證掛在身上的增益是不是同一個 ID** | 光環格（增益） | 專精 |

- **彈窗**（`Picker.AskPreset`）：一列一項（`W.CreateRowList`，超過 8 列捲動），圖示＋名字（執行時問 `C_Spell`／`C_Item`，
  物品名字沒快取時 `GET_ITEM_INFO_RECEIVED` 到了重畫）、滑過是法術／物品提示；點一下就加、彈窗不關，那一列當場灰掉寫「已加入」
  （判重照主 ID：這個專精已經看得到同一個（任何一層，`DB.FindEffective`）或選的那一層已經有（`DB.FindInScope`）；團隊增益那一組任何一個 ID
  已經是光環格的主 ID 就算；種族技能：已經有種族技能那一筆，或這個專精已經有解析出來的那個法術）。最下面一列「適用範圍」下拉＋下一列灰字
  （取代以前的「同時加到這個職業的其他專精」勾選），每次開回到那一種的預設範圍；換了範圍「已加入」當場重判。沒有東西可列時一行灰字。
- **嗜血的主 ID 照陣營**：聯盟 32182、其餘 2825（`Presets.AuraEntry` 的 `lead`），名字與占位圖示用主的；其他 ID 照樣進 `spellIDs`。
- **物品的替代品**（`{ kind = "item", itemID = 主, alts = { … } }`）：`Custom.UpdateItem` 每次從「主＋alts」照順序挑第一個
  `GetItemCount > 0` 的當 `rec.itemID`（都沒有就用主的；純函式 `Custom.PickItem`）。換了物品就清武裝、`Keybinds.Invalidate`，
  可點擊的條要求重排（鈕的 `item` 屬性讀 `rec.itemID`，戰鬥中由 `ns.Write` 記帳到脫戰；`Place` 途中換的那次同一輪就讀到，不另外要求）。
  `Catalog.Info` 的圖示、名字、`itemID` 照解析後的那件（多一個 `mainItemID`）。身分 key 仍是 `item:<主>`。
  每組裡短效的排前面（會過期，先用掉）。
- **光環格的多法術**（`{ kind = "aura", spellID = 主, spellIDs = { 主以外的 }, filter = "HELPFUL" }`）：`includeSpellIDs` 放全部，
  容器簽章把整組排序後串進去（單一法術時就是那個 ID，跟以前一樣）；占位圖示、身分用主的。音效（`AddAuraSound`）每個 ID 各登一筆。
  **只認增益**：`filter == "HARMFUL"` 時 `spellIDs` 一律忽略（友方減益本來就只收 NeverSecret 的單一 ID）。
  引擎畫的是**真實的增益與真實的剩餘時間**，別人開的嗜血也會亮，不靠施放事件猜秒數。
- **兩個選用欄位的容錯**：不是表就當沒有、壞值與重複的跳過（`Custom.ItemIDs`／`AuraIDs`）；`Catalog.ValidCustom` 只看主 ID。
  判重（`DB.FindCustom`）只看主 ID，替代品或其他法術的 ID 不算。
- **複製到其他專精**（只有專精層的才有；職業層／戰隊層本來就每個專精都看得到）：`DB.CopyCustomEntry(id, targetSpecID)`（純資料）把目前專精的第 `id` 筆深複製、追加到目標專精尾端，
  它的覆寫（`overrides[id]`）一併複製到新 id；`bar` 照抄（條是設定檔層）；目標已有同種類同主 ID（光環同 filter）⇒ 回 false 不動。
  `DB.ClassSpecs()` 讀這個職業的專精（pcall，讀不到回空表）。逐法術面板的彈窗：每個其他專精一個勾選框，已有的勾著並停用、標「已有」，
  其餘預設勾；「複製」至少勾了一個還沒有的才能按，確定後逐個複製、彈窗關掉（不印聊天框）。
- **資料表每季／每次改版要對一次**（`Core/Presets.lua`，名稱與圖示不寫死）：
  - **藥水**：新資料片／新賽季的物品 ID（每種藥水的短效與一般各兩階）、藥水增益的法術 ID。舊的要拿掉，不然清單會列一堆包包裡不會有的東西。
  - **種族技能**：新種族、改版調整的種族技能 ID（同一個技能依職業有好幾個 ID 的全部列上，顯示時濾學了的）。
  - **防禦技能**：天賦樹改版新增／拿掉的防禦技能。
  - **團隊增益**：新的嗜血類職業技能、新資料片的戰鼓。
  - 收錄規矩：**每個 ID 至少兩個來源一致**（本套組自己的爆發藥水／嗜血音樂插件的表、其他插件的法術資料庫、wowhead），
    只有一個來源的上 wowhead 查證；兩邊對不上以 wowhead 為準；查不到的不放。
  - 改完跑 `lua AddOns/MiliUI_CooldownManager/Tests/Presets_test.lua`（`check-all.sh` 也會跑；ID 都是正整數、沒有重複、每組至少一個）。
- 離線測試：`Tests/Presets_test.lua`、`Tests/Custom_test.lua` 第 8～10 節（`PickItem`／`ItemIDs`／`AuraIDs`／簽章、`Info` 照解析後的物品、
  `UpdateItem` 換物品的清武裝／重排）、`Tests/DB_test.lua` 第 12 節（`CopyCustomEntry`、`ClassSpecs`）、`Tests/Clickable_test.lua` 第 12 節
  （鈕跟著解析後的物品）、`Tests/Sound_test.lua`（多法術每個各登一筆）、`Tests/Catalog_test.lua`（選用欄位的形狀）。
- ⚠ 已知限制：
  - 種族技能「學了沒」讀不到時當學了（跟自訂法術同一支判斷）⇒ 那種情況下解析成表裡的第一個（德萊尼的「那魯的祝福」依職業有十個 ID，可能挑錯職業的那個）。
  - 防禦技能是整個職業攤平的一張表：有天賦樹的分支沒點的不會列（學了才列），但「哪一個專精常用」不分。
  - 物品的替代品只看「包包裡有沒有」，不看品質高低；同時有好幾種時照表的順序。

### 事件視窗（沸點，`Modules/EchoWindow.lua`）

鮮血死騎的沸點（1265982）：心臟打擊有機率讓下一發血液沸騰強化，強化的那發 **3 秒後回聲再炸一次**。這 3 秒不是光環、
冷卻管理器也沒有，照 YUI_Halo 的做法自己算，**畫在血液沸騰那一格上**（暴雪冷卻格或自訂法術，`SpellIndex.Lookup(50842)`）：
overlay 上面一層自己的框，頂端 3px 白色倒數條（黑底）＋條下方一行秒數（11 號字、一位小數）。不新增格子、不重排，戰鬥中照樣畫。

- 開始：`SPELL_UPDATE_COOLDOWN` 的 spellID／baseSpellID 是明文 1265982 ⇒ 開一段 3 秒（0.05 秒內的重複事件不重開）。
- 接續：進行中血液沸騰的觸發發光**亮起**（`SPELL_ACTIVATION_OVERLAY_GLOW_SHOW` 50842，只算亮起那一下）⇒ 這段結束時接下一段；
  接續那一刻 0.25 秒內的觸發事件當成回聲的確認、不重開。
- 清空：死亡、讀取畫面、換專精。只有死騎註冊事件、專精不是鮮血時處理器第一行就走（專精的定義表照專精快取）。
- 倒數用 0.05 秒的 `C_Timer.NewTicker`，只在視窗進行中存在。
- **探針** `/mcdm echo`：觸發參數是明文的次數（戰鬥中／脫戰）、`SPELL_UPDATE_COOLDOWN` 參數是秘密值的次數、發光亮起次數、最近 30 筆事件；
  每次打都存進 `diag.echo`。戰鬥中明文 0 次而秘密 > 0 ⇒ 觸發參數戰鬥中是秘密值，這個功能戰鬥中不會動。
- **實機驗證（2026-10-12）**：戰鬥中 `SPELL_UPDATE_COOLDOWN` 帶 `spellID=1265982`（明文）、`baseSpellID=nil`，秘密參數 0 次；
  觸發與血液沸騰的發光熄**同一個 GetTime**（施放強化那一發的當下），結束在 +3.00～3.03 秒（ticker 粒度）。
- **待實機驗證**：② 條與秒數有沒有蓋到充能數字／按鍵文字；③ 接續（視窗內又亮發光）時條有沒有無縫接上——這次記錄的兩次都是視窗結束後才再亮，沒碰到接續。
- **設定與音效（2026-10-17，使用者指定）**：原本內建常開、沒有選項也沒有音效。改成 `profile.echo.boilingPoint`
  （`{ enabled = true, sound = false, speak = false }`：倒數條預設開、音效與語音預設關（使用者 10-17 改，不遷移）；
  設定檔層，不是逐法術覆寫——沸血術可能同時是暴雪格與自訂格）。
  - `enabled` 關掉 ⇒ 觸發不開視窗、正在跑的清掉（`EW.Apply`）。
  - **回聲那一刻**（每一段倒數走完：接續下一段或結束都算）響 `sound`、念 `speak`（`true` 念法術名、字串念那段字），
    走 Sound 的總開關、讀取畫面靜音、節流（key `echo:boilingPoint`）。死亡／讀取畫面／換專精的清空不響。
  - ⚠ **天賦 ID 是 1265790**（天賦樹滑鼠提示那個），**觸發 ID 是 1265982**（事件帶的）：`def.talent` 給「有沒有點」用
    （`Catalog.TalentKnown`：IsSpellKnown＋IsPlayerSpell），`def.triggers` 認事件，兩個不能互換。
  - **設定介面**：逐法術面板多一個「沸點」分頁（`Options/SpellPopover.lua` 的 `Pop.BuildEchoTab`／`Pop.RefreshEchoTab`），
    **只有鮮血死騎而且那一格是沸血術**（`EW.DefForCell`：Catalog.Info 的 spellID／overrideSpellID 是 50842）才出現。
    列：回聲提示（勾選）＋灰字 → 回聲音效（下拉＋試聽）→ 語音播報（勾選＋輸入框＋試聽；遊戲有語音 API 才有）→ 灰字（存在設定檔、右鍵還原預設）。
    開關關著時音效與語音兩列變暗停用。沒點天賦（明文 false）時底部說明正上方一列黃字；讀不到不出。右鍵標籤 ＝ 那一欄寫 nil（讀時當預設）。

### 層數門檻發光＋長條層數門檻換色（`Core/StackGate.lua`、`Options/SpellPopover.lua`、`Options/StackColors.lua`）

暴雪的**增益類** item（增益圖示、增益長條，搬進自訂群組也算）逐法術兩個功能，都在逐法術面板設：

| 功能 | 欄位（`overrides[id]`） | 適用 |
|---|---|---|
| 層數到 N 才發光 | `stackGlow = N`（1～99；沒設／`false`＝關）、`stackGlowOp`（F4，比較子，沒設＝`>=`）、`stackGlowType`、`stackGlowColor`（沒設＝`glow.active` 的樣式與色） | 增益圖示、增益長條、自訂光環格（只做 ≥，見下）、暴雪的冷卻格（2026-11-24，比的是圖示上的數字，見下） |
| 層數到 N 換色 | `stackColors = { { at = N, color = rgba }, … }` 最多 5 筆（2026-10-04 F3 由 3 改 5，資料形狀不變）；層數 ≥ N 時條身換那個顏色，高的門檻贏 | 增益長條 |

**暴雪的冷卻格（核心／輔助，2026-11-24；玩家要「內爆的小鬼數 > 6 才發光」）**：同一組欄位、同一套閘，只有層數發光。
層數來源（`rec.stackSrc = "count"`，`SG.Source`）是圖示右下角那個數字＝暴雪快取的 `item.cooldownChargesCount`
（`CacheChargeValues`：有充能是目前充能數，否則是 `C_Spell.GetSpellCastCount`），後掛勾 `RefreshSpellChargeInfo` 餵
（`SPELL_UPDATE_USES` 等）；不看生效狀態。放在長條類的條上不做。跟就緒／觸發發光各畫各的宿主、可以同時亮；跟生效發光照舊互斥。
`/mcdm glow` 對開了層數發光的格多印一行（來源、比較、最近一次餵的是明文幾／秘密）。**未實機**：內爆的數字是否走這個欄位、戰鬥中是不是秘密。

欄位登記在 `SPELL_CONST`（`stackGlow = false`、`stackColors = false`）、`OVERRIDE_GROUP` 新組 `"stack"`（條頁「清除發光覆寫」不清它）。
舊存檔沒有這幾欄＝關，不遷移、`DB_VERSION` 不動。

- **原理（秘密層數也成立）**：跟自訂格子充能列（`Modules/Pips.lua`）同一招。**閘**＝自己的透明 StatusBar，`SetMinMaxValues(N-1, N)`＋
  `SetValue(層數)`（秘密值原樣餵）⇒ 層數 ≥ N 時填充貼圖是滿的、否則寬 0，夾值是引擎做的；**裁切框**（`SetClipsChildren`）兩點錨在
  閘的**填充貼圖**上 ⇒ 滿＝跟閘一樣大、空＝寬 0；要「到門檻才出現」的東西當裁切框的子孫、但錨在格子／條身上（被裁切，不是被壓扁）。
  閘餵過秘密值之後幾何是秘密的：**除了裁切框沒有東西錨在它的填充貼圖上**，閘、裁切框與子孫一律不讀任何值／幾何／alpha。
  算式抽成純函式 `StackGate.GateRange(n)`、外擴量 `Margin(w, h)`、`Threshold`、`CleanColors`（排序、同門檻留第一筆、上限 `MAX_COLORS`＝5、壞資料丟掉）、`Signature`。
- **發光**：閘四邊各外擴 `max(12, 那一邊長×0.4)`（按鈕／觸發樣式畫成 1.4 倍），尺寸用排版給的 w／h、不從框讀；宿主在裁切框底下、
  錨在 overlay 中央。發光用 MiliUIGlow 的 Start 系列（`Glow.PaintOn`，key `"stack"`）**一直畫著**，看不看得到由裁切框決定
  （MiliUIGlow 只讀宿主與自己的尺寸，宿主錨在 overlay 上是明文幾何；裁切框寬 0 只影響畫面）。代價是設了層數發光的格 driver 一直在推（item 藏起來時可見度閘會停）。
- **換色（增益長條）**：各段各自一組閘＋裁切框＋色塊，門檻由低到高建、層級由低到高疊 ⇒「高的贏」由繪製順序決定，Lua 不比較。
  色塊一張貼圖、材質同條身、`SetAllPoints` 到**暴雪條的填充貼圖**（只錨不讀）⇒ 只蓋已填的那一截、條縮短跟著縮。
  ⚠ **疊層（跟計畫不同）**：暴雪條的名字／時間是條身（frameLevel 511）自己的 OVERLAY 字，任何疊在條上面的框都會蓋住字。
  所以換色那一層整組放在條身**底下**：一顆 item 的子框（層級＝條身 − 4），裡面我們自己畫底色、原色填充（也錨在暴雪的填充貼圖上）與各段色塊；
  暴雪條的填充與底色用 `SetVertexColor` 的 alpha 0 調成全透明（純 C 端 setter，色照設定）。字照舊在最上面。
- **層數從哪來**（2026-10-03 對過 Gethe/wow-ui-source live 分支 12.1.0 (69933) 的 `Blizzard_CooldownViewer`）：
  - 每個增益 item 後掛勾 `RefreshApplications`（`CooldownViewerBuffIconItemMixin`／`…BuffBarItemMixin` 都有）：兩者的 `RefreshData` 是
    `RefreshAuraInstance → … → RefreshApplications → RefreshIconBorder → RefreshActive`，`RefreshData` 由檢視器的 `UNIT_AURA`（更新／新增／移除）、
    換目標等叫 ⇒ 掛勾跑到時光環快取是這一次的。⚠ 那一刻 `RefreshActive` 還沒跑，`IsActive()` 是上一次的 ⇒ 這條路**只看光環資料**；
    生效狀態的變化另掛 `OnActiveStateChanged`（明文 false ⇒ 餵 0，秘密／讀不到＝不知道，照讀層數）。
  - 讀法（全 pcall，不比較）：`item:GetAuraDataCached()`（暴雪的 getter，只 `return self.auraDataCached`，沒有運算）→ `.applications`；
    getter 不在或拋錯 ⇒ `rawget(item, "auraInstanceID")` 是明文數字時 `C_UnitAuras.GetAuraDataByAuraInstanceID(unit, iid)`，`unit` 取
    `item:GetAuraDataUnit()`（明文才收，讀不到用 `"player"`）。光環不在／`applications` 是明文 nil ⇒ 0；秘密值 ⇒ 原樣餵。「是不是 nil」先 `ns.IsSecret`。
  - 暴雪自己的 `GetApplicationsText` 做 `applications > 1`——那是安全端，污染端照抄會炸；我們只轉手。
  - 排版放格時（`Bars` 的 `Glow.Sync` 前面）也餵一次；設定變了照簽章重建（門檻、樣式、顏色、格子尺寸、條身材質與底色進簽章，沒變不動）。
  - item 換了身分還沒重套（`rec.stackID ~= rec.cooldownID`）時掛勾不餵。
- **效能**：兩個掛勾的第一行就是 `rec.stackCfg` 檢查（`Decorate.Apply` 時快取；沒有任何層數設定的格立刻 return）。
  frame 刪不掉：閘／裁切框／色塊建在 rec 上池化、照簽章重用，段數變少時多的藏起來。
- **停放（`Glow.OnParked`）**：發光停、框藏、暴雪條的填充與底色還原（還給暴雪時也是這條）；重新放格時 `StackGate.Feed` 接回（亮回來、再調透明、重畫發光）。
- **跟生效發光互斥**：`Glow.SyncActive` 看 `rec.stackCfg.glow`，有就熄生效發光。設定頁預覽（條預覽的格子、逐法術面板的標題圖示）走
  `Glow.PreviewActive`：開了層數發光的增益格照**層數發光的樣式**常亮。
- **自訂光環格（2026-10-18）**：同一組欄位、只做「≥」（比較子不寫）。閘在 `Modules/Custom.lua` 的 `StackGateFrame`（`AttachGlow` 看 `gl.stack`）：
  一顆透明 StatusBar 交給 `SetApplicationBar(bar, { maxApplications = N })`，引擎在安全端寫層數、上下限是引擎定的 0～N（做不出 (N-1, N) 的閘），
  所以條寬 N 段（每段＝發光區寬＋1px）、右緣對齊發光區右緣 ⇒ 填到第 N 段才蓋到發光區；裁切框錨在填充貼圖上、發光宿主當裁切框的子孫。
  全部在 `initializeFrame` 視窗內建（按鈕只在光環存在時顯示）；門檻、樣式、顏色進 `AuraStyle` 簽章；跟生效發光互斥（`st.glow` 二選一）；圓環不畫；
  引擎沒有 `SetApplicationBar` ⇒ 發光不畫。預覽走同一支 `Glow.PreviewActive`。
- **設定頁**（逐法術面板，暴雪的增益與自訂光環格有這幾列；光環格的比較子下拉換成固定的「≥」字、灰字換成光環格那句，`Pop.StackGlowWhen`）：「層數發光」一列＝勾選框＋「≥」數字框（2026-10-04 F4 起「≥」換成比較子下拉，見「層數門檻比較子」；門檻；沒勾時數字框記著要用的值，預設 3）＋色票；
  下一列「發光樣式」下拉（跟生效發光同一張選項表）；再下一列灰字說明。勾了它時「生效期間發光」那兩列變暗。右鍵標籤整列清（三個欄位）。
  增益長條多一顆「層數換色（N）」，開小彈窗（`Options/StackColors.lua`，照 `Options/HealthThresholds.lua` 的做法）：一列一段「層數 ≥ N＋色票＋刪除」，
  最多 5 段（滿了「新增門檻」停用），新的一段＝目前最高的 +1（沒有就 3）、橘色；跟別段同門檻的改值不收；寫入前一律過 `CleanColors`，刪光了清掉覆寫。
- **`/mcdm debug`** 多一行：
  `層數門檻：發光 N 格（宿主在畫 N）  換色 N 格  掛了 RefreshApplications N 格  餵了 N 次  最近一次 明文／秘密／沒有光環資料（0）／沒生效（0）`。
- ⚠ 已知限制：
  - **自訂光環格（AuraContainer）不支援**：引擎的層數條只能 0～上限，做不出「到 N 才開」的閘；逐法術面板對它不顯示這幾列。
  - **無損刷新換色**：`pandemic.bars` 開著時，無損刷新期間暴雪的填充被換成不透明的提醒色 ⇒ 整條是提醒色、**蓋過**層數換色；換回原色時
    （`Glow.ApplyPandemic` 的還原分支叫 `StackGate.Reconceal`）再調回透明。（計畫原本寫的是反過來「被色塊蓋住」；因為換色層改到條身底下，結果相反。）
  - 層數換色只在真實條上，設定頁的條預覽不畫。
  - 層數發光不吃生效發光的「脫戰也亮」：設了就一直照層數亮。
  - 暴雪把 1 層顯示成空字串（> 1 才寫字）；資料裡「沒有疊層的增益」是 0 還是 1 沒查證 ⇒ 門檻 1 的行為待實機驗證。

### 圖示外觀：Masque（`Core/Masque.lua`）

- 設定：圖示那一節最前面的「圖示外觀」（`icon.skin`：`"miliui"` 預設｜`"masque"`），走主題 → 條的繼承（跟「圖示」那一節的跟隨）。
  沒裝 Masque 一律當米利樣式（下拉停用＋灰字說明）。選 Masque 時邊框材質／粗細／顏色、圖示縮放四列停用（暗色遮罩，值不動）。
- **切換要重載**：每條的模式在引擎第一次排版時快照（`ns.Masque.Mode`），整個工作階段固定；設定值（`Desired`）
  跟快照不同時設定頁跳確認框（確認＝`ReloadUI`，取消＝留著設定、下次重載生效，同一組合不再追問）。
  預覽也照快照畫（畫面上真實條的樣子）。
- Masque 裡只有一個群組（插件「MiliUI Cooldown Manager」底下的「圖示」，ID 固定、換客戶端語系不換群組），皮膚、顏色、縮放在 Masque 自己的設定選；
  「開啟 Masque 設定」按鈕走 `/msq`（`SlashCmdList.MASQUE`，Masque 沒有公開的開設定函式），先關自己的設定視窗。
- 分工：Masque 畫邊框（皮的外框圖）、圖示縮放、轉圈材質、圖示遮罩；倒數／充能／層數文字、轉圈色、去飽和、隱藏 GCD、
  發光、按鍵文字、淡出、提示 overlay 照舊是我們的。`AddButton` 一律給完整 regions＋Strict：圖示型
  `{ Icon, Cooldown }`（自訂法術多一個回充的 `ChargeCooldown`），型別 `"Action"`，增益圖示 `"Debuff"`；長條型交 `item.Icon`
  那一層、`{ Icon = item.Icon.Icon }`、`"Debuff"`。不給 Count：文字不交出去，Masque 也不去 item 上找欄位。
  固定格位的佔位與設定頁的預覽格（我們自己的框）也交給同一個群組。
- **光環格**（自訂光環格、飾品欄增益、飾品冷卻格的增益疊層；圖示類的條）：AuraButton 建好就 forbidden，Masque 碰不到按鈕 ⇒
  占位改成條容器上的獨立框、交給同一個群組（增益不在時看到的就是它；占位關掉就什麼都沒有，跟米利一致）；
  另建一顆**看不見的探針**（框 alpha 0，regions＝透明 Icon＋我們建的 Normal）交給同一個群組，Masque 照樣套皮、我們只讀：
  Icon 的遮罩（`GetMaskTexture`＋`GetAtlas`／`GetTextureFilePath`／`GetTextureFileID`）、矩形與 texcoord，
  以及皮外框那張貼圖（公開 API `GetNormal`；Masque 多半另建一張）的圖集／檔案、矩形、texcoord、顏色、blend、draw layer、有沒有顯示。
  全部進簽章、在 `initializeFrame` 裡烘進按鈕：圖示掛新的遮罩、轉圈材質換成遮罩那張、**按鈕本體上自己畫一張皮外框**
  （跟著增益出現／消失；疊法照 Masque：圖示 BACKGROUND < 外框 < 轉圈子框 < 倒數／層數的 ov 子框）。
  Icon 讀不到 ⇒ 圖示方形；皮外框讀不到 ⇒ 退回米利 1px 邊；這張皮本來就沒有外框 ⇒ 兩種都不畫。
  飾品冷卻格的疊層**不建探針、不畫外框**（底下的冷卻格自己就是 Masque 的皮，再畫一圈就是兩圈），只照冷卻格的 Icon 讀形狀。
  換皮由回呼重讀、簽章變了換容器（戰鬥中記旗標、脫戰建）。占位與探針都錨條容器、不在保護鏈上。
  長條類的條照舊米利樣式。細節見 `Modules/Custom.lua` 的「光環格的 Masque」。
- 尺寸變了才 `ReSkin`（Masque 套皮時照按鈕當下的尺寸算比例）。寫入走 `ns.Write`：戰鬥中按鈕在保護鏈上就記帳、脫戰補做，
  補做之前那一格照米利樣式畫，補完重套一次。按鈕幾何讀不到（秘密錨點）就不交。
- 契約例外：Masque 會在交出去的暴雪 item 上寫 `_MSQ_CFG`、在 Icon／Cooldown 上寫 `_MSQ_*`、建外框圖與遮罩；我們自己不寫任何欄位
  （見 `Core/Masque.lua` 檔頭，與 `Core/Compat.lua` 的印記並列）。MasqueBlizzBars 照舊被印記請走，不會重複套。
- 玩家在 Masque 裡停用我們的群組：Masque 自己把按鈕還成預設皮；我們的回呼把邊框、縮放、方角轉圈畫回來並提示 /reload
  （Masque 預設皮的外框圖與圖示尺寸收不乾淨；重載後群組停用＝不套皮，畫面是乾淨的米利樣式）。重新啟用時 Masque 重套、我們收邊框。

### 圖示形狀與陰影（`Core/Shape.lua`、`Core/Decorate.lua`、`Modules/Custom.lua`、`Core/Glow.lua`、`Core/Keybinds.lua`、`Core/StackGate.lua`、`Options/Specs.lua`，2026-10-10，H2）

米利樣式下就有的圓角／圓形圖示與陰影，不必裝 Masque。

- **資料**：主題 `icon.shape`（`"square"` 預設＝完全現狀｜`"rounded"`｜`"circle"`）、`icon.shadow = false`、`icon.shadowAlpha = 0.6`
  （開關＋透明度兩欄，同按鍵鏡射 `pressFlash`／`pressFlashAlpha` 的寫法）。走 `follow.icon` 繼承到條，**沒有逐法術**（形狀是條層的事）。
  舊存檔沒有這三欄＝合併預設補成方形、無陰影，不遷移、`DB_VERSION` 不動。生效值在 `Decorate.Resolve` 解成 `r.ishape`（nil＝方形）／
  `r.ishadow`（nil＝關），Masque 模式、長條類、圓環條一律 nil（`Shape.Resolve`），進條層簽章。
- **貼圖**：`Media/shape-rounded.png`、`shape-circle.png`（128×128 白＋抗鋸齒 alpha 的遮罩，圓角半徑＝邊長 18%）、
  `shadow-square／rounded／circle.png`（高斯模糊陰影，四邊各外擴邊長的 25%：`SH.SHADOW_PAD`）。全部是
  `.claude/skills/miliui-cdm-shape-masks/scripts/shapes.py` 畫的，不要手改 PNG。
- **畫法**（`Shape.Paint`，冪等）：
  - 圖示：一張 MaskTexture（形狀遮罩、`SetAllPoints` 格子）掛到圖示貼圖上。
  - 轉圈：`Cooldown:SetSwipeTexture(同一張遮罩)`（`SquareSwipe` 多一個路徑參數，`holder.swipeSquare` 記現在是哪張）。
  - 邊框：方形完全不動（四條細條）；圓角／圓改畫**襯底**——邊框色的純色貼圖套同一個形狀的遮罩、每邊比圖示大 `Media.BorderInset(粗細)`、
    層級在圖示底下，露出來的一圈就是邊框；四條細條收起來。無損刷新換色（`ColorBorder`）一併換襯底色（`border.shapeUnder`）。粗細 0＝不畫。
  - 陰影：襯底更底下一張陰影圖，黑色＋設定的透明度；外擴從「圖示＋襯底」那一圈算（`Shape.ShadowOutset`）。方形也能開陰影。
- **套用點**：
  | 誰 | 遮罩建在哪 | 襯底／陰影畫在哪 | 掛遮罩的貼圖 |
  |---|---|---|---|
  | 暴雪 item（核心／輔助／增益圖示，含搬進自訂群組、以增益取代） | item 本身（跟圖示同一個框） | `rec.shapeUnder`（item 的子框、層級＝item−1） | 圖示、超出距離暗影 `OutOfRange`、GCD 閃光 `CooldownFlash` 底下的貼圖 |
  | 自訂法術／物品／飾品欄／代畫格（`rec.custom`） | 框本身 | 框本身（BACKGROUND −7／−8，圖示是 ARTWORK） | 圖示 |
  | 固定格位的占位（`Core/Bars.lua` 的暴雪增益占位、光環格的占位：都走 `Decorate.ApplyPlaceholder`） | 占位框 | 占位框 | 占位圖示 |
  | 設定頁預覽格（`Decorate.ApplyPreview`） | 預覽格 | 預覽格 | 預覽圖示 |
  | 光環格按鈕（固定格位與引擎補位都是 `InitAuraButton`；飾品欄增益、藥水／飾品冷卻格的增益疊層） | 按鈕（initializeFrame 裡烘） | 按鈕（BACKGROUND −7／−8） | 圖示；轉圈換遮罩 |
  | 按鍵鏡射的閃光（`Keybinds.PressTexture`，看 `holder.iconShape`） | overlay | — | 閃光 |
  | 發光（觸發／就緒／生效／充能滿、層數門檻發光、光環格的生效發光、預覽樣本） | — | — | 走 Masque 圓形皮那條（`Glow.GlowShape`：Masque 讀回的皮 ＞ 內建設定） |
  - 增益疊層不畫陰影（底下的冷卻格自己有一張）。形狀與陰影進光環格的 `AuraStyle` 簽章：改了換一顆容器（戰鬥中記旗標、脫戰建）；
    方形無陰影時簽章跟沒有這個功能時一樣（池子裡的舊容器照拿）。
  - **還原**：切回方形／關陰影＝`Shape.Paint` 把自己掛的那一張遮罩拿掉、襯底與陰影藏起來、轉圈換回 `WHITE8X8`、四條細條畫回來。
    跟「拔掉暴雪的圓角遮罩」那套（`Unmask`／`Remask`／`maskOf`）完全分開：只動自己那張，暴雪的不重複裝也不漏裝；
    別人（Masque 卸皮後的重拔）把我們的拔掉了，下一次套用照 `GetMaskTexture` 確認、補回去。
    換成長條／圓環條、交給 Masque、還給暴雪（`Bars.ReleaseAll` → `Decorate.ClearShape`）都拿掉。
- **設定頁**：主題頁與條頁「圖示」節，「非正方形圖示」下面：「圖示形狀」下拉、「圖示陰影」勾選、「陰影透明度」滑桿（10%～100%，沒開時停用）、
  下一列灰字；圖示外觀選 Masque 時三列停用、那一列換成黃字「形狀與陰影由皮決定」。長條類的條頁不出現。
- **契約**：暴雪框一個欄位都不寫；只對它的貼圖呼叫 `AddMaskTexture`／`RemoveMaskTexture`、對它的 Cooldown 呼叫 `SetSwipeTexture`，
  欄位只 `rawget` 讀。遮罩／襯底／陰影物件都在我們的框上、狀態存弱鍵表 `rec`（`rec.shapeArt`）。
- ⚠ **已知限制**：
  - 圖示不是正方形（`icon.aspect`、長寬不同的格子）時遮罩被拉伸：圓角變橢圓角、圓變橢圓。
  - **發光**：圓角當方形（半徑小，方形的發光貼著看不出差）；圓形要 Masque 有載入才拿得到圓形的發光圖（它的公開 API），**沒裝 Masque 時圓形格的發光照舊方形**。
  - 冷卻轉圈的**邊緣亮線**（`drawEdge`、充能回充的那條）不吃遮罩，在圓形的四個角可能畫出圓外。
  - 暴雪的減益類型邊框（設成不隱藏時）、bling 不套形狀。
  - 襯底在圖示外面（方形的邊框在圖示裡面），所以圓角／圓的格子看起來每邊大了邊框粗細，間距 0 時相鄰的襯底會疊在一起。
  - 跟計畫不同：計畫寫「形狀來源抽成一支（Masque 讀回 ＞ 內建）」，照做在 `Glow.GlowShape`；內建形狀從格子上記的 `holder.iconShape` 讀，
    光環格按鈕從條層生效值讀（AuraStyle 裡沒有 rec 可記）。陰影存成開關＋透明度兩欄。

### 長條的邊緣陰影（`Core/Shape.lua`、`Modules/Resources.lua`、`Modules/AuraBar.lua`、`Modules/Pips.lua`、`Modules/CustomBars.lua`、`Modules/ProcDeckRows.lua`、`Modules/Castbar.lua`、`Modules/FocusCastbar.lua`、`Modules/Skyriding.lua`、`Core/Decorate.lua`，2026-10-19）

玩家回報整體風格跟 NDui 的「陰影風格」差太多：圖示有「圖示陰影」（上一節），長條類一律沒有。這一套補長條類的。

- **為什麼不共用圖示那張圖**：圖示陰影是一張 128×128 的模糊圖整張拉伸到格子大小、四邊外擴「邊長 × 0.25」。
  長條 300×20 拉上去，橫邊的模糊只剩 5px、兩端卻 75px，形狀全歪。長條改走 backdrop 的**八格邊緣**：
  角落固定 edgeSize 見方、直邊夾在兩角之間沿長度拉長，任何長寬比都對；粗細用實體像素指定（ElvUI `CreateShadow`／NDui `CreateSD` 同一種畫法）。
  兩套各自獨立：圖示的設定不動，玩家要一起開就兩邊都勾。
- **貼圖**：`Media/shadow-edge.png`，128×16、八格各 16×16，純白、只有透明度（內緣 1 → 外緣 0，角是以內角為圓心的放射衰減）。
  八格的順序與朝向照暴雪 `SharedXML/Backdrop.lua` 的 `textureUVs`：左、右、上、下、左上、右上、左下、右下，
  **上下兩格是旋轉過的**（螢幕的上→下＝貼圖的左→右）；格內取樣內縮 1 貼圖像素，所以它也是一張合法的 `edgeFile`。
  `.claude/skills/miliui-cdm-shape-masks/scripts/shapes.py` 畫的（`--debug` 另出一張八格各一色的驗朝向用圖），不要手改 PNG。
- **畫法**（`SH.EdgeShadow(host, region, px, alpha, ext)`／池化用的 `SH.NewEdgeShadow`＋`SH.PaintEdgeShadow`）：
  陰影框是 host 的子框，錨在 region 每邊外擴 `P.Pixel(px)`（＋`ext` 的 l／r／t／b 延伸），八張貼圖都在外擴那一圈裡、
  region 本身不蓋（半透明的條底下不會變暗）。黑色＋設定的透明度，沒有顏色、沒有偏移（NDui／ElvUI 也沒有）。
  **不套 `BackdropTemplate`**、自己建八張貼圖、texcoord 抄同一張表（`SH.EDGE_UV`）：引擎列「只在生效時顯示」的裝飾建在
  AuraButton 的 `initializeFrame` 裡，那裡不能掛 script，而 BackdropTemplate 自帶 OnSizeChanged；直邊沿長度同一個值，拉伸＝重複，
  texcoord 把 repeat 換成格子的另一端，尺寸變了不必重算。值沒變不重寫（region、外擴、延伸、透明度進快取；外擴是 `P.Pixel(px)`，UI 縮放改了自然重排）。
  所有貼圖過 `ns.NoSnap`。
- **疊層**：陰影框的 frame level ＝ host（或 `under`）− 1，每次畫都重設。子框比父框低是允許的、同 strata 照 level 畫
  ⇒ 多列堆疊時鄰列的條身壓在陰影上面。陰影框沿用 host 的 strata 與 alpha（條件淡出、施法條的沒施法時透明一起跟）。
  萬一實機發現子框畫不到父框底下，退路是陰影框的父層改成列的容器、錨點照舊錨在列上（`SH.EdgeShadow` 的 host 換掉就好）。
- **契約**：只建在 host 底下，對應記在弱鍵表 `shadowOf[region]`（或呼叫端自己的池子），**不寫 host／region 的欄位**（region 可能是暴雪 item）。
  只做 SetPoint／SetSize／SetFrameLevel／SetVertexColor／Show／Hide，都放在各模組畫邊框的同一個呼叫點，自然吃到同一道戰鬥閘
  （引擎寫的列是保護框，照現在「等脫戰重排」那條路：戰鬥中改陰影設定，引擎列脫戰才補上）。
- **設定鍵**（三鍵：`shadow` 開關預設關、`shadowSize` 1～8 實體像素預設 3、`shadowAlpha` 0.1～1 預設 0.6；舊存檔沒有＝合併預設補成關，不遷移、`DB_VERSION` 不動）：
  | 地方 | 鍵 | 消費者 |
  |---|---|---|
  | 資源條頁「外觀」（`resources` 全域；每種資源的外觀可蓋，`R.STYLE_FIELDS` 走 `R.StyleFor` 代理表） | `shadow`／`shadowSize`／`shadowAlpha` | 資源條的條型列與分格、自訂格子、自訂列、觸發牌堆列、天空騎術（後四個只讀全域） |
  | 施法條頁、專注目標施法條頁 | 同三鍵 | `Modules/Castbar.lua`、`Modules/FocusCastbar.lua` |
  | 條頁「長條」一節（`bar.shadow`／`bar.shadowSize`／`bar.shadowAlpha`，條自己的欄位、不進主題） | 同三鍵 | 增益長條、長條型自訂群組（`Core/Decorate.lua` 的 `D.BarShadow`）；`TSig(r.bar)` 整張進條層簽章 |
  讀值：資源條那組 `R.ShadowOf(cfg)` → `px, alpha | nil`（`R.ShadowArray` 包成給裝飾的 `{ px, alpha }`），其餘直接 `SH.ShadowOf(on, size, alpha)`；
  夾範圍、壞資料回預設、透明度 ≤ 0 當關。
- **掛點**：
  | 模組 | 畫邊框的地方 | 陰影 |
  |---|---|---|
  | `Modules/Resources.lua` | `LayoutRow` 的 `PaintEdges(row.barEdges…)`／`PaintEdges(seg.edges…)` | 條型列 `SH.EdgeShadow(row, row)`、分格每格 `SH.EdgeShadow(row, seg)`（host 都是列 ⇒ 層級列 − 1）；用不到的那幾圈同一處收掉（格子藏了，掛在列上的陰影不會跟著藏）。摺疊的上層不另畫（跟底層同一格） |
  | `Modules/AuraBar.lua`（引擎寫的列） | `LayoutDecor` | `d.shadows` 池：每格一圈；格距 0（共用邊）或只有一格 ⇒ 整列一圈（圍 anchor，`l`／`r` 延伸只在這時有效）；`HideRowDecor` 一起藏。`geom.shadow = { px, alpha, l, r, under }`；按鈕子樹裡的裝飾（inside）陰影進簽章 |
  | `Modules/Pips.lua` | 充能列 `R.PaintEdges(cell.edges…)` | 每格 `SH.EdgeShadow(row, cell)`，`HideCells` 一起收；層數列走 AuraBar 的 geom |
  | `Modules/CustomBars.lua`、`Modules/ProcDeckRows.lua` | `RowDecor(row.bar…)`、inside 的 `spec.inside` | geom 帶 `CB.ShadowGeom(look.shadow, 圖示那一側, g, row)`：**一圈把圖示也圍進去**（往圖示那側多延伸 iconW＋gap）、`under = row` |
  | `Modules/Castbar.lua`、`Modules/FocusCastbar.lua` | `Layout` 的 `barHolder:SetBackdrop` | 條身、圖示（、斷法圖示）各一圈，host 都是 `f`（層級 f − 1，圖示那圈不會蓋到條身的黑邊）；圖示藏著不畫 |
  | `Modules/Skyriding.lua` | `LayoutBarRow`、`LayoutCells`、`LayoutSurge` | 長條列整列一圈、格子每格一圈（host 是列）、旋轉急衝圖示一圈；都照資源條的全域三鍵（`Look` 帶 `sp`／`sa`）；資源條頁改任何值都叫一次 `Skyriding.Layout()`（以前材質跟隨也要等天空騎術自己重排） |
  | `Core/Decorate.lua` | 長條分支的 `LayoutBorder(rec.border2…)`、預覽 `ApplyPreview` | `D.BarShadow(item, bar, blizz)`：整個 item（圖示＋條身）一圈；暴雪樣式不畫；Masque 畫圖示時照畫（在皮外面）；圓環／圖示分支、`ClearShape`（還給暴雪）收掉。長條的占位（`BarPlaceholder`）走預覽那條 |
  | `Options/ResourcePreview.lua` | 自訂列、自訂格子的預覽列 | 同引擎（`CB.ShadowGeom`、`R.ShadowOf`、`R.ShadowArray`）；觸發牌堆預覽借 `ProcDeckRows.LayoutRow`，自然帶到 |
  `MountSpecial`（坐騎特效按鈕）不做：那是按鈕不是長條。
- **設定頁**：上面三處（＋每種資源的「設定…」視窗）在邊框那幾列底下多三列：「陰影」勾選、「陰影粗細」1～8、「陰影透明度」10%～100%
  （沒勾時停用），下一列灰字。條頁長條一節排在「充能分段」那段後面，暴雪樣式時三列停用、灰字寫「暴雪樣式沒有陰影」。
- ⚠ **已知限制**：
  - 光環格（`Modules/Custom.lua` 的 AuraButton 光環格）放在長條類的條上時沒有陰影：它的樣式烘在 `initializeFrame`，這次沒接。
  - 自訂列「只在生效時顯示」＋圖示：陰影在按鈕子樹裡、層級照列 − 1 在建立當下就固定（之後列的層級變了要等換容器）。
  - 分格的引擎列在 `l`／`r` 延伸上只認「整列一圈」的情況；多格時延伸不生效（目前沒有呼叫端需要）。
- **與計畫不同**：
  - 計畫寫 `frame:SetBackdrop({ edgeFile = …shadow-edge.png })`；改成自己建八張貼圖（理由見「畫法」：initializeFrame 不能掛 script）。貼圖照樣是合法的 edgeFile。
  - 計畫寫「同一個 host 只建一個框（`shadowOf[host]`）」；改成**以 region 為鍵**：施法條的 host 是 `f`、要圍條身＋圖示＋斷法圖示三個，
    三圈都掛在 `f` 底下才能同在 f − 1（圖示那圈若掛在圖示框底下，層級＝圖示 − 1 ＝ 條身的層級，會蓋到條身的黑邊）。
    `HideEdgeShadow` 也跟著收 region。
  - 計畫寫增益長條 `SH.EdgeShadow(rec.overlay, item)`；改成掛在 item 底下（同 `ShapeUnder`）：overlay 墊到 530 以上，
    減一還是比鄰格的條身（511／512）高，陰影會蓋到鄰格。
  - 自訂列／觸發牌堆列：計畫寫「look 多 shadow 傳進 geom」，照做，但一圈把圖示也圍進去（`l`／`r` 延伸），不是條身一圈：
    圖示與條身只隔 1px，兩圈會疊在接縫上、還會蓋到圖示（同層級時先後沒有保證）。
  - 陰影框不另外 `SetFrameStrata`（照計畫會寫 host 的 strata）：子框本來就沿用父層的 strata，寫死反而跟不上父層之後的改動。
  - 測試：計畫的 `Settings_test` 那幾條放在 `DB_test`（合併預設）與 `Extras_test`（條層簽章、`D.BarShadow`），那兩支才載得到對應的模組。

### 音效（`Core/Sound.lua`）

響什麼是**逐法術**設定（逐法術面板：冷卻類一列「就緒音效」、這招現在有充能時再一列「充能滿音效」，增益類三列
「出現音效」「消失音效」「層數增加音效」；下拉第一項
「無」＝清掉覆寫，其餘是 LibSharedMedia 的音效名，開面板時才列、依名稱排序；旁邊「試聽」照目前聲道播一次，
不看總開關）。沒有條層的值（`DB.SPELL_CONST` 給 false）。全域只有 `theme.sound = { enabled, channel }`
（主題頁「音效」一節：總開關、聲道 Master／SFX／Music／Ambience／Dialog）。
音效來源：本插件內建一批（`Media/Sounds/`，載入時註冊進 LibSharedMedia，名稱沿用原註冊名），加上其他插件註冊的。
註冊是全域的，所以套組裡其他讀 LibSharedMedia 的插件（嗜血音樂、BigWigs…）也選得到這批音效。
萬一清單是空的（理論上不會發生），下拉只剩「無」，面板多一列灰字說明。

**自訂語音**（主題頁「音效」一節的「自訂語音｜編輯清單（N）」，`Options/CustomSounds.lua`）：玩家自己放在
Interface 底下任一資料夾的 .ogg／.mp3，填 **Interface 之後**的相對路徑（遊戲沒有列資料夾的 API；2026-10-03 起，
之前限定 AddOns 之後——玩家問為什麼一定要放 AddOns 裡）；`Logic.NormalizePath` 收斜線、引號、`Interface\` 前綴與
整段絕對路徑。舊存檔一次性補 `AddOns\` 前綴（`Logic.MigrateRoot`，帳號層 `customSoundsRoot = "Interface"` 記做過了）。
⚠ 直接放在 Interface 底下（不在 AddOns 裡）的檔能不能播，待實機驗證。清單存帳號層 `customSounds = { { id, name, path } }`（換設定檔、換角色同一份），
一列一筆可上下移、試聽、編輯、刪除；順序＝逐法術音效下拉裡的順序（排在 LSM 音效前面）。逐法術存代號 `"custom:<id>"`
（`S.Path` 解成完整路徑；id 不重用），改名／改路徑不必動格子，刪除時把**所有設定檔**裡指到它的格子清掉。
不註冊進 LibSharedMedia：LSM 沒有撤銷，改名／刪除會殘留到 /reload，名字也會跟別的插件撞。
遊戲只認得啟動時就在的檔案：`C_UIFileAsset.IsKnownFile` 回 false 的那列路徑標紅「找不到檔案」（新放的檔要整個重開遊戲）。

| 觸發 | 做法 |
|---|---|
| 就緒（暴雪核心／輔助 item、自訂法術／物品） | 跟就緒發光同一顆探針的 `OnCooldownDone`（`Core/Glow.lua`）。只設了音效沒開發光也照樣建探針、武裝；GCD 不算、多充能每回一層響一次（探針現況）。暴雪 item 自己的 `TriggerAvailableAlert` 只在玩家替那個法術設了暴雪警示時才被 OnUpdate 叫到，不能當通用訊號 |
| 充能滿（2026-10-05；暴雪核心／輔助 item、自訂法術，只有充能技能） | 欄位 `fullSound`／`fullSpeak`。判斷跟「充能滿了發光」同一套（`Glow.FullSpellOf`＋`Glow.ReadFull`：`maxCharges > 1` 而且 `isActive` 明文 false，不讀 `currentCharges`），三態滿／沒滿／讀不到：只有「上一次明確沒滿 → 這一次明確滿」才響（`Logic.FullEdge`），讀不到把記的狀態清成不知道（寧可漏響不誤響）、進表當下只記不響。自己的弱鍵監看表（跟發光的 `fullWatch` 分開，發光沒開也響），只有設了的格進表；表空時不聽 `SPELL_UPDATE_CHARGES`。`Glow.SyncFull`（排版、設定變了）對帳、`Glow.OnParked` 出表；換天賦不再是充能技能也出表。節流 key `full:<cooldownID>`、讀取靜音照舊。就緒音效在充能技能上仍是每回一層響一次，兩列下面各一列灰字講差別 |
| 暴雪增益圖示／增益長條 item 出現／消失 | 後掛勾 item 的 `TriggerAuraAppliedAlert`／`TriggerAuraRemovedAlert`（12.1.0.69933 的 `Blizzard_CooldownViewer/CooldownViewer.lua`，`CooldownViewerMixin:OnUnitAura` 裡先 `CheckAuraRemovedAlertTriggers`、後 `CheckAuraAddedAlertTriggers`；不管有沒有設暴雪警示都會叫）。掛勾本體只拿 item 查我們的弱鍵表拿明文 cooldownID。事件進批次、下一幀合併：同一格「消失又出現」（換光環實例的刷新）抵消不響（`Logic.Net`：第一個事件推之前狀態、最後一個事件是之後狀態）。這兩支哪天沒了退回 `OnActiveStateChanged` 後掛勾＋`IsActive()`／`IsShown()` 前後比對（讀得到才算） |
| 暴雪核心／輔助冷卻格的增益出現／消失（2026-10-03，狂暴觸發要語音） | `Cooldown:SetUseAuraDisplayTime(旗標)` 後掛勾（Decorate 轉給 `Sound.OnAuraFlag`，明文才算）：旗標 false→true＝增益出現、true→false＝消失。暴雪一次刷新常連叫兩次同值 ⇒ 值變了才排；掛勾時讀的初值與框換了法術只記不響。設定欄位跟增益格同一組（`gainSound`／`loseSound`／`gainSpeak`／`loseSpeak`），小窗「音效」分頁的「增益出現音效」「增益消失音效」兩列；走同一個批次、節流、讀取靜音。只有暴雪會「先倒增益持續時間」的技能有效；自訂法術沒有那一段 |
| 光環格出現／消失／層數增加 | `C_UnitAuras.AddAuraSound(Enum.UnitAuraSoundTrigger.Added／Removed／ApplicationsIncreased, { unitToken = "player", spellID, soundFileName 或 soundFileID, outputChannel, throttleSeconds = 1.5 })`，回傳 `auraSoundID`，`RemoveAuraSound(id)` 撤銷；引擎自己播。對帳（`Logic.Diff`：多的撤、少的登、同簽章不動）在光環格放好／收起、設定檔／專精換了時排到下一幀。**戰鬥中或 `C_Secrets.ShouldAurasBeSecret()`（副本、鑰石、PvP）不叫**（封鎖動作、pcall 攔不住），排到脫戰／首領戰結束／換區域／鑰石完成再試；`PLAYER_ENTERING_WORLD` 撤掉手上的全部重登（不跨 /reload） |
| 層數增加（2026-10-05；光環格、飾品欄增益疊層、暴雪增益圖示／增益長條 item） | 欄位 `stackSound`（沒有語音播報：引擎播的，Lua 端沒有訊號）。同一條 `AddAuraSound` 路，觸發 `ApplicationsIncreased`（Enum 沒有就退 1）、`throttleSeconds = 0.3`（`Logic.STACK_THROTTLE`；快速連疊不被吞），節流值進簽章（`Logic.Sig` 第五個參數）。Lua 端不碰層數。每多一層響一次，0→1 算出現不算增加 ⇒ 最多 2 層的增益在疊到 2 層那一刻響。暴雪增益 item：法術 ID 用目錄的 `spellID`、`overrideTooltipSpellID`、全部 `linkedSpellIDs`（`Catalog.ReadInfo` 新讀進來的欄位）去重後各登一筆。列舉的是檢視器池子裡作用中、有身分的 item（`Viewers.EnumerateItems`），**不看放沒放格**（暗格停放／增益回來才放格常在戰鬥中，登記不了）；item 換身分（`SetCooldownID`／`ClearCooldownID` 後掛勾、`Track`）時前後任一個有設才 `RequestAuraSync`，設定頁 `ApplyEngine` 的合併套用也對一次帳 |

- 播放：`PlaySoundFile(路徑或檔案編號, 聲道)`；LSM 取出來是字串或數字都能播。
- 節流：同一個法術同一種音效 1.5 秒內只響一次；讀取畫面中與結束後 2 秒內（`LOADING_SCREEN_ENABLED／DISABLED`、
  `PLAYER_ENTERING_WORLD`）靜音。這兩條只管我們自己 `PlaySoundFile` 的那兩種；光環格由引擎播，只能給 `throttleSeconds`。
- 覆寫分組：五個音效欄位（`readySound`／`fullSound`／`gainSound`／`loseSound`／`stackSound`）與四個語音欄位是 `DB.OVERRIDE_GROUP` 的 `"sound"`，條頁自成一節「音效」（「本條 N 個法術有覆寫」＋
  「清除覆寫」），**不跟「效果」節的發光算在一起**：清發光覆寫不該順手把玩家挑好的音效清掉，而且音效沒有條層的值，
  「跟隨全域主題」對它沒有意義。逐法術面板的「還原此法術」照樣整筆清（含音效）。
- 圖騰型的增益（不是光環）不經過 `UNIT_AURA`，暴雪那兩支警示不會叫 ⇒ 沒有出現／消失音效。
- 被移除（記在 `hidden`）的增益照樣響：音效是逐法術明確設的，而收合模式下沒顯示的增益本來就是停放狀態，拿停放當閘會把正常的出現音效也擋掉。
- `/mcdm debug` 的「音效」一行：總開關、聲道、光環格登記筆數（待登記）、增益掛勾方式（alert／active）、播過幾次、念過幾次（語音 API 有沒有）（擋掉幾次）、最近一次播放。
- 每個音效列下面還有一列「語音播報」（文字轉語音），見下一節。

#### 施放後提醒、倒數播報、音效的天賦條件（2026-10-10，H3）

三件都在逐法術面板的「音效」分頁，不另做規則精靈；新欄位舊存檔沒有＝行為不變（`DB.SPELL_CONST` 給 false／0，
`OVERRIDE_GROUP` 都歸 `"sound"`，條頁「清除音效覆寫」一起清）。

**施放後提醒**（`castSound`／`castSpeak`／`castDelay`）：暴雪核心／輔助的冷卻格與自訂法術才有（光環格、物品、裝備欄沒有：
物品的「施放」對不上法術 ID）。小窗多三列「施放後音效」（下拉＋試聽，同其他音效列）、「語音播報」、「施放後幾秒」（0～60，
0＝施放當下），下一列灰字。
- 觸發是 `UNIT_SPELLCAST_SUCCEEDED`，`RegisterUnitEvent` 綁 player；**只有某一格設了才註冊**（`S.SyncCast`：掃目前專精的覆寫
  與寬層自訂項目身上的覆寫，設定頁 `FlushEngine`、換設定檔、換專精、進場時對一次；總開關關掉也撤）。
- spellID 是秘密值 ⇒ 那一次略過（不比較、不當 key，`/mcdm debug` 記「略過秘密」）。參數形狀相容 `(unit, castGUID, spellID)`／
  `(unit, spellID)`，同資源條的崩陷之星計數。
- 對格子查 `ns.SpellIndex`（冷卻事件同一張表：暴雪 item 收目錄的 `spellID` 與 `overrideSpellID`、自訂法術收 `spellID` 與
  `overrideID`），覆寫法術／基底法術都對得上；只算認領中／放在條上的格。
- 時間**從施放事件那一刻自己算**（`C_Timer.NewTimer`），不讀冷卻、不讀光環剩餘時間（12.1 戰鬥中是秘密值）⇒ 它就是
  「施放後固定 N 秒」，急速、減冷卻、光環被延長都不會讓它跟著動。
- 每格一筆排程，**一次只排下一個時間點**；同一格再施放＝取消重排。讀取畫面、換專精、換設定檔、總開關關掉、那一格的設定
  拿掉時取消。到點照樣過總開關、讀取畫面靜音、節流（key `cast:<cooldownID>`，1.5 秒）與天賦條件。

**倒數播報**（`castCountdown`，0～5）：到點前每秒念一個數字 N…1，最後一聲在到點前 1 秒；`castDelay ≥ castCountdown ＋ 1`
才成立（`Logic.Countdown` 夾範圍，設定頁數字框也夾；延遲改短時存著的倒數一起降，延遲不到 2 秒時倒數框停用）。念的是
`tostring(n)`（「3」「2」「1」，TTS 照遊戲語系念），不走節流（排程本身不會重複）。要有文字轉語音 API 才出現這一列；
沒有 API 時排程只留提醒本身。到點時的音效／語音照響，兩件事。

**音效的天賦條件**（`soundTalent`：false＝不限；`{ id = 天賦法術 ID, need = true|false }`）：所有格都有。
小窗一列「天賦條件」下拉（不限／有這個天賦才響／沒有這個天賦才響）＋下一列 ID 框、圖示與名字（查不到紅字；
ID 框有焦點時收 Shift 點天賦樹）＋灰字。跟一般分頁那個決定格子在不在的天賦條件（`talentCond`）是兩回事。
- 閘住這一格**全部**音效與語音：就緒、充能滿、出現、消失、層數增加、施放後。Lua 播的在觸發時過閘；光環格與增益 item 的
  引擎音效（`AddAuraSound`）在**對帳時**決定登不登記。
- 判斷用 `Catalog.TalentKnown`（`C_SpellBook.IsSpellKnown` 與 `IsPlayerSpell` 都問，天賦被動只有後者準；跟格子的天賦條件
  同一支）；讀不到＝成立（fail-open）。結果存快取（天賦 ID → 結果），`TRAIT_CONFIG_UPDATED`／`PLAYER_TALENT_UPDATE`／
  `SPELLS_CHANGED`／`ACTIVE_TALENT_GROUP_CHANGED`／換專精／進場時下一幀重算快取裡的每一個，觸發時只查快取；有變就重對帳一次
  （引擎音效的登記在戰鬥外才動得了，照舊排到脫戰）。
- 限制：就緒探針、充能滿監看表不看天賦（照建、照監看），只在要響的那一刻擋。

#### 噬滅的虛空化身：靠現有音效設定能做到哪裡（2026-10-06）

回答「裝了 VoidChimes 才有的那些聲音，MCDM 自己做得到嗎」：

| VoidChimes 的音效 | MCDM | 做法 |
|---|---|---|
| 化身開始／結束 | **可以，不用寫程式** | 為虛空化身的增益 1217607 建一個光環格（自訂項目 → 光環），在逐法術面板設「出現音效」「消失音效」（引擎播，戰鬥中照響；登記要在戰鬥外）。若 1217607 在暴雪的增益清單裡，直接設那一格的出現／消失音效也行。另一個做法：計時的門檻規則加一條「>= 0」＋音效，就是化身開始音效（見資源條「虛空化身計時＋崩陷之星計數」） |
| 每顆崩陷之星播音階的下一個音 | 不做 | 改用崩陷之星的門檻規則：「>= 5」「>= 8」各掛一個音就是里程碑提示 |
| 化身可以開了（碎片到門檻） | 不行 | 就緒音效吃冷卻探針，化身沒有冷卻、是碎片門檻閘。要的話下一版在碎片列的條件規則加「成立時播音效」（同一支 `S.PlayNamed`） |
| 虛空射線可用 | 化身中可以 | 化身中走冷卻 ⇒ 那一格的就緒音效；化身外是魔怒閘，不行 |
| 黑暗施放 | 不行 | 施放音效，不是就緒 |

### 小項：距離上色、自訂圖示、跟著游標、語音播報、長條火花（2026-10-03，P5）

五個互不相依的小功能。新欄位舊存檔都沒有＝行為不變（不遷移、`DB_VERSION` 不動）；唯一的例外是第一項：
自訂法術多了跟暴雪的格一樣的上色（要的就是這個）。

**自訂法術的超出距離／不可用上色**（`Modules/Custom.lua`）

- 暴雪的核心／輔助 item 本來就會做（`CooldownViewerCooldownItemMixin:RefreshIconColor`），自訂法術框補上同一套：
  超出距離 > 可用（白）> 資源不夠（藍）> 不可用（灰），純函式 `CU.ColorState`；`C_Spell.IsSpellUsable` 的兩個回傳過 `Plain`，讀不到當可用。
- 顏色讀暴雪的全域 `CooldownViewerConstants.ITEM_NOT_IN_RANGE_COLOR`／`ITEM_USABLE_COLOR`／`ITEM_NOT_ENOUGH_MANA_COLOR`／
  `ITEM_NOT_USABLE_COLOR`（`Blizzard_CooldownViewer/CooldownViewer.lua` 開頭，`CreateColor` 物件，`GetRGBA` pcall）；讀不到用同值常數
  （0.64/0.15/0.15、1/1/1、0.5/0.5/1、0.4/0.4/0.4），讀到一次就快取。上色是 `Icon:SetVertexColor`，狀態沒變不重寫。
- 距離：放上條時 `C_Spell.SpellHasRange(基底 id)` 為真 ⇒ `C_Spell.EnableSpellRangeCheck(id, true)`，收起來（`HideRec`）時關；
  **暴雪自己的 item 也在查同一個法術**（`rawget(item, "rangeCheckSpellID")`，只讀）時不關。`SPELL_RANGE_CHECK_UPDATE(spellID, inRange, checksRange)`
  （生成文件標 SynchronousEvent）一律延一幀，參數過 `Plain`：`checksRange == true and inRange == false` 才算超出距離（跟暴雪同一行）。
  起始狀態與換目標（`PLAYER_TARGET_CHANGED`，延一幀）問 `C_Spell.IsSpellInRange(id) == false`。
- 不給設定；未學會（問號）照舊白色＋灰階；物品／飾品欄不上色（暴雪對物品也不上）。

**自訂圖示**（`Core/Decorate.lua`、`Modules/Custom.lua`、`Options/SpellPopover.lua`）

- 逐法術覆寫 `customIcon`（貼圖檔案編號，正整數；`false`／壞值＝沒有），`SPELL_CONST = false`、`OVERRIDE_GROUP = "icon"`
  （條頁圖示節的「清除覆寫」會清掉它）。判讀 `Decorate.IconOverrideOf(id)`；顯示端一律 `ns.IconFor(barKey, id, info)`
  （條預覽、拖曳中的圖示、挑選器、逐法術面板標題）。`Catalog.Info` 不改。
- 自訂框：`Custom.Update` 設圖示時先看覆寫（未學會照舊問號、空的飾品欄照舊空格圖）。
- 暴雪 item：`Decorate.Apply` 當場 `Icon:SetTexture(覆寫)`（長條是 `item.Icon.Icon`），**第一次需要覆寫時**才在那張貼圖上
  後掛勾 `SetTexture`：暴雪每次 `RefreshSpellTexture` 換回去就蓋回來（遞迴防護旗標，跟 `desatGuard` 同一招）。
  沒有覆寫的格進掛勾第一件事就走；傳進來的貼圖參數不看（光環的圖可能是秘密值）。
  ⚠ `SetCooldownID` 會同步 `RefreshData`、**比我們的 `SetCooldownID` 後掛勾先跑**（`CooldownViewerItemData.lua` 的 `OnCooldownIDSet`）⇒
  掛勾裡用 item 現在的身分（`Viewers.ReadItemID`）對 `rec.iconFor`，不一樣＝覆寫是上一個法術的，清掉、交回 `Apply` 重判。
  拿掉覆寫時用目錄的圖示（明文）換回去，暴雪下一次刷新也會寫回它自己的。覆寫值進簽章（`Decorate.Signature`）。
- 逐法術面板「圖示」分頁（2026-10-24 從外觀分頁搬來）一列「自訂圖示」：「更換…」開輸入彈窗（圖示編號；或 Shift 點法術書／天賦／背包裡的法術或物品，取它的圖示——
  `Picker.WatchInput(popup, "icon")`，連結 → `C_Spell.GetSpellTexture`／`C_Item.GetItemIconByID`，明文正整數才收）＋「清除」；右鍵整列清。
- 不支援：光環格（引擎畫圖示，面板不顯示這一列）、固定格位的占位圖。

**群組跟著游標**（`Core/Cursor.lua`、`Core/Bars.lua`、`Options/Specs.lua`）

- 只有**自訂的圖示群組**，而且上面**沒有光環格、沒勾可點擊**（那兩種讓容器變保護框，戰鬥中不能移）。
  `bar.cursor = { enabled = false, x = 20, y = -20 }`（`IconBar` 預設；舊的自訂群組沒有這欄＝關）。資格是純函式 `Cursor.Eligible(bar, hasAuraSlot)`。
- 做法：`PlaceContainer` 對這種條不貼存檔位置，改貼 `TOPLEFT` 到游標（UIParent 座標＝`GetCursorPosition() / UIParent:GetEffectiveScale()`）＋位移；
  一顆共用的 driver 框的 `OnUpdate` 每幀照游標重貼（走 `ns.Write`，位置沒變不重貼）。**只在有這種條、而且那條的 alpha > 0**
  （`Visibility.Current`，不讀框）時掛 OnUpdate，否則卸掉；`Visibility.Apply` 與 `Bars` 每次套完結構都叫 `Cursor.Refresh` 重判。
  掛之前、以及戰鬥中每一幀先問 `ns.IsProtectedFrame(容器)`：是的話那條這一輪不動、記一筆 Diag（`[cursor]`）。
- 編輯模式中、設定視窗開著時回到存檔位置（不然拖不了、點擊層點不到）：`EditModeChanged`／`OptionsShown`／`OptionsHidden` 延一幀後
  對這種條 `Bars.ApplyStructure`。
- **排開與錨定**：`Bars` 給 `Layout.AnchorOf`／`StackTarget` 的設定表（`AnchorCfg`）把它當不存在 ⇒ 它自己不錨定、不參與排開，
  已經錨著它的條改用自己的位置；錨定下拉的候選也剔掉它（`Specs.AnchorGraphSig` 帶著它，開關一變別條的候選跟著重算）。
  判準是 `Cursor.Configured`（跟編輯模式無關），進出編輯模式時別條的排開不會變。
- 設定頁錨定節（自訂圖示群組才有）：勾選「跟著滑鼠游標」＋下一列灰字（條件不成立時勾選框停用、灰字換成原因，寫法同固定格位那一列）、
  「離游標的位移 X／Y」（沒開時停用）；開著時「錨定」摘要列（「設定」鈕 Disable、這條的錨定視窗開著就收掉）與「位置」停用（值不動）。
- `/mcdm debug` 有設定時多一行：`跟著游標：<條>（跟著／看不到，停／存檔位置）  OnUpdate 掛著／卸了  跑了 N 幀  保護框擋下 N 次`。
- ⚠ 已知限制：位移設成讓圖示蓋在游標正下方（例如 0／0）時，圖示的提示層會擋住游標底下的東西（滑過單位的提示出不來）；預設的 20／-20 不會。
  錨著它的條改用自己的位置——那個位置可能是很久以前存的。

**語音播報（文字轉語音）**（`Core/Sound.lua`、`Options/SpellPopover.lua`）

- 逐法術覆寫 `readySpeak`／`gainSpeak`／`loseSpeak`：`false`＝關、`true`＝念法術名、字串＝念那段字（頭尾空白不算，空字串也念法術名）；
  純函式 `Sound.Logic.SpeakText(v, 名字)`。`SPELL_CONST = false`、`OVERRIDE_GROUP = "sound"`（條頁「音效」節一起數、一起清）。
- 跟音效同一個觸發點（就緒探針的 `OnReady`、增益 item 出現／消失批次的 `FlushBatch`），同一個總開關、同一套讀取畫面靜音與 1.5 秒節流
  （節流 key 加 `speak:` 前綴，音效與語音互不擋）。只設語音也會建就緒探針（`WantsReady`）、也會排出現／消失批次。
- `C_VoiceChat.SpeakText(voiceID, text, rate, volume, overlap)`（12.x 生成文件：voiceID／rate／volume／overlap 是 NeverSecret、text ConditionalSecret、
  `AllowedWhenTainted`、沒標 HasRestrictions）；voiceID＝`C_TTSSettings.GetVoiceOptionID(Enum.TtsVoiceType.Standard)`，速率／音量用
  `C_TTSSettings.GetSpeechRate／GetSpeechVolume`（玩家在遊戲「文字轉語音」設定的值），讀不到用 0／100；overlap 給 false。全部 pcall。
  `C_VoiceChat.SpeakText` 不在 ⇒ 設定頁那幾列不顯示、觸發點什麼都不做。
- 光環格（引擎播音效）沒有 Lua 端的出現／消失訊號 ⇒ 不提供（面板不顯示）。
- 逐法術面板：每個音效列下面一列「語音播報」——勾選框＋輸入框（空白＝念法術名）＋「試聽」（不看總開關）；勾著才寫進覆寫，
  沒勾時輸入框只是記著字；最後一列灰字說明。右鍵整列清。

**長條火花**（`Core/Decorate.lua`、`Options/Preview.lua`）

- `bar.spark = false`（`LongBar` 的 `bar` 子表）。設定頁長條的版面節一個勾選「顯示火花」＋灰字。
- 以前 `ApplyBarLook` 一律把暴雪的 `b.Pip`（`UI-HUD-CoolDownManager-Bar-Pip`，暴雪自己錨在填充貼圖右緣、倒數中才 Show）設 alpha 0；
  改成照設定 0／1，顯示／隱藏照舊是暴雪管。預覽的假條自己畫一條（填充末端 2px 白線，`ownPip`，同一支 `ApplyBarLook` 管錨點與 alpha）。
- `bar` 整張表進條層簽章（`Decorate.Resolve` 的 `TSig(r.bar)`），改了當場重套。

### 以增益取代（`Core/Catalog.lua`、`Core/Bars.lua`、`Options/SpellPopover.lua`，2026-10-03，P7）

核心／輔助技能的一格，在某個增益生效期間改顯示那個增益（暴雪增益圖示列的 item：倒數、層數、發光都是它自己的），增益掉了換回技能。
例：「奧術強化」那一格在增益生效時顯示增益，結束後顯示技能冷卻；那個增益不再出現在增益圖示列。

- **資料**：逐法術覆寫 `spells[spec].overrides[A].replaceWith = B`。A＝核心／輔助的暴雪 cooldownID（自訂項目不開放），
  B＝增益圖示列的 cooldownID（增益長條的 item 是另一種框，不收）。`SPELL_CONST.replaceWith = false`、`OVERRIDE_GROUP.replaceWith = "replace"`
  （自成一組：條頁「清除外觀覆寫」不會清掉它，只有逐法術的右鍵／「還原此法術」會）。舊存檔沒有＝不取代。
- **成立條件**（`Catalog.Replacements()` → byA／byB，`ReplacedSet()`、`ReplaceTarget(A)`）：A 在某條檢視器的清單上（學會了）、沒被玩家移除、
  來源是核心或輔助；B 在增益圖示列的清單上（天賦沒點 ⇒ 不在 ⇒ 退回 A 本身，B 也不會被拿掉）；A、B 都沒被逐法術的天賦條件擋掉
  （`talentCond`：A 被擋就沒有那一格，B 不能跟著消失）；同一個 B 只給一個 A
  （設定頁擋；擋不住的舊資料取 cooldownID 小的，結果固定）。不成立時設定留著，條件回來自動生效。**不快取**：覆寫的寫入路徑很多，
  作廢點漏一個就是「改了沒反應」；現算只是走一遍這個專精的覆寫表。
- **清單**：成立的 B 從**每一條**的清單拿掉（`Catalog.Bar` 的 `Add`，被移除清單也不列）——它的位置就是 A 那一格。
  預覽、挑選器「已在暴雪冷卻管理器」那區都讀 `Catalog.Bar`，自然不列 B（跟真實條一致）。
- **放格**（`Bars` 的 `Relayout`）：A 的 entry 有成立的 B，而且 B 有框、沒被別條認領、在（`Bars.AuraPresent`，跟增益條判在不在同一個判準）
  而且 `IsVisible`（`SafeVisible`：整條增益檢視器被暴雪藏起來時不換，免得變成一格空的）、`Bars.ItemActive` **明文 true**
  （秘密／讀不到回 nil ＝ 沒生效；編輯模式下 `AuraPresent` 一律算在，但仍要真的生效才換）
  ⇒ 這一格放 B 的 item、`claimedBy[B] = 條`，A 的 item 不認領（Flush 結尾停放）；否則照舊放 A。判斷是純函式 `Catalog.ReplaceNow`。
  兩種情況格子數一樣，版面不變。**格位快取（`slotOf`）記的是實際放進去的 id**：暴雪排版後的同步放回（`Reapply`）才會把 B 放回 A 的格、
  把 A 停走，而不是反過來。
- **訊號**：B 生效／結束時暴雪叫 `OnActiveStateChanged`，`Viewers` 本來就掛著（`RequestSource("buffs")`）；`Catalog.GroupTargets`
  多算「有成立的取代指到這條檢視器的 A 所在的條」（`groupOf[A]` 指到的群組，否則來源是 A 那條檢視器的條）。
  B 已經頂在 A 的格上時，`RequestSource` 本來就會算到認領它的條。計畫寫的「Glow 的 `OnActiveStateChanged` 後掛勾再發一次」不需要：同一個掛勾點
  `Viewers` 已經發了（多發一次只是多標一次髒）。
- **外觀**：B 的 item 在 A 的條上照 A 那條的樣式畫（`Decorate.Apply(item, rec, 條)`）；增益的語意（生效發光、層數門檻、音效、
  不算冷卻狀態效果）照 B 自己（`rec.barKey` 仍是 buffs、逐法術覆寫查的是 B）。**按鍵文字不畫**：`rec.replacing`（`Relayout` 寫、停放時清）
  有值時 `Keybinds.Apply` 當成關。可點擊群組：B 是增益 ⇒ `Clickable.Resolve` 回 nil（那一格的鈕收起來），換回 A 再放回。
- **設定介面**：暴雪核心／輔助技能的逐法術面板「一般」分頁、所在條下面多一列「以增益取代」下拉：第一項「無」，其餘是這個專精增益圖示列的全部項目
  （`Catalog.SourceIDs("buffs")`：含被移除的、拉去別條的；圖示＋名字）。已經被別的技能（成立的取代）用掉的灰字標
  「（已用於 X）」、選了不寫（共用層的下拉沒有停用項目，`Options/SpellPopover.lua` 自己擋）；選了一個 B 時，別的技能上還掛著它、但那個技能
  現在不成立的舊值一併清掉。目前設的 B 不在清單上（天賦沒點）時照樣列出（灰字）。右鍵整列清掉。下一列灰字說明。改了重畫每一條的預覽。
- **預覽**：A 的格右下角畫一個 12×12、1px 黑邊的 B 圖示當記號（取代成立才畫）。
- `/mcdm debug` 每顆 item 那一行：被頂掉的 A 標「（被 B 取代）」、頂著的 B 標「（取代 A）」。
- ⚠ 已知限制：
  - 副本／首領戰中 `IsActive()` 讀不到（秘密值）的那幾段一律顯示 A——寧可看不到增益，也不要把技能藏掉。
  - B 結束到 A 換回來之間隔一輪排版（≤ 0.1 秒節流＋一幀）：那段時間那一格可能是暴雪剛藏起來的 B（空著）。
  - B 的 item 仍是增益檢視器的子框：它的 strata／框層級跟著增益圖示列，不是 A 那條。兩條 strata 設得不一樣時，那一格的疊層會跟旁邊不同。
  - 只有增益**圖示列**；增益長條的 item、自訂光環格不能當 B，自訂項目不能當 A。

### 格數上限＋溢出到別條（`Core/Overflow.lua`、`Core/Catalog.lua`、`Core/Bars.lua`、`Options/Specs.lua`、`Options/Preview.lua`，2026-10-04，F1）

圖示類的條可以設「最多 N 顆」；超出的照清單順序流到另一條圖示類的條（例：核心技能只留 8 顆，其餘接在輔助技能或某個自訂群組的尾端）。

- **資料**：條的 `layout.maxIcons = 0`（0 ＝ 不限；1～20）、`layout.overflowTo = false`（false 或另一條的 key），`IconBar` 預設表帶這兩欄。
  舊存檔沒有 ＝ 0／false ＝ 不限，不遷移、不動 `DB_VERSION`。只有圖示類的條讀（長條類也帶著，用不到）。
  刪掉一條群組時，指到它的 `overflowTo` 一併清成 false（群組 key 會被下一個新群組重用，`DB.DeleteBar`）。
- **成立條件**（`Overflow.Target`，不成立 ⇒ 整條照舊、**不截斷**）：自己是圖示類、`maxIcons > 0`；目標存在、不是自己、同為圖示類、
  而且自己 `maxIcons == 0`（不連鎖：接收條不能再溢出；兩條互指時兩邊都有上限 ⇒ 兩邊都不成立）。
- **截法**（`Overflow.Resolve(barKeys, baseOf, cfgOf, occ)`）：溢出的是清單順序最後的那幾顆。**佔一格的才算顆數**：
  `occ(key, id)` 由 `Bars.Occupancy(index)` 每輪 Flush 建好索引後交給 Catalog（`Catalog.SetOccupancy`），跟放格同一個判準——
  暴雪沒給框的不佔；增益類收合中不在的不佔（固定格位開著／被強制時佔，它是占位格）；自訂項目一律佔。不佔的留在來源條、不搬
  （它出現的那一輪重算，可能就換它溢出去）。接收條的清單 ＝ 自己的 ＋ 溢來的（接在尾端；多條溢到同一條時照左欄順序，每條內保留來源條的順序）。
- **清單**：`Catalog.Bar(key)` ＝ `Catalog.BarBase(key)`（原本的 `Bar`）套溢出；`withHidden`（設定頁）只回 base，預覽自己畫溢出。
  溢出結果每輪 Flush 算一次（`Catalog.Overflow()`，memo 鍵：`GetTime()` 戳記＋`Bars.flushes`＋`DB.overrideGen`＋`DB.customGen`＋`Catalog.buildGen`
  ＋佔位判斷的代號（Bars 每輪換一張索引表）＋設定檔表＋專精表）。上限與目標是條層設定：設定頁寫完一定 `ApplyEngine` → `RequestAll` → 下一輪 Flush。
  沒有任何一條成立時連 base 清單都不算（`Overflow.Pairs` 只看設定）。
- **放格**：`Bars.Relayout` 不改——它吃 `Catalog.Bar` 的結果，溢來的 item 由接收條認領（`claimedBy`／`rec.claimKey` 指到接收條），
  外觀照接收條（`Decorate.Apply(item, rec, 接收條)`），逐法術覆寫照它自己的 id（本來就不分條）。法術索引、按鍵文字、發光、層數門檻、音效都跟著 claimKey 走，不改。
  以增益取代：A 溢出去之後 B 照樣頂在 A 的格上（`Replacements` 看 `placed` 不看條）。
- **訊號**：`Catalog.GroupTargets` 多一段（排在取代那一段後面）：來源條受影響（它的 source 是這條檢視器、或已經算進去）⇒ 接收條也標髒。
  `Flush` 開頭再補一道：這一輪要排的來源條 ⇒ 接收條一起排（認領只放掉這一輪要排的條，不一起排會有一顆框兩邊都不認領）。
  RequestSource 的目標快取鍵是 `B.flushes`，這裡算出來的會進那張快取，沒有衝突。
- **光環格**：成立的來源條上有光環格 ⇒ 接收條的 `BarHasAuraSlot` 也回 true（保守：不管這一輪有沒有真的溢過來）——
  光環格的持有框是保護框，溢過去之後一樣不能在戰鬥中移，接收條要固定格位、不能跟著游標。
- **設定頁**（`Specs.Layout`，圖示類才有，排在「每列上限」下面）：「最多顆數」滑桿（0～20）＋灰字；「超出的放到」下拉（第一項「無」；
  候選＝其他圖示類、自己沒設上限的條；目前存的目標就算不成立也列出來）＋灰字（一般是「沒有選目標時不限制顆數」，存的目標不成立時換成原因）；
  自己沒設上限時下拉停用。被別條（有設上限的）指為接收條 ⇒「最多顆數」停用、灰字寫「這條正在接收 A 溢出的技能」。
  誰指到誰、誰有上限都進 `BarSignature`（`Specs.OverflowSig`；**自己的上限不進**：拖滑桿過 0 不能整張表單重建），所以候選與原因字建表單時算就準。
- **預覽**（`Catalog.OverflowStatic()`：每一格都算顆數，預覽本來就每格都畫）：來源條溢出去的格畫暗（0.35）＋右下角黃色「→」＋提示「溢出到：X」，
  照樣能拖（順序決定哪幾顆溢出）；接收條在「＋」前面補畫溢來的格（外觀照這條）＋同樣的記號＋提示「來自：A」，**不能拖**
  （順序屬於來源條：拖了跳彈窗，附「前往那條」切到來源條的頁面），左鍵照樣開逐法術面板（這條的 key）、中鍵移除（移除本來就不分條）。
  一邊改了，看得到的另一邊預覽跟著重畫（`Preview.Refresh` 多刷溢出的另一端）。
- `/mcdm debug`：每條印「溢出 → X（N 顆）」「接收 ← A（N 顆）」；設了上限卻不成立的印「上限 N 不成立（原因）：不限制顆數」。
- ⚠ 已知限制：
  - 增益圖示列沒開固定格位時，哪幾顆溢出跟著「現在有哪些增益」變：增益一上一下，最後幾顆可能在兩條之間換位置（每次都隔一輪排版）。
    設定頁預覽不分在不在，一律照清單順序畫（跟固定格位開著時一樣）。
  - 接收條不能再溢出，也不能自己設上限；一條可以同時接收好幾條。
  - 從 `Ayije_CDM` 匯入沒有對應：它沒有這兩個設定（「Max Icons／Overflow To」是另一支冷卻管理器插件的功能，它的設定不在匯入範圍）。

### 按鍵鏡射（`Core/Keybinds.lua`、`Core/Decorate.lua`、`Options/Specs.lua`、`Options/Preview.lua`，2026-10-04，F2）

按下某格技能的綁定鍵時，那一格亮一層白（跟動作條按鈕被按下的樣子一樣），放開就收。暴雪快捷列只認綁定鍵：滑鼠點動作條不經過這條路；
快捷列插件（ElvUI、Bartender4、Dominos）的按鈕另接一路（按鍵與滑鼠點都閃，見下）。

- **資料**：主題 `icon.pressFlash = false`、`icon.pressFlashAlpha = 0.35`（圖示節，走 `follow.icon` 繼承到條）。沒有逐法術欄位。
  舊存檔沒有 ＝ 合併預設值補成關，不遷移、不動 `DB_VERSION`。兩欄進 `Decorate.Resolve` 的條層簽章（`r.pressFlash`／`r.pressAlpha`）。
- **訊號**：綁定指令 `ACTIONBUTTON<n>`／`MULTIACTIONBAR<k>BUTTON<n>` 的本體就是叫四支全域函式（暴雪 `Bindings_Standard.xml`）：
  `ActionButtonDown(id)`／`ActionButtonUp(id)`（`Blizzard_ActionBar/Shared/ActionButton.lua`）、
  `MultiActionButtonDown(bar, id)`／`MultiActionButtonUp(bar, id)`（`MultiActionBars.lua`，bar 是框名）。
  `hooksecurefunc` 後掛勾（`ns.Guard`）：原函式先跑完，我們只在自己的貼圖上 Show／Hide。**第一次有條要用時才掛**（`K.SyncPress` 叫 `EnsureHooks`；掛了拆不掉），
  之後沒有任何一格登記時，掛勾第一行（`next(slotOwners) == nil`）就走。參數先過 Plain，秘密值忽略。
- **快捷列插件的按鈕**（2026-10-30，玩家回報「ElvUI 快捷列按鍵閃光沒用、原生快捷列正常」）：ElvUI、Bartender4、Dominos 都是 LibActionButton-1.0 系，
  綁定鍵走 `SetOverrideBindingClick(…, 按鈕名)` 直接點自己的按鈕，`ACTIONBUTTON<n>` 那些綁定指令根本不會跑 ⇒ 上面四支掛了也沒訊號。
  訊號改接按鈕本身：`EnsureHooks` 與 `RefreshAll`（函式庫可能比我們晚載入）掃 `LibStub.libs` 裡 major 以 `LibActionButton-1.0` 開頭的每個函式庫
  （各家 fork 的 major 不同），`GetAllButtons()` 現有的每顆 `HookScript("PostClick")`（`ns.Guard`）、`RegisterCallback("OnButtonCreated")` 接之後建的。
  PostClick 參數 (按鈕, 滑鼠鍵, down)；函式庫建按鈕時一律 `RegisterForClicks("AnyDown", "AnyUp")`，按下／放開各來一次，跟「按下時施放」無關。
  格號讀按鈕的 `_state_action`（函式庫自己記的「現在是哪一格」，翻頁／載具頁／變形頁都算進去，所以不用 `MainPage`／載具那幾個判斷）、
  `_state_type ~= "action"`（寵物條、自訂法術）不理，兩個都先過 Plain。按住的鍵記 `"lab:<按鈕名>"`。**按鈕上一個欄位都不寫**，掛過的記在自己的弱鍵表；
  `/mcdm debug` 多「快捷列插件按鈕 N 顆」。按鍵跟滑鼠點都經過 PostClick ⇒ 這類快捷列**滑鼠點也會閃**（設定頁灰字有寫）。
- **參數 → 格號**（純函式 `K.SlotFromButton(barName, id, mainPage)`）：主動作條 ＝ `(mainPage-1)*12+id`（`K.MainPage()`，含變形頁）；
  其餘照固定表 `K.PRESS_BAR_PAGE`（框名 → actionpage：左下 6、右下 5、右側 3、右側第二條 4、動作條 6／7／8 ＝ 13／14／15），跟按鍵文字的 `MULTI`
  （page → 指令前綴）是同一張對照，測試兩邊對釘。不認得的框名、id 不在 1–12 一律忽略。
  載具／控制條（`HasVehicleActionBar`／`HasOverrideActionBar`：暴雪那時把主動作條的鍵轉給 OverrideActionBar）時主動作條的鍵不閃；寵物對戰全部不閃。
- **格號 → 格子**：`K.slotOwners[slot] = { [rec] = true }`（弱鍵）。`K.Apply` 每次放格時先 `SyncPress`（**跟按鍵文字開關無關**，排在它的早退前面）：
  條層開著、不是長條類、不是增益圖示列（同按鍵文字的 `NoKeybind`）、不是以增益取代中的格 ⇒ 登記這格的**每一個**格號（`K.SlotsForSpell`：覆寫＋基礎法術的聯集；
  物品掃動作條；快取跟按鍵文字一起清）；否則撤銷。同一張清單（快取的同一張表）再 Apply 不重登。`RefreshAll`（綁定／動作條變了）換一張新表整張重建；
  `Invalidate`（自訂物品換了）有登記時排一次 `RefreshAll`。停放（`Glow.OnParked` → `K.OnParked`）撤銷並收掉閃光。
- **狀態機**：按下 ⇒ 該格號的每一格 `pressN + 1`、貼圖 Show；按住的那顆鍵（`"main:5"`／`"MultiBarLeft:3"`）記下它亮了哪幾格。放開 ⇒ 照按下時記的那幾格 `pressN - 1`，
  歸零才 Hide——按下後變形（頁變了）再放開一樣收得掉；同一格兩顆鍵同時按住，兩顆都放開才收。同一顆鍵漏了放開又按 ⇒ 先收上一次。
  **保險**：按下後 `C_Timer.After(2)`，那顆鍵還是同一次按下就收（放開事件漏掉時不會卡亮）。
- **畫法**（`K.PressTexture`，預覽格與真實格共用）：`rec.overlay` 底下一張 `WHITE8X8`（第一次閃才建，OVERLAY 第 1 層，墊在邊框與按鍵文字底下）、`SetAllPoints` overlay、
  `ADD`、`SetVertexColor(1,1,1, pressFlashAlpha)`。自訂法術／物品格同一套（overlay 也是我們的）；Masque 模式照常（貼圖不在 Masque 管的 regions 裡）。
  格子交給 Masque 時閃光跟著皮的形狀（2026-10-05，F）：從被套皮的 Icon 唯讀第一張遮罩（`Core/MasqueShape.lua` 的 `ReadShape`，跟光環格同一支），
  在 overlay 上自己建一張 MaskTexture（同一張貼圖、同一個矩形）掛到閃光上；依 Masque 的 Generation＋格子尺寸快取、換皮重建。
  沒交給 Masque（沒裝、米利模式、群組停用）第一個判斷就走、之前掛的遮罩拿掉；讀不到 ⇒ 方形。設定頁預覽格不交給 Masque ⇒ 照舊方形。
- **設定頁**：主題頁與條頁「圖示」節，「滑鼠移到圖示上顯示提示」那組下面：「按鍵閃光」勾選＋灰字＋「閃光透明度」滑桿（10%～80%，沒開時停用）。
  長條類的條與增益圖示列的條頁不出現這三列。效果預覽列多一顆「按鍵」：第一個技能格每 1.5 秒閃 0.15 秒、演示 6 秒（透明度照滑桿當下的值，沒勾也照樣演示）。
- `/mcdm debug`：「按鍵鏡射：掛勾 已掛／未掛、登記 N 格（M 顆）、按住 K、閃過 X 次」。
- ⚠ 已知限制：
  - 暴雪快捷列只認綁定路徑（滑鼠點不閃）；暴雪的「按下時施放」設定不影響（Down／Up 兩支都掛）。不是 LibActionButton 系的快捷列插件（自己寫按鈕的）不會閃。
  - 增益圖示列不做（使用者對按鍵文字的同一個決定：查到的鍵是觸發它的技能，只會誤導）。
  - 閃的是「這一格現在對應的動作條格」：主動作條翻到別頁時，只有那一頁的格子會閃。

### 增益長條：層數當填充、層數刻度、五段換色（`Core/StackGate.lua`、`Options/SpellPopover.lua`、`Options/StackColors.lua`、`Options/Preview.lua`，2026-10-04，F3）

暴雪的增益長條 item（增益長條、搬進長條群組的也算）逐法術三件，全部疊在「層數門檻」那一節的條身底下那一層。
自訂光環長條（AuraContainer）不做（同層數換色的限制）；單格增益圖示不適用，逐法術面板不出現這幾列。

| 功能 | 欄位（`overrides[id]`） |
|---|---|
| 層數當填充 | `stackBar = { max = N }`（1～99）：條身改畫 0～N 的層數，不畫時間 |
| 層數刻度 | `stackTicks = { at = { 1, 5, 8 } \| "all", max = N, color = rgba }`：第 k 層的位置一條 1px 直線；N 有層數當填充時用它的、沒有才用這裡的 `max`（沒給＝5）；顏色沒給＝黑 0.6 |
| 換色上限 | `StackGate.MAX_COLORS` 3 → 5（`stackColors` 形狀不變） |

兩欄登記 `SPELL_CONST`（`false`）、`OVERRIDE_GROUP = "stack"`；舊存檔沒有＝關，不遷移、`DB_VERSION` 不動。

- **疊法**（由下往上，全是我們自己的框、全在暴雪條身底下，條身＝frameLevel 511）：
  根框 `lv`＝條身 −（`MAX_COLORS`＋3）（底色＋原色填充）→ 填充條 `lv+1` → 第 k 段色塊 `lv+1+k` → 刻度框 `lv+2+MAX_COLORS`（＝條身 −1）→ 暴雪條身（名字、時間字）。
  三者（換色／層數當填充／刻度）任一成立 ⇒ 暴雪的填充與底色調透明（`SetVertexColor` 的 alpha 0）、底色由我們畫（`StackGate.HasLayers`）。
- **每一層錨在哪**：
  - 底色 → 暴雪條身（`item.Bar`，幾何是我們 `ApplyBarGeometry` 錨的明文）。
  - 原色填充（時間）→ 暴雪條的填充貼圖（只錨不讀）；**層數當填充時不畫**。
  - 填充條（層數當填充）→ `SetAllPoints` 暴雪條身；自己的 StatusBar，`SetMinMaxValues(0, N)`＋`SetValue(層數)`（秘密原樣餵，同閘的餵法與同一個 `SetAll`），
    材質／顏色照條的 `bar.texture`／`bar.color`。之後不讀它的值、幾何、alpha。
  - 換色色塊 → 層數當填充時錨在**填充條的填充貼圖**（蓋住層數那一截），否則錨暴雪的填充貼圖（時間那一截）。各段的閘與裁切框照舊。
  - 刻度線 → 暴雪條身左緣往右 `x`；`x ＝ 條身寬 × k/N`（`StackGate.TickX`），條身寬＝格寬 − 圖示（邊長＝格高）− 間距（`StackGate.BodyWidth`，
    圖示「無」時整格），**從排版給的 w／h 與 `bar.iconSide`／`iconGap` 算，不讀暴雪**；`x` 過 `Layout.Snap`、線寬 `Media.BorderInset(1)`（1 個實體像素）。
    只畫 1～N-1（第 N 層是右緣）；貼圖池化（`host.tickLines`），用不到的藏。
- 層數當填充時暴雪條的火花（`Pip`，跟著時間走）一起調透明，還原時照 `bar.spark`。
- **簽章**（`StackGate.Signature`）多：`stackBar` 的 N、刻度（位置／N／顏色）、條身底下那一層開著時的 `bar.iconSide`／`iconGap`／`spark`（條身寬、火花）。條寬變了（w 在簽章裡）重畫刻度。
- **純函式**：`ParseTicks(text, max)`（留白或 `all`＝`"all"`；逗號／全形逗號／空白分隔的整數，只收 1～max-1，去重排序；一個能用的都沒有回 nil）、
  `TicksText`、`BarMax`、`CleanTicks`、`TickPositions`、`TickX`、`BodyWidth`、`PreviewFill`、`HasLayers`。
- **設定頁**（逐法術面板「外觀」分頁、「層數換色（N）」按鈕下面，增益長條才有）：
  「層數當填充」勾選＋「層數上限」數字框（1～99，預設 5；沒勾時數字框記著要用的值）＋下一列灰字；
  「層數刻度」勾選＋位置輸入框（`1,5,8`；留白＝每一層；Enter／失焦提交，打的東西一個都不能用就還原）＋色票（沒勾時停用）；
  沒勾層數當填充時下一列多一個刻度自己的「層數上限」（勾了就共用上面那個，這列藏起來）；再下一列灰字。右鍵各列標籤整列清（`stackBar`／`stackTicks`）。
  「層數換色（N）」彈窗上限 5，說明字的上限改成 `%d`。
- **預覽**（設定頁條預覽的假長條，`StackGate.ApplyPreview`）：層數當填充 ⇒ 假條畫成 2/N（不跑時間，時間字照跑）；刻度照真實條的算法畫在假條上
  （假條的 ARTWORK 第 7 層：填充上面、字底下）。層數換色在預覽上照舊不畫。
- `/mcdm debug` 的層數門檻那行多「層數當填充 N 格」「刻度 N 格」。
- ⚠ 已知限制：
  - 無損刷新（`pandemic.bars`）期間暴雪的填充換成不透明的提醒色，蓋過層數填充與刻度（刻度在條身底下）；結束換回原色時 `Reconceal` 再調透明。
  - 層數當填充時光環不在 ⇒ 餵 0、條是空的；暴雪的時間字照舊（它是暴雪條身的字）。

### 層數門檻比較子（`Core/StackGate.lua`、`Options/SpellPopover.lua`，2026-10-04，F4）

層數**發光**多一個逐法術比較子：`stackGlowOp = ">=" | "<=" | "==" | ">" | "<"`（登記 `SPELL_CONST`＝`">="`、`OVERRIDE_GROUP = "stack"`）。
沒設／壞值＝`">="` ⇒ 舊存檔「到 N 以上」不變，不遷移、`DB_VERSION` 不動；設定頁挑 ≥ 時存 nil（跟舊存檔同形）。
層數**換色**（`stackColors`）維持「到 N 以上」，不吃比較子（五段色本來就是由低到高疊）。

- **原理（Lua 照樣不比較）**：一顆閘 `(a, b)` 餵層數之後，裁切框錨在填充貼圖上（**fill 邊**）＝層數 ≥ b 才露出；
  錨在「填充右緣到閘右緣」那一段（**rest 邊**：`TOPLEFT` → 填充貼圖的 `TOPRIGHT`、`BOTTOMRIGHT` → 閘的 `BOTTOMRIGHT`）＝層數 ≤ a 才露出。
  純函式 `StackGate.GateSpec(op, N)` 回由外到內的條件清單 `{ a, b, side }`，全部成立宿主才露出：

  | op | 條件（由外到內） |
  |---|---|
  | `>= N` | (N-1, N) fill |
  | `> N` | (N, N+1) fill |
  | `<= N` | (N, N+1) rest ＋ (0, 1) fill（≥1：光環不在／0 層時不亮） |
  | `< N` | (N-1, N) rest ＋ (0, 1) fill；N ≤ 1 永不成立 ⇒ 回 nil |
  | `== N` | (N-1, N) fill ＋ (N, N+1) rest |

- **巢狀的父子鏈與錨點**（全是我們的框）：
  - 第 1 層閘、第 1 層裁切框 → `rec.overlay` 的子框。
  - 第 2 層閘、第 2 層裁切框 → **第 1 層裁切框**的子框（被外層裁切）。
  - 宿主（MiliUIGlow 畫在它上面）→ 最內層裁切框的子框；用到的層數變了就 `SetParent` 過去（自己的框）。
  - 每一層的閘都錨在 `rec.overlay` 上、同一個外擴範圍（`Margin`，明文幾何）；裁切框照 side 錨在**自己那顆閘**（與它的填充貼圖）上，只錨不讀；
    宿主錨 overlay 中央、尺寸照排版。
  - 層框池化在 `rec.stackUI.glow.levels[k]`（最多 `MAX_GATES`＝2），父框固定；層數變少時多的藏起來、不再餵。
- **餵值**：`SetAll` 對用到的每一層閘餵同一個層數（秘密值原樣轉手，各自 pcall）。明文不生效（`PlainInactive`）照舊餵 0；
  秘密時 `≤`／`<` 靠 (0, 1) 那層閘擋掉光環不在的情況。
- **永不成立（`<` 配 1）**：`Config` 照樣有門檻（`cfg.glow`，生效發光照舊讓位）但 `cfg.gates` 是 nil ⇒ 閘全藏、發光不畫、掛勾不餵。
  設定頁把數字框標紅、下一列灰字「小於 1 層永遠不成立」。
- **簽章**進 op；`/mcdm debug` 的層數門檻那行多「比較子不是 ≥ 的 N 格」。
- **設定頁**（逐法術面板「發光」分頁「層數發光」那列）：原本的「≥」字換成比較子下拉（≥ ≤ = > <）＋數字框；沒勾時兩者都只記著，
  勾下去才一起寫；右鍵標籤整列清（門檻、比較子、樣式、顏色）。說明灰字改寫成涵蓋比較子的版本。
- **預覽**：`Glow.PreviewActive` 照舊（開了層數發光就照層數樣式常亮，不分比較子）。
- ⚠ 假設（待實機驗證）：rest 邊要成立，閘在最小值時填充貼圖必須是「寬 0、貼在左緣」（這樣它的 `TOPRIGHT` 就是閘的左緣、rest 是整條）；
  fill 邊本來就靠同一個行為。巢狀 `SetClipsChildren`（裁切框裡再一個裁切框）是否照常裁切也待驗。

### 增益不在時（三態）（`Core/Layout.lua`、`Core/Bars.lua`、`Core/DB.lua`、`Modules/Custom.lua`、`Options/Specs.lua`、`Options/SpellPopover.lua`，2026-10-06）

取代 F7 的「無增益時保留空位」（逐法術勾選）、條層的固定格位勾選與長條的「空位」下拉、光環格的 `e.placeholder`：
條層與逐法術同一個下拉、同三個值。

| 值 | 圖示類 | 長條類 | 排法 |
|---|---|---|---|
| `collapse` | 隱藏，後面的往前補 | 同左 | 不佔格、不認領 |
| `blank` | 隱藏，留空位 | 同左 | 佔一格、什麼都不畫（blank entry） |
| `dim` | 暗圖示佔位 | 空長條佔位 | 佔一格、畫占位 |
| （逐法術 `hidden`，另一個欄位） | 不畫，增益在不在都一樣 | 同左 | 不佔格、不認領、不畫占位；勾著時這一列停用（見「不顯示（只給其他插件讀取）」） |

- **資料**：條層 `layout.emptyMode`（預設 `collapse`）；逐法術覆寫 `emptyMode`（沒覆寫＝跟隨條；`OVERRIDE_GROUP = "slot"`，清外觀覆寫不清它）。
  不走 `SPELL_FALLBACK`：條層值還要過下一條，讀的人一律走 `Bars.EmptyMode(barKey, id)`／`Bars.BarEmptyMode(barKey)`。
- **光環格或可點擊的條**（forced）：格子戰鬥中不能動 ⇒ `collapse` 不成立。例外：**只有光環格**的條（`Catalog.BarAuraFlow` 成立）
  收合照選、走引擎補位（見「只有光環格的條：引擎補位」）；不成立時設定頁的原因照 `why` 換。條層存著 collapse ⇒ 圖示類退 `dim`、長條類照舊欄位
  `layout.emptyStyle`（`"bar"` ⇒ `dim`，其餘 `blank`；跟以前「強制固定格位」的畫面一樣，所以 v7 不刪它）。逐法術存著 collapse ⇒ **讀取時**當跟隨條
  （`Layout.SpellEmptyMode`）：光環格可以只在某個專精，條是整個設定檔共用的，改存檔會洗掉別的專精的設定。
- **暴雪的飾品增益格**（資料帶裝備欄位）跟隨條的 `dim` 時只留空位（2026-10-05 被動飾品回報）；逐法術自己選 `dim` 的照畫。
- **判準**（純函式）：`Layout.BarEmptyMode(stored, forced, isBars, legacyStyle)`、`Layout.SpellEmptyMode(override, barMode, forced)` → `mode, own`、
  `Layout.AuraSlot(shown, mode)` → `"item"`／`"placeholder"`／`"blank"`／nil。`Bars.Relayout` 放格、`Bars.Occupancy`（溢出顆數）、
  光環格的占位（`Custom.WantPlaceholder`：`dim` 才畫）共用。條層不收合（`barMode ~= "collapse"`）時「沒有物品時隱藏／被動飾品不顯示」留空格（`Layout.HiddenSlot` 的 fixed；只限「沒有物品」，被動飾品照樣讓位）。
- **設定頁**：條頁版面節一列下拉（增益圖示／增益長條／自訂群組），下一列灰字說明選中那一項；forced 時「往前補」灰掉（`|cff808080`、value `"locked"`，選了不寫）、
  灰字換成原因（黃）。逐法術小窗「一般」分頁：光環格與暴雪的增益同一列，第一項「跟隨「條名」（條的生效值）」；forced 時同樣灰掉、灰字補原因；右鍵標籤清。
- **遷移（v7）**：條層 `fixedSlots` true ⇒ 圖示類 `dim`／長條類照 `emptyStyle`；false ⇒ `collapse`；`fixedSlots` 刪掉。
  逐法術 `placeholder` true ⇒ 依那一招所在條（專精表 `order` 找得到的那條）同樣對照，找不到 ⇒ `dim`；`placeholder` 刪掉。
- **Ayije 匯入**：光環格 `placeholder = false` ⇒ 逐法術 `emptyMode = "blank"`。
- `/mcdm debug`：每條印條層生效值、是否 forced、逐法術設了幾格。

### 不顯示（只給其他插件讀取）（`Core/Catalog.lua`、`Core/Bars.lua`、`Core/DB.lua`、`Options/SpellPopover.lua`、`Options/Preview.lua`、`Api.lua`，2026-10-10）

玩家回報：有些增益要拉進暴雪冷卻管理器的追蹤清單，別的插件才讀得到（死騎「埋骨之所」：給語音插件讀骨盾層數），
但不想在畫面上看到它；以前只能開一個群組拖到畫面外。

| 欄位（`overrides[id]`） | 值 | 適用 |
|---|---|---|
| `hidden` | `true` ＝ 不顯示；沒覆寫＝`SPELL_CONST` 的 `false`（舊存檔行為不變，不遷移）；`OVERRIDE_GROUP = "slot"`（決定格子在不在，清外觀覆寫不清它） | 暴雪的增益圖示／增益長條**來源**的 item（搬進自訂群組的也算）。核心／輔助冷卻格、自訂項目（光環格、自訂法術／物品／飾品欄）沒有 |

- **判準**：`Catalog.CanHide(barKey, id)`（適用：數字 cooldownID、`SourceOf` 是增益兩條；看來源不看所在條）、
  `Catalog.HiddenOnly(barKey, id)`（適用＋逐法術明文 `true`）。設定頁與引擎共用。
- **引擎**（`Bars.Relayout`）：增益 item 判到 `HiddenOnly` ⇒ 不進 entries、不認領 ⇒ Flush 結尾的停放掃描照「收合的增益」那條路停走
  （畫面外、alpha 0；**不 Hide、不 SetParent、不寫暴雪欄位**）。不佔位、不畫占位（「增益不在時」選什麼都一樣）、
  `Bars.Occupancy` 回 false（不算溢出的顆數）。編輯模式一樣不放（`AuraPresent` 的編輯模式例外排在它後面）。
  暴雪排版後的同步放回（`Reapply`）沒有它的格位 ⇒ 照樣停著。
- **以增益取代的 B**：勾了不顯示的增益**不換過去**（A 照放自己）。玩家要它不在畫面上，換到 A 的格就違背了這一點；
  設定面的取代照樣成立（`Catalog.Replacements` 不看它），所以取消勾選就恢復替換，不必重設。
- **音效照響**：出現／消失是 item 自己的警示呼叫後掛勾（`Sound.HookItem` 掛在 item 上，掛勾本體只查我們的弱鍵表），
  層數增加的 `AddAuraSound` 登記列舉檢視器池子裡有身分的 item（`Sound.WantAuraSounds`）——兩條都不看放格、不看 `rec.parked`，
  停放中照樣響（`Tests/Sound_test.lua` 有釘）。發光、層數門檻、冷卻狀態等畫面效果沒有（沒放格就不會接上）。
- **設定頁**：逐法術小窗「一般」分頁最上面一列勾選框「不顯示（只給其他插件讀取）」＋下一列灰字（`CanHide` 成立才出現）；取消勾選＝清掉覆寫，
  右鍵標籤清。勾著時**文字／外觀／發光／自訂文字四個分頁鈕停用**（`Pop.HIDE_VISUAL_TABS`，停在那幾頁的跳回一般）、
  一般分頁的「增益不在時」下拉停用；所在條、天賦條件、音效分頁照常（helper 都掛在 `Pop` 上：`Build` 的 upvalue 一度貼 60 上限，2026-10-18 切檔後 56）。
- **預覽**：照樣列（點得到才取消得了），畫暗（0.35，同其他暗格）＋**左上角**「眼睛劃一撇」（`Media/hidden.png`，
  同範圍記號的框：10×10 黑底、內縮 1px、8×8 圖案、染灰白；右上角是範圍記號）＋提示一行。圖是
  `.claude/skills/miliui-cdm-scope-icons` 的腳本畫的（直接畫在 8×8 格子上，超取樣縮到 8px 會糊成棋盤格）。
- `/mcdm debug`：一行列出這一輪因不顯示被停放的格（`Bars.HiddenOnly(key)`）。
- **限制**：前提是停放中的 item 暴雪仍持續更新（層數／持續時間）——別的插件讀的就是它；沒有暴雪 item 的（不在暴雪清單上）勾了也沒東西可讀。

### 長條：漸層填充（`Core/Decorate.lua`、`Core/StackGate.lua`、`Core/Glow.lua`、`Modules/Custom.lua`、`Options/Specs.lua`，2026-10-04，F8a）

條層 `bar.gradient = false | { color2 = rgba, dir = "H" | "V" }`（`LongBar` 預設 `false`；舊存檔沒有＝單色，不遷移、`DB_VERSION` 不動）。

- **上色的唯一出口** `Decorate.PaintFill(tex, bar, solid)`：開著 ⇒ 填充貼圖 `SetGradient(HORIZONTAL|VERTICAL, CreateColor(bar.color), CreateColor(color2))`，
  起點（橫的左、直的下）＝條色、終點＝`color2`；關／`solid`（無損刷新的提醒色）⇒ 單色。漸層跨的是**已填的那一截**（貼圖被拉伸到填充寬）。
  `SetVertexColor` 與 `SetGradient` 是共用頂點色還是相乘沒查證 ⇒ 兩種模型都對的呼叫順序：開漸層先 `SetVertexColor` 白再 `SetGradient`；
  畫過漸層的貼圖要回單色時先 `SetGradient` 白→白再 `SetVertexColor`（畫過的記在弱鍵表，不寫貼圖欄位）。
- 走這支的地方：`ApplyBarLook`（暴雪增益長條、自訂長條框、設定頁預覽假條、增益長條的空長條占位全是它）、無損刷新的上色／還原（`Glow.ApplyPandemic`）、
  StackGate 自己畫的原色填充與層數填充條、停放還原（`Restore`）、充能分段的計數條與進度條（F8b）。層數換色的色塊維持單色（門檻色）。
- 自訂光環長條（AuraContainer）：顏色物件在 `AuraStyle`（容器建立前）建好、依「方向＋兩色」快取，`initializeFrame` 裡只 `SetGradient` 查表；進容器簽章。
- 簽章：條層簽章 `TSig(r.bar)` 已整張進；StackGate 的層簽章多 `Decorate.GradientSig`。純函式 `CleanGradient`／`GradientSig`（`Tests/Extras_test.lua` 第 13 節）。
- 設定頁（長條的「版面」節，條色／底色下面）：「漸層」勾選（勾下去給方向橫、終點色＝條色往白混一半）＋「漸層方向」下拉＋「漸層終點顏色」色票（沒勾停用、右鍵不單獨重設）＋下一列灰字。

### 長條：充能分段＋分隔線（`Modules/Custom.lua`、`Core/StackGate.lua`、`Options/Specs.lua`，2026-10-04，F8b）

條層 `bar.chargeSegments = false`、`bar.chargeLineColor = rgba(0, 0, 0, 0.6)`。只對**自訂法術**的長條框（`NewBarFrame`）、`rec.isCharge`；暴雪的增益長條沒有充能，不適用。

- **框**（全是 `.Bar` 的子框，第一次需要才建、池化在 `.Bar.Seg`；`.Bar` 開 `SetClipsChildren(true)`）：
  - 計數條（level ＋1）→ `SetAllPoints(.Bar)`；`SetMinMaxValues(0, maxCharges)`＋`SetValue(現有充能)`（秘密原樣餵）。之後不讀它的值／幾何／alpha。
  - 進度條（＋2）→ 兩點錨在**計數條的填充貼圖**右緣（`TOPLEFT`→`TOPRIGHT`、`BOTTOMLEFT`→`BOTTOMRIGHT`；直向：`BOTTOMLEFT/RIGHT`→填充頂緣），
    寬＝條身長／max（直向是高）；`SetTimerDuration(回充物件, nil, ElapsedTime)`。充能滿時它在條外、被條身裁掉；沒有物件 ⇒ 餵零長度物件，被拒退回 `SetValue(0)`。只錨不讀。
  - 分隔線框（＋3）→ `SetAllPoints(.Bar)`；`StackGate.DrawTicks(框, .Bar, 條身長, { n = max, at = "all", color })`，線錨 `.Bar`（明文幾何）。
  - 字框（＋4）→ `SetAllPoints(.Bar)`；名字與火花在分段時 `SetParent` 到這裡（子框永遠蓋過父框的字），關掉時搬回 `.Bar`；秒數 Cooldown 的層級也墊到 ＋4。
  - 火花跟進度條的填充末端（`.Bar.pipAnchor`，`ApplyBarLook` 照它錨）。
- `.Bar` 自己的填充（舊行為的回充那一條）在分段時用貼圖的 `SetAlpha(0)` 藏（不是頂點色），每次更新照設；秒數照舊吃回充物件。
- **上限**：`C_Spell.GetSpellCharges(id).maxCharges` 過 `Plain`，明文時記 `rec.maxCharges`；戰鬥中秘密時沿用最後一次明文的（同 `rec.isCharge` 的做法）。
  從沒讀到明文 ⇒ 不分段、退回舊行為，`Diag.Note("chargeseg", …)`（每筆一次）＋`/mcdm debug` 的「充能分段」行（分段中幾條、退回幾次、最近原因）。
- 純函式 `SegmentMode(on, isCharge, max)`（回段數或 nil＋原因 off／notcharge／unknown）、`SegmentGeometry(len, max)`（`Tests/Custom_test.lua` 第 11、12 節）。
- 設定頁（「版面」節，圖示間距下面）：「充能分段」勾選＋「分隔線顏色」色票（沒勾停用）＋下一列灰字。
- ⚠ 限制：設定頁預覽的假長條不畫分段（預覽格沒有真的充能）。分隔線色票在舊存檔第一次打開時顯示的是色票自己的預設色（欄位還沒存）。

### 長條：垂直（`Core/Layout.lua`、`Core/Bars.lua`、`Core/Decorate.lua`、`Core/Text.lua`、`Core/StackGate.lua`、`Modules/Custom.lua`、`EditMode/Frames.lua`、`Options/Preview.lua`、`Options/Specs.lua`，2026-10-04，F8c）

條層 `bar.vertical = false`。開了整條直立：填充由下往上、條並排。

- **格子尺寸**：「寬」仍是條長、「高」仍是粗細，`Layout.BarCellSize` 轉 90 度（格子 w＝粗細、h＝條長）；`Bars.BarSize`、預覽的 `Sizing`、編輯模式的 `CellSize` 同一套。
  寬 0 照舊＝核心技能第一列的寬（直向時就是那麼高）。
- **排版**（`Layout.Compute(kind = "bars")`，`layout.vertical`）：等於直向圖示 maxPerRow 1——grow 用直向那組（`DOWN|UP` ＝ 貼頂／貼底、`RIGHT|LEFT` ＝ 往右／往左排），
  錨點 `TOPLEFT`…；存的是橫向長條的值（`CENTER_DOWN／UP`）⇒ 縱向那半當伸展、往右排（`Layout.VerticalBarGrow`）。反過來橫向長條吃到直向的值 ⇒ 伸展那半當縱向。
  兩套值互通，切換垂直不改存檔；設定頁的「成長方向」下拉依目前方向列那一套、顯示時換算。
- **幾何**（`ApplyBarGeometry` 的直向分支，`g = { h, w, side, gap, vertical }`）：條身 `SetOrientation("VERTICAL")`（切回橫向設回 `HORIZONTAL`）；圖示 w×w，
  `iconSide` 的 LEFT／RIGHT 當上／下（設定頁的字換成「上／下」）；暴雪條的火花（暴雪只在 OnLoad 錨一次）改錨填充頂緣、轉 90 度，切回橫向照暴雪原本的錨回去
  （動過的記在弱鍵表）。自訂長條框的火花（`ownPip`）在 `ApplyBarLook` 改成頂緣一條橫線。Masque 的圖示尺寸跟著換成 w。
- **字**：名字不畫（FontString 不能轉；暴雪的名字只調 alpha）；秒數疊在條身內頂端（`TOP, 0, -4`、置中；自訂框的 `.Bar.Timer` 同）；層數照舊在圖示右下
  （⚠ 跟 plan 寫的「疊在條內」不同：暴雪條的層數字是圖示框的字，條身層級比圖示高，搬過去會被填充蓋住）。
- **StackGate**：層數填充條 `SetOrientation` 跟著、刻度改水平線（`DrawTicks(…, vertical)`：離底緣 y＝條身長 × k/N）、`BodyWidth(w, h, side, gap, vertical)`；層簽章進 vertical。
  原色填充與換色色塊錨在填充貼圖上，自動跟著方向。漸層方向（H／V）語意不變、照貼圖座標。
- **自訂光環長條**（AuraContainer）：`AuraStyle` 多 `vert`／`isz`（進簽章），`InitAuraBarButton` 照直向排圖示／條身／火花／秒數、不建名字；長條占位同。
- 設定頁：「高度」下面「垂直」勾選（重建表單）＋下一列灰字（寬＝長、高＝粗、不顯示名字、時間在頂端）；直向時「顯示名字」「名字字型」「名字字級」停用（原因寫在那句灰字）。
- 純函式測試：`Tests/Layout_test.lua`（直向長條排版、grow 互通、`BarCellSize`）、`Tests/StackGate_test.lua`（直向條身長、水平刻度、填充條方向）、
  `Tests/Extras_test.lua` 第 14 節（直向幾何、暴雪火花轉向與還原）。

### 長條：反向填充、顯示名字開關（2026-10-07，玩家要求）

- `bar.reverseFill`（預設 false，舊存檔沒有 ＝ false）：橫向從右往左、直向從上往下。一律 `StatusBar:SetReverseFill(true/false)`（每次兩種值都寫，關掉才回得去），**值不碰**。
- 跟著反向的地方：`D.ApplyBarGeometry`（`g.reverse`；暴雪增益長條、自訂法術長條、設定頁預覽同一支）、暴雪火花 `OrientBlizzPip`（錨填充左緣／直向底緣，弱鍵表記著）、
  自己的火花 `D.AnchorFillPip`（`Modules/Custom.lua` 留一份 `AnchorPip`，測試環境沒有 Decorate）、層數當填充的填充條＋刻度（`SG.DrawTicks` 的 `reverse`：從右緣／頂緣量）、
  充能分段（計數條＋進度條都反向、進度條改接填充左緣／底緣 `CU.SegProgAnchor`、分隔線反向）、光環長條（`st.rev` 進簽章）。
  光環長條的占位只有底色沒有填充，不用動。名字／秒數位置不動。
- 漸層：起點色跟著**填充起點**（`D.GradientFlip`：反向而且漸層沿填充那一軸——橫條的 H、直條的 V——時兩色對調；跨粗細那一軸不動）。
- 「顯示名字」（`bar.showName`）：條頁「文字」分頁最後的「長條文字」小節第一列（排在跟隨遮罩外，文字跟隨主題時照樣能改）；名字關掉或直向時名字字型／字級停用。
- 待實機驗證：暴雪增益長條 `SetReverseFill` 之後暴雪的倒數照常、火花位置；充能分段反向時回充那一段的位置；漸層對調的觀感。

### 長條：逐法術的圖示位置（`Core/DB.lua`、`Core/Decorate.lua`、`Core/StackGate.lua`、`Modules/Custom.lua`、`Options/SpellPopover_Tabs.lua`，2026-10-24，玩家要求）

- **條層／主題的欄位搬家（DB v14，同一天第二版，使用者要條頁「圖示」分頁與主題頁都有）**：原本是條自己的 `bar.iconSide`（條頁「版面」分頁），
  改成主題「圖示」節的 `icon.barIconSide`（預設 `"LEFT"`）：條頁「圖示」分頁第一列（勾「跟隨全域主題」就是主題的值）、主題頁同一列
  （灰字寫明只有長條類的條用、直向左＝上右＝下）；圖示類的條不出這一列（`BO`）。直向的條字換成上／下（`SIDE_ITEMS_V`）。
  `MIGRATIONS[14]`：每一條的 `bar.iconSide` 搬到 `bars[k].icon.barIconSide`，**不是 LEFT 的條把 `follow.icon` 關掉**——關掉跟隨的當下
  什麼都不會變（沒存的欄位照退主題），畫面跟遷移前一樣；LEFT 的條照跟主題。舊欄位拿掉；壞值丟掉。`Import` 寫的也是條自己的值＋關跟隨。
- 覆寫欄位 `barIconSide`：`"LEFT"`／`"RIGHT"`／`"NONE"`（直向的條 LEFT ＝ 上、RIGHT ＝ 下，跟主題同一個語意）；
  nil ＝ 跟隨條。`SPELL_FALLBACK` 指回 `icon.barIconSide`（`SpellFallbackSource` 照 `follow.icon` 回 theme／bar），`OVERRIDE_GROUP` 歸 `"icon"`
  （條頁「清除圖示覆寫」一起清）。
- **生效值只有一個出口 `ns.BarIconSide(barKey, id)`**（`Core/DB.lua`）：覆寫 → 條層（主題 → 條自己的）→ `LEFT`，壞值一路退。讀的人：
  `Decorate.SpellStyle.barIconSide`（→ `Apply`／`ApplyPreview` 的 `barGeometry.side`，進 `Signature`；條層值也進 `Resolve.sig`）、
  `StackGate.Config` 的 `cfg.iconSide`（條身寬扣圖示：刻度、層數當填充；進層簽章）、`Custom.SyncSeg` 的充能分段長度、
  `Custom_Aura.AuraStyle` 的光環長條（`st.side`）。`NONE` 的畫法照原本那一套
  （`ApplyBarGeometry` 熄圖示、條身佔整格；層數字跟著藏，`Text.ApplyBar` 讀 `rec.barGeometry.side`）。
- 小窗新分頁「圖示」（排在外觀後面；勾了「不顯示」一起停用）：「圖示位置」下拉——第一項「跟隨『條名』（條現在的值）」＝清掉覆寫，
  其餘左／右／無（直向的條顯示上／下／無），選項每次 Refresh 重列；下一列灰字；右鍵標籤清。「自訂圖示」那一列從外觀分頁搬到這裡。

### 增益圖示：逐法術隱藏圖示（`Core/DB.lua`、`Core/Decorate.lua`、`Options/SpellPopover.lua`，2026-10-24，玩家要求）

- 覆寫欄位 `hideIcon`（`SPELL_CONST` false，沒有條層對應；`OVERRIDE_GROUP` 歸 `"icon"`）。只對**暴雪的增益圖示**生效
  （`Apply` 的圖示分支：不是長條、不是圓環、不是自訂框、`AURA_KIND[rec.barKey]`；長條用「圖示位置：無」、光環格的圖示是引擎畫的）。
- 藏的東西：圖示貼圖 `item.Icon` alpha 0（暴雪不碰這個 alpha ⇒ `rec.iconHidden` 記著，取消時與 `D.ClearShape`（還給暴雪）還回 1）、
  四條邊框（`LayoutBorder(nil)`）、形狀與陰影（`ApplyShape` 的 shape／shadow 當 nil）、轉圈（`rec.style.swipe` 全透明＋
  `drawEdge` false：`AfterCooldown` 每次刷新照這包蓋回去，所以暴雪重寫轉圈色也擋得住）。不交給 Masque（皮的外框會留一圈）。
  留下的：倒數時間、層數、自訂文字、發光。進 `Signature`。預覽格（`ApplyPreview`，`cell.aura`）同一套。
- 小窗「圖示」分頁第一列「隱藏圖示」勾選框＋灰字（`Pop.HideIconWhen`：kind nil、增益類、條不是長條也不是圓環）。
- **2026-12-07 放寬到暴雪的冷卻格**（玩家要求：只看 CD／持續時間的數字）：`Apply` 拿掉 `AURA_KIND` 那個條件、`Pop.HideIconWhen`
  只看 kind nil＋條不是長條／圓環；預覽格拿掉 `cell.aura`。冷卻格多藏三樣：增益那一段的轉圈背景色（`rec.style.durSwipe` 清掉，
  所以透明那一包要在兩段顏色都決定**之後**才寫）、回充的邊緣（`ApplyChargeLook` 的邊緣本來就跟 `drawEdge` 取交集）、
  轉好那一下的方形閃光（`DimReadyFlash`）。
- **同日再放寬到自訂框**（自訂法術／物品／飾品欄／內建冷卻；光環格除外，圖示是引擎畫的）：`Apply` 的條件改成
  `not (rec.custom and rec.kind == "aura")`、`Pop.HideIconWhen` 只擋 kind `"aura"`、預覽格擋 `cell.custom and cell.aura`。
  自訂法術的回充是另一顆 `.ChargeCooldown`：`rec.style.hideIcon` 旗標讓 `Custom.ApplyChargeLook` 把邊緣收掉
  （轉圈色跟 `rec.style.swipe` 走，本來就透明）。

### 長條：逐法術的名字覆寫（2026-10-07，玩家要求）

- 條頁「長條文字」小節的名字三項（顯示名字、名字字型、名字字級）逐法術可蓋；時間字型／字級本來就逐法術（倒數那一段的
  `cooldownTextFont`／`cooldownTextSize`，長條的格底是 `bar.timeFont`／`timeSize`，`Text.SpellText` 的 `"barTime"`）。
- 覆寫欄位：`barShowName`（**三態**：nil 跟隨條的 `bar.showName`／true 這一招顯示／false 這一招不顯示——條關著也能只開一招，反之亦然）、
  `barNameFont`、`barNameSize`。`SPELL_FALLBACK` 指回 `bar.showName`／`bar.nameFont`／`bar.nameSize`，`OVERRIDE_GROUP` 歸 `"text"`
  （條頁文字分頁的「清除覆寫」一起清）。`bar.*` 不在 THEMED 裡 ⇒ `DB.SpellFallbackSource` 對沒登記在 THEMED 的路徑回 `"bar"`（小窗灰字「（跟隨『條名』）」）。
- 合併只在 `Text.SpellText(barKey, id, "barName")`：底是條的名字三項，合併後 `t.show` 是生效的開關（第二個回傳值 hide ＝ not t.show）；
  三個欄位進 `SIG_FIELDS`（`OverrideSig` → Decorate 簽章、改了就重套）。
- 畫的地方：`Text.ApplyBar`（暴雪增益長條、自訂法術／物品長條、設定頁預覽的長條格；`SpellStyle.barName`）、
  自訂光環長條（`Custom.AuraStyle` 解進 `st.showName／nameFont／nameSize`、進簽章 ⇒ 換容器，戰鬥中等脫戰）、
  光環長條的占位（`UpdateBarPlaceholder`，照這一格的 id 合併）。**直向長條一律不畫名字**（各處的 vertical 閘照舊）。
  名字右緣留的三個字寬改用這一格生效的秒數字級（以前讀條層的 `timeSize`，跟光環長條一致）。
- 小窗「文字」分頁：長條上的格（橫向）最上面一節「名字」——「顯示名字」勾選框（沒覆寫時勾選照條的值、灰字講跟隨誰；右鍵標籤回跟隨）、
  字型、字級（6～30）；接著的倒數那一節在長條上的格標題改「時間」、隱藏改「隱藏時間」（同一個 `hideCooldownText`）。

### 長條：暴雪樣式（`Core/Decorate.lua`、`Core/StackGate.lua`、`Core/Glow.lua`、`Core/DB.lua`、`Modules/Custom.lua`、`Options/Specs.lua`，2026-10-09）

長條類的條（增益長條＋長條群組）多一個「外觀：米利樣式／暴雪樣式」（`bar.look`），選暴雪時畫成暴雪冷卻管理器原生長條的長相。
實作計畫在 `~/.claude/plans/miliui-cdm-blizzard-bar-look.md`。圖示類的條、圓環、資源條、施法條、天空騎術不動。

- 依據：Gethe/wow-ui-source `Blizzard_CooldownViewer/CooldownViewer.xml` 的 `CooldownViewerBuffBarItemTemplate`（item 220×30）——
  圖示 30×30＋圓角遮罩 `UI-HUD-CoolDownManager-Mask`＋外框圖 `UI-HUD-CoolDownManager-IconOverlay`（凸出 6／5）、條身高 19 垂直置中、
  填充 `UI-HUD-CoolDownManager-Bar`（頂點色 1, 0.5, 0.25）、底 `UI-HUD-CoolDownManager-Bar-BG`（TOPLEFT −2,2／BOTTOMRIGHT 4,−7，右下凸出＝陰影）、
  火花 `UI-HUD-CoolDownManager-Bar-Pip`（圖集原尺寸）、沒有邊框。暴雪的 Lua 執行期不碰填充材質／顏色／底，寫一次就留得住。
- 尺寸以格高 30 為基準等比（`D.BlizzBarMetrics(h)` → thick／底的四個偏移／外框圖凸出量／火花倍率，像素對齊走 `Layout.Snap`）；
  圖示與條身的間距照 `bar.iconGap`（不硬寫 2）；圖示位置左／右／無都照常。文字照我們的文字設定（不改成 NumberFontNormal）。
- 欄位：`bar.look`（`"miliui"` 預設｜`"blizzard"`）、`bar.blizzardColor`（暴雪樣式的填充色，預設原生橘 1, 0.5, 0.25）。舊存檔沒有 ＝ 米利，
  **不遷移、不 bump DB_VERSION**。兩個顏色分開存：切回米利時 `bar.color` 的藍色還在。
- 生效值只問 `D.BarLook(bar)`：存了暴雪而且**不是直向**才是暴雪（底的圖集是橫的、陰影在右下）；直向＋暴雪存著照米利畫。
  填充色只問 `D.BarFillStyle(bar)`（米利＝條設定本身的單色／漸層、暴雪＝`{ color = blizzardColor }`，沒有漸層）——
  ApplyBarLook、無損刷新還原（`Core/Glow.lua`）、層數那一層（`Core/StackGate.lua`）、充能分段都走它。
- `StatusBar:SetStatusBarTexture` 收圖集名（暴雪自己的 `UnitFrame.lua` 就是 `manaBar:SetStatusBarTexture(info.atlas)`；API 文件參數型別 `TextureAsset`）
  ⇒ 填充直接傳圖集名（`D.BarFillTexture`）。一般貼圖（底、自己的火花、層數那一層的色塊）走 `SetAtlas`；換回米利時 `SetTexture(WHITE)`＋`SetTexCoord(0,1,0,1)`。
- 來回切換不重載，每樣東西怎麼回去：
  - 填充：`SetStatusBarTexture` 每次寫（圖集名／LSM 路徑），`PaintFill` 每次寫（暴雪沒漸層 ⇒ 畫過的漸層先洗成白→白）。
  - 底：`D.PaintBarBG` 每次整套寫（清錨點 → 暴雪＝圖集＋等比偏移／米利＝貼滿條身＋白底＋全幅 texcoord → 頂點色）。
  - 火花：自己的（ownPip）暴雪＝火花圖集、等比尺寸、CENTER 錨填充移動的那一端；米利＝`SetTexture(WHITE)`＋2px 線（`D.AnchorFillPip`）。
    錨法照現在的長相（弱鍵表 `blizzOwnPip`、`D.AnchorOwnPip`；充能分段搬火花也走它）。暴雪條的 Pip 暴雪樣式時 `SetAtlas(…, true)` 後照倍率縮，
    切回米利 `SetAtlas(…, true)` 回原尺寸（只對縮過的，弱鍵表 `scaledPip`）。
  - 遮罩與外框圖：`D.SetBlizzIconArt(item, rec, on, h)`，冪等。暴雪 item 第一次拔下來的模板遮罩記在**我們的弱鍵表**（`maskOf[tex]`，不寫暴雪框欄位），
    暴雪樣式時 `AddMaskTexture` 裝回去（已在就不重加）、外框圖 alpha 1＋等比重錨；米利時照 StripBlizzard 拔。`rec.stripped` 的語意改成「目前是拔掉的狀態」。
    我們自己的框（自訂長條、設定頁預覽格、增益長條的占位）懶建一顆遮罩＋一張外框圖（弱鍵表 `ownArt`），米利時遮罩拿掉、外框圖藏。
  - Masque 優先：這條的圖示交給 Masque 而且 Sync 成功 ⇒ 圖示照 Masque（交出去之前先拔，免得之後連 Masque 的遮罩一起拔），條身照暴雪樣式；
    交不出去（戰鬥中、群組停用）再照暴雪樣式裝回去。外觀切換不影響 Masque 的登入快照。
  - 邊框：暴雪樣式兩圈（圖示、條身）都不畫；排法記在 `rec.hiddenEdges = { icon, bar }`，無損刷新期間照那個排法亮（跟 Masque 的 `rec.msqEdge` 同一套，
    `D.RecolorBorder`／`D.RestoreBorder`）。切回米利時 `rec.hiddenEdges = nil`、`LayoutBorder` 照常畫。
  - 層數那一層（StackGate）：底走 `D.PaintBarBG`（暴雪的底圖集）、填充／色塊換圖集、填充色 blizzardColor；暴雪的 BarBG 調透明、還原時回白（不被寫成 bgColor）。
    外觀與 blizzardColor 進層簽章 ⇒ 切換時整層重建。
- 光環長條（`Custom.InitAuraBarButton`）：`st.blizz` 解進簽章（換容器），新條照同一組圖集與等比尺寸畫、圖示套遮罩、外框圖疊在 ov 上、不畫邊框。
  光環長條的占位（`UpdateBarPlaceholder`）：空條畫成暴雪的底圖集＋細條身；占位的暗圖示**不套遮罩**（看不出圓角）。
- 設定頁（版面分頁，「材質」前面）：「外觀」下拉（米利樣式／暴雪樣式，重建表單）＋灰字一句「暴雪樣式只能用在橫向的長條」。直向開著時「外觀」停用；
  生效是暴雪時「垂直」停用（看生效值，舊存檔直向＋暴雪兩個都存著時「垂直」照樣能關，不互鎖）。暴雪時「材質」「底色」「漸層」三列停用、
  「條色」那一列改讀寫 `bar.blizzardColor`（舊的自訂群組沒有這欄，第一次讀時補預設橘色）；圖示那一節的邊框材質／粗細／顏色在條頁上停用。
  火花、反向填充、圖示位置／間距、充能分段照常。
- 純函式測試：`Tests/Extras_test.lua` 第 21 節（BarLook、BlizzBarMetrics、BarFillStyle／BarFillTexture／BarBGColor、暴雪幾何、ApplyBarLook 來回切換、
  遮罩與外框圖、邊框藏與亮）、`Tests/StackGate_test.lua`（外觀進簽章、層的底與填充、停放還原）、`Tests/Custom_test.lua`（光環長條的 st 與新條）。

### 圓環顯示（`Core/Layout.lua`、`Core/Decorate.lua`、`Core/Text.lua`、`Core/Bars.lua`、`Core/Glow.lua`、`Modules/Custom.lua`、`Options/Specs.lua`、`Options/Preview.lua`，2026-10-08）

增益圖示列與自訂圖示群組多一個「顯示樣式：圖示／圓環」（`layout.style`）。圓環＝每格一圈同心圓、進度沿環走，亮的那段＝剩下的時間。
**圓環條只收增益**：暴雪增益檢視器的 item ＋ 自訂光環格（含多法術、飾品欄增益）。實作計畫在 `~/.claude/plans/miliui-cdm-rings.md`（第一版）
與 `~/.claude/plans/miliui-cdm-rings-custom-aura.md`（光環格、只收增益、卸皮修正）。

- **不自己建 Cooldown，改造暴雪 item 自己的 `item.Cooldown`**：光環時間沒有轉到自家 Cooldown 的路（`GetCooldownTimes` 秘密值、
  SetCooldown 後掛勾轉交在秘密下被拒、探針的 duration 物件是法術冷卻不是光環）⇒ 讓暴雪照常驅動，只換外觀：
  `SetSwipeTexture(環形貼圖)`、`SetReverse(false)`（增益圖示 XML 是 `reverse="true"`）、`SetDrawBling(false)` 各設一次——
  暴雪的 Lua 只在刷新時 `SetSwipeColor`／`SetDrawSwipe`／`CooldownFrame_Set`，**不會**重設 swipe 貼圖與 reverse；
  填色走 `rec.style.swipe`（`AfterCooldown` 每次重套），邊緣 `rec.style.drawEdge = false`。全程不讀秘密值。
- **軌道**（深色底環）畫在我們自己的子框 `rec.ringTrack`（item 的子框、層級＝Cooldown − 1），同一張貼圖 `SetVertexColor` 上色。
- **圖示**：`item.Icon` 換父層到 `rec.ringIcon`（Cooldown 上面一層、overlay 底下；跟層數 FontString 搬到 TextHolder 同一招）。
  「顯示法術圖示」關著時那個框 alpha 0（暴雪哪天對圖示 SetAlpha 也露不出來）；開著時圖示錨在這一圈頂端環帶正中央、尺寸 `ring.iconSize`。
- **幾何**（`Layout.Compute` 的 `ComputeRings`，純函式）：第 1 個 entry 最內圈（`ring.direction = "outward"`；`"inward"` 反過來）；
  基準直徑＝`layout.size.w`；第 k 圈直徑 `base + 2(k−1)(thick+gap)`；格子是邊長 D 的正方形、偏移 `(n−k)·step`（整數），錨點固定 CENTER。
  rect 多帶 `ring`（從內往外第幾圈）與 `tex`（第幾張貼圖）。`maxPerRow`／`row2Size`／`grow`／`spacing` 不看；`maxIcons`／`overflowTo`／`emptyMode` 照常
  （「隱藏，留空位」照樣佔一圈 ⇒ 每個效果固定在同一圈）。
- **環的粗細**：`SetSwipeTexture` 會把貼圖拉滿 Cooldown ⇒ 環寬跟直徑成正比。每圈依 `thick / D` 挑「環寬比例」最接近的貼圖
  （`Layout.RingTexture`，對數距離；`Media/ring-01.png`～`ring-20.png`，0.02～0.30 等比 20 階，由 `.claude/skills/miliui-cdm-ring-textures` 的 Pillow 腳本產生）。
  不走「實心圓＋遮罩挖洞」的連續粗細（要對暴雪 Cooldown 內部的 swipe 貼圖 `AddMaskTexture`，侵入性高）。
- **文字**：倒數（暴雪內建數字）錨在每圈 `TOP` 往下 `thick/2`（頂端環帶上），同心圓的數字上下錯開；層數／充能接在右邊
  （位置是純函式 `Layout.RingTextPlace`；不錨在倒數那顆 FontString 上——它的字是引擎寫的，寬度可能是秘密值，錨定鏈會傳染，改用估的偏移）。
  開圖示時圖示置中、倒數接在圖示右邊。`ring.timeText = "hide"` ＝ `SetHideCountdownNumbers(true)`（`Decorate.Reattach` 也照這個補）。
  字型／字級／顏色照「文字」分頁；錨點／偏移那幾列在圓環條上不生效。
- **顏色**：軌道 `ring.trackColor`；填色 `ring.fillColor`（false ＝ 職業色，`Style.Accent`）；逐法術「圓環顏色」（`overrides[id].ringColor`，
  `SPELL_FALLBACK` 指回 `ring.fillColor`，`OVERRIDE_GROUP` 歸 `"icon"`）有就用它——區分不同效果用，不是狀態色。
- **overlay 層級內圈高、外圈低**（`EnsureOverlay` 的 ringRank：`+10 + (40 − 圈數)`）：一層套一層的正方形，內圈的整個在外圈裡面 ⇒ 滑鼠提示內圈優先；
  外圈的環帶露在內圈正方形外面，照樣拿得到。
- **不畫的**：我們的方形邊框、暴雪的減益框（alpha 0）、觸發／就緒／生效／充能滿／下一招醒目標示（`Glow.Start` 擋 `rec.ring`、`Glow.Sync` 熄掉已亮的；
  暴雪的觸發發光照樣熄）、層數門檻發光（`StackGate.Apply` 當沒設定）、按鍵文字（`Keybinds.Apply`）。不進 Masque 群組（`Resolve` 把 masque 壓成 false、已交的先 Release）。
  圓形發光之後另開一項（MiliUIGlow 沒有圓形版）。
- **只收增益**（2026-10-08 拍板）：判準兩支、同一個規則——畫面那邊 `Bars.RingRefuses`（看框：暴雪 item 的 `rec.barKey` 在
  `Viewers.AURA_KIND`、自訂 rec 是 `kind = "aura"`），設定頁 `Catalog.RingAccepts`（看 id：來源是增益類、自訂項目是光環格形狀）。
  不收的：暴雪的核心／輔助冷卻格（不認領 ⇒ 照原本的停放／歸屬走）、自訂法術／物品／飾品欄冷卻、代畫的裝備欄格——`Bars.Relayout` 不放
  （`state.ringSkipped`，`/mcdm debug` 印「N 筆沒畫」）、`Bars.Occupancy` 不算佔格。
  - **核心／輔助沒有圓環**：`DB.BarIsRings`／`Layout.IsRings(layout, kind, source)` 對 essential／utility 一律回 false，存檔裡已經是 rings 的照留、
    當圖示排（`Bars.BarSize`／預覽的 `Sizing` 用 `Layout.AsIcons` 換成圖示版面）——不遷移、不改存檔。「顯示樣式」那一列只出現在增益圖示列與自訂圖示群組；
    引導灰字（開圓環群組）只在增益圖示列。
  - **設定頁**：挑選器第一區只列增益類、第二區只列「增益效果」分頁；常用預設只留「團隊增益」、自訂 ID 只留「光環」與「飾品欄增益」，
    說明第一句換成原因（`Picker.RingButton`）。預覽上收不下的標暗＋提示原因；拖曳與小窗「所在條」不列圓環條給收不下的（已經在那條上的照列，
    所在條下面一列灰字講原因）；「圓環顏色」只在收得下的格出現。
- **光環格畫成圓環**（`Modules/Custom.lua` 的「光環格畫成圓環」）：光環格多一種按鈕形狀 `"rings"`，照光環格既有的規矩走——
  `CU.Place` 收到的 rect 帶 `ring`／`tex` ⇒ 記在 `rec.placeRing`；`AuraStyle` 解出圈數、貼圖、環寬、軌道色、填色（逐法術圓環顏色 ＞ 條的填色）、
  圖示開關與大小、文字位置（`Layout.RingTextPlace`），全部純數字、**全部進簽章** ⇒ 圈數或設定變了換一顆容器（戰鬥中記旗標、脫戰建）。
  `InitAuraRingButton`：軌道貼圖＋環形 swipe 的 Cooldown 交給 `SetDurationCooldown`（`SetReverse(false)`，跟暴雪 item 的圓環同方向）、
  倒數 `SetDurationText`（formatter／低秒色曲線照舊）錨在頂端環帶、層數 `SetApplicationCount(fs)`（不給 formatter）接在右邊；圖示照給 `SetIcon`
  （引擎要寫），沒開「顯示法術圖示」時它的子框 alpha 0。邊框、發光、Masque（探針不交出去）、自訂文字一律不畫。
  持有框沿用圖示那一顆，層級依圈數往上墊（`容器 + 2 + (40 − 圈數)`，內圈高）；占位（暗圖示）只畫這一圈的軌道（`Decorate.ApplyRingPlaceholder`）。
  條上有光環格 ⇒ 固定格位（收合不成立，`Catalog.BarHasAuraSlot`：圓環條只看光環格，飾品欄冷卻格與代畫格不算），戰鬥中圈數不會變。
- **卸皮後的方框**（`Decorate.ReleaseSkin`）：buff 從 Masque 條搬進圓環群組（或條改回米利、改成圓環）時，Masque 卸皮（`RemoveButton`）
  會把暴雪的切角外框（`UI-HUD-CoolDownManager-IconOverlay`）還原，而 `StripBlizzard` 只做一次（`rec.stripped`）⇒ 方框留到 `/reload`
  （2026-10-08 實機確認：/reload 後方框就消失）。`D.Apply` 裡三處卸皮都改走 `ReleaseSkin`：卸皮後清旗標、當場重拔一次。
- **不可點擊**：`DB.BarClickable` 對圓環條回 false（secure 鈕會互相蓋住；勾選值留著，切回圖示就回來）。設定頁那一列在圓環時藏起來。
- 「增益不在時：暗圖示」的占位只畫那一圈的軌道（`Decorate.ApplyRingPlaceholder`）。
- **還原**（`Decorate.RestoreRing`）：條改回圖示、item 搬到別的條（`D.Apply` 判 `rec.ring` 而這一輪不是圓環）、還給暴雪（`Bars.ReleaseAll`）都走這支——
  swipe 貼圖改回方形（`SquareSwipe` 的 WHITE；交給 Masque 的由接著的 Sync 換成皮的）、reverse／bling 照第一次套圓環前讀到的值（讀不到照模板：增益圖示 true、
  核心／輔助 false；bling 畫）、圖示換回 item 並貼回整格、軌道收起來、倒數錨點交回圖示中央（接著 `Text.ApplyIcon` 照設定重錨）。
  `D.Reattach`（暴雪重新取出）把 swipe 貼圖／reverse／bling 再套一次（三個 setter，保險）。
- 編輯模式的最小尺寸（`EditMode.CellSize`）：圓環＝base × base。
- 設定頁「版面」分頁：圖示類的條最上面「顯示樣式」下拉（`BarSignature` 帶 style ⇒ 切換時整張表單重建）。圓環時藏每列上限／間距／成長方向／圖示尺寸／
  第二列尺寸／可點擊，換成：最內圈直徑（`layout.size.w`，16～600）、環寬（2～24）、圓環間距（0～16）、圓環方向（由內往外／由外往內）＋灰字、
  軌道顏色、使用職業色＋填色（職業色時停用）、倒數文字（圓環頂端／不顯示）、顯示法術圖示、圖示尺寸（8～32，沒開圖示時停用）＋灰字；
  格數上限＋溢出、增益不在時（＋「留空位就固定在同一圈」灰字）照常。預覽：`NewRingCell`（軌道貼圖＋環形 swipe 的 Cooldown＋圖示框），
  每圈都跑假的十五秒循環、內圈層級高，「＋」在整組右邊；拖曳排序照「游標離圓心多遠」挑最近那一圈。
- DB：`layout.style = "icons"`、`ring = { thickness 8, gap 3, direction "outward", trackColor, fillColor false, timeText "top", showIcon false, iconSize 14 }`，
  純新增欄位、`MergeDefaults` 補 ⇒ 不遷移、不升 `DB_VERSION`。
- 跟計畫不同：圖示用換父層＋框的 alpha 藏（計畫寫「圖示 alpha 0、只呼叫 SetPoint／SetSize／SetAlpha」）——不換父層的話圖示在 Cooldown 底下，
  開「顯示法術圖示」時環形 swipe 會蓋過圖示；暴雪對圖示 SetAlpha 也會把整格大的圖示露出來。按鍵文字、層數門檻發光也一起不畫（計畫只寫發光）。
  圓環條不可點擊（計畫沒提）。

## 資源條與施法條

七者都是**面板**：資源條、自訂格子（`pips`）、自訂列（`custombars`，2026-10-13，見「自訂列」）、施法條、專注目標施法條（`focuscast`，2026-10-15，見「專注目標施法條」）、下一招圖示（`assistIcon`，見「戰鬥輔助」）、天空騎術（`skyriding`，見「天空騎術」）。不在 `bars` 裡（沒有版面／主題繼承），設定在
`profile.resources`／`profile.pips`／`profile.castbar`／`profile.focuscast`／`profile.assistIcon`，資源條、施法條與專注目標施法條在左欄有自己的頁（自訂格子的設定在資源條頁、
下一招圖示在戰鬥助手頁）；
但**錨定語意跟條一模一樣**（`pos = { point, x, y }`、`anchor = false | { to, point, relPoint, x, y }`），
容器也是 `MiliUICDM_Bar_<key>`、走 `Core/Bars.lua` 的同一套 `ApplyStructure`、編輯模式覆蓋層／選取框／磁吸、點擊層。

| 位置 | 內容 |
|---|---|
| `Core/DB.lua` | `DB.PANEL_KEYS`／`DB.PANEL_ORDER`（`resources`、`pips`、`custombars`、`castbar`、`focuscast`、`assistIcon`、`skyriding`；順序＝顯示條件套用與錨定候選的順序，天空騎術排最後）、`DB.ConfigTable(key)`（條或面板的設定表：錨定、編輯模式、設定頁的 `root = "bar"` 都走它）、`RESOURCE_COLORS`（資源預設色的單一來源）、三張預設表 |
| `Core/Bars.lua` | `B.RegisterPanel(key, { anchorPoint, minSize, relayout, collapsible })`：建容器（連帶 `EditMode.OnContainer`）、照存檔貼位置；`B.SetPanelSize`（走 `ns.Write`；`collapsible` 的面板收 `h = 0`，見「自訂格子」）；`B.FirstRowWidth(key)` 記每條圖示條的第一列寬，變了廣播 `FirstRowWidthChanged(key, w)`；`B.AutoWidth(panelKey)` ＝ 面板寬 0 的實際寬（錨在圖示條上跟那條，否則核心技能）。排程對面板只做結構級，內容交給模組的 `relayout` |
| `Core/Visibility.lua` | `Vis.EvaluatePanel`／`PanelAlpha`（見下），一律 alpha；面板排在條後面套（資源條要讀核心技能剛算好的 alpha） |
| `Options/Specs.lua` | `Specs.Anchor(key, opts)` 對面板照用；`opts.other` ＝ 讀寫的不是這張表單自己的條（資源條頁上的自訂格子）：「位置」列的 root 換成 `"bar@pips"`（numbers 型的子格只把 root／sub 往下傳，所以目標帶在 root 上），`MakeCtx` 與右鍵重設都認得；錨定視窗（`Options/AnchorWindow.lua`）的 spec 一律 `"bar@<key>"`；錨定候選＝`barOrder` ＋ `PANEL_ORDER`（排除成環）；表單簽章多了整張錨定圖（別條的錨定一變，候選清單就要重算） |
| `Options/Panel.lua` | 沒有自己一頁的面板：`Options.HostPage("pips") == "resources"`、`Options.HostPage("assistIcon") == "assist"`（`ShowPage`／`FocusBar` 照它轉，點擊層點了開那一頁）、`Options.PageTitle("pips")` 回「自訂格子」、`PageTitle("assistIcon")` 回「下一招圖示」（覆蓋層條名、錨定候選、點擊層提示） |

容器的錨點：資源條 `BOTTOM`（預設錨在核心技能上緣、往上長，列數增減時下緣不動）、自訂格子 `TOP`（預設錨在
核心技能下緣、往下長）、施法條、專注目標施法條與下一招圖示 `CENTER`。寬 0 ＝ 錨定的圖示群組第一列寬，沒錨在圖示條上就是核心技能第一列寬（施法條含圖示；自訂格子照資源條的 `width`；天空騎術一律核心技能）。

預設的上下疊法（使用者 2026-09-30 指定；增益圖示 2026-10-01 加入；自訂列 2026-10-13 加入，沒有列時收合不佔位；專注目標施法條 2026-10-15 加入）：增益圖示 → 專注目標施法條 → 施法條 → 自訂列 → 資源條 → **核心技能 → 自訂格子 → 輔助技能**。
五個的 `anchor.to` 全部是 `essential`（資源條、施法條、增益圖示在上方；自訂格子、輔助技能在下方），先後由排開決定；
專注目標施法條是唯一直接錨在**施法條**上的（使用者指定「預設在施法條上方」）——施法條關掉或改錨別處時，排開把它接到施法條的上一層（核心技能上方那一疊）。

### 錨定的排開（`Core/Layout.lua` 的 `StackTarget`）

設定裡的錨定是「跟著誰、在它哪一邊」。照字面各自貼上去的話，兩個東西都選「核心技能上方」就疊在一起，
所以**實際貼在誰身上是算出來的**：

- 跟著同一個目標、同一邊的算一疊，照固定順序往外排：資源條 → 自訂列 → 天空騎術（獨立擺放）→ 自訂格子 → 輔助技能 → 施法條 → 專注目標施法條 → 增益圖示 →
  增益長條 → 自訂群組（照左欄順序）→ 下一招圖示（預設不錨定；錨了就排最外圈）。後面那個貼在前面那個的外緣，邊與偏移照自己的設定。
- 前面那個自己身上同一邊還掛著東西（有人指名跟著它）⇒ 貼在那一串的最外面。
- 目標關掉了、而且它自己也掛在同一邊 ⇒ 當它不存在，接到它的上一層（資源條關掉，施法條貼回核心）。
- 目標掛在**相反**那一邊（輔助「在自訂格子下方」，而自訂格子在核心「上方」）⇒ 那個位置一定壓到東西，
  改排到上一層的那一邊去（輔助排到核心下方）。
- 只有「上對下、左對右」相對的組合參與（`Layout.AnchorSide`：point 開頭 TOP、relPoint 開頭 BOTTOM 就算下方，
  所以 `TOPLEFT→BOTTOMLEFT` 也算下方、照樣排開；左右看結尾 LEFT／RIGHT）。其他組合（`CENTER→CENTER`、`LEFT→LEFT`、
  `TOP→TOP`…）照字面貼、不排開——錨定視窗的雙九宮格可以選任意組合，視窗底下灰字講明這一點。

`Core/Bars.lua`：`PlaceContainer` 貼在 `StackTarget` 回的那條上，記在 `state[key].stackTo`。任何一條重套結構時
先找出「該貼的跟現在貼的不一樣」的其他條，**兩段式**重貼（先全部 `ClearAllPoints`、再各自 `SetPoint`）：逐條直接貼會在
過渡狀態撞上「甲還貼著乙、乙卻要改貼甲」，`SetPoint` 當場報錯。戰鬥中整疊記帳到脫戰。關掉的面板照字面貼在它的
目標上（不佔位，但容器身上不留舊錨）。編輯模式一開始拖曳就 `B.Restack()`：被拖的那條脫離之後，疊在它外面的補位。
`/mcdm debug` 的「跟隨」欄在兩者不同時寫成「essential（貼 resources）」。

### 錨到單位框與具名框（`Core/Anchor.lua`、`Core/Bars.lua`、`Options/Specs.lua`、`EditMode/Frames.lua`，2026-10-10，H4）

`anchor.to` 除了條／面板的 key，多兩種值（**存檔內容，之後不能改名**）：

| 值 | 解析成 |
|---|---|
| `"unit:player"`／`"unit:target"`／`"unit:focus"`／`"unit:pet"`／`"unit:targettarget"`／`"unit:focustarget"` | 提供者表依序第一個存在的（見下表；`A.PROVIDERS` 一行一家，展開成 `A.UNIT_PROVIDERS[unit]`＝依序要試的框名、`A.FRAME_PROVIDER[框名]`＝家名） |
| `"frame:<全域框名>"` | `_G[名字]`；`"frame:"`（還沒填名字）當作解析不到 |

提供者（2026-10-12 補齊六個單位，順序＝本套組 → EllesmereUI → ElvUI → MSUF（Midnight Simple Unit Frames）→ 暴雪，第一個存在的贏；後三個 unit key 是新的存檔內容）：

| 單位 key | MiliUI_UnitFrames | EllesmereUI | ElvUI | MSUF | 暴雪 |
|---|---|---|---|---|---|
| `player` | `MiliUIUF_Player` | `EllesmereUIUnitFrames_Player` | `ElvUF_Player` | `MSUF_player` | `PlayerFrame` |
| `target` | `MiliUIUF_Target` | `EllesmereUIUnitFrames_Target` | `ElvUF_Target` | `MSUF_target` | `TargetFrame` |
| `focus` | `MiliUIUF_Focus` | `EllesmereUIUnitFrames_Focus` | `ElvUF_Focus` | `MSUF_focus` | `FocusFrame` |
| `pet` | `MiliUIUF_Pet` | `EllesmereUIUnitFrames_Pet` | `ElvUF_Pet` | `MSUF_pet` | `PetFrame` |
| `targettarget` | `MiliUIUF_TargetTarget` | `EllesmereUIUnitFrames_TargetTarget` | `ElvUF_TargetTarget` | `MSUF_targettarget` | `TargetFrameToT` |
| `focustarget` | `MiliUIUF_FocusTarget` | `EllesmereUIUnitFrames_FocusTarget` | `ElvUF_FocusTarget` | `MSUF_focustarget` | `FocusFrameToT` |

只抄框名字串（資料），沒有搬任何一行程式。MSUF 的框名是它 TOC 的 `X-MSUF-UnitFrames-Prefix`（`MSUF`）＋ `_` ＋ 小寫 unit（v6.21 確認）；它把前綴做成可設定，前綴被改掉就認不到、退回暴雪的框。`A.Provider(to)` → 解析到的框是哪一家（`"MiliUI"`／`"EllesmereUI"`／`"ElvUI"`／`"MSUF"`／`"Blizzard"`，
解析不到回 nil），錨定視窗的灰字「目前接到：ElvUI（ElvUF_Player）」用；家名是提供者表的資料，不從框名前綴猜。

- **「框存在」只看 `_G[name]` 是可以當錨點的物件**：`GetObjectType` 讀得到字串、有 `GetPoint`（字型物件也在 `_G`、也有
  `GetObjectType`，但錨不上去）、不是 forbidden。**不讀它的位置、大小、可見度**：目標框架沒有目標時被 `RegisterUnitWatch`
  藏起來，藏著的框照樣有矩形、照樣錨得上，條不跳也不消失。
- 結果有快取；`ADDON_LOADED`、`PLAYER_ENTERING_WORLD` 時作廢重算（單位框插件比我們晚載入），有外部目標的解析結果變了才
  `RequestAll("structure")`（戰鬥中照舊記帳到脫戰）。
- **解析不到時照 `anchor.fallback = { point, x, y }`（沒有就 `pos`）貼 UIParent**。fallback 是「第一次選外部目標」那一刻
  畫面上的位置（`EditMode.ReadPos`，讀不到才用存著的 `pos`）；在外部目標之間切換不重記，改回條或「無」時丟掉。
- 我們自己的條容器（`MiliUICDM_Bar_*`）不收：要跟著自己的條請選條本身（才會排開、才擋得了環）。
  `DB.AnchorWouldCycle` 只管條的 key，外部目標直接回 false。外部框反過來錨在我們身上（或錨點受限）時 `SetPoint` 會拋錯：
  `Bars` 用 `pcall` 包住，失敗就退回 fallback、`B.AnchorFailed(key)` 記下來給設定頁黃字。
- **排開**：外部目標在 `Bars` 的 `AnchorCfg` 裡是一張空的設定表（解析得到時）——沒有自己的 anchor、算開著，
  所以 `Layout.StackTarget` 把它當堆疊的根：同一個外部目標、同一邊的照 `STACK_RANK` 往外排（`Core/Layout.lua` 不用改）。
  解析不到時當它不存在。
- **半像素補正對外部框不做**（不讀外部框的尺寸）；`HalfPixelFix` 另外加了秘密值保護：錨定鏈接到外部框、尺寸讀回秘密值時回 0。
  編輯模式覆蓋層與 MiliUISnap 的啟用判斷讀容器寬高的地方也一起擋秘密值（`EditMode/Frames.lua`）。
- **編輯模式**：拖曳照舊「拖了就脫離錨定」（覆蓋層條名後出「!」記號、滑過的 tooltip 最下面寫「拖曳會解除跟隨「目標框架」」，解析不到時不出記號）；方向鍵照舊改錨定偏移。
- **面板**（資源條、自訂格子、施法條、下一招圖示、天空騎術獨立擺放）走同一套 `Specs.Anchor`／`PlaceContainer`，一樣可以選外部目標。
  接力中的天空騎術：資源條關掉／收合時照資源條自己的錨定，資源條錨在外部框上就跟著同一個外部框。

**保護會不會傳過來（查證，2026-10-10）**：不會。保護是從保護框往「它的父層」與「**它錨著的框**」傳，不是往「錨著它的框」傳——
warcraft.wiki.gg〈Secure Execution and Tainting〉："Control restrictions on protected frames are also applied to their parents
and any frames they are anchored to"；〈API ScriptRegion:IsProtected〉："Anchoring or parenting a protected frame to another frame makes
that frame implicitly protected as well"（被錨的是保護框、「那個框」是它的錨點目標，跟父層的例子同一個方向）。memory
`wow-combat-drag-release` 的實測也是這個方向（secure 鈕錨在誰身上，誰就中鏢；子框不繼承）。所以條容器錨**到** secure 單位按鈕上
**不會**讓容器變成保護框，戰鬥中照常動，設定頁不另寫說明。容器的寫入本來就全走 `ns.Write`，萬一判斷錯了也只是記帳到脫戰。
反方向要留意：條上**有光環格或勾了可點擊**（容器本身就是保護框）時去錨一個**不是保護框**的外部框，那個框戰鬥中會被連坐成保護框
（別的插件戰鬥中動它會被擋）——錨暴雪或單位框插件的 secure 單位框沒有這個問題。

設定頁（2026-10-12 起是「錨定視窗」，`Options/AnchorWindow.lua`）：每條／每個面板的「錨定」小節只剩一列摘要＋一顆「設定」鈕
（摘要「核心技能，上緣中點 → 下緣中點」／「自己的位置」，目標解析不到時後面接黃字「（找不到）」；按鈕跟資源條頁每一列那顆同字同尺寸）
＋沒錨定時的「位置 X／Y」＋原本四行灰字。四條內建檢視器、自訂群組、資源條、自訂格子、施法條、下一招圖示、天空騎術獨立擺放
全部走 `Specs.Anchor`，所以入口只有這一個。按鈕開的視窗（殼是 `Options/SettingsWindow.lua`，寬 460、一次只開一個、
開著時換別條就換內容，切專精／換設定檔／關設定視窗跟著關），由上到下：

- **跟著哪條走**：現有的條＋分隔線（選了不寫入）＋六個單位框＋「指定框架名稱」。寫入規則只有一份（`Specs.AnchorTargetSpec`）：
  選「無」把畫面上的位置換算成 `pos`、第一次選外部目標記 `fallback`、已經是具名框時再選一次名字留著。
- 選了指定框架名稱多一列輸入框：輸入時即時驗證（找不到、是本插件自己的條、不是框架 ⇒ 紅字，不寫入），Enter 或離開輸入框時通過才寫。
- 單位框解析得到時一行灰字「目前接到：家名（框名）」（`A.Provider`）；解析不到（或 `SetPoint` 被擋）時黃字「找不到，暫時用自己的位置」；
  這個狀態進表單簽章（`Specs.AnchorGraphSig`）。
- **雙九宮格**（標籤「錨點」）：**主九宮格＝目標的點（`anchor.relPoint`）**，格子 20px；**次九宮格＝這條的點（`anchor.point`）**，格子 10px、
  底色亮一階、外面一圈 1px 淺灰邊、層級比主格高。次格用遊戲裡貼條的**同一句** `sub:SetPoint(point, main, relPoint, 0, 0)` 擺：
  `TOP→BOTTOM` 在主格正下方外面、`BOTTOMLEFT→TOPRIGHT` 在右上角外面、`TOP→TOP` 在主格裡面靠上、`CENTER→CENTER` 疊在正中央——
  次格跑到哪裡就是條實際貼在哪裡的縮影。holder 固定 132×132（主格 64 置中、次格最遠外凸 34），列高不隨選擇變。
  上方一行圖例「■ 目標的點　■ 這條的點」（長譯文放不下就換第二列），底下一行灰字即時寫結果「這條的上緣中點 貼在 核心技能 的下緣中點」。
  點主格寫 `relPoint`、點次格寫 `point`（`level = "structure"`）。右鍵「錨點」標籤重設 point／relPoint：回這條預設表的錨點，
  預設沒有錨定的（自訂群組…）回 `TOP`／`BOTTOM`（`ResetSpec` 多認 `spec.fallbacks[path]`）。
- **偏移** X／Y；兩行灰字：同邊排開、「只有上下、左右相對的組合會排開；其他組合照選的位置貼」。

視窗改了值：`Options.ApplyEngine("structure")`＋（延一幀）`ns.Fire("AnchorChanged", key)`，各頁檔尾在 `BarMoved` 旁邊登記同一個
重讀（摘要列跟著換）；反過來 `BarMoved`（編輯模式拖了就脫離錨定）、`AnchorTargetsChanged`、`BarsListChanged` 時視窗開著就 `Refresh()`
（形狀變了殼自己換表單；條被刪了就關）。跟著游標開著時摘要列停用、按鈕 Disable、這條的視窗開著就收掉。
舊的「邊」下拉（四個固定搭配）拿掉了，語系檔裡的舊條目照規矩留著。
限制：MiliUI_UnitFrames 在遊戲中途把某個單位框關掉時框還在（frame 刪不掉），條會繼續錨在那個藏起來的框上，`/reload` 後才改錨下一家。

### 資源條（`Modules/Resources.lua`）

**單列獨立擺放**（2026-10-13）：`resources.detached[key] = { on, anchor, pos }`（所有專精共用；表只在按那一列的「錨定」鈕時建，
`DB.NewDetached` 的預設＝錨資源條、下緣貼上緣、y＝建立當下的列距；開關叫 `on`，因為面板的 `enabled == false` 是整個關掉）。
開著的列畫在面板 `res:<key>`（`DB.ConfigTable` 認前綴、不進靜態的 `PANEL_KEYS`；第一次拆出才 `RegisterPanel`），
**列的 parent 不換**，只把錨點改到那個容器：顯示條件、整條關掉、淡出照舊由資源條容器帶；代價是 strata 跟資源條一樣。
主面板的列與高度由純函式 `R.MainRows` 算（拆走的不累計 y、不算寬高、間距不多一份；全部拆走時面板高度 1）。
開關關著、這個專精／型態沒有這一列、資源條整條關掉 ⇒ 面板**閒置**：`def.idle` → `Bars.Dormant`（跟天空騎術接力同一個判斷）——
容器收起來、AnchorCfg 回 nil、不進 StackKeys、編輯模式沒有覆蓋層／選取框、不能拖。閒置狀態變了由 `R.SyncDetached` 請 `B.ApplyPanelStructure`
（戰鬥中記帳到脫戰）。排開排名 1.1（資源條 1 與自訂列 1.2 之間）；不是任何人的錨定候選（自己的候選＝資源條的候選＋資源條本身）。
不做：每列各自的顯示條件／strata、自訂群組放資源條。

列高是每個資源自己的（`resources.heights[key]`，所有專精共用，那種資源設定視窗的「高」；2026-10-02 起取代版面那節的共用「每列高」）。沒設過的列退回 `rowHeight`（征戰聖擊退回 `crusadingHeight`），這兩個欄位已經沒有控件、只當起始值，舊存檔不必遷移。

**外觀也可以逐列另設**（2026-10-03，P6）：`resources.style[key] = { follow, texture, bgTexture, barAlpha, smooth, showText, textFont, textSize }`（開放式、預設空；`follow` 沒存＝跟資源條的全域外觀，舊存檔畫面一模一樣、不遷移）。引擎在 `Relayout` 呼叫 `LayoutRow`、以及 `UpdateRow` 入口各換一次 `cfg = R.StyleFor(cfg, key)`：跟著 ⇒ 原表；不跟 ⇒ 一張**代理表**，外觀七欄（`R.STYLE_FIELDS`）先查 `style[key]`、沒存的退回全域；**「顯示數字」是逐列獨立的設定、不看 `follow`**（`R.INDEPENDENT_FIELDS`，設定視窗放在「版面」節，資源條頁沒有統一的開關）：存了就用自己的，沒存過沿用舊的全域欄位 `resources.showText`（舊存檔的值、預設開；匯入仍寫這一格），所以跟著時只要存了它也會是代理表，其他欄位（`manaAbbrev`、`colors`、`conditions`、`fillDirection`、`segmentSpacing`…）一律照讀原表。往下傳的函式（`LayoutAuraBar`／`LayoutAuraTimer`／`LayoutAuraPct`／`LayoutFold`／`LayoutRuneTimer`／`R.BgTexture`／`R.PaintMirror`、`UpdatePipRow`／`UpdateBarRow`／`UpdateAbsorbRow`／`UpdateHealthRow`／`R.SetNumberText`／`RC.Resolve`）只讀、不拿 cfg 當 key。代理表一個 key 快取一張（cfg 或 `style[key]` 換了表就重建、`R.Apply` 時作廢），**唯讀**（寫入報錯）、**不能遍歷**（Lua 5.1 沒有 `__pairs`，`pairs` 是空的）、不進 SV；設定頁與匯出一律讀原表，匯入（`Core/Import.lua`）只寫全域欄位、不碰 `style`。高度、列距、寬、錨定、血量曲線（`PrepareHealthCurve`）、征戰聖擊的 `crusadingHideBar` 照讀全域。自訂格子（`Pips.StyleCfg`）照舊讀全域外觀。

從單位框架的資源條與能量條改來。專精 → 資源清單（`SPEC_RESOURCES`）；德魯伊看型態（熊怒氣、貓能量＋連擊點、
其餘照專精）；用法力施法的專精（`MANA_SPECS`）在職業資源下面多一列法力；每個專精最後都多一列**血量**（預設關）。一種資源一列：

| 模式 | 資源 | 畫法 |
|---|---|---|
| bar | 怒氣、能量、集中值、符文能量、星能、元能、狂亂值、魔怒、**法力** | 一顆 StatusBar：`SetMinMaxValues(0, UnitPowerMax)`＋`SetValue(UnitPower)` **直接餵**（引擎收秘密值），明文且上限 <= 0 才顯示空條；原生內插（`smooth`） |
| bar（`def.get`） | **醉仙緩勁**（釀酒）、**噬靈魂碎片**（噬魂者 1480） | 醉仙緩勁：`SetMinMaxValues(0, UnitHealthMax × 滿條%)`＋`SetValue(UnitStagger)` 直接餵；三段色（輕／中／重，門檻預設 30%／60%；另有第 3／4 段 `staggerTier3At`／`staggerTier4At`，預設 90%／150%、預設關，各自一個開關與顏色，`R.StaggerBand`／`R.StaggerTiers` 純函式、高的段先比；滿條上限 `staggerCeiling` 1～300，超過 100 才看得到第 4 段）**只在兩個值都是明文時**算比例，秘密值那幾下（副本戰鬥中間歇出現）沿用上一段顏色與上一次的明文上限，從沒讀到過明文就把秘密的最大生命原樣餵（＝ 滿條 100%）。噬靈魂碎片：光環層數（化身中 1227702、平常 1225789），上限 40／50（天賦 35、PvP 天賦 +50） |
| bar（`def.get`、`health`） | **血量**（每個專精都是候選，`R.DefaultOn` 一律回 false：在「這個專精要顯示哪些」勾起來才顯示；不在 `RawList` 裡，`R.Candidates` 接在最後） | `UnitHealth`／`UnitHealthMax` **直接餵** `SetMinMaxValues`／`SetValue`（12.1 連脫戰都是秘密值，Lua 不比較不算術）、`smooth` 照連續條。顏色：`healthClassColor`（預設）職業色、關掉用 `colors.Health.color`（預設綠）；**門檻換色**（`healthThresholdEnabled`＋`healthThresholds`，`{ pct = 1..99, color }` 最多 6 筆）照單位框架的血量門檻：由低到高 → Step 色彩曲線（x 是 0～1 比例；`R.HealthCurvePoints` 純函式）→ `UnitHealthPercent("player", nil, 曲線)` 由 C 端挑色 → 填充 `SetVertexColor`。曲線物件建一次、點在**排版時**比簽章（`R.HealthCurveSig`）變了才重建，`UNIT_HEALTH` 上不碰；挑出來的顏色可能是秘密值，暗底一律用明文底色算。數字：縮寫沿用 `manaAbbrev`；`healthPercent` 印百分比（秘密值時 `UnitHealthPercent("player", nil, CurveConstants.ScaleTo100)`）。條件規則不適用（`R.SupportsConditions` 回 false，條件編輯器的候選也不列） |
| auraPct | **無視苦痛**（防戰） | **引擎寫百分比**（2026-10-02）：增益 190456 的「層數」欄位是盾量佔上限的百分比（0～100）。一顆單格 AuraContainer（`includeSpellIDs { 190456 }`）＋`SetApplicationBar(bar, { maxApplications = 100 })`，列上的裝飾畫成**連續條**（暗底＝主色 × 0.25、不分格）。只算這個增益自己的盾（別人套的盾、其他吸收不算）。`showText` 開著時層數走 `SetApplicationCount(fs, {})`——**不給格式器**（引擎拿格式器處理秘密層數會整顆容器壞掉），後面另一顆固定字的 FontString 印「%」，兩顆都錨在按鈕中線上、不互相錨定；字型／字級進簽章（`spec.count`）。條件規則不適用（`R.SupportsConditions` 回 false）。容器沒好（戰鬥中、建失敗）時 `R.DrawMode("auraPct", false)` 退回下一列的 absorbBar |
| absorbBar | 無視苦痛的**退路** | 值 `UnitGetTotalAbsorbs("player")`、上限「最大生命的三成」**用幾何做**：裁切框（`SetClipsChildren`）＝ 列，裡面一條寬 W／0.3 的 StatusBar 貼在填充起點那一側，`SetMinMaxValues(0, UnitHealthMax)` ⇒ 只看得到前三成。**不對秘密的最大生命乘 0.3**；這條的填充貼圖上不錨任何東西。顯示的是**身上所有吸收盾的總量**（說明列寫明） |
| pip | 聖能、連擊點數、真氣、靈魂碎片、秘法充能、精華、符文；漩渦之武、矛尖、靈魂碎片、**冰刺**（光環／施放次數型） | **每格一顆 StatusBar**：`SetMinMaxValues(i-1, i)`＋`SetValue(目前值)` ⇒ 第幾格亮由引擎決定，秘密值照樣畫得對。格子一律錨在列上（`SetValue(秘密值)` 會讓那顆條的幾何變秘密、傳染給錨在它身上的框） |
| pip（碎片零頭） | **毀滅術**（267）的靈魂裂片（`def.fractionalSpec`；痛苦、惡魔照整數） | 讀原始單位 `UnitPower("player", SoulShards, true)`（一顆 ＝ `per` 單位；`R.ShardPer` ＝ 原始上限 ／ 整顆上限，讀不到 10）：第 i 格 `SetMinMaxValues((i-1)·per, i·per)`＋`SetValue(原始值)`，零頭由引擎畫、秘密值照樣對。明文時 `R.ShardSplit` 算整顆數與正在累積的那一格：那一格用主色 × 0.55（跟符文回充同一個係數），文字 `%.1f`（3.7），條件規則吃整顆數；秘密時只畫填充、不印字、不套條件 |
| pip（精華回充） | 喚能師的精華（`fill = "essence"`） | 明文且未滿時下一格（第 cur+1 格）畫回充進度：`SetValue(cur + 進度)`、那一格主色 × 0.55。進度來源 `UnitPartialPower("player", Essence)`（0～1000，明文且 > 0 才用）；拿不到 ⇒ `GetPowerRegenForPowerType(Essence)`（每秒幾顆，明文才收、記住上次的）×「這一輪回充開始到現在的秒數」（精華變多或從滿的掉下來時重算起點，`R.EssenceFrac` 純函式）；兩者都沒有就不畫。跟符文共用 0.1 秒 ticker（有格子在回充才跑，滿了就停）。數值文字照印整數 |
| pip（摺疊） | 氣漩武器（`def.foldable`、`maelstromFold`，**預設關**） | 10 層摺成 5 格：每格疊兩顆 StatusBar，底層 `(i-1, i)`、上層 `(i+4, i+5)`（`R.FoldRange`）同樣 `SetValue(層數)`；上層也錨在列上、層級高一階、自帶 1px 黑邊、沒有暗底，顏色是 `colors.MaelstromWeapon.overflowColor`（預設金黃）。條件規則：整條的覆寫（暗底、透明度、文字色）照舊，逐格顏色只套底層（格子序號 1～5）。預設關是因為使用者調好的 ≥9／≥10 兩段換色是照 10 格寫的 |
| pip（符文） | 符文 | **先排序再畫**：轉好的靠左（照編號）、在轉的依剩餘時間往右排（`R.RuneOrder`）；在轉的格子 `SetValue((now−start)/duration)` 填進度、同色暗一階，排隊中（start 在未來）進度 0。數字由 `showText` 總開關＋`runeText` 二選一：`countdown`（預設，在轉的格子印剩餘秒數、無條件進位）／`count`（中間印轉好的顆數），兩者不並列。有符文在轉時開 0.1 秒 ticker 只重畫符文列，全部轉好就停。start／duration／ready 讀不到明文 ⇒ 不填不印、排最後 |
| auraBar | **旋風斬**（狂怒，4 層）、**橫掃攻擊**（武器，12 層，點了 1261049 是 18）、**惡魔核心**、**秘法齊射**（20／25 層） | **引擎寫**（`Modules/AuraBar.lua`）：這幾個增益連戰鬥外 `GetPlayerAuraBySpellID` 都可能回 nil。旋風斬／橫掃攻擊／惡魔核心／秘法齊射：一顆單格 AuraContainer（`AddAuraSlot`＋`includeSpellIDs`、player、HELPFUL），`initializeFrame` 裡把整列寬的 StatusBar 交給按鈕的 `SetApplicationBar(bar, { maxApplications })`，引擎每次套用寫 `SetMinMaxValues(0, max)`＋`SetValue(層數)`（光環消失寫 0）。`showText` 開著時文字也交給引擎、內容逐資源選（`R.AuraText`：層數／秒數／兩者，見待驗證第 59 條）。鐵鬃不在這一型：原本當成「每施放一次一顆獨立光環」走 `AddAuraGroup`＋`SetDurationBar`，2026-10-08 實測是一顆光環疊層數、先改 applications 型，同日再改成**剩餘時間條**（auraTimer＋`castTimers` 刻度線，`Modules/CastStacks.lua`，見下面 2026-10-08 補的那段）；instances 型留在 `Modules/AuraBar.lua` 沒有使用者（group 的流式排版只定位不設尺寸，按鈕尺寸要在 initializeFrame 裡自己給，否則 0x0）。格子外觀（暗底、黑邊、分隔）是列上另外畫的裝飾；整列寬的填色第 k 層終點落在第 k 個格距裡，被分隔蓋住。格距 > 0 時填色貼圖在 `initializeFrame` 掛 **REPEAT 遮罩**把格距挖掉（`AB.MaskPlan`：遮罩寬＝節距、貼圖 `Media/segmask-<den>.png` 右端 1/den 透明、橫向 REPEAT 矩形外照樣重複；比例落在 1/den～2/den 之間疊第二張左移；挖的寬比格距多 1 實體像素藏在黑邊底下；幾何進簽章），格距像點數型一樣透出世界、裝飾不畫分隔（以前分隔跟黑邊同色，格距 2 就是 4px 實心黑——2026-10-12 回報）。掛不上遮罩時退回不透明的暗底色分隔。貼圖由 `miliui-cdm-segment-masks` 技能的腳本產生。裝飾的格界**貼實體像素**（`AB.Geometry` 的 `pixel`，格距 ≥2 時在能蓋住終點的整數裡挑最接近等分的）：等分時 W＋格距不是格數的倍數，分隔的小數部位從左到右線性累積、中段那條卡在半像素糊成 2px（2026-10-12 秘法齊射 25 格「中間那條黑線特別粗」）；一顆光環一格的 instances 型不貼（要跟引擎的等分排版對齊）。條件規則與數值文字不適用（Lua 沒有值），設定頁寫明 |
| auraTimer | **黯黑力量**（增輝喚能師，增益 395296、天賦閘 395152）、**秘法靈魂**（秘法法師，增益 451038＋1223522、天賦閘「歐爾的記憶」449619 或英雄樹 39 Sunfury） | **光環剩餘時間條，引擎寫**（`Modules/AuraBar.lua` 的 `kind = "duration"`）：一顆單格 AuraContainer（`AddAuraSlot`＋`includeSpellIDs`、player、HELPFUL），`initializeFrame` 裡把整列寬的 StatusBar 交給 `SetDurationBar(bar, { direction = RemainingTime, interpolation = Immediate })`：光環在身上時由引擎往下縮（上限＝光環自己的持續時間，含黯黑力量的延長，Lua 不必知道秒數）、光環不在時按鈕藏起來，看到的是列上畫的空條（暗底＝主色 × 0.25、1px 黑邊）。`showText` 開著時另建一個 FontString 交給 `SetDurationText`（formatter `Text.PlainFormatter(5)` 在容器建立前先建好：剩 5 秒起一位小數），字型／字級進簽章。秘法靈魂多一個 `arcaneSoulText = "gcd"`（剩幾個 GCD）：建容器前用明文算 GCD 長度（`R.ReadGcd`：`C_Spell.GetSpellCooldown(61304)` 正在 GCD 的 duration；不在 GCD 或讀不到 ⇒ 1.5 ／（1 ＋ 加速 ／ 100）；再讀不到用上次的、沒有就 1.5；夾 0.75～1.5、四捨五入到 0.05 秒），`Text.GcdFormatter(g, "最後")` 建一顆 NumericRuleFormatter：門檻 0 印「最後」（這一段沒有數字格式符）、門檻 g 印 `%d`（元件 `div = g`、`step 1` 往上取 ⇒ ceil(剩餘 ／ g)）。GCD 長度進簽章，`UNIT_SPELL_HASTE`（法師）上重算、變了才重排（戰鬥中照舊記旗標、脫戰補）。容器沒好（戰鬥中、建失敗）時先畫空條（`timerIdle`）。條件規則不適用；`GetValue` 對這種列固定回 0, 0（不讀光環） |

- **跟單位框架不同的兩件事**：那邊不做法力（單位框有自己的能量條）、也剔掉「單位框能量條已經在畫的主資源」；
  這裡是獨立 HUD，兩件都做。
- **秘密值讀不到 ≠ 畫不出來**：醉仙緩勁、吸收盾的數字 Lua 讀不到，但 StatusBar 直接收秘密值（跟法力條同一招，當傳遞者）；
  讀不到的只有「數值文字」與「條件規則」，那兩樣明文時才做。
- **auraBar 讓面板變保護框**：AuraContainer 是受保護的 intrinsic，保護沿父層往上傳到列、資源條面板 ⇒ 戰鬥中面板是保護框時
  （`ns.IsProtectedFrame(root)`）**不重排**、記旗標、`PLAYER_REGEN_ENABLED` 補（值照常重畫）。容器戰鬥中不建（記帳、脫戰建；
  期間退回明文的點數型），樣式（顏色、材質、透明度、格數、方向）進簽章、變了換一顆容器（池化在列的持有框上）；
  `initializeFrame` 整段 xpcall、不 CreateColor、不掛 script；容器層的 Show／Hide 走 `ns.Write`。
- **天賦閘**：標準資源看 `UnitPowerMax > 0`（秘密值當有）；光環型／取值型看被動已學（冰刺、噬靈魂碎片不需要天賦），
  被動 ID 寫錯的保險是「目前有層數就顯示」—— 但那條保險只保得住「脫戰且當下有層數」（戰鬥中是秘密值、脫戰沒層數是 0），
  所以 `def.passive` **一律填法術書查得到的技能或被動**：靈魂碎片看碎魂斬 `228477`，不是 buff 光環 `203981`
  （`IsSpellKnown` 對 buff 永遠 false，整列跟著有沒有碎片時有時無，2026-10-19 玩家回報）。剩餘時間條沒有 Lua 讀得到的值、沒有這條保險，改成「被動已學 **或** 目前的英雄天賦樹是
  `def.heroTree`」（`C_ClassTalents.GetActiveHeroTalentSpec`，明文才比）。
- **這個專精要顯示哪些**（`resources.rows[specID][key]`，**分專精**；nil ＝ 照那個專精的預設 `R.DefaultOn`、true／false ＝ 強制）：
  `R.RowOn(cfg, specID, key)` 讀、`R.SetRow` 寫（跟預設一樣就清掉、空子表也拿掉）。DB v3 遷移（`Core/DB.lua` 的 `MIGRATIONS[3]`）把舊的平面
  `rows[key]`（整份設定檔共用）攤到每個「這個 key 是候選」的專精（`R.SpecCandidates`：德魯伊三種型態併起來、每個專精都有血量；
  `R.MigrateFlatRows`：值跟那個專精的預設不同才寫、平面的鍵拿掉、新形狀已有的值不蓋、跑兩次結果一樣）。
  專精 → 候選的資料在 `Resources.lua`，遷移呼叫 `ns.Resources` 的純函式：遷移只在 `DB.Init`（登入）與匯入設定字串時跑，那時 TOC 的檔案都載完了；
  萬一沒有 `ns.Resources` 就什麼都不動（平面鍵留著，`R.RowOn` 不認字串鍵，等於回到預設）。
- **列的順序**（`resources.order`，資源 key 的陣列，**整份設定檔共用、不分專精**；開關則是分專精的，見上一條）：
  `R.ApplyOrder(list, order)`（純函式）——在 `order` 裡的照它的位置；不在的維持專精清單的相對順序、排在所有排過的**後面**；穩定。
  套在 `R.Candidates()` 的結果上再快取，所以畫面、設定頁、`/mcdm debug` 都是同一個順序。「法力、血量在最下面」只是預設位置。
  設定頁每列勾選框右邊有上移／下移（第一列的上移、最後一列的下移停用）：按下把目前候選的**完整順序**交換後寫回
  （`R.MergeOrder`：這個專精的順序在前，舊 `order` 裡別的專精排過的 key 照原相對位置接在後面），`R.Apply()`，表單照簽章換一份
  （候選順序本來就在簽章裡）。兩個專精共有的 key（法力、血量、能量…）在一邊調了另一邊也跟著。「恢復預設」清掉 `order`。
- **資源名**：暴雪全域字串（`STAGGER`…）或 `C_Spell.GetSpellName`（冰刺、無視苦痛、旋風斬、橫掃攻擊、鐵鬃、黯黑力量、秘法靈魂——後兩個取**光環**的法術名；醉仙緩勁的中度／重度色
  標籤是暴雪自己的減益名 124274／124273），載入當下讀不到時 `R.Name` 之後再問一次。

**做不到／沒做**（跟另一支參考實作的資源條比對過，2026-09-30）：

| 資源 | 原因 |
|---|---|
| 無視苦痛「只算自己這顆盾」 | **補了**（2026-10-02）：Lua 讀不到，但引擎讀得到——光環層數（＝佔上限的百分比）交給 AuraContainer 的 `SetApplicationBar` 寫，見上表的 auraPct。原本「只在追蹤了暴雪增益圖示時才讀得到」是 Lua 讀取的限制，引擎寫值不受影響 |
| 鐵鬃「依施放推算」 | 引擎的 AuraGroup 已經給得出每一層的真實剩餘時間，不必用施放事件猜（推算不含延長效果、戰鬥中身分讀不到） |
| 增輝喚能師的黯黑力量、秘法法師的秘法靈魂 | **補了**（2026-09-30）：新增 auraTimer 模式，見上表。光環 ID 以 wowhead 核對；參考實作的秘法靈魂是「秘法奔騰結束時」給、固定 4 秒，wowhead 的「歐爾的記憶」寫「秘法鳳凰消失時」給、4 秒——ID 一致（451038），觸發時機的差異不影響做法（只看增益在不在） |
| 懲戒聖騎的征戰聖擊（普攻計時） | **補了**（2026-10-02）：資源列 `CrusadingStrikes`（`mode = "mirror"`，天賦閘 404542），預設顯示、排在聖能上方。**鏡射**暴雪追蹤量條的 item（我們認領的 buffbars 框，只讀）：每幀 `row.bar:SetMinMaxValues(src:GetMinMaxValues())`／`SetValue(src:GetValue())` 原封轉手秘密值，活性看 `item:IsVisible()`。來源不可見時寫一次閒置狀態、卸掉 OnUpdate、改 0.25 秒探針（可見就停、掛回；資源條重排經過 `SetMirrorDriver` 時順手探一次，效能修整 E3 #11）。先試的 auraTimer 實機整列空白——冷卻清單登記的是天賦本身 404542 這個被動光環，AuraContainer 看不到 ⇒ **征戰聖擊一定要在暴雪的追蹤量條裡**（這一列顯示時增益長條上那條自動拿掉：`crusadingHideBar` 預設開，`R.HidesTrackedBar` 給 `Catalog.Bar` 濾掉，不進「藏著」清單）。高度預設 4（`R.KeyRowHeight`、面板高度逐列加總）、填充 `crusadingFill`（elapsed＝反向填充＋兩層角色互換）、底色 `colors.CrusadingStrikes.backColor`（含 alpha）、不印數字。征戰聖擊不在追蹤量條裡時（`R.CrusadingTracked` 查目錄的 buffbars 清單）：設定頁征戰聖擊那段一行紅字、聊天框提示一次（進場／換專精／目錄變了後等 5 秒、脫戰才看，同一段「沒有」只講一次）。預設值照德莫的征戰聖擊助手。助手偵測到本插件就不再掛到資源條上，只剩「同時掛在目標名條」 |
| 醉仙緩勁的數值文字、條件規則（秘密值那幾下） | 秘密值不能比較、不能算術；明文時照常 |
- **條件規則**（`Modules/ResourceConditions.lua`，純邏輯）：形狀跟單位框架的資源條一模一樣（`conditions[key] = { rule… }`，
  第一條成立的勝出、`target` 指定第幾格、`and` 巢狀、深度上限、壞資料當不成立）。**只在值是明文時求值**：
  秘密值下整段不求值（照主色）、數值文字不印、充能格照常（充能索引是另一支 API）。
  例外：**連續條**（漩渦、怒氣、能量…）秘密值時，「整條」的規則事先展開成 Step 色曲線交給 `UnitPowerPercent(…, 曲線)` 在 C 端挑色
  （`RC.CurvePointsBy`）：填充色、背景色（規則 `bgColor` ＞ 自訂底色 ＞ 填充色 × 0.25，alpha 乘背景不透明度，建曲線時算進去）、
  數值文字色（`tagColor`）各一條，沒人設那一項就不建。透明度（`alpha`）秘密值時不套（條件編輯器的透明度列後面有「?」寫給玩家，點數型不掛）。挑出來的顏色只交給 `SetVertexColor`／`SetTextColor`。
  預設規則（聖能 ≥5／≥3、氣旋武器 ≥10／≥9 換色；龍能 ≥5／≥3、顏色照氣旋武器那兩段，2026-12-11，舊設定檔由 `MIGRATIONS[16]`
  補：`conditions` 是表而且 `Essence` 是 nil 才寫）是 `Core/DB.lua` 的 `Atomic` 表：設定檔**沒有** `conditions` 才整張給
  （新設定檔、恢復預設），已經有的（含空表）一個字都不合併——否則預設規則的欄位會併進玩家自己的規則，刪光也會被補回來。
  Ayije 匯入照樣蓋過預設（匯入記自己寫過哪些資源，不看 `conditions[key]` 是不是 nil）。
- **格距 0**：每格自帶 1px 黑邊，間距 0 時兩條邊並排成 2px ⇒ 一格一框的（點數型、自訂格子）重疊 1 實體像素共用一條邊
  （`R.SegLayout`），引擎畫的格子裝飾第 2 格起不畫左邊（`AuraBar.lua` 的 `LayoutDecor`）。
- **法力數字**：`manaAbbrev` = none／k（K、M）／wan（萬、億；中韓預設）；`manaPercent` 印百分比。`manaAbbrev` 同時是血量與醉仙緩勁（無視苦痛的退路也是）的大數字格式——設定視窗裡法力、血量、醉仙緩勁三種都有這個下拉，存的是同一格（P6 只搬顯示位置、不搬存放位置）。
- **醉仙緩勁印百分比**（2026-11-06，玩家要求）：`staggerPercent`（**預設開**，設定列不附說明——使用者 2026-11-06 指定）印「醉仙緩勁佔最大生命的百分之幾」，跟換色門檻同一個算法、可以超過 100（`R.SetStaggerText`，Resources_Rows.lua）。醉仙緩勁不是 power type、**沒有引擎端的百分比 API**（法力有 `UnitPowerPercent`、血量有 `UnitHealthPercent`），`UnitStagger`／`UnitHealthMax` 任一是秘密值就算不出來：先沿用上一次明文算出來的百分比（`staggerLast.pct`／`pctAt`），連續 `R.STAGGER_PCT_HOLD`（2）秒都讀不到就改印數值，讀得到再換回百分比——條是引擎畫的、一直是對的，文字不能停在舊的百分比上。
- **事件**：`UNIT_POWER_FREQUENT`（＋`UNIT_POWER_UPDATE` 當回滿保底）、`UNIT_MAXPOWER`、`UNIT_DISPLAYPOWER`、
  `UPDATE_SHAPESHIFT_FORM`、`PLAYER_SPECIALIZATION_CHANGED`、天賦、進出載具、`RUNE_POWER_UPDATE`（死騎）、
  `UNIT_POWER_POINT_CHARGE`（盜賊）、`UNIT_SPELL_HASTE`（法師：秘法靈魂印 GCD 時，GCD 長度變了才重排），
  **依畫面上的列動態註冊**（效能修整 E3 #16a，純函式 `R.WantedEvents(keys, class)`、`Relayout` 結尾與整條關掉時對帳）：
  `UNIT_AURA`（有光環型資源的職業——薩滿、獵人、惡魔獵人、德魯伊、法師、武僧——**而且**有層數型／施放次數型／醉仙緩勁／
  噬靈魂碎片／野德連擊點的列）、`UNIT_HEALTH`（血量列、醉仙緩勁）、`UNIT_MAXHEALTH`（血量列、醉仙緩勁、無視苦痛）、
  `UNIT_ABSORB_AMOUNT_CHANGED`（無視苦痛的退路）、`UNIT_SPELLCAST_SUCCEEDED`（噬靈魂碎片列：崩陷之星計數）；`/mcdm debug` 印現在註冊了哪些，
  全部綁 `player`、**只標髒、下一幀做**。auraBar／auraTimer／auraPct 的列不需要事件（引擎自己寫）。
  符文與精華的回充進度沒有事件：共用一個 0.1 秒 ticker（`R.ArmTicker`），有格子在回充才跑、全部好了就停
  （噬滅的虛空化身計時也搭這班，見下面「虛空化身計時＋崩陷之星計數」）。
  能量事件走「只重畫值」那條（不重算清單、不配表）；清單／格數／尺寸變了才重排。
- **顯示條件**：`enabled`、`loadConditions`（騎乘或坐載具時隱藏、只在戰鬥中）任一不符 ⇒ alpha 0；
  `fadeWithEssential` 開著時取核心技能現在的 alpha（它的顯示條件與淡出一起帶過來）。容器不是 secure 框，Lua 判斷即可。
- 列是池化的（frame 刪不掉），換專精只換內容；條件規則套上去的透明度／文字色換列時先還原。

### 噬滅的虛空化身計時＋崩陷之星計數（`Modules/DevourerMeta.lua`、`Options/ResourceSettings.lua`、`Options/MetaRules.lua`，2026-10-06）

取代另裝 VoidChimes：噬靈魂碎片列（`DevourerFragments`，專精 1480）上多兩段字，**碎片數字 `row.text` 永遠置中、不受影響**
（使用者拍板：不提供「取代碎片數字」）。不另開一列、不改面板高度（化身進出時改高度會在戰鬥中整疊跳動；面板是保護框時戰鬥中也不能重排）。

```
平常      │██████████████████          32          │
化身中    │✦ 3     ████████            24     0:23 │
門檻成立  │✦ 7     ████████            24     1:05 │   ← 7 顆變金色放大、超過 60 秒變紅
```

- `row.metaTime`：從進入虛空化身起算的經過時間，**正數計時**（1217607 沒有持續時間，撐到撐不住為止）。格式 `0:23`／`23`（`DM.FormatElapsed`）。
- `row.metaStars`：這次化身裡成功施放崩陷之星（1221150）的次數，進化身歸零。前綴：無／法術圖示（`|T…:0|t`，跟字一樣高，規則換字級時跟著變）／自訂文字。
- 兩段是 `textFrame` 上的 FontString（懶建），平常 `SetText("")`。位置各自左側／右側二選一（預設計時右、星左）；
  **兩段同一邊 ⇒ 並排**：計時在最外側（離列邊 4px）、星錨在計時的內緣再隔 4px（`DM.AnchorFor`）；每段另有 X／Y 位移 -50～50。
  字型忽略父層縮放（`SetPixelFont`）⇒ 位移乘 `UIParent:GetEffectiveScale()`（同字級的換算）。
- 「跟隨」＝讀這一列數字的外觀（`R.StyleFor(cfg, "DevourerFragments")` 的 `textFont`／`textSize`／描邊，`DM.TextStyle`）；沒存＝跟。
  「顯示數字」（列的 `showText`）關掉時這兩段照樣顯示（不同資訊、各自開關）。
- 設定：`resources.metaTime.*`／`resources.metaStars.*`（全域、所有專精共用；nil＝預設、不遷移；Ayije 匯入不碰）：
  `enabled`、`side`、`x`、`y`、`font`、`size`、`outline`、`color`、`format`（計時）、`prefix`／`prefixText`（星）、`hold`／`holdSec`、`rules`。
  驗證與預設在 `DM.Get`（壞值退回預設、數字夾範圍）。
- **訊號全部明文**：化身＝`GetPlayerAuraBySpellID(1217607)` **有沒有表**（碎片列本來就靠它換上限），false→true 記 `GetTime()`、不讀光環的時間欄位；
  登入／reload 時已在化身中就從現在起算。崩陷之星＝`UNIT_SPELLCAST_SUCCEEDED`，`RegisterUnitEvent(…, "player")`（C 層濾掉別人，不必比對可能是秘密字串的 unit），
  只在有噬靈魂碎片列時註冊（`R.WantedEvents` 的 `def.meta`、`SyncUnitEvents` 對帳；非 1480 不註冊）。比對前 `ns.IsSecret(spellID)`，秘密就略過那一次、記「略過秘密」。
  參數形狀相容 `(unit, castGUID, spellID)`／`(unit, spellID)`（`DM.CastSpellID`）。施法時先 `DM.Sync` 對齊化身狀態再數（化身的 `UNIT_AURA` 還在下一幀佇列裡的那種情況）。
- 狀態機 `DM.Transition`：進入＝起點、星歸零、保留與規則狀態清掉；離開＝記最後秒數，開了「結束後保留 N 秒」的那段記 `hold[which]`（兩段各自），沒開的當場清字。
  換專精、列被關、資源條關掉 ⇒ `DM.Reset()`（`Relayout` 發現沒有噬靈魂碎片列、`R.Update` 整條關掉那支）。
- 跳字：搭資源條的 0.1 秒 ticker（`RechargeTick` 多一條：化身中或還有保留沒清 ⇒ 只叫 `DM.Paint`、自己續班）；整數秒沒變不 `SetText`、不重評規則。
- **門檻規則**（`rules = { { cmp, value, color?, size?, sound? } }`，`Options/MetaRules.lua` 的彈窗編輯）：由上而下第一條成立的生效（`DM.MatchRule`，比較子沿用
  `ns.ResCond.CMP_OPS`），最多 6 條；寫入前整張過 `R.CleanMetaRules`（丟 cmp 不在白名單／value 非數字的、壞色只丟顏色、字級夾 6～40、截 6 條、順序不變）。
  命中的規則換了才動外觀（顏色、字級；同字型同描邊），沒命中退回基本外觀。**音效**：命中從「不是這條」變成「這條」而且有 `sound` ⇒ `ns.Sound.PlayNamed`
  （總開關、聲道、讀取畫面靜音、節流 key `meta:time:<序號>`／`meta:stars:<序號>`）。進化身時規則狀態清掉 ⇒「>= 0」會在進化身那一刻響（＝化身開始音效）。
  保留期間字停在最後的值、規則外觀保留、不響。
- 預覽：設定視窗開著或暴雪編輯模式中（`ns.EditMode.Editing()`）、沒在化身也沒在保留時，兩段顯示預覽值並照預覽值跑規則（音效不響）。
  預覽值固定 0:23／3（`DM.preview`，沒有設定；2026-10-06 使用者拿掉拉桿）。`OptionsShown`／`OptionsHidden`／`EditModeChanged` 時重畫值。
- 設定頁：靈魂碎片設定視窗最後一節（標題是法術名），`W.CreateTabCard` 兩個子分頁「計時｜崩陷之星」（子分頁的列帶 `subTab`、`Specs.FilterSubTab`，
  目前的子分頁進表單簽章）。顏色走代理表（讀照有效值、第一次寫才複製進自己的表）；字型／描邊下拉第一項「跟隨這一列的數字」（寫 INHERIT 時清成 nil）。
- `/mcdm debug` 多一行（惡魔獵人）：化身經過、崩陷之星計 N、略過秘密 M、這次幾顆、保留剩幾秒、兩段目前命中的規則。

### 自訂格子（`Modules/Pips.lua`，面板 `pips`）

玩家自己加的列：追蹤一個法術的**充能**或自己身上某個光環的**層數**，一組一列。**自己的面板**
（容器 `MiliUICDM_Bar_pips`），預設**排在核心技能下方、輔助技能上方**（兩個都跟著核心技能下方，排開之後輔助在它外面，有列時自動往下讓）。
從資源條拆出來時的分工：

| 東西 | 存在哪 | 說明 |
|---|---|---|
| 清單 | `profile.resources.customRows[specID]` | 沒動（每個專精一份，形狀見下） |
| 樣式 | `profile.resources` | 列距、格距、材質、填充方向、填充透明度、寬（0 ＝ 核心技能第一列）**沿用資源條**，不另開一組；**列高與顏色是每一列自己的**（`entry.height`，沒存 ＝ 8，範圍 2～30；`Pips.CustomHeight`） |
| 位置 | `profile.pips` | `{ enabled = true, pos = { point = "CENTER", x = 0, y = -250 }, anchor = { to = "essential", point = "TOP", relPoint = "BOTTOM", x = 0, y = -1 }, fadeWithEssential = true, loadConditions = { hideMounted = false, onlyCombat = false }, strata = "MEDIUM" }` |

清單的純函式（`CustomRowList`／`FindCustomRow`／`AddCustomRow`／`RemoveCustomRow`／`ClampSegments`／
`PlanCustomRows`／`CustomColor`／`CustomValue`）**整組搬進 `ns.Pips`**，設定頁改呼叫 `ns.Pips.*`；
`Modules/Resources.lua` 不再有任何自訂格子的程式，只出借 `R.Plain`／`R.AuraStacks`／`R.Edges`／`R.Width`／`R.DIM`。

```lua
customRows[specID] = {
    { kind = "charges" | "stacks", spellID = n,
      max = n,             -- stacks：格數（1–10，預設 5）；charges：新增時記下的充能上限，只在 API 讀不到時用
      color = { r, g, b, a },   -- 新增時預設職業色
      showTime = true,     -- 舊欄位：charges 的「下一格」顯示回充秒數（text.show 沒存時才看）
      text = nil,          -- 這一列自己的數字：{ show, size, font, outline }（2026-10-03；見下面「數字」）
      showWhen = nil,      -- nil／"always" ＝ 一直顯示；"active"（充能：回充中；層數：有光環）；"activeOrCombat"（充能限定）
      thresholds = nil,    -- 門檻換色：{ { at = N, color = { r, g, b, a } }, … } 最多 5 段（2026-12-11；見下面「門檻換色」）
      enabled = true },    -- false ＝ 不建列（目前沒有介面開關）
}
```

- **收合的面板不佔位（2026-09-30 修正）**：原本沒有列時把容器設成高度 0、讓輔助技能照樣貼在它身上。**高度 0 的框在遊戲裡
  沒有有效的矩形，貼在它身上的整條都畫不出來**——沒有自訂格子的專精（被系統換成神聖、或根本沒設格子的角色）輔助技能
  整條消失，設定頁的預覽卻是滿的（清單沒問題，是容器沒位置）。現在收合是邏輯狀態（`state.collapsed`）：框留 1 的高度，
  排開時別人跳過它接到上一層（`Layout.StackTarget` 的 `skip`）；展開／收合一切換，整疊兩段式重貼。下面這一條是原設計：
- **收合（沒有列就高度 0）**：`B.RegisterPanel("pips", { collapsible = true })`。沒有任何一列（清單空、全部 `enabled = false`、
  充能法術都沒學、`pips.enabled = false`）時 `SetPanelSize("pips", w, 0)`，而且上下向錨定（TOP↔BOTTOM）的 **y 偏移一起收掉**
  （`Core/Bars.lua` 的 `PlaceContainer`）：核心 → 自訂格子（0 高、0 偏移）→ 輔助（−1）＝ 輔助照舊在核心下方 1px，跟改版前一模一樣；
  有列時偏移回來，間距是「核心 −1 → 格子 → −1 輔助」。收合狀態一變就重套結構（戰鬥中記帳到脫戰）。
  關掉的面板容器是藏著的，但位置照樣對好（照字面錨在它身上的東西要有個位置）。
- **規劃**是純函式 `Pips.PlanCustomRows(cfg, specID, probe)`（`Tests/Resources_test.lua` 測；cfg 是資源條那張表）：壞資料、`enabled = false`、
  未學會的充能法術（`C_SpellBook.IsSpellKnown`／`IsSpellInSpellBook` 過 pcall，秘密值當學了）不建列；
  充能格數 ＝ `GetSpellCharges().maxCharges`（明文才收，順手快取）→ 存檔的 `max` → 2；層數格數 ＝ `max` → 5；上限 10。
  容器高度 `Pips.PanelHeight(heights, gap)`：各列高加總＋列距（0 列 ＝ 0）。
- **畫法：充能列**（只在「下一格」顯示回充，平滑填滿）。每格由下往上：底色貼圖 → **閘門**（透明 StatusBar，
  `SetMinMaxValues(i-2, i-1)`＋`SetValue(充能數)`：充能數 ≥ i-1 時是滿的）→ **裁切框**（`SetClipsChildren(true)`，兩點錨在閘門的
  **填充貼圖**上：閘門滿 ＝ 跟格子一樣大、空 ＝ 寬 0）→ 裁切框裡的**回充條**（StatusBar，錨在**格子**上所以是被裁切不是被壓扁，
  `SetTimerDuration(C_Spell.GetSpellChargeDuration 的 duration 物件, nil, ElapsedTime)`，引擎平滑填滿，顏色 ＝ 這一列顏色 × 0.5）
  與**秒數**（一顆 `SetDrawSwipe(false)`／`SetDrawEdge(false)`／`SetDrawBling(false)` 的 Cooldown，`SetCooldownFromDurationObject` 同一個物件，
  只留倒數字）→ 填色 StatusBar（`SetMinMaxValues(i-1, i)`，最上層）。於是第 i 格已滿 ⇒ 填色蓋住；充能數 = i-1 ⇒ 這一格是下一格，
  回充條看得到；更後面的空格 ⇒ 閘門空，什麼都沒有。全程不讀充能數。閘門的填充貼圖幾何是秘密的：**除了裁切框以外沒有東西錨在它上面**，
  裁切框底下一律錨回格子，裁切框與它的子孫不讀任何幾何。算式抽成 `Pips.GateRange(i)`／`Pips.FillRange(i)`（離線測過每種充能數下
  「只有下一格看得到」）。已知小瑕疵：填充透明度 < 1 時，滿的格子底下看得到下一格之前那格的回充條（填色蓋不滿）。
- **畫法：層數列**（**引擎寫**）：一顆單格 AuraContainer（`Modules/AuraBar.lua`，同資源條的 auraBar），`SetApplicationBar` 交一條整列寬的
  StatusBar（`maxApplications` ＝ 上限），暗底、黑邊、分隔是列上另外畫的裝飾。首領戰／M+ 裡 `GetPlayerAuraBySpellID` 回 nil 也照樣對。
  容器還沒建好（戰鬥中新增／登入）或建失敗時退回**明文路徑**：`GetPlayerAuraBySpellID().applications` 直接餵每格的 `SetValue`，
  讀不到整列半透明；脫戰建好換回引擎。
- **門檻換色**（`entry.thresholds`，2026-12-11；設定頁每筆卡片「門檻換色（N）」開 `Options/StackColors.lua` 的通用彈窗 `SC.OpenWith`，
  門檻上限＝這一列的格數 `Pips.EntrySegments`、第一段預設在上限）：值 ≥ N 時已滿的格子整段換成那一段的顏色，好幾段都到了門檻最高的贏，
  一段都沒到照這一列自己的色——跟資源條聖能／氣漩武器的「≥N 換色」同一種效果。純函式 `Pips.CleanThresholds`（由低到高、同門檻留第一筆、
  最多 5 段、門檻 1～99）／`Pips.Thresholds(entry, numSeg)`（超過格數的丟掉，`PlanCustomRows` 帶在 `plan.thresholds`）／
  `Pips.ThresholdColor(list, 明文值)`（只給預覽與測試對語意）。**Lua 一律不比較**，兩條路：
  - **格子路徑**（充能列、層數列的明文退路）：每段一組「**閘門**（整列大的透明 StatusBar，`SetMinMaxValues(N-1, N)`＋`SetValue(值)`）→
    **裁切框**（錨在閘門的填充貼圖上：值 ≥ N 整列大、否則寬 0）→ 每格一條**色條**（錨在格子上，`SetMinMaxValues(i-1, i)`＋`SetValue(值)`，
    只蓋住已滿的格子）」，跟 `Core/StackGate.lua` 的層數換色同一招；層級 格子+4+k（門檻由低到高 ⇒ 高的贏），每格的四條邊搬到最上面一層
    （`cell.top`，格子 +10）。
  - **引擎路徑**（層數列）：一顆 `CustomAuraButton` 只能交一條 `SetApplicationBar`（暴雪 `self.applicationBar = …`），所以**每段一顆自己的
    持有框＋容器**（`AuraBar` 的 `tier = { at, step }` spec，`InitTierBar`）：條 `minApplications = N`（引擎每次 `SetShown(層數 ≥ min)`）、
    `maxApplications = 上限 + 1`，起點在 `N × step`、寬 `(上限 + 1 − N) × step`（`step` ＝ 列寬 ÷ 上限）⇒ 填充終點 ＝ 層數 × step，跟主條對齊；
    條的子貼圖「頭」蓋住前 N 層、跟著條一起藏；整顆按鈕一個裁切框剪掉超過上限長出去的那格；透明格距的遮罩錨在按鈕上、同時掛在填色與頭上
    （`AB.AttachMasksTo`）。持有框層級 列+1+k（主條在 列+4、第 k 段的條在 列+5+k），列上的邊框裝飾墊到 列+12（`DECOR_LV`），
    「有光環才顯示」的列按鈕子樹裡的邊框 overlay 用 `decorUp = 8`（主條 +8；層數文字是 +10）。`minApplications` 是 12.1.5 才有的欄位：
    `AB.MinApplicationsSupported()` 拿暴雪的 `C_AuraContainerUtil.ProcessCustomAuraButtonApplicationBarOptions` 問一次，不認得就不畫（不然條永遠顯示、
    前 N 格常亮）。`/mcdm debug` 每列多印「門檻 ≥N 狀態」（引擎：容器 ready／pending／failed；格子：有沒有排上）。**兩條路都未實機。**
  - 設定頁的預覽照 `Pips.ThresholdColor` 換已滿格子的顏色（預覽的值是明文）。
  - 已知小瑕疵：填充透明度 < 1 時，門檻色是疊在這一列原色上面畫的（原色沒有藏），兩層半透明會混在一起。
- **顯示時機**（`showWhen`，設定頁每筆一個下拉）：
  | 選項 | 充能列 | 層數列 |
  |---|---|---|
  | 一直顯示（預設） | ✓ | ✓ |
  | 只在回充中／只在有這個光環時（`active`） | `GetSpellCharges().isActive`（**NeverSecret** 的明文布林）→ `SetAlpha`；讀不到時退回 `GetSpellChargeDuration():IsZero()`（秘密布林）餵 `row:SetAlphaFromBoolean(zero, 0, 1)` | 裝飾與填色都建在**按鈕子樹**裡（按鈕只在有光環時顯示 ⇒ 整列跟著出現），裝飾幾何進簽章；明文退路時看 `GetPlayerAuraBySpellID` 有沒有回表 |
  | 回充中或戰鬥中（`activeOrCombat`） | 戰鬥中（明文 `InCombatLockdown`）一律顯示，脫戰同上；有這種列時才註冊進出戰鬥 | 不開放（按鈕子樹與列上兩份裝飾會疊出兩倍暗底） |
  「非零時才顯示」照字面做不到：充能數是秘密數字，沒有「秘密數字 → alpha」的引擎路徑（`Curve:Evaluate` 不收秘密 x）；改用上面兩個
  引擎給得出的布林。**不是「一直顯示」的列照樣佔位**：秘密值下不知道它現在顯不顯示，面板高度只看有幾列（收合判斷不變）。
- **保護**：層數列的 AuraContainer 讓列與面板變保護框 ⇒ 戰鬥中不重排（記旗標、脫戰補），只重畫值；收合（高度 0）切換本來就走
  `SetPanelSize` → `ns.Write`＋結構排程，戰鬥中記帳。
- **數字**（每一列自己的，`entry.text = { show, size, font, outline }`，`Pips.TextStyle` 純函式；設定頁每筆卡片底下四列：
  顯示數字／數字大小／數字字型／數字描邊）：充能列＝回充秒數、層數列＝層數。`show` 沒存時充能列看舊欄位 `showTime`（預設開）、
  層數列預設關；`size` 0／沒存 ＝ 照列高（高 − 4，最小 8）；`font` 沒存 ＝ 跟資源條的字型（再跟通用字型）；`outline` 沒存 ＝ 跟主題。
  - 充能列：倒數字是秒數 Cooldown 自己的 `GetCountdownFontString()`，像素字型、`PlainFormatter(0)`＋`SetCountdownMillisecondsThreshold(0)`；
    關掉走 `SetHideCountdownNumbers(true)`。
  - 層數列（引擎寫）：字交給 `AuraBar` 的 `count`（`SetApplicationCount(fs, {})`，不給格式器），字級換成實體像素；樣式進容器簽章，
    改了換一顆容器、戰鬥中等脫戰。明文退路（容器沒好）不印數字。
- **讀不到**（充能 API 回 nil）：整列 alpha 0.5，`/mcdm debug` 的自訂格子段寫「讀不到」；秘密值照常畫、寫「秘密」；引擎寫的寫「引擎寫」
  與容器狀態（ready／pending／failed）、「交條」（`initializeFrame` 有沒有跑完 `SetApplicationBar`）。
- **事件**（自己一個事件框）：`SPELL_UPDATE_CHARGES`／`SPELL_UPDATE_COOLDOWN`（有充能列才註冊）、`UNIT_AURA`（player；有層數列才註冊，明文退路用）、
  `PLAYER_REGEN_DISABLED／ENABLED`（有「回充中或戰鬥中」的列才註冊），
  只標髒、下一幀只重畫值；`SPELLS_CHANGED`、天賦、換專精、進世界、`FirstRowWidthChanged`（寬 0 時）、設定檔／專精回呼走重排。
  資源條的能量事件不碰自訂格子；資源條的 `UNIT_AURA` 只剩「有光環型資源的職業、而且畫面上有那種列」時註冊（`R.WantedEvents`）。
- **顯示條件**：`pips.enabled = false` → alpha 0（容器藏、收合；設定頁「自訂格子」一節最上面的開關）；
  `pips.loadConditions`（騎乘或坐載具時隱藏、只在戰鬥中）→ alpha 0（自訂格子自己的一份，跟資源條的各管各的）；
  `pips.fadeWithEssential` 同資源條（取核心技能現在的 alpha）。資源條關掉不影響自訂格子。
- **編輯模式**：容器一建好就有覆蓋層（條名「自訂格子」）與選取框、磁吸；空的時候覆蓋層照最小尺寸（寬 × 預設列高 8）從上緣往下畫。
  拖了就脫離錨定（既有機制）；輔助跟的是核心技能，留在原地補位（指名跟著自訂格子的才會跟著走）。點擊層也蓋，點了開資源條頁。
- `/mcdm debug`：自訂格子自己一段（開關、清單幾筆、顯示幾列、容器高、錨定或位置、alpha、事件），清單每一筆一行（沒建列寫原因）；
  資源條那段不再印自訂格子。
- 列另外池化（格子懶建；層數列多一顆持有框，容器依簽章池化在上面），`GetResourceBarFrame` 只找資源列。
- **設定頁的預覽框**（2026-10-13，`Options/ResourcePreview.lua`，同自訂列那一份框，見「自訂列」的預覽框）：照 `Pips.PlanCustomRows(style, specID, Pips.gameProbe)` 畫這個專精整組的列，**一律從上往下排**（引擎 `Relayout` 不看錨定，第一列貼面板上緣）。充能列照 `LayoutCustomRow`：`R.SegCell` 切格、每格四條邊 `R.Edges`／`PaintEdges`、暗底 `R.DimColor`、填色、這一列顏色的暗版回充條、置中秒數（`R.TextOffset`）；層數列照 `LayoutStackEngine`：`AuraBar.RowDecor` 畫暗底與邊框、填色畫在 `AuraBar.Geometry` 的格子上（等於引擎整條填色挖掉格距）、文字照 `Pips.TextMode`。顏色 `Pips.CustomColor`、數字樣式 `Pips.RowText`（為了預覽公開）。格數＝`numSeg`（充能上限讀得到明文就用、讀不到退存檔、再退 2）。假動畫：充能列滿 2 秒 → 用掉一格 → 下一格平滑長回來（6～10 秒，數字開著印回充秒數）→ 滿；層數列 0 → 上限每秒加一層、到頂停 2 秒 → 歸零（光環剩餘時間每加一層刷新為 10 秒）。顯示時機：充能列走 `Pips.ChargeAlpha`（滿的那段在「只在回充中」時透明；「回充中或戰鬥中」看 `InCombatLockdown`），層數列「只在有光環時」在 0 層那段整列透明——跟遊戲一樣藏起來但照樣佔位。

### 自訂列（`Modules/CustomBars.lua`、`Options/CustomBars.lua`，面板 `custombars`，2026-10-13）

玩家自己加的**計時條**，一條一列：自身增益的剩餘時間、目標身上你上的減益、法術冷卻。自己的面板（容器 `MiliUICDM_Bar_custombars`），
設定在資源條頁第三個分頁「自訂列」（zhTW「自訂列」、zhCN「自定义条」）。分工照自訂格子：

| 東西 | 存在哪 | 說明 |
|---|---|---|
| 清單 | `profile.resources.customBars[specID]` | 每個專精一份（形狀見下） |
| 樣式 | `profile.resources` | 寬（0 ＝ 核心技能第一列，`R.Width(style, "custombars")`）、材質、背景材質／透明度／自訂底色、填充透明度、邊框粗細／顏色、列距、字型、描邊**沿用資源條**，不另開一組 |
| 位置 | `profile.custombars` | `{ enabled = true, pos = { point = "CENTER", x = 0, y = -150 }, anchor = { to = "resources", point = "BOTTOM", relPoint = "TOP", x = 0, y = 1 }, fadeWithEssential = true, loadConditions = { hideMounted = false, onlyCombat = false }, strata = "MEDIUM" }` |

```lua
customBars[specID] = {
    { kind = "buff" | "debuff" | "cooldown", spellID = n, enabled = true,
      height,                         -- 沒存 ＝ 16（4～40）
      classColor, color,              -- classColor 沒存 ＝ 職業色；false ＝ 用 color
      icon = "left" | "right" | "none",
      name = { show, point }, time = { show, point, decimals }, stacks = { show, point },   -- point ＝ LEFT／CENTER／RIGHT
      low = { on, below, color },     -- 低時間文字變色
      textSize,                       -- 0／沒存 ＝ 照列高
      showWhen = "always" | "active", reverse,
      gainSound, loseSound,           -- 光環類（LSM 音效名或自訂語音代號）
      readySound,                     -- 冷卻類
      collapsed },                    -- 設定頁卡片摺疊
}
```
生效值一律走純函式 `CB.Style(entry)`（壞資料退預設、數字夾範圍；`Tests/CustomBars_test.lua`）。

- **面板 key `custombars`**（存檔內容，別的條的 `anchor.to` 會指向它，不要改名）：`DB.PANEL_KEYS`、`DB.PANEL_ORDER`（排在自訂格子後面、觸發牌堆的列與施法條前面）、
  `Options.HostPage("custombars") == "resources"`、`PageTitle` 回「自訂列」，`Tab_Resources` 的 `SetSub("custombars")`（點擊層、編輯模式的「設定」都轉到這個分頁）。
- **排開**：預設錨在資源條上方；施法條（錨在核心技能上方、排名 4）的設定**一個都沒改**，靠排開自動排到自訂列外面。`Core/Bars.lua` 的
  `STACK_RANK.custombars = 1.2`：錨在資源條上時用不到排名（資源條身上掛著東西 ⇒ 施法條貼那一串的最外面）；資源條關掉／收合時自訂列接到核心技能
  上方、跟施法條同一疊，這時才看排名——1.2 排在資源條（1）的位置之後、**天空騎術（1.5）**與施法條之前：自訂列是戰鬥資訊、跟資源條是一組，
  天空騎術獨立擺放時照舊在這一組外面，自訂列收合時大家的相對位置跟沒有這個面板時一模一樣。玩家把它改錨核心技能上方，結果跟預設一樣。
  `Tests/Layout_test.lua` 的「自訂列」那一段驗：預設、收合、資源條關掉／收合、改錨核心、天空騎術獨立、關掉、改錨資源條下方。
- **收合**：`collapsible = true`，沒有任何一列（清單空、全部沒學會、整組關掉）⇒ 收合、不佔位，施法條貼回資源條（同自訂格子的收合規則：框留 1 高、排開時跳過）。
- **排版**：一條一列，從錨點往外長——`CB.Grow(anchor)`：錨在別人下方（TOP→BOTTOM）往下長，其他往上長（容器錨點 `BOTTOM`，列數增減時下緣不動）。
  列之間是資源條的列距（-1 ＝ 共用一條邊）。**一律佔位**：「只在生效時顯示」的列沒生效時格子照留，面板高度只看有幾列（12.1 讀不到按鈕顯不顯示）。不做引擎補位。
  一列的橫向：圖示是邊長＝列高的正方形（框色＝邊框色、圖示內縮邊框粗細），跟條身隔 1 實體像素（`CB.Geometry`）。名字最多佔條寬 62%（另一邊有秒數／層數時，`CB.NameWidth`），過長截斷。

**三種列的機制與秘密值處理**（光環在不在、剩餘時間、層數、冷卻剩餘，Lua 一個值都不讀不比較）：

| 種類 | 怎麼畫 |
|---|---|
| 自身增益（`buff`） | 一顆單格 AuraContainer（`Modules/AuraBar.lua` 的 `kind = "duration"`）：`SetUnit("player")`、`AddAuraSlot(…, "HELPFUL", { candidateFilters = { includeSpellIDs } })`。initializeFrame 裡把條身交給 `SetDurationBar(bar, { direction = RemainingTime, interpolation = Immediate })`（引擎用光環自己的持續時間往下縮）、秒數 FontString 交給 `SetDurationText(fs, { textFormatter, textColor })`、層數交給 `SetApplicationCount(fs, {})`（**不給格式器**：一般增益沒有層數，給 "%d" 會印 0；引擎預設 0／1 層不印）。滑鼠在 initializeFrame 裡關掉。 |
| 目標減益（`debuff`） | 同上，`SetUnit("target")`、filter `"HARMFUL|PLAYER"`。容器只聽 UNIT_AURA，**換目標不會自己重掃** ⇒ `PLAYER_TARGET_CHANGED`（有這種列才註冊）下一幀對每一顆叫 `AuraBar.Refresh`（`UpdateAllAuras`，暴雪 inbound 介面上開放給外部事件用的那支；資源條的 Frozen 列同一招）。 |
| 法術冷卻（`cooldown`） | 有充能（`GetSpellCharges` 的 `maxCharges > 1`，明文才算、讀不到用上次的）⇒ `C_Spell.GetSpellChargeDuration`；否則 `C_Spell.GetSpellCooldownDuration(id, true)`（ignoreGCD）。物件交給 `StatusBar:SetTimerDuration(obj, Immediate, RemainingTime)`＋一顆不畫扇形／邊緣／閃光的 Cooldown（`SetCooldownFromDurationObject(obj, true)`）印秒數。**只在 `SPELL_UPDATE_COOLDOWN`／`SPELL_UPDATE_CHARGES` 時重取物件**（有冷卻列才註冊）。沒學會的法術不建列。 |

- **GCD**：物件本身不含 GCD（ignoreGCD），再加一道明文閘——`GetSpellCooldown` 的 `isOnGCD == true` 或 `isActive == false`（兩個旗標戰鬥中是明文）⇒ 當作沒在冷卻，
  餵零長度物件清空條身（同自訂長條的 `ClearBar`，`CB.clearPath` 記走了哪條）。充能看 `GetSpellCharges` 的 `isActive`（NeverSecret）。旗標讀不到就照樣把物件交出去（`CB.CooldownState`／`CB.ChargeState`）。
- **AuraContainer 的規矩**（跟資源條的 auraTimer 同一套，全在 `Modules/AuraBar.lua`）：戰鬥中不建（記帳、`PLAYER_REGEN_ENABLED` 補）；樣式只在 initializeFrame 裡烘 ⇒
  影響外觀的設定（顏色、材質、透明度、反向、文字的字型／字級／位置／小數門檻／低秒變色、層數位置、顯示方式、名字與圖示）全進 `AuraBar.Signature`，換簽章換一顆容器、依簽章池化在列的持有框上；
  容器有錨點（持有框 `SetAllPoints` 條身）、持有框 Shown 才會跑；不在暴雪框上寫欄位。容器讓列與面板變保護框 ⇒ 戰鬥中不重排（記旗標、脫戰補），冷卻列的值照常更新。
- **AuraBar 為這個加的欄位**（舊呼叫端不帶 ⇒ 簽章一個字都不變，離線測過）：`text.point／pad`（秒數靠左／右）、`text.low`（低秒變色：`AB.LowCurve` 建 Step 色彩曲線，交給 `SetDurationText` 的 `textColor`，
  x ＝ 剩餘秒數只在引擎裡）、`count.point／pad／plain`（層數位置、不給格式器）、`label`（「只在生效時顯示」的名字與圖示：純字串／純檔案編號，initializeFrame 裡 SetText／SetTexture，圖示貼在按鈕外側）。
- **顯示方式**：「一直顯示」＝暗底、邊框（`AuraBar.RowDecor`）、圖示、名字畫在列上，生效時引擎在上面畫填色與秒數；「只在生效時顯示」＝光環類整組建在按鈕子樹裡（`spec.inside`＋`spec.label`），
  按鈕只在有光環時顯示；冷卻類照明文旗標 `SetAlpha`，旗標讀不到時把 `duration:IsZero()`（秘密布林，取得可以、測試不行）餵 `SetAlphaFromBoolean`。
- **低時間文字變色**：光環類＝色彩曲線（同光環格，這條路在用）；冷卻類＝`Text.CountdownFormatter` 的格式字串包 `|c` 色碼（同冷卻格的低秒變色，Cooldown 吃不吃色碼待實機驗證 533）。
  只變文字，不變條身。
- **音效**：光環類的出現／消失走 `C_UnitAuras.AddAuraSound`（`CB.SoundWants` → `Core/Sound.lua` 的 `WantAuraSounds`；目標減益的 unitToken 是 target，
  `Logic.Sig` 多帶 unit——player 時簽章跟舊的一樣）；登記是 HasRestrictions，戰鬥中／秘密光環情境延到脫戰或出副本（既有機制）。冷卻類的「冷卻好了」＝秒數那顆 Cooldown 的 `OnCooldownDone`
  → `S.Play`（總開關、聲道、讀取畫面靜音、節流 key `cbar:<spellID>`）；script 裡比對列現在的法術（身分閘），列換了內容後舊倒數到期不響。GCD 已經被清掉，不會觸發。
- **設定頁**（`Options/CustomBars.lua`）：照自訂格子——最上面整組開關＋說明、目前專精的清單（卡片是 `Tab_Resources` 的同一支 `CustomCardHeader`，多一個 `src` 參數決定讀寫哪一份清單；
  拖曳排序、摺疊、刪除先問）、每張卡底下的設定列（高、職業色／填充顏色、圖示、名字＋位置、時間＋位置＋小數門檻、層數＋位置（光環類）、文字大小、時間快到時變色＋秒數＋顏色、
  顯示時機、反向填充、音效＋試聽）；說明一律下一列灰字；「＋ 新增計時條」→ `W.CreateChoicePopup` 三顆種類鈕（滑過有說明，`Tab.AttachKindTips`）→ 輸入 ID → `CustomBarsUI.Validate`；
  底下「位置與錨定」（`Specs.Anchor("custombars", { other = true })`）、跟核心技能一起淡出、自己的載入條件。資源條頁的「恢復預設」連 `profile.custombars` 一起清。
- **顯示條件**：`custombars.enabled = false` → alpha 0；`loadConditions`、`fadeWithEssential` 同自訂格子（各管各的，`Core/Visibility.lua`）。
- `/mcdm debug`：自訂列自己一段（開關、清單幾筆、顯示幾列、高、錨定與長的方向、收合、alpha、事件），每一筆一行（光環類：容器狀態／交條＋`AuraBar.DebugLines`；冷卻類：狀態、充能、武裝、清空走哪條；沒建列寫原因）。
- **不在第一版**：施放後固定秒數計時、物品／飾品冷卻、引擎補位、複製到其他專精。

**名字顯示時機**（2026-10-13，`entry.name.when`：`"active"`（沒存＝預設）｜`"always"`）：預設名字只在生效時出現——光環列在光環在時、冷卻列在冷卻中。光環列的名字因此建在引擎按鈕子樹裡（`CB.AuraSpec` 的 `label` 只帶名字、圖示照舊畫在列上；按鈕只在光環存在時顯示，Lua 不讀）；冷卻列的名字在 `row.textFrame` 上，透明度跟整列同一個判準（明文旗標 → SetAlpha，讀不到 → `duration:IsZero()` 餵 SetAlphaFromBoolean）。整列設成「只在生效時顯示」時這個選項停用（本來就整列一起藏）。

**預覽框**（2026-10-13，`Options/ResourcePreview.lua`；取代第一版卡片裡的 `PreviewRow`——改下面的選項不會跟著變、捲下去就看不到）：資源條頁「自訂格子」「自訂列」兩個分頁在捲動區**外面**、標題線下方有一個固定的預覽框（照圖示條頁：`W.Stylize` 深底黑邊、寬 `PAGE_W`、沒有標題），表單錨在它下緣；職業資源分頁不出、版面照舊。畫這個專精**整組**會建的列，順序照 `CB.Plan`、方向照 `CB.Grow(custombars.anchor)`（預設往上長：清單第一列在最下面、離資源條最近；錨到下方就第一列在上、往下長），列距與寬照資源條（`rowSpacing`、`R.Width(style, "custombars")`，放不下縮到框內寬）。每一列：`CB.Geometry`＋`CB.Look`＋條身的暗底與邊框走 `AuraBar.RowDecor`（引擎一直顯示的列同一支），名字／秒數／層數位置、名字顯示時機、只在生效時顯示（停的那段整列透明、照樣佔位）、反向、小數門檻、低時間變色都看得到。假倒數每列 8～14 秒（`RP.BarRun`）、停 2 秒，起點錯開（`RP.Phase`）。高度＝上下內距 8＋各列高＋列距，最高 150（超過裁掉離錨點最遠的列）；整組關著照畫、0.35 透明；沒有任何一列時縮成一行灰字（框照樣在，跟圖示條頁一致、加第一列時表單不跳），清單有東西但全部沒學會時另一句灰字。**刷新**：`Tab_Resources` 的 `OnApply` 每次都 `preview:Refresh()`（不看簽章：拖曳排序、增刪、摺疊、開關、每列設定、資源條的寬／材質／邊框／列距全走這裡）、`page:RefreshForm` 結尾也叫（換專精 `Reread`、切分頁 `SetSub`、頁面重新顯示 `OnShowPage`），另外聽 `FirstRowWidthChanged`（寬 0 跟核心技能）與 `ProfileChanged`。列框池化（兩種列各一池、版面原地重排）；框藏起來或沒有列時不掛 OnUpdate。不碰秘密值、不碰引擎容器。

### 觸發牌堆（`Modules/ProcDeck.lua`、`Modules/ProcDeckRows.lua`、`Options/ProcDeck.lua`，面板 `procdeck`，2026-10-16）

增強薩（263）的暴風雨、末日之風、風暴釋放、根深蒂固的元素（下面簡稱深根元素）不是每次獨立擲骰，是**一疊洗好的牌**：每花一層氣漩武器翻一張，
一疊裡固定幾張是觸發，翻完重洗。所以「這疊翻到哪、還剩幾個觸發、下一發花 N 層會中的機率」算得出來。沒有任何 API 回牌堆位置，全部是自己數的。
設定在資源條頁第四個分頁「觸發牌堆」（zhTW「觸發牌堆」、zhCN「触发牌堆」）。

| 牌堆 key | 張數／觸發 | 觸發訊號（`SPELL_UPDATE_COOLDOWN` 的 spellID） | 視窗 | 備註 |
|---|---|---|---|---|
| `tempest` | 100／2 | 454015（暴風雨增益） | 5ms，跟花層同一幀 | 覺醒風暴也給同一個增益但不在花層那一幀 ⇒ 視窗就是分辨器，**不要放寬** |
| `doomwinds` | 600／3 | 224127（劈啪湧動：末日之風召喚的自然狼的增益） | 250ms（訊號晚 85～138ms） | 昇華期間凍結不翻牌；硬讀末日之風（384352）後 0.5 秒內的不算；要點「滾雷」或「野性狼魂」才有狼 |
| `stormunleashed` | 250／5 | 1252413（觸發法術本身） | 50ms，同一幀 | 增益 1262830 每次層數變動都報、分不出方向，不能用 |
| `dre` | 333／2 | 378270 或 114051（昇華） | 5ms，同一幀 | |

數字、訊號、視窗是參考來源實測的結論（只抄常數）。天賦（學了才追蹤，`Catalog.TalentKnown`，讀不到照追蹤）：wago.tools 的
TraitNodeEntry → TraitDefinition 對過——暴風雨 454009、末日之風 384352、風暴釋放 1262713、深根元素 378270。

**花掉幾層**（`PD.MSW`，純函式）：`UNIT_AURA`（player，`RegisterUnitEvent`）時重讀 `GetPlayerAuraBySpellID(344179)`，**payload 一個都不讀**、
**不存 auraInstanceID**；有沒有表是明文，`applications` 過 `IsSecret`、讀不到當 0。有→沒有＋0.3 秒內有花費者的施放成功（閃電箭、閃電鏈、原始風暴、暴風雨；
末日之風施放後 10 秒內風暴打擊／狂風打擊／雷擊也算）⇒ 花掉＝消失前快取的層數（讀不到當 10）；沒有花費者 ⇒ 到期、不翻牌。
兩次都有、層數兩次都明文而且往下掉＋有花費者 ⇒ 同一批事件「花光又疊回來」，花掉＝舊層數（花費者一次吃光全部層數）；層數讀不到時看不出來、會漏算（探針記次數）。
昇華（114051／114049 施放）15 秒內末日之風那疊凍結。施放事件參數照 DevourerMeta 相容 `(unit, castGUID, spellID)`／`(unit, spellID)`，比對前先 `IsSecret`。

**狀態機**（`PD.OnSpend`／`OnTrigger`／`OnHardcast`，`Tests/ProcDeck_test.lua`）：花層翻 n 張、開一個觸發視窗；視窗內第一個觸發算進去（記刻度＝花層前翻到第幾張），
同一次花層的第二個、同一幀重複的、視窗外的（覺醒風暴、晚太多的狼）一律略過。觸發比花層早到（同一幀）先記下來、花層到了直接認領——同一幀裡誰先派送不一定。
翻過這疊尾端的那次花層：剛翻完的那疊還缺觸發 ⇒ 這次的觸發算它的（它一定在這次翻掉的牌裡）；不缺 ⇒ 算新的一疊。
**漂移**：一疊翻完、觸發數不對 ⇒ 下一疊整疊標成漂移（文字變灰「?」），再下一次重洗照數字重新判斷；一疊裡中的比觸發數多 ⇒ 這疊立刻漂移。沒辦法自動校正。

**機率**：超幾何。這疊還剩 N 張、P 個觸發，下一發花 K 層：`miss = Π_{j=0}^{P-1} (N-K-j)/(N-j)`（N−K < P ⇒ 必中）；K ≥ N ⇒ 這發翻完這疊（P > 0 必中），
多出來的 K−N 張從新的一疊再算。10% 以下一位小數（滿牌末日之風 4.9%）、≥ 99.95 印 100%。K 是設定「下一發花幾層」（1～10，預設 10）。

**兩種畫法**（每個牌堆自己選，共用同一份狀態，切換樣式不重算）：

| 樣式 | 畫在哪 | 長相 |
|---|---|---|
| `overlay` 疊在冷卻格上 | `SpellIndex.Lookup` 找到的每一格的 `rec.overlay` 上一顆自己的框（`rec.deckFx`，overlay level + 4；照沸點） | 上緣或下緣 4 實體像素的條（黑 0.8 底、填色寬＝翻到哪）、白色 1 實體像素刻度（這疊實際中的位置）、四角之一的小字（機率／位置／剩餘觸發數）。格子寬讀到秘密值 ⇒ 這次不畫填色與刻度。找不到格子（法術不在冷卻管理器裡）**不畫**、不代畫格子；風暴釋放沒有自己的格時退回雷擊那格 |
| `row` 資源條列 | 自己的面板（容器 `MiliUICDM_Bar_procdeck`，`Modules/ProcDeckRows.lua`） | 一個牌堆一列：左圖示、條身（StatusBar，最大＝張數、值＝翻了幾張，自己數的明文直接餵）、刻度、左牌堆名（`C_Spell.GetSpellName`）、右文字（機率／「366/600 · 2」／剩餘數）。寬、材質、背景、邊框、列距、字型、描邊沿用資源條（同自訂列） |

顏色兩邊一樣（`PD.State`）：**綠＝滿牌**（這疊還沒中過）、**金＝用掉一部分**、**紅＝這疊的觸發用完了**、**灰＝漂移**（固定 0.54，文字「?」）；前三個可改、有透明度。
上色只走 `SetVertexColor`，之後不再 `SetAlpha`。overlay 的字同條色；列的右文字白色（漂移時灰）。

**設定形狀**：

| 東西 | 存在哪 | 說明 |
|---|---|---|
| 每個牌堆 | `profile.resources.procDecks[specID][key]` | `{ on, style = "overlay"|"row", text = "chance"|"position"|"left", spend, colors = { full, partial, spent }, ticks, corner, edge, textSize, height, icon, name, collapsed }`；開放式，沒存＝預設（**不勾**、疊在格子上、機率、10 層、右上、下緣、11、16），生效值走 `PD.Setting` |
| 面板 | `profile.procdeck` | `{ enabled = true, pos = { point = "CENTER", x = 0, y = -180 }, anchor = { to = "resources", point = "TOP", relPoint = "BOTTOM", x = 0, y = -1 }, fadeWithEssential = true, loadConditions = { hideMounted = false, onlyCombat = false }, strata = "MEDIUM" }`。`enabled` 是**整組的總開關**（overlay 也一起關） |
| 進度 | `MiliUI_CooldownManager_DB.procdeck[角色][key]` | `{ drawn, hit, deckNo, ticks, drift }`。角色層、不在 profile（是追蹤進度不是設定）；狀態每變一次就寫。`DB.Init` 補空表。`DB_VERSION` 不動 |

- **面板 key `procdeck`**（存檔內容，不要改名）：`DB.PANEL_KEYS`、`DB.PANEL_ORDER`（自訂列後面、施法條前面）、`Options` 的 `SUBPANELS`（`HostPage` ＝ resources、`PageTitle` 回「觸發牌堆」）、
  `Tab_Resources` 的 `SetSub("procdeck")`、顯示條件（`Core/Visibility.lua` 跟自訂列同一條：載入條件、跟核心技能淡出）、`STACK_RANK.procdeck = 1.1`。
- **排開**：預設錨在資源條下方。資源條預設在核心技能上方 ⇒ 照排開的通則（「錨在資源條下方」＝核心技能下方那一疊）實際排在核心技能正下方、
  自訂格子（2）與輔助技能（3）在它外面；收合或關掉時大家照沒有它的樣子貼（`Tests/Layout_test.lua` 的「觸發牌堆的列」那一段）。往下長（容器錨點 `TOP`）。
- **收合與閒置**：沒有任何一列（沒勾、都是 overlay、沒學天賦）⇒ 收合、不佔位，但仍是錨定候選、編輯模式拖得到。所有職業都登記這個面板（跟自訂列一樣），**這個專精沒有牌堆（不是增強薩）⇒ 閒置**（`PDR.Idle` 給 `RegisterPanel` 的 `idle`，`Bars.Dormant`）：當它不存在——不是錨定候選、編輯模式沒有覆蓋層、點擊層不蓋、資源條頁連分頁鈕都不出（2026-10-22 玩家回報「資源條設定裡有個觸發牌堆、什麼都不顯示」；10-17 只藏了分頁鈕）。換專精時閒置變了自己請結構級重套；錨定視窗的表單簽章（`Specs.AnchorGraphSig`）帶閒置的面板，候選跟著換。
- **保護**：面板沒有 AuraContainer、不讀秘密值；`MustDefer` 那套照自訂列留著（面板被錨在保護框上時重排延到脫戰），值的重畫戰鬥中照做。
- **事件**（只有薩滿登記，專精不是 263 時處理器第一行走）：`UNIT_AURA`／`UNIT_SPELLCAST_SUCCEEDED`（player）、`SPELL_UPDATE_COOLDOWN`、`ENCOUNTER_START`／`CHALLENGE_MODE_START`（歸零）、
  `PLAYER_ENTERING_WORLD`（重讀存檔、不歸零）、天賦三事件（清天賦快取）。狀態變了 `PD.Changed()` 下一幀合併、兩個畫家各自重畫。
  `SpellIndex.Rebuild` 結尾新加 `ns.Fire("SpellIndexRebuilt")`：格子重建後 overlay 重找 rec。
- **設定頁**（`Options/ProcDeck.lua`）：總開關＋說明 → 這個專精的每個牌堆一張卡（標題列借自訂列卡片的長相：摺疊箭頭、圖示、名字、「100 張・2 個觸發」，右邊一個「顯示」勾選框；
  **沒有刪除、不能拖曳**，順序照定義表）→ 卡底下：樣式、顯示文字、（機率時）下一發花幾層、三個顏色、標出觸發位置、overlay 的文字位置／細條位置／文字大小或 row 的高／圖示／名字。
  沒學天賦、疊在格子上卻沒有格子時，標題底下一句黃字。最下面位置與錨定（只管列的面板）、跟核心技能淡出、載入條件。資源條頁的「恢復預設」連 `profile.procdeck` 一起清。
- **預覽框**：`procdeck` 模式只畫勾了、樣式是資源條列的牌堆，列借 `ProcDeckRows.NewRow／LayoutRow／PaintRow`，值是固定假資料（翻到 37%、中一個、刻度在 20%）。疊在格子上的不畫。
- **探針** `/mcdm deck`：觸發參數明文／秘密次數（戰鬥中／脫戰）、氣漩武器重讀與層數秘密的次數、花掉／到期／花光又疊回／讀不到看不出來的次數、施放 spellID 秘密次數、每個牌堆的位置，
  最近 30 筆事件（花層幾層、觸發距花層幾 ms、算進或略過的原因）；存進 `diag.deck`。`/mcdm debug` 也印牌堆與列的面板各一段。
- **已知限制**：登出／換區之間遊戲裡的牌堆我們不知道（/reload 接著算，但離線期間別處花的層數不在裡面）；層數讀不到時同一批事件的花光又疊回會漏算；
  覺醒風暴的暴風雨看不到（不在花層那一幀，刻意排除）；末日之風的訊號晚 5～9 幀，兩次花層靠太近時狼可能算到後一次；沒點出狼的天賦時末日之風那疊永遠不中、翻完就漂移。
- **不在第一版**：其他專精／職業、遞增機率型與內置冷卻型、音效、觸發發光、機率門檻換色、跳過鑰石開場的歸零模式、預覽畫 overlay、漂移自動校正。

### 施法條（`Modules/Castbar.lua`）

從單位框架的施法條改來，單位固定 `player`（載具期間開唱事件 player／vehicle 兩個 token 都認）。12.1 鐵律照舊：
受限時 `UnitCastingDuration` 等 duration 物件餵 `SetTimerDuration`、10Hz ticker 更新時間文字與顏色；
`notInterruptible` 只餵 `EvaluateColorValueFromBoolean`；事件處理器只轉手 `ns.Defer`（時間戳在派送當下取）。

- **顏色**：施法／引導（`useClassColor` 共用職業色）→ 蓄力時換成「現在放開會是第幾階」的顏色（四階）→
  斷法就緒（`interruptReady`，`Modules/Interrupt.lua`，可能是秘密布林，只餵曲線）→ 不可打斷。打斷／失敗是紅色。
- **引導刻度**（`ticks`）：固定跳數表（spellID，天賦會改跳數的四顆在天賦變動時重算；查不到 ID 再用法術名）。
  平均分就不需要總長；引導延長（`CHANNEL_UPDATE`）時照明文時間補刻度。
- **延遲條**（`latency`）：`UNIT_SPELLCAST_SENT` → 開唱的時間差（不合理就退回 `GetNetStats`），在條的終點端
  （施法在右、引導在左、反向填充對調）塗一段，上限三成。
- **蓄力分階**：`GetUnitEmpowerStageDuration`／`GetUnitEmpowerHoldAtMaxTime` 算每一階的終點畫線、決定顏色。
- 刻度、延遲、分階都要**明文的時間軸**（開始／結束讀得到）：讀不到就不畫，條本身照樣由 duration 物件驅動。
  位置一律用設定算出來的寬度，不讀框的幾何。
- **隱藏暴雪施法條**（`hideBlizzard`）：只能用單位框架已驗證的做法 —— `UnregisterAllEvents`，不 Hide、不 SetParent、
  不寫欄位。解之前先用 `IsEventRegistered` 記下它註冊了哪些（含 unit），取消勾選時照原樣 `RegisterUnitEvent` 裝回去，
  所以不需要 /reload。走 `ns.Write`。**例外**：單位框架（MiliUI_UnitFrames）的玩家框施法條也在隱藏它時
  （問它的公開 API `MiliUI_UnitFrames.HidesPlayerCastBar()`），取消勾選**不裝回**、只清帳 —— 那邊的隱藏是單向的，
  裝回去等於把它藏的條叫回來。設定頁那個開關的說明列有寫。
  **兩條都要解**：本體 `PlayerCastingBarFrame` 和替身 `OverlayPlayerCastingBarFrame` —— 覆蓋快捷列（載具、變身、寵物控制）
  出現時暴雪停用本體、改顯示替身（畫在覆蓋快捷列上方），替身 OnLoad 就自己註冊了全套施法事件。只解本體的話，
  祖阿曼箱子世界任務的神靈變身之類一出來，暴雪施法條就又出現。帳按框分開記（`blizzSaved[frame]`）。
  ⚠ **替身只在宿主是 `OverrideActionBar` 時解**：專精頁（切換專精）、天賦頁（套用天賦）、專業視窗（製作）也拿它把施法條畫在
  視窗裡，那時我們的條被視窗蓋住，解掉就什麼都看不到（2026-10-08～10-21 就是這樣）。`hooksecurefunc` 掛它的
  `StartReplacingPlayerBarAt`／`EndReplacingPlayerBar`，後置勾只 `ns.Defer(CB.ApplyBlizzard)`，對帳時用 `GetParent()` 判宿主
  （`OnOverrideBar`）：是就解、不是就照帳裝回。單位框架也在藏施法條時，替身在覆蓋快捷列上的這段不裝回（帳留著，宿主換走才裝）；
  單位框架那邊（`Core/HideBlizzard.lua` 的 `ReconcileOverlayCastBar`）同一條規則，替身那份不是單向的。
- **材質**：下拉多一項「暴雪施法條」（`texture = "blizzard"`，排在「純色」後面；只有施法條有，資源條與自訂格子的選單不加）：
  填充用遊戲內建施法條的圖集 `UI-CastingBar-Filling-Standard`（`SetStatusBarTexture` 收圖集名；`C_Texture.GetAtlasInfo` 查不到就退回純色、
  `SetStatusBarTexture` 失敗退回貼圖 `SetAtlas`）、**去飽和**，顏色照原本的上色流程（施法／引導／不可打斷／斷法就緒／蓄力都是對填充貼圖
  `SetVertexColor`）。一般施法與引導同一張，不依不可打斷換圖（秘密布林）。換材質後火花照舊在 `SetStatusBarTexture` 之後重下錨點；底色照 `bgColor`。
- **動畫材質**（2026-11-04 彩虹、11-06 宇宙星辰／閃電／熔岩／火焰、11-10 日式與台灣主題兩批共十二款；玩家問「施法條能不能多點皮膚」）：`Core/Media.lua` 的 `M.FX` 十九款
  （「MiliUI Rainbow」「MiliUI Rainbow Soft」「MiliUI Cosmos」「MiliUI Lightning」「MiliUI Lava」「MiliUI Flame」，以及第二批
  「MiliUI Sakura」櫻花、「MiliUI Seigaiha」青海波、「MiliUI Sky Lantern」天燈、「MiliUI Hakka Floral」客家花布、「MiliUI Majolica Tile」老花磚、
  「MiliUI Bubble Tea」珍珠奶茶、「MiliUI Aurora」極光，第三批「MiliUI Momiji」紅葉、「MiliUI Fireflies」螢火蟲、「MiliUI Koi Pond」錦鯉水波、
  「MiliUI Night Market」夜市霓虹、「MiliUI Flip Flops」藍白拖、「MiliUI Blue Magpie」台灣藍鵲），貼圖全是腳本算的
  （彩虹 ＝ 技能 `miliui-cdm-rainbow-texture`、其餘 ＝ `miliui-cdm-castbar-fx` 的 `fx.py`／`fx_themes.py`，`Media/miliui_rainbow*.png`／`Media/fx-*.png`；不帶 SharedMedia 那包沒授權檔的貼圖）。
  中文顯示名與下拉順序在套組名冊（`Libs/MiliUIMedia.lua`）。
  每款一張靜態圖（`tex`；櫻花／天燈／珍珠奶茶／極光／紅葉／螢火蟲／錦鯉水波／夜市霓虹／台灣藍鵲是把幾層疊好的 `-static` 那張）登記進 LSM ⇒ 本插件所有長條的材質下拉都選得到；StatusBar 是裁切不是拉伸 ⇒ 進度前進時逐段露出。
  顏色烤在圖裡 ⇒ 選到時 `BaseColor` 回白（施法色／職業色不染），蓄力階色、斷法就緒、不可打斷、打斷照舊乘上去，上色流程沒改。專注目標施法條同樣白底。
  **效果層**（`animate`，預設開；`animSpeed` 速度倍率，預設 1；設定頁這兩列與說明**只在選到動畫材質時出現**，材質下拉帶 `refreshPage`）：
  StatusBar 自己管填充貼圖的座標、填充本身動不了 ⇒ 另外疊一層：裁切框 `f.flowClip`（`SetClipsChildren`）兩點錨在條的起點與**填充貼圖的前緣**
  （跟火花同一招，錨在秘密尺寸的貼圖上、不讀幾何），框裡照 `M.FX[token].layers` 由下往上疊貼圖，全程引擎跑：
  - **捲動層**（`kind = "scroll"`）：整條寬、REPEAT 平鋪，`TextureCoord` 循環動畫往填充方向捲一整個週期（反向填充反著捲），貼圖兩端要接得起來；
    `blend = "ADD"` 的是黑底加亮；`twinkle` 另一個 BOUNCE 動畫組讓 alpha 來回（亮星閃爍）。
    **直向分量 `vy`**（2026-11-10）：同一個動畫的 `SetOffset(dir, -vy)`，一輪裡直向也捲 `vy` 個貼圖高（正＝往下飄、負＝往上升），
    貼圖直向也設 REPEAT、上下要接得起來。橫直共用一個動畫 ⇒ `vy` 只能是整數圈（不然循環接不起來；想要的直向速度靠調 `period` 與圈數湊）。
  - **序列圖層**（`kind = "flip"`）：`FlipBook` 換格；`pause > 0` 的同一個循環裡接「全亮／看不見」兩段 Alpha（閃電打一道、停一下，照天空騎術的寫法）；
    `overflow` 的貼圖往條的上緣外多畫幾倍條高、裁切框的上緣跟著加高（火舌竄出去）。
  - 兩種層各用各的貼圖池（`f.fxScroll`／`f.fxFlip`；播過 FlipBook 的貼圖座標不保證還原），序列圖再分有停頓／連續兩池（動畫組的組成不同）；
    每次 `Layout` 先全停、照登記表重設、施法中才播。速度 ＝ 每個動畫的秒數除以 `animSpeed`。
  - 各款的層：星辰 ＝ 星雲底 16 秒＋小星點 10 秒＋亮星 6 秒且閃爍（三層視差）；閃電 ＝ 電能底 2.5 秒＋八格電弧 0.4 秒打、0.4 秒停；
    熔岩 ＝ 暗紅底 6 秒＋兩層火紋 2.4／1.5 秒；火焰 ＝ 餘燼底 6 秒＋十六格火舌每秒 14 格、`overflow = 0.5`。
    第二批七款全是捲動層（沒有序列圖，每款貼圖合計 50 KB 以下）：櫻花 ＝ 柔焦底 22 秒＋兩層花瓣（15 秒／8 秒，各 `vy = 2` 往下飄）；
    青海波 ＝ 波紋底 26 秒＋波光 4.5 秒（`fx-sheen.png`，黑底加亮的一道斜光，花布與花磚也用它）；天燈 ＝ 夜空 30 秒＋遠近兩層（40 秒／22 秒，各 `vy = -3` 往上升，加亮）；
    客家花布 ＝ 花布 24 秒＋反光 6 秒；老花磚 ＝ 花磚 20 秒＋釉光 4 秒；珍珠奶茶 ＝ 奶茶底 18 秒＋珍珠 12 秒＋氣泡 30 秒 `vy = -6`；
    極光 ＝ 夜空 40 秒＋兩道光幕 14／9 秒（加亮）。
    第三批五款（同樣全是捲動層、引擎沒動）：紅葉 ＝ 深褐底 22 秒＋兩層楓葉（16／9 秒，各 `vy = 2`）；螢火蟲 ＝ 草叢夜色 34 秒＋三層螢火蟲
    （26／19／40 秒，`vy` 0／-1／2，`twinkle` 週期 1.7／2.3／1.1 秒——同一層的螢火蟲會一起明滅，所以分三層、節奏錯開）；
    錦鯉水波 ＝ 池水 24 秒＋光網 13 秒＋魚 10 秒＋光網 8 秒（魚夾在兩層光網之間；魚頭朝填充方向，反向填充時魚會倒著游，沒有處理）；
    夜市霓虹 ＝ 暗牆／招牌 a／招牌 b（閃爍 0.45 秒）／燈泡（閃爍 0.6 秒）四層**同速 26 秒**（招牌才會釘在牆上），招牌字是烤在圖裡的繁體中文
    （夜市、雞排、珍奶、滷味、蚵仔煎、豆花、燒烤、芒果冰；用思源黑體畫，字型檔不在 repo 裡）；藍白拖 ＝ 磨石子地上一排拖鞋 22 秒（單層）。
    台灣藍鵲（11-11）＝ 天空＋遠山 44 秒 → 中山 26 秒 → 一列藍鵲 9 秒 → 近山 15 秒（四層視差；鳥夾在中山與近山之間，會被近山的稜線擋住一點；
    鳥頭朝填充方向，反向填充時倒著飛）。第一版畫兩排尾羽的特寫，使用者說「先不用，或改一下讓他更有質感」——認得出是羽毛但看不出是藍鵲；
    第二版改畫鳥本身（黑頭、紅嘴、鈷藍的身體、長尾的黑帶白尖，三種飛行姿勢）加山嵐，使用者看過草稿後接。
  狀態色要露出來時壓透明：不可打斷 → 裁切框 alpha、斷法就緒 → `f.flowHost` alpha
  （各管一個布林；秘密布林餵 `SetAlphaFromBoolean(flag, 0, 1)`、明文直接 `SetAlpha`），底下填充照 `ApplyColor` 的顏色。
  層級：條 L+1 → 效果層 L+2 → 刻度 L+3（火花搬到這層，才不會被效果層蓋掉半邊）→ 文字 L+4。
  **收條前的過場不收效果層**（2026-11-10 使用者回報「唱完、中斷的瞬間圖案跳回第一格、有閃爍感」）：`FxStop` 會把貼圖座標歸零、再把層藏起來，
  露出底下那張不會動的靜態填充，圖案位置跟動畫當下不同 ⇒ 淡出那 0.3 秒像跳回起點。改成：唱完 ⇒ 邊淡出邊照播；被打斷／失敗 ⇒ `FxPause`
  凍結在當下、`FxTint` 整層染上打斷色（下一條開唱時 `ShowSparkOn` 洗回白）；真的收條（`HideBar`）才 `FxStop`。專注目標施法條同一套
  （`EndFade` 不收、`PaintInterruptedOn` 凍結＋染色）。**2026-11-11 使用者實機確認正常**（唱完淡出不跳、被打斷凍結在原位染色、下一條開唱顏色洗回）。
  ⚠ **`CreateAnimation` 的型別名是 `"TextureCoord"`**，不是 XML 標籤的 `"TextureCoordTranslation"`：給後者客戶端不報錯、回一個一般 Animation，
  `SetOffset` 是 nil（2026-11-04 實機：Layout 炸 attempt to call a nil value、流動層從沒動過）。程式兩個名字都試、拿到有 `SetOffset` 的才用，
  都建不出來就整層不用。
  **DB v15**：11-04 只有彩虹時的 `rainbowFlow`／`rainbowFlowSpeed`（一輪幾秒）搬成 `animate`／`animSpeed`（3 ÷ 秒數、貼齊 0.25、夾 0.25～3）。
  實機：2026-11-04 彩虹的預覽（明文模式）流動有跑；**2026-11-10 使用者確認四款新效果都正常**（加亮混色、亮星閃爍、電弧的停頓、火舌竄出條外、
  設定列的增減都對，序列圖開播沒有閃整張圖）。**還沒特別看過**：副本裡（秘密模式）裁切框錨在秘密尺寸的貼圖上有沒有照裁、不可打斷時效果層有沒有讓位。
  **第三批六款（紅葉／螢火蟲／錦鯉水波／夜市霓虹／藍白拖／台灣藍鵲）：2026-11-11 使用者實機確認都正常。**
  **第二批七款：2026-11-10 使用者實機確認都正常**——直向捲動的方向對（`SetOffset(dir, -vy)`：花瓣往下、天燈與氣泡往上）、
  直向 REPEAT 沒有接縫、帶 alpha 的花瓣與珍珠沒有黑邊、淺色底（花磚、奶茶）上的字讀得到、波光不過曝。
  離線草稿（畫布照同一套規則合成）跟遊戲的差異：貼圖取樣與介面縮放。
- **沒在施法**：`hideWhenNotCasting` 開著 ⇒ 容器 alpha 0；關掉 ⇒ 留一條空條。淡出、打斷停留（0.4 秒）期間算「在施法」。
- **打斷震動**（`interruptShake`，預設開）：被打斷或施法失敗時整條照暴雪自己施法條的 `InterruptShakeAnim` 抖一下（停 0.1 秒、每 0.05 秒跳一次、四段 1～2px 加總歸零）；失敗只認「目前這條」（castGUID 相符），引導中另外按技能失敗不震。
- **預覽**：設定頁頁首的按鈕，十秒假施法（明文路徑，帶假延遲），再按一次停；真的開唱就讓位；離開那一頁自動停。
- **內嵌樣本條**（2026-11-06）：設定頁「材質」正上方多一列「預覽」（`Tab_Castbar.lua` 的 `SampleRow` → 引擎 `CB.CreateSample`），一條自己循環填滿（3 秒一輪、滿了停 0.6 秒）的假施法條，換材質／動畫當場看得到，不用去畫面上找那條真的。**跟畫面上那條是同一批函式、同一個呼叫順序、同一套疊層**（使用者同日連續指定：「樣式的套用方式和實際要一樣，這樣我順便能看樣式或上色有無錯誤」「同一批函式且呼叫順序與畫面疊層之類的都要一模一樣」）。為此引擎裡跟畫面有關的函式都改成收 `(h, st)`——`h` 是那一條的框、`st` 是它的施法狀態表（畫面上那條是 `f`／`S`，樣本是另一個框＋自己的小表）：零件 `BuildParts(h)`、版面 `LayoutParts(h, st, cfg, W, H)`（層級、錨點、效果層、火花、刻度與延遲區都在裡面；`CB.Layout` 只剩算寬高＋叫它）、`PaintNameOn`、`PaintColorOn`／`BaseColor(st)`／`EmpowerStage(st)`、`DrawMarksOn`／`PlaceMark`／`HideMarks`、`ShowSparkOn`、效果層 `CB.FxHost(h, bar)` 與 `FxSetup／FxAnchor／FxPlay／FxStop／FxHideAll`；原本的 `ApplyColor／SetName／ShowSpark／CB.DrawMarks` 變成對 `f`／`S` 的一行包裝。樣本的 `st` 餵的就是頁首預覽（`CB.StartPreview`）餵給 `S` 的那幾格（一般的可打斷施法、帶假延遲 120ms），`Refresh` 照「`CB.Apply` → `CB.Layout`，接著 `StartPreview`」的順序叫，每幀照 `PlainOnUpdate`。所以實際會發生的樣本都照演：「斷法就緒時染色」開著、斷法又就緒時染色且動畫讓位；延遲區照畫；改任何設定時動畫從頭播（畫面上那條施法中改設定也是這樣）。跟畫面上不一樣的只有：寬放不下縮到表單可用寬、高上限 `CB.SAMPLE_MAX_H`（24；列高固定，上下留的空間夠火舌竄出去），以及它是循環的。**要改畫法就改那批共用函式，不要在樣本裡另外寫。** 離線測試 `Tests/CastbarSample_test.lua`（假的框把兩條樣本真的建出來、每種狀態跑一輪，連疊層的層級一起驗——那批函式畫面上那條也在用，這支同時是它們唯一的離線覆蓋）。

### 專注目標施法條（`Modules/FocusCastbar.lua`、`Options/Tab_FocusCast.lua`，2026-10-15）

專注目標在唱什麼。做法照套組的專注目標助手（MiliUI_Focus）那條施法條搬過來，引擎（框、秘密模式、版面、材質）
跟玩家施法條同一套，但**兩條刻意分開寫**：玩家那條有引導刻度／延遲／蓄力／隱藏暴雪條，這條沒有；這條多的是
「我能不能斷」三態上色、重要法術發光＋「!」、被打斷時印斷法者。純函式（時間文字 `CB.FormatTime`、截字 `CB.Truncate`、
材質 `CB.SetFillTexture`、`CB.SecretsActive`、`CB.TimerDir`）直接用玩家施法條的。

- **面板 key `focuscast`**（存檔內容，不要改名）：`DB.PANEL_KEYS`／`DB.PANEL_ORDER`（排在施法條後面、下一招圖示前面）、
  `profile.focuscast`（`FocusCastDefaults`）、`STACK_RANK.focuscast = 4.5`、`Vis.EvaluatePanel` 跟施法條同一條
  （`hideWhenNotCasting` 且沒在施法 → 0；`PanelAlpha` 問 `ns.FocusCastbar.IsActive`）、左欄「專注目標施法」在施法條底下。
  **預設關**（2026-10-16 使用者改口；10-15 那版預設開、已寫進存檔，`MIGRATIONS[12]` 值閘翻回關）。舊存檔沒有這張表 ＝ 合併預設值補上（關著）。
- **預設錨在施法條上方**（`anchor = { to = "castbar", BOTTOM → TOP }`，使用者指定）。錨定視窗照舊可以改成施法條下方、
  核心技能、單位框……別的東西照排開讓位：預設畫面由下而上是核心 → 資源條 → 自訂列 → 施法條 → **專注目標施法條** → 增益圖示。
  寬 0 ＝ 跟核心技能第一列同寬（`Bars.AutoWidth`：錨在施法條上拿不到第一列寬，退回核心技能）。
- **跟玩家施法條分得開的兩樣**（使用者 2026-10-16 指定，不靠顏色也認得出這不是自己的條；兩個預設開）：
  - **施法者名字**（`showCaster`）：法術名前面印「張三：治療鍊」（`FC.DisplayName` 純函式；分隔是語系字串 `L[": "]`）。
    `UnitName("focus")` 受限內容是秘密字串：只串接、只交給 SetText；截字只截法術名、名字過長先不管（使用者定案）。
  - **條尾斷法圖示**（`showKick`）：圖示的對邊一顆自己的斷法技能圖示（`Modules/Interrupt.lua` 挑的那顆，明文）＋冷卻轉圈，
    跟圖示同大小同間距、沒有斷法的專精不畫不佔寬（`FC.KickSpell`）。冷卻餵 `GetSpellCooldownDuration(id, true)` 的 duration 物件給自己的
    Cooldown 框（`SetCooldownFromDurationObject`，不畫數字／邊緣／閃光，轉圈色照主題 `icon.swipeColor`），圖示 alpha 餵 `IsZero()` 的布林
    （就緒 1、冷卻中 0.55；秘密走 `SetAlphaFromBoolean`）。重餵時機：開唱、`SPELL_UPDATE_COOLDOWN`（條顯示著才做事）、預覽、套用設定、
    留空條時；法術書／天賦／專精／寵物變了重排（有無、圖）。
  - **材質預設「MiliUI Satin」**：套組自製的 `Media/miliui_satin.png`（技能 `miliui-satin-texture` 的 Pillow 腳本畫的：上緣高光往下壓到平台的
    純灰階漸層，使用者拍板不要 TukTex 那層雲狀明暗、也不帶別人的檔；單位框架／傷害統計／滑鼠提示／外觀各帶一份同一張圖），
    `Core/Media.lua` 登記進內嵌 LSM 並在解析時先認自己的名字。曾經自帶 TukTex 一天（v10）、第一版叫 Glass，`MIGRATIONS[11]` 值閘把存檔裡那兩個名字換掉。
    玩家施法條維持暴雪漸層，兩條質感不同。
    ⚠ 新檔案要整個重開遊戲 LSM 才認得（解析不經 LSM，條本身照畫）。
- **顏色三態**（`colors.ready`／`cd`／`immune`，同專注目標助手的預設：金／橘／灰）：`cd` 起底 → 我方斷法就緒
  （`Modules/Interrupt.lua` 的 `IsReady`，可能是秘密布林，只餵 `EvaluateColorValueFromBoolean`）蓋成 `ready` →
  不可打斷（秘密布林同上；`UNIT_SPELLCAST_(NOT_)INTERRUPTIBLE` 事件的明文值優先）蓋成 `immune`。被打斷紅（`colors.interrupted`）。
  沒有斷法的職業整條就是 `cd` 色（跟專注目標助手一樣）。
- **重要法術**（`glowImportant`、`bangImportant`，預設開）：判定 `C_Spell.IsSpellImportant(spellID)`，spellID 與回傳值都可能是秘密值。
  發光永遠開著、掛在自己的宿主框（`f.glowHosts[style]`，level +20）上，秘密布林只餵宿主的 `SetAlphaFromBoolean`；
  「!」版的名字是另一顆 FontString（`f.bangText`，疊在 `nameText` 上），兩顆 alpha 互補（`SetAlphaFromBoolean(important, 1, 0)` ／ `(important, 0, 1)`）。
  樣式 `glowStyle`：像素跑線（條外框，2px 往外推 1px）／自動施放閃點（條外框）／觸發發光（圖示）；引擎 vendor 的 `MiliUIGlow`，`Start` 系列失敗（pcall）就不亮。
  施法結束、被打斷、換樣式都 `StopGlow`。
- **可斷法發光**（`glowKick`，預設開；`kickGlowStyle` ＝ `halo` 光暈｜`sweep` 流光｜`pulse` 脈衝；`colors.kickGlow`；2026-11-07）：
  專注目標在唱可以斷的法術時整條亮著。三款是共用發光引擎的 `BarGlow`（`Libs/MiliUIGlow`，長相與規矩看那包的 README）。
  跟重要法術發光同一招：發光掛在自己的宿主框（`h.kickGlowHost`，蓋滿整條、level ＋19）上、整段施法都開著，「不可中斷」的布林
  只餵宿主的 `SetAlphaFromBoolean(ni, 0, 1)`；明文的不可中斷連開都不開。`PaintKickGlowOn(h, ni)` 在開唱、頁首預覽、
  `UNIT_SPELLCAST_(NOT_)INTERRUPTIBLE`、套用設定時叫；被打斷、淡出、收條時 `StopKickGlowOn`。柔邊貼圖借邊緣陰影那張
  （`SH.EDGE_SHADOW`），尺寸由 `LayoutParts` 記在 `h.glowW`／`h.glowH`（發光引擎不讀框）。設定頁兩條樣本都會亮
  （頁首那條在「可斷」的狀態下；「可斷法的施法」小節另有一條 `KickSampleRow`，只看這一節的效果）。**三款的長相與秘密模式都未實機。**
- **開唱震動**（`shakeMode`，預設 `kick`；秒數 `shakeTime` 0.1～3、預設 2；2026-11-07，11-08 使用者實機驗過後改預設並加秒數。
  11-06 那版叫 `castShake`、預設開、固定 0.3 秒，當天撤回）：整條震一下（每 0.05 秒跳一次、六段一組的位移反覆；
  動畫組刪不掉也不能增減段數 ⇒ `MakeShake` 一次建滿 3 秒的段數，`PlayShake` 照秒數把用不到的段設成 0 秒）。
  - `always`：每次開唱都震，不分可不可以斷——`GoShakeOn` 直接播本尊的 `h.shake`，沒有秘密值的事。
  - `kick`：只震可以斷的施法（2026-11-08 使用者在副本實機驗過：管用）。可不可以斷在受限內容是秘密布林，而位移類 API
    （`Translation:SetOffset`／`SetPoint`／`SetScale`）的 `SecretArguments` 都是 `AllowedWhenUntainted`，插件餵不進秘密值
    ⇒ 沒辦法「可斷才位移」。做法是「!」版名字那一招放大到整條：`BuildTwin` 多建一條一模一樣的**分身**（`f.twin`，`f` 的兄弟框、
    同一支 `BuildParts`／`LayoutParts`），震動掛在分身上、每次開唱都播，本尊與分身的 alpha 餵同一個布林、互補
    （可斷 ⇒ 看到在震的分身；不可中斷 ⇒ 看到沒動的本尊），震完分身藏起來、本尊 alpha 回 1。
    三步 `ArmShakeOn`（開唱一開始）→ `GoShakeOn`（畫完）→ `EndShakeOn`（震完／收條／被打斷／下一次開唱）；**從 Arm 到 Go 之間
    畫到 `f` 的東西一律經 `Each(f, …On, …)`**，分身才會跟本尊長得一樣——之後這條多畫什麼新東西，記得也走 `Each`，
    不然震的那 0.3 秒會少一塊。明文模式（脫戰、頁首的「預覽」）走同一條路；明文的不可中斷連分身都不開。
  - 兩種模式下，施法中途變成可以斷（`UNIT_SPELLCAST_INTERRUPTIBLE`，事件名稱是明文）都直接震本尊（`JoltOn`）。
  - 設定頁的樣本每循環一次（3.6 秒）算一次開唱（`s:Jolt()`）。⚠ 樣本跟畫面上那條**不一樣**的地方：`kick` 在樣本上是直接震自己
    （樣本的狀態是明文），看得到的只是「震起來的樣子」，分身那條路要到戰鬥中才驗得到。
- **被打斷**（`showInterrupter`，預設開）：`UNIT_SPELLCAST_INTERRUPTED` 第 4 參數／`CHANNEL_STOP` 第 4／`EMPOWER_STOP` 第 5 是 interrupterGUID（只比 nil）。
  凍結滿條變紅、名字換「已打斷」、右側 `timeText` 印斷法者（`UnitNameFromGUID` ＋ `GetPlayerInfoByGUID` 的職業 → `C_ClassColor`；
  **職業是秘密字串就白字**，秘密值不能當 table key、`SetTextColor` 不收秘密值），停留 1 秒再淡出（玩家施法條是 0.4 秒；這條要讀得到名字）。
  下一次開唱先把 `timeText` 的顏色還原成白。
- **專注目標換了**（`PLAYER_FOCUS_CHANGED`）：新的正在唱就直接接上、沒在唱就收條；預覽中不蓋掉。重載時專注目標正在唱也接得上（Init 延一幀 Refresh）。
- **沒有專注目標時補位顯示當前目標**（`targetFallback`，預設開，2026-11-22；使用者不要目標、專注目標各一條——戰鬥中分不出哪條是誰）：
  這條一次只看一個單位（檔內的 `UNIT`，`FC.Unit()`）。`PickUnit`：專注目標存在且活著 → `focus`；否則當前目標可攻擊 → `target`；都不是 → `focus`（閒置）。
  `SyncUnit` 換單位時把施法事件**整批改登記**到新單位——不同時聽兩個再比對（unit token 受限內容是秘密字串）。重挑時機：`PLAYER_FOCUS_CHANGED`、
  `PLAYER_TARGET_CHANGED`（看著專注目標時換目標不動這條）、專注目標的 `UNIT_HEALTH`（只抓死了／活了，一幀最多排一次；條關著或補位關著不登記）、`FC.Apply`。
  只補可攻擊的目標；專注目標本身不過濾。音效在專注目標助手、只對專注目標響，補位不響。`/mcdm debug` 那一行印現在的單位。
- **事件**施法事件全部 `RegisterUnitEvent(…, UNIT)`、處理器只轉手 `ns.Defer`；unit 參數不比對（受限內容 unit token 可能是秘密字串）。
  `FAILED`／`STOP` 不分「哪一條」（別人的 castGUID 沒有理由比對）。沒有延遲條、沒有刻度、沒有蓄力分階（`DELAYED`／`CHANNEL_UPDATE` 只重設計時）。
- **音效留在專注目標助手**（那邊獨立於施法條開關；12.1 起音效不能依斷法狀態挑），這裡不另做一份。
- **跟專注目標助手（MiliUI_Focus）的分工**：公開 API `MiliUI_CooldownManager.FocusCastBarActive()`（這條開著就 true，不管專注目標在不在）＋
  事件 `FocusCastBarChanged`（開關／設定套用時廣播）。專注目標助手的 `Modules/CastBar.lua` 問它決定自己那條要不要讓位（`Monitoring()`），
  設定頁「施法條」分頁在開關底下多一行黃字說明被接手了。兩邊都裝的人預設只會看到這一條。
- **預覽**：設定頁頁首的按鈕，十秒假施法（明文路徑、當重要法術：看得到「!」與發光），再按一次停；專注目標真的開唱就讓位；離開那一頁自動停。
- **內嵌樣本條＋六顆狀態按鈕**（2026-11-06）：設定頁「材質」正上方（`Tab_FocusCast.lua` 的 `SampleRow` → 引擎 `FC.CreateSample`）。樣本是一條自己循環填滿的假施法條，**零件、版面、上色、發光、名字、斷法圖示、打斷畫面全部是畫面上那條用的同一批函式**——`BuildParts(h)`／`LayoutParts(h, cfg, W, H)`（`Build`／`FC.Layout` 也是叫它們）、`PaintColorOn(h, ni, ready, has)`、`ShowGlowOn／StopGlowOn(h, …)`（亮著哪一種記在 `h.glowShown`，不再放 `S`）、`PaintNameOn`、`PaintKickIconOn／PaintKickReadyOn`、`PaintSpellTargetOn／ClearSpellTargetOn`、`PaintInterruptedOn(h, who, class)`；原本的 `ApplyColor／ShowGlow／SetName／…` 變成 `…On(f, …)` 的一行包裝。另加 `ShowSparkOn(h)`。樣本只是另一個框、只負責餵明文的假狀態，**`Paint` 裡的呼叫順序照 `StartDisplay`／`StartPreview` 一支都不換位置**（圖示 → 名字 → 發光 → 時間清空 → 施法目標 → 斷法圖示 → 上色 → 火花；被打斷是接在一次開唱後面再叫 `PaintInterruptedOn`，畫面上也是唱到一半才被斷），疊層就是 `LayoutParts` 設的那一套（發光宿主 L+20），所以它同時是「樣式有沒有套對」的檢查（使用者指定：套用方式、呼叫順序、疊層都要跟實際一模一樣）。按鈕兩排、選中＝primary：第一排四選一 `s.state`（斷法就緒／斷法冷卻中／不可中斷／已打斷；打斷＝滿條、打斷色、「已打斷」、右側印自己的名字與職業色），第二排各自開關 `s.glowOn`／`s.bangOn`（這個法術算不算重要法術，發光與「!」各餵各的）。**設定關著的東西樣本也不畫**（`glowImportant`／`bangImportant` 關著時那顆按鈕壓暗、按了沒有畫面——實際上也不會出現）。發光有簽章（樣式、顏色、尺寸），變了才先停再開。斷法圖示的冷卻轉圈不演（沒有真的冷卻可餵），只有就緒亮／冷卻中暗。層級因為下一條多了兩層：底 L → 條 L+1 → 效果層 L+2 → 火花 L+3（`h.top`，原本火花是條自己的貼圖，會被效果層蓋掉半邊）→ 文字 L+4。
- **動畫材質的效果層**（2026-11-06，使用者要求這條也要有動畫）：整套借玩家施法條的——`CB.Fx = { Wanted, Setup, HideAll, Anchor, Play, Stop, Alpha }`（Castbar.lua 把那幾支 local 露出來）＋`CB.FxHost(h, bar)`，宿主各一份、貼圖池各用各的。`BuildParts` 建宿主，`LayoutParts(h, cfg, W, H, casting)` 尾巴設層（`h.fxOn` 記開著沒有；`casting` ＝ 正在唱就直接接著播），`ShowSparkOn` 開唱時播，`HideBar`／`EndFade`／`PaintInterruptedOn` 停。設定多 `animate`（預設開）／`animSpeed`（預設 1），設定頁那三列只在材質是動畫材質時出現（`FxRows`，同施法條頁；材質下拉帶 `refreshPage`）。**狀態色怎麼跟動畫並存**：圖自己的顏色＝「可斷法、我方斷法冷卻中」那一態（底色白；沒有斷法的專精永遠是這一態）；斷法就緒與不可中斷時**動畫照播、整層染上狀態色**——`PaintColorOn` 尾巴叫 `CB.Fx.Tint(h, r, g, b)`，把每一層的頂點色設成跟填充貼圖同一個顏色（可能是秘密數字，只交給 `SetVertexColor`；各層登記的 alpha 記在 `L.alpha`、染色時一起帶，不然被洗成 1）。第一版照玩家施法條的規則做成「那兩態效果層讓位」，使用者 2026-11-06 選了「照播並染色」；**玩家施法條維持讓位**（它的斷法就緒染色是選用的）。多色材質染黃／染灰後會變濁、不可中斷只是整條變暗，這點已經先講過。
- `/mcdm debug` 多一行「專注目標施法條：…」（狀態、秘密模式、明文時間軸、發光樣式、alpha）。
- 離線測試 `Tests/FocusCastbar_test.lua`（預設值／面板登記／顯示條件／排開）；樣本條與共用的上色／發光／名字／打斷畫面在 `Tests/CastbarSample_test.lua`。

### 公開 API（契約：回傳形狀之後不改）

全域表 `MiliUI_CooldownManager`（`Api.lua`）。呼叫端一律處理 `nil`（本插件沒載入完、互斥偵測成立、那一項不存在）。
回傳的表是**設定檔裡的參照**：唯讀、不長期持有（換設定檔之後就是另一張）。

| 函式 | 回傳 |
|---|---|
| `GetResourceColors(key)` | `{ color = {r,g,b,a}, chargedColor = {…}\|nil, chargedEmptyColor = {…}\|nil }`；沒有這個資源、設定檔還沒載入 → `nil`。key 見下 |
| `GetResourceConditions(key)` | 規則陣列（形狀見 `Modules/ResourceConditions.lua` 檔頭，與單位框架相同）；沒有規則 → `nil` |
| `GetResourceBarFrame(powerType)` | `Enum.PowerType`（或資源 key 字串，給沒有 PowerType 的資源：`"Stagger"`、`"IgnorePain"`、`"Ironfur"`、`"EbonMight"`…）→ 資源條上那一列的框；沒有這一列、玩家關掉、整條關掉（容器藏起來）→ `nil`。載入條件／淡出造成的 alpha 0 不算藏（框還在，錨在上面的東西不必換錨點） |
| `GetBarFrame(key)` | 容器框 `MiliUICDM_Bar_<key>`（四條檢視器、自訂群組、`resources`、`pips`、`custombars`、`castbar`、`focuscast`、`assistIcon`、`skyriding`）；還沒建 → `nil` |
| `FocusCastBarActive()` | 專注目標施法條有沒有在接手（開著就 `true`，不管專注目標在不在；引擎沒起來 → `false`）。套組的專注目標助手拿它決定自己那條要不要讓位 |
| `IsReady()` | 引擎是否已經認領好四條檢視器（布林）。問資源顏色／條件不必等它：設定檔載入前那兩支自己回 `nil` |
| `RegisterCallback(event, key, fn)` | 訂閱事件，開放 `"ResourceStyleChanged"`（資源顏色或條件規則變了：資源條頁的套用、換設定檔、換專精，合併 0.2 秒，不帶參數）與 `"FocusCastBarChanged"`（專注目標施法條的開關／設定套用，不帶參數）。同一個 key 再登記＝換掉；成功回 `true`，事件不開放回 `false`。`fn` 拋錯會被隔離 |
| `UnregisterCallback(event, key)` | 取消訂閱 |

資源 key（存檔內容，不要改名）：`Mana`、`Rage`、`Energy`、`Focus`、`RunicPower`、`LunarPower`、`Maelstrom`、`Insanity`、`Fury`、
`HolyPower`、`ComboPoints`、`Chi`、`SoulShards`、`ArcaneCharges`、`Essence`、`Runes`、`MaelstromWeapon`、`TipOfTheSpear`、`SoulFragments`、
`Icicles`、`DevourerFragments`、`Stagger`（顏色多 `moderateColor`／`heavyColor`／`tier3Color`／`tier4Color`）、`IgnorePain`、`WhirlwindStacks`、`SweepingStrikes`、`Ironfur`、
`EbonMight`、`ArcaneSoul`。

### 設定頁

- **資源條**（2026-10-03 P6 起的版面）：上面三顆分頁鈕「職業資源／自訂格子／自訂列」（自訂列 2026-10-13 加，內容見「自訂列」一節）。
  - **職業資源**：顯示 → **這個專精要顯示哪些**（新資源自動列出；每列勾選框＋上移／下移＋「設定…」；勾選存在目前專精底下
    `rows[specID][key]`）→ 版面（寬、列距（-1～12；-1 ＝ 相鄰兩列共用 1px 邊）、文字偏移、格距、填充方向）→ **外觀（所有資源的預設）**（材質、背景材質、填充透明度、平滑、
    數值文字、字型、字級；說明列「每種資源可以在自己的設定裡改用不一樣的外觀」）→ 載入條件 → 錨定（資源條自己的）→
    恢復預設（連自訂格子的清單與 `profile.pips` 一起清）。表單照「形狀」快取（專精、候選清單（含順序）、自訂格子清單、
    資源條與自訂格子各自有沒有錨定、錨定圖）。
  - **每種資源的設定視窗**（`Options/ResourceSettings.lua`，`ns.ResourceSettings.Open(key)`）：標題是資源名（有對應法術的前面放它的圖示），
    寬 540、高最多 560（內容少就縮），置中、ESC 關、關設定視窗／換專精／換設定檔／離開資源條頁／切到自訂格子分頁時關；
    一次只開一個。非強制回應（DIALOG 300，同逐法術面板），血量門檻彈窗蓋在它上面、跟著它關。內容是 `Specs.BuildForm` 的表單放在捲動容器裡：
    - **版面**：高（`heights[key]`，滑桿 1～30，同 `R.HEIGHT_MIN／MAX`）＋**整組版面逐列另設**（2026-10-12，使用者指定「分級、各自的設定最優先」）：
      寬（0 ＝ 跟資源條；比別列窄的列**置中**，位移貼整數像素；面板寬＝最寬的列）、列距（這一列與上一列的間距，第一列不適用）、
      文字偏移（逐欄位退回全域：只存 x 時 y 照全域）、分段間距（只有分段的列：點數型、引擎寫的層數列；鐵鬃是剩餘時間條、沒有）、填充方向（征戰聖擊有自己的、不出）、
      顯示數字。**「跟隨資源條的版面」**（`style[key].followLayout`，沒存＝跟；跟外觀的勾同一套）：勾著時寬／列距／文字偏移／分段間距／填充方向蓋遮罩、顯示全域值；
      取消才讀自己存的（`R.LAYOUT_FIELDS`：純量走代理表、textOffset 回合併表；寬與列距不經代理表，`Relayout` 在列層讀 `R.KeyWidth`／`R.KeyRowSpacing`，
      列從面板頂端用累計 y 擺、不互相鏈結）。沒存＝全域值（控件顯示的也是），右鍵重設＝清掉＝回全域。高與顯示數字是這一列獨有的，不在跟隨之列。自訂格子（Pips）照舊只讀全域版面。
      文字偏移的 X／Y 兩格要顯示退回全域的值：共用層 `Controls.lua` 的 numbers 控件多收 `field.get`／`field.set`（同 spec.get 的約定）。
    - **外觀**：「跟隨資源條的外觀」（`style[key].follow`）＋同一組七個控件但讀寫 `style[key].*`（平滑只有連續條、
      不印數字的征戰聖擊沒有數字那三列）。跟著時那幾列各蓋一層暗色遮罩（`Specs` 的 `disabled` 機制，每次套用重判，
      擋點擊也擋右鍵重設）、顯示全域值；取消勾選時沒存過的欄位照樣顯示全域值，改了才寫進 `style[key]`；
      右鍵「重設為預設」＝清成 nil ＝回到全域值。「跟隨」切換不換表單。
    - **文字**：法力的數字格式／百分比、血量的百分比、血量與醉仙緩勁的數字格式（跟法力同一格，說明列寫明）、
      符文「符文上的數字」「排隊中的符文也算」、秘法靈魂「長條上的數字」。欄位都留在原處（`manaAbbrev`…）。
    - **顏色**：主色＋各資源原本在「顏色與條件」那一段的東西整段搬來（連擊點數充能色、醉仙緩勁的中度／重度色、門檻、
      第 3／4 段（標籤是門檻本身、Refresh 時重寫）與滿條上限、氣漩「摺成 5 格」＋溢出色、征戰聖擊的底色／填充方向／
      隱藏追蹤量條＋紅字、血量的職業色／門檻換色＋門檻編輯器按鈕（寫目前筆數）、無視苦痛／碎片零頭／精華／鐵鬃／
      引擎寫值／剩餘時間條的說明列），接著**條件規則**（`ResourceConditionsUI.Append(list, { key })`，只這一種資源、
      沒有「編輯對象」下拉；`R.SupportsConditions(key)` 為假的改放原本那句「引擎寫值／條件不適用」）。
    - 表單照形狀快取（key、條件規則的結構、氣漩摺不摺、征戰聖擊在不在追蹤量條）；增刪規則延一幀換一份，
      上緣不動、捲動位置保留。套用跟資源條頁同一套（`Resources.Apply`＋`Pips.Apply`＋`NotifyResourceStyle`＋編輯模式刷新），
      之後資源條頁開著就 `RefreshForm()`；資源條頁改了全域外觀也回頭叫視窗 `Refresh()`（跟著時顯示的是那邊的值）。
  - **自訂格子**：最上面整組開關；目前專精的清單：每筆一張卡（名字＋圖示＋種類＋「刪除」（確認窗），拖標題列排序、
    點標題列摺疊）、顏色＋層數上限、高、顯示時機、數字（開關／大小／字型／描邊）；「＋ 新增格子」→ 選「法術充能／光環層數」（兩顆按鈕滑過有
    GameTooltip：標題＋白字說明與舉例；`CreateChoicePopup` 不回傳按鈕，照按鈕字從彈窗子框認回來掛 OnEnter／OnLeave，彈窗 OnHide 一起收提示）
    → 輸入 ID（層數多一欄上限）→ 驗證：`C_Spell.GetSpellInfo`、充能要 `GetSpellCharges` 不是 nil、同專精不收重複，錯誤寫在彈窗裡的灰字列；
    底下小節「位置與錨定」＝ `Specs.Anchor("pips", { other = true })`（摘要＋「設定」鈕開錨定視窗，寫進 `profile.pips`）＋「跟核心技能一起淡出」＋
    自訂格子自己的載入條件。
  套用時 `Resources.Apply()` 與 `Pips.Apply()` 都叫（自訂格子沿用全域外觀）。
- **施法條**：顯示、隱藏暴雪施法條、版面（材質多一項「暴雪施法條」）、顏色（含蓄力四階、斷法就緒）、圖示、文字（名稱最多字數、時間格式）、
  效果（火花、刻度、延遲）、沒在施法時隱藏、錨定、恢復預設。

## 天空騎術（`Modules/Skyriding.lua`、`Options/Tab_Skyriding.lua`，2026-10-06）

取代套組原本另裝的天空騎術插件（資料夾 `Falcon`，已從套組移除）：四列（速度條、旋轉急衝、活力、重新振作）＋旋轉急衝圖示。
**那支插件沒有授權，一行程式都沒有搬**，只用遊戲事實（法術 ID、API、數值）；畫法照資源條（材質、暗底 `R.DIM`、1px 黑邊 `R.Edges`、
格寬 `R.SegCell`、寬度 `R.Width`）。左欄一頁「天空騎術」（頁名用暴雪官方譯名：GlobalStrings `ACCESSIBILITY_ADV_FLY_LABEL`
＝ zhTW「天空騎術」、zhCN「驭空术」）。設定在 `profile.skyriding`（跟著設定檔走、不分專精；`Core/DB.lua` 的 `SkyridingDefaults`，
舊存檔合併預設值補上、不遷移）。法術名（活力、重新振作、旋轉急衝、快意翱翔、貼地飛掠）執行期讀 `C_Spell.GetSpellName`，語系檔只當備用。

- **顯示**（`SR.Evaluate` 純函式，`SR.Active` 讀 API 後交給它；同一幀只讀一次）：全部成立才顯示——
  這次登入沒有因為舊插件還載著而停用（`ns.falconBlocked`）、開著而且四列至少一列開著、不在德比賽跑（`UnitPowerBarID == 650`）、
  在天空騎術（專用動作條 `GetBonusBarIndex() == 11 and GetBonusBarOffset() == 5`，或 `canGlide` 明文 true 而且能量條 ID ≠ 0）、
  沒有「地面上（`isGliding` 不是明文 true）而且充能全滿而且 `hideGroundedFull`（預設關，沒存＝關）」。**讀到秘密值或讀不到一律當不成立**（寧可少顯示，不誤藏冷卻管理器）。
  `Vis.EvaluatePanel` 的 `skyriding` 分支照 `Snapshot.skyridingPanel`；編輯模式中全亮（舊插件還載著時例外：編輯模式也是 0）。
- **藏起冷卻管理器**（`hideCdm`，預設開）：`Snapshot.skyridingHideCdm`（面板顯示中＋開著）成立時，`Vis.Alpha`（每一條，含自訂群組）
  與天空騎術以外的每個面板（`PanelAlpha`）都回 0。加在既有限制的前面，**不寫進每條的 `visibility` 表、不改存檔**；編輯模式中不套用。
  快照讀 `SR.Shown()`（上次 `SR.Refresh` 判斷的結果，不重讀 API、不拿 GetTime 當快取鍵）；狀態一變（`SR.Refresh` 發現換了）叫 `Vis.Later()` 整套重套。
- **接力**（`placement = "relay"`，預設）：跟接力對象輪流出現在同一個位置。接力對象 `relayTo`：`essential`（核心技能，預設；2026-10-11 應玩家要求，
  天空騎術時冷卻管理器本來就藏起來，直接佔核心技能那塊）｜`resources`（資源條，原本的行為）。`SR.RelayTarget` 清洗（不認得＝essential）、`SR.RelayTo()`（不是接力回 nil）；
  設定頁「位置」下拉三選一（`SR.PlacementValue`／`SR.SetPlacement`：essential｜resources｜standalone），右鍵重設連 `relayTo` 一起清。
  下面寫「資源條」的地方換成接力對象都成立（`B.SkyRelayTo`、`EditMode` 的 `FollowsKey`／覆蓋層條名、`Specs.Anchor` 的灰字都看對象）。
  ⚠ 接力核心技能而「藏起冷卻管理器」關著時，面板會疊在核心技能上（設計如此，跟接力資源條同理）。
  - 錨定（`Core/Bars.lua` 的 `PlaceContainer`、決定在 `SR.RelayPlace`）：容器貼資源條容器的**固定邊**（資源條的錨點 `B.AnchorPoint("resources")`，預設 `BOTTOM` 對 `BOTTOM`，(0, 0)），忽略自己存的 `anchor`／`pos`。
    比資源條高時往資源條長的方向多出去（TOP 對 TOP 的話多出來的那截會往下壓到核心技能）。
    資源條關掉或收合（`enabled`／`StackSkip`，不讀框的幾何）⇒ 改用資源條自己的錨定設定（同樣的 to／point／relPoint／x／y）；
    資源條也沒錨定（或錨定指回天空騎術）⇒ 資源條的 `pos`，貼在資源條的錨點那一邊（`BOTTOM`）。資源條的結構一套完（`ApplyOne`，含關掉那條路）就跟著重貼天空騎術。
  - **不參與排開**：不進 `StackKeys`；`AnchorCfg` 把它當不存在（不能當別人的排開／錨定目標，錨在它身上的改用自己的 pos）；錨定候選不列它。
  - 編輯模式：沒有自己的覆蓋層、選取框、點擊層，不能拖、不能方向鍵微調（`EM.Dormant`，閒置面板共用）；資源條覆蓋層的條名寫成「資源條＋天空騎術」。
    拖資源條時對齊目標不算它（`FollowsKey` 把它當跟著資源條走）。編輯模式中兩者的預覽疊在同一個位置。
  - 接力對象那一頁「錨定」節最後一行灰字說明這個位置會被接手（`Specs.Anchor`）。
- **獨立擺放**（`standalone`）：一般的面板（自己的 `pos`／`anchor`、可拖、磁吸、可錨到別條、參與排開；`STACK_RANK` 1.5，緊貼資源條外面）。
  錨定候選排最後。從接力切過來時 `SR.SetPlacement` 用 `EditMode.ReadPos` 把目前的螢幕位置存成 `pos`（留在原地）。
  兩種模式互切走 `Bars.SkyPlacementChanged`：先拆掉天空騎術與貼在它身上的條，那些條先照新規則貼、天空騎術最後貼，再整疊結構級重排。
- **資料**（2026-10-06 第二階段，四列＋逐列設定）：`order`（由上往下的順序，`DB.Atomic`：整張一個值、不跟預設逐格合併；
  `SR.Order` 清洗：認得的照存的順序、重複只留第一個、缺的照預設順序補在後面、不認得的丟掉）＋`rows.<key>`：
  `enabled`、`height`（1～40）、`texture`／`bgTexture`（`INHERIT`＝跟資源條頁；背景另有 `FILL`＝跟這一列的前景材質）、`bgColor`（含透明度，預設＝`R.DIM`）、
  前景色（速度 `colors.low／skim／thrill`；旋轉急衝、重新振作 `color`；活力 `color`＋`speedColor`＋`secondWindColor`）、
  `text = { show, anchor（LEFT／CENTER／RIGHT）, x, y, font（INHERIT＝主題通用字型）, size, color }`；活力另有 `textSource`（vigor｜secondWind）；
  旋轉急衝另有 `fx`、`shake`、`icon = { mode, size, side }`（圖示，原本在面板層的 `surge`／`surgeSize`／`surgeSide`）。面板層只剩
  `enabled`、`placement`、`hideCdm`、`hideGroundedFull`、`pos`／`anchor`、`width`、`gap`、`strata`。
  - **發佈前的欄位搬家**（`SR.Upgrade`，純函式、冪等）：第一階段的欄位（`speedOnTop`、`showSpeed`、`showCharges`、`surgeBar`、三個高、`speedText`、
    `speedColorOnCharges`、`surgeFx`、`surgeShake`、`chargeText*`、`colors`、`surge`／`surgeSize`／`surgeSide`）只在開發者自己的存檔裡，
    **不走 DB 遷移鏈**：`SR.Init`、`SR.Apply`（`ProfileChanged`：換設定檔、匯入、複製都會到）、設定頁與每列設定視窗開啟時跑，
    看到舊欄位就搬進 `rows`／`order`（舊欄位為準）再清成 nil。`speedOnTop = false` ⇒ 活力排最上；舊速度文字的貼邊內縮換成 x ±3；
    舊的重新振作色兩個去處各複製一張表；**旋轉急衝圖示一律設成關**（舊存檔可能留著舊預設 `cooldown`，使用者指定），只在看到舊欄位那一次強制。
    之後的小改動用 `cfg.rev` 記做到第幾步（**rev 不放進預設值**，不然合併預設值先補上它、步驟就永遠跑不到）：
    rev 1 ＝ 旋轉急衝預設高 6 → 12（還是 6 的才改，調過別的值不動）。
  - 列名：速度條用語系檔；其餘三列執行期讀法術名——充能那一列是 372608 的名字（zhTW「向前疾衝」，使用者指定，不叫資源名「活力」）。
- **畫法**：容器錨點 `TOP`。寬 0 ＝ 核心技能第一列寬（`R.Width`）。`SR.Geometry` 照 `order` 走過開著的列依序往下排、列與列之間加 `gap`，
  回 `rows[key] = { y, h }`、`list`、`h`；關掉的列不佔高也不多一段間距；四列都關 ＝ `SR.Enabled` false。
  每列一個列框（錨在 root），文字一律畫在列框最上層的子框（`textHost`，蓋過格子邊框），錨在列的 `anchor` 那一邊＋(x, y)、`JustifyH` 跟著；
  數字明文取整、變了才 `SetText`，秘密值原樣交給 `SetText`。
  - 活力：格數＝明文 `maxCharges`（讀不到 6、上限 12），框池按需建、多的藏起來；每格一個 cell 框（錨在列上）裡兩顆 StatusBar：
    前景 `SetMinMaxValues(i-1, i)`＋`SetValue(目前值)`（秘密值也畫得對）、底下一層重新振作（`SR.VigorOverlay`：**重新振作那一列開著就不疊**；
    明文才算 `cur + sw`，競速中藏起來）。回充那一格（明文 `cur < max` 的第 cur+1 格）上面疊一顆進度條，`C_Spell.GetSpellChargeDuration` 的 duration 物件交給
    `SetTimerDuration`（引擎跑；活力與重新振作共用 `ArmRecharge`；拿不到就不畫）。文字（`SR.VigorTextValue`）：`textSource` 是 `secondWind` 印重新振作次數、否則印活力。
  - 重新振作（預設關）：格數＝`GetSpellCharges(425782)` 明文 `maxCharges`（讀不到或 0 用 3、上限 12），畫法同活力（沒有底層），回充格吃 `GetSpellChargeDuration(425782)`；
    **競速中畫成空的、文字清空**（不改版面）。文字＝目前次數。
  - 旋轉急衝長條：兩顆 StatusBar 只顯示一顆——好了＝靜態滿條，冷卻中＝`GetSpellCooldownDuration` 的 duration 物件交給 `SetTimerDuration`、從空長到滿（暗一階）。
    不在同一顆上切換：`SetValue` 會不會清掉計時沒有文件保證。讀不到冷卻（秘密）照冷卻中那條畫、不放電光不震。
    滿的時候的電光（`fx`）：裁切框裡一層 ADD 呼吸亮層（0.05↔0.35，0.6 秒）＋樣式（`fxStyle`）：
    `lightning`（預設）＝自己畫的閃電序列圖 `Media/skyriding-lightning.png`（2 欄 × 4 列 8 格，FlipBook 0.4 秒播完、看不見地停 0.55 秒、循環；
    顏色＝長條色往白靠 60%；圖由 `.claude/skills/miliui-cdm-skyriding-lightning` 的腳本產生，不借暴雪的直式閃電 atlas）；
    `sweep`＝一道兩半漸層的掃光（寬＝條寬 18%，0.9 秒掃過、停 0.7 秒）。換樣式時先全停再開新的，
    全是 AnimationGroup；面板沒顯示、冷卻中、關掉都停。冷卻中 → 好了那一刻震一下（`shake`，充滿後震動），剛出現或讀不到之後才變好了不震。
    冷卻結束靠 `SPELL_UPDATE_COOLDOWN`，明文時另排 `C_Timer` 在結束時刻補一次（世代計數擋舊的）。
    文字（預設開）＝冷卻剩餘秒數（`SR.SurgeSeconds`：無條件進位、好了清空、明文才算）：只在「冷卻中而且這列文字開著而且面板顯示中」時掛一個 0.1 秒的
    `C_Timer.NewTicker`，好了、藏起來、進編輯模式就 `Cancel`（不掛 OnUpdate）。
  - 速度條：值＝`forwardSpeed`，範圍 0～這一區的最高速度（`SR.SpeedMax`：巨龍群島系地圖 2444／2454／2516／2522／2548／2569 或競速中 100，其他 85），線性；
    顯示值每拍往目標靠一半（`SR.Smooth`）。秘密值原樣交給條、不印字。文字＝速度 ÷ 7 × 100 取整加「%」，0 不印。
  - 換色（`SR.SpeedState`）：快意翱翔（天空之悅）增益 → `colors.thrill`（加一條刻度線，位置 `THRILL_AT = 0.6`）；貼地飛掠增益 → `colors.skim`；其他 `colors.low`。
    增益問 `C_UnitAuras.GetPlayerAuraBySpellID`（377234／1227961、404184／404183，秘密／nil／拋錯都當沒有）；兩者都不成立再退回活力回充時間的
    啟發式（≤ 6.05 秒＝天空之悅、8.2～8.36 秒＝貼地飛掠，**容差比對**）。
  - 旋轉急衝圖示（`rows.surge.icon`，預設 `off`）：學了哪一顆用哪一顆（1227921、361584），再套 `GetOverrideSpell`，**圖示、長條與冷卻同一個 ID**。`mode`：`off`／`cooldown`（冷卻 > 2 秒，
    扣掉公共冷卻）／`ready`／`always`，讀不到冷卻 ⇒ 前兩種不顯示。錨在整塊面板 `side` 那一邊外面（間距＝`gap`），不算在面板尺寸裡。
    邊框、縮放、轉圈色照主題（`Decorate.LayoutBorder`）。
  - 正在競速＝背包有青銅時光代幣（191140）而且任務日誌有一條任務的特殊物品就是它（`GetQuestLogSpecialItemInfo`）。
  - 編輯模式預覽：活力 4 滿、第 5 格半格、第 6 格空、中間「4」（文字來源是重新振作時印「2」）；重新振作 2/3 滿；速度 65%、天空之悅色＋刻度；
    旋轉急衝長條滿的＋電光（不震，文字開著時印「12」當示意）；圖示照 `icon.mode`（`off` 不顯示）。
- **坐騎特效按鈕**是自己的面板（`mountspecial`，見下一節）：跟著這塊面板時貼在正下方，由 `Core/Bars.lua` 的 `PlaceContainer` 處理；
  本模組只在顯示狀態變了時廣播 `SkyridingShownChanged`。10-16 上午曾經放在 `profile.skyriding.mountButton`，`MountSpecial.Upgrade` 看到舊表就搬走。
- **設定頁**（`Options/Tab_Skyriding.lua`）：一般（啟用、位置、藏起冷卻管理器、地面上活力全滿時隱藏）→ **顯示哪些**（四列，長相照資源條頁
  「這個專精要顯示哪些」：`Tab_Resources` 出借的 `TabResources.OrderRow`——勾選框、上下箭頭、「設定」；上下移寫 `order`（`SR.MoveRow`），
  順序進表單簽章 ⇒ 換一份表單）→ 版面（寬＋灰字、間距）→（獨立擺放時）錨定 → 恢復預設。
  **每列設定視窗**（`Options/SkyridingSettings.lua`，殼是 `Options/SettingsWindow.lua`，同資源條每種資源的設定視窗；一次只開一個、表單只看是哪一列）：
  版面（高）、外觀（材質、背景材質、背景色、前景色——速度三色；活力一色＋「改用速度條的顏色」＋重新振作的底色（灰字：重新振作那一列開著時不畫））、
  文字（顯示＋灰字、活力的內容、位置、X／Y 位移、字型、字級、顏色；文字關著時其餘停用）、效果（旋轉急衝：電光、充滿後震動）、
  圖示（旋轉急衝：顯示時機、圖示尺寸、位置＋灰字）。標題＝列名（速度條、活力用語系檔；旋轉急衝、重新振作執行期讀法術名），前面放法術圖示。
- **事件與效能**（避開舊插件踩過的坑）：
  - 一直聽的只有狀態轉換：`UPDATE_BONUS_ACTIONBAR`、`PLAYER_CAN_GLIDE_CHANGED`／`PLAYER_IS_GLIDING_CHANGED`（客戶端認得才註冊）、
    `UNIT_POWER_BAR_SHOW/HIDE`（player）、`PLAYER_MOUNT_DISPLAY_CHANGED`、`PLAYER_ENTERING_WORLD`、`ZONE_CHANGED_NEW_AREA`（後兩個順便標競速重算）。
  - `SPELL_UPDATE_CHARGES`（活力與重新振作）只在「在天空騎術」時聽；`SPELL_UPDATE_COOLDOWN`（旋轉急衝，長條或圖示有開才聽）與 `QUEST_ACCEPTED`／`QUEST_REMOVED`／
    `BAG_UPDATE_DELAYED`（競速重算）只在面板顯示中聽。**不聽 `ACTIONBAR_UPDATE_*`**。
  - 事件只標髒、下一幀合併（`SR.Mark` → `ns.Defer(SR.Refresh)`）。
  - 速度 OnUpdate 是檔案層級的固定函式 `SpeedTick`，只在「面板顯示中、`isGliding` 明文 true、速度條開著」時掛、狀態轉換時卸；
    0.05 秒節流、每拍只讀一次 `GetGlidingInfo`、換色狀態每 5 拍重讀一次、文字取整後變了才 `SetText`；落地那一拍卸掉自己、交給下一幀完整判斷。
  - 進出編輯模式（`EditModeChanged`）主動重算一次真實狀態；顯示／隱藏只走 Visibility 的 alpha（不做 Show／Hide 動畫、不靠計時器等版面）；
    圖示錨點在排版當下算好；strata 照面板設定、不硬拉 frame level。
- **舊插件的移除**（`Core/Init.lua`）：`PLAYER_LOGIN` 時 `C_AddOns.IsAddOnLoaded("Falcon")` 為真 ⇒ `DisableAddOn`（全帳號，目前這隻沒停掉再補角色層級；
  同 `DisableAndReload` 但不立刻重新載入）、`ns.falconBlocked = true`（這次登入天空騎術面板不啟動、`hideCdm` 不作用）、跳一個提醒視窗
  （主按鈕「重新載入」、一般按鈕「稍後」；**不登記 UISpecialFrames**）。跟冷卻管理器的互斥彈窗同時成立時**不另外跳**：互斥彈窗多一段說明，
  留下本插件的兩個選項（匯入／直接改用）會在 `DisableAndReload` 裡順手停用它（`Keep Ayije` 那個不動它）。它的存檔 `FalconAddOnDB` 不讀、不匯入。
- **`/mcdm debug`** 多一行：`天空騎術：開／關  接力／獨立  藏冷卻管理器  騎術中  顯示  滑翔  活力 n/m  重新振作 n/m  列（照順序）  競速  最高速  狀態  速度掛勾  秒數 ticker  alpha`。


## 坐騎特效按鈕（`Modules/MountSpecial.lua`、`Options/Tab_MountSpecial.lua`，2026-10-16）

面板 `mountspecial`（容器 `MiliUICDM_Bar_mountspecial`）：一顆**普通按鈕**（不是 secure 模板），OnClick 呼叫
`C_ChatInfo.PerformEmote("MOUNTSPECIAL")`——坐騎的特效動作。預設開。使用者 10-16 拍板：先做在天空騎術面板底下（只有天空騎術坐騎看得到），
同日改成獨立面板（任何坐騎都能用）、拿掉原本的五秒冷卻、按下去要有「像快捷列按鍵那種」閃一下。

- **為什麼是普通按鈕**：`PerformEmote` 是 12.0 取代 `DoEmote` 的 API（wiki 只標 HasRestrictions、沒標保護；舊客戶端退回 `DoEmote`；token 是英文，每個語系都通）。
  坐騎特效不是施法，不需要 secure；普通按鈕才做得出滑過／按下／閃光，戰鬥中 Show／Hide 也不受限、容器不會變隱式保護框。
  受限（M+ 那類聊天封鎖）時回 false／拋錯：不報、不處理。
- **顯示**（`MS.Shown`，純函式；Visibility 的 `EvaluatePanel` 讀上次判的 `MS.Visible`，Snapshot 的 `mountButton`）：開著、`IsMounted` 明文 true、不在載具
  （`UnitInVehicle`／`UnitHasVehicleUI`）、`GetGlidingInfo` 的 `isGliding` 明文 false（秘密／讀不到 ⇒ 當在空中，不顯示——天空騎術在空中按了沒用；
  沒有這支 API 的客戶端當 false）。一般飛行坐騎在空中照樣顯示（懸停時特效播得出來）。天空騎術的「藏起冷卻管理器」**不藏它**（`PanelAlpha` 豁免，同天空騎術自己）。
  事件：`PLAYER_MOUNT_DISPLAY_CHANGED`、`UNIT_ENTERED/EXITED_VEHICLE`（player）、`PLAYER_ENTERING_WORLD`、`PLAYER_CAN_GLIDE_CHANGED`／`PLAYER_IS_GLIDING_CHANGED`
  （客戶端認得才註冊）＋ `SkyridingShownChanged`、`EditModeChanged`；只標髒、下一幀 `MS.Refresh`。
- **位置**：走既有的面板機制（`Bars.RegisterPanel`：編輯模式拖曳／磁吸／錨定候選／設定頁的錨定小節都自動有）。預設 `anchor` 錨在核心技能下方正中央（`TOP`→`BOTTOM`，y −6），
  排開的排名 950（最外圈：在核心技能那一疊的最下面，沒有人以它為排開目標）。**`followSky`（預設開）**：天空騎術條顯示中（`SR.Shown`）時 `PlaceContainer` 改把它貼在
  天空騎術條容器正下方（`sky.x`／`sky.y`，預設 (0, −6)），不看自己的錨定／pos；天空騎術條的結構重套時跟著重貼（`ApplyOne(SKY)` 尾端），顯示狀態一變
  （`SkyridingShownChanged`）就 `ApplyPanelStructure`。編輯模式中 `SR.Shown` 是真實狀態（預覽不算），所以沒上坐騎時按鈕在自己的位置、拖得動。
- **效果**（HUD 皮三態，只換明暗）：閒置字 0.75、滑過字 1.0＋ADD 亮層 0.10、按下字 0.6＋暗層 0.30＋字下沉 1 實體像素（`P.Pixel`）。
  **按下去閃一下**：比鈕大兩個實體像素（溢出邊框）的白色 ADD 貼圖，AnimationGroup 0.06 秒衝到 0.9、0.30 秒淡掉（OUT）（引擎跑，沒有 OnUpdate）；
  連按就 Stop 再 Play。沒有冷卻（10-16 拿掉）。文字與邊框放在最上層的 `top` 子框（不吃滑鼠，不然會搶走按鈕的 OnEnter／OnLeave）。
  編輯模式中按鈕不收滑鼠（不然蓋在覆蓋層上、拖曳變按鈕），離開編輯模式恢復。
  **設定視窗的點擊層不蓋它**（`Options/ClickLayer.lua`）：它是真的要按的控件，蓋了就按不到、滑過效果被點擊層搶走（玩家 10-16 回報「滑過閃一下、不是每次都有」）；
  要移動它走編輯模式或它那一頁的錨定設定。`/mcdm debug` 那一行多印「收滑鼠」與「滑鼠在 <框名>」（`GetMouseFoci`）：滑過效果不對就把滑鼠停在按鈕上打這個指令，
  看是哪個框蓋在上面。
  外觀：0x1A 灰底 0.8、1 實體像素職業色邊（`Resources.Edges`，`AccentChanged` 重畫）、白字描邊、直角。
- **設定**（`profile.mountspecial`，`MountSpecialDefaults`）：`enabled`、`followSky`、`sky{x,y}`、`box{w,h}`（40～400 × 12～60，預設 100×20）、`fontSize`（6～40，12）、
  `pos`／`anchor`／`strata`（面板通用）。設定頁：一般（開關＋灰字、跟著天空騎術條＋灰字、天空騎術條下方的位移 X／Y）→ 版面（按鈕尺寸 寬／高、字級）→ 錨定 → 恢復預設。
  **欄位搬家** `MS.Upgrade(cfg, skyCfg)`（Init 與 ProfileChanged）：10-16 上午版本的 `skyriding.mountButton{enabled,width,height,x,y,size}` → `enabled`／`box`／`sky`／`fontSize`，
  搬完清掉舊表（冪等；只有開發者存檔有，不走 DB 遷移鏈）。
- `/mcdm debug` 多一行：`坐騎特效鈕：開／關  顯示  騎乘  載具  滑翔  跟著天空騎術條 x（現在 是／否）  alpha`。

## 套組接線

G 階段：套組裡原本只認舊的冷卻管理器插件的地方，改成**先問本插件、再問舊插件**。一律走「公開 API」那一節的函式，
呼叫端都處理 `nil`（本插件沒載入、還沒就緒、互斥偵測成立）。

| 插件 | 認得什麼 | 透過哪支 |
|---|---|---|
| `MiliUI_UnitFrames` 資源條 | 「跟隨冷卻管理器的顏色」：每種資源的顏色（含連擊點數的充能色）與條件規則 | 有 `GetResourceColors` 就問（不等 `IsReady()`：設定檔還沒載入時它自己回 nil）；本插件在答（法力的顏色表問得到）時條件規則只看本插件，否則 → 舊插件 → 自己的預設。登記 `RegisterCallback("ResourceStyleChanged")`，改色後立刻重畫（不等下一次能量事件）。存檔鍵仍叫 `followAyije`（相容），語意是「跟隨冷卻管理器」。`/muf debug` 的「顏色來源」印實際在答的是哪一支 |
| `MiliUI_CrusadingStrikes` | 掛在聖能條上方／下方；「自動」模式兩支任一載入就掛聖能條 | `GetResourceBarFrame(Enum.PowerType.HolyPower)`，沒有再退舊插件的表。資源列是池化重用的，輪詢時比對「解析出來還是同一個框」 |
| `MiliUI_UnitFrames`（反向） | 本插件取消「隱藏暴雪施法條」時要不要把事件裝回去 | 單位框架的公開 API `MiliUI_UnitFrames.HidesPlayerCastBar()`（布林，單向：為真就維持到 /reload） |
| `MiliUI` 本體 | 插件清單、預設值匯入（圖示套皮插件的相容由本插件自己的 `Core/Compat.lua` 處理，本體那支修補只管舊插件） | 資料夾名 `IsAddOnLoaded`。「插件強化」頁的施法條三個開關只對舊插件有效，**只在舊插件載入時出現**；本插件的引導刻度與延遲條在 `/mcdm` → 施法條 |

兩支 `OptionalDeps` 都加了 `MiliUI_CooldownManager`（只排載入順序；每次都現查，不快取「有沒有載入」）。
舊插件本身不動：互斥只在本插件這邊偵測（彈窗二選一）。

## 從 Ayije_CDM 匯入

換插件的玩家不用重調：把 `Ayije_CDM` 的設定檔轉成本插件的設定檔（`Core/Import.lua`）。

- **只能在互斥彈窗那一刻做**：存檔只在插件載入時才在記憶體裡。兩支都開著時登入，彈窗多一顆主按鈕「從 … 匯入」
  （對方存檔裡有這隻角色的設定才出現）：讀 `Ayije_CDMDB`、直接寫 `MiliUI_CooldownManager_DB`（`DB.Init` 還沒跑，
  缺的欄位登入後照常補）、停用 `Ayije_CDM`／`Ayije_CDM_Options`、重載。已經停用它的玩家：設定檔頁「從 … 匯入」一節的
  「啟用 … 並重載」，登入時就會看到彈窗。
- **停用是全帳號的**（`DisableAddOns` 呼叫 `DisableAddOn` 不帶角色；確認目前這隻沒關掉才補一次帶 GUID 的）：二選一是帳號層的決定，
  以前只停目前這隻，換角色彈窗又跳、第二次按「重新匯入」就把上一隻調好的匯入設定檔洗回對方的版本。三個選項（匯入／直接改用／保留對方）
  與登入時停用舊的天空騎術插件都走這支。
- **所有角色的綁定一起搬**（純函式 `Import.PlanBindings`）：對方 `profileKeys`／`specProfiles` 裡每隻角色都照這次的對照寫過來，分身登入就落在對的設定檔；
  本插件**已有綁定的角色不覆蓋**（`profileKeys` 或 `specProfiles` 有值就跳過）、對方那份轉換失敗的不寫（不退回 Default）；目前這隻一律寫。
  搬了幾隻記在 `importedFromAyije.carried`，摘要多一行「另外 N 隻角色的設定檔綁定也一併搬過來了」。
- **每一份**對方的設定檔都轉成一份**新的**設定檔「Ayije：原名」（撞名加序號），不覆蓋既有的；這隻角色改用它原本用的那份，
  對方的「依專精切換」一起帶過來。`importedFromAyije = { at, char, profiles = { 原名 → 新名 }, main, summary }` 記在 SV：
  再匯入一次（彈窗的字變成「重新從 … 匯入」）覆蓋的是上次建的那幾份。重載後登入時聊天框印摘要（幾份設定檔、幾個自訂群組／
  光環格／逐法術設定、哪些類別沒匯入）。
- **轉換是純函式** `Import.Convert(profile, opts) → profile, report`，不碰 frame、離線可測。對方只存「跟它的預設值不同」的鍵，
  **沒出現的鍵一律保留本插件的預設值**（摘要會講這句）。report 列出用到的鍵、略過的鍵（本插件沒有這個功能／對方舊版的殘留／不認得）、近似的換算。
- **對照的重點**（完整語意寫在 `Core/Import.lua` 各節檔頭）：

  | 對方 | 本插件 | 備註 |
  |---|---|---|
  | `editModePositions` 三條檢視器 | 各條 `pos`，成長方向設成置中 | 對方存的 (x, y) 本來就是上緣／下緣中點（套用時才扣半寬），跟置中對齊的錨點同一點 |
  | `utilityYOffset`（＋解鎖時 `utilityXOffset`）、`spacing` | 輔助 `anchor.y = −spacing + yOff` | |
  | `sizeEssRow1/2`、`sizeUtility`、`sizeBuff`、`maxRowEss`、`maxRowUtil`（開換列時） | `layout.size`／`row2Size`／`maxPerRow` | 第二、三排增益（`sizeBuffSecondary`…）是對方舊版殘留 |
  | 字型、倒數／充能／層數的字級顏色位置、低秒變色、小數 | `theme.*Text`；輔助、增益圖示自己的字（跟主題不同才寫） | |
  | `fading*` | `theme.fade` | 「沒目標＋脫戰」兩個觸發都開、只開騎乘兩種表達不了，取近似（見檔頭） |
  | `pandemic*`、`glow*` | `theme.pandemic`、`theme.glow.proc` | 無損刷新要三個鍵同時成立才開；`glowUseCustomColor` 沒勾（對方預設）→ `customColor = false`（原圖顏色） |
  | `resourceBarSettings[職業][資源]` | `resources.colors`／`conditions`（同形狀）／`rows[specID][key]`（載入條件）與共用的列高、寬、材質、數值文字；醉仙緩勁第 3／4 段（`tier3/4Threshold`／`Enabled`／`Color`） | 共用欄位先看玩家職業、再 General；螢幕座標貼著核心技能上緣 20 像素內 ⇒ 錨在核心技能上方。載入條件換成分專精的開關（`Import.ImportRows`，借 `R.SpecCandidates`／`R.SetRow`）：`loadMode = never` ⇒ 那個職業（General＝全部）每個候選專精關、`always` ⇒ 都開、`conditional` ⇒ 照 `load.spec` 集合逐專精對照；沒存 `loadMode` 的照對方的預設（法力 conditional、其他 always）；跟本插件預設相同的不寫。`load` 裡專精以外的條件（戰鬥中、騎乘、獵豹形態）記略過 |
  | `castBar*` | `castbar.*` | 位置：跟著資源條＝錨核心上方交給排開；錨核心／輔助時換成中心點照字面貼；螢幕座標換算成中心 |
  | `cooldownGroups`／`buffGroups`／`barGroups[專精]` | 自訂群組 `bars.g<n>` ＋ `spells[專精].groupOf`／`order` | 成長方向與位置換算見檔頭；往左長的清單反過來；撞名加專精名 |
  | `customBuffRegistry` ＋ `ungroupedCustomBuffOrder` | `spells[專精].custom` 光環格 | 固定秒數的自訂增益沒有對應 |
  | `ungrouped*Overrides` | `spells[專精].overrides` | 只有「隱藏倒數」與出現／消失音效對得上 |
  | 飾品、防禦、種族、外部防禦、輸出循環輔助、按壓覆蓋層、施法條逐法術 | 沒有 | 摘要提示飾品等可以用自訂群組＋自訂 ID |

- **跨專精**：對方的群組與增益覆寫用 spellID、本插件用 cooldownID（每個專精不同）。匯入當下只查得到目前專精
  （`C_CooldownViewer` 全部 pcall、回傳值過 Plain）；其他專精的原樣存在設定檔的 `pendingImport[specID]`，
  `Core/Catalog.lua` 每次建好目錄就對目前專精那一筆（`Import.ResolvePending`），換到的寫進 `spells[specID]`、清掉；
  換不到的留著，`/mcdm debug` 印「匯入待對應」。

## 設定的三層繼承

取值一律走兩支函式，引擎與設定介面都一樣，不各自翻表：

```lua
ns.Setting(barKey, path)                        -- 例：ns.Setting("essential", "cooldownText.size")
ns.SpellSetting(barKey, cooldownID, key[, specID]) -- 例：ns.SpellSetting("essential", 1234, "borderColor")
```

`theme`（全域主題）→ `bars[barKey]`（該條的 `follow` 那一項為 false 才讀條自己的值）→
`spells[specID].overrides[cooldownID]`（逐法術覆寫）。**沒有複製**：條沒存的格子退回主題，
法術沒覆寫的欄位退回條。`path` 用主題的形狀寫（`cooldownText.size`、`border.color`、
`glow.proc.type`、`icon.zoom`、`fade.mounted`），條把它存在哪張子表由 `Core/DB.lua` 的
`THEMED` 對照表決定；版面、位置、錨定、顯示條件這類條自己的欄位不繼承。
「沒有／不要」一律存 `false` 不存 `nil`（否則合併預設值時會被補回來）。

## 與計畫不同

實作時發現計畫上寫的做不到、或換了做法的地方，依階段排；編號連續。

**B 階段：引擎**

1. **倒數文字不自己畫**。計畫寫「`SetHideCountdownNumbers(true)`、倒數我們自己畫」與「低秒變色用曲線餵 `SetCooldownFromDurationObject`」都走不通：`GetCooldownTimes`／`GetCooldownDuration` 回秘密值；`Curve:Evaluate` 不收秘密 x；`SetCooldownFromDurationObject` 沒有曲線參數，而且暴雪用的是 `SetCooldown(start, duration)`，我們拿不到 duration 物件。改成打開暴雪 Cooldown 的內建數字、換它的 FontString 樣式，小數門檻走 `SetCountdownMillisecondsThreshold`，低秒變色走 `SetCountdownFormatter`（分段規則的 format 包 `|c` 色碼，**待實機驗證**）。同理充能與層數也是改暴雪的 FontString，overlay 框上沒有自己的文字。
2. **「IconOverlay」不是 parentKey**：暴雪 XML 裡那張外框圖沒有名字，改成掃 item 的 regions、用 atlas 名稱 `UI-HUD-CoolDownManager-IconOverlay` 認出來熄 alpha。另外拔掉圖示的圓角遮罩、轉圈材質換成方的（不然直角邊框配圓角圖示）。
3. **暴雪的觸發發光先不熄**：自己的發光在效果那一階段才做，現在熄掉等於功能倒退。留了開關：`ns.Glow.ownsProcAlert = true` 才熄。
4. **12.1 新增的四個類別（裝備欄、不分專精）是候選池，不是無條件併進去**。暴雪檢視器只為「有效類別等於自己」的 id 建框（`GetOrderedCooldownIDsForCategory`），還留在原類別的 id 沒有 item，列進清單只會變成永遠的空位／占位格。玩家在暴雪面板把它們拖進核心／輔助／增益之後，分類覆寫就是那一條，自然併進來；還在池裡的由 `Catalog.Pool(key)` 給之後的設定介面用。
5. **版面字串的「版本」**：`"<版本>|…"` 那個是編碼版本（目前 1），不是 5；5 是解出來的表的 `data[1]`（存檔格式版本）。收 4 與 5（3 以前 `data[2]` 存的是版面名稱不是 ID）。
6. `cooldownInfo` 沒有 icon／name 欄位：`Catalog.Info` 用 `C_Spell.GetSpellTexture／GetSpellName(overrideSpellID or spellID)` 補。
7. **位置語意**：容器用版面算出來的錨點（CENTER_DOWN → TOP…；直向 DOWN_RIGHT → TOPLEFT、UP_LEFT → BOTTOMRIGHT，起點那個角不動），貼在 UIParent 的 `pos.point` 上加 (x, y)。所以預設的核心 (CENTER, 0, -202) 現在是「上緣」在畫面中心下方 202，不是中心點——之後給套組預設值時要照這個語意重量一次。
8. **每個訊號都讓所有條重排**：自訂群組與「把 A 檢視器的法術拉到 B 條」會讓任一條檢視器的變動影響別條，條最多十來條，全排很便宜，就不追蹤來源。（**H 階段已改**：只標受影響的條，見第 54 條）
9. 多掛了幾個點：檢視器的 `Layout`（同步放回，避免閃一幀）、`SetTimerShown`／`SetBarContent`（暴雪改顯示計時或長條內容時樣式重套）、`SetHideWhenInactive`。`SetBarContent` 是 **item** 的方法（計畫寫在 Bar 上）。
10. **淡出也要逐個 item 套 alpha**：item 的 parent 仍是暴雪檢視器（不 SetParent），容器的 alpha 管不到它們。
11. 目錄在每次排版前做一次便宜的新鮮度檢查（版面字串、specTag）：暴雪換專精／存版面是在它自己的下一幀做的，不保證有事件接得到。多聽了 `SPELLS_CHANGED`／`PLAYER_EQUIPMENT_CHANGED`／`TRAIT_CONFIG_UPDATED`（isKnown 會變）。（H 階段：輪詢改成每秒最多一次，見第 55 條）
12. 「騎乘時隱藏」也包含坐載具（計畫的事件清單有載具事件、但資料模型沒有載具欄位）。
13. 容器的 1px 職業色邊也先透明（計畫只說底 alpha 0；邊框留著會在每條外面框一圈）。

**C 階段：編輯模式**

14. 暴雪的 Selection `SetAllPoints` 到**覆蓋層**，不是容器：非空的條兩者一樣大；空條容器只有 1×1，
   貼容器就點不到。
15. 四條檢視器不呼叫暴雪 Selection 的 `ShowHighlighted`（計畫寫「進入時 ShowHighlighted」）：那會寫它的
   `textureShown`／`isSelected` 欄位。顯示與否交給暴雪的「冷卻管理器」勾選框；沒勾時改用我們自己的
   選取框頂上（同一個模板、同一套拖曳），所以四條永遠拖得動。
16. 暴雪設定對話框不在掛勾裡當場 `Hide`：當場只 `SetAlpha(0)`（C 端狀態），`Hide` 延一幀走 `ns.Write`，
   離開 `SelectSystem` 的堆疊。（**H 階段已改**：不再 Hide，見第 53 條）
17. 「!」記號在進編輯模式時就顯示（不只拖曳前一刻），滑過那條的 tooltip 最下面有黃字「拖曳會解除跟隨」，放手後消失。
18. 編輯模式中顯示條件暫停、每條全亮（計畫沒寫；不然條件不成立的條進編輯模式看不到、拖不到）。

**D 階段：設定介面**

19. **「開暴雪警示設定」開的是同一個面板**：暴雪面板沒有「警示」分頁，警示是逐法術右鍵設定的；
   要切顯示模式得呼叫它的 `SetDisplayMode`（從我們的執行寫它的 `displayMode` 欄位），不做。
   按鈕多印一行「對法術按右鍵新增警示」，滑鼠提示也寫。
20. **淡出放在效果節尾端，但有自己的「跟隨全域主題」**：資料模型的 `follow.fade` 是獨立的一項，
   跟 `follow.glow` 綁在一起會讓「只想改淡出」的玩家連發光一起脫離主題。
21. **邊框材質**：LibSharedMedia 的 border 類是 backdrop 的 edgeFile，四條細條畫不出來；選了材質邊框
   改用一個 backdrop 框貼齊（粗細 1 ＝ edgeSize 4），`solid` 維持四條細條（`Decorate` 的 `LayoutBorder`）。
22. **主題多了 `keybind = { enabled = false }`**（`THEMED` 跟著 glow 走、存在條的 `glow` 子表）：按鍵文字的
   開關要有地方存。E 階段接上引擎，效果節頂端那行「下一版才畫」的灰字已拿掉。
23. **`Catalog.Bar(key, true)`** 多回一張「被藏起來」的清單（預覽排在尾端用），不帶參數時行為不變。
24. **預覽假倒數是靜態「15」**，沒用真的 Cooldown 倒數數字（那條路要實機驗證 formatter，見待驗證 10）；
   轉圈是自己的 Cooldown 框跑十五秒循環，轉圈色所見即所得。**增益格（增益圖示、光環格）的預覽不印假倒數與假層數、
   長條預覽的圖示也不印假層數**（2026-10-03，整排 2／15 礙眼）。**長條預覽的秒數只印整數**：真的長條秒數是暴雪
   每幀用秘密的剩餘時間寫的（`RefreshCooldownInfo` 的 `COOLDOWN_DURATION_SEC`），插件換不了格式 ⇒ 小數門檻與低秒變色對
   長條無效，長條類的條頁「文字」節只留層數（倒數／充能那兩組藏起來，`Specs.lua` 的 `NB`）。
   **長條的層數固定錨在圖示右下、但吃「層數」的 X／Y 位移**（玩家回報 XY 改了不會動，2026-10-03；長條類的條頁藏掉錨點下拉）。
   **資源條數字的描邊**：`resources.textOutline`（全域，資源條頁外觀節「數字描邊」）＋每種資源自己的 `style[key].textOutline`
   （`STYLE_FIELDS`），沒存＝跟主題描邊（之前只能跟主題，玩家回報「法力條不支援改描邊」）。
   **像素發光的線條數／粗細可調**（`glow.proc／ready／active` 的 `lines`／`thickness` 本來就在 DB，只是沒有控件；
   效果節觸發／就緒各兩個滑桿、「生效期間發光」一組只放這兩項，樣式與顏色仍逐法術；玩家回報邊框太粗，2026-10-03）。
   **圖示格右下的充能數只在真的有充能時印**（`GetSpellCharges` 明文 `maxCharges > 1`，印上限；問不到／秘密值／物品／裝備欄不印），
   整排假「2」會誤導。
25. **挑選器的「已在暴雪冷卻管理器」包含增益圖示**（圖示類都可以互拉），長條只收長條。
26. 「新增群組」的類型選擇多一顆「取消」；新群組的 key 取最小的空號（刪掉 g1 之後下一個又是 g1），
   頁面與預覽照 key 快取重用。
27. `EditMode` 多廣播 `EditModeChanged`（點擊層要讓位），`Frames.lua` 匯出 `EM.CellSize`。

**E 階段：自訂項目與效果**

28. **就緒探針對暴雪 item 不是只靠「轉交 SetCooldown 參數」**：`Cooldown:SetCooldown` 是 AllowedWhenUntainted，
   參數是秘密值時我們（污染端）轉交會被拒。做法改成兩段：先 `pcall(probe.SetCooldown, start, duration, modRate)`
   原封轉交（明文時成立、跟暴雪那顆完全同步）；被拒就改拿**引擎給的** duration 物件
   （`C_Spell.GetSpellCooldownDuration(spellID, true)`，暴雪標了 `wasSetFromCharges` 時用 `GetSpellChargeDuration`）
   餵 `SetCooldownFromDurationObject`。另外：暴雪正在顯示光環時間（`cooldownUseAuraDisplayTime`，只讀）時不武裝；
   GCD（明文 ≤ 1.5 秒）不武裝；暴雪提早 `Clear`（到期那一刻它自己清、或冷卻被重置）而探針還武裝著 ⇒ 當場算就緒
   （掛了 item Cooldown 的 `Clear` 後掛勾）；item 換了身分就不算。（H 階段：這兩個狀態改成先問 getter，見第 49 條）
29. **多充能**：每一次暴雪的 SetCooldown 都是回充（有充能時是充能計時、0 充能時是技能冷卻），所以每回一層亮一次，
   沒有另外判斷 `wasSetFromCharges`（見待驗證 35）。
30. **觸發發光的接管以「條」為單位**：`ns.Glow.ownsProcAlert` 常開，逐格問 `OwnsProc`（條層開著，或這個法術覆寫成開）。
   條層開、法術覆寫成關 ⇒ 暴雪的熄掉、我們的也不畫（＝這個法術不要發光）。
31. ~~**自訂項目只進圖示類的條**~~（2026-10-03 改掉：長條類的條也收，畫成自己的長條框，見「放在長條類的條上」）。
32. **條的淡出不逐框套到自訂框**：自訂框是容器的子框，容器的 alpha 就管得到；再套一次會變成 alpha²。
33. **無損刷新多一個開關** `pandemic.enabled`（預設開）：只有顏色沒有開關的話，不想要的人關不掉。
34. **按鍵文字的設定**：DB 預設 `keybind = { enabled = false, size = 10, point = "TOPLEFT", x = 1, y = -1 }`，
   效果節多了字級／錨點／偏移三列；字型跟文字節的字型／描邊走。
35. **刪自訂群組時自訂項目不會消失**：光環格回增益圖示、法術／物品回核心技能（計畫沒寫；它們沒有「原本的暴雪那條」）。
36. 物品的「數量」只在可消耗的物品（`C_Item.IsConsumableItem`）或數量不是 1 時顯示（飾品不印「1」）。
37. 固定格位那一列改成自畫的 custom 列（表單引擎的 toggle 沒有停用狀態），說明依狀態換兩種說法。

**F 階段：資源條與施法條**

38. **沒有 DB 遷移**：第一版還沒發佈，`DB_VERSION` 維持 1，直接補預設值（`MergeDefaults` 替舊存檔補新鍵）。
39. **錨定候選不寫進 `barOrder`**：`barOrder` 是左欄「條」的順序，面板放進去會被當條列出；改成候選清單＝`barOrder`＋`DB.PANEL_ORDER`。
40. **條件規則的比較不走曲線**：玩家自己的資源值在目前的客戶端是明文（`UnitPower("player")` 沒有身分受限），
   單位框架也是明文比較。秘密值下改成「不求值」（照主色、不印字），pip 的亮格仍由 StatusBar 引擎畫對。
41. **點數型改成每格一顆 StatusBar**：單位框架是讀明文值、在 Lua 裡比「第 i 格亮不亮」再上色；這裡照任務要求改成
   `SetMinMaxValues(i-1, i)`＋`SetValue(目前值)`，秘密值也畫得對。
42. **資源條的計畫欄位砍了一部分**：計畫寫「每職業每條」各自的高／寬／材質／tag 文字（光環剩餘時間）、錨到另一條資源條；
   這一版是整條一組設定（寬、列高、材質共用），每種資源只有自己的顏色與條件規則。載入條件只做騎乘／只在戰鬥中，
   專精由清單本身決定、型態只在德魯伊生效。
43. **施法條沒有施法目標、斷法者名字、重要法術染色、完成閃色**（那是給敵方施法條的）；打斷固定停留 0.4 秒、淡出 0.3 秒。
   不可打斷色照樣套（自己少數引導會是不可打斷），沒有另開開關。
44. **延遲只畫紅區不印毫秒數**：本體強化的延遲文字會壓在時間文字上；`/mcdm debug` 印得到量到的值。
45. 施法條的 `hideWhenNotCasting` 關掉時留空條（計畫沒寫空條長什麼樣）；編輯模式中一律全亮。
46. 面板的顯示條件不走條的 `visibility`／`fade` 模型（各自一條，見上）。
47. **斷法就緒**從單位框架搬進 `Modules/Interrupt.lua`（事件改走 `ns.Events`／設定檔回呼）。
48. 核心技能頁的錨定清單會排除「錨在自己身上」的面板（成環）；錨定圖進了條頁的表單簽章。

**H 階段：打磨**

49. **身分讀取改走 getter**：item 的身分先 `pcall(item.GetCooldownID)`，讀不到才 `rawget(item, "cooldownID")`（欄位名與 getter 對過 12.1.0.69933 的 `CooldownViewerItemData.lua`）。就緒探針的「暴雪在顯示光環時間」先問 Cooldown 框自己的 C 端 `GetUseAuraDisplayTime()`、「這次是回充」先問 item 的 `HasVisualDataSource_Charges()`，欄位 `cooldownUseAuraDisplayTime`／`wasSetFromCharges` 只當退路。
50. **圓角遮罩／轉圈材質只拔一次**（`rec.stripped`）：查過暴雪原始碼，遮罩與轉圈材質只在 XML 模板裡，Lua 端（取出、`RefreshData`、`SetCooldownID`、池子 reset）都不會重加，所以不必在取出時重做（查證寫在 `Decorate.lua` 的 `StripBlizzard` 上面）。
51. **延遲量測的戳記**：兩個戳記都在事件派送當下取，SENT 不進 `ns.Defer`；`GetTime()` 整幀凍結，SENT 與開唱同一幀時相減是 0 ⇒ 退回 `GetNetStats` 的世界延遲。`/mcdm debug` 的施法條那行會標「（GetNetStats）」。
52. **還給暴雪**（`ns.Bars.ReleaseAll`）：`/mcdm release`（除錯）或引擎任何一步啟動失敗時自動叫（聊天框印一行失敗的模組）。所有追蹤過的 item alpha 1、清錨點、尺寸還原成第一次看到時的；釘過的檢視器錨回 UIParent CENTER；發光停、暴雪的觸發發光 alpha 還回 1、按鍵文字與邊框藏起來；之後條不再排（資源條、施法條照常）。回不去，要重新接管就 /reload；改過的圖示遮罩、轉圈材質、字型不還原。
53. **暴雪的系統設定對話框不 Hide**：改成 `SetAlpha(0)`＋`EnableMouse(false)`（對話框與每個吃滑鼠／滾輪的子孫，記下來），點到別的系統或離開編輯模式時照記錄還回去。Hide 會從我們的執行跑暴雪的 `OnHide`（寫 `attachedToSystem`）。
54. **重排訊號只標受影響的條**：檢視器有動靜時標「來源條＋目前認領著它的 item 的條＋從它拉法術的條（`groupOf`，`Catalog.GroupTargets`）」，不再全部條重排；設定變了照舊 `RequestAll`。自訂法術／物品的冷卻讀取（`Custom.Update`）只在位置／條換了、樣式重套了、事件標髒了才做。
55. **目錄新鮮度檢查每秒最多一次**：`Catalog.CheckFresh` 輪詢 `GetLayoutData()` 限 1 秒；事件路徑（標髒）不受限。
56. **資源顏色變更主動通知**：資源條頁的每次套用、換設定檔、換專精都（合併 0.2 秒）廣播 `ResourceStyleChanged`；公開 API 多了 `RegisterCallback`／`UnregisterCallback`（只開放這一個事件），單位框架登記它、收到就重評估資源條。單位框架問顏色不再看 `IsReady()`：`GetResourceColors` 在設定檔還沒載入時自己回 nil。
57. **輸入錯誤不換標題**：挑選器的「自訂 ID」輸入彈窗，錯誤改成說明與按鈕之間一列灰色小字（彈窗跟著長），標題不動；共用層彈窗是絕對座標，放不進標題正下方。
58. **字高在顯示之後重量**：逐法術面板的每列標籤與說明、設定檔頁匯入審閱區（說明、摘要、「綁定到目前專精」換行），都在 OnShow 重量重排；審閱區的勾選框與按鈕改成跟著摘要往下排。
59. **刪掉的自訂群組**：容器收起來時編輯模式的覆蓋層與選取框一起收；`/mcdm debug` 的編輯模式段只列設定檔裡有的條與面板。匯出失敗有自己的訊息（不再借用「字串已損壞」）。

**自訂格子移到核心技能下方（2026-09-30）**

60. **空的自訂格子連錨定偏移一起收掉**：照原本的寫法（高度 0、錨點照舊），沒有自訂格子時輔助會離核心 2px（自訂格子的 −1 ＋ 輔助的 −1），
    跟改版前的 1px 不一樣。改成 `collapsible` 面板在高度 0 時上下向錨定的 y 偏移當 0；存檔的 `anchor.y` 不動，有列時照舊生效。
61. **沒有 DB 遷移**：本插件還沒出過版（`DB_VERSION` 仍是 1），預設的錨定改過兩次都不加遷移（合併只補 nil，既有存檔
    寫下的 `anchor` 不會被改）；出版後再改這種預設就要加一步有值閘的遷移。
    後來（同一天）改成**排開**：輔助、施法條的預設都直接跟著核心技能，先後由 `StackTarget` 決定。起因是實機回報
    「自訂格子改到核心上方，輔助跟著黏上去、而且跟資源條疊在一起」——鏈式預設（輔助錨在自訂格子上）把「輔助在哪」綁在
    一個使用者看不到的依賴上，同一邊兩個東西又沒有人負責排開。舊存檔留著的鏈（輔助跟自訂格子、施法條跟資源條）
    靠「相反邊往上讓」與「同邊掛在一串後面」兩條規則照樣排得開。

**自訂格子三項升級、補齊職業資源（2026-09-30）**

62. **顯示時機的鍵名**：任務寫的是 `"always" | "nonzero" | "nonzeroOrCombat"`，實作存 `"always" | "active" | "activeOrCombat"`——
    「非零」在秘密值下做不到（見「自訂格子」的顯示時機），實際語意是「回充中」／「有光環」，鍵名照實際語意取。
63. **層數列的「有光環才顯示」不開「或戰鬥中」**：要在列上與按鈕子樹各放一份裝飾，兩份疊起來暗底變兩倍，而 Lua 不知道按鈕現在顯不顯示、沒辦法二選一。
64. **醉仙緩勁、無視苦痛、鐵鬃從「不做」改成做**：原本的說明列（「吸收量型 12.1 是秘密值，所以沒有列進來」）不準確——數字讀不到，
    但 StatusBar 直接收秘密值。無視苦痛的「三成」用幾何做（不對秘密值算術），鐵鬃用 AuraGroup＋SetDurationBar（不用施放事件推算）。
65. **資源條多一種「戰鬥中不重排」**：有 auraBar 的專精（戰士、守護熊形態）面板是保護框，清單在戰鬥中變了（上限事件、型態）要等脫戰才重排；值照常更新。
    代價落在守護德魯伊：鐵鬃的容器建過之後（池化、留在列上），**戰鬥中切貓形／人形時資源列要到脫戰才換**。
    要避開只能讓持有框不掛在列的父層／錨點鏈上（例如錨 UIParent、用明文座標同步位置），面板移動、核心技能寬度變化都得跟著重對，這一版不做。

**光環剩餘時間條（2026-09-30）**

66. **黯黑力量、秘法靈魂從「不做」改成做**（使用者指定）：新增 `auraTimer` 模式，沿用 `Modules/AuraBar.lua` 的持有框／簽章池化／戰鬥外建，
    多一種 `kind = "duration"`（單格 `AddAuraSlot` ＋ `SetDurationBar`）。沒有新選項：顏色一列、「這個專精要顯示哪些」一列，都是自動列出；
    秒數沿用「長條上顯示數值」與字級，小數門檻固定 5 秒（不開選項）。代價跟 auraBar 一樣：這兩個專精的資源條面板也變保護框、戰鬥中不重排。
67. **秘法靈魂的過濾放兩個 ID**（451038、1223522）：wowhead 上同名同圖示的兩個增益，後者 11.1 加入、標秘法專精、持續 5 秒；
    不確定現行是哪一個，兩個都放（沒出現的永遠比對不到）。天賦閘是「歐爾的記憶 449619 已學」**或**「英雄樹是 39（Sunfury）」，
    其中英雄樹 ID 沒在 wowhead 核對到，只是保險。

**資源條補齊（2026-10-02）**

68. **碎片零頭沒有改 `GetValue`**：計畫寫「`GetValue("SoulShards")` 在 267 改讀原始單位」，但 `GetValue` 的上限也被格數（`SegmentsFor`）
    與天賦閘拿去用，改了會變成 50 格。改成在畫點數列時另讀原始值（`def.fractionalSpec`），`GetValue` 照舊回整顆數。
69. **無視苦痛的「N%」不是格式器**：`SetApplicationCount` 給格式器時引擎會對秘密層數跑 Lua 格式化、整顆容器壞掉（套組的團隊框架踩過），
    所以層數 FontString 不給格式器，「%」是旁邊另一顆固定字。改走引擎之後**條件規則不適用**（Lua 沒有值），容器沒好時的退路
    （吸收盾總量）也不套條件。
70. **醉仙緩勁第 3／4 段的標籤**：計畫寫「≥ N%」，「≥」改走語系字串（`At least %d%%`：中文「≥ %d%%」、其他語系寫成文字），
    西文介面的字型不一定有這個字。
71. **秘法靈魂的 GCD 格式器可行**：`NumericRuleFormatBreakpoint` 的 `format` 文件寫「沒有 components 時最多一個數字格式符」⇒ 零個可以
    （「最後」那段）；`NumericRuleFormatComponent` 有 `div`／`step`／`rounding` ⇒ `div = GCD、step 1、往上取` 就是 ceil(剩餘 ／ GCD)。
    門檻剛好等於 GCD 那一瞬間印「1」而不是「最後」（文件：門檻是「這條規則適用的最小值」），看不出來，不另外處理。
72. **分專精開關的遷移資料不放 DB.lua**：專精 → 候選資源只在 `Resources.lua` 一份（`R.SpecCandidates`），遷移 v3 與匯入在執行時借用；
    遷移跑的時機（`DB.Init` 在 `ADDON_LOADED` 之後、匯入在登入後）一定在 TOC 全部載完之後。

**冷卻狀態效果＋引擎小整理（2026-10-03，P1）**

73. **alpha 出口多一個**：計畫列了兩處直接 `item:SetAlpha`（`Bars` 放格、`Visibility.Apply`），實際還有第三處 `Bars.Reapply`（暴雪排版後同步放回）；
    不改的話每次暴雪 `Layout` 都會把變暗／隱藏蓋回條的 alpha，三處一起改走 `ApplyItemAlpha`。
74. **精準重算的判準比計畫嚴**：計畫寫「spellID 是明文數字而且查得到 ⇒ 只標那幾格」。查了暴雪檢視器的 `NeedsCooldownUpdate`：它對 `category`
    （共用冷卻）、`startRecoveryCategory`（GCD 開始時刷新每一格的計時）、`itemID` 另外比對，索引裡沒有這些關係 ⇒ 三個任一有值也全掃。
    沒有這條的話，施放技能觸發的 GCD 事件只會重算被放的那一格，其他格的「隱藏 GCD 轉圈」少補一次。
75. **自訂項目的合併不另開批次**：命中的那幾筆直接標 `rec.dirty`，`Custom` 的 Flush 改成只更新標髒的（`MarkDirty` 照舊全標 ⇒ 全掃的行為不變），
    同一幀的多次事件自然合併。
76. **暴雪 `Clear` 的後掛勾不排補算**：暴雪對沒在冷卻的格子每次 GCD 都會 `Clear`，每次都排 0.1 秒計時器太浪費；那裡只當場重算一次，
    探針觸發的 `Fire` 才排補算。
77. **滑桿標籤用「變暗後的透明度」**（計畫寫「不透明度」）：跟既有的「淡出後的透明度」同一個說法，值的意思一樣（數字越小越淡）。
78. **`/mcdm debug`**：讀框狀態的 `Read`／`Num` 遇到秘密值印「秘密」（原本印 `secret`）；餵過秘密布林的 item 不讀 alpha、直接印「秘密」；
    每顆 item 多印「冷卻狀態＝…（藏）」；多一行「法術索引」。
79. **自訂框的編輯模式**：`Visibility.ApplyAll` 只碰暴雪 item，自訂框在 `EditModeChanged` 時另外延一幀重套（計畫只寫「既有訊號會走到」）。
80. **空的飾品欄不套**（計畫沒寫）：沒有冷卻可判，跟未學會的問號格一樣維持 1。

**常用預設＋複製到其他專精（2026-10-03，P3）**

81. **`spellIDs` 只存主 ID 以外的**（跟物品的 `alts` 對稱）。讀的一律走 `Custom.AuraIDs`（主在前、去重），所以就算哪天存成「含主的全部」也一樣。
82. **嗜血的主 ID 照陣營換**（計畫沒寫）：聯盟用 32182、部落用 2825 的名字與占位圖示；判「已加入」看整組任何一個 ID，換陣營的角色共用設定檔也不會重複加。
83. **時間螺旋用的是 13 個逐職業的增益 ID**，不是喚能師施放的那個法術：光環格認的是身上的增益，暴雪給每個職業的位移技能各一個增益。
84. **藥水一種一列**（計畫寫 `combatPotion…` 一組）：幾種爆發藥水的增益不同、玩家各用各的，合成一格會把「用哪一瓶」藏起來；另外多一組法力藥水。
    其中一種爆發藥水的增益 ID 沒有第二個來源，只做物品那一列、團隊增益不列它。
85. **`CU.Update(rec, placing)` 多一個參數**：替代品在 `Place` 途中換了就不另外要求重排（同一輪的 `Clickable.Place` 會讀到），事件路徑換了才要求。
86. **`Catalog.Info` 對帶替代品的物品回解析後的 `itemID`**，另外多 `mainItemID` 給要看主 ID 的地方（逐法術面板的 ID 那行顯示的是解析後的）。
87. **複製彈窗裡還沒有的專精預設勾**（計畫只說已有的勾著停用）：開這個彈窗就是要複製，預設全勾比較少點；「複製」至少勾一個還沒有的才能按。
88. **「種族技能」「防禦技能」兩個語系 key 沿用既有的**（匯入報告早就有同一個字），沒有另外新增。
89. **層數換色那一層放在條身底下**（計畫寫色塊疊在條上）：暴雪長條的名字／時間是條身自己的 OVERLAY 字，疊在條上面的框一定蓋住字。
    改成 item 的子框（層級＝條身 − 4）自己畫底色、原色填充與各段色塊，暴雪條的填充與底色調成全透明（alpha 0）；停放／還給暴雪時還原。
    結果是無損刷新的提醒色**蓋過**層數換色（計畫原本是被蓋住），還原時 `Glow.ApplyPandemic` 叫 `StackGate.Reconceal` 再調回透明。
90. **換色的閘錨在 item（換色根框）上**，不是計畫寫的 `item.Bar`：暴雪的條身餵過秘密值（`SetValue` 剩餘時間），錨上去整個閘都是秘密錨點；
    裁切框只要蓋得住條身那一截就好，item 整格一樣用。
91. **層數掛勾分兩支**：`RefreshApplications` 那一刻暴雪的 `RefreshActive` 還沒跑（`IsActive()` 是上一次的），所以那條只看光環資料；
    「沒生效 ⇒ 0」改由另一支 `OnActiveStateChanged` 後掛勾與放格時判斷。
92. **層數發光的預覽沿用 `Glow.PreviewActive`**（多看一個欄位），換色不做預覽。

**P6：資源條每種資源自己的設定視窗**

93. **視窗寬 540**（計畫寫 460）：條件規則編輯器的列是照資源條頁的表單寬排的（變數／比較／數值／移除一路排到控件欄 +332），
    460 寬的話「移除」會跑出視窗；540 讓表單寬跟資源條頁一樣（約 500）。
94. **高的滑桿是 1～30**（計畫寫 2～40）：引擎的 `R.SetKeyHeight` 夾在 `R.HEIGHT_MIN／MAX`（1～30），既有測試也鎖這個範圍；照引擎的範圍給。
95. **「跟隨」不進表單簽章、外觀那幾列不藏**：計畫一邊寫「取消後出現」、一邊寫「跟著時整節蓋半透明遮罩」，取後者——
    列一直在、跟著時各列蓋 `Specs` 的停用遮罩（每次套用重判），切換不必換表單（少一份 frame）。
96. **數字格式在血量、醉仙緩勁的視窗也有**（計畫只放法力）：`manaAbbrev` 同時是血量與醉仙緩勁的大數字格式，只放在法力視窗的話，
    沒有法力列的專精（釀酒、防戰…）就改不到了。標籤用新的「數字格式」，說明列寫明三者共用。
97. **征戰聖擊的視窗沒有「長條上顯示數值」、字型、字級**：這一列不印數字（`noText`），那三列對它沒有作用。
98. **視窗標題就是資源名**（計畫提到「視窗標題格式」的字串）：不另外加「設定」字樣，沒有新增格式字串。
99. **「Mana number format」等搬家的字串 key 照舊**；拿掉的只有「Colors and conditions」（九個語系一併刪）。
    「Height is per resource and shared by every specialization too.」搬進視窗的版面那一節、沒刪；資源條頁那裡換成新的一句
    「高度、外觀、顏色與條件規則是每種資源各自設定的：點那一列的『設定…』」。

**增益持續時間的倒數換色（2026-10-03）**

100. **多一支 `ns.SpellOverride(id, key)`**（`Core/DB.lua`，`SpellSetting` 改成先問它）：計畫要 `durationColor` 登記 `SPELL_FALLBACK`，
    但那樣 `SpellSetting` 沒覆寫時回的是條的顏色、分不出「跟隨」與「自訂」，三態讀不到。登記照做（條頁清覆寫、面板初值用得到），引擎改讀覆寫本身。
101. **掛上 `SetUseAuraDisplayTime` 時先問一次 `GetUseAuraDisplayTime()`**（計畫只記後掛勾）：`/reload` 時增益還在的那一格不用等暴雪下一次刷新才變黃。
102. **預覽照套逐法術覆寫**（計畫寫預覽不管）：預覽本來就照套逐法術的去飽和、隱藏倒數、冷卻狀態，持續時間顏色跟著一致，面板改了當場看得到。
103. **設定頁那三列在增益兩條（內建）與長條類的條不顯示**（計畫沒寫）、色票在勾選框關著時停用；兩個顏色抽成純函式 `Decorate.PhaseColors` 方便離線測。

**增益持續中不顯示持續時間（2026-10-03）**

104. **充能法術 0 充能時改餵技能冷卻＋轉圈**（計畫寫有充能就一律 `GetSpellChargeDuration`＋只畫邊緣）：暴雪自己 0 充能時就是畫技能冷卻
    （`CheckCacheCooldownValuesFromCharges` 只在「還有充能而且在回充」時接手），照它。充能數讀得到明文才分得出來；秘密值時照計畫走回充那條。
105. **探針加閘**（計畫寫有物件就 `ArmProbe`）：明文確認沒在冷卻／只是 GCD／充能已滿就不武裝，並在明文確認進了冷卻時叫 `Glow.CooldownStarted`。
    `ArmProbe` 對零長度物件照樣記「武裝中」，暴雪下一次 Clear 會被當成轉好——就是 2026-10-01「幾乎全部發光」那個坑；正常路徑的
    `OnItemSetCooldown` 有同一道閘，這條路不經過它，所以補在這裡。
106. **我們自己的 `Clear` 不轉給 `Glow.OnItemClear`**（計畫說轉過去語意正確）：探針若還武裝著（之前真的冷卻武裝的），那次會被當成轉好、
    誤亮就緒發光；alpha 由緊接著的 `AfterCooldown` 重算，不靠它。
107. **去飽和只跟技能冷卻那條**：有充能在回充（只畫邊緣）那條不去飽和——暴雪那時也是 `cooldownDesaturated = false`。
108. **暴雪的旗標另存 `rec.auraFlag`**，`rec.auraTime`／`rec.auraHidden` 由它＋設定推出（`ResolveAuraFlag`），設定切換才能照現況重判；
    從不顯示切回顯示時 `rec.auraTime` 先留 false（那一刻 Cooldown 上還是我們餵的冷卻，換成黃字會變成「黃字倒冷卻」），暴雪下一次刷新再補。
    立即生效的部分不另排 `Bars.Request`：設定頁改值本來就走 `ApplyEngine` 重新裝飾，`Apply` 末尾的 `SyncAuraHide` 就夠。

**長條類的條收自訂項目（2026-10-03）**

109. **`Catalog.Bar` 也要拿掉長條的閘**（計畫只點名 `Custom.EndFlush`、挑選器與預覽三處）：清單那一層原本就不把自訂項目排進長條類的條。
110. **冷卻狀態那一列在長條上也藏**（計畫只說藏發光那幾列）：`Decorate.Apply` 對長條本來就不給 `cdState`，留著是一個改了沒反應的控件。
    同一道 `when` 閘（`NotAuraNotBar`），沒有另做一套。
111. **光環長條的生效發光照做**（畫在圖示那一格）：計畫說「長條不畫發光」指的是冷卻類的觸發／就緒；暴雪的增益長條本來就有生效發光，光環長條跟它一致。
112. **`SetDurationBar` 的選項照 `Modules/AuraBar.lua` 的 duration 那條**：`direction = RemainingTime`＋`interpolation = Immediate`（計畫只寫 direction）。
113. **脫戰補建容器帶上最後一次放格的尺寸**（`rec.placeW／placeH`）：長條的圖示大小、發光尺寸進簽章，不帶的話補建的簽章對不上、下一輪又換一顆。
114. **暴雪增益長條的占位只畫圖示那一格**（`Core/Bars.lua`，計畫沒寫）：長條上加了光環格會強制固定格位，原本占位圖示會被拉滿整條。
115. 刪長條型自訂群組時，上面的自訂項目照舊回增益圖示（光環）／核心技能（其他），沒有改成回增益長條。
116. 沒有新增語系字串：挑選器在長條頁沿用圖示頁同一段說明；「Custom entries go on icon bars only.」不再使用，九個語系的鍵留著。

**自訂項目的三層範圍：戰隊／職業／專精（2026-10-03，P8）**

117. **`DB.ResolveScopes` 多一個參數 `resolve(raw, scope)`**（計畫是三個清單）：種族技能的解析與「沒學就不列」要用遊戲 API，
    抽成注入的 `DB.CustomView(raw, scope, opts)`，合併本身維持純函式、離線可測。生效清單每一項多 `key`（陣列位置／uid）與 `raw`（原始那筆）。
118. **「沒學就不列」只看法術（含種族技能）**（計畫寫「法術沒學、物品不存在」）：物品要判「這個角色用不到」只能看包包數量，
    那樣藥水用完那一刻整格消失（冷卻還在跑卻看不到），而且包包一變就要整套 membership 重排；裝備欄、光環格也沒有「用不到」可言。
    所以物品／裝備欄／光環格照舊列。設定列的字因此是「未學會時不顯示」（計畫寫「未學會或沒有時不顯示」）。
119. **範圍切換時目標層已經有同身分的 ⇒ 不動、說明「那個範圍已經有一樣的了」**（計畫沒寫）：合併兩筆的覆寫沒有正確答案。
120. **新增時的判重**（計畫沒寫）：這個專精已經看得到同一個（任何一層）或選的那一層已經有 ⇒ 不收。要「這個專精另外一份」用範圍切換。
121. **預覽記號用 Pillow 畫的兩張 PNG**（`Media/scope-shared.png` 兩個人像、`scope-class.png` 盾牌；腳本在 `.claude/skills/miliui-cdm-scope-icons`），
    沒用暴雪 atlas（atlas 名字拿不準、消失時是靜默的，見觀察按鈕圖示那支技能）。職業層染職業色、戰隊層白；長條格畫在左邊圖示那一格的右上角。
122. **種族技能的預設清單只有一列**：顯示這個角色解析出來的那一個；這個專精已經有那個法術（舊版逐個加的）也算「已加入」，避免重複。
123. **刪除只有寬層跳確認窗**：專精層照 2026-09-30 的定案中鍵直接刪（不問）。確認窗是 `Preview.Confirm`（共用一顆，逐法術面板的範圍切換也用它）。
124. **語系 key 用「Scope」**（計畫沒指定）：既有的「Applies to」是資源條條件規則的標籤（zhTW「目標」），意思不同，不能共用。
125. **生效清單不快取**：跟「以增益取代」同一個理由（寫入路徑多，作廢點漏一個就是改了沒反應）；只有「學了沒」與種族技能的解析在同一幀共用結果。
126. **目錄簽章多一段 `CustomSig`**（寬層的生效結果）：換天賦讓職業層的防禦技出現／消失時，靠它廣播 `CatalogChanged` 重排。
127. **逐法術面板的那一格在這個專精不見了就自己關**（勾了「未學會時不顯示」而這裡沒學、被窄層蓋掉、被刪）：不然面板會把它當暴雪的法術畫。
128. **`Catalog_test` 的環境先載 `Core/DB.lua`**（只改載入、斷言不動）：id 解析與三層合併在 DB，跟 TOC 的順序一樣。
129. 拿掉的語系 key（九個語系一併刪）：「Also add to this class's other specializations」（被「適用範圍」取代）、
    「Your race's active abilities that you know. Click one to track its cooldown.」（種族技能清單改成一列，標題換新的一句）。

**格數上限＋溢出到別條（2026-10-04，F1）**

130. **`Core/Overflow.lua` 排在 `Core/Import.lua` 之後、`Core/Catalog.lua` 之前**（計畫寫「Layout 之後、Catalog 之前」）：TOC 裡 Catalog 本來就排在 Layout 前面，
     兩個條件不能同時成立；Overflow 沒有載入期的依賴，放在 Catalog 前面就夠。
131. **佔位才算顆數**（計畫只寫「固定格位的占位也算一顆」）：增益列沒開固定格位時，不在的增益不佔格，算進去會讓來源條明明有空位卻把在的增益擠走。
     所以 Bars 每輪交一支佔位判斷（`Bars.Occupancy`）給 Catalog；設定頁預覽不用它（每格都算）。
132. **溢出結果的 memo 鍵多了 customGen 與佔位判斷的代號**（計畫只寫 flushes＋戳記）：同一輪裡自訂項目的寫入、離線測試換佔位判斷都要立刻反映。
133. **`Flush` 開頭也補「來源條要排 ⇒ 接收條一起排」**（計畫只改 `GroupTargets`）：`B.Request(key)` 直接標髒的路徑（設定頁以外的單條重排）不經過 `GroupTargets`。
134. **接收條算「有光環格」**（計畫沒寫）：光環格溢過去之後持有框是接收條的子框，戰鬥中一樣不能移。
135. **刪群組時清掉指到它的 `overflowTo`**（計畫只寫「接收條被刪 ⇒ 來源條回到不限」）：群組 key 會被下一個新群組重用，留著會指到新的那條。
136. **拖溢來的格跳的彈窗附「前往那條」**，不是「開暴雪冷卻管理器」：順序要到來源條改，不是暴雪面板。
137. **匯入沒有做**（計畫寫 `Convert` 補 `maxIcons`／`overflowTarget`）：`Ayije_CDM`（本機 3.92 與它的語系、預設值）沒有這兩個設定，
     「Max Icons／Overflow To」是另一支冷卻管理器插件的功能，而匯入只讀 `Ayije_CDMDB`。
138. **下拉的第一項是「無」不是「無（截掉）」**（計畫同意）：沒選目標就不截。原因字只有三種（目標不存在時存的值會被 `DeleteBar` 清掉，
     所以那種情況顯示一般說明）；原因字是灰字，沒用黃字（不是需要強調的警告，跟「固定格位」被強制時的黃字分開）。
139. **按鍵鏡射的增益圖示列也不做**（計畫只排除長條類）：跟按鍵文字同一個理由（查到的鍵是觸發它的技能），條頁那三列跟著不出現；以增益取代中的格也不做。
140. **放開照「按下時亮了哪幾格」收，不重算格號**（計畫寫 Up ⇒ 收）：按下變形鍵後頁就變了，重算會對到別格、只能等 2 秒保險。
141. **載具／控制條、寵物對戰時主動作條的鍵不閃**（計畫沒寫）：暴雪那時把 `ActionButtonDown(id)` 轉給 OverrideActionBar／寵物對戰，格號對不上。
142. **`Invalidate` 不當場清格號表，改排一次 `RefreshAll`**（計畫寫整張清掉重建）：它只在一顆自訂物品換了時叫，當場清掉的話沒被重新 Apply 的格會漏掉登記到下次排版。
143. **zhTW 灰字用「快捷列」**（交辦字樣是「滑鼠點動作條不算」）：暴雪 zhTW 官方詞彙是快捷列（本插件既有字串也是）；zhCN 照官方用「动作条」。
144. **效果預覽「按鍵」演示 6 秒**（其他四顆是 5 秒）：每 1.5 秒閃一次，6 秒剛好閃 4 次。
145. **刻度框疊在各段色塊上面**（計畫寫「比填充高一階」）：色塊在填充上面，刻度只高填充一階的話換色那一截的刻度會被色塊蓋掉。
     根框因此往下讓一階（條身 −（`MAX_COLORS`＋3）），刻度框是條身 −1。
146. **層數當填充時暴雪的火花也調透明**（計畫沒寫）：火花跟著時間走，畫在層數條上會指到錯的位置；寫法同 `ApplyBarLook` 本來就做的 Pip alpha。
147. **刻度位置只收 1～N-1、輸入時就丟掉 ≥ 上限的數字**（計畫寫「N-1 或指定幾條」）：第 N 層就是條的右緣；上限之後調小時，存著的位置照
     `TickPositions` 在畫的時候過濾，不改存檔。
148. **「最大層數」沿用既有字串「層數上限」**（`L["Max stacks"]`，自訂格子已經有九個語系的譯文），不另立新 key。
149. **刻度的條身寬由排版的 w／h＋`iconSide`／`iconGap` 推出來**（計畫寫「條寬是 Layout 給的」）：Layout 給的是整格寬，條身要扣掉圖示與間距；
     跟 `ApplyBarGeometry` 的錨法一一對應，仍然不讀暴雪的框。
150. **放格判準抽成 `Layout.AuraSlot`**（F7，計畫寫 entry 判定進 Custom_test 或 Bars 的純邏輯）：`Relayout` 與 `Occupancy` 共用同一支，
     放在本來就是純函式、離線可測的 `Core/Layout.lua`，測試進 `Layout_test`；`Overflow_test` 用它組佔位判斷。
151. **逐法術占位的灰字平常也顯示**（F7，計畫只寫固定格位開著時的停用原因）：控件說明一律下一列灰字，平常是說明、停用時換成原因（同一列換字）；
     停用時勾選框顯示勾著（實際效果），存的覆寫不動。
152. **條頁「空位」下拉在有逐法術占位時也可選**（F7，計畫沒寫）：原本固定格位沒開就停用，玩家只勾單招占位時會卡在「隱藏」、看不到空長條。

**自訂項目的第四層「這個角色」（2026-10-12）**

153. **id 前綴用 `p`**（player；`c`／`k`／`w` 已用，`ParseCustomID` 只認單一字母）：範圍名 `"char"`。
154. **`DB.ResolveScopes` 第三個參數插 `char`**（`shared, class, char, spec, resolve`，照寬 → 窄排）：呼叫點只有 `DB.EffectiveCustom` 與 `DB_test`，全部跟著改；
     沒有用具名表或尾端追加（尾端是 `resolve`，插在中間才跟 `SCOPE_ORDER` 對得上）。
155. **寬層判斷抽成 `DB.IsWideScope(scope)`**：原本散在 DB／Catalog／Preview／SpellPopover 的 `scope == "class" or scope == "shared"` 全部換掉，再加一層不用逐處改。
156. **角色 → 專精的確認字另寫一句**（交辦只給了往角色層搬的字）：專精層是同設定檔、同專精的角色共用，照「其他角色不再顯示」的舊字寫會說錯。
     確認字挑選抽成 `Pop.NarrowScopeText(old, new)`（掛在 `Pop.` 上，SpellPopover 的 Build upvalue 當時貼 60）。
157. **角色名字讀不到 ⇒ 角色層不存在**（交辦沒寫）：`DB.CharKey()` 讀不到會回 `"? - ?"`，拿它當 key 會讓每隻讀不到名字的角色共用一格。
158. **角色層的範圍記號是單一人像、白色**（`Media/scope-char.png`，同一支 Pillow 腳本多一個 `char()`）：職業層才染職業色；戰隊兩個人像 vs 角色一個人像在 8px 下差在輪廓寬度與右上那顆頭。
159. **新增彈窗的預設範圍不變**（`PRESET_SCOPE`）：角色層只是多一個選項，沒有哪一種預設改成角色。

## 待實機驗證

依區塊排，編號連續。打一場記得開 `/console taintLog 2`，看完別 /reload（會清掉 taint.log）。

**暴雪檢視器與引擎**

1. 暴雪 12.1 的 `EquipSlotEssential`／`EquipSlotTracked` 是否真的讓飾品出現在核心／輔助檢視器；沒有的話追蹤項目要補「裝備欄」種類。
2. 增益圖示 item 的 `IsShown()` 在秘密值下是否仍是明文布林（收合模式的前提）。
3. `GetLayoutData` 的格式版本是否仍是 5、`data[2]`／`data[3]` 的欄位位置是否如上（先拿使用者自己的 SV 字串離線解一次）；解不開時退回類別集合順序要能無感。在暴雪面板存版面後，排版最晚一秒內跟上（`CheckFresh` 節流）。
4. item 身分：`GetCooldownID()` 在戰鬥中／首領戰回的是明文 number；登入時 item 已在池子裡（`/reload` 在戰鬥外、戰鬥中各一次），四條沒有被整條停到畫面外。
5. 後掛勾的污染：`hooksecurefunc` 掛在 item 的 `SetCooldownID`／`OnActiveStateChanged`／`SetScale`、Cooldown 的 `SetCooldown`、Icon 的 `SetDesaturated` 上，戰鬥中零 ADDON_ACTION_BLOCKED、零秘密值錯誤。
6. 檢視器本體釘在容器上之後，底部管理框（`BottomManagedFrameTemplate`）與編輯模式重排會不會跟我們拉鋸（SetPoint 後掛勾每次都會釘回來）。
7. 重排只標受影響的條：光環上下、把法術在核心／輔助／自訂群組之間拉來拉去之後，沒有哪一格卡在舊的條上或被停放（認領過期）；`/mcdm debug` 的「認領」數跟畫面一致。
8. 圓角遮罩與轉圈材質只拔一次（`rec.stripped`）：換專精、開關暴雪設定面板、暴雪整條 `RefreshLayout` 之後，圖示仍是直角、轉圈仍是方的。
9. `/mcdm release`：item 在暴雪下一次排版時回到暴雪自己的格線（在那之前沒有錨點、看不到是預期的）；檢視器在畫面中央；觸發發光由暴雪自己畫；之後 /reload 一切接回來。

**外觀與文字**

10. 倒數低秒變色：Cooldown 的 `SetCountdownFormatter` 是否照 FontString 規則解析 format 裡的 `|c` 色碼；自訂 formatter 會不會蓋掉暴雪原本的「1:31」縮寫樣式（我們給了 91 秒／5401 秒的分／時段）。
11. GCD 轉圈：`SetCooldown` 的 duration 在戰鬥中是否明文（讀不到就不藏，會多轉一圈）。
12. 長條換材質（`SetStatusBarTexture`）後暴雪的 Pip 錨點失效——我們把 Pip 熄了，確認沒有殘影。
13. 固定格位的占位貼圖畫在容器的 BACKGROUND 層，暴雪 item 是檢視器的子框：兩者都掛在 UIParent 下，容器的 frame level 必須低於 item 才會被蓋住（item 出現時占位要看不見）。
14. 12.1 增益圖示檢視器裡「無視痛苦」這類數值型 buff 的 `Applications` 文字是否明文；資源條要顯示它的話只能掛 `SetText` 後掛勾照抄字串，不能算。
15. LibSharedMedia 的 border 材質用 backdrop edgeFile 畫在 overlay 上：粗細 1～4 對應 edgeSize 4～16 看起來合理嗎。

**編輯模式**

16. `Selection` 用 `SetScript` 換拖曳腳本後，戰鬥中動作條零封鎖。
17. 戰鬥中進出、拖曳中進戰鬥零 ADDON_ACTION_BLOCKED；資源條（錨在核心技能上）拖曳脫離、施法條拖曳，放手後位置不跳。
18. 暴雪的系統設定對話框：點四條檢視器 ⇒ 看不到也點不到（對話框本身與子孫的滑鼠、滾輪都關了）；點別的系統 ⇒ 正常顯示、每個控件都點得到、滾輪有反應；離開編輯模式再進來也正常。點過四條、離開編輯模式打一場，快捷列零封鎖、`/dump issecurevariable(EditModeSystemSettingsDialog, "attachedToSystem")` 為真（我們不再 Hide 它，不會寫到這一欄）。對話框藏著時暴雪若又為四條之一重建設定列（新的列沒被我們關滑鼠），確認不會出現看不見但點得到的控件。
19. 暴雪 Selection `SetAllPoints` 到覆蓋層後，暴雪自己的磁吸（別的系統吸到冷卻管理器）與 `UpdateClampOffsets` 沒有怪行為；離開編輯模式後 Selection 留著這個錨點（下次進來會重貼）。
20. 編輯模式點一下藍框（沒拖）開那條的設定頁，四條檢視器（暴雪 Selection，後掛勾 OnMouseDown／OnMouseUp）與自訂條都要試；拖完放開不能開。
21. 暴雪的「吸附」開關與格距讀得到（`IsSnapEnabled`、`GetAccountSettingValue(GridSpacing)`），格線原點是畫面中心、單位是 UIParent 座標。
22. 覆蓋層 strata HIGH：條名與提示要蓋得過選取框（MEDIUM／1000、toplevel），但不能蓋過暴雪的編輯模式面板（DIALOG）。
23. 刪掉自訂群組後進編輯模式：那一條的覆蓋層與選取框不再出現。

**設定視窗**

24. `securecall("ShowUIPanel", CooldownViewerSettings)` 從插件開暴雪面板不留污染（開完打一場）。
25. 預覽的 `CooldownFrameTemplate` 在設定視窗裡：`OnCooldownDone` 循環、方角轉圈材質、`SetHideCountdownNumbers` 後沒有暴雪數字。
26. 預覽的像素字（`SetIgnoreParentScale`）在設定視窗裡字級跟真實條一致；設定視窗若被其他插件縮放會不一致。
27. 點擊層（HIGH strata、錨在容器上）在容器被光環格保護連坐之後，開關窗走 `ns.Write` 不被擋。
28. 字高重量：德文／法文客戶端第一次開逐法術面板、設定檔頁的匯入審閱區，換行的標籤不重疊、列高對；挑選器輸入錯誤時灰字那一列把彈窗撐高、不壓到按鈕。

**自訂項目**

29. 容器與光環格持有框的 `IsProtected()`（`/mcdm aura`）；戰鬥中原生增益增減、換樣式（記旗標、脫戰換容器）零 ADDON_ACTION_BLOCKED；暴雪 item 錨在被保護連坐的容器上，戰鬥中重排 item 不被擋。
30. 光環格的 `SetDurationText(fs, { textFormatter, textColor = { curve, RemainingDuration } })` 有沒有被拒、低秒變色有沒有生效；`AddAuraSlot` 的按鈕在 `initializeFrame` 裡 `SetAllPoints(container)` 之後尺寸對不對。
31. 光環格的 HARMFUL（NeverSecret 的減益）在首領戰／M+ 是否照樣顯示；HELPFUL 在秘密值下是否照樣。
32. 自訂法術：`GetSpellCooldownDuration(id, true)` 的 ignoreGCD 是否真的不含 GCD；`EvaluateRemainingDuration`＋`Texture:SetDesaturation` 的去飽和在戰鬥中是否正確；`GetSpellChargeDuration` 的回充邊緣。冷卻讀取改成「位置／樣式變了或事件標髒才做」之後，增益上下造成的重排不會讓自訂法術的冷卻停住。
33. 物品冷卻：`C_Item.GetItemCooldown`／`GetInventoryItemCooldown` 的 start／duration 在戰鬥中／首領戰／M+ 是否明文（讀不到時 arm 過的照跑、沒 arm 的脫戰才出現）；藥水「戰鬥中用了、脫戰才開始冷卻」（enable = 0）的顯示。

**發光與按鍵文字**

34. 觸發發光：`ShowAlert` 後掛勾在首領戰是否照樣觸發；暴雪的 `SpellActivationAlert` 熄 alpha 之後沒有殘影。
35. 就緒探針：`Cooldown` 的 `OnCooldownDone` 在餵秘密 duration object 時是否照觸發；秘密參數被拒 → 改走 duration 物件那條是否照樣觸發；`Clear` 後掛勾在「到期時暴雪先清」的情況是否比探針自己的 OnCooldownDone 早（兩條都會觸發一次就緒，有旗標擋重複）；多充能每回一層亮一次是否符合預期（沒有另外判斷「這次是回充」）。
36. 就緒探針讀暴雪狀態：Cooldown 的 `GetUseAuraDisplayTime()` 在 SetCooldown 後掛勾裡回的是這一次的值（暴雪先 `SetUseAuraDisplayTime` 再 `CooldownFrame_Set`）、明文布林；`HasVisualDataSource_Charges()` 在秘密參數那條路上回的是對的。光環型技能（顯示光環時間的那段）不會亮就緒。
   ~~`C_Spell.GetSpellCooldown` 的 `isOnGCD`／`isActive` 戰鬥中是明文（GCD 閘靠它；讀不到時會退回舊行為＝GCD 結束整排亮）：戰鬥中連按幾招，只有真的轉好冷卻的那格亮。亮著的時候按下那一招，發光當場熄；按別招（只有 GCD）不熄。裝了 Masque 時「觸發」樣式是方形、四角貼齊圖示，顏色照設定上色（去飽和＋染色），循環速度跟暴雪版一致。~~ ✅ 2026-10-01 實機通過。
37. 無損刷新：`ShowPandemicStateFrame` 在增益圖示／長條上真的會叫（暴雪在 OnUpdate 裡每幀叫，後掛勾有「狀態沒變就走」）。
38. 按鍵文字：變形／姿態列（`GetBonusBarOffset`）、動作條 6–8 的綁定名、`FindSpellActionButtons` 對覆寫法術回不回格子。
39. 發光宿主（overlay 底下的子框）在 item 被停放（alpha 0、畫面外）時 MiliUIGlow 的 driver 仍在推（可見度閘看的是 IsVisible，alpha 0 仍算可見）——停放時我們已經 Stop，確認沒有漏掉的。

**資源條**

40. 點數型每格一顆 StatusBar（`SetMinMaxValues(i-1, i)`＋`SetValue(目前值)`）在秘密值下亮格正確；首領戰／M+ 中 `UnitPower("player")` 是否仍是明文（`/mcdm debug` 每列印「秘密 是／否」）。
41. `UNIT_POWER_FREQUENT` 綁 player 後能量平滑；回滿時 `UNIT_POWER_UPDATE` 保底有到。
42. 光環型（漩渦之武、矛尖）`GetPlayerAuraBySpellID(...).applications` 在戰鬥中是否讀得到；讀不到時層數顯示 0（直接餵 SetValue 也不會壞）。
43. 法力列 `smooth`（`Enum.StatusBarInterpolation.ExponentialEaseOut`）的觀感；德魯伊變形時清單切換不閃。
44. 單位框架的資源條跟隨本插件的顏色：登入後不必等四條檢視器認領完就換色；在資源條頁改顏色／規則，單位框架那邊 0.2 秒內跟著變（`ResourceStyleChanged`）；互斥偵測成立（另一支冷卻管理器插件開著）時照樣退回那一支的顏色。

**施法條**

45. 受限內容裡 `UnitCastingInfo("player")` 的開始／結束是不是秘密值（是的話刻度只能平均分、延遲與蓄力分階不畫）；`C_Secrets.HasSecretRestrictions()` 的值。
46. `UnitChannelInfo` 第 10 個回傳（蓄力階數）與 `GetUnitEmpowerStageDuration` 在戰鬥中是否明文；蓄力四階的顏色切換時機與暴雪的階段動畫一致。
47. 隱藏暴雪施法條 → 取消勾選 → 暴雪條立刻恢復運作（`IsEventRegistered` 回的 unit 參數、`RegisterUnitEvent` 裝回去）；打一場確認零 ADDON_ACTION_BLOCKED。單位框架的玩家框施法條也開著時，取消勾選暴雪條**維持隱藏**（`/mcdm debug` 施法條那行印「單位框架也在隱藏」）。
48. 延遲量測：兩個戳記都在派送當下取；SENT 與開唱在同一幀（`GetTime()` 相同）時退回 `GetNetStats` 的世界延遲——`/mcdm debug` 的延遲有沒有常常帶「（GetNetStats）」、量到的值是否跟 `GetNetStats` 同一個量級。
49. 載具上施法（player／vehicle 兩個 token）畫得對；`UNIT_SPELLCAST_FAILED` 的 castGUID 比對。

**自訂格子**

50. （已改掉：不再讓任何東西貼在高度 0 的容器上）沒有自訂格子的專精／角色：輔助技能照樣顯示在核心下方 1px；加了格子之後輔助往下讓，刪掉又回來。
51. 加一列／刪到沒有列：收合狀態切換時輔助技能跟著移動、不閃；戰鬥中清單變了（充能法術學會／忘掉）時收合的偏移延到脫戰才換，期間不報錯。
52. 輔助技能有光環格（持有框保護鏈）時，自訂格子容器被連坐成保護框：戰鬥中 `SetPanelSize` 走 `ns.Write` 記帳、脫戰補做，零 ADDON_ACTION_BLOCKED。
53. 編輯模式：空的自訂格子覆蓋層（一列高）壓在輔助技能覆蓋層上緣，兩個選取框都點得到、拖得動；拖自訂格子時輔助跟著走。
54. 「法術充能／光環層數」兩顆按鈕的滑鼠提示：DIALOG 等級的彈窗上 GameTooltip 蓋得過彈窗、長字換行不超出螢幕。

**自訂格子升級與補齊的職業資源（2026-09-30）**

55. 充能列：裁切框兩點錨在閘門 StatusBar 的填充貼圖上，閘門空（值 ≤ min）時填充貼圖寬 0／藏起來，裁切框是否真的收成 0 寬（下下一格起看不到回充條）；
    閘門滿時裁切框跟格子一樣大；`SetValue(秘密充能數)` 之後裁切框的錨點仍有效（秘密錨點只擋讀取，不擋排版）。
56. 回充條 `SetTimerDuration(GetSpellChargeDuration(id), nil, ElapsedTime)` 是否從空平滑長到滿；每次 `SPELL_UPDATE_COOLDOWN` 重餵同一段時間不會讓條跳回 0；
    滿充能時 `GetSpellChargeDuration` 回什麼（nil 或零長度物件）——秒數 Cooldown 用 `clearIfZero = true`。
57. `GetSpellCharges().isActive` 在戰鬥中／首領戰是明文布林（文件標 NeverSecret）；「只在回充中」在最後一格回滿的瞬間藏起來。
58. 層數列與 auraBar：`SetApplicationBar` 在 12.1.0 正式服存在（`live` 分支的 `Blizzard_CustomAuraButton.lua` 有）；按鈕是 `AddAuraSlot` 當下建（`/mcdm debug` 的「交條 是」）；
    沒有光環時條是 0、按鈕藏起來；首領戰／M+ 中層數照樣跳。**旋風斬**（85739／190411）的層數真的寫在這顆光環上、上限 4；**橫掃攻擊**（260708）的上限 12／18 與天賦 1261049。
59. 鐵鬃：~~每施放一次是一顆獨立的光環~~ 2026-10-08 實測是單顆光環疊層數，~~已改 applications 型~~ 同日再改成剩餘時間條（auraTimer）＋中間層數＋每層刻度線，
    **不是分段列**（設定視窗沒有分段間距）；驗收項見下面「2026-10-08 補」那段的鐵鬃。
    **層數列的文字內容**（2026-10-08，資源條 auraBar 的 `auraText[key]`、自訂格子層數列的 `text.mode`）：層數／剩餘秒數／
    層數 (剩餘秒數)／剩餘秒數 (層數)，全由引擎寫（`SetApplicationCount`＋`SetDurationText`）。待驗：四種都印得出來、戰鬥中照常；
    「層數 (秒數)」的括號走 `SetDurationText` 的 `textFormat = "({})"`；**層數一律給 C 端 `NumericRuleFormatter`（"%d"／"(%d)"）**，
    為了 1 層也印（不給格式器時引擎 `applications > 1` 才印；光環不在時按鈕藏著，不會印 0）——第 69 條記過「層數給格式器整顆容器壞掉」，
    這裡是 C 端格式器、未驗證：壞了（報錯或整列不出來）就把 `Modules/AuraBar.lua` 的 `st.countFormatter` 拿掉（退回 1 層不印、沒有括號）。
    **2026-10-08 補（對照 YHUD／EllesmereUI）**，全部待實機驗證：
    - **鐵鬃**（`Modules/CastStacks.lua`）：畫法比照 YHUD／EllesmereUI——**剩餘時間條**（auraTimer：引擎用光環到期時間＝最晚那層）
      ＋**中間層數**（`castCount`，引擎寫進同一顆按鈕，"%d" 格式器）＋**每層一根刻度線**（`castTimers`，位置＝該層剩餘／總時間，
      依 `UNIT_SPELLCAST_SUCCEEDED` 推算：7 秒、Ursoc's Endurance 393611 是 9 秒、Guardian of Elune 155578 搗擊後 15 秒內下一發 +3、
      狂暴恢復用掉；死亡／換型態清空；有層時才跑 OnUpdate）。兩個勾選預設都開、不印秒數（使用者 2026-10-08 定案；
      先前做過的「每格遮罩＋每格秒數」已拿掉）。驗：條身跟最晚那層一起歸零、層數 1 層也印、刻度線往條的起點移動並在到期時消失、
      戰鬥中照常、刻度線在填色之上文字之下。
    - **新列**：惡魔核心 264173、秘法齊射 1242974（上限 `GetSpellMaxCumulativeAuraApplications`，退 20／25）、
      **Frozen 1221389（目標身上你上的減益，容器 unit = target、`HARMFUL|PLAYER`，換目標叫 `UpdateAllAuras`）**、
      火焰衝擊充能（點數型，`GetSpellCharges` 轉手）、狂暴 184362（1226662 那列 2026-10-09 拿掉：
      中文名也是「征戰聖擊」，跟鏡射列重複）。驗：各列有值、Frozen 換目標會跟著換、戰鬥中照常、名字是對的中文。
    - **無視苦痛的剩餘時間細線**（`ipDuration` 預設開）：同一顆按鈕再交一條 `SetDurationBar`。驗：跟層數條同時運作、刷新時跟著回滿。兩段字不互相錨定、各自貼中線，字長不同時偏離正中一點屬預期。
    `layout` 的 elementWidth（小數）有沒有被接受；從右到左時 `SetFlowLayoutAnchorPoint("TOPRIGHT")`＋`SetFlowLayoutGrowthDirection(Left, Down)` 是否生效。
60. 容器讓資源條／自訂格子面板變保護框：`IsProtected()` 是否真的往上傳到列與 root（`/mcdm debug` 的「延到脫戰」）；戰鬥中改設定、上限事件、換型態時零 ADDON_ACTION_BLOCKED；
    保護框上 `SetAlpha`／`SetAlphaFromBoolean`（條件規則、顯示時機、淡出）戰鬥中不被擋。12.1.5 的 Cooldown setter 標了 `IsProtectedFunction`：我們的秒數 Cooldown 不在保護鏈上，確認沒被擋。
61. 醉仙緩勁：`UnitStagger("player")` 戰鬥外明文、副本戰鬥中間歇秘密；每跳 `UNIT_HEALTH` 有到（沒有的話條不會隨時間變短）；三段色切換與沿用上一段的觀感。
62. 無視苦痛（2026-10-02 起只剩容器沒好時的退路，主路徑見 135）：`UnitGetTotalAbsorbs`／`UnitHealthMax` 秘密值直接餵；寬 W／0.3 的條被裁在列裡、滿條＝三成最大生命；`UNIT_ABSORB_AMOUNT_CHANGED` 在盾被打掉時有到。
63. 冰刺（205473）戰鬥中 `GetPlayerAuraBySpellID` 讀得到層數；噬靈魂碎片的兩個光環（1225789、1227702）與化身（1217607）ID、上限 50／35／40 是否仍對。

**光環剩餘時間條（2026-09-30）**

64. 黯黑力量（395296）與秘法靈魂（451038／1223522）：`includeSpellIDs` 對玩家自己的增益在首領戰／M+ 照樣比對得到（`/mcdm debug` 的「容器 ready／交條 是」）；
    按鈕在增益出現時才顯示、條從滿往下縮（`SetDurationBar` 的 `RemainingTime`），增益消失時回到空條；從右到左時縮向右邊（`SetReverseFill`）。
65. 黯黑力量被噴發／蓄力法術延長時條跟著變長（引擎用光環當下的持續時間，不必知道上限秒數）；延長瞬間是跳一下還是平滑（`interpolation = Immediate`）。
66. 開「長條上顯示數值」：秒數由 `SetDurationText` 印在條中央、字級跟著設定、剩 5 秒起一位小數；關掉再打開、改字級時換一顆容器（簽章）而不報錯。
67. 秘法靈魂的天賦閘：`C_SpellBook.IsSpellKnown(449619)`（歐爾的記憶，英雄天賦被動）是否回 true；`C_ClassTalents.GetActiveHeroTalentSpec()` 在Sunfury時是否回 39。
    兩者都不成立時非 Sunfury 的秘法法師不會多一列空條；換英雄樹（`TRAIT_CONFIG_UPDATED`）後列跟著出現／消失。黯黑力量的閘 395152 在增輝是否 IsSpellKnown。
68. 增輝／秘法的資源條面板因為容器變保護框：戰鬥中改設定、換天賦零 ADDON_ACTION_BLOCKED，脫戰補重排。

**音效（2026-09-30）**

69. 就緒音效：只設音效、沒開就緒發光的法術照樣響（探針有建：`/mcdm debug` 的「探針 N 顆」會增加）；GCD 不響；
    多充能每回一層響一次；同一個法術 1.5 秒內不重複；`/reload`、過圖、進出副本後 2 秒內不響（冷卻剛好在那時轉好的會被吃掉，是預期）。
70. 暴雪增益 item：`TriggerAuraAppliedAlert`／`TriggerAuraRemovedAlert` 的後掛勾在戰鬥中、首領戰、M+ 都有到，零 ADDON_ACTION_BLOCKED、零秘密值錯誤
    （`/mcdm debug` 的「增益掛勾 alert」）；刷新同一個增益（重新施放、換一個光環實例）不會連響「消失＋出現」；
    切換目標時追蹤目標身上減益的 item（`OnNewTarget`）會不會誤響。
71. 增益長條與增益圖示同一個法術各自一個 item 時只響一次（節流 key 是 cooldownID）。
72. 光環格 `AddAuraSound`：戶外登記成功（`/mcdm debug` 的「光環格登記 N 筆」）、出現／消失都響、聲道照設定；
    `throttleSeconds = 1.5` 被接受（被拒的話會退成不帶節流再登記一次，`登記失敗` 計數會 +1）；
    副本裡 `ShouldAurasBeSecret()` 為真時改設定 ⇒「待登記」，出副本後補上；登記過的在副本／首領戰／M+ 裡照樣響；
    過圖（`PLAYER_ENTERING_WORLD` 撤掉重登）後不會重複響兩次。`soundFileID`（LSM 回數字的音效）是否照樣播。
73. `LOADING_SCREEN_ENABLED` 在 `/reload` 時有沒有到（沒到也有 `PLAYER_ENTERING_WORLD` 的 2 秒保底）。
74. 下拉清單一百多項：選單裁在 14 列、滾輪捲得到最後一項；「試聽」在沒選時停用。

**錨定的排開（2026-09-30）**

75. 自訂格子改成「核心技能／在它上方」：跟資源條排開（資源條 → 自訂格子 → 施法條，由內往外）、輔助技能留在核心下方；
    改回下方、改成跟著施法條、資源條開關，每一步都零 Lua 錯誤（`SetPoint` 的「錨在依賴自己的框上」），位置當場更新。
76. 舊存檔（輔助跟著自訂格子、施法條跟著資源條）在格子移到上方時：輔助排在核心下方、沒有東西疊在一起。
77. 戰鬥中在設定頁改「跟著哪條走／邊」：不報 ADDON_ACTION_BLOCKED，脫戰後整疊一次排好。
78. 編輯模式拖走資源條：施法條當場補位貼回核心、不跟著游標跑；放手後不跳。
79. 倒數的「分／時」照客戶端語系：zhTW 顯示「4分」「2小時」（`COOLDOWN_DURATION_MIN`／`_HOURS`，暴雪給冷卻倒數用的字串；
    格式不是「單一個 %d」的語系退回 `%dm`／`%dh`）。輔助技能那種小圖示上「2小時」會不會太寬。

**進場與換專精（2026-09-30）**

80. 排追隨者地城／隨機隊伍被系統換專精（懲戒 → 神聖）進副本：核心技能每一格都是本插件的樣式（沒有比格子大的圖示、
    沒有深色外框、層數字型一致），輔助技能有顯示；出副本換回來也正常。壞掉的話當場 `/mcdm debug` 再 `/reload`。
81. `/mcdm debug`：「圖示套皮插件：已請它跳過」；各檢視器那行的「顯示＝true」「大小」是 1 或編輯模式設的值；
    診斷記錄在進副本後有 `[resync] loading`／`world`，清單真的漏過的話有 `[adopt]`。
82. 圖示套皮插件讓位之後：四條檢視器的圖示都沒有它的皮（圓角遮罩、外框圖），戰鬥中新出現的增益圖示也一樣；
    它的設定裡把冷卻管理器那幾個群組開關來回切，圖示不受影響。
83. 戰鬥中天賦不能換，但戰鬥中進場（重連、召喚）時 `Resync` 的結構級照常記帳到脫戰，零 ADDON_ACTION_BLOCKED。
84. 移除：預覽上任何一格按中鍵都直接消失（不留暗格）、畫面上同步不見；左鍵開的面板是「從這條移除」＋「還原此法術」。
    按「＋」：第一區後段有灰階的「已移除（原本在：…）」，點一下回到這條；別條的挑選器也能把它收進去。
    自己加的項目移除後不在挑選器上（整筆刪了），要的話重新輸入 ID。
85. 挑選器開著按「開暴雪冷卻管理器」：挑選器不關，整片蓋上「暴雪面板開著」的說明；暴雪面板關掉後自動重讀。
86. 「要先去暴雪面板加」那一區沒有問號：戰鬥藥水／治療藥水／治療石是類別圖示與暴雪的標題，空的飾品／武器欄是空格圖與欄位名。
87. 挑選器「要先去暴雪面板加」照暴雪面板的分頁分兩排（「法術」／「增益效果」，名稱用暴雪的字串）：同一件飾品在兩排各一格
    （一個追蹤冷卻、一個追蹤它給的增益）不再像重複；增益那排的提示多一句「這一格追蹤的是它給的增益，不是冷卻」。
    兩排各自的數量跟暴雪面板兩個分頁的「不顯示」「不顯示：物品」加起來一致。
88. 裝備欄項目（飾品）放在核心技能：按任何技能進 GCD 時那一格**不再變灰**（暴雪對裝備欄項目在 GCD 期間拿
    `GetInventoryItemCooldown` 回的 GCD 當真冷卻、`isOnGCD` 寫死 false；我們在 `SetDesaturated` 後掛勾重判）。
    真的用掉飾品進冷卻時照樣變灰；戰鬥中（讀到秘密值時走「不含 GCD 的法術冷卻是不是零」交給引擎）也一樣。
    開了「隱藏 GCD 轉圈」時飾品那一格的 GCD 轉圈也一起藏。
89. 沒有自訂格子的專精（例如被系統換成神聖）：輔助技能有顯示、貼在核心技能下方；切回有格子的專精時輔助排到格子下面。
    `/mcdm debug` 的「跟隨」欄：格子收合時輔助是「pips（貼 essential）」。
90. 資源條頁「這個專精要顯示哪些」：取消勾選當場少一列、`/reload` 後還是關的（原本寫成 `(not on) and false or nil`，
    永遠存成 nil）。
91. 清單上有、暴雪卻沒有給框的**非裝備欄**格：設定頁預覽那一格是暗的、提示寫「暴雪的冷卻管理器目前沒有顯示這一格」；
    `/mcdm debug` 的診斷記錄有 `[missing]`。此時請打 `/mcdm debug` 再 `/reload`，從存檔的 item 現況看暴雪那邊到底有沒有
    那顆框、身分是什麼（`[identity]` ＝ 後掛勾漏接、下一輪已救回）。
    **裝備欄冷卻格（飾品拖進核心／輔助之後條上沒出現）改由我們代畫**（2026-10-05）：原位置畫飾品欄框、預覽那一格不暗、
    提示寫「暴雪的冷卻管理器沒有給這一格，改由米利照裝備欄自己畫」；診斷記錄是 `[proxy]` 不是 `[missing]`。
92. 挑選器「自訂 ID」的說明多一行「官方的飾品監控不穩定，建議改用『裝備欄』按鈕」（增益圖示列／增益長條／長條群組上
    指向「飾品欄增益」按鈕）。預覽上暴雪沒給框的裝備欄那一格現在是代畫格，提示不再帶這一句（已經是照裝備欄畫的）。
93. 自訂 ID 的輸入彈窗開著時，按住 Shift 點背包／角色面板的物品、法術書或天賦的法術：ID 自動填進輸入框、下面灰字寫出名字，
    按確定才加（`Picker.TakeLink`，後掛勾 `ChatFrameUtil.InsertLink` 與 `HandleModifiedItemClick`，彈窗沒開不收）。
    物品彈窗點到法術（或反過來）只給一行說明、不填。聊天輸入框同時開著時連結也會照常插進聊天框。
    物品彈窗確定／取消上面有一顆「開啟背包」（法術／光環彈窗是「開啟天賦與法術書」）：點了開背包（裝 Baganator 時開它的背包），
    之後點背包裡的物品使用不會被擋（走 secure `/click MainMenuBarBackpackButton`，不是插件 Lua 開）。
    先開法術彈窗再開物品彈窗（或反過來），按鈕開的是對的那個視窗。
94. 資源條的數值預設開、16 號字、置中（新設定檔／恢復預設才會套到；既有存檔不遷移，要自己勾「在條上顯示數值」）。
    預設列高 8 的條上印 16 號字，數字會上下各突出幾像素、相鄰兩列的數字可能互相碰到——要跟舊套組一樣就把列高調成 16。
95. 輸出專精（暗牧、元素、增強、三系術士、平衡、湮滅、強化）：資源條預設沒有法力；「這個專精要顯示哪些」裡法力那一列預設不勾，
    勾起來就出現、再取消又消失，`/reload` 後照存的。治療專精與法師預設照舊顯示（跟 Ayije_CDM 的預設一致）。（每個專精的預設在 `Resources.lua` 的 `DEFAULT_OFF`；
    `rows[specID][key]`：nil＝照預設、true／false＝強制；2026-10-02 起分專精存，見 136。）
96. 設定視窗開著（沒進暴雪編輯模式）：每條上面有覆蓋層（職業色邊、條名），**直接拖就能移動**，條與條對齊與套組磁吸都在（不吸格線：看不到）；
    **按住 Shift 拖曳不吸**（暴雪編輯模式裡也是：Shift 一律不吸，不再是「反轉」）。點一下仍是開那條的設定頁。
    設定視窗開著再進暴雪編輯模式：點擊層收起、換成選取框；出來又換回點擊層。戰鬥中設定視窗鎖著、點擊層不出現。

**從 Ayije_CDM 匯入**

97. 兩支都開著登入：彈窗三顆鈕（「從 … 匯入」是主按鈕、另外兩顆一般樣式），字沒有被截斷；說明多一段匯入的說明。
    對方存檔裡沒有這隻角色的設定時只有原本兩顆。
98. 按「從 … 匯入」：重載後 `Ayije_CDM`／`Ayije_CDM_Options` 都已停用；設定檔清單多了「Ayije：Default」等，這隻角色正在用它；
    聊天框印了摘要（設定檔數、自訂群組數與待對應數、光環格數、沒匯入的類別、「沒改過的用本插件預設值」；對方存檔裡有其他角色時多一行「另外 N 隻角色…」）。
    換另一隻角色登入：**不再跳互斥彈窗**（插件列表裡對方在每隻角色都是停用）、直接落在它在對方插件裡用的那份「Ayije：…」；
    回到第一隻，調過的設定都還在。
99. 位置對照：核心技能、增益圖示、增益長條、輔助技能跟匯入前在對方插件裡的位置一樣（誤差 1 像素內）；資源條貼在核心技能上方、
    施法條在資源條上方。對方用的材質（例如 `TukTex`）在它停用後本插件還讀得到（讀不到會退回純色）。
100. 自訂群組：目前專精的群組法術都在（`/mcdm debug` 沒有這個專精的「匯入待對應」）；切到另一個有群組的專精後，群組也自動有法術
     （第一次切過去時對表）、`/mcdm debug` 那一筆消失。往左長的群組順序跟對方一樣（第一個法術在最右邊）。
101. 光環格（例如回春術）在每個列在 `ungroupedCustomBuffOrder` 的專精都出現在增益圖示上（匯入不寫 order 表 ⇒ 接在原有的格後面；要排前面自己拖），占位圖示照對方的設定。
102. 資源條：聖能等顏色與條件規則（聖能 ≥3／≥5 換色）跟對方一樣；列高 16。
103. 兩支再同時開一次登入：按鈕字變成「重新從 … 匯入」，按下去覆蓋的是上次那幾份（設定檔清單沒有多出「(2)」）。
104. 設定檔頁最下面「從 … 匯入」一節：對方已安裝時「啟用 … 並重載」可按、按了重載後出現彈窗；沒安裝時按鈕停用、灰字寫「沒有安裝」；
     匯入過的話灰字多一行「上次匯入：日期（N 份設定檔）」。
105. 左欄的自訂群組在「目前專精沒有內容」時整顆變暗（alpha 0.45），滑過有說明；按「＋」加東西、拖圖示進去、移除到空、
    換專精、換設定檔都會即時更新。內建的四條不會變暗。群組本身仍是設定檔裡所有角色共用的（使用者 2026-10-01 定案：不做範圍）。
106. 自訂項目新種類「裝備欄位」（`kind = "slot"`，`slot = 13／14`）：挑選器「自訂 ID」多一顆「飾品欄」，選飾品 1 或 2（按鈕上帶現在裝的名字），
    不用輸入 ID。格子追蹤「現在裝在那一格的物品」：冷卻、數量、提示（`SetInventoryItem`）、按鍵文字都照那件物品；換飾品
    （`PLAYER_EQUIPMENT_CHANGED` 標髒）自動換，空格顯示空格圖並去飽和。同一專精同一格只能加一次。這條路完全不經過暴雪的
    冷卻管理器，所以它的飾品項目不穩定也不影響；「官方的飾品監控不穩定」那句提示改成指向這顆按鈕。
    2026-10-05 起：這顆鈕只在核心／輔助／圖示群組上是「飾品欄」（冷卻格，增益生效時疊增益持續時間，見 318～324）；
    增益圖示列／增益長條／長條群組上換成「飾品欄增益」（`kind = "slotbuff"`）。
107. ESC 選單「米利UI設定」滑過展開的清單裡有「米利的冷卻管理器」（`MiliUI_MenuEntries`，order 25），點了開設定；本體「插件」頁
    的那一列也改走這個入口。小地圖按鈕本來就有（`/mcdm minimap` 開關），裝了米利的小地圖時會被收進它的按鈕收納、圖示正確（`btn.icon`）。
108. 增益長條（與長條型自訂群組）不畫按鍵文字，條頁的「效果」節也沒有「按鍵文字」那一小節（主題頁與圖示條照舊）。
109. 自訂圖示群組勾「可點擊」後：自訂法術、自訂物品、飾品欄、從核心拖進來的暴雪技能（含暴雪的飾品格），左鍵與右鍵都會施放／使用；
     光環格照舊只有提示、點了沒反應（鈕收起來）。`/framestack` 看得到 `MiliUICDM_Click_<條>_<格>` 蓋在格子上。
110. 戰鬥中：鈕照樣可點；戰鬥中改勾選、加減群組內容不跳 ADDON_ACTION_BLOCKED，脫戰自動補上（新加的那格脫戰後才可點）。
111. 勾了之後版面節的「固定格位」變成停用＋黃字原因（「這條設成可點擊時固定開啟…」）；取消勾選回復成可勾、灰字。
     條上同時有光環格時講的是光環格那句。
112. 群組 strata 設成 BACKGROUND／LOW（暴雪 item 蓋在鈕上面的那種順序）時點擊是否仍可用（暴雪 item 自己若收點擊，
     這種順序會點不到；那就要把鈕的層級／strata 往上提）。
113. 有天賦覆寫的法術（例如換了圖示的那種），點了放的是覆寫後的那個。
114. 開著設定視窗時拖曳（ClickLayer 在 HIGH）照舊、不會誤施放；進編輯模式鈕收起來、拖曳照常（群組 strata 設 HIGH 也一樣），
     離開編輯模式鈕回來、照樣可點。
115. 滑過提示的位置、按鍵文字、發光、淡出都跟沒勾一樣；提示開關關掉時滑過什麼都不出現（暴雪自己的也不出現）。
116. `/console taintLog 2` 後打一場（含戰鬥中點鈕施放），taint.log 沒有 MiliUI_CooldownManager；取消勾選後那條容器
     戰鬥中移動（編輯模式、錨定的條變高）照樣延到脫戰、不報封鎖。
117. 顯示條件不成立（例如「只在戰鬥中顯示」的群組在戰鬥外）淡到 0 時，鈕還在原地收點擊：確認玩家能不能接受，
     不能的話再做 secure 狀態驅動（見「可點擊的自訂群組」的已知限制）。
118. 資源條格距 0：聖能、氣旋武器、連擊點等點數型，相鄰兩格之間是 1px 黑線（不是 2px），最左／最右的外框也還是 1px；
    自訂格子（充能／層數）同樣。從右到左填充時一樣。格距 1 以上照舊。
119. 新設定檔（或資源條頁「恢復預設」）：列高 14、字級 14、格距 0；聖能 ≥3 換粉紫、≥5 換紅，氣旋武器 ≥9 換粉、≥10 換紅。
    既有設定檔不變（不遷移）；已有規則或規則刪光的設定檔不會被補回預設規則。
120. 死騎符文（資源條與單位框架兩邊）：轉好的靠左、在轉的往右依剩餘時間排，用掉一顆時不跳格；在轉的格子填進度、印剩餘秒數，
    排隊中（第四顆以後）不填不印；全部轉好後 ticker 停掉（單位框架看 `/muf debug` 的 Metro 清單沒有 `classpower_rune`）。
    從右到左填充時，進度從右邊長起。倒數關掉時中間照舊印轉好的顆數。
    （2026-10-01 實機通過：排序、回充進度、秒數、排隊中不填、ticker 停掉；剩從右到左與倒數關掉兩項未看）

**圖示外觀：Masque**

121. 主題頁「圖示外觀」選 Masque → 跳重載確認框 → 重載後核心／輔助／自訂圖示群組、增益圖示、增益長條（只有圖示那一格）都是 Masque 選的皮；
     倒數／充能／層數文字、轉圈色、去飽和、按鍵文字、發光、淡出照舊。按取消的話設定留著、畫面不變，再改別的設定不會一直追問。
122. 戰鬥中才生出來的格子（戰鬥中換天賦被整條重取出、新上的增益）有套到皮；可點擊群組（item 在保護鏈上）戰鬥中新增的格子
     先是米利樣式、脫戰換成 Masque 的皮，零 ADDON_ACTION_BLOCKED。
123. 無損刷新期間 Masque 皮外面出現我們那圈彩色邊框（粗細 0 時是 1px），刷新窗口過了就消失；長條的條身換色照舊。
124. 改條的尺寸（每列上限、兩列尺寸、長條高度）之後皮跟著重套、不歪；佔位圖示（固定格位）跟真實格同一張皮。
125. Masque 設定裡停用「MiliUI Cooldown Manager」群組：聊天框一行提示、圖示回到米利樣式（可能留著 Masque 預設皮的外框圖），
     /reload 後乾淨；再啟用回到 Masque 的皮、我們的邊框不殘留。換皮（SkinID）之後轉圈色仍是我們設的。
126. 同時裝 MasqueBlizzBars：它的冷卻管理器群組裡沒有我們的 item（印記照舊），不會兩張皮疊在一起。
127. 「開啟 Masque 設定」：先關我們的設定視窗、Masque 的設定出現在最上層並能找到我們的群組；戰鬥中按了沒反應（Masque 自己擋）。
128. `/console taintLog 2` 打一場：Masque 寫在暴雪 item 上的欄位（`_MSQ_CFG`、Cooldown 的 `_MSQ_Color` 等）沒有讓暴雪的冷卻管理器
     或快捷列出現污染／秘密值錯誤。

**資源條排序、血量條、施法條暴雪材質（2026-10-02）**

129. 血量列（2026-10-02 加）：每個專精的「這個專精要顯示哪些」最後都多一列血量、預設不勾；勾起來出現在最下面。
     脫戰與副本／M+ 戰鬥中（`UnitHealth` 是秘密值）條都跟著血量動、`smooth` 有內插、數值文字照縮寫印（`AbbreviateNumbers`）、
     勾「生命力顯示百分比」印百分比；`/mcdm debug` 那一列「秘密 是」也照樣畫。最大生命變了（增益、裝備）上限跟著換。
     預設職業色；取消「填充用職業色」改用色票的顏色。沒有勾血量列的職業，受傷時資源條不會跟著重畫（`healthShown` 閘）。
130. 血量門檻換色：開了之後設 50% 橘、20% 紅，脫戰、副本、**M+** 都照段換色（C 端求值，不受秘密值影響）；
     門檻增刪／改百分比／改色當場生效；改了職業色開關，最高那段（底色）跟著換。門檻彈窗「新增門檻」滿 6 筆時停用。
131. 施法條材質選「暴雪施法條」：填充是內建施法條的漸層灰階 × 我們的顏色（施法、引導、蓄力四階、斷法就緒）；
     **不可打斷**的施法變灰（同一張圖、顏色由曲線決定）；打斷／失敗是紅色；火花貼在填充前緣；換回其他材質時不再是灰階。
     底色仍是 `bgColor`。圖集名若在某個版本查不到會退回純色（看 `/framestack` 填充貼圖）。
     **它是預設材質**（DB v2 遷移：還是舊預設「純色」或沒存的設定檔換成它，選過別的不動）：
     升級後第一次登入，原本純色的施法條變成暴雪材質、選過 LSM 材質的照舊；`schemaVersion` 變 2。
132. 資源條列的順序：在設定頁按上移／下移，畫面上的列與設定頁的「這個專精要顯示哪些」順序一致（P6 起沒有「顏色與條件」那一段了）；
     第一列的上移、最後一列的下移是停用的；換專精後，別的專精沒排過的資源維持預設順序、排在排過的後面；
     `/reload` 後順序照存的；「恢復預設」回到預設順序。

**資源條補齊（2026-10-02）**

133. 毀滅術：靈魂裂片的格子照碎片零頭填（例如 3.7 顆 ⇒ 前三格滿、第四格七成而且暗一階），條上印 `3.7`；痛苦、惡魔照整數。
     副本戰鬥中 `UnitPower(…, true)` 是秘密值時格子照樣填、文字空白；`UNIT_POWER_FREQUENT` 在零頭變化時有到（碎片一點一點長）。
     `UnitPowerMax("player", SoulShards, true)` 是 50（一顆 ＝ 10）。條件規則（例如 ≥3 換色）照整顆數。
134. 喚能師：精華沒滿時下一格慢慢填滿（暗一階），轉好那一刻變成正常色、再下一格開始；滿了 ticker 停掉。
     `UnitPartialPower("player", Essence)` 有沒有回 0～1000 的明文（沒有的話走回充速度推算，進度跟實際轉好的時間差多少）；
     戰鬥中兩者都讀不到時下一格空著、不報錯。
135. 防戰無視苦痛：條的長度＝盾量佔上限的百分比——**增益 190456 的層數真的是 0～100**（`/mcdm debug` 看「容器 ready／交條 是」）；
     首領戰／M+ 身分閘讓這個增益過（條會動）；被別人套盾（真言術：盾等）時條**不動**；條上印「N%」（層數＝1 或 0 時引擎是否照樣印，
     不印的話 1% 那一下空白可以接受）；「%」跟數字貼在一起、大致置中。戰鬥中登入時先畫吸收盾總量，脫戰換成百分比條。
136. 「這個專精要顯示哪些」分專精：在暗牧勾法力、切到戒律看法力仍是預設（勾著）、切回暗牧仍勾著；`/reload` 後照存的。
     **升級第一次登入**（DB v3 遷移）：原本關掉的法力／魔怒等開關攤到對應專精、`schemaVersion` 變 3；原本在一個專精關掉法力、
     另一個專精的法力也跟著關的情況（舊版共用）在遷移後還是一樣（兩邊都寫了），之後分開調互不影響。
137. 氣漩武器「摺成 5 格」：0～5 層只有底層、6～10 層在同一格上疊溢出色（金黃）；上層的黑邊跟底層對齊、不粗一圈；
     數值文字蓋在上層之上；≥9／≥10 的條件色（照 10 格寫的）摺疊時只染底層。取消勾選回到 10 格。
138. 醉仙緩勁第 3／4 段：勾開後重醉仙緩勁超過 90%（150%）換第 3（4）段的顏色；顏色列的標籤跟著門檻滑桿變（「≥ 95%」）；
     滿條上限設 200 時 150% 那段看得到。從 Ayije 匯入時 tier3／tier4 的開關、門檻、顏色都帶過來。
139. 秘法靈魂「長條上的數字」選「剩幾個公共冷卻」：4 秒的增益在 1.5 秒 GCD 下印 3 → 2 → 「最後」；開嗜血（加速變了）後脫戰才換新的分段；
     `C_StringUtil.CreateNumericRuleFormatter` 與 `SetDurationText(fs, { textFormatter })` 吃這顆格式器（吃不下時退回秒數）。
140. 生效發光：增益圖示列開著「沒生效時隱藏」與關著兩種情況都試——勾了的增益生效時亮、消失就熄，灰圖示不亮；
     戰鬥中、首領戰、M+ 裡照樣跟著生效狀態開關（`IsActive` 讀得到）；換專精／增益搬進自訂群組後設定跟著走；
     每個增益自訂的顏色生效；從 Ayije 匯入後原本勾了發光的增益自動打勾。
     自訂光環格：四種樣式都在光環出現時亮、消失時熄（首領戰／M+ 秘密狀態下動畫照樣跑）；按鈕／觸發樣式的入場閃光有播；
     改格子大小後發光框跟著換尺寸。
141. 各段文字字型：倒數／充能／層數／按鍵文字／長條名字與時間／施法條／資源條（含自訂格子、光環時間條與百分比）各挑一個不同字型，
     遊戲裡都換到對的那段；選回「跟隨通用字型」後改通用字型會跟著變；條頁關掉「跟隨全域主題」後改通用字型只影響這條；自訂光環格的倒數與層數也跟著換。
142. 征戰聖擊列（懲戒）：天賦點了才出現、在聖能上方、高 4；征戰聖擊在暴雪追蹤量條裡時跟著每一刀走，「已揮的時間」從左往右長、
     「離下一刀的時間」往下縮；增益長條上那條自動消失、關掉選項會回來，消失期間這一列照樣會動；首領戰／M+ 裡一樣會動；換天賦／專精後重新找得到來源；
     把征戰聖擊從暴雪追蹤量條拿掉後 5 秒聊天框提示一次、設定頁出現紅字，加回去後紅字消失；開了血量列之後兩列不疊；調高度／底色（含透明度）／填充方式即時生效。
143. 生效發光逐增益樣式：小窗挑四種樣式／顏色，標題圖示當場換；關掉小窗後條預覽上勾了的增益常亮、沒勾的不亮；遊戲裡增益生效時亮的是挑的那個樣式；
     小窗各列的「（跟隨主題／跟隨這一條／預設）」跟條頁「跟隨全域主題」的勾選一致。
144. 生效發光「脫戰也亮」取消後：脫戰時增益生效不亮、一進戰鬥就亮、脫戰又熄；勾回去脫戰也亮；自訂光環格的小窗沒有這個勾選框；自訂光環格挑的發光樣式有生效。
145. 資源條「背景材質」：挑一張跟填充不同的材質，一般列、點數格、引擎畫的光環列（層數／剩餘時間／百分比）、征戰聖擊列與自訂格子的空的那截都換掉；選回「跟填充相同」恢復；顏色還是原本的暗底。
146. 資源列各自的高度（P6 起搬進每種資源的設定視窗，見 195）：改了當場生效、換專精同一個資源還是那個高度；版面那節沒有「每列高」了；
     舊存檔沒調過的列照原本的列高（征戰聖擊 4）；自訂格子照舊用卡片裡自己的高度。
147. 方向鍵微調：編輯模式與只開設定視窗兩種狀態下，滑鼠停在條上按方向鍵移 1、Shift 移 10；游標不在條上時方向鍵照常轉身／移動；設定頁「位置 X／Y」跟著更新；進戰鬥後所有快捷鍵正常（捕捉框已收起）。
148. 野性／守護德魯伊人形（與旅行等非熊貓型態）顯示法力條；變貓／熊切回能量＋連擊點／怒氣；「這個專精要顯示哪些」有法力可關。
149. 主題「文字」描邊選「單色描邊／單色粗描邊」：圖示上的倒數／充能／層數、長條文字、資源條數值與符文秒數、光環列秒數與層數、自訂格子倒數、施法條名字與時間全部變成不反鋸齒；選「無」時資源條與施法條也沒有描邊（以前寫死描邊）。
150. 編輯模式選中暴雪的檢視器按方向鍵（暴雪自己的微調）之後，檢視器下一幀釘回容器；/reload 與重登不再出現「BuffIconCooldownViewer:SetPoint(): Couldn't find region named MiliUICDM_Bar_buffs」。舊版面已經存了這個名字的玩家：開檔就建的容器讓名字解得到、不報警告。
151. 增益條追蹤打在目標上的魔法／詛咒等減益：預設不再出現暴雪的驅散色外框（只剩我們的 1px 邊）；主題「圖示」關掉「隱藏減益類型邊框」藍框回來；核心／輔助頁沒有這個開關。

**冷卻狀態效果＋法術索引（2026-10-03，P1）**

152. 三種模式在核心／輔助、自訂法術、自訂物品、飾品欄上的表現；副本戰鬥中（秘密值）也對——`/mcdm debug` 的 item 列印「alpha=秘密」的就是走
     `SetAlphaFromBoolean` 那條。**暴雪 item 框收得下 `SetAlphaFromBoolean`**（沒有的話退回條的 alpha，等於這一格不套）。
153. 轉好的那一刻立刻變回來（不等下一個 GCD）。充能法術還有充能時算「可用」（`GetSpellCooldown.isActive` 是 false、ignoreGCD 的 duration 是零）。
154. 淡出（顯示條件）＋變暗同時成立時是兩者相乘；編輯模式中全亮、離開後恢復（含自訂框）。
155. 隱藏的格滑鼠滑過不冒提示（明文時）；秘密值時照舊冒。
156. `SPELL_UPDATE_COOLDOWN` 帶 ID 的精準重算沒有漏格（對照：把 `Core/SpellIndex.lua` 的 `Classify` 改成一律回 nil ＝ 全掃，結果要一樣）；
     `/mcdm debug` 的「法術索引」那行看精準／全掃的比例——**事件參數的實際形狀沒驗過**（照 wiki：`spellID, baseSpellID, category, startRecoveryCategory, itemID`）。
157. 類別項目（暴雪面板裡的藥水那類）讀得到 `isOnActualCooldown`（欄位名對過 live 版 `CooldownViewer.lua`：`not isOnGCD and cooldownIsActive`，暴雪拿冷卻時間跟 `GetTime()` 比出來的，戰鬥中可能是秘密值）；讀不到時維持顯示。
158. 自訂法術的框餵過秘密布林之後（`SetAlphaFromBoolean`），Masque 套皮、發光、按鍵文字照常；暴雪 item 餵過之後暴雪自己的檢視器排版不報錯。
159. `/console taintLog 2` 打一場（含戰鬥中冷卻狀態切換、進出編輯模式）沒有本插件。

**戰鬥輔助：下一招醒目標示＋下一招圖示（2026-10-03，P2）**

160. **沒開暴雪的「輔助醒目標示」（CVar `assistedCombatHighlight`）時**，我們自己呼叫 `C_AssistedCombat.GetNextCastSpell(false)` 有沒有回值；
     戰鬥中（含首領戰／M+）回的是不是明文數字（`/mcdm debug` 的「目前建議」有 spellID 就是）。沒有值的話設定頁那行灰字要改成「必須開」。
161. 醒目標示跟著建議換格：建議的招在核心／輔助／自訂圖示群組（暴雪技能或自訂法術）上那一格亮；建議的招不在任何一條上時什麼都不亮；
     增益圖示列、增益長條上的同名增益不亮。換專精、換天賦、拖動排序、搬進別的群組之後不留殘影（舊格熄、新格亮）。
     有天賦覆寫的法術（建議回的是覆寫後的 ID）照樣找得到格子。
162. 下一招圖示：圖示對、按鍵文字對（含覆寫法術、主動作條翻頁）、公共冷卻轉圈跟得上；只在戰鬥中（脫戰消失）；編輯模式拖得動、方向鍵微調、
     位置 /reload 後存得住；沒有建議時編輯模式裡畫問號；設定頁改尺寸／開關按鍵與轉圈當場生效；錨到施法條或核心技能上時排在最外圈。
163. 脫戰沒目標時 ticker 停了（`/mcdm debug` 的「輪詢 停」、建議「無」）；選了可攻擊的目標（脫戰）時開始輪詢、選友方或目標死了停；
     兩個功能都關時任何時候都是「停」。
164. 主題的觸發／就緒發光跟醒目標示同時在一格上時兩圈都看得到（醒目標示在最上層），停放／移除那一格時醒目標示一起熄。
165. `/console taintLog 2` 打一場（含換目標、按 Tab）taint.log 沒有本插件；輪詢 0.1 秒一次在 `/miliui` 的效能監控分頁裡看不出明顯成本。

**常用預設＋複製到其他專精（2026-10-03，P3）**

166. 四種預設加進去之後各自正常：種族技能／防禦技能（冷卻、按鍵文字、可點擊）、藥水與治療石（冷卻、數量、0 個時去飽和）、
     團隊增益（光環出現／消失、剩餘時間、不在時的占位圖示）。清單裡只列這個角色學了的種族技能（同一個技能依職業有好幾個 ID 的種族——德萊尼、血精靈、獸人——
     只列一個）與目前學了的防禦技能；換天賦後重開清單跟著變。
167. 藥水用完一種自動換成包包裡有的另一種（圖示、數量、冷卻、滑鼠提示都跟著換）；都用完回到主的、數量 0、去飽和。
     可點擊群組：戰鬥外換了點下去喝的是新的那瓶；戰鬥中用完換不了屬性，脫戰後才換（`/mcdm debug` 看 ns.Write 待補）。
168. 嗜血：**別人開的也會亮**（多法術光環格、`includeSpellIDs` 帶 12 個 ID 在副本／首領戰的增益過濾裡成立），剩餘時間是真的；
     法師、獵人寵物、喚能師的版本與戰鼓各試一次。時間螺旋同（喚能師開了之後自己的位移技能增益出現）。藥水增益喝下去就亮。
     聯盟角色清單上那一列是 32182 的名字與圖示、部落是 2825 的。
169. 多法術光環格的出現／消失音效：任何一個 ID 上身都會響（每個 ID 各登一筆 `AddAuraSound`）。
170. 「同時加到這個職業的其他專精」勾著加：切到其他專精那一條就有；防禦技能的彈窗沒有這個勾選。
     逐法術面板「複製到其他專精」：已有的專精勾著停用、寫「已有」；複製之後切過去就在、**覆寫也在**（例如挑過的音效、邊框色）。
171. 物品名字第一次開清單沒快取時先顯示「#ID」，資料到了自己換成名字（彈窗開著時）。
172. 舊存檔的自訂物品／光環格（沒有 `alts`／`spellIDs`）行為跟以前一樣（同一顆物品、同一個法術、容器不重建）。

**層數門檻發光＋長條層數門檻換色（2026-10-03，P4）**

173. 層數到門檻亮、掉下去熄（增益圖示與增益長條各試一次）；副本戰鬥中（秘密層數）一樣——`/mcdm debug` 的「最近一次 秘密」就是走秘密值那條。
     閘的填充貼圖在值 ≤ min 時是不是真的寬 0（裁切框跟著收成 0、發光完全看不到），值 ≥ max 時裁切框跟閘一樣大（同第 55 條的前提）。
174. 門檻 1 的行為：會疊層的增益 1 層時亮不亮；**沒有層數的增益**（資料裡 `applications` 是 0 還是 1）開門檻 1 時亮不亮——是 0 的話門檻 1 對它永遠不亮。
175. 長條換色：兩段門檻時高的蓋低的、只到低門檻時看得到低的；條縮短時色塊跟著縮（色塊錨在暴雪條的填充貼圖上）；
     名字／時間字在色塊**上面**（換色層在條身底下、暴雪的填充與底色調成透明）；底色、原色、材質跟沒設換色的條看起來一樣。
     關掉換色（刪光）或拿掉設定後暴雪條恢復不透明；`/mcdm release` 之後條身顏色正常。
176. 無損刷新（`pandemic.bars` 開著）期間整條是提醒色、結束後回到層數換色；Masque 模式下長條圖示那格照舊。
177. `RefreshApplications` 後掛勾在層數變化時確實被叫到（`/mcdm debug`：「掛了 RefreshApplications N 格」＞0、「餵了 N 次」隨層數變化增加）；
     增益消失、換目標（目標身上的減益 item）時歸 0；`GetAuraDataCached()` 在戰鬥中回的表取 `applications` 不拋錯（拋錯的話走 auraInstanceID 退路，
     `auraInstanceID` 秘密時餵 0 ＝ 不亮）。
178. 發光宿主在「父層裁切框寬 0」時 MiliUIGlow 四種樣式都不報錯、層數一到就看得到（觸發樣式的循環有在播）；層數發光開著時生效發光不亮，關掉後回來。
179. 設定頁：增益格的逐法術面板有「層數發光」三列、增益長條多「層數換色（N）」；彈窗新增／改門檻／改色／刪除當場生效、按鈕筆數跟著變；
     德文／法文的標籤換行不重疊。條預覽上開了層數發光的格照層數發光的樣式常亮。
180. `/console taintLog 2` 打一場（含層數上下、無損刷新、換目標）taint.log 沒有本插件；暴雪的增益檢視器排版（長條 OnUpdate、`RefreshData`）不報錯。

**小項（2026-10-03，P5）**

181. 自訂法術的上色：超出距離染紅、資源不夠染藍、不可用染灰、可用白色，跟旁邊暴雪的格同一個顏色、同一個時機變
     （換目標、走出距離、魔力不夠）；沒目標時白色；未學會的問號不上色。`CooldownViewerConstants` 在我們登入時讀得到（顏色跟暴雪一樣）。
182. 同一個法術同時在核心技能（暴雪的格）與自訂群組：兩邊的距離上色都正常，把自訂那一筆移除後暴雪那一格的距離上色還在
     （`EnableSpellRangeCheck` 是開關還是計數沒查到，我們只在暴雪沒在查時才關）。
183. 自訂圖示：暴雪核心／輔助／增益圖示／增益長條的格換圖後，戰鬥中暴雪刷新（冷卻、光環上下、換天賦）一直維持我們的圖；
     法術換身分（同一顆框換成別的法術、拖到別條）不會把舊的覆寫帶過去；清除後換回原圖。自訂法術／物品照樣換。
184. 自訂圖示的輸入彈窗：Shift 點法術書／天賦／背包裡的法術或物品會填進它的圖示編號、下面灰字寫名字；`/console taintLog 2`
     換圖打一場 taint.log 沒有本插件（Icon 貼圖的 SetTexture 後掛勾）。
185. 跟著游標：自訂圖示群組勾了之後跟在游標右下、移動順暢不延遲；進編輯模式／開設定視窗回到存檔位置、拖得動、關掉又跟回去；
     顯示條件淡到 0 時 `/mcdm debug` 說「看不到，停」（OnUpdate 卸了）、顯示回來又跟；勾了可點擊或加了光環格時那一列停用並寫原因、群組回到存檔位置。
186. 跟著游標的群組戰鬥中照樣跟（容器不是保護框）、零 ADDON_ACTION_BLOCKED；原本錨在它身上的條改用自己的位置、
     錨定下拉看不到它；`/miliui` 效能監控看不出明顯成本。
187. 語音播報：就緒、增益出現／消失照設定念（勾著空白念法術名、填了念那段字），語速／音量／聲音跟遊戲「文字轉語音」設定一致；
     試聽有聲音；總開關關掉不念；讀取畫面後 2 秒內不念。
188. 語音播報在首領戰、M+ 裡會不會被擋（`SpeakText` 沒標 HasRestrictions，但插件限制系統沒驗過）；被擋的話 pcall 接住、不報錯。
189. 長條火花：勾了之後增益長條倒數中填充末端有暴雪的亮點，跟條高（6～60）搭起來不突兀（暴雪的圖是 atlas 原尺寸，我們沒改大小）；
     取消勾選消失；預覽的假條跟著畫一條白線。
190. 自訂格子每一列自己的數字：充能列關掉「顯示數字」秒數消失、層數列開了之後引擎印層數（副本戰鬥中也印）；大小 0 照列高、改字型／描邊層數列脫戰才換（容器簽章）；舊存檔的充能列照 `showTime` 顯示、層數列沒有數字。
191. 每種資源的設定視窗：每一列的「設定…」都開得了（標題是資源名、有法術的有圖示）、開另一種資源先關再開會換內容；ESC、×、
     關設定視窗、換專精、換設定檔、切到自訂格子分頁、離開資源條頁都會收；內容少的資源（精華）視窗縮短、內容多的（醉仙緩勁、有規則的聖能）捲得動。
192. 外觀逐列：取消某一列的「跟隨資源條的外觀」後改材質／透明度／數字字級**只影響那一列**，其他列照全域；勾回「跟隨」立刻跟回全域
     （存的值留著，再取消又回來）；跟著時那幾列有暗色遮罩、點不動、右鍵也不能重設。舊存檔（沒有 `style`）畫面跟改版前一模一樣。
193. 法力的數字格式／百分比、血量的百分比搬家後行為不變；在血量或醉仙緩勁的視窗改「數字格式」，法力那一列也跟著換（同一格）；
     血量門檻編輯器從視窗裡開，蓋在視窗上面、增刪後按鈕的筆數跟著變、關視窗時彈窗一起收。
194. 條件規則在視窗裡增刪規則、增刪檢查、上移、換目標照常，換表單時視窗上緣不動、捲動位置保留；資源條頁的表單不會壞（勾選狀態對）。
195. 高度從視窗改，列高即時變；舊存檔的高度照舊（`heights` 沒設的退回 `rowHeight`／`crusadingHeight`）。
196. 歐語客戶端：視窗裡的標籤（「跟隨資源條的外觀」「數字格式」等）不超過兩行；「設定…」按鈕撐寬後不蓋到別的東西；
     條件規則那幾列的「移除」在 540 寬的視窗裡沒有跑出去。

**增益持續時間的倒數換色（2026-10-03）**

197. `SetUseAuraDisplayTime` 後掛勾收到的是明文布林（戰鬥中也是）；收到秘密值時不報錯、只是不換色。
198. 用掉一記有自身增益的招：增益期間數字黃、增益結束改倒冷卻當場變回倒數顏色；充能法術（增益期間暴雪保留充能數字）同樣。
199. 圖騰類（暴雪走 totemData 那條）也黃。
200. 逐法術「不換色」「自訂顏色」各一招驗；右鍵清掉回到跟隨。
201. 低秒變色在增益最後幾秒照樣壓過黃色（2026-10-05 起要先開「增益持續時間低秒變色」，預設關，見 341）。
202. 預覽格每隔一個冷卻中的格顯示黃字；關掉「增益持續中換色」預覽與實際都回白。

**增益持續中不顯示持續時間（2026-10-03）**

203. 關掉後用掉一記有自身增益的招：當場轉圈倒冷卻、數字是冷卻秒數、不是增益；增益結束不閃不跳。
204. 戰鬥中（秘密值）同上照常；`/console taintLog 2` 零 ADDON_ACTION_BLOCKED。
205. 充能法術關掉後：邊緣轉圈畫回充、充能數字照常；用到 0 充能時改成轉圈倒技能冷卻（跟暴雪 0 充能時一樣）。
206. 技能沒冷卻但增益在（例：免費觸發的增益）：格子不轉、不出現倒數。
207. 冷卻中去飽和開著：蓋掉的那一格灰、冷卻結束恢復；關著：不灰。（`EvaluateRemainingDuration` 是求值當下的值：冷卻轉好那一刻要靠暴雪的刷新再算一次，
     轉好了還灰著就是這裡；曲線建不出來時整段跳過、不報錯）
208. 就緒發光在真正冷卻結束那一刻亮（不是增益結束）；增益結束時不誤亮。
209. 設定切「顯示」↔「不顯示」不用 /reload 就生效（最慢等暴雪下一次刷新）。
210. 飾品（裝備欄項目）不受影響、照暴雪顯示增益。
211. 倒數換色：關掉顯示持續時間後那一格永遠是倒數原色。
212. 增益那一段的低秒變色是粉色（要開「增益持續時間低秒變色」，預設關）、冷卻那一段是紅色（門檻同一個）；`SetCountdownFormatter` 每次刷新換一顆不閃、不報錯。
213. 增益那一段轉圈背景是淡黃半透明、增益結束當場換回轉圈色；關掉「持續時間換色」兩者都回原本；預覽格的黃字格轉圈也是淡黃。

**長條類的條收自訂項目（2026-10-03）**

214. 增益長條／長條型自訂群組的挑選器有「常用預設」四顆與「自訂 ID」四顆；加進去的法術／物品／飾品欄當場畫成長條（左邊圖示、條身、名字、右邊秒數），
     外觀跟旁邊暴雪的增益長條一模一樣（改高度、圖示在右／不顯示、間距、材質、顏色、底色、火花、名字／秒數字型字級、顯示名字／秒數／層數都跟著變）。
215. **`SetTimerDuration` 餵零長度物件會不會把條清空**（`CU.clearPath` 是 "zero"）：物品冷卻轉好、飾品換裝、自訂法術沒學會時條要歸零；
     被拒走 `SetValue(0)` 時，之後再 `SetTimerDuration` 一顆新物件條身照樣會跑（`SetValue` 不會把計時器卡住）。
216. 自訂法術長條：用掉時滿條、往下縮、轉好時空條；充能法術在回充時條在跑、轉滿時空；秒數整數、跟條同步結束。
217. **戰鬥中自訂法術長條的秒數有沒有在跑**（引擎物件餵 `.Bar.Timer` 的 `SetCooldownFromDurationObject`）、條身有沒有在縮；物品長條戰鬥前開始的冷卻全程正確，
     戰鬥中開始的照筆記晚到脫戰才出現（讀不到就不 arm）。
218. **光環長條的 `SetDurationBar`＋`SetDurationText`＋`SetApplicationCount` 三個同時交給同一顆按鈕會不會互相干擾**：條往下縮、秒數整數、層數在圖示右下，
     三者都在跑；光環消失整列（連名字）一起消失、占位（灰圖示＋空條＋灰名字）露出來；`placeholder` 關掉時那一列空著但位置照佔。
219. 光環長條的名字（明文法術名）、1px 邊、底色、火花顯示正確；改條的長條設定後（脫戰）換一顆容器、外觀跟著變；戰鬥中改等脫戰。
220. **搬條（圖示↔長條）後舊框有沒有收乾淨**：拖到左欄另一種條、或逐法術面板改「所在條」，舊的圖示框／長條框／持有框不留殘影、邊框與按鍵文字跟到新框，
     搬回來拿回同一顆框（`/mcdm debug` 的容器數不會一直長）；戰鬥中搬的（設定改的）持有框位置脫戰補上。
221. 長條上的自訂冷卻沒有觸發／就緒發光（設定頁那兩列與冷卻狀態也不顯示），就緒音效照響；搬回圖示類的條發光回來。
222. 暴雪增益長條加了光環格後固定格位強制打開，不在的暴雪增益長條畫空長條占位（灰圖示＋底色＋灰名字，同自訂光環長條；見 226 起）。
223. 長條框的秒數 FontString（`GetCountdownFontString`）換字型／錨點之後暴雪不會在下一次倒數時把樣式改回去；`StatusBar:SetTimerDuration` 之後
     條、邊框、名字的錨點沒有變成秘密錨點（我們從不讀它們的幾何，有的話也只是 `/fstack` 看起來怪）。
224. `/console taintLog 2` 打一場（長條上放自訂法術、物品、光環各一）taint.log 沒有本插件；零 ADDON_ACTION_BLOCKED。

**光環格任意位置（2026-10-03）**

225. 光環格放在條的中間（夾在兩格暴雪增益之間），增益上下時其他格的位置不動、光環格的持有框沒有跟著跑；光環出現時跟旁邊的格沒有疊格。

**增益「在不在」改讀 IsActive、長條也有固定格位（2026-10-03，照 EllesmereUI）**

判斷增益格在不在（`Bars.AuraPresent`）：顯示中**而且** item 的 `IsActive()` 不是 false（讀不到／秘密值當在）。
暴雪「未作用時隱藏」沒勾時 item 光環不在也照樣顯示（暗條、沒名字的條），舊版看 `IsShown` 就把它排進來。
現在不管那個勾：固定格位關 ⇒ 收合；開 ⇒ 占位（暴雪顯示著的暗格先停放，不蓋在占位上、不記 `slotOf`）。
生效狀態變了（`OnActiveStateChanged` 後掛勾）重排來源條。長條的占位是一條空長條（圖示＋底色＋名字，填充 0），
結構同設定頁預覽的假長條、外觀走 `Decorate.ApplyPreview`。增益長條與自訂長條群組的版面節多了「增益不在時保留空位」。

226. 暴雪「追蹤的長條」的「未作用時隱藏」**沒勾**：固定格位關 ⇒ 不在的增益收掉、後面的往前補；開 ⇒ 空長條占位（圖示、底色、名字，沒有填充與倒數）。
227. 同上**有勾**：行為跟 226 一樣。
228. 增益上身：占位被真的長條蓋掉、位置不跳；增益掉了：當場回占位／收合（暴雪不 Show／Hide 的情況也要，靠 OnActiveStateChanged）。
229. 增益圖示（圖示類）同樣兩種勾法都一致；固定格位開著是暗圖示占位、不會出現暴雪的暗圖示疊在上面。
230. 編輯模式裡全部增益照舊顯示可拖；暴雪冷卻管理器設定面板開著時不重排。
231. 戰鬥中增益上下：`/console taintLog 2` 零 ADDON_ACTION_BLOCKED；長條占位的字型、邊框跟真的長條一樣。
232. 長條的「空位」下拉（`layout.emptyStyle`）：預設「隱藏」——固定格位開著時不在的增益位置照佔、什麼都不畫；「空長條」才畫 226 那條。
     固定格位沒開（也沒被光環格／可點擊強制）時下拉停用。

**天賦條件／就緒發光看資源／換形態按鍵（2026-10-03）**

天賦條件：逐法術 `overrides[id].talentCond = { spellID, mode = "known"|"unknown" }`（自訂項目同一欄位、鍵是 `"c:<i>"`），
`Catalog.TalentCondPass` 純函式判斷、讀不到一律當成立（fail-open）；條件不成立的 id 不進 `C.Bar` 正式清單，設定頁（withHidden）照樣列出、
預覽畫暗＋提示紅字。目錄簽章帶著條件結果，換天賦結果變了才廣播 `CatalogChanged`。
就緒發光看資源：條層 `glow.ready.requireUsable`（預設關）；冷卻轉好時 `C_Spell.IsSpellUsable` 明文 false 才等，
等待中註冊 `SPELL_UPDATE_USABLE`／`UNIT_POWER_FREQUENT`（player），標髒、下一幀掃。
換形態按鍵：動作條第 7–10 頁（變形／姿態頁）不是目前頁時當 rank 2 備援（同第 1、2 頁）。

233. 天賦條件「學了才顯示」：在天賦介面取消那個天賦並套用，格子當場從條上消失、後面的往前補；學回來當場出現。「沒學才顯示」反過來。
     天賦被動（只有 `IsPlayerSpell` 認得的）也要對；換天賦配置（loadout）、換專精回來也對。
234. 逐法術面板：ID 框點進去後 Shift 點天賦樹上的圖示會填入 ID（不必按 Enter 就生效）、右邊顯示法術名；亂打的 ID 顯示紅字「找不到這個法術」。
     **ID 框沒有焦點時 Shift 點法術貼到聊天不會被吃掉**；Shift 點天賦時 ID 框不會失焦（失焦的話就收不到，要改做法）。
     右鍵「天賦條件」那一列清掉條件、格子回來。
235. 條件不成立的格在設定頁預覽裡畫暗、滑過有紅字說明；拖曳排序時它照樣能拖、順序存得住。
236. `SPELLS_CHANGED` 戰鬥中也可能派送：天賦條件的結果在戰鬥中變了會照常重排（保護框的寫入才延到脫戰），確認格子不錯位、不閃。
237. 就緒發光「資源夠了才亮」打開（「亮幾秒」「亮到使用為止」都要驗；「就緒時一直亮」時這個開關停用）：能量／怒氣不夠時冷卻轉好不亮、就緒音效照響；回到夠用的那一刻亮起來（亮 duration 秒後熄）；等待中按下去（又進冷卻）不會再亮。
238. **戰鬥中 `C_Spell.IsSpellUsable` 是不是秘密值**：是的話這個選項戰鬥中等於沒開（照舊轉好就亮）——要記下實測結果。
239. 要目標條件的技能（例如斬殺類「目標血量低於 X% 才可用」）：`IsSpellUsable` 回 false 時會一直等到可用才亮；確認這是想要的行為。
240. 自訂法術同樣會等資源；自訂物品、飾品欄照舊轉好就亮。
241. 德魯伊：人形時豹形頁（第 7 頁）上才有的技能照樣顯示按鍵；變豹後只在人形頁上的技能也照樣顯示；
     同一個技能兩頁都有時顯示目前那一頁的鍵。盜賊潛行頁同理。換形態後按鍵文字不閃、不錯。
     其他職業用 Bartender 之類把第 7–10 頁當別的條：那些格不會被當成主動作條的鍵（只有德魯伊／盜賊認變形頁）。

**顯示條件補三種＋以增益取代（2026-10-03，P7）**

242. 有敵對目標時：選中立怪不顯示、打它（變敵對）後顯示（`UNIT_FACTION` 有到）；選敵對玩家／決鬥對象顯示；選友方不顯示；
     跟「戰鬥中」一起勾時任一成立就顯示。副本裡 `UnitCanAttack` 是不是秘密值（是的話一律顯示，`/mcdm debug` 的快照印 true）。
243. 飛行騎乘時隱藏：騎上飛行騎乘的坐騎（地面上、空中）條消失，下坐騎回來；騎一般坐騎、在不能飛行騎乘的區域騎同一隻不藏
     （`canGlide` 是假）；換區域／上下坐騎的那一刻 `PLAYER_CAN_GLIDE_CHANGED` 有到、不會卡在藏著。德魯伊飛行形態、龍希爾的翱翔照暴雪的 `canGlide`。
244. 在房屋裡隱藏：進自己／別人的房屋與地塊時條消失、離開回來；`HOUSE_PLOT_ENTERED`／`EXITED` 在 12.1 正式服（120100）認不認得
     （wiki 寫 12.1.5 起；不認得的話 `ns.Events.unknown` 會記著，改靠換區域事件，`/mcdm debug` 的快照看 `房屋`）。房屋室內跟院子都算（`IsInsideHouseOrPlot`）。
245. 設定頁「顯示條件」：三個新勾選與灰字在德文／法文不超過兩行；舊存檔打開時三個都是沒勾、行為跟改版前一樣。
246. 以增益取代：核心技能設成某個增益後，增益一生效那一格就換成增益（倒數、層數、生效發光、層數門檻照增益自己的設定），
     增益結束換回技能（冷卻、按鍵文字、去飽和都回來）；增益圖示列上不再出現那個增益；格子數與位置不變、旁邊的格不跳。
247. 副本／首領戰中 `IsActive()` 讀不到時一律顯示技能、不報錯；`/mcdm debug` 的 item 行在換過去時印「（被 B 取代）」「（取代 A）」。
248. 暴雪排版（增益上下、換目標）之後的同步放回：B 停在 A 的格、A 停在畫面外，不會兩個疊在一起或閃回增益圖示列。
     增益檢視器在編輯模式設成「只在戰鬥中可見」時，脫戰增益生效也照樣顯示技能（不會一格空的）。
249. 設定：下拉列出這個專精增益圖示列的全部項目（含被移除的）；被別的技能用掉的灰字、選了不生效；換專精、刪掉覆寫（右鍵、條頁清除覆寫、
     還原此法術）、增益天賦沒點 ⇒ 自動退回技能本身，增益回到增益圖示列。預覽上 A 的格右下角有小圖示。
250. 可點擊群組裡的 A 被取代時那一格點不到（鈕收起來）、換回來又能點；`/console taintLog 2` 打一場（含取代來回切換、戰鬥中）
     taint.log 沒有本插件。

**自訂項目的三層範圍（2026-10-03，P8）**

251. 戰隊層的藥水（常用預設「藥水與治療石」預設就是戰隊）在**不同職業的角色**（同一份設定檔）都出現；在其中一隻改發光／音效，別的角色也變了。
252. 職業層的防禦技（常用預設「防禦技能」預設職業）在**沒學的專精自動不列**、旁邊的格不留空位；換天賦學會的那一刻出現（`SPELLS_CHANGED` →
     `CatalogChanged` 重排），戰鬥中換不了天賦但 `SPELLS_CHANGED` 若在戰鬥中來，保護框的寫入延到脫戰、格子不錯位。
253. 範圍切換（逐法術面板「適用範圍」）：專精 ↔ 職業 ↔ 戰隊來回切，**順序不跳**、覆寫（發光、音效、天賦條件、自訂圖示）都還在；
     往窄搬先跳確認窗、按取消下拉回到原本的範圍；切到戰隊後到同職業的別的專精、別的職業的角色看得到它（順序在那邊接在最後）。
     光環格切範圍時持有框不重建（身分池化）、戰鬥外切。
254. 種族技能動態解析：不同種族的分身各自顯示自己的種族技能（矮人只有一個 ID；血精靈、德萊尼的種族技能依職業有不同 ID，要挑到這個職業的那一個）；
     `/mcdm debug` 的自訂項目段印「（種族技能）」。學了沒讀不到時是不是挑到表裡第一個（記下實測）。
255. 匯出設定檔字串再匯入成新的一份：戰隊層、職業層、uid 流水號都在，切過去後照樣顯示；舊版匯出的字串（沒有這兩張表）匯入照舊。
256. 預覽格右上角 10×10 的範圍記號：盾牌（職業色）／兩個人像（白）在 1x 與 UI 縮放 0.64 下都認得出來、不蓋到右上角的按鍵文字預覽；
     長條格的記號在圖示那一格右上角；滑過提示多一行「適用範圍：…」。專精層沒有記號。
257. 新增彈窗的「適用範圍」列（自訂 ID 三種、裝備欄位、常用預設）：說明換行的語系（德／法／俄）彈窗加高正確、不壓到確定／取消；
     自訂 ID 彈窗出現輸入錯誤說明時不壓到範圍列；「開啟天賦與法術書／開啟背包」那顆 secure 疊層鈕在多了範圍列之後位置還對（點得到）。
     每次開回到預設範圍；常用預設換範圍時「已加入」當場重判。
258. 刪除職業層／戰隊層的一筆（中鍵、面板的「從這條移除」）跳確認窗；確定後別的專精、別的角色也沒了，順序表裡的 id 清乾淨（`/mcdm debug` 沒有殘留）。
259. 「未學會時不顯示」取消勾選：沒學的專精改畫問號格；再勾回來那一格不見、逐法術面板自己關。
260. 戰隊層的團隊增益光環格在每個角色都建容器、出現／消失音效有登記（`/mcdm aura`）；`/console taintLog 2` 打一場（含範圍切換後、戰鬥中）
     taint.log 沒有本插件。
261. 施法條被打斷、施法失敗時震動一下、震完回原位不偏移（含載具、被打斷後立刻再唱）；取消勾選「被打斷或施法失敗時震動」就不抖。

**效能量測（`/mcdm perf`）**

262. `/mcdm perf` 在戰鬥外、戰鬥中都印得出來；`/mcdm perf reset` 後數字歸零（`/mcdm debug` 的「排版 N 次」不受影響）；
     `插件分析器` 那一行有值（近期平均／本次登入平均／首領戰平均／單幀尖峰、記憶體）。`/mcdm perf log` 打開後脫戰印一行這一場的計數；
     `/reload` 後 `MiliUI_CooldownManager_DB.diag.perf` 讀得到上一次的輸出。
263. **基準數字**：同一個角色，一場首領戰（或 M+ 一隻王），`/mcdm perf reset` → 打 → `/mcdm perf`，把輸出貼進下面「效能基準」
     （E1～E3 之後同一個場景各量一次，並列）。

**效能修整 E1（訊號與重排，2026-10-04）**

264. 增益上下（打一隻木樁、連續觸發幾個增益）：`/mcdm perf` 的 `RequestSource` 底下「快取命中」佔大多數；畫面跟改之前一樣——
     增益出現在正確的格、消失時收合／占位照舊、「以增益取代」那一格照常換人；`法術索引重建` 遠少於 `排版 Flush`
     （只有認領真的變了才重建），而且冷卻狀態效果／隱藏 GCD 轉圈／戰鬥輔助醒目標示在增益上下之後照樣跟著正確的格。
265. 改設定之後目標條**立刻**重排（快取沒把它們漏掉）：把法術拖進自訂群組、從群組拖回去、改「以增益取代」、刪群組、
     換設定檔；各做一次之後馬上觸發那個增益，格子出現在新的那一條。自訂法術被天賦換成覆寫法術（例：變形技）之後，
     冷卻事件的精準重算照樣命中那一格（`SI.dirty`）。
266. 重新取出不整套重裝飾（`Viewers.CHEAP_REACQUIRE`）：進副本、換專精、暴雪冷卻管理器面板開關、增益連續上下之後，四條的邊框／字型／
     轉圈色／Masque 皮／長條的圖示邊與材質／「隱藏倒數文字」的格都還在（**倒數數字的開關是唯一補做的一樣**，特別看設了隱藏倒數的格
     有沒有冒出數字、暴雪編輯模式關掉「顯示計時器」時沒設隱藏的格數字還在不在）。`/mcdm debug` 印「重新取出只補做 true（Reattach N 次）」；
     `/mcdm perf` 的 `Decorate.Apply` 比改之前少、「重新取出只補做」有數字。把 `Core/Viewers.lua` 的 `CHEAP_REACQUIRE` 改 false 對照一次。
267. 戰鬥中不輪詢版面字串（`Catalog.CheckFresh`）：戰鬥中改不了暴雪面板（面板鎖），不會漏；**排追隨者地城被系統換專精**那一段
     （「暴雪 API 在神聖專精給的是懲戒的清單」）發生在戰鬥外，換完之後清單照常更新。脫戰後第一輪排版有接到戰鬥中累積的變化。

**效能修整 E2（設定讀取與簽章，2026-10-04）**

268. 改主題頁任何一項、改逐法術任何一項、清覆寫、換設定檔、換專精、搬範圍：畫面立刻跟著變（前置鍵與三個 memo 的作廢點沒漏）。
     特別試**同一幀寫完立刻讀**的路徑：逐法術小窗改一項後預覽立刻重畫、挑選器加一筆後清單立刻出現、移除／加回一格後
     「以增益取代」的成立與否立刻反映在預覽；「未學會時不顯示」勾掉／勾回、光環格的占位開關、自訂項目換條、刪自訂群組（項目回家）。
     條層設定改了之後最多等設定頁 0.2 秒合併（`ApplyEngine` → `InvalidateAll`）才重套，跟改之前的最終畫面一樣。
269. `/mcdm perf`：「前置鍵命中」佔 `Decorate.Apply` 的比例（戰鬥中應該接近 100%）；「重寫倒數色（去重後）」遠低於「SetCooldown 掛勾」。
270. 倒數色去重：增益那一段 → 冷卻那一段的倒數換色、低秒變色、轉圈底色切換都還正確；暴雪 `RefreshLayout`（增益上下）之後顏色沒掉；
     「以增益取代」頂著 A 的增益整段照 A 的增益樣式；設了換色的格進副本／換專精後顏色照舊。

**效果不在時變暗／資源條像素對齊（2026-10-04）**

271. 痛苦術把痛苦詛咒、腐蝕術放在核心技能，逐法術面板「外觀」勾「效果不在時變暗」（預設不勾；只有暴雪冷卻格出現這一列）：目標身上沒有 → 暗；上了 → 亮；
     **換到沒上的目標當場變暗、換回有上的目標當場亮**（暴雪只對「要檢查射程」或「光環在目標身上」的格做換目標更新，這條最要驗）；
     沒有目標＝暗；減益自然結束那一刻變暗（沒冷卻的法術暴雪走 Clear 不走 SetCooldown，**也不寫旗標**——
     第一版就是卡在這裡：痛苦掉了還是亮的。現在靠 Clear 後掛勾「這次刷新沒寫旗標」判到期）。編輯模式中全亮。
     順帶驗：冷卻格勾了「增益消失」音效的，沒冷卻的增益技能自然結束時現在也會響。
272. 同一個勾選套在有冷卻的持續傷害（例：靈魂腐化）：冷卻中但目標身上有 → 亮；轉好但目標沒有 → 暗；
     跟「冷卻狀態：冷卻中變暗」同時開時兩個相乘。自訂項目、增益類的逐法術面板沒有這一列；說明灰字整段換行不截斷。
273. 資源條的格距：術士靈魂裂片（5 格）、符文（6 格）、連擊點等，在核心技能兩列不同寬、圖示數奇偶不同的版面下，每條間隔一樣粗；
     核心技能增減一顆圖示（換天賦）後還是一樣粗；拖曳、方向鍵微調、放開後存的位置沒有每次飄 1。

**效能修整 E3（事件與常駐成本，2026-10-04）**

274. 征戰聖擊列（懲戒）：增益出現後 ≤0.25 秒開始跟（剛好碰上重排時當場就跟）、消失後條清空成閒置（已揮時間＝滿底色、
     剩餘時間＝空）；閒置時 `/mcdm perf` 的「征戰聖擊鏡射 OnUpdate」不再增加，揮起來又開始數。關掉這一列、換專精 ⇒ 探針與 OnUpdate 都收。
275. 就緒發光「就緒時一直亮」：轉好亮、用掉熄（現在是真的 Stop，不是 alpha 0 照跑）、充能法術還有充能照亮、`/reload` 時冷卻中的格不亮、
     轉好才亮；副本／首領戰中（秘密分支，`SetAlphaFromBoolean`）行為跟改前一樣；換發光樣式、改格子尺寸後轉好的那次照新樣式亮。
276. `SPELL_UPDATE_COOLDOWN`（`SpellIndex.GCD_PRECISE = true`）：施放沒追蹤的法術時，隱藏 GCD 轉圈的格照樣藏 GCD、冷卻狀態效果
     （變暗／冷卻中看不到／轉好時看不到）與就緒時一直亮都沒漏格；施放追蹤中的法術那一格當場變；`/mcdm perf` 的「冷卻事件 全掃」
     比例明顯下降、「其中 GCD 開始」有數字；`/mcdm debug` 的法術索引行印「GCD 精準 true」與「全掃清單 N 格」（N ＝ 開了隱藏 GCD／
     冷卻狀態／就緒時一直亮的格數，沒開任何一樣時是 0 ⇒ 冷卻事件整個不做）。把 `Core/SpellIndex.lua` 的 `GCD_PRECISE` 改 false 對照一次。
     自訂法術：施放 A 順便縮短 B 冷卻的天賦（自訂群組裡放 B）B 的轉圈照樣更新（GCD 事件在 Custom 照舊全標）。
277. 自訂法術資源不足時變藍、夠了變白、超出距離照常上色（`colorDirty` 只重算顏色那條；`/mcdm perf` 的「自訂法術只重算顏色」有數字、
     `UpdateSpell` 沒有跟著漲）；**被天賦／觸發換成覆寫法術的自訂法術**圖示照樣換（以前 `SPELL_UPDATE_USABLE` 會整套 Update，
     現在只算顏色——覆寫改由冷卻／`SPELLS_CHANGED` 那幾條接，若換圖慢了就是這條漏了）。放上條／收起來時距離事件的註冊跟著開關：
     `/mcdm debug` 的「自訂項目事件」一行，沒有自訂法術物品時是「（無）」、有距離的法術放上條才出現 `SPELL_RANGE_CHECK_UPDATE`。
278. 無損刷新（pandemic）邊框色／長條條身照常亮／熄；`/mcdm perf` 的「無損刷新掛勾」很高、「狀態真的變了」很低；
     掛勾本體不再包 `ns.Guard`（只有狀態變了的那段包），`/console taintLog 2` 打一場看不到新的 taint。
279. 資源條：沒有血量列時切出血量列、沒有光環列的專精切到有的（增強薩、生存獵、野德貓形、釀酒醉仙緩勁、防戰無視苦痛）：
     `/mcdm debug` 的「資源條光環／生命事件」跟著變、值有更新；切回去事件收掉。戰鬥中（光環條讓面板成了保護框）換形態延到脫戰時，
     事件集合也跟著延到那一刻。
280. **E3 之後再量一次基準**（263 的同一場景），E1／E2／E3 三組數字並列寫進下面「效能基準」。

**格數上限＋溢出到別條（2026-10-04，F1）**

281. 核心技能設 6 顆溢到輔助：第 7 顆起長在輔助尾端、外觀照輔助（尺寸、邊框、文字）、按鍵文字／發光／音效照它自己的逐法術；
     增益上下、換專精、換天賦後不錯位；`/mcdm debug` 印「essential 溢出 → utility（N 顆）」「utility 接收 ← essential（N 顆）」。
     核心第一列寬變了，寬 0 的長條／資源條跟著變。
282. 來源條改順序（預覽拖曳）：哪幾顆溢出跟著變；接收條預覽的「來自」記號同步；拖接收條上溢來的格 ⇒ 彈窗、「前往那條」切到來源條頁面、
     放手不開逐法術面板；中鍵移除溢來的格 ⇒ 它從兩邊都消失。
283. 接收條被刪／自己被指為接收條時「最多顆數」停用並寫原因；來源條的目標設了上限（舊資料）⇒ 來源條回到不限、下拉下面寫原因。
284. 固定格位開著的增益條設上限：占位也算顆數；沒開固定格位時，只有在的增益算顆數（增益一上一下，最後幾顆在兩條之間換位置，不卡、不重疊）。
285. 戰鬥中（含副本）溢出跟著增益上下照常重排，沒有 `ADDON_ACTION_BLOCKED`；`/console taintLog 2` 沒有新的本插件 taint。
     自訂群組（有光環格）溢到另一個群組：接收群組的固定格位被強制打開、「跟著游標」不能勾。
286. 以增益取代的 A 溢到接收條：B 生效時頂在接收條上 A 那一格、結束換回 A。
287. 按鍵鏡射：主動作條、左下／右下、右側兩條、動作條 6–8、變形頁（德魯伊豹形／熊形、盜賊潛行）的綁定鍵都閃對格；同一法術放兩格時按任一格的鍵都閃；放開就消失；
     按住超過 2 秒（引導法術）會被保險收掉——確認這是可接受的長相。`/mcdm debug` 的「閃過 N 次」跟著按鍵增加。
288. 戰鬥中（含副本、M+）閃光正常；`/console taintLog 2` 打一場沒有本插件的條目、沒有 `ADDON_ACTION_BLOCKED`（掛的是綁定指令所叫全域函式的後掛勾，
     原函式已經跑完；確認 `ActionButton<n>:SetAttribute` 那一類快捷列封鎖沒有被算到本插件頭上）。
289. 自訂法術／物品／飾品欄格也閃；長條類的條、增益圖示列不閃，條頁不出現那三列；以增益取代中頂著技能格的增益不閃。
290. 載具（有自己快捷列的那種）上按 1–6 不閃核心格；下載具後恢復。寵物對戰中不閃。滑鼠點動作條不閃。
291. 圖示外觀＝Masque 時閃光照樣蓋在圖示上（不被 Masque 的皮蓋掉、也不蓋到外框外面）；透明度滑桿 10%／80% 的長相；設定頁效果預覽列「按鍵」演示閃 4 次。

**增益長條：層數當填充、刻度、五段換色（2026-10-04，F3）**

292. 增益長條設「層數當填充，上限 5」：每多一層填一格、掉層退回、光環消失變空；副本戰鬥中（秘密層數）照樣；名字與時間字照舊在最上面；
     火花不出現（關掉之後照「顯示火花」回來）。`/mcdm debug` 的「層數當填充 N 格」對得上。
293. 刻度：`1,3` 與留白（每一層）各一次，線在 1px、對齊層數的分界（`/console` 改 UI 縮放後 /reload 再看一次）；圖示左／右／無三種、
     圖示間距 0／4，線都落在條身上；條寬跟核心第一列（寬 0）時，核心顆數變了刻度跟著移。
294. 五段換色＋刻度＋層數當填充同時開：色塊只蓋住層數那一截、高的門檻贏、刻度畫在色塊上面；無損刷新期間整條提醒色、結束後還原成層數填充。
295. 只開刻度（沒開層數當填充、沒換色）：條身照舊跑時間、刻度照「層數上限」切；停放（換專精、增益長條被藏）再回來不殘留、暴雪條還原。
296. 設定頁：逐法術面板「外觀」分頁的三列與灰字只在增益長條出現；刻度輸入框打 `abc` 會還原、打超過上限的數字會被丟掉；勾層數當填充後刻度那列的
     「層數上限」藏起來；右鍵標籤清掉；九個語系標籤不超過兩行。條預覽的假條層數當填充畫在 2/N、刻度照畫。

**層數門檻比較子（2026-10-04，F4）**

297. 五種比較子各挑一個真實增益（例如 `≤ 2` 亮、`= 3` 亮、`> 1`、`< 3`、`≥ 4`）：戰鬥外（明文層數）與副本首領戰中（秘密層數）各一次，
     層數跨過門檻時亮／熄對得上；光環消失時 `≤`／`<` 不亮（(0,1) 那層閘）；`/mcdm debug` 的「比較子不是 ≥ 的 N 格」對得上。
298. rest 邊的幾何：`≤ N` 在 0 層之外、層數 ≤ N 時發光是**完整的**（沒有被裁掉一截）、> N 時完全不見；換比較子（≥ ↔ = ↔ ≤）不 /reload 就跟著變，
     宿主沒有殘留在舊的那層裁切框裡。
299. 設定頁：比較子下拉五項、沒勾時挑了不寫入（勾下去才寫）；挑 `<` 配 1 時數字框變紅、下一列出現灰字，改成 2 或換比較子就消失；
     右鍵標籤清掉後回到 ≥；舊存檔（沒有 `stackGlowOp`）顯示 ≥、行為不變；九個語系的說明灰字不超過三行。

**顯示條件補兩種：休息中隱藏、載具中隱藏（2026-10-04，F5）**

300. 勾「休息中隱藏」：走進旅店／主城（左上角頭像出現休息圖示）那一刻條淡到 0、走出來恢復；`/mcdm debug` 快照的「休息中」跟著 true／false。
301. 勾「載具中隱藏」：上有自己快捷列的載具（以及沒有快捷列、只是坐上去的那種，例如雙人坐騎的乘客座／任務載具）隱藏、下來恢復；
     **騎一般坐騎與飛行騎乘不隱藏**；`/mcdm debug` 的「騎乘」與「載具」各自對得上（坐載具時兩個都 true、騎馬只有騎乘 true）。
302. 兩個跟「騎乘時隱藏」疊加：三個都勾時騎馬、坐載具、休息都隱藏；只勾載具＋休息時騎馬照常顯示。戰鬥中上下載具照常切換、沒有 `ADDON_ACTION_BLOCKED`。
303. 設定頁：兩列勾選與灰字在德文／法文不超過兩行；舊存檔打開時兩個都是沒勾、行為跟改版前一樣。

**挑選器「背包物品」（2026-10-04，F6）**

304. 「自訂 ID」區第五顆「背包物品」：清單列出藥水、治療石、飾品以外的使用型物品（任務物品、食物、有使用效果的玩具也列），沒有使用效果的
     （材料、一般裝備）不列；同一件分好幾格只一列、數量是總數（含使用次數）；名字依字串順序（英文字母序；中文不是筆畫序，是位元組序）。
305. 點一列 ⇒ 加進這條（預設戰隊層，預覽格右上角是戰隊記號）、那一列當場灰掉寫「已加入」；換範圍「已加入」重判；
     加進去的跟手動輸入物品 ID 的那一筆行為相同（冷卻、數量、0 個時去飽和）。
306. 彈窗開著時拆／堆疊、丟掉、拾取物品 ⇒ 清單自動重掃；「重新掃描」鈕有效；第一次登入後馬上開（物品資料還沒快取）先出現 `#ID` 的列，
     幾秒內換成名字並排回順序；關掉彈窗後三個事件已反註冊（`/mcdm perf` 或事件計數看不到它在重畫）。
307. 戰鬥中開彈窗、加物品照常、沒有 `ADDON_ACTION_BLOCKED`；九個語系的按鈕與標題不超過兩行，「重新掃描」與「關閉」不重疊。

**逐法術「無增益時保留空位」（2026-10-04，F7）**

308. 增益圖示列固定格位**沒開**、單一增益勾「無增益時保留空位」：增益不在時那格是灰圖示占位、其他不在的增益照常收合往前補；增益回來時放回同一格、位置不跳；
     暴雪「未作用時隱藏」沒勾（暗格）時也一樣——暗格被收走、不疊在占位上。
309. 增益長條同樣勾占位：條頁「空位」＝隱藏時那一格空著但位置照佔；＝空長條時是灰圖示＋底色＋灰名字的空長條；增益上身蓋掉占位、掉了當場回占位。
310. 條的固定格位打開（或條上有光環格／可點擊）：小窗那列勾著並停用、灰字換成原因；關掉固定格位後回到自己存的勾法；右鍵標籤清掉回到收合；
     條頁「清除覆寫」（圖示／發光節）不會清掉占位；`/mcdm debug` 的「逐法術占位 N 格」對得上。
311. 搭配格數上限＋溢出（F1）：勾了占位的不在增益照樣算一顆，增益一上一下不會讓它溢到別條；戰鬥中增益上下 `/console taintLog 2` 零 ADDON_ACTION_BLOCKED；
     九個語系的兩句灰字不超過三行。

**長條：漸層、充能分段、垂直（2026-10-04，F8）**

312. 漸層：長條群組與增益長條勾「漸層」：填充從條色漸變到終點色（橫向左→右、選垂直方向時下→上），條縮短時兩端顏色都還在；取消勾選回到純色、沒有殘留的漸層；
     無損刷新期間整條提醒色（純色）、結束回到漸層；層數換色／層數當填充開著時原色填充那層也是漸層、門檻色塊是純色；設定頁預覽同步。
313. 漸層：自訂光環長條（AuraContainer）也是漸層；戰鬥中改漸層設定要等脫戰換容器，`/console taintLog 2` 零 ADDON_ACTION_BLOCKED。
314. 充能分段：兩充能技能（例如 2 層的衝鋒類）放進長條群組、勾「充能分段」：條身兩段、中間一條分隔線；用一次 → 第二段從空開始跑、滿了停；用兩次 → 第一段跑、第二段空；
     副本首領戰中（秘密充能數）照樣；火花跟在跑的那一段末端；名字與秒數在最上層看得到；取消勾選回到舊行為（條身＝回充進度）、名字沒有消失。
315. 充能分段：剛登入就進戰鬥（還沒讀過明文上限）時退回舊行為、`/mcdm debug` 的「充能分段」行有「退回」；脫戰後自動分段。分隔線色票改色有效。
316. 垂直：直向長條群組一排四條並排、四種成長方向（貼頂／貼底 × 往右／往左）對；時間字在條內頂端對齊；名字不畫；火花（暴雪條的 Pip）在填充頂端、轉成橫的；
     圖示「上／下／無」三種對；切回橫向後火花回到暴雪原本位置、名字回來。
317. 垂直：增益長條的層數當填充／刻度（水平線）／換色色塊方向對；無損刷新色塊方向對；編輯模式拖曳框的大小對（直的）；設定頁預覽同步；
     自訂光環長條與空長條占位直向排對；九個語系的「垂直」灰字不超過三行、成長方向下拉的四個選項放得下。

**飾品格自己畫：代畫缺框、增益持續時間、飾品欄增益（2026-10-05）**

318. 重載後飾品冷卻格出現在核心技能原位置（`/mcdm debug` 有 `[proxy]`、沒有 `[missing]`）；改一下天賦讓暴雪重建後換回暴雪的框，位置不跳。
319. 用掉飾品：增益期間那一格顯示增益圖示＋轉圈＋增益色倒數；增益掉了變回冷卻轉圈。**首領戰／M+ 裡也一樣**（第一戰開 `/console taintLog 2`）。
320. 條層或逐法術關掉「顯示增益持續時間」：只剩冷卻。逐法術面板的「增益持續時間」分頁在自訂飾品欄與代畫格上看得到、改了有效；
     那一格空著或那件沒有使用效果的增益時整段停用，底部說明上面一列黃字寫原因。
321. 飾品欄增益放增益長條：增益生效時出現長條、倒數正確；兩個增益分開兩格各自出現。挑選器裡一個增益的飾品只有一顆鈕、兩個的兩顆
     （三個以上照排、一顆一列垂直往下）；鈕上是增益圖示＋名字，滑過的提示是飾品名（品質色）＋增益名＋照這件裝等算過的效果說明
     （剛登入沒快取時先只有標題、資料到了自動補上）；加過的那顆字變「名字（已加入）」並停用。預覽格與逐法術面板左上角圖示滑過是同一份提示。
322. 換飾品（脫戰）：冷卻格、疊層、飾品欄增益都換成新飾品的；換成沒有使用效果的飾品：疊層不出現、飾品欄增益變問號格
     （預覽提示寫「這件飾品沒有可追蹤的增益」）；存了第 3 個增益、換成只有 1 個增益的飾品也一樣，不報錯。
323. 戰鬥中這幾條的格位不會變、不跳 ADDON_ACTION_BLOCKED；可點擊的條照樣能點飾品（增益按鈕不吃點擊）。
     條上有疊著增益的飾品欄（或飾品欄增益）時版面節的「固定格位」停用、黃字寫「有光環格、或疊著增益的飾品欄時一律開著」。
324. 按鍵文字在增益按鈕上面看得到。

**光環格的 Masque（2026-10-05，E）**

325. 圖示外觀＝Masque、選圓形皮：手動光環格、飾品欄增益、飾品冷卻格的增益疊層三種，在「增益不在（占位／冷卻）」與「增益在」
     兩個狀態都是圓的、外框跟旁邊的暴雪格一致（只有一圈，沒有米利的方形 1px 邊）；轉圈是圓的；倒數／層數字在外框上面。
     占位勾掉時增益不在那格什麼都沒有（跟米利模式一樣）。換一張有外框的方形皮、一張沒有外框的皮（例如只縮放的那種）各看一次。
     在 Masque 裡換皮之後脫戰跟著換；戰鬥中換皮不跳 ADDON_ACTION_BLOCKED、脫戰補上。按鍵文字（飾品冷卻格）在增益按鈕上面看得到。
     ⚠ 實機確認：Masque 的 `GetNormal` 回的是畫皮外框那張、它的 `GetAtlas`／`GetTextureFilePath`／`GetVertexColor`／`GetDrawLayer`
     讀得到；MaskTexture 的 `GetAtlas`／`GetTextureFilePath`／`GetTextureFileID` 讀得到；`initializeFrame` 裡 `CreateMaskTexture`／
     `AddMaskTexture`／`SetSwipeTexture(遮罩檔)` 不被擋；`SetIcon` 之後引擎沒有把我們設的 texcoord／尺寸蓋掉；
     增益在時按鈕的外框跟底下占位的外框疊在一起（同一個位置、同一張皮）有沒有變粗／變暗；圖集外框（`SetAtlas` 不帶 useAtlasSize）
     照讀回來的尺寸畫是對的。

**發光跟著 Masque 皮的形狀（2026-10-05，F）**

326. 圖示外觀＝Masque、選圓形皮（例如 Raeli - Ring Edge）：觸發、就緒、生效、下一招醒目標示四種發光，各試像素／自動施法／
     快捷鍵閃光／觸發四種樣式，**都是圓的**——像素與自動施法變成圓形的觸發樣式（顏色照設定）、快捷鍵閃光換成圓形的光暈與螞蟻線、
     觸發是圓形循環圖（沒有入場動畫）。暴雪格、自訂法術／物品／飾品欄格、手動光環格／飾品欄增益／飾品冷卻格疊層的生效發光都看一次。
     在 Masque 裡換成方形皮：脫戰後（或下一次重排）發光回到原樣式、沒有殘留的圓形發光；換回圓形又變圓。六角形皮的快捷鍵閃光
     改畫六角形觸發（Masque 只附圓形的閃光貼圖）。
     **沒裝 Masque、或那條是米利模式：四種樣式跟以前一模一樣**（`/mcdm perf` 前後比一次，沒有多出來的成本）。
     ⚠ 實機確認：`_MSQ_CFG.Shape` 在交出去的框上讀得到（`/mcdm aura` 或 `/dump` 看一眼）；`GetSpellAlertFlipBook("Modern", "Circle")`
     的循環圖在 84px 格子下對得齊（不跳格、不露出圖集其他格）；圓形閃光的螞蟻線格子排法跟暴雪那張一樣（48px、22 格）。
     按鍵鏡射的閃光（按下快捷鍵時格子上的白色閃光）在圓形皮上也是圓的、位置跟圖示對齊；換方形皮回方形；沒裝 Masque 照舊方形。
     ⚠ 實機確認：暴雪 item 的 `Icon` 套皮後 `GetNumMaskTextures`／`GetMaskTexture` 讀得到 Masque 的遮罩、錨點讀得懂（錨在 item 或 Icon 上）；
     overlay 上 `CreateMaskTexture`＋`AddMaskTexture` 在戰鬥中不被擋（overlay 是我們的框）。
     層數發光（「層數到 N 才亮」）與設定頁的樣本／條預覽照舊方形（不在這次範圍）。

**沒有物品時隱藏／被動飾品不顯示（2026-10-05，G）**

327. 被動飾品不顯示（預設開）：飾品欄裝被動飾品 ⇒ 那一格不見、後面的往前補；換成有使用效果的（脫戰）⇒ 出現在原順序；
     空著的飾品欄照樣顯示空格圖。暴雪沒給框、由米利代畫的飾品冷卻格裝被動飾品也一樣收掉（`/mcdm debug` 仍記 `[proxy]`）。
     ⚠ 實機確認：剛登入物品資料還沒到時先顯示、資料到了（`GET_ITEM_INFO_RECEIVED`）才收；`IsItemDataCachedByID` 為 true 時
     `GetItemSpell` 對有使用效果的飾品一定回得到法術（不會在法術資料還沒載入時回 nil 把主動飾品誤判成被動）。
328. 沒有物品時隱藏（條層或逐法術打開）：自訂物品（含替代品）用到包包裡一件都不剩 ⇒ 那一格不見、後面的往前補；
     再拿到一件（撿到、從銀行拿）⇒ 回到原位置。**戰鬥中用掉最後一瓶**：非固定格位的條即時讓位、不跳 ADDON_ACTION_BLOCKED；
     固定格位的條（自己開、或條上有光環格／飾品疊增益／可點擊）留空格、其他格不動；可點擊的條脫戰後那一格的鈕才收。
     `/console taintLog 2` 打一場確認零污染。
329. 設定頁：條頁「圖示」節兩個勾選與灰字；逐法術小窗「一般」分頁只在自訂物品（沒有物品時隱藏）／自訂飾品欄與暴雪的
     裝備欄冷卻格（被動飾品不顯示）出現，右鍵清除回條層；預覽被收掉的格標暗、提示寫原因。都關掉時 `/mcdm perf` 前後比，
     沒有多出 `BAG_UPDATE_DELAYED`／`GET_ITEM_INFO_RECEIVED` 的處理（只在需要時註冊）。

**單一法術小窗的「文字」分頁（2026-10-05，H）**

330. 分頁變成「一般｜文字｜外觀｜發光｜音效」，五顆鈕在小窗裡排得下（2026-10-06 加「自訂文字」後變六顆、小窗寬 450）（九語系，最長的德文／法文）；
     「隱藏倒數」「隱藏層數」在文字分頁、存檔照舊（舊存檔設過的打開就勾著）；「增益持續時間」分頁沒了：顯示增益持續時間與轉圈背景色在外觀、
     換色與兩個字色在文字的倒數那一段；「層數發光」那三列在發光分頁（以前誤落在增益持續時間分頁）。
331. 逐法術改倒數／充能／層數的字型、字級、顏色、錨點、X／Y：只那一格變，同條其他格不動；右鍵標籤回到條層的值、標籤變暗。
     暴雪核心／輔助、增益圖示、自訂法術／物品／飾品欄、代畫格各試一次；**戰鬥中改**：暴雪格與自訂框當場變、自訂光環格（含飾品
     疊增益）脫戰才換（容器簽章帶著值，戰鬥中只記旗標）。
332. 小數門檻、低秒變色（開關＋秒數＋顏色）逐法術：只那一格的倒數照新門檻；增益那一段的低秒色（增益持續時間低秒顏色）照舊壓過。
     ⚠ 暴雪格的 formatter 是依「門檻＋顏色」共用的，兩格設不同門檻各拿各的那一顆。
333. 暴雪增益長條／長條群組：文字分頁只有隱藏、字型、字級、顏色、錨點、X／Y（倒數＝長條的秒數，底是「長條」節的秒數字型／字級）；
     沒有小數、低秒變色、按鍵文字、層數錨點。改秒數錨點後名字不會蓋到（名字右緣照舊留三個字寬）。
334. 按鍵文字：隱藏、字型、字級、錨點、X／Y 逐法術；長條與增益圖示列不出現；條上關掉按鍵文字時那幾列照樣能改、下面一列灰字說明。
335. 設定頁預覽格照合併後的值畫（倒數、充能的字型／顏色／位置；假倒數的小數與低秒變色）；條頁「文字」節「本條 N 個法術有覆寫／
     清除覆寫」把這些（含按鍵文字）一起算、一起清。

**充能滿音效／層數增加音效（2026-10-05）**

336. 殺戮機器（51124）設層數增加音效：疊到 2 層響一次；已 2 層再觸發不響；用掉一層後再疊回 2 層會響。
     ⚠ 實機確認：`ApplicationsIncreased` 一次上 2 層（0→2）會不會響；刷新持續時間（層數不變）不會誤響。
337. 暴雪增益 item 的法術 ID 對不對：`/mcdm debug` 的「光環格登記 N 筆」在設了層數增加音效的增益格上多出
     「spellID＋overrideTooltipSpellID＋linkedSpellIDs 去重」那幾筆；確認哪一個才是光環本身（只要其中一個是就會響）。
     增益格搬進自訂群組、被移除（hidden）照樣響；換專精（增益格換一批）後舊的撤、新的登。
338. 充能滿音效（例：兩次充能的技能）：用一層、回滿那一刻響一次；回第一層不響（還沒滿）；就緒音效照舊每回一層響。
     戰鬥中照響（`isActive` 明文）；`/reload` 時剛好滿著不響（進表只記）。換天賦變成單充能：逐法術小窗「音效」分頁的
     充能滿音效、它的語音播報、兩列灰字，與「發光」分頁的「充能滿了發光」（連同灰字）都消失（下次開或切格時）。
339. 單充能的技能：小窗沒有充能滿音效那幾列、就緒音效下面沒有灰字；增益格的層數增加音效列沒有語音播報列、標籤後面有「?」（滑過顯示說明）；每個語音播報列也有「?」，原本音效分頁最下面那段語音播報灰字沒了；「?」蓋過標籤的右鍵清除層，滑過有提示、右鍵標籤其他位置照樣清。
340. 在副本內 `/reload` 之後層數增加音效要出副本（或脫戰／首領戰結束）才登得上（既有限制，`/mcdm debug` 顯示「待登記」）。

**增益持續時間的小數與低秒變色（2026-10-05，I）**

341. 預設（兩個都關）：暴雪增益圖示、技能格倒增益那一段、手動光環格／飾品欄增益／飾品疊層的倒數都是整數、最後幾秒不變色；
     同一格倒到冷卻那一段照舊有小數（3 秒內）與紅色（5 秒內）。`/reload` 舊存檔之後同樣是這個樣子。
342. 條頁開「增益持續時間低秒變色」＋增益持續時間小數門檻 3：上面三種格的增益持續時間最後 5 秒變粉（增益持續時間低秒顏色）、3 秒內有小數；
     冷卻倒數不受影響。（J 起門檻是增益持續時間自己的「增益持續時間變色秒數」，見下一組。）
343. 技能格增益 → 冷卻換段時 `SetCountdownFormatter` 換一顆不閃、不報錯（換色關著的格以前不換 formatter，現在一律換）。
     ⚠ 實機確認：增益圖示的 Cooldown 也吃 `SetCountdownFormatter` 的色碼（跟技能格同一條路）。
344. 逐法術：文字分頁的兩列只在有增益持續時間的格出現（增益類、暴雪冷卻格、飾品欄；長條沒有），右鍵標籤回到條層的值；
     光環格家族改了脫戰才換（容器簽章）。設定頁預覽「增益持續時間」演示照開關畫（小數、粉色）。

**主題頁／條頁分頁＋冷卻與增益的低秒設定分開（2026-10-05，J）**

345. 主題頁：分頁鈕圖示｜文字｜效果｜音效；條頁：預覽固定在上、分頁鈕版面｜顯示條件｜圖示｜文字｜效果｜音效。各語系分頁鈕不超出、
     放不下換行；切分頁捲動歸零、高度對（最後一列捲得到）；同一頁改值有列出現／消失（第二列尺寸、錨定）時停在同一分頁、捲動不跳。
     換條、關掉視窗再開回到該頁上次的分頁（/reload 後回第一個）。
346. 條頁勾著「跟隨全域主題」：文字分頁的遮罩只蓋文字的列；「增益持續時間變色顏色」那一列跟圖示節的跟隨走
     （圖示跟隨、文字不跟隨時只有它被蓋）。右鍵重設、停用遮罩、「本條 N 個法術有覆寫／清除覆寫」各分頁照常。
347. 增益持續時間四列：低秒變色關 ⇒ 變色顏色與秒數停用；開 ⇒ 增益持續時間最後 N 秒（預設 5）變粉，跟「技能冷卻變色秒數」無關
     （冷卻那一列設 0 或 10 都不影響增益）。逐法術文字分頁同樣四列、右鍵標籤回條層；舊存檔 /reload 後變色秒數是 5。

**倒數文字的冷卻／增益持續時間子分頁＋改名（2026-10-05，K）**

348. 主題頁與條頁的文字分頁：倒數那段字型／字級／顏色下面一排兩顆小鈕「冷卻｜增益持續時間」（選中職業色），各語系不超出；
     切子分頁捲動位置不動、表單高度對（最後一列捲得到）；冷卻那組四列＝小數門檻、低秒變色、變色顏色、變色秒數，增益持續時間那組同名四列，
     改了各管各的（冷卻的變色秒數不影響增益、反之亦然）。那段「只管增益持續時間…」灰字沒了。關掉視窗再開回到上次的子分頁。
349. 條頁勾著文字的「跟隨全域主題」：子分頁鈕沒被遮罩蓋住、點得動；兩組的列都被蓋；增益持續時間那組的「變色顏色」照圖示的跟隨走
     （圖示不跟隨時可以改）。長條類的條頁沒有子分頁鈕也沒有那八列。
350. 逐法術小窗文字分頁：暴雪技能格／增益圖示／光環格／飾品欄有子分頁鈕、切換後小窗高度跟著變；自訂法術／物品沒有鈕、只有冷卻四列；
     長條上的格兩組都沒有。右鍵標籤清覆寫照舊；換一格時有增益持續時間的格回到上次選的子分頁。
351. 各語系的「增益持續時間」系列（換色、顏色、背景色、顯示增益持續時間、預覽演示鈕、以增益取代的「使用增益持續時間樣式」）跟「增益期間發光」用字分得開。

**子分頁的卡片（2026-10-06，L）**

352. 主題頁／條頁文字分頁、逐法術小窗文字分頁：子分頁鈕底下一張比面板亮一階的卡片（職業色 1px 邊、直角），包住那組全部列
     （從小數門檻到最後一列；小窗的增益持續時間那組含換色與顏色兩列）；選中的鈕跟卡片同底、底邊沒有線、左右邊跟卡片邊接成一條；
     未選中的鈕是一般按鈕。切子分頁卡片跟著換、高度對；捲動時卡片跟著列走、不會殘留。卡片右緣沒被捲軸蓋、左緣沒切到標籤。
353. 條頁勾著文字跟隨：遮罩蓋在卡片裡的列上面（卡片那一段跟著變暗），子分頁鈕照樣點得動；停用列的暗色遮罩一樣在卡片上面。
354. 窄語系（俄文／德文）鈕放不下時換排：選中的在最後一排時打通，不在最後一排時只換底與邊（卡片上緣整條）。
355. 逐法術小窗：沒有增益持續時間的格沒有鈕也沒有卡片；換格（有↔沒有）卡片跟著出現／消失，不殘留在別的分頁上。

**增益圖示的自訂文字（2026-10-06，M）**

356. 逐法術小窗最後一個分頁「自訂文字」：只在增益圖示類的格出現（增益圖示列的增益、放在自訂圖示群組的暴雪增益、圖示形的光環格與
     飾品欄增益）；技能格、自訂法術／物品／飾品欄（冷卻格）、長條上的格都沒有。分頁鈕多一顆時各語系換排正常、不超出。
357. 文字框：打字時畫面不動，按 Enter 或點別處才出現；Esc 放棄這次的修改；清空＝不畫。右鍵各列標籤回預設
     （白字、條的通用字型、12、圖示內下緣置中、偏移 0／-2）。沒改過的列標籤變暗。
358. 預設位置：字在圖示內、下緣置中，下半略壓過下緣（跟使用者的參考圖對照）；九宮格其他格照「圖示內的那個角／邊」貼齊
     （同倒數／層數的錨點）、X／Y 疊上去。描邊跟著條的描邊設定走。UI 縮放 ≠ 1 時位置與字級不跑掉。
359. 暴雪的增益圖示：增益出現時字跟著出現、消失時跟著不見；條的淡出（alpha）字一起淡；字在邊框、發光之上；`/mcdm debug` 不報錯。
     有固定格位／保留空位時，增益不在的占位格上也有一份字（不透明：半透明時框線會透過字顯出來）。
360. 自訂光環格與飾品欄增益：脫戰改字當場換（換容器）；**戰鬥中改字等脫戰才換**（不報錯）。光環在時字是實的、
     不在時占位那份也是不透明的字；兩份疊在一起時看起來是一份（沒有疊影、沒有變粗）。Masque 模式同樣有字。
361. 飾品冷卻格上的增益疊層、長條、光環長條：都不畫自訂文字（就算覆寫裡有字）。
362. 設定頁預覽：增益類的預覽格照設定畫字；冷卻格不畫。條頁任何一節的「清除覆寫」都不會清掉自訂文字；「還原此法術」會。

**冷卻倒數的低秒變色開關與秒數拆開（2026-10-06，DB v5）**

363. 1.2.7 的存檔（冷卻低秒變色關著）升級第一次登入：條頁「文字 → 冷卻」低秒變色沒勾、變色秒數拉桿顯示 5、變色顏色／秒數蓋停用遮罩；
     冷卻倒數不變色；`schemaVersion` 變 5。開著的存檔照舊變色、秒數不變。別份設定檔切過去也一樣。
364. 取消勾選再勾回來：秒數停在原本調的值（例如 8），不會變成 1 或 5；倒數最後 8 秒變色。條自己不跟隨文字時同樣。
365. 逐法術小窗「冷卻」子分頁：低秒變色勾選旁的灰字（跟隨主題／跟隨這一條／已覆寫，右鍵重設）正確；取消勾選後秒數拉桿不跳；
     舊存檔裡逐法術關掉的那一招遷移後仍是關、逐法術開著（條層關著）的那一招遷移後仍變色。條頁「文字」節的清除覆寫連開關一起清。
366. 匯入 Ayije 設定（對方關掉冷卻變色）：低秒變色沒勾、秒數是對方設的值（沒有就 5）。

**噬滅的虛空化身計時＋崩陷之星計數（2026-10-06）**

367. `GetPlayerAuraBySpellID(1217607)` 首領戰／M+ 戰鬥中照樣回表（碎片列的上限也靠它）；回 nil 的話兩件一起改走單格 AuraContainer 偵測。
368. `UNIT_SPELLCAST_SUCCEEDED` 的 spellID 首領戰／M+ 戰鬥中是明文：打一場看 `/mcdm debug` 的「崩陷之星：計 N、略過秘密 M」，M > 0 才需要回頭找退路。
369. 1217607 進出一定發 `UNIT_AURA`：進化身那一刻計時從 0:00 起跳、結束那一刻停（或進保留）。化身中 /reload：從 0 重數（預期）。
370. 窄寬度（寬 0＝核心第一列寬、技能少時）兩側字跟中間碎片數會不會撞；撞到再考慮碎片數字自動縮字級。
371. 規則音效在戰鬥中照響；「>= 0」在進化身那一刻響一次；同一條持續成立不重響；化身結束的保留期間不響。
372. 兩段同一邊：星貼在計時內側、間距 4px，計時字變長（0:59 → 1:00）時星跟著往內推；UI 縮放不是 1 時位移與內縮看起來正確。
373. 法術圖示前綴跟字一樣高、規則換字級時圖示跟著變大；自訂文字前綴的字型顯示得出來。
374. 設定視窗開著（或編輯模式）而且沒在化身：兩段顯示預覽值、調門檻時換色換字級看得到、音效不響；關掉視窗字消失。
375. 設定視窗「虛空化身」節的兩個子分頁：卡片寬度跟上面的設定列一致、停用列的遮罩收在卡片內、換子分頁捲動位置不動；門檻彈窗的下拉、字級框、試聽、上下移、刪除都正常，按鈕筆數跟著換。
**天空騎術（2026-10-06）**

376. `C_Spell.GetSpellCharges(372608)`／`GetSpellChargeDuration(372608)` 在 12.1 是不是明文；戰鬥中在天空騎術時呢（回充進度與重新振作只吃明文）。
377. `GetBonusBarIndex() == 11 and GetBonusBarOffset() == 5` 在 12.1 還成立嗎；`UnitPowerBarID("player")` 在天空騎術坐騎上不是 0、德比賽跑是 650。
378. `PLAYER_CAN_GLIDE_CHANGED`／`PLAYER_IS_GLIDING_CHANGED` 存在嗎、觸發時機對嗎（起飛、落地、上下坐騎各一次）。
379. 天空之悅的刻度位置（`THRILL_AT = 0.6`）有沒有對準實際的觸發速度；85／100 兩種地區速度對不對，**巨龍群島那張地圖清單到地心之戰／至暗之夜還適用嗎**。
380. 換色：快意翱翔／貼地飛掠的增益 ID（377234／1227961、404184／404183）哪一顆真的在身上、`GetPlayerAuraBySpellID` 讀不讀得到；
     讀不到時退回的回充時間啟發式（≤ 6.05、8.2～8.36）還準不準。
381. 旋轉急衝：1227921 與 361584 哪一顆是現在學到的、圖示與冷卻對不對；冷卻中才顯示／好了才顯示兩種模式切換正確。
382. 接力：上坐騎、起飛、落地充滿這三個時機，資源條跟面板交接會不會閃；資源條關掉時面板貼在核心技能上方對不對；藏起冷卻管理器時所有條（含自訂群組、施法條）都藏、落地後回來。
383. 競速：接競速任務（背包拿到青銅時光代幣）後最高速度變 100、重新振作藏起來；交掉任務後恢復。
384. 本機還有舊的 Falcon 資料夾的玩家：登入後跳提醒、插件列表裡它變停用、按「重新載入」後只剩我們的面板；按「稍後」這次登入什麼都不顯示也不報錯。
     同時開著 Ayije 時只跳互斥彈窗、選「匯入」或「直接改用」後兩支都停用；選「繼續用 Ayije」不動 Falcon。
385. 獨立擺放：從接力切過去面板留在原地、可以拖、磁吸；切回接力貼回資源條、資源條覆蓋層的名字帶「＋天空騎術」。
386. 旋轉急衝長條：用掉之後從空開始長、約 30 秒長滿；公共冷卻不會讓它掉下來；`StatusBarTimerDirection` 的列舉名稱對、方向是從左往右長。
387. 長滿那一刻震一下、電光開始跑（掃光不會畫到條外面、呼吸亮層的顏色跟著長條色）；落地藏起來再出現時不會無故震。
388. 充能數字：正中間、上下置中，用掉一格立刻變；字型／大小／顏色／XY 位移改了馬上套；數字蓋在格子邊框上面不被擋。
389. 重新振作：`GetSpellCharges(425782)` 的 `maxCharges`／`currentCharges` 與 `GetSpellChargeDuration(425782)` 是不是明文（戰鬥中呢）；格數對、回充格的進度條跟著跑；
     沒學到時 `maxCharges` 回什麼（目前讀不到或 0 都當 3 格）；競速中整列空、文字空、版面不跳。
390. 四列上下移、開關、各列設定視窗（高、材質、背景材質「跟隨資源條／跟填充相同」、背景色透明度、前景色、文字的位置／位移／字型／字級／顏色）改了即時生效；
     重新振作那一列打開後活力格不再疊底色、關掉又疊回來；活力文字切到「重新振作次數」印對。
391. 旋轉急衝秒數文字：冷卻中每 0.1 秒更新、最後一秒印 1、好了清空；ticker 只在冷卻中跑（`/mcdm debug` 的「秒數 ticker」落地或好了之後是「否」）；
     秒數讀不到（秘密）時不印也不報錯。
392. 第一階段存檔的欄位搬家：舊的高、開關、顏色、速度文字位置、充能數字設定都搬到對應的列；舊圖示設定（含 `cooldown`）搬完是關；之後自己打開不會被改回去。
393. 資源條的「這個專精要顯示哪些」與每種資源的設定視窗在殼抽出來之後照舊：貼在設定視窗旁、換資源換內容、虛空化身子分頁、條件規則增刪後表單換形狀而捲動位置不動。
394. 閃電序列圖：載得出來（不是綠色方塊）、FlipBook 依序換格不跳格、播完有停頓；高 6／10／16 都看得出鋸齒；換成掃光再換回閃電，舊的那種會停。

**增益不在時（三態，2026-10-06）**

395. 舊設定升級（v7）：原本勾了固定格位的增益圖示列還是暗圖示、沒勾的照舊往前補；長條原本「空長條」的還是空長條；逐法術勾過保留空位的照舊保留。
396. 條頁：三個值切換馬上生效；條上加了光環格或勾可點擊時「往前補」變灰、點了沒反應、灰字換成黃色原因，拿掉光環格後恢復原本的值。
397. 光環格逐格選「隱藏，留空位」：增益不在時那格空著、旁邊的不補位；增益出現時圖示照原位冒出來（戰鬥中也是）。
398. 暴雪的增益逐法術選「隱藏，留空位」（條上有光環格）：同上；選「往前補」在沒有光環格的條上照常收合。
399. 小窗下拉第一項「跟隨「條名」（…）」括號裡跟著條層的值變；右鍵標籤清回跟隨。

**長條名字的逐法術覆寫（2026-10-07）**

400. 增益長條點一格開小窗「文字」分頁：最上面「名字」三列（顯示名字／字型／字級），下面標題是「時間」、勾選是「隱藏時間」；
     圖示類的格看不到「名字」、倒數標題照舊「倒數」；直向長條的格也看不到「名字」。
401. 條開著名字、這一招取消勾選 ⇒ 只有這一條名字消失；條關掉名字、這一招勾起來 ⇒ 只有這一條有名字；右鍵「顯示名字」標籤 ⇒ 回到跟條、灰字「（跟隨『條名』）」。
402. 字型／字級只那一格變；暴雪增益長條、自訂法術／物品長條、自訂光環長條（含它的灰色占位名字）、設定頁預覽各試一次；
     光環長條在戰鬥中改要脫戰才換。條頁文字分頁「清除覆寫」一起清掉這三項。

**圓環顯示（2026-10-08）**

403. 增益圖示列切成圓環：環形 swipe 在暴雪 buff Cooldown 上正確顯示；`SetReverse(false)` 後**亮的那段＝剩餘時間**、隨時間縮短。
     方向反了 ⇒ 改成 `SetReverse(true)` 並把填色／軌道色對調畫法（`Decorate.ApplyRing`／`ReapplyRingCore`）。
404. 暴雪重新取出 item（`OnAcquireItemFrame`：buff 上下、換專精、進出編輯模式、暴雪設定面板改版面）之後 swipe 貼圖／reverse 有沒有被洗掉
     （`D.Reattach` 有補，但真的被洗掉的話要找出是哪一支、改成後掛勾）。
405. 戰鬥中 buff 上身／刷新／消失，圓環照常走、零錯誤、`/console taintLog 2` 零新條目；首領戰與 M+ 各一次。
406. 同心圓倒數數字上下錯開、不重疊；字級 10 在環寬 8 上讀得清楚嗎（層數／充能接在倒數右邊的估算偏移對不對）。開「顯示法術圖示」時圖示＋數字的排列、
     圖示 14 在環寬 8＋間距 3 上蓋到相鄰圈的程度。
407. 切回圖示、把 item 搬去別條（拖到自訂群組）、`/reload`、`/mcdm release` 之後方形外觀完全還原：swipe 是方的、轉的方向對（增益往回轉、技能照常）、
     冷卻結束的 bling 回來、圖示整格、倒數回到中央。
408. 滑鼠提示：內圈優先；外圈露在內圈正方形外面的環帶上也拿得到提示；整條被顯示條件藏起來時不冒提示。
409. ~~核心技能切成圓環~~（2026-10-08 起圓環條只收增益）：核心／輔助的「版面」分頁沒有「顯示樣式」；之前切成圓環的存檔照圖示畫。
410. 「增益不在時：隱藏，留空位」：每個 buff 固定在同一圈；「暗圖示」只畫那一圈的軌道。
411. 圓環條上的自訂法術／物品、核心／輔助的冷卻格：畫面上不見（`/mcdm debug` 印「N 筆沒畫」）、預覽標暗並說明、切回圖示後回來；
     冷卻格回到原本的條（暴雪停放／歸屬照舊）；挑選器只剩光環那幾顆。
412. ~~暴雪的無損刷新圖示（`PandemicIcon`，方形）在圓環上的樣子：要不要熄掉~~（2026-12-18 定案：所有條一律熄，圓環改換整圈填色，見 657）。
     暴雪的觸發發光在圓環條上確實熄掉。
413. 從 Masque 條搬 buff 進圓環群組，不 /reload 也沒有方框（修正後待確認）。
414. 設定頁：切換顯示樣式整張表單換掉、各滑桿即時生效（預覽與真實條）；逐法術「圓環顏色」只在圓環條的小窗出現、勾了才寫、右鍵清掉；
     使用職業色取消勾選從職業色開始調。
415. 自訂光環格（單法術、多法術、飾品欄增益）在圓環上走時間，方向與暴雪 item 的圓環一致（亮的那段＝剩餘時間）；倒數／層數在頂端環帶、
     圓環顏色覆寫生效；滑鼠提示內圈優先。
416. 光環不在時：暗圖示＝只剩那一圈的軌道；留空位＝空。
417. 戰鬥中光環上身／消失／刷新，零錯誤、`taintLog 2` 零新條目；戰鬥中改圓環設定（環寬、顏色、圈數）⇒ 脫戰才換容器。
418. 圓環條上的光環格：Masque 模式的條也不烘皮（沒有方框、沒有遮罩）。

**回充的長相（2026-10-08，`Core/Decorate.lua` 的 `ApplyChargeLook`、`Modules/Custom.lua` 同名那支）**

419. 三個都關（預設）：充能技能還有充能、下一層在回充時跟以前一樣——沒有暗色轉圈、邊緣一條亮線、顯示倒數。
420. 「畫冷卻轉圈」：回充中蓋上暗色轉圈（顏色＝冷卻轉圈色），邊緣亮線照畫；充能用完（技能冷卻）照常；脫戰、戰鬥中、首領戰都一樣。
421. 「不畫邊緣亮線」「隱藏回充倒數」各自生效；充能用完時倒數回來；回滿之後下一次回充倒數仍然照設定藏。
422. 設定在回充中途改（開→關、關→開）當場換，不用等下一次施放；逐法術覆寫（小窗「外觀」分頁，只在有充能的技能出現）蓋過條層、右鍵清掉。
423. 設成「增益持續中不顯示持續時間」的充能技能（蓋掉增益那一段）：回充時照樣吃這三個開關。
424. 自訂法術（充能）：畫轉圈時 0 充能不會疊成兩層暗色；不畫邊緣生效；Masque 模式的條轉圈材質是 Masque 的。

**長條的暴雪樣式（2026-10-09）**

425. 增益長條切暴雪樣式（格高 30）：跟暴雪原生長條並排比對——圓角圖示＋外框圖、細條身垂直置中、橘色填充、底的右下陰影、火花位置；
     格高 20／40 時等比縮放看起來對不對（外框圖凸出量、陰影、火花大小）。填充圖集在部分填充時是**裁切**不是擠壓（`SetStatusBarTexture` 收圖集名的假設）。
426. 米利 ↔ 暴雪來回切幾次、不重載：填充材質與顏色、底（白底貼滿／圖集＋陰影）、火花（2px 線／圖集）、圓角遮罩、外框圖、邊框全部回得去；
     暴雪 item 重新取出（buff 上下、換專精、編輯模式）之後遮罩與外框圖維持現在的樣式。
427. 暴雪樣式下無損刷新：圖示與條身兩圈邊框亮出來（粗細 0 時 1px）、填充換提醒色；結束後邊框藏回去、填充回 blizzardColor。
428. 暴雪樣式＋層數換色／層數當填充／刻度：暴雪的底圖集畫在條身底下、色塊用填充圖集、名字與時間在最上面；停放後暴雪的底是白（不是 bgColor 的灰）。
429. Masque 模式的長條切暴雪：圖示照 Masque 皮（沒有兩層遮罩、沒有暴雪外框圖疊在皮上）、條身照暴雪；Masque 群組停用時圖示改成暴雪的圓角。
430. 自訂法術／物品長條、長條群組裡的光環長條、充能分段（火花跟著回充那一段）在暴雪樣式下的長相；光環長條戰鬥中改外觀要脫戰才換。
431. 設定頁：直向時「外觀」停用、暴雪時「垂直」「材質」「底色」「漸層」與邊框三列停用；「條色」在暴雪時改的是橘色那一份，切回米利藍色還在；
     預覽格同步換長相。直向＋暴雪的舊存檔：照米利畫、「垂直」可以關。
432. 戰鬥中進出、首領戰一次：零錯誤、`/console taintLog 2` 對暴雪增益長條零新條目（遮罩裝回去／外框圖重錨／Pip 的 SetAtlas 都是暴雪模板的貼圖）。

**文字偏移與列距 -1（2026-10-10）**

433. 資源條列距 -1：相鄰兩列的邊疊成一條 1px（UI 縮放不是 1 時也沒有縫或雙線）、整個容器高度跟著縮、輔助技能貼回去的位置對。
434. 資源條「文字偏移」：一般數字、符文秒數、光環長條（剩餘時間／層數／層數＋秒數／無視苦痛的「%」）、自訂格子的回充秒數與層數都跟著動；Y 填 -1 時往下 1 點、UI 縮放不是 1 時位移量一致。
435. 長條「名字偏移」「時間偏移」：暴雪增益長條、自訂長條框、光環長條、占位都跟著動；時間偏移跟逐法術的偏移相加；改值後不用 /reload（光環長條戰鬥中改要脫戰才換）。

**藥水格疊增益（2026-10-10）**

436. 爆發藥水（常用預設的四種）喝下去：冷卻格上蓋一顆增益按鈕倒增益時間，增益掉了露出底下的物品冷卻；戰鬥中喝、首領戰／M+ 中喝都一樣；換成替代品那一階也認得。
437. 治療藥水、治療石、法力藥水：不疊、那條的固定格位不因它們被強制打開。
438. 不在常用預設裡的使用型物品（自己加的）：使用法術就是增益的會疊；不是的（沒有增益）不會亮，但那條會被強制固定格位——看看這個代價實際上會不會讓人困擾。
439. 逐法術面板：藥水格的「顯示增益持續時間」設成不顯示 ⇒ 不疊、固定格位恢復可關。

**只有光環格的條：引擎補位（2026-10-10，H1）**

440. 只有光環格的自訂群組選「隱藏，後面的往前補」：光環出現／消失時其他格補位、置中的條維持置中（單列時左右對稱）；
     脫戰、戰鬥中、M+ 首領戰中各一次。條本身（外框、錨在它身上的條）不跟著動。
441. 多列（每列上限 3、放 5 格）：超過每列上限換列、列內補位；列距＝條的間距；換列方向（往上長／往下長）對。
     置中的條最後一列不滿時靠左是已知限制（確認實際長相能不能接受）。
442. 直排（往下伸展往右換列等四種）：起點那個角不動、往伸展方向補位。
443. 格與格的間距跟固定格位時一樣（`elementSpacing` 帶、`groupSpacing` 0）：拿同一條切留空位／往前補比對，間距不會變兩倍、也不會沒有。
444. 每格自己的樣式（邊框、縮放、倒數／層數字型與位置、低秒變色、生效發光、自訂文字、Masque 皮的遮罩與外框）在補位模式下跟固定格位時一樣；
     按鈕大小對（`SetSize` 交給 flow layout 後沒被暴雪改掉）；滑鼠提示照常。
445. 長條類的條（增益長條、長條型群組）補位：一列一條往上／往下補；直向長條往右／往左補。
446. 改順序、改樣式、改尺寸／間距：脫戰立刻換容器；戰鬥中改設定不報錯、脫戰才換（`/mcdm aura` 的待建 → 否）。改回原樣拿回池子裡那顆（建過次數不加）。
447. 條件不成立的切換：條上加一個自訂法術／某一格設留空位／勾可點擊／設溢出／開第二列尺寸 ⇒ 往前補灰掉、黃字原因對、畫面回固定格位
     （每格的持有框重新出現、補位收起來）；拿掉後恢復補位。逐法術小窗：條層不是往前補時「往前補」灰掉、灰字講要整條設。
448. `/mcdm aura` 的 setter 結果五個都是 ok；`SetFlowLayoutAnchorPoint`／`GrowthDirection` 的列舉值在正式服是不是 `AnchorUtil.FlowDirection`
     （讀不到時用的退路數字 Right＝1、Down＝−1）。容器是不是保護框（`IsProtected`）、補位持有框戰鬥中零寫入（`/mcdm aura` 的待補寫入 0）。
449. 出現／消失／層數增加音效在補位模式下照響（登記的法術跟固定格位時一樣）。
450. 光環剛建好時就在身上（例如登入時已有增益）：補位容器第一次顯示就排好；持有框 Hide→Show 補踢之後不會重複或缺格。
451. `/console taintLog 2` 一場首領戰零新條目；按鈕數量（每格 10 顆的預建批次）沒有造成明顯的記憶體上升（`/mcdm perf`）。

**圖示形狀與陰影（2026-10-10，H2）**

452. 三種形狀 × 暴雪核心／輔助／增益圖示 item：圖示、轉圈、邊框（襯底）跟著形狀；超出距離的暗影、GCD 閃光不露方角。
     遮罩物件建在暴雪 item 本身（跟圖示同一個框）：確認圖示真的被裁成形狀、`/console taintLog 2` 對暴雪 item 零新條目。
453. 自訂法術／物品／飾品欄／代畫格、固定格位的占位（暴雪增益與光環格）、設定頁預覽：三種形狀都對、預覽即時換。
454. 光環格（固定格位與引擎補位）、飾品欄增益、藥水／飾品冷卻格的增益疊層：按鈕的圖示、轉圈、襯底、陰影；改形狀後脫戰換容器、戰鬥中改不報錯。
455. 邊框粗細 1／2 在 UI 縮放 0.64 與 1.0 下：襯底一圈粗細均勻、跟圖示之間沒有露縫；粗細 0 時沒有邊框。
456. 陰影：四種透明度看起來對；陰影沒有被別的格蓋掉一半（相鄰格的陰影疊在一起是預期）；方形開陰影時邊框照舊。
457. 按鍵閃光、層數門檻發光、生效／觸發發光：圓形時（裝了 Masque）跟著圓；沒裝 Masque 時發光是方的（已知限制），按鍵閃光照樣是圓的。
458. 無損刷新的提醒色：圓角／圓的襯底換色、刷新結束換回原色。
459. 切回方形完全恢復原樣：遮罩拿掉、轉圈回方角、四條細邊回來、陰影消失；暴雪的圓角遮罩不會被裝回來（`/reload` 前後一樣）。
     來回切幾次後 `/mcdm debug` 沒有異常。
460. 圖示外觀選 Masque：形狀三列停用、說明換黃字；重載後畫面完全照皮（沒有我們的遮罩、襯底、陰影）。
461. 非正方形格子（例如 40×30）：圓角變橢圓角、圓變橢圓（確認能不能接受）。
462. `/mcdm release` 還給暴雪：暴雪 item 上沒留下我們的遮罩與襯底。
463. `/console taintLog 2` 一場首領戰零新條目。

**施放後提醒、倒數播報、音效的天賦條件（2026-10-10，H3）**

464. 施放後提醒：脫戰、戰鬥中、M+ 首領戰中照響（spellID 在這些情境是不是秘密值；`/mcdm debug` 的「略過秘密」次數）。
465. 覆寫法術：技能被天賦／觸發換成另一招時（例如換了圖示的那種），施放後提醒照樣對得上那一格。
466. 自訂法術：放在自訂群組上的自訂法術施放後照響；物品、光環格的小窗沒有這三列。
467. 同一格連續施放（充能技能連按兩次）：只響最後一次的那個時間點；延遲 0 的連按在 1.5 秒節流內只響一次（確認能不能接受）。
468. 倒數播報的節奏：3、2、1 每秒一聲、最後一聲在提醒前 1 秒；遊戲的語音速率調慢時數字會不會排隊延後。zhTW／zhCN 念「三、二、一」。
469. 讀取畫面（過圖、進副本）時排程中的提醒取消、不會過圖後才響；換專精、換設定檔也取消。
470. 只有某一格設了才聽施法事件：全部清掉後 `/mcdm debug` 顯示「沒在聽」。
471. 天賦條件：切天賦（同專精換天賦組合）後就緒／施放後／出現音效即時跟著變；不用 `/reload`。
472. 天賦條件套在光環格的出現／消失／層數增加音效：脫戰切天賦後引擎登記跟著加減（`/mcdm debug` 的光環格登記筆數）。
473. 天賦條件的 ID 框：輸入後顯示天賦名稱與圖示、查不到紅字；Shift 點天賦樹填得進來、不會吃掉平常 Shift 點進聊天的連結。
474. 被動天賦（沒有按鈕的那種）判斷正確（`IsPlayerSpell` 那一半）。

**錨到單位框與具名框（2026-10-10，H4）**

475. 錨在 MiliUI_UnitFrames 玩家框架下方：單位框在它自己的設定裡移動時條跟著動。
476. 錨在目標框架上：沒有目標（框被藏起來）時條的位置不跳、不消失；換目標、清目標時不閃。
477. 關掉 MiliUI_UnitFrames（`/reload`）後自動改錨暴雪的 `PlayerFrame`／`TargetFrame`／`FocusFrame`；再開回來改回本套組的。
478. 有另一套單位框插件提供 `ElvUF_Player` 等框時改錨它們；那套的單位框關掉時退到暴雪的。
479. 指定一個不存在的框名：輸入框紅字、不寫入；改用一個之後才建的框（晚載入的插件）：讀取畫面後自動錨上。
480. 解析不到時退回 fallback（第一次選外部目標時畫面上的位置），黃字出現；解析得到後黃字消失（重開設定頁）。
481. 戰鬥中換目標、專注目標不報錯；**條容器錨在 secure 單位框上戰鬥中仍可重排**（`/run print(MiliUICDM_Bar_essential:IsProtected())`
     在沒有光環格、沒勾可點擊的條上是 false——保護傳遞方向的實機確認）。
482. 兩條（例如資源條與施法條）都錨在玩家框架下方：照排開往外疊，不重疊。
483. 編輯模式：錨在外部框的條覆蓋層條名後有「!」記號，滑過的 tooltip 最下面寫「拖曳會解除跟隨「玩家框架」」，拖了脫離；方向鍵改偏移。
484. 指定一個錨在我們條上的框（例如別的插件的框錨在核心技能上）：不報錯、退回 fallback、「!」記號出現。
485. 面板（資源條、施法條、天空騎術獨立擺放）錨外部目標；接力中的天空騎術在資源條關掉時跟著資源條的外部目標。
486. `/console taintLog 2` 一場首領戰零新條目。

**資源條條件規則：秘密值時的背景色與數值文字色（2026-10-10）**

487. 增強薩漩渦（或怒氣／能量）設一條「≥ N 換填充色＋背景色＋數值文字色」：戰鬥中跨過門檻時三樣一起換、掉回去一起還原；
     規則只換填充色時，預設背景（填充色 × 0.25）跟著變；開了自訂底色時背景不跟。透明度規則戰鬥中照舊不生效（已知限制）。

**不顯示（只給其他插件讀取）（2026-10-10）**

488. 死騎的埋骨之所（骨盾）勾「不顯示」：畫面上沒有、同一條的其他格往前補上；讀骨盾層數的另一支插件照樣讀得到（它的語音照響）。
489. 停放中的 item 暴雪仍持續更新層數／持續時間（整個功能的前提）：`/mcdm debug` 那一行列出它，另一支插件的數字跟著戰鬥變。
490. 這一格設了出現／消失／層數增加音效：勾了不顯示之後照響（含戰鬥中）。
491. 取消勾選：格子回到原位（不必 `/reload`）；編輯模式進出時它也不冒出來。
492. 被核心技能拿去「以增益取代」的增益勾了不顯示：生效時核心那一格照放技能本身；取消勾選後恢復替換。
493. 預覽：那一格畫暗、左上角眼睛記號在預設 UI 縮放下認得出來，不跟右上角的範圍記號撞；逐法術小窗文字／外觀／發光／自訂文字分頁鈕停用。

**格子的滑鼠提示走預設錨點（2026-10-11）**

494. 裝 MiliUI_Tooltip、設「戰鬥中固定右下」：冷卻格（暴雪 item 與自訂法術／物品）的提示戰鬥中出現在右下錨點；脫戰照提示插件的設定。
     沒裝提示插件：提示出現在遊戲預設位置（畫面右下），跟暴雪原生冷卻管理器一樣（以前寫死在圖示右邊）。光環格的提示是引擎按鈕自己的，不在此列。

**充能技能的去飽和與分段資源條的分隔（2026-10-12）**

495. 懲戒騎（審判、憤怒之鎚點了兩層充能）：戰鬥中連用兩次把充能用完，圖示當場去飽和、整段回充都是灰的；回到 1 層那一刻恢復彩色。
     連打十幾輪都不出現「用完還是彩色」。核心技能格「增益持續中不顯示持續時間」開著（審判目標身上有減益）與關著都要試。
496. 同一招還有 1 層在回充：圖示不去飽和、只畫邊緣（跟暴雪原生一樣）；0 充能畫轉圈（戰鬥中也是，充能數是秘密值時改看旗標）。
     「冷卻中去飽和」關掉的格：用完充能也不灰。增益條（以增益取代）那一格不受影響。
496b. 奧法（閃光術兩層，2026-12-13）：滿的時候用掉一層，圖示保持彩色、只畫回充邊緣，完全不閃灰；緊接著用第二層，當場變灰、
     整段灰到回到 1 層那一刻才恢復。戰鬥中與脫戰都試；GCD 中放閃光術也試。有 GCD 的充能技能（秘法寶珠）照舊。
     **回歸**（拿掉了十月的重算）：懲戒騎兩層審判／憤怒之鎚連打十幾輪，不再出現「用完還是彩色」（495）。
     核心技能格開「增益持續中不顯示持續時間」的充能格、開「冷卻狀態」效果的格：用掉一層的那半秒不畫轉圈、不變暗。
496c. 自訂法術的閃光術：同 496b。`/mcdm shortcd` 開始錄 → 從滿的連放兩次、等回一層再放一次 → 再打一次，把除錯分頁全文貼回來
     （看充能資料與冷卻旗標是不是同一幀、暴雪格的旗標晚幾幀）。
497. 奧法：秘法齊射 25 格的列，資源條寬設 200／201／跟核心技能同寬各試一次：24 條分隔每條都是 1px、一樣粗，中間沒有特別粗的那條；
     格距 0 時每條邊也一樣粗；格距 2 以上頭一格不比別格明顯寬。氣旋武器／聖能等點數型與旋風斬／橫掃攻擊的層數列照舊。
     格距設 1／2／3：分隔是「1px 黑邊＋透出世界＋1px 黑邊」，跟上面秘法充能（點數型）同設定時一模一樣、不再是實心黑；
     層數沒滿時，填色經過的格距一樣透明（遮罩挖掉了），填色的尾端停在格子裡不會漏進格距。
     填充方向改「從右到左」：格距位置不變、填色從右邊亮起、格距照樣透明。旋風斬／橫掃攻擊／自訂層數格（Pips）同樣。
     `/mcdm debug`（或 `AB.lastError`）沒有遮罩相關的錯；萬一引擎不給掛遮罩，分隔退回暗底色（不是實心黑）。

**資源條的版面逐列另設（2026-10-12）**

498. 秘法齊射列的「設定」：版面節有高、「跟隨資源條的版面」、寬、列距、文字偏移、分段間距、填充方向、顯示數字；勾著時那五列蓋暗色遮罩、顯示資源條頁的全域值，
     改資源條頁的值它們跟著變。取消勾選、分段間距改 2：只有這一列的格距變、聖能／秘法充能照全域；資源條頁的分段間距再改，這一列不動；
     標籤右鍵重設後這一列又跟全域；重新勾上「跟隨」：全部回全域、自己存的值留著（再取消勾選時還在）。
499. 法力列（連續條）的設定沒有「分段間距」；征戰聖擊的沒有「填充方向」（它顏色節有自己的）；不印數字的列沒有「文字偏移」。
500. 寬：法力列設 120、其他列 0：法力列置中在其他列底下、左右各空一樣多（實體像素整數，邊不糊）；設 400（比資源條寬）：
     面板跟著變寬、其他列置中。列距設 -1：這一列跟上一列共用 1px 邊；第一列的列距改了沒有效果。
501. 文字偏移：資源條頁 Y 設 -2、法力列只改 X 為 3：法力列的數字 X 偏 3、Y 仍是 -2（兩格各自顯示 3 與 -2）；右鍵重設 X 後顯示 0 並回到全域。
     填充方向：只把連擊點數改「從右到左」：這一列從右亮起、其他列不變；層數列（橫掃攻擊）改從右到左時格距的遮罩位置也對（第 497 條）。

**錨定視窗（雙九宮格）與六種單位框（2026-10-12）**

498. 六個單位各選一次：MiliUI_UnitFrames 開著時接本套組的框；關掉 `/reload` 後接暴雪的 `PlayerFrame`／`TargetFrame`／`FocusFrame`／
     `PetFrame`／`TargetFrameToT`／`FocusFrameToT`；視窗灰字「目前接到」的家名與框名對得上（有 ElvUI、EllesmereUI 或 MSUF 的單位框時接它們；MSUF 六個單位都要試，框名是小寫 `MSUF_targettarget` 這種）。
499. 雙九宮格：`TOP→BOTTOM`、`BOTTOMLEFT→TOPRIGHT`、`CENTER→CENTER`、`LEFT→LEFT` 四組，遊戲裡條的位置跟視窗裡次九宮格的位置一致；
     結果灰字與主表單摘要列寫的點名對得上。
500. 兩條都選核心技能、同樣 `TOP→BOTTOM` 時照舊排開；一條改 `TOPLEFT→BOTTOMLEFT` 仍算下方、照舊排開；一條改 `CENTER→CENTER` 不排開、疊在中央。
501. 視窗開著時在編輯模式拖那條：視窗內容變成「自己的位置」、九宮格列消失；主表單摘要同步。
502. 視窗開著切專精／換設定檔／關設定視窗：視窗跟著關。
503. 九語系的「設定」按鈕與摘要一列在 128／148 標籤寬下不溢出（摘要太長截在按鈕前面）；視窗內兩行標題圖例在 deDE／ruRU 不換到第三行；
     視窗寬 460 時「跟著哪條走」下拉不超出右緣。
504. 右鍵「錨點」標籤重設 ⇒ 自訂群組回 `TOP`／`BOTTOM`、次九宮格跳回正下方；內建的條回它自己的預設（例如增益圖示回 `BOTTOM`／`TOP`）。
505. 資源條頁「自訂格子」分頁的「設定」鈕開得了視窗（`pips`），改值後自訂格子跟著動、那一頁的摘要同步。
506. 自訂圖示群組勾「跟著滑鼠游標」：摘要列蓋暗、「設定」鈕停用；這條的錨定視窗開著時當場收掉。
507. 次九宮格疊在主格上時（例如 `TOPLEFT→TOP`），被蓋住的主格從露出的那一角或格縫點得到。
508. 快捷鍵文字搬到「文字」分頁（DB v8，2026-10-12）：舊存檔裡「效果」沒跟隨、自己調過快捷鍵字級／錨點的條，升版後畫面不變，條頁「文字」節改成沒跟隨；主題頁與條頁的「文字」分頁都看得到「快捷鍵」那一節，「效果」分頁不再有。
509. 單一法術小窗內容超過螢幕高度（文字分頁、有增益持續時間的格）：標題與分頁鈕固定、下面用滾輪捲動，右緣出細線；切分頁回到頂端、改值不跳回頂端；下拉選單與顏色挑選不被捲動區裁掉。

**飾品欄的觸發發光（2026-10-12）**

510. 有使用效果＋觸發增益的飾品（自訂飾品欄）：觸發時格子亮觸發發光（`glow.proc` 的樣式與顏色）；增益掉了就熄。
511. 同一件飾品：按下使用效果、增益疊層蓋住冷卻格時再觸發 ⇒ 發光畫在增益疊層之上、按鍵文字與邊框之下，看得到。
512. 發光不擋滑鼠：觸發中滑過格子仍出現冷卻格（飾品）的提示、可點擊群組照樣點得到。
513. 換飾品：觸發發光跟著新飾品的觸發增益換（`/mcdm aura` 的「觸發疊層」增益 ID 換掉）；換成只有使用效果的飾品 ⇒ 不亮、面板出黃字「這件飾品沒有可追蹤的觸發效果。可以改用「自訂 ID」→「光環」…」，照著做的光環格會亮。
514. 戰鬥中換飾品：不報錯；脫戰後容器補建、新飾品觸發會亮。
515. 純被動飾品（沒有使用效果）：要先把「被動飾品不顯示」關掉才看得到格子；它的第 1 個增益（觸發）會亮、不會被當成使用效果扣掉。
516. 兩個觸發增益的飾品：兩個同時在身上 ⇒ 只有一圈發光（不是兩圈疊在一起）。
517. 同一件：先觸發的那個掉了、另一個還在 ⇒ 發光不熄（確認引擎會把剩下那個補進同一個 slot）。
518. 逐法術面板：飾品欄出「觸發發光」列＋灰字；自訂物品、暴雪自己畫的裝備欄格（沒代畫的那一輪）不出；逐法術關掉 ⇒ 不亮、固定格位不再因它被強制打開。
519. 暴雪沒給框、由米利代畫的裝備欄冷卻格：觸發一樣會亮；暴雪恢復給框後不亮（那條路沒有訊號，面板也不出這一列）。

**自訂項目的第四層「這個角色」（2026-10-12）**

520. 新增到角色層：自訂 ID（光環／法術／物品）、裝備欄位、飾品欄增益、常用預設（種族技能、防禦技能…）的「適用範圍」下拉都有「這個角色」（排在這個職業與這個專精之間），
     選了之後灰字是「這個角色的所有專精都看得到，其他角色看不到。」；加進去的格子右上角是單一人像記號（白），滑過提示寫「適用範圍：這個角色」。
521. 換角色（同一份設定檔、同職業）：前一隻加在角色層的格子看不到；`/mcdm debug` 不印它、也不算進「寬層這裡不列」。換回來還在、順序與覆寫都在。
522. 兩隻角色同設定檔，各自在角色層加同一個法術、各自調不同的發光／音效：互不影響；uid 不同（`/mcdm debug` 的 `p:` 編號不一樣）。
523. 搬範圍（逐法術面板）：職業 → 角色、戰隊 → 角色跳「只有這個角色會保留，其他角色看不到。」；角色 → 專精跳「…用這份設定檔的其他角色在這個專精也會看到。」；
     角色 → 職業／戰隊不問。搬完順序不跳、覆寫都在；按取消下拉回原本的範圍。
524. 刪除角色層的一筆（中鍵、「從這條移除」）跳「要移除嗎？這個角色的所有專精都會一起拿掉。」；確定後這隻角色的每個專精都沒了，別隻角色不受影響。
525. 角色層的法術沒學（換到沒那招的專精）自動不列；「未學會時不顯示」列出現、關掉之後改畫問號格。
526. 設定檔複製（設定檔頁「複製」）：新的一份切過去，角色層的格子照樣在；匯出字串再匯入成新的一份也在。舊版字串（沒有 `customChar`）匯入照舊。
527. 九語系的範圍下拉與確認窗：deDE／ruRU 的長句換行正確、不壓到按鈕。

**自訂列（計時條，`Modules/CustomBars.lua`，2026-10-13）**

528. 新增流程：資源條頁第三個分頁「自訂列」→「＋ 新增計時條」→ 三顆種類鈕滑過有說明 → 輸入法術 ID（Shift＋點法術書／天賦帶入）→ 重複、查無法術寫在彈窗灰字；加完卡片出現在清單，拖標題列排序、點標題列摺疊、刪除先問。
529. 排開：預設錨在資源條上方，有列時施法條自動排到自訂列外面（`/mcdm debug` 的「跟隨」寫「essential（貼 custombars）」）；沒有任何一列時面板收合、施法條貼回資源條；資源條關掉時自訂列貼核心技能、施法條貼自訂列；天空騎術獨立擺放時排在自訂列外面。施法條的設定沒有動過。
530. 自身增益：條隨剩餘時間往下縮、秒數低於門檻出一位小數、增益不在時「一直顯示」畫空條（暗底＋邊框＋圖示＋名字）、「只在生效時顯示」整列（含圖示與名字）跟著增益出現消失、佔位不跳。首領戰／M+ 裡照常。
531. 目標身上你的減益：換目標時條跟著換（`PLAYER_TARGET_CHANGED` → `UpdateAllAuras`）；別人上的同一個減益不算（`HARMFUL|PLAYER`）；**敵對目標上 `includeSpellIDs` 有沒有真的被套用**（身分閘的原始碼只講友方增益，套不上的話會變成「你在目標上的任何一個減益」都佔這一格——拿一個你會上兩種減益的目標驗）；沒有目標時空條。
532. 層數：增益疊兩層以上印層數、1 層與不會疊的增益不印字（層數不給格式器時引擎 0／1 層不印——**這是推論，沒實測過**；如果 1 層也印出「1」或印 0，就改成給 "%d" 格式器但只開給會疊層的列）。位置左／中／右。
533. 低時間文字變色：光環類走 `SetDurationText` 的 `textColor` 色彩曲線（光環格同一條路，已在用）；**冷卻類走 Cooldown 的 `SetCountdownFormatter` 格式字串包 `|c` 色碼**——同 `Core/Text.lua` 那條待驗證，冷卻倒數吃不吃色碼沒實測過，不吃的話冷卻列的變色要拿掉、設定頁那三列對冷卻列藏起來。
534. 法術冷卻：條隨冷卻往下縮、按其他技能（GCD）時條不閃一下（`ignoreGCD` 的物件＋`isOnGCD` 明文閘）；有充能的法術顯示下一次充能、充能全滿時空條；冷卻被重置（觸發）時條清空——**零長度物件能不能清空條身**沿用自訂長條那條待驗證（`/mcdm debug` 的「清空走 zero／value」）。
535. 冷卻好了音效：冷卻轉好那一刻響一次（秒數那顆 Cooldown 的 `OnCooldownDone`）；只按到 GCD 不響；充能法術每回一層響一次；冷卻被重置（清空）時不會誤響也不會響（預期不響，玩家要的話再說）。
536. 光環類的出現／消失音效：`AddAuraSound` 登記 unitToken＝player（增益）／**target（目標減益——引擎收不收 target 沒實測過）**；戰鬥中、副本裡改的設定脫戰／出副本才登記（設定頁灰字講明）。
537. 戰鬥中新增光環列：先畫空條、脫戰後容器建好；戰鬥中改設定零 ADDON_ACTION_BLOCKED（面板有光環列時是保護框，重排延到脫戰，`/mcdm debug` 的「戰鬥中，重排延到脫戰」）。冷卻列的值戰鬥中照常更新。
538. 外觀：寬 0 跟核心技能第一列同寬；材質、背景（材質／透明度／自訂底色）、填充透明度、邊框粗細與顏色、列距都跟資源條頁的設定；圖示左／右／無（圖示框色＝邊框色）；名字過長截成「…」不壓到秒數；反向填充往右縮；字型與描邊跟資源條。
539. 錨到下方（改錨核心技能下方等 TOP→BOTTOM 的組合）：第一列貼錨點、往下長；錨回上方往上長（錨定改了即時換方向）。編輯模式拖曳、覆蓋層條名「自訂列」、點擊層點了開資源條頁的「自訂列」分頁。
540. 設定頁九語系：卡片設定列的標籤（「時間快到時變色」「變色秒數」…）歐語換行不壓到控件；選種類彈窗三顆按鈕的長譯文（deDE／ruRU）放得下。
541. 自訂列的預覽框（資源條頁「自訂列」分頁上方、捲動區外面）：表單捲到底照樣看得到；列的順序與往上／往下長跟遊戲裡一致（錨到核心技能下方時反過來）；每一列的填色／材質／底色／邊框／圖示／字型大小與位置跟實際的條一致；任何一個選項改了、拖曳排序、新增／刪除、換專精、改資源條的寬／材質／邊框／列距，預覽立刻跟著變；各列倒數長度不同、不同步；切到職業資源分頁時框消失、表單貼回說明下方；沒有列時是一行灰字；關設定頁後不再跑 OnUpdate。
542. 自訂列的名字顯示時機（預設只在生效時）：一直顯示的光環列，光環不在時空條上沒有名字、光環出現時名字出現；冷卻列冷卻好了名字消失、按下去出現（只是 GCD 不出現）；選「一直顯示」時名字常駐。
543. 自訂格子的預覽框（「自訂格子」分頁上方）：列序由上往下跟遊戲一致；格數＝充能上限（天賦改了跟著變）／層數上限；格距、邊框、材質、填充方向、填充透明度、寬、各列高與顏色跟實際的格子一致；充能列用掉一格後下一格平滑長回來並印秒數（數字關掉時不印），層數列逐秒加層、文字照「條上顯示的數字」；「只在回充中／只在有光環時」在滿／0 層那段藏起來但位置保留；改任何設定立刻反映。

**資源列獨立擺放（`Modules/Resources.lua`、`Core/Bars.lua`、`Core/DB.lua`、`Options/AnchorWindow.lua`、`Options/Tab_Resources.lua`，2026-10-13）**

544. 懲戒：法力勾起來 →「錨定」→ 開「獨立擺放」→ 法力離開資源條、聖能／征戰聖擊往上補、不留空隙（間距不多一份）。
545. 開關關著時，錨定視窗下面全部變暗不能點（下拉、雙九宮格的格子、偏移）；打開立刻能改；關掉再開回到上次的位置。
546. 編輯模式拖曳拆出的法力（覆蓋層條名「法力」）：拖了就脫離錨定改存位置（跟其他面板同一套）；設定視窗開著時的點擊層也拖得動、點了開資源條頁。
547. 資源條設成「戰鬥中才顯示」：拆出的法力一起出現／消失（列的 parent 還是資源條，淡出由資源條容器帶）。
548. 防戰拆出無視苦痛 → 戰鬥中打開設定視窗切開關、拖動 → 不報錯（零 ADDON_ACTION_BLOCKED），脫戰後套用。
549. 熊德拆出鐵鬃 → 切貓形：鐵鬃容器不見、編輯模式也看不到它的選取框（`/mcdm debug` 的編輯模式段寫「（不在）」）；切回熊形回到原位。
550. 換專精、換設定檔、匯出再匯入：拆出狀態跟位置都在（detached 是所有專精共用）。
551. 天空騎術頁的四列：長相沒變、沒有多出錨定鈕。
552. 排開：拆出的列預設貼資源條上方（排名 1.1），自訂列與施法條排到它外面、不重疊；拆出的列收回（開關關、換到沒這一列的專精）時它們貼回資源條。
553. 全部拆走（例：只有一列又拆掉）：資源條容器剩 1px 高，錨在它身上的東西（核心技能上方那一疊）照樣畫得出來、位置不跳。
554. 九語系：錨定視窗「獨立擺放」下面那句灰字歐語換行正常；資源條頁每一列「設定」「錨定」兩顆鈕放得下（deDE「Verankerung」）。
555. 隱藏就緒閃光：主題「圖示」勾上後，核心／輔助技能冷卻結束前那一下白色翻頁閃光不再出現（充能技能回滿最後一層也不閃）；取消勾選、或把條搬到別的設定檔，閃光回來不必 /reload；增益圖示列的條頁沒有這一列。

**背景透明度改成絕對值、引擎列的暗底吃它（`Modules/AuraBar.lua` 的 `AB.RowDecor`、`Modules/Resources.lua` 的 `BgAlpha`，DB v9，2026-10-15）**

（556～558 使用者 2026-10-15 實機確認：1 實心、0 全透明、舊值變 0.6；559 戰鬥中那條未驗）

556. 舊存檔登入：資源條「背景透明度」從 1 變成 0.6（每種資源自己的值也 × 0.6），畫面上碎片／聖能這類點數型的空格深淺跟以前一樣；法力／怒氣這類連續條的底比以前稍淡（0.8 → 0.6）。匯入舊版匯出字串同樣換算。
557. 滑桿拉到 1：所有列的底都是實心（點數型空格、連續條、引擎列、自訂格子、自訂列、預覽框）；拉到 0 全透明只剩邊框；中間值深淺一致。條件規則的底色與征戰聖擊自己的底色只換顏色、alpha 照滑桿。
558. 惡魔術非戰鬥時把滑桿拉到 0：惡魔之核（0 層）跟碎片列一樣完全透明；拉回 0.6 兩列一樣深。旋風斬／橫掃攻擊／秘法齊射／冰凍、鐵鬃／黯黑力量／秘法靈魂／激怒、無視苦痛的空條同樣（以前這些列的底一直不透明、滑桿無效）。
559. 戰鬥中（打木樁疊層）拉滑桿：碎片與惡魔之核兩列同時變（`R.RecolorDeferred`）；改列高／格距／填色照舊脫戰才變。

**往前補關疊層、飾品增益提示（2026-10-15）**

559. 滑鼠提示：增益圖示列（暴雪的飾品增益格，增益不在身上時）滑過去是「飾品名＋每個增益一段（圖示／名字／增益 N／裝等說明）」，不是整顆飾品；
     自訂飾品欄增益有兩個以上的增益時全部列出；第一次滑過（法術資料沒載入）先只有標題、載完自動補齊；核心技能上的飾品冷卻格照舊是物品提示。
560. 藥水＋飾品冷卻的自訂群組：「增益不在時」選「隱藏，後面的往前補」選得到；選了之後飾品與藥水的增益持續時間、觸發發光都不見、格子真的往前補
     （戰鬥中藥水／飾品冷卻轉好或沒物品時也不會有 ADDON_ACTION_BLOCKED）；改回留空位疊層回來。逐法術面板那兩段停用＋黃字。
     更新前就存著預設值的條（沒選過）：疊層照舊、條照舊退成暗圖示（不能整批消失）。
561. 黃字說法：有疊層候選、還沒選往前補時出「選了往前補，…會關掉」，選了之後換「這條設了往前補，…不顯示」，列高跟著變、沒有空白；
     混排光環格的條點名光環格與解法；溢出來源條有光環格時點名來源條；九語系換行正常。
562. 寵物對戰：開打後資源條（法力條）、自訂格子、自訂列、施法條、下一招圖示全部消失；對戰結束（勝、負、逃跑三種）都回來、不閃兩次；
     對戰中 `/mcdm debug` 的顯示條件快照印「寵物對戰 true」。
563. 專注目標施法條（預設關，v12 把 10-15 那版存下的開翻回關）：設定頁打開後設專注目標、讓它讀條，條出現在玩家施法條正上方、寬度跟核心技能第一列一樣；不隱藏時空條在同一個位置；沒開時專注目標助手那條照常
564. 三態顏色：自己的斷法轉好時金、冷卻中橘、不可打斷的施法灰（戰鬥中三個都是秘密布林 ⇒ 顏色由引擎挑，Lua 不能驗、只能看畫面）；被打斷整條紅、右側印斷法者名字＋職業色，一秒後淡出
565. 重要法術：專注目標施放暴雪標為重要的法術時條外框跑像素線、名字前有黃色「!」；不重要的法術兩樣都不出現；換成「觸發發光」樣式時發光在圖示上
566. 專注目標換了／清掉：正在唱的新目標直接接上；清掉專注目標條消失；/reload 時專注目標正在唱也接得上
567. 錨定視窗把它改成施法條下方、核心技能上方、目標框架：別的東西跟著讓位（施法條下方 ⇒ 排到核心技能下方那一疊最外面）；關掉玩家施法條時它貼回資源條外面
568. 專注目標助手（MiliUI_Focus）同時裝著：冷卻管理器這條開著時只看到它、助手的「施法條」分頁有黃字說被接手；關掉後助手那條立刻回來（不用 /reload）；助手的唱法音效照常
569. 預覽鈕：十秒假施法帶「!」與發光，再按一次停；離開那一頁自動停；專注目標真的開唱時按預覽會印「關著或正在施法」
570. 施法者名字：條上印「怪名：法術名」（戰鬥中名字是秘密字串也印得出來、不報錯）；關掉開關只剩法術名；預覽印「專注目標：預覽施法」
571. 條尾斷法圖示：圖示在施法圖示的對邊、同大小；按下斷法後轉圈跑、圖示變暗，轉好變亮（戰鬥中 IsZero 是秘密布林 ⇒ 只能看畫面）；
     神聖牧師等沒斷法的專精不出現、條佔滿寬；術士換惡魔（有／沒有斧頭投擲）圖示跟著換或消失；「隱藏 GCD 轉圈」無關（餵的是 ignoreGCD 的物件）
572. 材質：全新安裝預設是套組自製的 MiliUI Satin（上緣一道高光、下半實色，跟玩家施法條的暴雪漸層看得出不同）；材質下拉有「MiliUI Satin」一項
     （單位框架等也登記同名，只出現一筆）；重開遊戲前（LSM 還不認得新檔）仍畫得出（解析不經 LSM）；昨天那版存下的「MiliUI TukTex」登入後自動換成 Satin
573. 觸發牌堆：四張卡片預設不勾；勾了「疊在冷卻格上」立刻在那個技能的格子上出現細條與角落小字；切「資源條列」立刻搬到資源條下方一列、數字一樣（不重算）
574. 暴風雨：打木樁花層，條往前走；觸發時 hit +1、白刻度出現、顏色綠→金→紅；翻完 100 張重洗、顏色回綠（`/mcdm deck` 看「觸發 tempest … 距花層 0ms 算進」）
575. 末日之風：昇華期間條不動；硬讀末日之風後 0.5 秒內的狼不算（探針寫「硬讀後略過」）；狼的訊號距花層 85～138ms
576. 風暴釋放：同一次花層連續兩個訊號只算一次（探針第二個寫「重複略過」）
577. /reload 後數字不變；首領戰開始與鑰石開始歸零（探針「歸零（首領戰開始）」）
578. 戰鬥中（首領戰／M+）`/mcdm deck`：觸發參數明文次數 > 0、沒有 Lua 錯誤；氣漩武器的層數是明文（「層數是秘密值」0 次）——秘密的話花層一律當 10、「花光又疊回」看不出來
579. 漂移：故意讓它漏算（鑰石中途 /reload 再打）⇒ 翻完那疊之後的下一疊變灰「?」、再下一次重洗回正常（觸發數對的話）
580. 寬 0 時列的面板跟核心技能第一列同寬；預設排在核心技能正下方、自訂格子與輔助技能在它下面；沒有列時收合、自訂列／施法條／自訂格子的排開不受影響
581. 編輯模式能拖 procdeck 面板（覆蓋層名字「觸發牌堆」）、錨定視窗的候選列得出「觸發牌堆」
582. 機率文字：滿牌末日之風印 4.9%、滿牌暴風雨印 19%（下一發花 10 層）

**坐騎特效按鈕（2026-10-16，獨立面板版）**

583. 任何坐騎（地面、一般飛行、天空騎術）一上去，核心技能那一疊的最下面出現「坐騎特效」鈕（100×20、職業色 1px 邊、白字）；按下去坐騎播特效（zhTW 客戶端也要通——token 是英文
     `MOUNTSPECIAL`；`C_ChatInfo.PerformEmote` 存在、從插件叫不會 ADDON_ACTION_FORBIDDEN）；下坐騎消失；上載具不出現。
583b. 效果：滑過字變全白＋底亮一層，移開回暗；按住字下沉一像素＋底變暗，放開回滑過狀態；按下去整顆閃白一下、光溢出邊框兩像素（約 0.35 秒），連按每次都閃、沒有冷卻。
584. 天空騎術：地面上鈕貼在天空騎術條正下方正中央（跟著天空騎術條，預設 (0,−6)）、藏起冷卻管理器時它照樣在；起飛消失、落地回來；下坐騎後回到核心技能下方。
     `isGliding` 在地面上是不是明文 false（戰鬥中呢）——秘密的話鈕不出現（`/mcdm debug` 的「滑翔」欄）。關掉「跟著天空騎術條」後天空騎術時留在自己的位置。
585. 設定頁「坐騎特效按鈕」：設定視窗開著時按鈕照常能滑過、能按（沒有點擊層蓋著，其他條照舊有）；關掉開關鈕立刻消失、其餘停用；改尺寸／字級／天空騎術條下方位移即時生效；編輯模式能拖（覆蓋層名字「坐騎特效按鈕」）、拖了就脫離核心技能的錨定、
     錨定視窗能把它錨到任何一條、磁吸正常；恢復預設後回到核心技能下方。核心技能有兩列以上時鈕在整塊圖示（含輔助技能那一疊）的最下面。
586. 戰鬥中：被打時上下坐騎鈕照切、按得下去、沒有 ADDON_ACTION_BLOCKED。10-16 上午那版的存檔（`skyriding.mountButton`）登入後搬到新面板、舊表清掉、天空騎術頁沒有那一節。

**提示讓給暴雪 item（2026-10-17）**

587. 首領戰／M+ 戰鬥中，增益圖示列的飾品增益（暴雪的格）在身上時滑過去：是光環本身（名字、剩餘時間），不是效果說明；增益不在時是飾品名＋增益說明。
     核心技能、增益長條同樣是暴雪自己的提示；整條用顯示條件藏起來（alpha 0）或冷卻狀態藏起來的格滑過去不冒提示；設定頁關掉「滑過顯示提示」後沒有任何提示；
     點擊照舊穿到底下、可點擊群組照舊；第一戰開 `/console taintLog 2`，滑過幾次後 taint.log 沒有 MiliUI_CooldownManager 的 SetUnitAuraByAuraInstanceID 紀錄。

**沸點的設定與回聲音效（2026-10-17）**

588. 鮮血死騎點開沸血術那一格：分頁列多一個「沸點」（排在音效後面）；冰霜／穢邪、別的格、別的職業都沒有。暴雪格與自訂的沸血術格都有。
589. 預設：回聲提示勾著、音效「無」、語音關。打木樁觸發沸點：倒數條照舊、不響。選一個音效後 3 秒到的那一刻響（接續時每一段走完都響一次）；
     換音效／選回「無」／勾語音（空白念「沸血術」、填字念那段字）即時生效；試聽兩顆都響；右鍵音效標籤回到「無」。
590. 取消勾選回聲提示：音效與語音兩列變暗不能點；觸發後沒有倒數條也不響；倒數途中取消，條立刻消失。右鍵三列標籤各自還原預設。
591. 把沸點天賦拿掉：「沸點」分頁底部多一列黃字「你沒有點『沸點』天賦…」；點回去黃字消失（重開面板）。音效總開關關掉時回聲不響。

**內建冷卻：薩滿自然守護者（2026-10-17）**

592. 戰鬥中 31616 是明文：`/mcdm timer` 的「觸發參數是明文：戰鬥中」有數字、秘密 0；首領戰與 M+ 各看一次。
593. 秒數：沒有自然和諧 45、元素加自然和諧 35、恢復加自然和諧 30。用碼表對一次，順便看第二次觸發的時間點對不對得上（就緒那一刻之後才可能再觸發）。
594. 進場、/reload 不會誤觸發（`/mcdm timer` 的進場抑制有記數但沒起算）；冷卻中 /reload 之後接著倒數；重開機後殘留的存檔被丟掉。
595. 首領戰開始時，遊戲會不會重置這段內建冷卻（如果會，要聽 ENCOUNTER_START 清掉）。
596. 放在增益長條上的長相（條身＋秒數、名字）；就緒音效、就緒發光、冷卻狀態效果（就緒時隱藏／冷卻中隱藏）都有作用；滑鼠提示是天賦說明。
597. 天賦點掉、換專精：職業層的格子消失（`hideUnknown` 預設）、專精層變問號；點回去恢復。挑選器沒點天賦時不列這一列。

**光環格：轉圈方向與層數發光（2026-10-18）**

598. 方形光環格剛拿到增益時圖示是亮的、暗色隨時間長滿（跟暴雪增益圖示列同方向）；圓環光環格不變（亮的那截＝剩餘時間）；Masque 皮與內建形狀的轉圈遮罩照舊。
599. 光環格的逐法術面板「發光」分頁有「層數發光」三列：勾選框後面是固定的「≥」字（沒有下拉）＋數字框＋色票、樣式下拉、灰字是光環格那句；勾了之後「增益期間發光」兩列變暗。
600. 蓄勢猛擊這類疊層增益設「≥ N」：層數不到 N 不亮、到 N 亮、掉回 N-1 熄；四種樣式都看一次（按鈕／觸發樣式畫 1.4 倍也在裁切框內）；N-1 層時發光區左緣不露一條邊（1px 餘裕）。
601. 首領戰／M+ 中（層數是秘密值）照樣亮熄；戰鬥中改門檻等脫戰才換容器（占位先頂著）；條預覽上開了層數發光的光環格照層數樣式常亮。

**長條的邊緣陰影（2026-10-19）**

602. 層級 − 1 的子框真的畫在鄰列底下：連擊點 5 格、符文 6 格、自訂計時條三列堆疊（列距 1）開陰影，鄰列的條身與圖示都壓在陰影上面、沒有一條被陰影蓋暗；不行就照「長條的邊緣陰影」的退路把 host 換成列的容器。
603. 八格朝向：角落沒有接縫、四條直邊都是貼著條身最濃（沒有反向）；有疑慮時跑 `shapes.py --debug` 換上八色除錯圖看一次（左紅、右綠、上藍、下黃、左上洋紅、右上青、左下橘、右下白）。
604. UI 縮放 0.64／0.71 下陰影粗細跟設定的像素數一致（截圖數像素），粗細 1 時沒有斷線或忽粗忽細。
605. 戰鬥中改陰影設定：資源條的條型／點數型列當場生效；引擎寫的列（無視苦痛、鐵鬃、層數型自訂格子）脫戰才補上，戰鬥中零 ADDON_ACTION_BLOCKED。
606. 增益長條 Masque 模式：陰影在皮外面、整個 item 一圈；換暴雪樣式陰影消失、換回來出現；`/mcdm release` 之後陰影跟著收掉。
607. 施法條圖示藏著（「顯示圖示」取消）時只有條身一圈；專注目標施法條的斷法圖示也有自己的一圈，沒有斷法技能時那圈不出現。
608. 天空騎術：速度條、旋轉急衝條整列一圈、活力／重新振作每格一圈、旋轉急衝圖示一圈；跟資源條頁的陰影開關連動。

**發光樣式「只變邊框顏色」（2026-10-19）**

609. 效果頁四組發光（觸發／就緒／充能滿／增益期間）與戰鬥助手的樣式下拉多一項「只變邊框顏色」；選了之後「線條數」變暗、「粗細」可拉；預覽圖示當場變成一圈純色邊、不會轉。
610. 觸發發光選它、粗細設成跟「圖示」頁的邊框粗細一樣（預設都是 1 時先把粗細從 2 拉到 1）：觸發時那一格的邊框整圈換成觸發顏色、沒有任何動畫，熄了露回原本的黑邊；UI 縮放 0.64／0.71 下粗細是整數像素、四角沒缺口。粗細 2～4 時那圈往圖示內側加厚。
611. 無損刷新同時成立：觸發期間蓋過無損刷新的邊框色，觸發熄了露出無損刷新色；快捷鍵文字、層數字、倒數字都還在那圈上面。
612. 光環格（自訂光環、增益疊層）的「增益期間發光」與層數發光選它：光環出現時四邊純色、沒有入場動畫；首領戰／M+ 中（秘密光環）照樣畫得出來。
613. 圓形圖示（Masque 圓皮、內建圓形）選它：跟像素一樣改畫該形狀的觸發（沒有圓形的純色邊）。

**資源條：復仇靈魂碎片列（2026-10-19）**

614. 復仇惡魔獵人登入、/reload、換專精回復仇、脫戰 0 顆碎片、戰鬥中：靈魂碎片列一直都在（不再隨碎片數時有時無），設定頁「這個專精要顯示哪些」永遠列著「靈魂碎片」；`/mcdm debug` 的 gateLog 寫「被動已學」。浩劫／噬魂者不列（噬魂者是自己的那列）。
615. 玩家之前用箭頭調過魔怒／生命值的順序（order 裡沒有靈魂碎片）：靈魂碎片回來之後排在調過的列後面（說明文字講的規則），再用箭頭移它一次會存進 order、/reload 後位置不變。

**戰鬥藥水代畫（2026-10-20）**

616. ~~增益長條上放著暴雪的「戰鬥藥水」格，喝**流光藥劑**：長條立刻出現、`/mcdm debug` 的「戰鬥藥水視窗」寫著那一瓶~~（2026-10-20 實機：重開遊戲後第一瓶，debug「流光藥劑(1295132) 剩 26.1／30 秒 代畫 1 格」，暴雪那格照舊 `法術=nil 生效=false` 停放）。換了跟上一瓶不同的藥水那一次還沒測。
617. 同一格放在增益圖示（或圖示型自訂群組）：喝下去出現類別圖示＋倒數轉圈，方向跟暴雪增益圖示一樣。
618. 暴雪那一格自己生效時（像原版最後那幾秒）換回暴雪的 item：畫面只有一格、沒有我們的代畫框疊在上面。
619. 增益在身上時死亡：代畫立刻收掉。
620. 光之潛能、魯莽藥水、狂暴放縱藥水的**施放事件帶的 spellID** 等於 `Presets.AURAS` 的增益 ID：喝下去代畫有出現（「開過」次數會漲）。
621. 狂熱藥水、誘人靈藥真的是戰鬥藥水類別（物品冷卻類別 4、跟其他戰鬥藥水共用冷卻）；不是的話把它們移進 `Presets.ITEM_NOT_COMBAT`。
622. 首領戰／M+ 中喝：施放事件的 spellID 是明文（`/mcdm debug` 的「秘密 spellID」次數不會跟著漲）、代畫照常出現；戰鬥中零 ADDON_ACTION_BLOCKED。
623. 增益長條「增益不在時：收合」：代畫格跟著出現／消失、其他格往前補。
624. 戰鬥藥水格放在增益圖示列、逐法術開「增益期間發光」：喝下去代畫圖示立刻亮、30 秒到熄；暴雪那格後段自己補上生效時沒有閃一下或疊兩層發光。
625. 戰鬥藥水格設了出現／消失音效（或語音）：喝下去響一次出現、30 秒到響一次消失；暴雪那格後段補上生效、結束時都不會多響一次。

**倒數的時間格式（2026-10-21）**

626. 分鐘格式：兩分鐘冷卻按下去，2:00～1:31 一直是「2m」（以前 1:59 起是「1m」）、接著 90、89…；沒有閃一下 91。中文客戶端的「分」字照客戶端（暴雪的冷卻倒數字串）。
627. 分:秒格式（預設；舊存檔登入後也是分:秒）：兩分鐘冷卻按下去印 2:00、1:59…1:00、59；三分鐘冷卻先印 3m、剩 2:00 起改印 2:00（沒有閃一下 2:01）；增益圖示、技能格倒增益那一段、光環格也一起換；低秒變色與小數照舊只在秒數段。條頁取消「跟隨全域」後只改字級，時間格式照主題的。
628. 一小時以上的冷卻或增益（例：爐石類物品放進自訂格子）：兩種格式都是 90 分以上印時，不出現「91m」。

**天賦沒點的法術留位置（2026-10-21）**

629. 治療武僧點朱鶴那套天賦開 `/mcdm` 核心技能頁：青龍那格在預覽上是灰的、排在暴雪面板裡的位置（跟暴雪設定面板看到的灰格同一格）；滑過提示寫「目前的天賦沒點…」；畫面上的真實條沒有青龍、也沒有空格。
630. 在朱鶴天賦底下把灰的青龍拖到最前面 → 換成青龍那套天賦：青龍出現在最前面（不是最後）、朱鶴那格變灰留在原位；再換回朱鶴：朱鶴在原位、青龍又變灰在最前面。來回切兩次位置都不跑。
631. 灰格中鍵移除：灰格從預覽消失、「＋」挑選器的被移除區有它（灰階）；點一下還原回原位。換到有它的天賦時不出現在畫面上（照舊是移除）。
632. 效果預覽列（冷卻中／觸發發光…）：第一格是灰格時演示跳到下一個學會的技能格。

**觸發牌堆只給增強薩（2026-10-22）**

633. 非增強薩（例：懲戒騎、元素薩）：任一條的錨定視窗「跟著哪條走」下拉沒有「觸發牌堆」；編輯模式沒有「觸發牌堆」覆蓋層；設定視窗開著時沒有它的點擊層；資源條頁沒有「觸發牌堆」分頁鈕。
634. 增強薩：以上四處都在（沒勾任何牌堆時面板收合、仍可當錨定目標）；增強 ↔ 元素來回換專精，錨定下拉的候選與編輯模式覆蓋層跟著出現／消失，別的條的排開不跳。

**征戰聖擊鏡射列：實戰換目標（2026-10-22，玩家回報「打木樁正常、實戰進戰鬥就不動」）**

635. 懲戒打一群怪、一直換目標：征戰聖擊列每一刀照常走、不卡在空條；`/mcdm cs` 的「換人」「被收回」有數字時，下一筆緊接著「找到 item」（不是隔 0.5 秒）。
636. 條真的不動的當下打 `/mcdm cs`，看是哪一段：手上沒有來源／來源可見但「暴雪逐幀 false、Pip false」（暴雪那條自己沒在跑）／來源值是秘密值而條不動（轉手被擋）。

**設定的示意「!」（2026-10-25，`Options/Specs.lua` 的 `Specs.DemoMark`／`DEMOS`）**

637. 主題頁：「隱藏 GCD 轉圈」「隱藏就緒閃光」（圖示節）、「隱藏減益類型邊框」（增益條）、回充那三個、效果分頁「邊框上色」「條也上色」、
     版面「增益不在時」下拉右邊各一個「!」；滑過彈出示意、移開就收；設定視窗開著直接按 Esc 關掉，彈窗跟著消失。
638. 示意內容：GCD 關閉那格每兩秒跑一次短轉圈；就緒閃光關閉那格冷卻結束前播跟快捷列一樣的翻頁閃光（開啟那格不播）；
     減益邊框關閉那格圖示外一圈紫框；Pandemic 最後三成邊框（長條：條身）換成設定的顏色，改顏色後重新滑過就是新色；
     增益不在時三欄中間那格每 2.5 秒消失，往前補＝第三格往前移、留空位＝空、暗圖示＝去飽和留在原位（長條類的條：三條直向堆、空長條）。
639. 逐法術小窗：「效果不在時變暗」勾選框右邊的「!」兩段輪流（有減益倒數／沒有 ⇒ 開啟那格變暗到冷卻狀態的透明度）；
     「增益不在時」下拉讓出位置、右邊「!」；長條類的條上演長條版。條頁那一節跟隨主題時「!」被遮罩蓋住滑不到。
640. 1440p／UI 縮放 0.64：示意格與彈窗的 1px 邊都在、不重疊；換語言（deDE 長字）說明字不互相疊、欄位跟著撐寬。

**設定的示意「!」第二批（2026-10-25）**

641. 主題頁 › 效果：「觸發發光 › 啟用」的「!」左格是暴雪自己的觸發發光（ActionButtonSpellAlertManager 畫在示意格上）、右格是主題的樣式；
     移開滑鼠兩個都熄（再滑過重亮，不疊兩層）。「發光持續」下拉右邊的「!」三格一個循環：剛重載那兩秒只有「就緒期間一直」亮；
     冷卻三秒都不亮；就緒後「幾秒」亮三秒就熄、另外兩個亮到用掉；底下一行字跟著段落換。
642. 條頁 › 長條：「充能分段」的「!」左條整條畫回充進度、右條三段（兩段滿、第三段從空跑到滿、兩條 1px 分隔線）；滿了停一秒再用掉一顆。
643. 逐法術小窗：「層數發光」色票右邊的「!」層數 0→5，到 3 亮生效發光的樣式；增益長條的「層數當填充」「層數刻度」的「!」
     左條照時間掉、右條照層數跳（／多四條刻度）；「以增益取代」下拉讓出位置、「!」左欄兩格（技能倒冷卻＋增益圖示列上的增益掛三秒）、
     右欄一格三秒內換成增益圖示與增益倒數再換回技能。
644. 資源條 › 符文設定：「符文上的數字」下拉右邊與「計入等待中的符文」的「!」六顆符文九秒循環；前者兩列（每顆秒數 vs 中間顆數），
     後者關＝第五、六顆輪到才開始填、開＝從頭慢慢填並印秒數。「折疊成 5 段」：左十格、右五格，第 6 層起前面的格子換溢出色。
645. 天空騎術 › 位置下拉右邊的「!」：三欄小版面圖每 2.5 秒在地面／天空騎術之間切，接力的那欄對應那排換成三條細的、獨立那欄多出第三處。
646. 下拉右邊的「!」不壓到下拉（標準寬 230；卡片裡的列照卡片寬）；資源設定小窗、天空騎術頁捲動時「!」跟著列走。
647. 按鍵鏡射 › ElvUI／Bartender4／Dominos 快捷列：按綁定鍵那格閃、放開就收；滑鼠點按鈕也閃；翻頁後閃的是現在那一頁的格；載具中主動作條變載具條時不閃；
     `/mcdm debug` 的「快捷列插件按鈕 N 顆」等於那個插件的按鈕數；原生快捷列（沒裝這類插件）行為跟以前一樣、滑鼠點不閃。

**永恆版（WoW Forever，遊戲型別 camelot；2026-11-02，`ns.IS_FOREVER`，正式服走的路一行都沒變）**

永恆沒有專精：`specIndex` 放主天賦樹（暴雪冷卻管理器的版面標籤、設定檔綁專精照它），`specID` 一律是職業層的固定 key
（負的 classID；`Core/Init.lua` 的 `ns.RefreshSpec`）。天空騎術、坐騎特效按鈕、戰鬥輔助（含下一招圖示）、戰鬥藥水視窗整個不啟動；
資源條照職業給 Vanilla 的資源（`Modules/Resources_Defs.lua` 的 `R.RawList`）。離線測試 `Tests/Forever_test.lua`。

648. `/mcdm debug` 的 specID 是負的 classID（戰士 -1、德魯伊 -11）；1～9 級（沒點天賦）設定頁不出現「先選專精」，排序／移除／逐法術設定存得住；
     點第一點天賦、重洗天賦、主天賦樹換手之後排好的不跳掉。
649. 暴雪冷卻管理器在永恆的分類集合有沒有東西、沒點天賦時有沒有（暴雪自己的版面標籤＝classID×10＋主天賦樹，沒點天賦時沒有標籤 ⇒
     順序退回類別集合）；雙天賦切換、點天賦後版面順序跟著暴雪面板換。
650. 設定檔綁專精：列出的是天賦樹名（`GetNumSpecializations` 在永恆回幾個）；雙天賦切換時照主天賦樹換設定檔（多聽 `TRAIT_CONFIG_UPDATED`）。
651. 資源條：戰士怒氣；盜賊能量＋連擊點；德魯伊人形法力、熊怒氣＋法力、貓能量＋連擊點＋法力；獵人、聖騎、牧師、薩滿、法師、術士法力
     （獵人在永恆是不是用法力）。連擊點走 `GetComboPoints("player", "target")`（`targetBound`，同暴雪 Camelot 版連擊點條與單位框架）：
     點數對不對、換目標（`PLAYER_TARGET_CHANGED`）與點數轉到新目標（`COMBO_TARGET_CHANGED`）時那一列有沒有馬上重畫。
652. 左欄沒有「戰鬥輔助」「天空騎術」「坐騎特效按鈕」；條頁的顯示條件沒有「天空騎術時隱藏」「家園中隱藏」；編輯模式與錨定候選沒有這三個面板；
     逐法術小窗沒有「複製到其他專精」。暴雪若在永恆開放戰鬥輔助（遊戲設定出現那一節），拿掉 `Core/Assist.lua` 的閘與三處頁面／面板閘。
653. 挑選器常用預設：「藥水與治療石」只列客戶端資料庫有的物品（應該只剩治療石）、開著不會一直重畫；團隊／個人增益只列資料庫有的法術。
654. 角色鍵（`DB.CharKey`：「名字 - 伺服器」）：`GetRealmName` 在永恆回什麼、同名不同姓的角色會不會共用設定檔綁定與角色層自訂項目
     （回空字串時「這個角色」範圍加不進去，`CharScopeKey` 退 nil）。

**無損刷新只留我們的提示（2026-12-18，NGA 玩家回報「關了 5 秒變色還是會變紅」：他關的是倒數數字的低秒變色，紅框是無損刷新）**

655. 暴雪自己的無損刷新紅框（`PandemicIcon`，沿邊框跑的黃色流光）在增益圖示、增益長條、核心／輔助（顯示光環時間的格）上都不見了；
     我們的邊框換色照常（血族之裔 10 秒、最後 3 秒變色）。主題「無損刷新 → 邊框換色」取消勾選後完全不變色。
656. 框池還原：一格出無損刷新後，暴雪把同一個紅框借給**別的**格時照樣熄（每次借到都重設）；`/mcdm release` 之後暴雪的紅框回來。
657. 圓環條：無損刷新期間整圈換成無損刷新色、出來換回填色（職業色或逐法術圓環顏色）；暴雪刷新轉圈時不會閃回原色；
     無損刷新中把條從圓環改回圖示：邊框接著換色、圓環色不殘留。
658. 邊框粗細 0（圖示條、米利樣式長條）：平常沒有邊框，無損刷新期間亮 1 像素的無損刷新色、出來收掉。
     已知不補：圖示形狀不是方形又把粗細調成 0、隱藏圖示的格——這兩種無損刷新期間沒有任何提示。

**發光「使用自訂顏色」（2026-12-18，玩家從 Ayije 換過來：「按鈕發光」找不到、觸發特別黃）**

觸發／就緒／充能滿／生效四種發光各多一個「使用自訂顏色」（`glow.<種類>.customColor`，預設開＝現狀）。關掉時 `Core/Glow.lua` 的
`PaintOn` 給函式庫 nil 顏色：快捷鍵閃光與觸發不去飽和、用暴雪的金色原圖（同 Ayije 沒勾自訂顏色），像素／自動施法是函式庫的預設黃，
只變邊框顏色退回這種發光的內建預設色。

659. 觸發發光選「快捷鍵閃光」、關掉「使用自訂顏色」：跟快捷列上的觸發閃光同一個金色，不是染過的亮黃；樣式選「觸發」關掉時同樣是暴雪原本的金色。
     設定頁的發光預覽、示意格（「!」）照著換；勾回來立刻換回顏色欄的色。
660. 條頁關掉「效果」的跟隨主題後只改一格（例如只關「使用自訂顏色」）：樣式、顏色、線條照主題的，不會掉成像素或內建預設色（`G.Cfg` 補回主題的格；
     修之前只改顏色也會讓樣式掉成像素）。
661. 生效發光關掉「使用自訂顏色」：層數發光沒挑顏色的跟著原色、在逐法術小窗挑了層數發光顏色的照那個色染。
662. 從 Ayije 匯入：對方發光型式是「按钮发光」、沒勾「使用自定义颜色」⇒ 我們的觸發發光是快捷鍵閃光＋原色。

**效能基準**

（尚未量測；E1、E2、E3 之後各一組，同一個角色同一個場景並列）
