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
- **Cell 的實際數量（2026-12-12 對使用者的「團隊」版面）**：每格 4 顆帶法術 ID 名單的容器——外部減傷、自身減傷（buff 模式、內建清單走 `includeSpellIDs`）、
  減益列（黑名單 15 個走 `excludeSpellIDs`）、Healers（自訂增益、只看我放的、82 個法術）；30 人＝120 顆，每顆重掃約 0.2 毫秒。
  驅散、重要減益（中央）、控場不帶名單，不在裡面。使用者沒有自訂過外部／自身減傷清單。
- 可能的替代：外部減傷 → `HELPFUL|EXTERNAL_DEFENSIVE`、自身減傷 → `HELPFUL|BIG_DEFENSIVE`、Healers → `HELPFUL|PLAYER|RAID_IN_COMBAT`
  （MUF 的隊伍框已經選了旗標這條路）；減益列的黑名單沒有 token 可以代替。**換不換、換哪幾個還沒決定**——
  先用 `/cab audit`（`AD.FlagAudit`，結果存 `CellDB.auraFlagAudit`）看清單裡哪些法術暴雪沒標，再給使用者選。
- 觸發的那個動作很可能是神聖戰馬（坐騎旗標開、關各一次，兩次充能＝三秒內四次；使用者是神聖聖騎）——推測，沒問過。

相關：[[wow-121-aura-containers]]、[[project-cell-auracontainer-rewrite]]、[[project-miliui-perf-tab]]、[[wow-121-identity-gate-failopen]]
