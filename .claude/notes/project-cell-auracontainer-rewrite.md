---
name: project-cell-auracontainer-rewrite
description: Cell 光環指示器改走 12.1 AuraContainer（路線 A）的現況架構、設計規則、通則教訓與待辦
metadata: 
  node_type: memory
  type: project
  originSessionId: 47adb948-8bd2-4804-9bff-d58a154ecf7c
  modified: 2026-12-18T08:04:12.029Z
---

Cell 的光環指示器從舊的 spell-ID 比對（路線 B）改成 Blizzard AuraContainer（路線 A，見 [[wow-121-aura-containers]]），讓分類全走 Blizzard-side candidateFilters，照 DandersFrames v5 作法「一個都不少」。使用者 2026-08 選定路線 A。**已上線使用**（master，Cell r283-MiliUI）。

## 現況架構（2026-08-13 核對）

兩個檔案，TOC 順序固定（`Cell.toc` 裡相鄰兩行，行號會漂）：
- **`RaidFrames/AuraContainerCore.lua`**（`Cell.AuraContainerCore`，下稱 ACC）：共用層 —— capability probe（`IsSupported`/`Failure`，戰鬥中不 probe）、倒數 formatter（NumericRule 91/5401 三段，快取，規格見 [[wow-121-aura-containers]]）、flow layout、`BindDispelTexture`/`BindDispelText`/`GetDispelColorMap`（讀 `CellDB.debuffTypeColor`）、`ApplyFont`（包 `I.SetFont`）。
- **`RaidFrames/AuraDisplay.lua`**（`Cell.AuraDisplay`，下稱 AD）：容器工廠與 handle 生命週期 —— `BuildRecords(opts)`、`StyleButton`（initializeFrame）、`Create/SetUnit/SetOptions/SetNum/SetEnabled/Rebuild/Destroy`。全 pcall 包、戰鬥中延到 `PLAYER_REGEN_ENABLED`。

**已搬容器的指示器**：中央「重要減益」（原 Raid Debuffs，顯示名已改，key `raidDebuffs` 不動）、左下 debuff 排（`excludeSpellIDs = 黑名單`）、右下驅散 icon + 血條 highlight overlay（一個指示器兩個容器）、減傷（自身/來自他人）、allCooldowns、自訂 **icon/icons 型** buff 指示器（如 Healers）。

**效果型自訂指示器已走「效果槽」**（2026-08-27 起：color/border/rect/texture ＝ 一個 AddAuraSlot 撐滿錨點，效果建在槽按鈕上，presence 由引擎管；block/text 同法）。**仍走手動路**（secret 內容中會凍住）：glow、blocks、debuff 型的所有自訂指示器（友方減益禁止 spellID 過濾）、`crowdControls`。**bar／bars（進度條／進度條組）2026-10-15 起走容器路**，見下方「進度條」節。矩形的時間類效果見下方「矩形的三層時間效果」。

**驅動是泛型的**：按鈕上 `_containerIndicators` 註冊表（`I.RegisterContainerIndicator`），`UnitButton_UpdateAuras` 迭代呼叫 `SetContainerUnit`；`UpdateIndicators` 的即時推送對「任何有 `ConfigureContainer` 方法的指示器」生效；`CONTAINER_DEPENDENTS = {raidDebuffs = {"debuffs"}}` + `PushContainerConfig` 做跨指示器重推。生命週期：`I.RemoveIndicator`/`RemoveAllCustomIndicators` 呼叫 `I.UnregisterContainerIndicator`（Destroy + 移出註冊表），`Handle:Destroy` 有 `_destroyed` 旗標。

**舊 3-icon fallback 並存（使用者明確要保留）**：不支援（Classic）或建立失敗 → `container==nil`，全部 guard 退回舊路。容器啟用時 HandleDebuff 的「secret HARMFUL|RAID fallback（order=10000）」關掉（否則 secret 減益雙顯）；`I.GetDebuffOrder` 本身 secret-safe，所以 `_debuffs_raid` 只裝非 secret 的 curated 命中，顯示在舊 BorderIcon 上（舊/非 secret 副本內容仍有東西看）。顯示區塊：有 curated 命中 → 舊圖示；否則容器在就 `UpdateSize(0)`（清圖示但**不 Hide 錨**，容器住在裡面）。

## 記錄（record）設計

- `BuildRecords` 產生 boss+role / priority / cc / raid / dispel 五類 record（important-first 互斥：boss/role 與 priority 先認領、不做負向排除；底下 token record 用 `candidateFilters` 的 `false` 旗標減掉已認領的）。宣告順序 = 顯示優先權，群組間不去重，record 必須互斥。
- 五個類別開關存指示器 `["filters"]` 表（`bossRole/priority/crowdControl/raid/dispellable`，預設全開）。⚠ **「沒設定 = 開」必須在三處一致**：`ConfigureContainer` 的 `on()`、widget 的 `SetDBValue`、`BuildRecords` 的 `on()` —— 少一個，舊版面打開面板會顯示全關並在第一次點擊把全關寫回 DB。
- **驅散 mode**：`dispelByMe` true → `HARMFUL|RAID_PLAYER_DISPELLABLE`；false → `HARMFUL` + `candidateFilters.includeDispelTypes`（明確學派清單，**不可**用 processedAuraType —— 那個暗地看職業）。右下 icon 用 `AddDispelTypeTexture(tex, {style=Icon})` 讓暴雪盲render 學派 icon；自訂樣式（菱形等）因學派 secret 無法盲挑，要走 CustomAsset+map（未做）。
- **overlay mode**（血條 highlight）：`AddAuraSlot`、button `SetAllPoints`、tint 貼圖 `AddDispelTypeTexture(tex,{style=PreserveAsset})` 盲染。**漸層不能用 `SetGradient`**（跟暴雪 vertex-tint 打架），改用**自帶 alpha 漸層的貼圖** `Cell/Media/gradient.tga`（1×4、白 RGB、alpha 255→0、底部不透明往上淡出）—— 暴雪 tint RGB、貼圖 alpha 給漸層（DandersFrames 同法）。
- **buff mode**：12.1 的 spellID 過濾禁令**只針對友方減益，友方增益合法**，所以 Cell 現有清單直接當 `includeSpellIDs`。來源表同時用名稱與 ID 當鍵（trackByName），要 `NumericKeysOf()` 濾掉字串鍵。**空清單回 `{}` 不建 record** —— 否則裸 `HELPFUL` 顯示所有增益（這正是舊 bridge 的 bug）。trackByName 在容器路只精確比對 ID。buff 容器完全跳過 dispel 綁定。
- **施法者（castBy，自訂增益指示器，如 Healers）**：config 鍵 `castBy` 字串原樣送，`me`→`HELPFUL|PLAYER`、`others`→`HELPFUL|!PLAYER`（Platynator 出貨同寫法）、其他→`HELPFUL`；被拒退回裸 `HELPFUL`。兩者都算 source-relative，走同一個 UnitIsVisible 身分閘。2026-12-18 玩家回報「選其他人還是顯示我的」才補：原本只有 `onlyMine = (castBy=="me") or nil` ⇒ 其他人＝任何人，而且送 nil 被 SetOptions 的 pairs 跳過，從「我」切走後一直卡在只看我的到重載。⚠ 容器選項關掉一律送 false／字串，不送 nil（同 dispelBadge、durationColors、borderColor 那幾次）。未實機。
- **減益型自訂指示器沒有容器路，也做不出來**（`Custom.lua` 只對 `auraType == "buff"` 掛容器）：手動掃描在 `ShouldAurasBeSecret()`（首領戰／鑰石／競技場）整段不跑、個別秘密光環直接跳過。改走容器也沒用——隊友減益的 ID 過濾只對 NeverSecret 生效，玩家要追的首領減益正好都不是；`includeSpellIDs` 遇到身分禁令是全放還是全擋也沒驗過，全放就是所有首領減益都冒出來。2026-12-18 玩家回報自訂減益 1287976 Serrated Barb 沒反應（wago.tools 正式服 12.1.7.71535 的 SpellName 用 ID、用名字都查不到＝加密的副本首領法術）。使用者選**設定頁加警示**：`Widgets_IndicatorSettings.lua` 的 `SecretDebuffs`，清單 `SetDBValue` 第六個參數 `secrecyMode`（`"match"`＝減益型自訂指示器、`"exclude"`＝左下減益黑名單），`C_Secrets.GetSpellAuraSecrecy` 回 1／2 的 ID 標橘色、滑過與輸入 ID 時的提示多一行說明、清單下方一段橘字說明；API 不存在（永恆）就整個不開。四個語系 key `SECRET_DEBUFF_*`，十個語系都有。玩家該用的是「重要減益」「減益」「個人光環」。未實機（橘字段落的換行高度靠 `GetStringHeight`，寬度在 SetDBValue 當下讀，量不到就用 230）。
- **左下 debuffs 的 `excludeImportant`（預設開）**：讀 `raidDebuffs` 的五個 filter 勾，把中央宣告的類別從自己減掉（`|!CROWD_CONTROL`、`|!RAID`、`|!RAID_PLAYER_DISPELLABLE` + `cf{isBossOrRoleAura=false}`、`cf{isPriorityAura=false}` 疊成一個 record）。**失敗模式刻意設計成「多顯示」**（token 被拒逐級退回 `HARMFUL`；多顯示看得見、空白看不見）。⚠ 必擋組合：`dispellableByMe` + 排除可驅散 = `...|RAID_PLAYER_DISPELLABLE|!RAID_PLAYER_DISPELLABLE` 保證零匹配 —— 已寫死 dispellableByMe 勝出。⚠ 綁在 `raidDebuffs.enabled`：中央關掉就不扣，否則兩邊都不顯示。

## 重要減益的兩個持續時間選項（2026-09-22，d8ecc4cef，未在遊戲內驗證）

**起因**：RL 回報盤蛇祭壇 M 的幽暗炸彈（1286901，5 秒，治療要對著點刷）只在左下排，
恐慌凝視（1285911，7 天，八個人都有）卻佔中央。暴雪旗標漏標／錯標，spellID 過濾對隊友減益禁用，
唯一分得開的是持續時間（兩者都沒學派）。見 [[wow-121-aura-filter-vocabulary]] 的「旗標是暴雪逐法術手標的」。

- **短時效減益** `filters.short`／`shortSeconds`（預設 8）：record key `short`，
  `HARMFUL|!CROWD_CONTROL|!RAID|!RAID_PLAYER_DISPELLABLE` ＋ cf `{isBossOrRoleAura=false,
  isPriorityAura=false, isFromPlayerOrPlayerPet=false, maxDuration=N}`。**否定所有類別（不管啟用與否）**
  ＝「什麼旗標都沒有」；非玩家造成（EUI 的 Non-Player Auras，擋掉 PvP 敵方玩家的短減益）。
  宣告第一、`FIXED_BUDGET = {short = 1}` 固定一格，GroupBudget 的「第一組給滿」改算第一個**非固定**組
  （Build 用 `FlexCount(_groupKeys)+1`、SetNum 邊走邊數）。左下排扣不掉（沒有 minDuration）⇒ 兩處各顯示一次。
