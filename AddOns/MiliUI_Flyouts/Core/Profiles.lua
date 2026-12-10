------------------------------------------------------------
-- 設定檔（共用層 MiliUIDB 不做 profile，這裡自己疊一層）
--
-- 名稱
--   三個固定名稱＋任意自訂：
--     角色自己的   「名字 - 伺服器」（沒有伺服器名時只有名字）
--     職業         在地化職業名（同職業共用）
--     "Default"    所有角色共用（存檔裡固定英文，顯示時翻譯）
--   固定的三個在第一次被選到時才建立，內容是**當時設定檔的複本**。
--   自訂名稱最多 32 字（UTF-8 字數）、不分大小寫不得重複。
--   固定的三個不能改名；角色自己的不能刪（只能清空）；刪掉使用中的＝退回角色自己的。
--   改名留一筆 moved[舊名] = 新名，別的角色登入時順著找（最多 10 跳）。
--   所有操作戰鬥中一律拒絕（切設定檔要整套重新佈置，戰鬥中做不了）。
--   設定檔**只裝設定**（大小、外觀、行為、挑選鍵…）：彈出列是帳號層的清單＋每角色的使用記錄（Core/Store.lua，決策 J-1），
--   所以複製、從別的複製、清空、刪除都不會動到任何彈出列。
--
-- 為了離線測試，核心邏輯不直接碰 WoW API：
--   Profiles.Bind(sv, env) → mgr
--     sv   ＝ ns.db（帳號層那張表）
--     env  ＝ { charKey(), charName(), className(), classFile?(), inCombat(), newProfile(), onChange?(reason) }
--          classFile() 回職業代號（"MAGE"），記進 chars[…].class：「你的彈出列」頁的角色名上職業色
--          newProfile() 回一份全新設定檔（預設是 ns.DB.ProfileDefaults）
--   Profiles.Init() 用遊戲 API 組 env 再 Bind，結果放 ns.Profiles.mgr，並設好 ns.profile
--
-- mgr 的方法（回傳 ok, err；err 是錯誤代碼，Profiles.ErrorText(err) 轉成給玩家看的句子）
--   mgr:Char() → chars[角色鍵]（沒有就建）
--   mgr:Fixed() → own, class, "Default"
--   mgr:IsFixed(name) → bool
--   mgr:Resolve(name) → 最終名稱, 跳了幾次（順著 moved 走，最多 10 跳）
--   mgr:ActiveName() → name           目前角色在用的（會修正失效的指向）
--   mgr:Active() → profile table
--   mgr:List() → { name, … }          固定三個在前，其餘依名稱排序（不分大小寫）
--   mgr:Exists(name) → bool
--   mgr:Users(name) → { 角色顯示名, … }（不含自己）
--   mgr:Use(name)                     切換；固定名稱不存在就以目前內容複製一份
--   mgr:Create(name)                  新建空的並切過去
--   mgr:Copy(name)                    把目前的複製成新的並切過去
--   mgr:CopyFrom(src)                 用 src 的內容覆蓋目前的
--   mgr:Rename(newName)               改目前這份的名字
--   mgr:Delete(name)
--   mgr:Reset()                       清空目前這份（就地，參考不變）
-- 錯誤代碼：combat invalid long exists fixed own missing same
------------------------------------------------------------
local _, ns = ...

local Profiles = {}
ns.Profiles = Profiles

local type, pairs, ipairs, tostring = type, pairs, ipairs, tostring
local lower, gsub, gmatch = string.lower, string.gsub, string.gmatch
local tsort = table.sort

Profiles.DEFAULT = "Default"
Profiles.MAX_NAME = 32
Profiles.MAX_HOPS = 10

local function utf8len(s)
    local n = 0
    for _ in gmatch(s, "[^\128-\191]") do n = n + 1 end
    return n
end
Profiles.Utf8Len = utf8len

local function trim(s)
    return (gsub(s, "^%s+", ""):gsub("%s+$", ""))
end

-- 深拷貝（純資料）。共用層有一份，但這裡要能單獨離線載入，不靠 ns.MiliUIDB 也行
local function deepcopy(t)
    if type(t) ~= "table" then return t end
    local o = {}
    for k, v in pairs(t) do o[k] = deepcopy(v) end
    return o
end

local Mgr = {}
Mgr.__index = Mgr

function Profiles.Bind(sv, env)
    sv.profiles = sv.profiles or {}
    sv.chars = sv.chars or {}
    sv.moved = sv.moved or {}
    return setmetatable({ sv = sv, env = env }, Mgr)
end

function Mgr:Changed(reason)
    if self.env.onChange then self.env.onChange(reason) end
end

function Mgr:Fixed()
    return self.env.charName(), self.env.className(), Profiles.DEFAULT
end

function Mgr:IsFixed(name)
    local own, class, def = self:Fixed()
    return name == own or name == class or name == def
end

function Mgr:Char()
    local key = self.env.charKey()
    local c = self.sv.chars[key]
    if type(c) ~= "table" then
        c = {}
        self.sv.chars[key] = c
    end
    c.name = self.env.charName()
    if self.env.classFile then c.class = self.env.classFile() or c.class end
    return c
