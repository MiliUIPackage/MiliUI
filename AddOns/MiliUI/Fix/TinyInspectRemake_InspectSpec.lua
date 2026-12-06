------------------------------------------------------------
-- MiliUI Fix: TinyInspect-Remake 觀察到自己時專精變成空白
--
-- 症狀：小隊裝等報告裡自己那行印成「290.9 名字 ()」——括號空著。
--
-- TinyInspect 的觀察流程是「NotifyInspect 時記下 unit → INSPECT_READY 後 0.1 秒用那個 unit
-- 叫全域 GetInspectSpec(unit)」，結果寫進 data.spec，再由 UNIT_INSPECT_READY 蓋到小隊／團隊
-- 名單上同 GUID 那一筆。原版 GetInspectSpec 有兩個毛病：
--   1. **只認字面上的 "player" 是自己**。NotifyInspect 是全域掛勾，別家插件發的觀察它也收——
--      MRT 用角色名排觀察佇列（連自己也排）、滑鼠提示是 "mouseover"、對自己按觀察是 "target"。
--      這些 token 指到自己時它改去問 GetInspectSpecialization，拿到 0，回 ""，
--      自己那筆原本由 GetSpecializationInfo 填好的專精就被蓋成空字串。
--   2. **查不到就回 ""**，而不是「不知道」。觀察資料被別家插件的下一個 NotifyInspect 換掉
--      （Cell 的 LibGroupInfo 每 0.25 秒一個）時，專精讀到 0、但物品連結還在快取裡，
--      裝等照樣算得出來 ⇒ 已知的專精被空字串蓋掉。
--
-- 這裡把全域換成：認 GUID 判斷是不是自己（自己一律讀自己的專精）、別人問不到就沿用
-- 這個 GUID 上次問到的、真的沒有就回 nil（呼叫端全都接受 nil：小隊報告不印括號、
-- 團隊名單印空白、滑鼠提示 `spec or ""`）。
--
-- 掛法：TinyInspect 在 InspectCore.lua 定義全域 GetInspectSpec，同檔 INSPECT_READY 的排程
-- 每次都用全域名字去叫 ⇒ 它載入後換掉全域就生效，不必改它的檔案（上游更新不會洗掉）。
-- MiliUI 照字母先載入，所以等 ADDON_LOADED。
------------------------------------------------------------
local AddonName, _ = ...
if AddonName ~= "MiliUI" then return end

local TARGET = "TinyInspect-Remake"

local issecretvalue = issecretvalue or function() return false end
local SpecInfo = C_SpecializationInfo or {}

local function Plain(v)
    if v == nil or issecretvalue(v) then return nil end
    return v
end

-- 12.1：身分受限的單位 UnitGUID 是秘密值；unit 本身也可能是秘密字串 ⇒ 一律 pcall＋丟秘密
local function GUIDOf(unit)
    if unit == nil or issecretvalue(unit) then return nil end
    local ok, guid = pcall(UnitGUID, unit)
    return ok and Plain(guid) or nil
end

local function OwnSpecName()
    local getSpec = SpecInfo.GetSpecialization or GetSpecialization
    local getInfo = SpecInfo.GetSpecializationInfo or GetSpecializationInfo
    if not (getSpec and getInfo) then return nil end
    local index = getSpec()
    if not index or index == 0 then return nil end
    local _, name = getInfo(index)
    if name and name ~= "" then return name end
end

local function InspectSpecName(unit)
    local getInspect = SpecInfo.GetInspectSpecialization or GetInspectSpecialization
    if not (getInspect and GetSpecializationInfoByID) then return nil end
    local ok, specID = pcall(getInspect, unit)
    specID = ok and Plain(specID) or nil
    if type(specID) ~= "number" or specID <= 0 then return nil end
    -- 性別：暴雪觀察視窗也照傳（有些語系的專精名分性別）
    local okSex, sex = pcall(UnitSex, unit)
    sex = okSex and Plain(sex) or nil
    local _, name = GetSpecializationInfoByID(specID, sex)
    if name and name ~= "" then return name end
end

local lastKnown = {}   -- [guid] = 專精名：觀察資料被換掉時的退路

local function SafeInspectSpec(unit)
    local guid = GUIDOf(unit)
    local name
    if unit == "player" or (guid and guid == UnitGUID("player")) then
        name = OwnSpecName()
    else
        name = InspectSpecName(unit)
    end
    if guid then
        if name then lastKnown[guid] = name else name = lastKnown[guid] end
    end
    return name
end

local function Install()
    GetInspectSpec = SafeInspectSpec
end

if C_AddOns.IsAddOnLoaded(TARGET) then
    Install()
else
    local f = CreateFrame("Frame")
    f:RegisterEvent("ADDON_LOADED")
    f:SetScript("OnEvent", function(self, _, name)
        if name ~= TARGET then return end
        Install()
        self:UnregisterEvent("ADDON_LOADED")
    end)
end