- **持續時間上限** `filters.limit`／`limitSeconds`（預設 60）：只給 bossrole／priority 兩個 record 加
  `maxDuration`。**控場與可驅散不受限**——午夜資料表裡可驅散且沒有持續時間的光環有 87 個（驅散掉才消失的設計很常見）。
  開啟時 Built-in 的 excludeImportant 對 bossRole／priority 送 false（不扣）：否則被上限踢出中央的長效減益
  左下也扣掉＝兩邊都消失。EUI 同一套取捨（布林類的認領允許重複）。
- ⚠ **兩個選項都是「沒設定＝關」**，跟五個分類的「沒設定＝開」相反。三處一致：Built-in ConfigureContainer
  （`== true`）、widget SetDBValue（`== true`）、BuildRecords（`opts.filterShort == true`）；
  Built-in 的 debuff 排讀 `rf.limit == true`。秒數沒設定讀 `Cell.defaults.importantDebuffSeconds`（Layout_Defaults.lua）。
  使用者 2026-09-22 決定短時效也預設關（原提案預設開）。
- 設定面板：第四列兩個勾（右欄 x=135）＋第五列兩個「最長秒數」滑桿（1–30、10–300 步進 5），勾掉時滑桿反灰。
  widget 高度 74→140。10 個語系都有翻譯。
- **待驗證**：maxDuration ＋ isFromPlayerOrPlayerPet=false 在首領戰秘密下真的把幽暗炸彈收進中央；
  上限開啟後恐慌凝視離開中央、仍在左下；固定一格不影響首領組 3 格；滑桿放開才重建。

## 首領技能驚嘆號（2026-09-22，未在遊戲內驗證）

使用者要「重要的首領技能在圖示角落標一個小驚嘆號，預覽也要看得到」。layout key `bossBadge`（重要減益），
設定面板 `checkbutton3:bossBadge`（排在分類勾選下面），10 語系＋enUS 都有 `bossBadge`／`bossBadgeTips`。

- **做法＝依 group 蓋章，不讀光環**：暴雪 AuraButton 沒有「依首領旗標顯示貼圖」的綁定（2026-09-22 翻過
  `Blizzard_CustomAuraButton.lua`，只有學派貼圖/文字、倒數、層數、圖示、法術名、pandemic）。所以 `bossrole`
  record 帶 `badge = true`，initFn 蓋 `button._adBadge`（跟 effColor 同招），StyleButton 畫。
  範圍＝`isBossOrRoleAura` 那一組（含職責減益）；**優先減益、左下減益排都沒有**（左下是單一 HARMFUL group，分不出來）。
- **畫法**（使用者定案：**黃色「!」包 1px 黑邊，不要底框**）：`ACC.StyleBossBadge(host, anchorTo, iconSize, scaleRef)`，
  四張色塊（bar／dot 各一張黑邊＋一張黃 1,0.82,0），兩個黑邊重疊讓 bar 與 dot 之間只隔 `gap` 的黑。
  尺寸表 `GLYPH` 是「22px 圖示上的實體像素」（inset 1、edge 1、寬 2、bar 高 6、gap 1），**每一項都乘 k = 圖示實體像素 / 22**
  再取整（各有下限）。px = GetPixelToUIUnitFactor / scaleRef 有效縮放。
  遊戲內畫在 `dfDurHolder`（base+6）的 ARTWORK 層＝在圖示／遮罩／時鐘掃描之上、倒數文字之下，不多建 frame；
  scaleRef 用 `handle.frame`（不從 AuraButton 讀任何東西）。
  ⚠ **不要給實體像素設上限**：第一版（金底方塊）限 10–16px，設定面板的預覽有「縮放大小」會把整顆按鈕放大，
  圖示變 80px 角標還是 16px，使用者以為實際就那麼小。任何以實體像素計的尺寸都要跟著縮放走。
- **預覽**：預覽按鈕的第 1 顆 BorderIcon（無學派紅框那顆）代表首領組，畫在它的 `textFrame`（同樣在掃描之上、
  數字之下），呼叫同一支 `ACC.StyleBossBadge`。`UpdateBossBadgePreview` 掛在四個觸發點：初始化迴圈、
  checkbutton bossBadge、raidDebuffFilters（首領／職責關掉就不畫）、size-border。不支援 AuraContainer 時不畫。
- **預設**：「沒設定＝關」三處一致（ConfigureContainer `== true`、checkbox 顯示 nil＝沒勾、預覽 `== true`），
  Revise 每次登入把 raidDebuffs 上**缺的** `bossBadge` 補成 true（只補 nil，不動玩家的 false）＝既有版面升級後就有。
  UnitButton 的 checkbutton 分派要走 no-op 分支（跟 excludeImportant 同一格），否則會蓋掉同指示器的 onlyShowTopGlow（通則 12）。
- bossBadge 是結構鍵（改了就重建），也在寄存 key 裡（TableSig(config)），所以蓋過章的按鈕不需要「拿掉」路徑。
  `/cab inspect` 的 record 行帶 ` [!]`。
- **待驗證**：副本裡首領減益真的出現「!」、非首領組沒有；預覽勾選與縮放即時跟著變。

### 可驅散加號（2026-09-22，同日，未在遊戲內驗證）

layout key `dispelBadge`（`checkbutton4`，預設開，Revise 同一段補 nil），右上角**白色「＋」包 1px 黑邊**
（使用者從 學派色＋／白＋／學派色方塊 三案裡選白＋：外框已經說了是哪個學派，符號只說「你能處理」）。

- **跟「!」不同，這個是逐顆光環判斷，不靠分組**：四塊色塊（橫／直各一塊黑邊＋一塊白）全部
  `AddDispelTypeTexture(style=PreserveAsset, customDispelColorMap)`，色表對**自己能驅的學派**給白／黑、
  **其他學派給 alpha 0**。⚠ 五個學派都要有條目——漏掉的學派會保留引擎自己的學派色（PreserveAsset 先上學派色、
  色表才覆寫），變成不能驅的減益上有彩色「＋」。沒學派的光環引擎本來就不顯示（showWithoutDispelType 沒開）。
  ⇒ 任何一組都會標，能驅的首領技能同時有「!」和「＋」。這招（色表 alpha 0 當「逐學派開關」）可以用在別處：
  暴雪沒有「玩家能不能驅」的按鈕選項，但學派＋自己的名單就等於那個判斷。
- 色塊**生出來就 Hide**：綁上之後 Shown 歸引擎管；萬一綁失敗，不會變成每顆圖示都掛著白「＋」。
- 學派集合（`ACC.GetMyDispelTypes()`，讀 Cell 的 `I.CanDispel`，右下驅散指示器同一份）放進容器 config
  （`dispelBadge = 集合 or false`，**不能送 nil**）→ 在 TableSig／寄存 key 裡、變了就重建（色表是綁定時複製進按鈕的）。
  Cell 原本沒有通知：在 `Indicator_DefaultSpells.lua` 補 `NotifyDispellable()`（簽章比對，變了才 `Cell.Fire("DispellableChanged")`），
  UnitButton 收到就 `PushContainerConfig("raidDebuffs")`，預覽也重畫。名單在登入後 1 秒才填好 ⇒ 登入時重要減益容器會多重建一次。
  AD 裡 `/cab test` 用的 `MyDispelTypes` 改成直接指向 `ACC.GetMyDispelTypes`。
- `AddDispelTexture`（ACC 內部）是所有學派貼圖共用的「第一次綁時清空列表」入口——環、只顯示學派圖示、加號都走它，
  否則誰先綁誰清的順序會把別人的綁定清掉。
- 預覽：`UpdateBadgePreview`（取代 UpdateBossBadgePreview）同時管兩個符號，「＋」看 `I.CanDispel(預覽圖示的學派)`
  ——預覽三顆是 無／詛咒／魔法，**不能驅散的專精預覽上就不會有「＋」**（遊戲內也不會有）。
- **待驗證**：能驅的學派才有「＋」、不能驅的完全透明；換專精後「＋」跟著換；登入後一秒那次重建沒有副作用。

## 進度條（bar）接上容器路（2026-10-15，未在遊戲內驗證）

**起因**：玩家 2026-10-08 回報自訂「進度條」型 buff 指示器脫戰正常、進戰鬥就不動——手動路的 `Bar_OnUpdate`
靠 start/duration 算值，秘密值下整條凍住。

- **做法＝引擎當時鐘、幾何畫剩餘段**（`AuraDisplay.lua` `BuildEffectBar`）：bar 進 `EFFECT_SLOT_STYLES`（單槽、
  位置與尺寸照 rect 走一般的 position/size）。槽按鈕上建 BackdropTemplate holder（底色 colors[5]、邊 colors[4]）＋
  內縮一個 StatusBar 交給 `SetDurationBar`，**用 block 陰影同一套配方**（預設方向＝已過時間＋`SetReverseFill(true)`，
  不傳 options），StatusBar 自己的貼圖是「已過的那段」、alpha 0 讓底色透出；**「剩餘段」是自己的貼圖，錨在近端邊與
  已過貼圖的近端邊之間**（`AnchorBarRemaining`：橫向 TOPLEFT→bar、BOTTOMRIGHT→tex 的 BOTTOMLEFT；直向 BOTTOMLEFT→bar、
  TOPRIGHT→tex 的 BOTTOMRIGHT）。引擎每幀移動貼圖、錨點跟著走，插件零讀取。
- **色帶**（剩餘 < N%／< N 秒）沿用 rect/block 的伴隨槽 `BuildBandSlot`，但 bar 的 band holder **錨到主槽的剩餘段**
  （`handle._barFill`，主槽在 `BuildEffectBar` 寫入）而不是整個框——所以只有剩餘段換色，跟手動路一樣。前提是主槽先於
  伴隨槽上樣式：record 順序 main→band_pct→band_sec，`AddAuraSlot` 同步建框、Restyle 照建立順序走；沒先建就 `Err` 記錄。
- 倒數數字與層數走 `BindDurStack(..., keepAnchor=true)`：**保留字型自己的錨點**（預設倒數 RIGHT、層數 LEFT），不像圖示
  強制置中。showDuration 的值只有 false/true/秒數（durationText 控件沒有百分比），formatter 照舊。
- **不支援「設置進度條最大值」**：引擎管 StatusBar 的 min/max（＝光環全長），固定刻度塞不進去。三處一致：
  設定頁 buff bar 不列 `maxValue`（debuff bar 照舊）、`Custom.lua` 對 buff bar 把 `SetMaxValue` 換成 no-op（預覽也不吃，
  預覽＝遊戲內）、容器路本來就沒讀。allowSmaller＋光環 ≤ 上限的情況本來就跟「照全長」一樣，只有光環比上限長才看得出差別。
- 方向改變：`orientation` 在 LAYOUT_KEYS，但單槽沒有 group ⇒ `ApplyLiveLayout` 回 false ⇒ 整組重建（色帶錨點跟著重來）。
  顏色（effectColors）是 cosmetic ⇒ restyle 重上色，不重建。發光改用 `glowSection`（引擎計時）。
