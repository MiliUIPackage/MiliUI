---------------------------------------------------------------
-- MiliUI Fix: 裝備彈出列超過一頁（21 件以上）就報錯、整列畫不出來
-- Author: Mili
--
-- 症狀：催化器（物品轉換）、物品升級、角色面板的裝備彈出列，可選的物品超過 20 件時
--   `Blizzard_FrameXML/EquipmentFlyout.lua:271: attempt to index field
--   'PageTurnIndicatorLeft' (a nil value)`，彈出列的按鈕沒更新。
--
-- 成因（暴雪 bug，12.1.7 build 71138 起）：`EquipmentFlyout_UpdateItems` 改寫了換頁列，
--   多了四行
--       navFrame.PageTurnIndicatorLeft:SetEnabled(…)   navFrame.PrevPagePrompt:SetEnabled(…)
--       navFrame.PageTurnIndicatorRight:SetEnabled(…)  navFrame.NextPagePrompt:SetEnabled(…)
--   但 EquipmentFlyout.xml 的 NavigationFrame 沒有這四個子物件（只有 PrevButton／
--   NextButton／兩個 FontString）。只有一頁時走 `navFrame:Hide()` 不會碰到，
--   所以要 21 件以上才炸。報錯發生在畫按鈕的迴圈之前，整列因此不更新。
--
-- 修法：缺哪個就補一個只有 `SetEnabled` 空函式的替身。暴雪哪天補上 XML，
--   這裡看到欄位已經在就不動。
--
-- ⚠ 這是在暴雪框上寫欄位，換頁列那一段執行會帶 taint（只在超過一頁時讀到）。
--   沒有不寫欄位的修法（出錯的是暴雪函式自己的索引）；彈出列按鈕點下去走的
--   拿取／裝備與 C_ItemInteraction 都不是保護函式，而不補的話這個情況本來就整個不能用。
---------------------------------------------------------------
local AddonName = ...
if AddonName ~= "MiliUI" then return end

local flyout = _G.EquipmentFlyoutFrame
local nav = flyout and flyout.NavigationFrame
if not nav then return end

local stub = { SetEnabled = function() end }

for _, key in ipairs({
    "PageTurnIndicatorLeft", "PrevPagePrompt",
    "PageTurnIndicatorRight", "NextPagePrompt",
}) do
    if nav[key] == nil then
        nav[key] = stub
    end
end
