---
name: wow-auracontainer-unitflags-full-rebuild
description: 玩家自己的 UNIT_FLAGS／UNIT_FACTION 一來，所有帶 spellID 候選過濾（includeSpellIDs／excludeSpellIDs）的 CustomAuraContainer 全部整個重掃——暴雪原始碼寫死的；團隊框架幾百個容器同一幀重掃＝一幀多 20～30 毫秒，而且不在任何插件的 Lua 函式裡
metadata:
  type: reference
---

暴雪原始碼（`Blizzard_AuraContainer`，live，2026-12-11 讀的）：

```lua
-- Blizzard_AuraContainerUtil.lua  AppendCandidateFilterUnitEvents
if candidateFilters.includeSpellIDs ~= nil or candidateFilters.excludeSpellIDs ~= nil then
    -- UNIT_FLAGS and UNIT_FACTION invalidate UnitCanAssist checks.
    AddUnitEventRegistration(unitEvents, "UNIT_FLAGS", "player")
    AddUnitEventRegistration(unitEvents, "UNIT_FACTION", "player")
    if unitToken ~= "player" then …同兩個事件再登記在 unitToken 上… end
end
-- Blizzard_CustomAuraContainer.lua
local FullAuraRefreshEvents = { PLAYER_ENTERING_WORLD, PLAYER_LEAVING_WORLD, PLAYER_REGEN_DISABLED, PLAYER_REGEN_ENABLED,
                                PLAYER_SPECIALIZATION_CHANGED, UNIT_FACTION, UNIT_FLAGS }
function CustomAuraContainerPrivateMixin:OnEvent_Intrinsic(event, ...)
    if FullAuraRefreshEvents[event] then self:UpdateAllAuras() end      -- FullAuraRebuild：重掃＋重配框＋重排
end
```

⇒ **只要容器裡有任何一個群組／格的 candidateFilters 帶 `includeSpellIDs` 或 `excludeSpellIDs`，它就聽「玩家自己」的 UNIT_FLAGS**；
玩家的旗標一變，**每一個**這種容器（不管它綁的是誰）下一幀都整個重掃。登記只在容器看得見且啟用時成立。
（PLAYER_REGEN_* 那幾個只有 ProcessAura 政策的容器才登記。）

**實測（首領戰記錄器，2026-12-11，28～30 人）**：玩家的 `UNIT_FLAGS` 在自己開爆發／用飾品那幾下會來（一分鐘一輪、三秒內三四次，開戰時也有），
每來一次 Cell 那一幀多 22～32 毫秒（每場 20～50 幀）；MiliUI_UnitFrames 同一幀 +2～3、MCDM +1～2（它們帶 spellID 過濾的容器少）。
**指紋**：帳單點名某支插件十幾二十毫秒，但函式級名冊裡它的每一顆 Lua 函式都只有一兩毫秒（重掃跑在容器的 intrinsic 處理器裡，
是暴雪的 Lua、算在容器主人頭上，`GetScript` 拿不到）；前一幀的事件有 `UNIT_FLAGS:2`（player ＋ raidN 兩個 token）；有容器的插件同一幀一起升高。

**How to apply:**
- 成本 ≈（帶 spellID 候選過濾、看得見且啟用的容器數）× 每顆重掃約 0.1 毫秒。要降只能減少這種容器：
  能用 filter 字串 token 表達的（[[wow-121-aura-filter-vocabulary]]）就不要用 spellID 名單；每顆單位按鈕都掛的那種最貴（Cell 的減益列黑名單走 `excludeSpellIDs`，每格一顆）。
- 插件端攔不到也延不了（intrinsic 處理器在安全端）。
- 查效能時看到「帳單有、函式沒有」先想到這條，不要再去翻計時器與掛勾（2026-12-11 為了它接了 Cell 探針、記錄器加了計時器登記，結論是都不在那裡）。
- **Cell 的實際數量（2026-12-12 對使用者的「團隊」版面，三個版面都一樣）**：每格 4 顆帶法術 ID 名單的容器——外部減傷、自身減傷
  （buff 模式、內建清單走 `includeSpellIDs`）、減益列（黑名單 15 個走 `excludeSpellIDs`）、Healers（自訂增益、只看我放的、82 個法術）；
  30 人＝120 顆（照設定推的；`/cab audit` 那次團隊已經散了，只數到 4 顆，沒驗到），每顆重掃約 0.2 毫秒。
  驅散、重要減益（中央）、控場不帶名單，不在裡面。使用者沒有自訂過外部／自身減傷清單。