- **待驗證**：戰鬥中條會動且顏色在門檻處切換；直向；數字靠右／層數靠左；底色半透明時已過段透出健康條；
  ReverseFill 在 value=0 那一瞬剩餘段是不是全滿（若貼圖被藏而 rect 殘留會閃一下）。
- **bars（進度條組）同日接上**（未在遊戲內驗證）：不是單槽，是 **flow 群組**——沿 border 的 per-spell 路
  （`effectSpellColors`，每個 spellID 一個 record `eff<id>`，`effColor` 蓋在按鈕 `_adEffColor`），每組 `maxFrameCount` 固定 1
  （`GroupBudget` 改收 cfg：`customStyle == "bars"` 時每組 1，不再「第一彈性組給滿 num」；over-cap 收成單組時照舊給 num）。
  record 順序照清單順序（`EffectSpellColors` 第二回傳 `effectSpellOrder`，設定頁承諾「優先度由上而下」；border 不送、照 key 排），
  同 id 重複去重。上限 `EFFECT_PER_SPELL_CAP` 改成表 `{ default = 8, bars = 10 }`（10＝手動路 `CreateAura_Bars` 的條數）。
  畫法共用 `BuildEffectBar`（`EFFECT_BUILDERS.bars`）：`multi` 分支填色＝按鈕的 `_adEffColor`、底＝顏色×0.2（`Bars_SetCooldown`
  配方）、邊黑；永遠橫向（`orientation` 是格線方向）；不寫 `handle._barFill`（沒有色帶）。倒數／層數走 `BindDurStack(keepAnchor)`。
  排版走 `GridOpts`（`Built-in.lua` 對 bars 也送 num／numPerLine／spacing／anchor），size {18,4}。**`num` 只是換行預算**：
  跨群組沒有總量 API，超過 num 的法術換行不消失。`Custom.lua`：`isEffectish`＋`isMulti` 含 bars、buff bars 的 `SetMaxValue` no-op；
  設定頁 buff bars 拿掉 `maxValue`、`glowSection` 引擎版（debuff bars 照舊）。

## 樣式規則（StyleButton）

- 只有一種 icon 幾何（使用者定案）：Cooldown 蓋滿整顆 → 圖示在內縮子框架 level+2 蓋住中間 → 只露外圈環。**顏色反轉是被迫的不是風格**：`SetSwipeColor` 只吃字面 RGB、AuraButton 不告訴我們學派，所以顏色必須在靜態環上、swipe（灰/黑 + `SetReverse(true)`）是吃掉它的那個。
- **動畫有四種，每個指示器各自選**（DB key `animationStyle`）：`border`（外框倒數：黑色掃描吃掉彩色外環，預設）、`clock`（半透明掃描蓋在圖示上）、`vertical`（黑色遮罩由上往下蓋住圖示，走 `SetDurationBar`，配方見 [[wow-121-aura-containers]]）、`none`。遮罩在 `base+3`（圖示 `base+2` 之上、秒數 `base+6` 之下），**只蓋圖示不蓋外環**，驅散色才讀得到。`animationStyle` 不在 COSMETIC/LAYOUT_KEYS 裡 ⇒ 改它會重建，這是必要的（bind 只在 `initializeFrame` 有效），park 簽章含 `TableSig(config)` 所以兩種樣式不會互相領錯。舊版面由 Revise 冪等補寫（`showAnimation == false → none`，其餘 `clock`），升級不會改變任何人現有的畫面。
- **環色三段規則**：有學派 → `CellDB.debuffTypeColor` 使用者調色盤；無學派且 HARMFUL → `debuffTypeColor["none"]`（Cell 可調項，預設 0.8/0/0）；無學派且 HELPFUL → 綠 `{0, 0.55, 0.15}`（刻意調暗，太亮會在小圖示上蓋過圖示本身）。`cfg.borderColor` 可覆寫後兩者。`ACC.GetNoDispelColor()` 回傳**共用表**，呼叫端只可讀不可留存。
- ⚠ **兩層絕不能同色**：暴雪學派上色是 vertex colour，紅 tint 疊深綠底會相乘成近黑。職責分離 —— `dfBG`（BACKGROUND）自家 fallback 色恆亮；`dfDispelBorder`（BORDER）**純白**交給暴雪 tint、只在有學派時顯示。
- 字體：依 `cfg.stackFont`/`cfg.durationFont` 套 Cell 字體表，倒數強制置中（對齊暴雪 `ApplyCountdownFont`，所以倒數字體選項沒有偏移欄位）。容器支援非正方形 `size`/`sizeH`（減傷 12×20）。
- tooltip/滑鼠（2026-12-13 接上，**未實機**）：點擊永遠關；`cfg.tooltip == true` 時 `SetMouseMotionEnabled(true)`＋`SetTooltipAnchorPoint(AD.TOOLTIP_ANCHOR, 0, 0)`＋`SetHideTooltipInCombat(false)`，提示由暴雪的 `AuraButtonTooltip` 自己畫（秘密值下也有效）。`tooltip` 是 COSMETIC_KEYS（只重套樣式、不重建），`AD.Create` 預設成 false（不然第一次 `SetOptions` 的 nil→false 會被當成變動）。目前只有減益、重要減益兩個指示器帶（`t.showTooltip`，正式服設定頁兩顆勾選框，說明文字 `showTooltipTips`）。不要補 `SetPropagateMouseMotion`，理由見 [[wow-121-aura-containers]] 的「AuraButton 的提示」。離線測試（暫存區，沒進 repo）：用萬用替身載入整支 AuraDisplay.lua、從 `AD._TraceProbe` 拿真正的 StyleButton 驗。

## 外框顏色選項與圖示格線（2026-09-17，玩家回報 R299，未在遊戲內驗證）

**回報兩點**：自訂 icons 增益指示器「每行數量」「間距」在框上沒作用（預覽正常）；想把依類型上色的外框改回黑框。

- **格線**：`ConfigureContainer` 以前只傳 `num`，換行預算用 num、間距寫死 2。現在 `GridOpts`（Built-in.lua）送
  `numPerLine`／`spacingX`／`spacingY`／`anchor`（=position[1]），全進 `LAYOUT_KEYS`（就地重排不重建）。
  `spacing` 是螢幕軸 {X,Y}，直排時主軸用 Y（`AuraDisplay.lua` 的 `Spacing()`）。暴雪 layout 驗證只要求數字，負間距合法。
  自訂 icons 與首次建立的 Healers 預設間距從 {0,0} 改成 {2,2}（＝以前容器寫死的 2）。既有存檔走一次性旗標
  `miliuiIconsSpacingDefault`（Revise.lua 最後）：只改 `type=="icons"`、`auraType=="buff"`、spacing 剛好 {0,0} 的 → {2,2}。
  減益型不動（從沒走容器，0 一直是真的 0）；之後匯入的舊版面不會被改（旗標已設）。
  **換行方向照預覽規則**（`Icons_SetOrientation`）：橫排錨 `BOTTOM*` 往上、直排錨 `*RIGHT` 往左，容器改用**角**釘在錨框同一角。
  錨框一顆圖示大，所以單行時角釘＝原本的邊釘，只有換行的排會動。沒給 anchor（重要減益、驅散）維持舊行為。
  只給圖示型（custom icon/icons、內建冷卻、左下減益），效果型不給——text 的元素 22 與錨框 20 不等大，角釘會位移 1px。
- **外框顏色**：layout key `borderColor = {"type"|"custom", {r,g,b,a}}`，沒設＝type。`RingOpts` 拆兩半：
  `fixedRing`（結構性→重建，因為不綁 `dfDispelBorder` 是 initializeFrame 才能決定的事）＋`borderColor`（外觀→restyle，拖色盤便宜）。
  ⚠ 兩個都要送 `false` 不能送 nil，否則切回 type 時舊值留在 config。舊元件（BorderIcon/BarIcon/Icons/Cooldowns 群組）加 `SetBorderColor`，
  顏色在 `SetCooldown` 上；預覽的綠環覆寫遇到 `fixedBorderColor` 跳過。
- **外框倒數反灰**（使用者選的做法 b）：固定色最亮分量 < 0.25（`I.IsBorderCountdownUsable`）→ 動畫下拉的「外框倒數」disabled；
  若當下正選著它，面板自動改成「陰影下落」並寫回 DB。渲染端不做保護（匯入的暗色＋外框倒數組合只是看不到動畫）。
- 色盤拖曳：設定 handler 以 layout+指示器為 key 做 0.2 秒 debounce 再 Fire（每個 Fire 會 restyle 全部按鈕的容器）。
- **通則 18：寄存 key 在 build 時取，restyle 之後要重算**。key 含 `TableSig(config)`，外觀鍵（字型、環色）走 restyle 不重建，
  不重算的話容器會以「舊樣式」被寄存、再交給要舊樣式的 handle。修法：Build 存 `_parkRecords`，`Restyle` 成功跑完重算 `_parkKey`。
- **待驗證**：每行 2 顆真的換行、錨在底部的排往上長、負間距、custom 色即時換色（非副本 restyle／副本內重建）、切回 type 恢復學派色、
  反灰與自動改陰影下落、預覽即時更新。

## 選項套用路徑（追過整條）

Cell slider **只在 `OnMouseUp` 才呼叫 `afterValueChangedFn`**（`Widgets/Widgets.lua`），放開才 Fire `UpdateIndicators` → 泛型推送 `ConfigureContainer(t)` → `SetOptions`，同幀生效。分流：size/border/spacing/orientation → `SetAuraGroupLayout` + restyle；num → `SetAuraGroupMaxFrameCount`；字體/顏色 → 只 `Restyle()`（COSMETIC_KEYS）；filter 勾/法術清單/showDuration 等 → structural 重建。改非當前佈局 → `UpdateIndicators` 直接 return，切過去才生效。表格值用 `TableSig()` 比內容。

## 通則教訓（踩過的雷，跨插件通用）

