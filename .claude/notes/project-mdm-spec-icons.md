---
name: project-mdm-spec-icons
description: MiliUI_DamageMeters「米利風格」專精圖示（40 張）＋頭像卡片＋裝等：產圖流程、授權界線、使用者拍板的決定、接進插件的位置、實機狀態
metadata:
  node_type: memory
  type: project
  originSessionId: 638e67d3-5cb3-4184-bfca-b8bd6875910b
  modified: 2026-10-22T16:22:12.475Z
---

2026-10-13～14 為 MiliUI_DamageMeters 做了一套自製專精圖示（NGA 玩家嫌暴雪專精圖示醜、要求可自訂），40 張全部定案並接進插件（9c8b55005），**圖示樣式預設改成米利風格**（`iconStyle = "mili"`，DB v5 遷移：還是舊預設 spec 的改 mili）。

**流程與腳本**：`miliui-damagemeter-spec-icons` 技能（`key.py` 去背／`board.py` 預覽板／`normalize.py` 統一大小／`overview.py` 總覽，另有 `gen.py` 是 API 版、付費後才能用；主題定案表 `subjects.md`、去背硬規則表）。原始 JPEG 與中間檔在 gitignore 的 `tmp/spec-icons/`，**不要刪原檔**（去背腳本改了要拿原檔重跑）。

**產圖**：使用者在 Gemini 網頁版手動產（API 金鑰是免費方案，圖片模型額度 limit 0）。我負責寫完整提示詞（使用者直接複製，要給整段不要給片段；風格段全文在 `gen.py` 的 `STYLE`）、跑預覽板、給建議。要原檔不要截圖（截圖帶介面圓角、洋紅偏淡）。

**授權界線**：不把任何第三方圖示餵給模型，風格與構圖只用文字描述；公開 repo 的文件不寫「參考哪套圖示」。使用者自己產的圖、遊戲截圖可以上傳給 Gemini 當參考。

**使用者拍板的設計決定**：
- 圖檔一律透明背景；遊戲內深底用程式畫（`Meter/Data.lua` 的 `IconBg`，懶建在圖示同一父層低一個 sublevel，不必改建列的程式）。
- 小尺寸可辨識是第一判準：黑色主體在深底上會消失；多隻動物要分色。
- **輪廓外不能有半透明光芒／光暈**：白光疊洋紅底就是粉紅，腳本救不回來，提示詞要寫明光只能在黑框內，否則重產。
- 紫色主體用綠底；綠色主體用洋紅底（`key.py` 從四角自動判斷底色）。主體裡有粉紅／桃紅也會被洋紅底吃成半透明，但**小面積的粉色配件使用者可以接受**（神聖聖騎的粉緞帶定案了），先出預覽板讓使用者判斷，別直接否決。
- 使用者常要求「照某張參考圖的感覺、八五成像」：構圖與主要元素照著，換掉兩三個細節。不喜歡：人類感太重的臉、章魚觸手感的頭髮／煙、圖騰上的人臉。