- **`/cab audit`（`AD.FlagAudit`，結果存 `CellDB.auraFlagAudit`）2026-12-12 的對照（build 71401）**——Cell 的清單比暴雪的分類寬很多：
  - 外部減傷清單 37 個，暴雪標 `EXTERNAL_DEFENSIVE` 的只有 8 個（保護祝福、犧牲祝福、痛苦鎮壓、守護聖靈、鐵樹皮術、氣繭護體、抗咒祝福、時間擴張）；
    沒標的 29 個是團隊減傷（精通光環、反魔法力場、真言術：壁、振奮咆哮、靈魂連結圖騰、黑暗…）與功能法術（自由祝福、注入能量、根基圖騰…）。
  - 自身減傷清單 62 個，暴雪標 `BIG_DEFENSIVE` 的 27 個；沒標的 35 個多半是小減傷／坦克主動減傷（漸隱術、佯攻、閃避、法術反射、符文武器幻舞…）。
  - 保護祝福兩個旗標都有 ⇒ 兩列都改 token 時要互斥（`EXTERNAL_DEFENSIVE|!BIG_DEFENSIVE` 那種寫法）。
  - 四條 token 字串在這個 build 都合法：`HELPFUL|EXTERNAL_DEFENSIVE`、`HELPFUL|BIG_DEFENSIVE`、`HELPFUL|EXTERNAL_DEFENSIVE|!BIG_DEFENSIVE`、`HELPFUL|PLAYER|RAID_IN_COMBAT`。
  - Healers 清單 82 個：`GetVisibilityInfo(RaidInCombat)` 有自訂規則的 56 個、沒有的 26 個。
- 不少清單就能省的兩招：兩列減傷合成 Cell 內建的「Externals + Defensives」一列（每格少一顆）；輸出職業另開版面關掉 Healers 列（每格少一顆）。
  減益列的黑名單沒有 token 可以代替。**換哪幾個由使用者選，還沒定**。
- 觸發的動作還不確定。當時那隻角色是**破滅喚能師**（一度誤判成神聖聖騎、猜神聖戰馬——那是存檔裡另一隻角色的自動切換設定，錯的）；
  時間規律是三秒內四次、兩兩相隔約 1.5 秒，一分鐘一輪，開戰也有。

- **別家團隊框一樣中**（2026-12-12 讀 `Interface/tmp/EUIStandaloneRaidFrames` 的原始碼，沒實測）：EUI 的減益管理員每一筆 record 都無條件掛
  `excludeSpellIDs`（「永遠隱藏」名單＋預設開的隱藏疲憊；空表也算，暴雪只看是不是 nil），增益管理員的指示器走 `includeSpellIDs`，
  整個專案沒有任何一處提到這條 UNIT_FLAGS 規則 ⇒ 機制相同，嚴重程度看它每格幾顆容器，沒量過。這是暴雪容器的通則，不是 Cell 的寫法問題。
- **Nucleus（NeeRgY 的團隊框，`Interface/tmp/Nucleus` 2.0.0）也一樣中**（2026-12-13 讀原始碼，沒實測）：一列一顆容器、一顆容器多個 group。
  預設開的四列裡三列帶名單——減益列無條件 `excludeSpellIDs`（疲憊類 8 個）、自身減傷 `includeSpellIDs`（57 個）、外部減傷 `includeSpellIDs`（24 個）；
  驅散列用 `includeDispelTypes` 不算。30 人團約 90 顆（我們的 Cell 設定約 120）。它也有「改用暴雪分類」（`useFilter`）與「兩列合一」（`defext`）兩個選項，
  預設都關、照樣用名單 ⇒ 它的作者同樣判斷暴雪旗標不夠用。更新記錄與程式都沒提 UNIT_FLAGS。授權是 All Rights Reserved（不得散佈、含部分）：只能學做法，不能搬碼進公開 repo。
- **「脫戰後分幀」Cell 早就有**（2026-12-13 對照 Nucleus 的更新記錄後查的）：`AuraDisplay.lua` 的脫戰佇列每幀 8 毫秒預算（`AD.FLUSH_BUDGET_MS`，建容器／補宣告／重套樣式），戰後補彈延後 1 秒、每幀 10 顆（`SETTLE_PER_TICK`）、只在這場出現過秘密值才跑。脫戰那一幀沒分掉的只剩每顆按鈕的 `UnitButton_UpdateLeader`（很輕）。**首領戰記錄器停在 ENCOUNTER_END，脫戰後那幾秒沒有資料**——要知道戰後還卡不卡，得先讓記錄器多錄一段尾巴。

相關：[[wow-121-aura-containers]]、[[project-cell-auracontainer-rewrite]]、[[project-miliui-perf-tab]]、[[wow-121-identity-gate-failopen]]