1. **⚠⚠ `ipairs` 迴圈裡呼叫的東西若可能 append 同一張表 = 無窮迴圈客戶端卡死**。`Restyle` 迭代 `handle.buttons`，`StyleButton` 結尾 `tinsert(handle.buttons, ...)` —— index 與長度同步 +1 永遠碰不到 nil。修法：append 移到唯一會有新按鈕的 `Build` initFn，迭代用取定長度的數字 for。
2. **⚠⚠ 「外部會原地改」的表不能存參照當 old value**。Cell 字體 widget 原地改 `indicatorTable["font"][index]` 再用同一張表 Fire → `self.config[k]` 存的參照跟新值是同一個物件，永遠測不出變化；反過來 `spellIDs` 每次重建新表，參照比會「永遠都變了」。唯一同時成立的解法：**存 signature 快照**（`self._sigs[k] = TableSig(v)`），純量才可直接比。
3. **⚠ 錨 AuraContainer 前先確認錨點框架有真實 rect**。`IsVisible()=true` 不代表矩形可解析；Cell 那類「依 iconsShown 才 `_SetSize`」的指示器框架 rect-less，`SetAllPoints` 上去就是「診斷全綠但什麼都不畫」。修法：容器直接錨到單位按鈕，不碰指示器幾何。
4. **⚠ `SetEnabled(true)` 只在容器 `IsVisible()` 時才註冊光環事件**。按鈕還沒顯示就 build+enable → 永遠沒註冊 → 空。解法 `ReassertEnable()`：可見時重跑 SetEnabled + `Hide();Show()` kick（`_enabledWhileVisible` 只跑一次），掛在 `SetContainerUnit` 與 parent `OnShow`。
5. **⚠ `HookScript` 無法解除**，會被重建的物件不能在自己身上掛 parent 的 hook —— 自訂指示器每次套版面都重建，原本 `AttachBuffContainer` 尾端的 `parent:HookScript("OnShow")` 每套用一次就多疊一個死閉包。修法：hook 每顆按鈕只掛一次（旗標），走註冊表不捕捉單一 indicator。
6. **⚠ dispatch 順序**：泛型推送必須放在 `UpdateIndicators` 的 setting dispatch **之後** —— `setting=="create"` 在 dispatch 內部才建指示器，推送先跑會撲空，容器停在預設值上（Healers 整排不見的真因；「reload 就好了」是因為 reload 走 `HandleIndicators` 另一條路）。壞掉指紋：`/cab inspect` 顯示 `size=預設值、spellIDs=0、無 record 行` 三個一起出現 = ConfigureContainer 從沒跑過。
7. **⚠ 「等 regen」不等於「等 secret 解除」**：12.1 auras 在整個副本/encounter 期間都 secret，不只戰鬥中。副本裡站著改設定若走「等 PLAYER_REGEN_ENABLED」會永遠等不到。**重建（Rebuild）是合法的**（全新按鈕從 initializeFrame 上樣式），只有「對既有 AuraButton 動樣式」被 forbidden 擋 —— 戰鬥中才設 pending，secret 非戰鬥直接 Rebuild。而且戰鬥中 return 一定要設 pending，否則那次變更直接消失。
8. **⚠ filter 字串被拒 = 靜默全空**：一定要有逐級 fallback（refinement 被拒退回 `HARMFUL`/`HELPFUL`，絕不整排放棄）與診斷出口（`AD.rejectedFilters`）。**印 filter 字串一律 `gsub("|", "||")`**，否則 `|R` 被當色碼吃掉，`HARMFUL|RAID` 印成 `HARMFULAID` 看起來像壞掉。
9. **⚠ 全量更新也要 bail**：`CanDiffAuraPayload` 只擋增量（`updateInfo ~= nil`），`UnitButton_UpdateAll` 的全量掃描（`updateInfo == nil`）會漏到 `GetAuraSlots` 炸掉。正解 `if C_Secrets.ShouldAurasBeSecret() then return end`（與「何時會 error」完全對齊，且保留舊 cache，不像 pcall 包已 wipe 而閃掉）。
10. **⚠ 改走容器後把舊池歸零的地方，回頭檢查誰拿那些數字做除法/迴圈上界**。`I.DiscardFallbackIcons` 設 `maxNum=0` → `numPerLine` 被 `min()` 夾成 0 → `Icons_UpdateSize` 的行數除法除以零（2026-08-12 修，`Indicators/Base.lua` 加 `numPerLine <= 0 then return`）。
11. `UpdateIndicators(layout, ...)` 的 `layout` 是**佈局名稱字串**不是表，要用 `Cell.vars.currentLayoutTable`。
12. ⚠ `indicatorBooleans` 以指示器為鍵不是以設定為鍵 —— 同一指示器的第二個 checkbox 會蓋掉第一個的值，新增 checkbox 要加明確分支擋 fallthrough。
13. **會覆寫使用者調好值的 Revise 遷移必須有版本閘**（`dbRevision < N`，TOC `## Version` 一起 bump），否則每次登入都蓋回去；冪等判斷才可以無閘。已用的閘：r281（重要減益 filters/尺寸）、r282（excludeImportant）。
14. **⚠⚠ 身分閘 fail-open**（2026-08-13 修，見 [[wow-121-identity-gate-failopen]]）：`includeSpellIDs` 在 `UnitCanAssist` 失敗時被整組跳過 → 白名單列顯示全部增益，且 assist 回來後引擎不會重讀（只有 `/reload` 有效）。Cell 的解法在 `AuraDisplay.lua`：`RecordVulnerableToIdentityGate`/`RecordSourceRelative` 推導旗標 → `ApplyIdentityGate`（assist false→true 邊緣才踢）→ `GateRefresh`（OOC `Hide();Show()`、戰鬥中標記 + regen 補踢），事件監看含過場動畫 latch，手動解卡 `/cab gate`。
15. AuraButton 在 secret 時**整顆 forbidden、什麼都讀不到**（IsShown/幾何一 branch 就炸），「有沒有真的畫出光環」只能靠肉眼 —— 診斷工具能證明機制全綠，不能證明畫面正確。
16. **⚠⚠ 換單位絕不能重建容器**（2026-08-17 修，r291）。`Handle:SetUnit` 原本直接 `Rebuild()`。團隊框是 SecureGroupHeader，有人進出 → header 重排 → 一大批按鈕換 unit token → 每顆按鈕上**每一個**容器整組拆掉重建（host + AuraContainer + 一批 AuraButton，每顆再帶 Cooldown 與 holder），同一幀、戰鬥外、無節流。**而且暴雪 frame 刪不掉**：`Build` 的拆除只是 `Hide()` + `SetParent(nil)`，所以每次進出隊伍都永久洩漏一批 frame，只有 `/reload` 收得回 —— 這就是玩家回報的「愈打愈卡」。正解是**重新指向活的容器**：group 拓樸與單位無關（`BuildRecords` 只讀 config），所以 `container:SetUnit(newUnit)` + bounce 就夠了。本機兩個實跑範例：`MiliUI_UnitFrames/Elements/Auras.lua`（換載具）、`Platynator/Display/Auras/AurasNext.lua`（名牌回收）。順序：清 `_gateAssist`/`_gateVisible` → `ApplyIdentityGate()`（先定可見性，彈一個被隱藏的框等於沒彈）→ 清 `_enabledWhileVisible` → `ReassertEnable()`，它沒跑才補 `GateRefresh()`（戰鬥中標記、regen 補彈）。計數看 `/cab stats`：**discards 就是洩漏數**，進出隊伍時只有 repoints 該漲。
17. **重建剩下的那些改成「寄存」而不是丟棄**（2026-08-21，比對 NeeRgY r277.9.7.8 的
    park/reuse 之後自己實作）。第 16 點解掉換單位那條之後，剩下的重建都是**版面自動切換**
    ——進副本／進團隊各切一次，一次就是「每顆按鈕上每一個容器」全部重來，而 frame 刪不掉。
    現在 `Build` 的拆除走 `ParkOrDiscard(handle)`：把 host（容器、按鈕、group keys 都掛在
    上面）藏進一個隱藏 holder，用**建置簽章**當 key 存起來；下一次要求同一把 key 的 build
    直接領回。副本↔團隊↔野外來回只付一組容器的錢。
    * ⚠⚠ **簽章必須包含「樣式」，不只是拓樸。** 既有 AuraButton 只能在 `initializeFrame`
      裡上樣式——auras 一旦 secret，`Restyle` 根本碰不了（第 7 點），而那正是「版面剛切換」
      的當下。所以容器只會交給「本來就會把按鈕 style 成一模一樣」的 handle。key = records
      （key/filter/cf）＋ `TableSig(config)` ＋ 調色盤（`CellDB.debuffTypeColor`，
      `StyleButton` 是直接讀它的，不在 config 裡）＋ `_testMinimal`。可以事後設的
      （unit、frameLevel、layout、maxFrameCount）刻意不進 key。
    * ⚠ **`initializeFrame` 的閉包不能捕捉 `handle`。** 暴雪把它留在 group 裡跟容器同壽，
      領回時擁有者已經換人了 —— 改成 `host._adOwner` 每次呼叫再解析，放手時設 nil。
    * ⚠ 領回之後**一定要彈**（`ReassertEnable` → 沒跑就 `GateRefresh`）：已經 parse 過的
      容器不會因為 `SetUnit` 換了就重讀，否則整排顯示上一個單位的光環（同第 16 點的坑）。
    * ⚠ Lua 陷阱：`local overlay` 宣告在讀取點**下面**時，上面那個 `overlay` 會靜默解析成
      **全域 nil**，不會報錯——差點讓每個 overlay 容器都被當成 flow 存進 key。
    * 出事時的退路：`/run Cell.AuraDisplay.PARK_ENABLED=false` ＋ `/reload` 就回到舊行為。
      `/cab stats` 多了寄存/取回/寄存中，**第二次切回同一個版面該是 reuses 漲、builds 不漲**。

## 預覽（設定面板）與遊戲內必須長一樣

**預覽按鈕不建容器**（`IsPreviewButton` 在每個 attach 點擋掉），它保留舊的 icon 池 ——
**在預覽按鈕上那個池就是預覽**。所以「預覽」＝ `Indicators/Base.lua` 的 BorderIcon／BarIcon，
「遊戲內」＝ `AuraDisplay.StyleButton`，**兩份程式碼畫同一件事**，很容易漂掉。
2026-08-24 一次修掉四個已經漂掉的：

1. **`BorderIcon.ShowAnimation` 本來是 `function() end`** —— 動畫選項在預覽完全沒作用。
2. **`BorderIcon_SetCooldown` 畫「彩色掃描 ＋ 藏起來的外框」**，跟同檔案的
   `SetCooldownFromAura`、跟 `StyleButton` 剛好相反（那兩個是「彩色外框被黑色掃描吃掉」）。
   已統一成後者 —— 順帶把仍走舊路的**群體控制**外觀也一起統一了。
3. **無學派減益**：預覽用 `""` 查 `GetDebuffTypeColor` → 純黑；遊戲內是調色盤的 `"none"`
   （預設暗紅，`ACC.GetNoDispelColor`）。預覽改用 `"none"` 當 key。
4. **增益冷卻的預覽外框在綠／黃之間交替**（`_isPreviewPlayerCast`，暗示「我放的／別人放的」）。
   12.1 來源是秘密值，容器一律 `BUFF_GREEN {0,0.55,0.15}` —— 預覽等於在承諾一個不存在的區別。已移除。

**還沒對齊的一項**：自訂 `icon`/`icons` 指示器的預覽用的是 **BarIcon**（圖示外一圈 1px 彩色底、
掃描蓋在圖示上），遊戲內是容器的環形。`vertical` 樣式下兩者幾乎一樣，`clock` 下看得出差別。
要對齊就得讓 BarIcon 也有內縮 iconFrame —— 但那個 widget 同時被 QuickAssist／missingBuffs 用，
**改了會讓 QuickAssist 的垂直遮罩跑到圖示底下（＝看不見）**，所以沒動。

## 診斷