end

function Mgr:Exists(name)
    return type(name) == "string" and type(self.sv.profiles[name]) == "table"
end

function Mgr:Resolve(name)
    local hops = 0
    while type(name) == "string" and not self:Exists(name) and self.sv.moved[name] ~= nil
          and hops < Profiles.MAX_HOPS do
        name = self.sv.moved[name]
        hops = hops + 1
    end
    return name, hops
end

-- 不分大小寫比對既有名稱（含還沒建的固定名稱：它們隨時會被建出來）
function Mgr:Taken(name, except)
    local l = lower(name)
    for n in pairs(self.sv.profiles) do
        if n ~= except and lower(n) == l then return true end
    end
    local own, class, def = self:Fixed()
    for _, n in ipairs({ own, class, def }) do
        if n ~= except and lower(n) == l then return true end
    end
    return false
end

function Mgr:CheckName(name, except)
    if type(name) ~= "string" then return nil, "invalid" end
    name = trim(name)
    if name == "" or name:find("|", 1, true) then return nil, "invalid" end
    if utf8len(name) > Profiles.MAX_NAME then return nil, "long" end
    if self:Taken(name, except) then return nil, "exists" end
    return name
end

function Mgr:Create_(name, content)
    self.sv.profiles[name] = content or self.env.newProfile()
    return self.sv.profiles[name]
end

function Mgr:ActiveName()
    local c = self:Char()
    local own = self.env.charName()
    local name = self:Resolve(c.profile or own)
    if not self:Exists(name) then
        -- 指向的設定檔不在了：固定名稱就地建；自訂的（被刪了）退回自己的
        if name ~= nil and self:IsFixed(name) then
            self:Create_(name)
        else
            name = own
            if not self:Exists(own) then self:Create_(own) end
        end
    end
    c.profile = name
    return name
end

function Mgr:Active()
    return self.sv.profiles[self:ActiveName()]
end