**接進插件的位置**：
- `C_DamageMeter` 的 source 只給 `specIconID`（圖示 fileID），沒有 specID、沒有裝等。`D.SpecInfo(specIconID)` 第一次用到時掃 `GetSpecializationInfoForClassID` 建 fileID→專精表；檔名用 `SPEC_KEYS[classFile][i]`，**i 是暴雪的專精順序**（不寫死 specID）。暴雪改某職業的順序，這張表要跟著改，否則圖錯位到同職業別的專精。
- **暴雪常常不給別人的 `specIconID`**（實測 2026-10-14 `/mdm debug`：同隊、距離遠的兩位隊友都是 nil，只有自己有）。專精一律走 `D.SourceSpec(src, specMap)`：先 specIconID，沒有就查觀察快取（觀察時順便讀 `GetInspectSpecialization`；脫戰自動排隊問隊友，每 2 秒一個、`UnitIsVisible` 看不到的先跳過、全部問完就停、戰鬥中暫停）。
- **專精要照分段查，不是查「他現在」**（2026-10-23）：一王冰 DK 打、之後換穢邪，舊版切回一王也畫穢邪（技能明細是暴雪逐段存的、沒錯，錯的只有我們補的圖示）。`ItemLevel.lua` 的分段快照：`live` 專精表在 `DAMAGE_METER_COMBAT_SESSION_UPDATED`（arg2＝目前那段的 sessionID，總計那發是 0）第一次看到某段時綁給它並凍結，之後有人**換**專精才 copy-on-write；綁的時候還不知道的人，第一次問到就補進每一張缺他的表。查表 `IL.SpecMap(sessType, sessID)`：歷史分段查它綁的、「目前」查 `currentSessionID` 綁的、總計查 live。只放記憶體（/reload 後舊分段退回 live）。長條的圖示備忘比**解析出來的專精**（取代舊的 `D.specGen`）—— 這樣切分段、同職業兩人換排名都會重畫；戰鬥中 GUID 秘密解不出來就沿用上一次畫的。卡片（展開頁、滑過預覽）把 sessType／sessID 放進 src 一起帶。
- 換專精（`PLAYER_SPECIALIZATION_CHANGED`）：只處理快取裡有的人，清掉專精、重畫、`IL.Request` 馬上重問（不等掃描的 2 秒）；arg1 秘密就認不出是誰（記一筆）。`/mdm debug` 的 `spec snapshots:` 段印 current／bound 數、最近 12 筆專精事件，每列印 `inspectSpec`（現在）與 `segSpec`（那一段）。**實機未驗**：sessionID 在戰鬥中是不是明碼（秘密的話 `current=nil bound=0`，行為退回舊版）、隊友換專精事件到底有沒有送到。
- **還不知道專精時顯示職業圖示，不猜**（使用者拍板 A）。有同類插件的做法是退成該職業第一個專精的圖＝會畫錯（懲戒騎顯示成神聖），我們不學。2026-10-16 職業圖示 13 張已做（`Media/Class/<classFile 小寫>.png`，75b6af626），mili 樣式的職業退路已改用它；`class` 樣式仍是暴雪職業圖。術士職業圖的紫火焰在洋紅底被吃掉，用 `key.py --fill-enclosed` 救回。2026-10-16 同日野性德魯伊換火焰獅頭、防護聖騎換金盾獅頭（9a0bccd16）——這兩張與職業 13 張都跟第三方參考圖集幾乎一致，已提醒授權風險，使用者決定直接用。
- **`specIconID` 戰鬥中是秘密值**（實測 2026-11-06：`Rows.lua` 拿它跟備忘比，每次重畫丟一個錯；文件標 NeverSecret 不可信）。列的圖示備忘只放明碼（職業過 `D.SafeClass`、秘密的 specIconID 那一趟不比）；看不見專精時沿用上一次畫的，職業變了才重畫並把備忘記成 nil。自己那一列不在觀察快取裡，`D.SourceSpec` 最後退問「我現在的專精」（`isLocalPlayer`／卡片的 `isOwn`）。**未實機**。
- **戰鬥中認不出是誰 → 照職業推專精**（2026-12-08，NGA 回報「選專精圖示，一開打整排變職業圖、脫戰又變回來」）。成因：12.1.7 把 `specIconID` 從 `NeverSecret` 改標 `SecretValue`（[[wow-1217-api-changes]]），戰鬥中列的 GUID 本來就是秘密值，specIconID 與觀察快取兩條路一起斷。戰鬥中列上的明文只剩 `classFilename`／`isLocalPlayer`；但**隊友 unit token 的 `UnitGUID`／`UnitClassBase` 戰鬥中是明文**（身分受限的是隊伍以外的單位），所以 `ItemLevel.lua` 記隊友名單 `[guid]=classFile`，`IL.SpecByClass(map, wide, classFile)`：同職業的隊友專精全部已知且一樣 → 就是那個專精；有人沒問到或專精不同 → nil（畫職業圖，不猜）。`D.SourceSpec(src, specMap, wide)` 四條路照順序：specIconID → GUID 查觀察快取 → 自己那列問 `PlayerSpec()`（**自己絕不能走到照職業推**，名單不含自己，會拿到同職業隊友的專精）→ 照職業推。先排掉不是隊友的列（`BlindClass`）：明碼 GUID 查不到（真的還沒問到）、`sourceCreatureID` 有值（當玩家顯示的追隨者 NPC）、`isLocalPlayer` 是秘密值、`sourceDisplayType`＝Enemy（PvP 清單敵我混排；讀不到時戰場／競技場一律不推）。兩份名單由 `IL.SpecMap` 的第二個回傳 `wide` 選：目前這一段用 `roster`（現在的隊友），總計與過去的分段用 `seen`（上次 `DAMAGE_METER_RESET` 之後待過隊伍的聯集——只看現在的隊伍會把離隊者畫成同職業接替者）。名單讀不到某位（資料沒到）時舊名單不縮水；NPC 隊友（`UnitIsPlayer` false）不進名單。`Rows.lua` 的圖示備忘拿掉「看不見就沿用上一次畫的」：長條照排名回收，推不出來正好是同職業多專精，沿用等於留著別人的圖。**殘留限制**：同職業、不同專精的隊友（團隊常見）戰鬥中那個職業仍畫職業圖，身分 API 上無解。離線測試 `Tests/SpecByClass_test.lua`；`/mdm debug` 每列多印 `guid=`、`classSpec=`，`spec snapshots` 多印 `roster=／seen=／pvp=`。**未實機**。沒做的：`spec` 樣式把秘密的 specIconID 直接交給 `SetTexture`（文件標 `AllowedWhenTainted`）——別人的常常是 0，會畫成空白，要先探針。
- 樣式退路：`mili` 對不到（秘密的 fileID、NPC、沒有圖檔）→ `spec`（暴雪專精圖示）→ 職業 sprite。戰鬥中 GUID 是秘密值查不了快取，只剩 specIconID。
- 頭像卡片 `Meter/Card.lua`（滑過預覽與展開頁標題共用：大圖示＋名字＋「專精 職業 · 裝等」）。右側兩格 `right1`／`right2` 各對一行，由宿主填（預覽：統計類型；展開頁：總量／返回提示）。**名字只讓位給 right1、第二行只讓位給 right2** —— 早期兩行都讓位給同一格，展開頁的總量很長就把名字擠成「米利丹…」（c40d42dde）。卡片高度從字級算，宿主的標題列跟著撐（bd47e1561，寫死高度在字調大時溢出，見 [[project-miliui-damagemeters]]）。
- 裝等 `Meter/ItemLevel.lua`：自己 `GetAverageItemLevel`；隊友 `NotifyInspect` → `INSPECT_READY` → `C_PaperDollInfo.GetInspectItemLevel`，快取 10 分鐘、兩次請求至少隔 1.5 秒、同一時間只等一個人；**別人發的觀察也收**（搭便車）、**不呼叫 `ClearInspectPlayer`**（INSPECT_READY 是廣播，後面的監聽者還要讀）、觀察視窗開著時不發（會換掉它的對象）、戰鬥中不發。
  ⚠ 這個檔上線第一天就少了 `local issecret = ns.Secret.IsSecret`（a19103de1），CI 抓不到這種「呼叫沒宣告的全域」，見 [[wow-luac-global-scan]]。

**實機狀態（2026-10-14）**：卡片與裝等都上過實機——滑過列與觀察回來兩條路徑都跑過（a19103de1 就是在那兩處報錯），標題列高度與兩行版面是 NGA 回報後修的（bd47e1561、c40d42dde）。`/mdm debug` 的 spec map 實機確認 40 個專精全對（噬滅 1480 → demonhunter-devourer）。**仍沒驗的**：觀察補專精（c90cde634）整條路、觀察節流 1.5 秒夠不夠（連發會整批沒回應）。

相關：[[project-miliui-damagemeters]]、[[wow-damagemeter-c-api-design]]