`/cab`：`list`/`ghosts`/`inspect [unit]`/`overdraw [unit]`/`spell <id>`/`test`（7 步二分：最小渲染→完整樣式→可驅散 token→布林 false→`!RAID` 抵銷→**驅散學派 cf（第 3 步的對照組）**→恢復；最小渲染用自己的 `dfTestIcon`，不借正式 icon —— 共用會讓正式 icon 事後蓋掉外環，診斷工具自己製造渲染錯誤）。第 3 步與第 6 步是一對，**只有戰鬥中才回答問題**：NeeRgY 宣稱 `RAID_PLAYER_DISPELLABLE`
一進戰鬥就不再匹配，因此把所有「只顯示我能驅散的」改成 `includeDispelTypes`；我們三個地方
還在用那個 token（debuff mode、dispel mode、重要減益的 dispel record）。`AD.Test` 戰鬥中
不能換 filter，所以驗法是：設第 3 步→開打→看整排會不會消失；再設第 6 步→開打→對照。
**尚未驗證。** 健康基準線（正常時五個 display 的長相）在 2026-08-11 的 log，重點：`mode=buff groupsAdded=1 initCount=10 buttons=10 +cf{includeSpellIDs}`、anchorFrame 有實際矩形。

### 法術旗標分析視窗（2026-09-22，未在遊戲內驗證）

`/cab spell <ID｜名稱｜法術連結｜wowhead 網址｜冒險指南段落連結>` 開視窗（`RaidFrames/AuraSpellInspector.lua`，
TOC 排在 AuraDisplay 後面；舊的一行版只在這支沒載入時才退回）。**全部只讀**：不碰容器、不改設定、不在暴雪框上寫欄位；
每支 API pcall、每個回傳值先過 issecretvalue 才做布林判斷。

- 分六段：結論／暴雪旗標（依 ID 離線查，清單見 [[wow-121-aura-filter-vocabulary]]）／秘密值／光環實例
  （掃 player＋隊友＋target＋focus，`GetUnitAuraBySpellID` 找第一顆讀得到的，再用 `IsAuraFilteredOutByInstanceID`
  對它實測十個 token）／**Cell 判定**／Cell 法術清單（黑名單、減傷、外部、爆發、控場、目標法術）。
- **Cell 判定用的是容器實際建好的 record**：代表按鈕上每個 `ind.container` 的 `_parkRecords`（沒建就 `BuildRecords(h.config)`），
  逐條推算 true／false／未知。有實例：filter 整條交給引擎實測、cf 從實例欄位推；沒實例：減益類指示器假設是減益、
  token 只有 CROWD_CONTROL（法術層級近似）／BIG_DEFENSIVE／EXTERNAL_DEFENSIVE 推得出來，首領／職責／學派／持續時間／來源一律「未知」並列出缺什麼。
  group 不去重，所以摘要是「所有認它的組」（兩組以上＝會重複顯示），不是「第一個認領的」。ID 清單條件照秘密等級判斷有沒有效。
- 視窗開著時 UNIT_AURA／名單／目標／進出戰鬥 → 0.5 秒 debounce 重掃（事件的 unit 參數可能是秘密字串，不比對），內容沒變不重畫；
  「文字」模式可整段複製（自動重掃在文字模式暫停，免得選到一半被重寫）。
- Shift 點法術連結：後掛 `ChatFrameUtil.InsertLink`，**只在輸入框有焦點時**吃；冒險指南只在聊天框開著時才送連結，走不到這裡，
  它的 `journal:2:<段落>` 連結要用貼的（`C_EncounterJournal.GetSectionInfo(...).spellID` 換成 ID）。
- 文字寫死繁中（跟 `/cab` 其他輸出一致，沒進語系檔），record 標籤借用重要減益面板的 L 字串。
- 離線驗過：scratchpad 的 mock harness 跑離線／有實例／秘密值三情境無錯（幽暗炸彈有實例時落在短時效）。
  **待驗證**：視窗排版、捲動、Shift 點連結、首領戰中開著不報錯、token 實測結果合理。

## 順手修掉的相關項

- **AFK 偵測**：Cell 在 Midnight 整段停用（`UnitIsAFK` 可能回 secret boolean），但對隊伍/團隊成員其實可讀 —— `SafeIsAFK(unit)`（pcall + `F.ToBool`）恢復功能。
- 舊 bridge 的 bug 一併修掉：裸 `HELPFUL` 無過濾、`_boundDur` 在關閉時也被標記導致再開綁不回、白算的 secret 分類。

## 待辦（2026-08-13 核對仍成立）

1. 中央重要減益逐顆視覺確認（要實際撞到重要減益）。
   ~~`maxFrameCount` 是每 group 上限，五類加起來可能 > num，或許要總量控制~~
   → **總量控制已經做了**（`f5c6e4c39 refactor: Cell`）：`maxCount = ceil(num / #records)`，
   Build 與 `Handle:SetNum` 兩處同一套。但 **2026-08-18 複查發現這個切法兩頭都不討好**：
   預設 `num=3`、五類全開 ⇒ 每 group **只有 1**。
   * 常見情況（首領戰身上兩三個 boss 減益、其餘四類都空）→ **只顯示 1 顆**，靜默漏掉其餘。
   * 最壞情況仍是 5 顆 > num=3，所以連「總量不超過 num」這個目標也沒達成。
   跨 group 沒有總量 API（`maximumLineSize` 是換行預算不是上限，見
   [[wow-121-aura-filter-vocabulary]] 規則 6），所以只能自己分配 —— 但形狀該照
   **宣告順序＝優先權**來給，而不是均分。
   **2026-08-18 已改**：新增檔案層級的 `GroupBudget(index, total, wanted)`
   ——**第一組給滿 `num`、其餘各 1**（num=3 五類 ⇒ 3,1,1,1,1，最壞 7 而不是 15，
   常見情況正確）。Build 與 `Handle:SetNum` 共用它，兩處不會再各寫一次公式漂掉。
   ⚠ index 算的是 **`handle._groupKeys` 裡的位置**（＝真的 add 成功的那些），不是
   records 的位置：最上面那筆 filter 若被拒，下一筆遞補成第一組並繼承滿額預算。
   bossRole 關掉時 priority 自動遞補，語意自洽。
   ⚠ 這是改**程式碼**不是改 DB 預設值 ⇒ 不需要 revise 版本閘，也不會覆寫任何人調好的值。
   **尚未在遊戲內驗證**（要實際撞到多顆同類重要減益才看得出差別）。
2. ~~glow / tooltip 尚未接到容器~~ tooltip 2026-12-13 已接（減益、重要減益；其餘指示器要接只要在 ConfigureContainer 的 opts 多帶 `tooltip`）。
3. dispel 自訂 icon 樣式要走 CustomAsset+map。
4. `crowdControls` 指示器還在手動路。
5. 效果型自訂指示器只剩 glow 與 blocks 還在手動路（secret 內容中凍住）—— 要做要另外設計，不是照抄圖示路（bar／bars 2026-10-15 已接）。
6. 未在遊戲內驗證：合併後的 debuff 排 / 三個 cooldown / 自訂圖示指示器、統一後的外環顏色與 `SetReverse(true)` 消退方向。

## 歷史

實作過程走過：獨立插件 `MiliUI_CellAuraBridge` → `MiliUI/Fix/Cell_AuraContainer.lua` → Cell 內建 `RaidDebuffContainer.lua`（RDC）+ 平行的 `AuraContainerBridge.lua`（pull 模式）→ 2026-08-11 全部收斂成 ACC + AD（push 模式，−1051 行）。中間版本的檔名（`RaidDebuffContainer.lua`、`Cell_AuraContainer.lua`）與三種 iconStyle **都不存在了**，舊對話/舊筆記提到它們時以本檔為準；細節在 git 歷史（2026-08-10 ~ 08-12 的 `fix: Cell` 系列）。

相關：[[wow-121-aura-containers]]、[[project-121-addon-migration]]、[[wow-cell-fork-comm]]

## 戰後卡圖示與自動補彈（2026-08-28~29，be3e2e2dc）

**病理**：光環在整場遭遇戰都 secret，減益在視窗內掉落時引擎的 parse 可能停在舊狀態；
打完沒有光環變動能推它重讀，圖示就永遠掛著（自己與隊友的框都會發生，實例是中央
重要減益的 CC 圖示）。與載具那條同病：引擎只在光環變動時重新解析。`/cab gate` 實測能清。

**解法（AuraDisplay.lua「POST-FIGHT SETTLE」區塊）**：`PLAYER_REGEN_ENABLED` 後 1 秒
自動跑一次無條件 bounce。成本閘四層：秘密視窗閘（`sawSecret`，REGEN_DISABLED／
ENCOUNTER_START／REGEN_ENABLED 三處探測，野外殺怪整段跳過）、只彈看得見的容器
（藏著的靠揭示時的 OnShow）、每幀 10 個（**每幀成本是常數，人數只拉長總時長**：
15 人約 0.17 秒、40 人約 0.47 秒）、3 秒節流但合併不丟棄。迭代前先快照 `_instances`
（跨幀，表會變）。開關 `SETTLE_ENABLED`；`/cab stats` 有「戰後補彈／跳過」計數，
**跳過數是秘密視窗閘的保險絲**——沒進過 secret 的戰後若仍卡圖示，就是被這道閘擋的。

**通道之爭（未裁決）**：EUI-RF 與 BuffReminders 重讀舊容器都只用
`container:UpdateAllAuras()`，註解自稱 field-proven；Cell 身分閘的實測結論相反
（addon 端只設髒旗標，host bounce 才跨 partition）。引擎端重過濾（成本大頭）兩通道
相同，差的只是 Hide/Show 外圈。預設走驗證過的 bounce；`SETTLE_CHEAP=true` 可實測
輕量通道——開著它戰後圖示照樣消失就定案，記回這裡。

**EUI 研究結論**：EUI 對這顆 bug 零處理（lift watcher 只重播有蓋章的被拒樣式工作，
不重讀內容）。它的紀律是「只重播有髒標記的工作」——我們做不到針對性重播的原因是硬的：
AuraButton 渲染狀態 secret，**無法知道哪個容器掛著舊圖示**，可見全彈是被迫下限。

**右鍵「重新整理單位按鈕」現在也涵蓋容器**（`AD.BounceAll`，MainFrame 右鍵接上）：
`B.UpdateAll` 只重推手動 widget 層，光環掃描在 secret 下直接 bail、對同單位容器是
no-op——容器時代它救不了任何容器病。BounceAll 彈**全部**存活容器（手動逃生口求完整
不求省）。

**尚未在遊戲內驗證**：settle 自動清掉卡圖示（看戰後補彈計數＋圖示自消）；SETTLE_CHEAP。

## regen 補建要分幀（2026-09-06，script ran too long）