function Mgr:List()
    local own, class, def = self:Fixed()
    local out, fixed = { own, class, def }, { [own] = true, [class] = true, [def] = true }
    local rest = {}
    for n in pairs(self.sv.profiles) do
        if not fixed[n] then rest[#rest + 1] = n end
    end
    tsort(rest, function(a, b)
        local la, lb = lower(a), lower(b)
        if la ~= lb then return la < lb end
        return a < b
    end)
    for _, n in ipairs(rest) do out[#out + 1] = n end
    return out
end

function Mgr:Users(name)
    local me, out = self.env.charKey(), {}
    for key, c in pairs(self.sv.chars) do
        if key ~= me and type(c) == "table" and self:Resolve(c.profile) == name then
            out[#out + 1] = tostring(c.name or key)
        end
    end
    tsort(out)
    return out
end

function Mgr:Use(name)
    if self.env.inCombat() then return false, "combat" end
    if type(name) ~= "string" then return false, "invalid" end
    name = self:Resolve(name)
    local cur = self:ActiveName()
    if name == cur then return true end
    if not self:Exists(name) then
        if not self:IsFixed(name) then return false, "missing" end
        self:Create_(name, deepcopy(self.sv.profiles[cur]))
    end
    self:Char().profile = name
    self:Changed("use")
    return true
end

function Mgr:Create(name)
    if self.env.inCombat() then return false, "combat" end
    local clean, err = self:CheckName(name)
    if not clean then return false, err end
    self:Create_(clean)
    self:Char().profile = clean
    self:Changed("create")
    return true
end

function Mgr:Copy(name)
    if self.env.inCombat() then return false, "combat" end
    local clean, err = self:CheckName(name)
    if not clean then return false, err end
    self:Create_(clean, deepcopy(self:Active()))
    self:Char().profile = clean
    self:Changed("copy")
    return true
end

function Mgr:CopyFrom(src)
    if self.env.inCombat() then return false, "combat" end
    src = self:Resolve(src)
    if not self:Exists(src) then return false, "missing" end
    local cur = self:ActiveName()
    if src == cur then return false, "same" end
    -- 就地覆蓋：各模組可能抓著 ns.profile 的參考
    local dst = self.sv.profiles[cur]
    for k in pairs(dst) do dst[k] = nil end
    for k, v in pairs(deepcopy(self.sv.profiles[src])) do dst[k] = v end
    self:Changed("copyfrom")
    return true
end

function Mgr:Rename(newName)
    if self.env.inCombat() then return false, "combat" end
    local cur = self:ActiveName()
    if self:IsFixed(cur) then return false, "fixed" end
    local clean, err = self:CheckName(newName, cur)
    if not clean then return false, err end
    if clean == cur then return true end
    local sv = self.sv
    sv.profiles[clean] = sv.profiles[cur]
    sv.profiles[cur] = nil
    -- 轉址：舊名指向新名；原本指向舊名的轉址也一起改，鏈不會越來越長
    sv.moved[clean] = nil
    for old, to in pairs(sv.moved) do
        if to == cur then sv.moved[old] = clean end
    end
    sv.moved[cur] = clean
    for _, c in pairs(sv.chars) do
        if type(c) == "table" and c.profile == cur then c.profile = clean end
    end
    self:Changed("rename")
    return true
end

function Mgr:Delete(name)
    if self.env.inCombat() then return false, "combat" end
    if type(name) ~= "string" then return false, "invalid" end
    name = self:Resolve(name)
    if not self:Exists(name) then return false, "missing" end
    if name == self.env.charName() then return false, "own" end
    local active = self:ActiveName()
    local sv = self.sv
    sv.profiles[name] = nil
    for old, to in pairs(sv.moved) do
        if to == name then sv.moved[old] = nil end
    end
    -- 別的角色指著它的，下次登入 ActiveName 會退回他們自己的
    if active == name then
        self:Char().profile = self.env.charName()
        self:ActiveName()
        self:Changed("delete")
    end
    return true
end

function Mgr:Reset()
    if self.env.inCombat() then return false, "combat" end
    local p = self:Active()
    for k in pairs(p) do p[k] = nil end
    for k, v in pairs(self.env.newProfile()) do p[k] = v end
    self:Changed("reset")
    return true
end

-- 設定檔頁的選單與按鈕狀態（A4；離線可測）
--   "use"      全部（固定三個就算還沒建也列，選了才建）
--   "copyfrom" 已經存在、不是目前這份
--   "delete"   已經存在、不是角色自己的
function Mgr:Choices(op)
    local cur, own = self:ActiveName(), self.env.charName()
    local out = {}
    for _, n in ipairs(self:List()) do
        if op == "use" then
            out[#out + 1] = n
        elseif self:Exists(n) and ((op == "copyfrom" and n ~= cur) or (op == "delete" and n ~= own)) then
            out[#out + 1] = n
        end
    end
    return out
end

function Mgr:CanRename()
    return not self:IsFixed(self:ActiveName())
end

------------------------------------------------------------
-- 給玩家看的錯誤句子
------------------------------------------------------------
function Profiles.ErrorText(err)
    local L = ns.L
    if err == "combat"  then return L["Can't change settings during combat"] end
    if err == "long"    then return L["Profile names can be up to 32 characters."] end
    if err == "exists"  then return L["A profile with that name already exists."] end
    if err == "fixed"   then return L["Built-in profiles can't be renamed."] end
    if err == "own"     then return L["Your character's own profile can't be deleted. Use Reset to clear it."] end
    if err == "missing" then return L["That profile doesn't exist."] end
    if err == "same"    then return L["That's the profile you're already using."] end
    return L["That isn't a valid profile name."]
end

-- 顯示名稱：固定的 "Default" 翻譯，其餘原樣
function Profiles.DisplayName(name)
    if name == Profiles.DEFAULT then return ns.L["Default"] end
    return name
end

------------------------------------------------------------
-- 遊戲那一側：組 env、綁定、維護 ns.profile
------------------------------------------------------------
local Secret = ns.Secret

-- 角色鍵：GUID；拿不到或是秘密值時用名字-伺服器（決策見 DESIGN.md §4）
local function CharKey()
    local guid = Secret.PlainText(UnitGUID and UnitGUID("player"))
    if guid and guid ~= "" then return guid end
    local name = Secret.PlainText((UnitName("player"))) or "?"
    local realm = GetRealmName and Secret.PlainText(GetRealmName()) or ""
    return name .. "-" .. realm
end

local function CharName()
    local name = Secret.PlainText((UnitName("player"))) or "?"
    local realm = GetRealmName and Secret.PlainText(GetRealmName()) or ""
    if realm ~= "" then return name .. " - " .. realm end
    return name
end

local function ClassName()
    local localized = Secret.PlainText((UnitClass("player")))
    return localized or ns.playerClass or "?"
end

-- 每次切換、清空、從別份複製之後：正規化目前這份、更新 ns.profile、通知各模組整套重新佈置
local function Refresh(reason)
    local p = Profiles.mgr:Active()
    ns.MiliUIDB.MergeDefaults(p, ns.DB.ProfileDefaults())
    ns.DB.NormalizeProfile(p)
    ns.profile = p
    if reason then ns.Fire("ProfileChanged", reason) end
end

function Profiles.Init()
    Profiles.mgr = Profiles.Bind(ns.db, {
        charKey = CharKey,
        charName = CharName,
        className = ClassName,
        classFile = function() return ns.playerClass end,
        inCombat = function() return InCombatLockdown() and true or false end,
        newProfile = ns.DB.ProfileDefaults,
        onChange = Refresh,
    })
    -- 彈出列清單綁目前角色（Store.Active() 從這裡拿；決策 J-1）
    ns.store = ns.Store.Bind(ns.db, CharKey())
    Profiles.mgr:Char()
    Refresh(nil)
end

-- 包一層：失敗時印出原因（設定頁與斜線指令共用）
function Profiles.Do(method, ...)
    local mgr = Profiles.mgr
    if not mgr then return false end
    local ok, err = mgr[method](mgr, ...)
    if not ok and err then ns.Print("|cffff5555" .. Profiles.ErrorText(err) .. "|r") end
    return ok, err
end
