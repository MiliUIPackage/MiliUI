------------------------------------------------------------
-- 外部來源：MRT 統計時間軸的「預測」
--
-- MRT 自帶整場首領時間軸的統計（Plans/MRTData.lua 讀成 MD.Events）。開戰後照同難度那份統計，
-- 每個還沒發生的施放放一筆，到期時間＝開戰時間＋統計秒數。只在首領戰中有；同難度沒有統計就沒有資料。
-- ⚠ 這是統計不是真的：轉階段的時間每場會漂，越後面越不準。
--
-- 跟 Identify 共用同一場（I.Fight()：events、claimed、start）：
--   * 開戰時 Identify 挑好同難度那份 → FightStarted
--   * Identify 的 MRT 對時認出「這一條暴雪事件就是第 i 次」→ MRTClaimed：那一次已經有暴雪的那條了，
--     預測改成跟著它（nativeID＋暴雪的到期時間）——暴雪有勾時合併規則就不畫它，沒勾就照暴雪的時間畫
--   * 結束 → FightEnded 清空
------------------------------------------------------------
local _, ns = ...

local SRC = ns.Sources
local MD = ns.MRTData

local SOURCE = "mrt"

local active = false
local scratch = {}

local function Build()
    local fight = ns.Identify.Fight()
    if not fight or not fight.events then return end
    local now = GetTime()
    SRC.Batch(function()
        for i, ev in ipairs(fight.events) do
            local due = fight.start + ev.t
            if not fight.claimed[i] and due > now then
                if not ev.name then ev.name, ev.icon = MD.SpellInfo(ev.spell) end
                wipe(scratch)
                scratch.name = ev.name
                scratch.icon = ev.icon
                scratch.spell = ev.spell
                scratch.duration = ev.t
                scratch.expires = due
                scratch.trash = false        -- 只有首領戰資料（設定頁也沒有小怪那一格）
                SRC.Upsert(SOURCE, i, scratch)
            end
        end
    end)
end

ns.RegisterCallback("FightStarted", "sourceMRT", function()
    if not active then return end
    SRC.RemoveAll(SOURCE)
    Build()
end)

ns.RegisterCallback("FightEnded", "sourceMRT", function()
    SRC.RemoveAll(SOURCE)
end)

ns.RegisterCallback("MRTClaimed", "sourceMRT", function(index, brec, due)
    if not active then return end
    local rec = SRC.Get(SOURCE, index)
    if not rec then return end
    rec.expires = due
    SRC.SetNative(SOURCE, index, brec.id)
end)

SRC.Register(SOURCE, {
    Installed = function() return MD.Available() end,
    Start = function()
        active = true
        Build()        -- 首領戰中才啟動也接得上
    end,
    Stop = function()
        active = false
    end,
    Active = function() return active end,
})