**病理**：`PLAYER_REGEN_ENABLED` 的補建迴圈原本同步把 `AD._pending` 整包 `Build()` 完
（再把 `_restylePending` 全部 `Restyle()`）。每個 Build 都是 CreateFrame AuraContainer ＋
N 個 AddAuraGroup ＋ 預配一批 AuraButton；戰鬥中換版面／換專精／首領框在 ENCOUNTER_START
綁定／中途進團，都會讓每顆按鈕的每個容器排隊，40 顆 × ~8 個容器在同一次腳本執行裡到期
→ 暴雪單次腳本時間上限 `AuraDisplay.lua:1334: script ran too long`（堆疊 regen → Build →
ParkOrDiscard；Locals 的 `unit="boss5"` 只是預算剛好在那裡用完，不是首領框的錯）。

**解法**：補建改成跟戰後補彈同一套的分幀：`C_Timer.NewTicker(0)`，每幀用 `debugprofilestop`
量 `AD.FLUSH_BUDGET_MS`（預設 8ms）就讓出；佇列用 `next()` 逐筆取，先 build 再 restyle
（restyle 快照成清單）；中途再開戰就停 ticker，剩下的留在 `_pending` 等下一次 regen。
第一片在事件裡同步跑，平常一兩筆的情況跟以前一樣立刻生效。

**通則**：任何「戰鬥中累積、regen 一次還清」的佇列都要分幀——戰鬥中累積量跟人數與容器數
成正比，regen 那一幀沒有理由能一口氣吃完。

**分幀只是保險，治本要找生產者**。佇列已加來源標籤：`Handle:Rebuild(why)`／`AD._defer(h, why)`，
tag 有 level／num／restyle-secret／options／options-layout／setunit-nil／setunit-nocontainer／
setunit-refused／enable／disable／palette／test／gatekick。`/cab stats` 印「戰鬥中排隊：目前／上次
脫戰時／最長｜來源：tag 計數」，`/cab ghosts` 每筆 PENDING-BUILD 帶 why。下次再長就能點名。

**第一次點名（2026-09-14，單人）**：`脫戰時佇列 225 筆：enable 120、setunit-nocontainer 90、disable 15`。
* **讀法**：佇列以 handle 為 key、why 只留最後一次。225 ＝ 單人版面 `IterateAllUnitButtons` 的
  25 顆（solo 2 ＋ npc 8 ＋ spotlight 15）× 每顆 9 個 handle，**連自己框上後來建好的 8 個都在**
  ⇒ 全是還沒容器的新 handle ⇒ reload／登入後的第一輪 `HandleIndicators` 在戰鬥鎖定中跑
  （推測是戰鬥中 /reload：載入期間 `InCombatLockdown()` 為假，`F.UpdateLayout` 沒被延後，
  佇列處理器每幀 2 顆時已經進鎖定）。同一輪裡 ConfigureContainer（SetEnabled）先、UpdateAuras
  （SetUnit）後，所以「有單位的按鈕」收尾是 setunit-nocontainer，「沒單位的」停在 enable／disable。
* **修掉的部分**：enable／disable 那 135 筆全是 no-op（沒單位或停用，Build 進去立刻 return）。
  Build 的「沒東西可拆也沒東西可建」判斷移到戰鬥閘**前面**，`Handle:Rebuild` 改成直接交給 Build
  （戰鬥閘只剩一份）。**未在遊戲內驗證**：同樣情境下佇列應只剩 setunit-nocontainer。
* **剩下的 90 筆是真的首次建置**，副作用是那場戰鬥**自己框完全沒有光環**。治本就是上面
  「Build 的戰鬥閘可能是誤傳」那個實驗，還沒做。

**Build 的戰鬥閘可能是誤傳（待實測）**：閘是 8/10 第一版寫的保守預設，沒有理由。
「戰鬥中建 live 容器會不可攔截地報錯」那句來自暖機探測，而探測最後一步是 `pcall(f.Hide, f)`
——被擋的是對 intrinsic 下 Hide，不是建立。Platynator 的名牌容器在 NAME_PLATE_UNIT_ADDED
時從 pool 建出來（戰鬥中必然發生），CreateFrame／AddAuraGroup／SetUnit／SetEnabled 全無戰鬥閘。
Build 全程不對容器 Hide/Show（拆的是 host），forbidden 的真正條件是 secret 不是戰鬥，secret 下
Rebuild 已是既定合法路徑。若實測（`/console taintLog 2`，野外戰鬥＋副本）通過，閘拿掉、regen
佇列只剩 gatekick，「一次還清」的結構就消失。要盯的一點：`_ApplyVisibility` 對容器 SetShown 在
戰鬥中是否跳封鎖視窗（MiliUI_UnitFrames 的註解說會，Cell 實跑沒見過）。
同型風險：`RefreshDispelPalette`、`SetContainerLevel` 也是一幀內全部 Rebuild。

## 移除一個內建指示物的正確做法（2026-08-24，AoE 治療）

`Cell.defaults.indicatorIndices` 的數字**就是** `layout["indicators"]` 的陣列位置，
所以刪掉中間一個會把後面每一個都往前推。安全的順序：

1. `Defaults/Layout_Defaults.lua`：刪陣列裡那筆、把後面的 `-- N` 註解與 indicatorIndices
   一起重編（我是直接照陣列順序重生成 indicatorIndices，避免手抄錯），`Cell.defaults.builtIns` 減一。
2. **靠 `Revise.lua` 的驗證迴圈自己收尾**：它會把玩家存檔裡的內建指示物**按名字**重排到
   新的 index（`toValidate[name]` 查不到的就直接丟掉、缺的補預設），所以玩家的設定不會被洗掉。
   ⚠ 但那段被 `if CellDB["revise"] ~= Cell.version` 包著，而 Cell.version 來自 TOC `## Version`
   ——那是釋出訊號、由使用者決定何時 bump（見 [[feedback-no-cell-version-bump]]），不能當作會跑。
3. 所以要補一段**一次性旗標**遷移（`CellDB["miliuiAoEHealingRemoved"]`，仿 `miliuiAnimationStyleSplit`）
   把存檔裡那筆 `tremove` 掉。**沒做的下場**：`b.indicators["aoeHealing"]` 是 nil →
   `I.CreateIndicator` 拿到 `type == "built-in"` 回 nil → `indicator.configs = t` 索引 nil 直接炸框架。
4. 掃乾淨這幾處：`Cell.toc` 檔案列表、`RaidFrames/UnitButton.lua`（Create/Enable 呼叫與
   `ResetIndicators` 的 elseif）、`Core.lua`（DB 預設值＋初始化呼叫）、
   `Defaults/Indicator_DefaultSpells.lua`（法術表與 I.Get/Update/Is*）、
   `Modules/Indicators/Indicators.lua`（三份設定列表＋兩個 currentSetting 分支）、
   `Modules/Indicators/{Export,Import}.lua`、`Modules/About/ImportExport.lua`、
   `Widgets/Widgets_IndicatorSettings.lua`（setting → 建構函式的對應表）。語系字串留著無害。

## 由「手動光環掃描」驅動的狀態，一定要有不靠掃描的清除路徑（2026-08-24）

`UnitButton_UpdateAuras` 在 `C_Secrets.ShouldAurasBeSecret()` 為真時**整個函式 return**
（GetAuraSlots 在秘密狀態下會 Lua 錯誤）。凡是「由掃描設定、也只由掃描清除」的狀態，
在那段期間就會**卡在最後一次可讀時的值**，而且不會自己好 —— 要等那個單位下一次
**可讀的**光環變動，副本打完都不一定會來。

實例：隊友開打前喝水 → 拉王 → 光環變秘密 → 掃描停擺 → 整場都掛著「喝水」。

寫法：狀態要有一條**不經過掃描**的清除路徑。Cell 的 `ClearStaleDrinking`：
- 只在該狀態真的亮著時才做事（平常零成本）；
- 光環可讀 → 直接問 API（`C_UnitAuras.GetAuraDataBySpellName` 逐個名字）；
- **問不到就清掉**（受限情境＝戰鬥中，沒人會在戰鬥中喝水，而且我們也無法驗證）；
- 另外掛 `PLAYER_REGEN_DISABLED` —— 開戰是唯一保證會收到的時機，UNIT_AURA 不是。

⚠ 同一時間發現 `F.FindAuraByName` **從來沒有被實作過**（2026-08-26 `4a33888df` 已補在 `Utils.lua`），呼叫端寫成
`F.FindAuraByName and F.FindAuraByName(...)`，所以永遠是 nil ——
StatusIcon 的靈魂石移除偵測等於一直沒在跑。**用 `and` 守衛一個不存在的函式，
會讓「功能沒做」看起來像「功能有做」**，靜默到只能靠全域掃描或讀原始碼發現。

**2026-10-30 第二次卡住（自己的框、戰鬥中喝完水整場掛著）——上面那條清除路徑其實沒在跑**：
`F.IsAuraRestricted()` 靠的 `GetRestrictedActionStatus(Enum.RestrictedActionType.SecretAuras)`
**根本不存在**（API 文件裡沒有這支，也沒有這個 Enum；Cell 上游留下的假 API），`if GetRestrictedActionStatus and …`
守衛永遠 false ⇒ 「受限」判定永遠是「可讀」。接著 `F.FindAuraByName` 真的去問 `GetAuraDataBySpellName`，
它標 `SecretWhenUnitAuraRestricted`：受限時回的是**秘密 table 不是 nil**，秘密值 truthy ⇒ 每個名字都「找到」⇒
`HasDrinkAura` 回 true ⇒ `ClearStaleDrinking` 以為還在喝。修法：`F.IsAuraRestricted`／`F.IsCooldownRestricted`
改問 `C_Secrets.ShouldAurasBeSecret()`／`ShouldCooldownsBeSecret()`（跟 `UnitButton_UpdateAuras` 同一道閘），
`F.FindAuraByName` 另外把 `F.IsSecretTable(aura)`／spellId 秘密的回傳當 nil。**同一個守衛的兩種死法**：
守不存在的函式、守存在但回秘密的函式——後者更陰，因為「有拿到東西」看起來像「有找到」。

**2026-11-01 群體控制卡圖示（通用解，取代逐項補清除路徑）**：團隊框中央一顆紅框圖示，`/cab inspect` 說單位身上 0 個減益、
全部 handle `built=false`。兩件事疊在一起：
- **根因（手動路都有）**：秘密期間的 UNIT_AURA 被 bail 丟掉，移除事件補不回來，aura 留在 `_debuffs_cache`；解禁後增量路徑走
  `ForEachAuraCache` **把快取重畫一次**，所以後續 UNIT_AURA 也洗不掉，只有全量掃描（換人、/reload）才清。舊程式離線重現過。
  ⇒ `UnitButton_UpdateAuras` 的兩個 bail 都記 `_auraScanMissed`，下一次放行時強制全量；`UnitButton_OnTick` 主動補掃，
  因為下一個 UNIT_AURA 可能很久以後才來。**用輪詢不用事件**（秘密解除可能來自戰鬥／首領戰／鑰石／對戰結束，最後一次翻轉沒事件講）：
  共用 ticker 每輪問一次 `ShouldAurasBeSecret`，每輪最多補 5 顆（40 顆 2 秒掃完，一次還清會卡）。涵蓋 crowdControls、debuff 型自訂指示器、復活狀態等所有手動路。
  **未在遊戲內驗證**：打完王圖示 2 秒內消失、脫戰那幾秒不掉幀。`/cab inspect` 的「待補掃」應該在解禁後變回 false。
