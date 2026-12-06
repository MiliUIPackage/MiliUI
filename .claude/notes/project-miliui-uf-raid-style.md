---
name: project-miliui-uf-raid-style
description: MiliUI_UnitFrames 隊伍框「團隊風格」樣式、重要減益／減傷兩個多組光環元件、隊伍框包含自己（2026-12-06）的架構要點與未實機項目
metadata:
  node_type: memory
  type: project
  originSessionId: 64f98869-e7a3-467e-a6fa-735f6671b945
  modified: 2026-12-06T03:23:01.563Z
---

2026-12-06 做的，起因是 CurseForge 玩家（補師）希望隊伍框有團隊風格、橫排在畫面中央、框上只留重要的增益減益。
三階段各由 Opus 實作、我驗收（[[feedback-plan-opus-verify-workflow]]）。**全部未實機。** 相關：[[project-miliui-uf-party-styles]]。

**重要減益 `important`／減傷 `defensives`**（只有隊伍框的預設值有這兩個鍵；DB v42）
- `Elements/Auras.lua` 從「一個元件一組」改成一個元件一份規格（`ELEMENT_SPECS`），可宣告多組 AuraGroup。元件清單唯一來源是 `Core/DB.lua` 的 `ns.AURA_ELEMENTS`／`AURA_KIND`／`AURA_ROW`。
- 宣告哪幾組與預算是純函式 `Core/AuraRecords.lua`（照我們 fork 的 Cell 中央「重要減益」：short／bossrole／priority／cc／raid／dispel，宣告順序＝優先權、只否定有開的類別；預算第一個彈性組拿 num、其餘各 1 ⇒ num 3 最多 7 顆）。減傷用引擎 token `BIG_DEFENSIVE`＋`EXTERNAL_DEFENSIVE|!BIG_DEFENSIVE`（Cell 是法術 ID 白名單，我們沒照抄）。
- **真正的置中做不到**（[[wow-121-aura-containers]]）⇒ `centerOn`：0＝x 是左緣；n＝x 是前 n 顆的中點（1＝Cell 的行為）。團隊風格用 2（我的決定）。
- 首領「!」、可驅散「+」角標都移植了；「+」的學派集合進簽章，登入時天賦還沒好會在一秒後重建一次（每次登入多幾顆刪不掉的舊容器）。
- 身分閘（離線／看不見的單位把那排 alpha 設 0，因為引擎會整包丟掉 candidateFilters ⇒ 多組重複畫）、戰後補彈，都只掛在一排式元件。
- 樣式沒自己擺的，`Styles.PlaceAuraRows` 讓重要減益接手該樣式減益列的位置；自己擺的把 id 加進 `Styles.OWN_AURA_ROWS`（目前 token、raid）。
- **v42 遷移（使用者同意）**：隊伍框減益列還是原廠 ⇒ 關掉（預設也改成關）；動過的 ⇒ 減益列不動、**重要減益先關**（我驗收時改的：預設位置跟減益列同一處，兩排會疊）。
  `Styles.Rebase` 的 Merge 多一條：樣式新給的子表而存檔已有一部分 ⇒ 舊基準當空表逐格併。
- 沒做：原本的減益列不會扣掉重要減益已顯示的類別（兩邊都開會重複）。

**隊伍框包含自己**（`frame.includeSelf`／`selfFirst`／`selfWhenSolo`，都在 PRESERVE，沒遷移）
- 自己那格的框鍵是 `partyplayer`（單位仍是 player）、它的目標條 `partyplayertarget`（單位 target、設定共用 partytarget）。
  每個框有 `uf.frameKey`（`ns.frames`／事件追蹤器／Metro 鍵都用它）與 `uf.selfSlot`；兩個新框鍵**不進 `ns.UNITS`／`KEY_TOKENS`**（錨定配對靠它），要「所有框」走 `ns.FRAME_KEYS`。
- 排第幾格是純函式 `Core/PartySelf.lua` 的 `PS.StackIndex`；`uf.stackIndex`＝版面、`uf.tokenIndex`＝錨定配對。人數變動在戰鬥中只改欄位、脫戰才重排。
- 自己那格不跟載具切換、不掛資源條；只在需要時才生框（功能沒開的玩家零成本）。

**樣式 `raid`（團隊風格）**：`Core/Styles/Raid.lua`。隊伍格 92×48、橫排間距 4，`STYLE_FORCE` 帶 growth／hSpacing／includeSelf／selfFirst（不帶 selfWhenSolo）；
其他單位一律走精簡條的排法；隊伍的目標貼每格正下方（92×24）。`CASTBAR_FIXED.raid = { party = true }`（表＝只限那些單位）。樣式庫卡片一律畫隊伍格並畫出三排光環小方塊。
離線出圖工具已支援新元件與 `scene_party_<樣式>.png`（隊伍橫排含自己＋目標條）。

**已知未解**：重要減益超過一排會換行凸出格子（讀不到顆數）；團隊風格改直排時自動步距沒算下方的目標條；名字只有 36 寬；token 樣式的增益列與目標條本來就會重疊（沒動）。