- **診斷工具查錯框**：`ResolveInspectUnit` 只要 token 完全相符就收，而隊伍目標按鈕（`CellPartyFrameHeaderUnitButton1Target`）
  的 unit 就叫 `target`（第一格是自己）、在團隊裡藏著但照樣綁定 ⇒ `inspect target` 永遠查到那排空 handle。現在排序：畫面上 > 藏著、組隊 token > 別名、原文只當平手。
  **指紋：`parent=…Target`＋全部 `built=false`＋`框 visible=false`。**
- inspect 另外印一行「手動路｜群體控制亮著 N 顆」，名字從按鈕的 `_debuffs_cache` 拿（單位身上已經問不到了），對不上實際圖示標「殘影」。
- **從截圖認指示器**：量圖示中心對框中心的偏移。「團隊」版面重要減益 CENTER +3、群體控制 CENTER 0，100×50 框放大 2.14 倍時差 6px，一量就分得出來；再對存檔 `WTF/Account/LAXGENIUS/SavedVariables/Cell.lua` 的 position。

## 矩形（rect）的三層時間效果，全部引擎驅動（2026-09-28／29，c4fa912ea＋2c951f359，未實機驗證）

buff 矩形走效果槽後，「剩 N%／N 秒換色」一度被拿掉，現在三層都補回且都不讀秒：
- **兩條色帶**（`colors[2]`＝剩餘 < 比例、`colors[3]`＝剩餘 < 秒）：**每條一個伴隨槽**（同容器、同 filter、同 includeSpellIDs 的 `AddAuraSlot`；record key `band_pct:<frac>:<rgba>`／`band_sec:<secs>:<rgba>`，門檻與顏色烤進 key 所以 ParkKey 自動分流），按鈕上只有一個 FontString，`SetDurationText` 綁 NumericRuleFormatter 兩段（0→帶 RGB 的 `|T white.tga|t`、門檻→""）。百分比帶用 `textFormat={formatString="{}",components={{property=RemainingPercent,formatter}}}`，門檻 ×100。**一顆 AuraButton 只有一個 SetDurationText**，主槽的給倒數數字，這就是為什麼要伴隨槽。`AuraDisplay.lua` 的 `BuildBandSlot`（`do` 區塊內）、`Built-in.lua` 組 `opts.rectBands`（兩條都關送 `false`）。
- **無損刷新**（`pandemicColor={en,色}`，沒設定＝關）：`AddPandemicRegion(texture)`（**要交貼圖，Frame 過不了 RequireObjectType("Region")**，pcall 會吞掉錯誤變成永遠不亮），貼圖住在自己的 `dfPandemicHolder`。開關結構鍵、顏色外觀鍵。
- **倒數文字顏色曲線**：rect 現在也有 `durationColor`（統一 widget），走既有 `BuildDurColorOpt`。
- **設定頁的文字區段成對（2026-09-29）**：所有指示器的文字設定放最後、兩兩相鄰——「層數文字」（顯示開關）→「層數字體」、「持續時間文字」（顯示下拉 ＋ 按剩餘時間上色）→「持續時間字體」，每段開頭職業色標題。settingsTable 用 `stackText`／`durationText`／`durationText:color`（有 durationColor 才帶 `:color`），舊的 `durationVisibility`／`durationVisibilitySimple`／`durationColor`／`checkbutton3:showStack` 都收掉；text 型的 `duration` widget 自帶上色區塊。上色區塊是 `BuildDurationColorBlock` 共用，別再複製一份。
- **疊放（下→上）**：填色（dfEffHolder，+1）、百分比帶（+2）、無損刷新（+3）、秒數帶（+4）、倒數（+6）、層數（+7）；跟手動路／預覽 `Rect_OnUpdateColor` 的優先序（秒數 > 無損刷新 > 百分比 > 一般）一致。預覽的無損刷新用「最後 30%」近似。
- 設定頁 `rectColors` widget（五列＋灰字說明）只給 buff 矩形；debuff 矩形仍用共用 `colors` widget。**兩條帶勾選也要 fire**（容器要加減槽）。
- **順手修**：`ConfigureContainer` 的 `durationColors` 關掉時送 `false`（原本不送，舊曲線留到 /reload；icon 類同病）。

**⚠ 2026-12-11：`|T` 色帶在 12.1.7 整組失靈**（使用者實機：無損刷新照亮，秒數帶與百分比帶都不亮；`/cell aura inspect` 上伴隨槽有宣告、零錯誤——綁定被接受但什麼都不畫）。改成**顏色曲線模式**（預設）：伴隨槽照舊，FontString 的文字固定是自製字型 `Media/Fonts/band.ttf` 的實心方塊（0–9 都是比字框大一圈的實心矩形，`.claude/scripts/cell-band-font.py` 產生），`SetDurationText` 的 `textColor={curve, property}` 讓引擎挑色：門檻以下＝帶色、以上＝同色 alpha 0（秒數用 RemainingDuration、百分比用 RemainingPercent）。`/cell aura band curve|tex` 切換（存 `CellDB.auraBandMode`，要 /reload；tex＝舊的 `|T` 路）。**同日實機**：第一輪（字形上下各溢出 0.3 em、字級 1.3×框高）秒數帶會亮會收（曲線 alpha 有套用），但只蓋住框的上六成；百分比帶（門檻當 0–1）不亮。第二輪（字形縮回字框內、字級 2×框高）兩條都看不到，inspect 出現 `band.ttf not loaded`——遊戲確實重開過、字型檔也合法，推斷是**已綁定按鈕的重跑樣式被禁止存取**（pcall 吞掉後誤報）＋**整塊字跑到框外**：兩輪反推出 **FontString 錨 CENTER 時這個字型的基線在框中心「上方」約 0.4 em**，不是下方 0.3 em。**第三輪（未實機）**：不算位置了，字形上下各蓋 ±2 em、左右各多 0.5 em，字級 0.6×框高（上限 48），已綁定的按鈕重跑樣式不報錯，SetFont 被拒與沒載入分開報；百分比曲線兩種刻度都答（`BandCurve` 的 thr2：多一段 (1, thr×100] 亮）。百分比還不亮就是 textColor 不吃 RemainingPercent，該拔。字型檔每改一次都要重開遊戲。都不行就照使用者說的把色帶選項拔掉（存檔值留著、不寫遷移）。
  - **第四輪（未實機）——上面「誤報」的推斷是錯的**：第三輪實機仍是 `band.ttf not loaded`，而那版只有「呼叫成功、回傳 false、且按鈕還沒綁定」才會印這行。也就是**登入當下在 initializeFrame 裡對 FontString 直接 `SetFont(自訂字型檔)` 回 false**；第一輪會亮是因為使用者當時在設定頁反覆改設定、按鈕重建過（那時 SetFont 成功）。改成：檔案載入時就把字型載進每個字級一個的 Font 物件（`CreateFont("CellBandFont"..size)`，8–48），色帶 FontString 只 `SetFontObject`；沒載入也照樣綁定（FontString 跟著字型物件走，之後重試成功會自己補上），載入重試掛在下一幀與 5 秒後。`/cell aura band` 會印「N/41 個字級已載入」。這輪只要 /reload。
  - **第四輪實機**：百分比帶的黃色出現了（只蓋住一小塊）⇒ **textColor 曲線吃 RemainingPercent、兩種刻度都答的曲線有效**；字型物件在建按鈕當下仍回報沒載入（`not loaded yet`），之後自己補上 ⇒ **自訂字型第一次 SetFont 回 false、稍後才可用**，預載＋FontString 跟字型物件走這招有效。紅色（秒數帶）沒出現，推斷被百分比帶蓋住（三顆槽按鈕不同層）。**第五輪（未實機）**：不再靠單一大字，改鋪一片小方格（字級 0.5×框高、列欄照框的三倍開、holder 裁切；字形＝字框＋上下各 60、前進寬 940）；色帶層級改從主槽按鈕的層級起算（`handle._mainSlotLevel`），秒數帶固定在百分比帶上面。字型檔又換了，要重開遊戲。
  - **第五輪實機**：黃、紅都出現且紅在上（層級從主槽起算有效）；橫向鋪滿，直向只有中間一條 ⇒ **formatter 文字裡的換行無效、永遠只有一列；那一列置中、照要求字級畫、沿行方向無縫**。**第六輪（未實機，只要 /reload）**：單列、字級 1.6×框高（上限 96，字型物件 8–96）、欄數照框寬三倍。高過 60 的框（長的直向進度條）只蓋得到中段。色塊左、下緣還有一圈綠，原因未明，等這輪結果再看。
  - **第六輪實機：單列＋字級 1.6×框高，矩形與色塊都蓋滿，使用者說「幾乎快完美」**。剩髮絲線：黃帶下緣、紅帶上緣、色塊右緣各露一點底色 ⇒ 三顆槽按鈕各自定位／貼齊像素，位置差不到 1px。**第七輪（未實機，/reload）**：rect／block 的色帶外框改錨到主槽按鈕（`handle._mainSlotButton`），不錨自己那顆。使用者另提「無損刷新被紅色蓋住」——那是設計的優先序（秒數＞無損刷新＞百分比＞一般，跟預覽、手動路一致），沒改，已告知。
  - **第七輪實機：錨到主槽按鈕後邊緣仍露一點底色** ⇒ 不是錨點問題，是裁切框（SetClipsChildren）的邊跟邊框內緣對不齊。**第八輪（未實機，/reload）**：不再讓色帶「剛好貼到邊框內緣」——色帶蓋滿整格，主槽按鈕上另疊一份邊框複本在色帶上面（`BandEdgeOverlay`，跟真邊框同框、同 backdrop、同色，層級 main＋5）把邊緣遮掉；邊框半透明時不疊、色帶照舊內縮。
  - **第八輪實機：色帶反而凸出框線外一點**（裁切邊也會往外偏）、另外**光環結束瞬間先變回一般色才消失**。**第九輪（未實機，/reload）**：色帶邊緣改落在邊框中線（內縮半個邊框寬，上下各半個邊框的餘裕，仍由邊框複本蓋住）；結束閃綠是綁定在到期時把文字換成「到期文字」（預設空）——改成交一個自己的 `C_DurationUtil.CreateDurationTextBinding()`、`SetExpiredText(方塊字)` 當 `SetDurationText` 的 `options.binding`（12.1.7 原始碼：按鈕 `Assign` 之後才套 formatter 與曲線），被拒就退回不帶 binding 並記錯。
- **同類型多個閾值（2026-12-11，使用者選方案 C＋遷移；未實機）**：buff 矩形／色塊的色帶從「百分比一條＋秒數一條」變成每類一份清單，存在顏色表本身——`colors.timeBands = { pct = {{en, 比例, 色}, …}, sec = {{en, 秒, 色}, …} }`，每類上限 `F.TIME_BAND_MAX = 4`。**清單存在就以清單為準**；舊的兩個欄位（rect 2/3、block 3/4）留著、指向各清單第一列（`F.EnsureTimeBands` 重新接線），沒清單的顏色表（舊匯出字串、減益指示器、進度條）由 `F.GetTimeBands` 當成「每類一條」讀，所以匯入不必轉。遷移是 Revise.lua 的一次性標記 `miliuiTimeBandsList`（使用者同意過）。**順序不給排**：同類型小門檻優先、類型之間固定 秒數＞無損刷新＞百分比；同類型的所有門檻合成**一顆伴隨槽的一條顏色曲線**（`BandCurve(list, pct)`，每個門檻一階），不多花按鈕。設定頁 `CreateTimeColorsWidget` 改成依類型分組（標題＋列池＋新增／×），預覽與手動路（`Rect_OnUpdateColor`／`Block_OnUpdate_Duration`）走同一份 `F.GetTimeBands`。`|T` 舊畫法與 `/cell aura band` 的切換已拔，該指令只剩印字型載入數。
- **`/cell aura …` 的輸出 2026-12-11 起只進除錯主控台視窗**（`F.LogCommand`：不受每秒上限、自動開視窗、把被取消勾選的分類勾回來；`AD.Say` 是光環這邊的出口），不再印聊天框；視窗右上有關閉／清除／全選。

**已實機驗證（2026-09-29）**：`|T` 比例不是 0.75（量到約 0.5），改成 `BAND_OVERSCAN=3` ＋ holder `SetClipsChildren` 裁切（e8939e4e6）；無損刷新貼圖實機有亮；秒數帶實機有亮。**待實機驗證**：`RemainingPercent` 是 0–100；三個槽按鈕同層（否則帶子蓋到倒數）；沒有持續時間的光環秒數帶不誤亮；`AddPandemicRegion` 實機接受貼圖；`rectBands` 換門檻立刻 rebuild。

## 色塊（block）也有同一套三層（2026-09-29，未實機驗證）

矩形那套共用化後搬到 buff 色塊：`EFFECT_LAYER = {border=1, pct=2, pandemic=3, sec=4, swipe=5}`（倒數 +6、層數 +7）、`opts.effectBands`、`BuildPandemicFill(handle, button, cfg, parentFrame)`。
- **色塊改走單槽模式**（`IsSlotMode` 加 `customStyle == "block"`，但不進 `EFFECT_SLOT_STYLES`，仍走自己的 BLOCK/TEXT 分支）：流動排版裡每個群組接在前一個後面排，伴隨槽會排在色塊**旁邊**；只有單槽才疊得上去。ParkKey 前綴從 flow 變 ov。
- 容器路的色塊**補畫邊框**（`dfBlockBorder`，colors[5]，以前完全沒畫），掃描 `dfCD` 內縮一圈、level 在色帶之上（掃過的黑、剩下的扇形露帶色，同手動路）。
- 色塊 `colors` 佈局跟矩形不同：`[1]` 上色模式 duration／stack、`[2]` 一般、`[3]` 比例帶、`[4]` 秒帶、`[5]` 邊框。**「依層數上色」容器路做不到**（層數秘密、`SetApplicationCount` 不能帶 formatter），buff 色塊只送 duration 模式的帶；設定頁開 stack 模式的舊版面時正規化成 duration＋兩條帶關掉。
- 設定頁：`CreateTimeColorsWidget(parent, key, frameName, IX)` 吃索引表，`rectColors`／`blockColorsTime` 各一顆；**debuff 色塊換回完整的 `CreateSetting_BlockColors`**（之前被簡化成只剩一列，手動路其實還支援上色模式與色帶）。那個完整版有三個上游舊毛病沒動：`colorByText` 全域寫入、色帶勾選不觸發 func、秒數框 OnTextChanged 比錯欄位（[3][2] 應為 [4][2]）。
- 待實機驗證：單槽後 buff 色塊位置尺寸不跑掉；三槽同層；邊框、掃描、色帶不互蓋；stack 模式正規化不報錯；debuff 色塊完整設定頁可用。
- **色塊的計時視覺改成垂直下落遮罩（2026-09-29，未實機驗證）**：容器路原本掛時鐘掃描（`dfCD`），跟預覽的 `CELL_COOLDOWN_STYLE = "VERTICAL"`（黑 0.8 由上往下蓋）不一致；改成圖示路同一配方 `dfMask`（VERTICAL＋ReverseFill＋`SetDurationBar`），內縮邊框、層在 `EFFECT_LAYER.swipe`。
- **容器路的發光（2026-09-29，未實機驗證）**：以前完全沒接（原指示器框被 Hide、opts 不帶、StyleButton 不畫 ⇒ 設定有、預覽亮、實機不亮）。現在 `StyleGlow` 在每個分支收尾建 `button.dfGlow`（初始化視窗內的乾淨子框），交給 MiliUIGlow 的 **Attach API**（見 [[project-miliui-glow-vendor]]）：像素／閃光／Normal 螞蟻線由外部 driver 盲推、Normal 入場閃光與 Proc 循環用 `AddAuraShownAnimation` 交引擎播。opts 拆成 `glowStyle`（結構，含 kind＋參數）與 `glowColor`（外觀，拖顏色不重建）、關掉送 false。停放時 `Glow_Suspend`、取回時 `Glow_Resume`。適用所有走 AttachBuffContainer 的指示器（內建 CD 列、自訂 icon／icons／rect／block）。**待驗證**：三條規矩下 Attach 建得起來、driver 對子樹貼圖 SetPoint 戰鬥中不拋錯、AddAuraShownAnimation 真的播 FlipBook／Scale。

## 發光時機（2026-09-29，未實機驗證）

buff 矩形／色塊多一個 `glowTiming`（`"none"`／`"aura"`／`"pandemic"`）。**設定頁是一個「發光」區段**（`CreateSetting_GlowSection`，職業色標題→時機→類型＋顏色→參數，時機＝無時其餘反灰）；**類型下拉沒有「無」，「無」是時機**：舊版面類型 None 開頁時正規化成時機 none＋類型 Normal，新建預設也是 none＋Normal；沒設定時機時類型 None 讀成 none、否則 aura（Built-in／Base.lua／設定頁三處一致）。debuff 矩形／色塊不收時機（`glowTiming` 保持 nil＝一直亮）。**預覽**（`indicator._isPreview`）：aura 全程亮（同實機）；pandemic 從週期開頭起算閃爍（亮 2 秒、暗 2 秒；使用者說 1 秒太快），換類型重啟週期所以立刻亮（使用者 2026-09-29 指定）；實機手動退路照舊（aura 一直亮、pandemic 最後 30%）。
- **無損刷新期間**：`StyleGlow` 在 Attach 之前設 `f._glowEngineShown`，Attach 後把 `LCG.Glow_Regions(f)` 列出的貼圖先 `Hide()` 再交 `AddPandemicRegion`（引擎控顯示、driver 盲推座標）；Normal 的 `animIn` 交 `AddPandemicEnterAnimation`、Proc 的循環交 `AddPandemicActiveAnimation`（ProcLoop 貼圖同時當 pandemic region，引擎 Stop 不保證 alpha 歸零）。**不依賴無損刷新變色選項**。
- 結構鍵（ParkKey 折整張 config，換時機不會拿回舊容器）；12.1.0 沒 `AddPandemicRegion` 退回 aura 並記 `_errors`。
- 手動路／預覽：`Shared_SetPandemicNow` 用最後 30% 近似，`Shared_SetupGlow` 在 pandemic 時機不主動 StartGlow；rect／block 的 OnHide 用 `SetScript` 設在 CreateAura_* 建立當下（之後的 HookScript 不受影響）。
- 待實機驗證：四種類型窗口內亮、離開消失；Pixel 的 MaskTexture 沒交出去（理論上無影響）；拖顏色（外觀鍵）對已交出去的貼圖重上色不報錯；Proc 靠引擎 Play 才亮。

## 發光區段推廣到所有有發光的指示器（2026-09-29，未實機驗證）

`glowSection`（容器路：buff icon／icons、buff rect／block、buff bar／bars、四條內建冷卻列，三個時機）／`glowSection:manual`（手動路：debuff icon／icons、debuff bar／bars、blocks、debuff rect／block，無損刷新項反灰、存了 pandemic 開頁改 aura），同一顆 widget 實例，`SetDBValue(g, timing, allowPandemic)`。不套的：`glow` 型、targetedSpells、raidDebuffs 逐法術發光。預設值全部改「一般」＋時機「無」（`Indicator_Defaults`、治療者在 `Indicator_DefaultSpells`、**內建冷卻列在 `Layout_Defaults.lua`**）。手動路：BarIcon 沒開倒數字時用 `BarIcon_OnUpdate_Glow` 補 tick；Bar 的 OnHide 用 HookScript（`Cell.CreateStatusBar` 已 SetScript）；列型用 `I.Glow_SetTimingForChildren` 轉發；`IsPreview` 讀自己再讀父框。**12.1 內建冷卻列的預覽子框是 BorderIcon（SetupGlow 空函式），預覽看不到發光，實機才有**。

## 快速施法（Utilities/QuickCast.lua）也改走容器（2026-11-30，未實機）

外圈／內圈／增益發光原本是手動掃描，光環受限時整個跳過 → 戰鬥中沒有倒數。現在每顆按鈕一個自有 host ＋ 一個 AuraContainer、
三個 `AddAuraSlot`（outer／inner 用 `HELPFUL|PLAYER`、glow 用 `HELPFUL`，都靠 `includeSpellIDs`），Cooldown 在 initializeFrame 裡建好交 `SetDurationCooldown`。
- **設定存的是施放 ID、includeSpellIDs 要光環 ID**（先見 409311 → 410089）：共用對照表 `F.ExpandAuraIDs`（2026-12-15 起，見 [[wow-cast-id-vs-aura-id]]）＋脫戰時用名字學到的 ID 存 `CellDB["quickCastAuraIds"]`，學到新的就重建。
- 設定（法術／顏色／大小）變了＝簽章變了＝丟掉舊容器重建；換人只 `SetUnit`＋彈 host。戰鬥中一律延到 PLAYER_REGEN_ENABLED。
- 放棄的：內圈在外圈沒亮時放大填滿、增益發光隨剩餘時間變淡（都要讀秘密）。設定頁的預覽按鈕仍走手動假計時。
- **症狀→病因：「暴雪團隊框跟 Cell 同時出現（沒被藏掉）」＝ Cell 登入流程中途報錯**（2026-11-30）。藏暴雪框排在登入那一串的後面，
  前面任何一處丟錯整串就斷；那次是 `QuickCast_UpdateInRange` 拿 `UnitInRange` 的秘密布林去 `if`（從 `CheckUnit` 一路叫上來）。
  看到這個症狀先開 BugSack 找 Cell 的錯，別去查 hider。秘密布林改交 `SetAlphaFromBoolean(ir, 1, 0.25)`、秘密名字原樣 `SetText`。
