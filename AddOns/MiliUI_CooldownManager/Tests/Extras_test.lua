------------------------------------------------------------
-- 小項（P5）的離線自我測試（不進 TOC，遊戲不會載入）
--
--   lua  AddOns/MiliUI_CooldownManager/Tests/Extras_test.lua
--
-- 覆蓋：
--   1. 自訂法術的距離／可用上色：優先序（ColorState）、暴雪常數讀得到／讀不到（StateColor）、
--      距離檢查開關與「暴雪也在查就不關」、範圍事件（明文才收、秘密值當讀不到）、未學會不上色
--   2. 自訂圖示：覆寫的判讀（IconOverrideOf：壞值／false／光環格）、ns.IconFor、暴雪 item 的貼圖掛勾
--      （沒設不掛、設了蓋回去、身分換了不蓋、拿掉覆寫換回原圖、掛勾不碰傳進來的參數）
--   3. 跟著游標：資格（Eligible）、位移預設、座標換算、Configured／Following、排開把它當不存在、
--      OnUpdate 只在看得到時掛、保護框不動
--   4. 語音播報：要念的字（SpeakText）、Speak 的參數／總開關／節流、WantsReady／出現消失批次會念、覆寫分組
--   5. 長條火花：預設值、進條層簽章；新欄位的預設值（舊存檔沒有＝行為不變）
--   6. 增益持續時間的倒數換色：三態 × 條層開關（DurationColorOf）、兩段顏色（PhaseColors）、預設值與
--      覆寫登記、SpellOverride 分得出跟隨、簽章、SetUseAuraDisplayTime 後掛勾（明文／秘密／掛上時先問 getter）
--      ＋ SetCooldown 後掛勾換色
--   7. 增益持續中不顯示持續時間：預設值與覆寫登記、SpellStyle 的三態 × 條層開關、簽章；後掛勾（旗標 true＋藏 ⇒
--      餵 duration 物件、SetUseAuraDisplayTime(false) 不清掉記號、探針走 ArmProbe、倒數原色；不藏 ⇒ 不蓋；
--      沒有物件 ⇒ Clear 且不當成轉好；充能三種狀態；裝備欄項目與秘密旗標不蓋；探針只在真的冷卻時武裝）、
--      去飽和（曲線求值、暴雪寫 false 之後重算、設定關掉不動）、設定切換（SyncAuraHide）
--   8. /mcdm perf：計數表 → 文字行（PerfLines：每秒、佔幾 %、沒有的計數、現況值）、脫戰那一行（PerfSummary）、
--      指令（reset 只記基準不動模組上的計數、log 開關、進出戰鬥的那一場）
--  14. 直向長條（F8c）：ApplyBarGeometry 直向分支、暴雪火花轉向與還原
--  13. 長條漸層填充（F8a）：CleanGradient／GradientSig／PaintFill 的呼叫順序、預設值
--  12. 挑選器「背包物品」（F6）：BagRows 的去重／有使用效果才列／依名字排序（沒名字的排後面依 ID）／數量／已加入；
--      ScanBags（bag 0～4、秘密值與空格跳過）；PresetRows("bag") 接起來（加入後標已加入、make 的形狀）
--  21. 長條的暴雪樣式（bar.look）：BarLook（直向一律米利）、BlizzBarMetrics（以 30 為基準等比）、BarFillStyle／BarFillTexture／
--      BarBGColor、ApplyBarGeometry 的暴雪分支（細條身、垂直置中、三種圖示位置、間距照 iconGap）、ApplyBarLook 來回切換
--      （填充材質、底的圖集／白底與 texcoord、自己的火花與暴雪火花的還原）、遮罩與外框圖（暴雪 item 拔下來記弱鍵表再裝回、
--      自己的框懶建一份）、邊框平常藏著只在無損刷新亮（RecolorBorder／RestoreBorder）、預設值
--  20. 長條名字的逐法術覆寫：登記、Text.SpellText 的 "barName"（三態開關 × 條層開關、字型／字級）、跟隨來源、簽章、
--      Text.ApplyBar 讀合併值（直向不畫）、文字組清除
-- 環境表做法同 DB_test.lua：這支本身不寫任何全域。
------------------------------------------------------------
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."

local unpack = table.unpack or unpack

local passed, failed = 0, 0
local function check(name, cond, detail)
    if cond then
        passed = passed + 1
    else
        failed = failed + 1
        print("FAIL  " .. name .. (detail and ("  (" .. tostring(detail) .. ")") or ""))
    end
end
local function eq(name, got, want)
    check(name, got == want, "got " .. tostring(got) .. ", want " .. tostring(want))
end
local function near(name, got, want)
    check(name, type(got) == "number" and math.abs(got - want) < 1e-9, "got " .. tostring(got) .. ", want " .. tostring(want))
end

------------------------------------------------------------
-- 秘密值的替身：任何讀取、比較、串接都拋錯（掛勾碰到它就會被抓到）
------------------------------------------------------------
local SECRET_MT = {
    __index = function() error("讀了秘密值") end,
    __eq = function() error("比較了秘密值") end,
    __lt = function() error("比較了秘密值") end,
    __le = function() error("比較了秘密值") end,
    __concat = function() error("串接了秘密值") end,
}
local function Secret() return setmetatable({}, SECRET_MT) end
local function IsSecret(v) return type(v) == "table" and getmetatable(v) == SECRET_MT end

------------------------------------------------------------
-- WoW API stub
------------------------------------------------------------
local state = { now = 100, combat = false, cx = 500, cy = 400, scale = 2 }
local env = setmetatable({}, { __index = _G })
env._G = env
env.UnitName = function() return "米利" end
env.GetRealmName = function() return "世界之樹" end
env.InCombatLockdown = function() return state.combat end
env.GetSpecialization = function() return 1 end
env.GetSpecializationInfo = function(i) return 60 + i end
env.UnitClass = function() return "聖騎士", "PALADIN", 2 end
env.GetTime = function() return state.now end
env.canaccessvalue = function(v) return not IsSecret(v) end
env.Enum = {
    CompressionMethod = { Deflate = 1 },
    CooldownViewerCategory = { Essential = 0, Utility = 1, TrackedBuff = 2, TrackedBar = 3 },
    CooldownSetSpellFlags = { HideByDefault = 2 },
    TtsVoiceType = { Standard = 0, Alternate = 1 },
}
env.CDM_HIDE_INVISIBLE_ITEMS = false
local SETS = { [0] = { 11, 12 }, [1] = { 21 }, [2] = { 31, 32 }, [3] = { 41 } }
env.C_CooldownViewer = {
    GetCooldownViewerCategorySet = function(cat) return SETS[cat] or {} end,
    GetCooldownViewerCooldownInfo = function(id)
        return { cooldownID = id, spellID = id * 100, category = math.floor(id / 10) - 1, isKnown = true, flags = 0 }
    end,
    GetLayoutData = function() return "" end,
}

-- 法術：距離與可用
local hasRange = { [500] = true, [600] = true }
local inRange = {}            -- id → true／false／nil
local usable = {}             -- id → { isUsable, noMana }
local rangeCalls = {}         -- { id, enable }
env.C_Spell = {
    GetSpellTexture = function(id) return 900000 + id end,
    GetSpellName = function(id) return "法術" .. id end,
    GetOverrideSpell = function(id) return id end,
    SpellHasRange = function(id) return hasRange[id] == true end,
    EnableSpellRangeCheck = function(id, on) rangeCalls[#rangeCalls + 1] = { id, on } end,
    IsSpellInRange = function(id) return inRange[id] end,
    IsSpellUsable = function(id)
        local u = usable[id]
        if not u then return true, false end
        return u[1], u[2]
    end,
}
env.C_SpellBook = { IsSpellKnown = function() return true end }
env.C_Item = {
    GetItemIconByID = function(id) return 800000 + id end,
    GetItemNameByID = function(id) return "物品" .. id end,
    GetItemInfoInstant = function(id) return id, "", "", "", 800000 + id end,
}

-- 語音
local spoken = {}
env.C_VoiceChat = { SpeakText = function(...) spoken[#spoken + 1] = { ... } end }
env.C_TTSSettings = {
    GetVoiceOptionID = function(t) if t == 0 then return 7 end return 8 end,
    GetSpeechRate = function() return 2 end,
    GetSpeechVolume = function() return 80 end,
}
env.PlaySoundFile = function() return true end
local lsm = { Fetch = function(_, kind, name) if kind == "sound" and name == "Ding" then return "ding.ogg" end end }
env.LibStub = function(name) if name == "LibSharedMedia-3.0" then return lsm end end

-- 框：記下腳本與錨點
local function Frame()
    local f = { scripts = {}, points = {}, setPointCalls = 0 }
    function f:RegisterEvent() end
    function f:UnregisterEvent() end
    function f:SetScript(k, fn) self.scripts[k] = fn end
    function f:GetScript(k) return self.scripts[k] end
    function f:ClearAllPoints() self.points = {} end
    function f:SetPoint(...) self.points[#self.points + 1] = { ... }; self.setPointCalls = self.setPointCalls + 1 end
    return f
end
local created = {}
env.CreateFrame = function() local f = Frame(); created[#created + 1] = f; return f end
-- 現在掛著 OnUpdate 的框（Cursor 的 driver）
local function Driver()
    for _, f in ipairs(created) do if f.scripts.OnUpdate then return f end end
end
env.UIParent = { GetEffectiveScale = function() return state.scale end }
env.GetCursorPosition = function() return state.cx, state.cy end

local hooks = {}
env.hooksecurefunc = function(t, name, fn) hooks[#hooks + 1] = { t = t, name = name, fn = fn } end

local deferred = {}
local callbacks = {}
local events = {}
local notes = {}
local protected = {}          -- 框 → true（ns.IsProtectedFrame 的替身）
local visAlpha = {}           -- key → alpha（Visibility.Current 的替身）
local containers = {}         -- key → 框（Bars.Get 的替身）
local itemIDs = {}            -- 暴雪 item → 目前身分（Viewers.ReadItemID 的替身）
local ns = {
    playerClass = "PALADIN",
    IsSecret = IsSecret,
    Events = {
        Register = function(ev, key, fn) events[ev] = events[ev] or {}; events[ev][key] = fn end,
        Unregister = function(ev, key) if events[ev] then events[ev][key] = nil end end,
    },
    Defer = function(fn, ...) deferred[#deferred + 1] = { fn = fn, n = select("#", ...), ... } end,
    Fire = function() end,
    RegisterCallback = function(ev, key, fn) callbacks[ev .. "|" .. key] = fn end,
    ReportError = function(err) print("ReportError: " .. tostring(err)) end,
    Guard = function(fn) return fn end,
    Write = function(frame, fn) fn(frame) return true end,
    IsProtectedFrame = function(f) return protected[f] == true end,
    Diag = { Note = function(kind, text) notes[#notes + 1] = { kind, text } end },
    Viewers = {
        frames = setmetatable({}, { __mode = "k" }),
        AURA_KIND = { buffs = true, buffbars = true },
        ReadItemID = function(item) return itemIDs[item] end,
    },
    Visibility = { Current = function(key) return visAlpha[key] end },
    Bars = { Get = function(key) return containers[key] end },
    EditMode = { active = false },
}
function ns.RefreshSpec() ns.specIndex = 1; ns.specID = 61 end
local function Flush()
    local list = deferred
    deferred = {}
    for _, job in ipairs(list) do job.fn(unpack(job, 1, job.n)) end
end

local function Load(rel)
    local path = here .. "/../" .. rel
    local chunk, err
    if setfenv then
        chunk, err = loadfile(path)
        if chunk then setfenv(chunk, env) end
    else
        chunk, err = loadfile(path, "t", env)
    end
    assert(chunk, err)
    chunk("MiliUI_CooldownManager", ns)
end
Load("Libs/MiliUIDB.lua")      -- 共用層要在 DB.lua 之前（TOC 同順序）
Load("Core/DB.lua")
Load("Core/DB_Custom.lua")
Load("Core/Catalog.lua")
Load("Core/Layout.lua")
Load("Core/SpellIndex.lua")
Load("Core/Decorate.lua")
Load("Core/Decorate_Bars.lua")
Load("Core/Decorate_Rings.lua")
Load("Core/Decorate_Tooltip.lua")
Load("Core/Sound.lua")
Load("Modules/Custom.lua")
Load("Modules/Custom_Aura.lua")
Load("Core/Cursor.lua")
local DB, C, D, S, CU, Cur, Lay = ns.DB, ns.Catalog, ns.Decorate, ns.Sound, ns.Custom, ns.Cursor, ns.Layout
ns.RefreshSpec()
DB.Init()
C.Refresh("test")
local p = ns.profile

------------------------------------------------------------
-- 1. 自訂法術的距離／可用上色
------------------------------------------------------------
eq("優先序：超出距離最先", CU.ColorState(true, true, false), "range")
eq("超出距離蓋過不可用", CU.ColorState(true, false, true), "range")
eq("可用", CU.ColorState(false, true, false), "usable")
eq("資源不夠", CU.ColorState(false, false, true), "noMana")
eq("不可用", CU.ColorState(nil, false, false), "unusable")
eq("不可用、資源欄位讀不到", CU.ColorState(nil, false, nil), "unusable")
eq("可用讀不到 ⇒ 當可用", CU.ColorState(nil, nil, nil), "usable")
eq("距離讀不到（nil）不算超出", CU.ColorState(nil, true, false), "usable")

do
    local r, g, b, a = CU.StateColor("range")
    near("讀不到暴雪常數：超出距離用同值 r", r, 0.64); near("g", g, 0.15); near("b", b, 0.15); near("a", a, 1)
    r, g, b = CU.StateColor("noMana")
    near("資源不夠 r", r, 0.5); near("資源不夠 b", b, 1)
    r = CU.StateColor("unusable")
    near("不可用 0.4", r, 0.4)
    r = CU.StateColor("bogus")
    near("不認得的狀態 ⇒ 可用（白）", r, 1)
    -- 暴雪的常數讀得到就用它的
    env.CooldownViewerConstants = { ITEM_NOT_IN_RANGE_COLOR = { GetRGBA = function() return 0.7, 0.1, 0.2, 0.9 end } }
    r, g, b, a = CU.StateColor("range")
    near("讀得到暴雪常數就用它的 r", r, 0.7); near("a", a, 0.9)
    env.CooldownViewerConstants = nil
    r = CU.StateColor("range")
    near("讀到過就快取", r, 0.7)
end

-- 假的自訂法術 rec（直接塞進 Custom 的記錄表，不經過 Sync／Place）
local function IconFrame()
    local icon = { colors = {} }
    function icon:SetVertexColor(r, g, b, a) self.colors[#self.colors + 1] = { r, g, b, a } end
    return { Icon = icon }
end
local recs = CU.Records()
local sr = { kind = "spell", spellID = 500, cooldownID = "c:1", placedBar = "essential", known = true, frame = IconFrame() }
recs.test500 = sr
inRange[500] = false
CU.EnsureRange(sr)
eq("有距離的法術開了檢查", rangeCalls[1] and rangeCalls[1][2], true)
eq("開的是基底 id", rangeCalls[1] and rangeCalls[1][1], 500)
eq("起始狀態：超出距離", sr.outOfRange, true)
CU.RefreshColor(sr)
local last = sr.frame.Icon.colors[#sr.frame.Icon.colors]
near("超出距離染紅（已快取暴雪的 0.7）", last and last[1], 0.7)
local nColors = #sr.frame.Icon.colors
CU.RefreshColor(sr)
eq("狀態沒變不重寫", #sr.frame.Icon.colors, nColors)
CU.EnsureRange(sr)
eq("已開的不重開", #rangeCalls, 1)

-- 範圍事件：明文才收；checksRange false ＝ 不算超出
CU.OnRangeUpdate(500, true, true)
eq("回到距離內", sr.outOfRange, false)
last = sr.frame.Icon.colors[#sr.frame.Icon.colors]
near("回到距離內是白色", last and last[1], 1)
CU.OnRangeUpdate(500, false, false)
eq("沒做距離檢查（沒目標）不算超出", sr.outOfRange, false)
CU.OnRangeUpdate(500, false, true)
eq("超出距離", sr.outOfRange, true)
CU.OnRangeUpdate(Secret(), false, true)
eq("秘密 spellID 不收（狀態不動）", sr.outOfRange, true)
CU.OnRangeUpdate(500, Secret(), Secret())
eq("秘密的距離參數當讀不到：不算超出", sr.outOfRange, false)
CU.OnRangeUpdate(999, false, true)
eq("不是我們開的法術不理", sr.outOfRange, false)

-- 可用與否
usable[500] = { false, true }
CU.RefreshColor(sr)
eq("資源不夠", sr.colorState, "noMana")
usable[500] = { false, false }
CU.RefreshColor(sr)
eq("不可用", sr.colorState, "unusable")
usable[500] = { Secret(), Secret() }
CU.RefreshColor(sr)
eq("可用讀不到（秘密）⇒ 當可用", sr.colorState, "usable")
usable[500] = nil
sr.known = false
sr.outOfRange = true
CU.RefreshColor(sr)
eq("未學會不上色（白）", sr.colorState, "usable")
sr.known = true

-- 收起來：關掉；暴雪自己也在查同一個法術時不關
CU.DropRange(sr)
eq("收起來關掉", rangeCalls[#rangeCalls][2], false)
eq("rec 清掉", sr.rangeID, nil)
local blizz = {}
blizz.rangeCheckSpellID = 500
ns.Viewers.frames[blizz] = { barKey = "essential" }
CU.EnsureRange(sr)
local before = #rangeCalls
CU.DropRange(sr)
eq("暴雪也在查：不關", #rangeCalls, before)
ns.Viewers.frames[blizz] = nil
local nr = { kind = "spell", spellID = 777, frame = IconFrame() }
CU.EnsureRange(nr)
eq("沒有距離的法術不開", nr.rangeID, nil)
eq("沒有距離記下來（不每輪重問）", nr.noRange, true)
CU.DropRange(nr)
eq("收起來清掉記號", nr.noRange, nil)
recs.test500 = nil

------------------------------------------------------------
-- 2. 自訂圖示
------------------------------------------------------------
eq("沒設 ⇒ nil", D.IconOverrideOf(11), nil)
DB.SetOverride(11, "customIcon", 135000)
eq("讀回覆寫", D.IconOverrideOf(11), 135000)
eq("IconFor 用覆寫", ns.IconFor("essential", 11, { icon = 1 }), 135000)
eq("IconFor 沒覆寫用 info.icon", ns.IconFor("essential", 12, { icon = 4242 }), 4242)
eq("IconFor 沒 info", ns.IconFor("essential", 12, nil), nil)
DB.SetOverride(12, "customIcon", false)
eq("false ＝ 沒設", D.IconOverrideOf(12), nil)
DB.SetOverride(12, "customIcon", "abc")
eq("字串是壞值", D.IconOverrideOf(12), nil)
DB.SetOverride(12, "customIcon", -5)
eq("負數是壞值", D.IconOverrideOf(12), nil)
DB.SetOverride(12, "customIcon", 1.5)
eq("小數是壞值", D.IconOverrideOf(12), nil)
DB.SetOverride(12, "customIcon", nil)
eq("覆寫分組：圖示節", DB.OVERRIDE_GROUP.customIcon, "icon")
eq("沒有條層值（固定 false）", DB.SPELL_CONST.customIcon, false)
DB.AddCustom({ kind = "aura", spellID = 700, filter = "HELPFUL", placeholder = true, bar = "essential" })
DB.SetOverride("c:1", "customIcon", 135001)
eq("光環格不支援", D.IconOverrideOf("c:1"), nil)
eq("光環格 IconFor 照原圖", ns.IconFor("essential", "c:1", { icon = 77 }), 77)
DB.SetOverride("c:1", "customIcon", nil)

-- 暴雪 item 的貼圖掛勾
local function Texture()
    local t = { log = {} }
    function t:SetTexture(v) self.tex = v; self.log[#self.log + 1] = v end
    function t:GetObjectType() return "Texture" end
    return t
end
local item = { Icon = Texture() }
local irec = { barKey = "essential", cooldownID = 12 }
ns.Viewers.frames[item] = irec
itemIDs[item] = 12
local nh = #hooks
D.ApplyIconOverride(item, irec, 12, false, nil)
eq("沒設覆寫：不掛勾", #hooks, nh)
eq("沒設覆寫：不碰貼圖", #item.Icon.log, 0)
D.ApplyIconOverride(item, irec, 12, false, 135100)
eq("設了：掛上 SetTexture 後掛勾", #hooks, nh + 1)
eq("掛在 Icon 貼圖上", hooks[#hooks].t, item.Icon)
eq("當場換圖", item.Icon.tex, 135100)
local onTex = hooks[#hooks].fn
D.ApplyIconOverride(item, irec, 12, false, 135100)
eq("同一張貼圖不重掛", #hooks, nh + 1)
-- 暴雪換回它的圖（參數可能是秘密值）：蓋回來，而且掛勾不碰參數
local sec = Secret()
item.Icon:SetTexture(sec)
local ok, err = pcall(onTex, item.Icon, sec)
check("掛勾不碰秘密參數", ok, err)
eq("暴雪換圖後蓋回覆寫", item.Icon.tex, 135100)
-- 身分換了（SetCooldownID 的 RefreshData 比我們的後掛勾先跑）：不蓋，交回 Apply
itemIDs[item] = 31
item.Icon:SetTexture(4444)
onTex(item.Icon, 4444)
eq("身分換了：暴雪的圖留著", item.Icon.tex, 4444)
eq("身分換了：覆寫清掉", irec.iconOverride, nil)
item.Icon:SetTexture(5555)
onTex(item.Icon, 5555)
eq("清掉之後掛勾立刻走", item.Icon.tex, 5555)
-- 拿掉覆寫：換回目錄的圖
itemIDs[item] = 12
D.ApplyIconOverride(item, irec, 12, false, 135100)
D.ApplyIconOverride(item, irec, 12, false, nil)
eq("拿掉覆寫：換回原本的圖", item.Icon.tex, 900000 + 1200)
eq("拿掉覆寫：rec 清掉", irec.iconOverride, nil)
-- 長條：圖示貼圖在 item.Icon.Icon
local bitem = { Icon = { Icon = Texture() } }
ns.Viewers.frames[bitem] = { barKey = "buffbars", cooldownID = 41 }
itemIDs[bitem] = 41
D.ApplyIconOverride(bitem, ns.Viewers.frames[bitem], 41, true, 135200)
eq("長條換的是 item.Icon.Icon", bitem.Icon.Icon.tex, 135200)
-- 遞迴防護：掛勾自己的 SetTexture 不會再進來（假貼圖不會自己叫掛勾，這裡模擬一次巢狀呼叫）
do
    local t = Texture()
    local it = { Icon = t }
    local r = { barKey = "essential" }
    ns.Viewers.frames[it] = r
    itemIDs[it] = 21
    D.ApplyIconOverride(it, r, 21, false, 135300)
    local fn = hooks[#hooks].fn
    local depth = 0
    function t:SetTexture(v)
        self.tex = v
        depth = depth + 1
        if depth < 5 then fn(self, v) end
    end
    t:SetTexture(1)
    fn(t, 1)
    check("遞迴防護：巢狀呼叫不會無限遞迴", depth < 5, depth)
    eq("遞迴防護：最後是覆寫", t.tex, 135300)
end
eq("簽章帶自訂圖示", D.Signature({ sig = "s" }, 11, { customIcon = 5 }, 1, 1)
    ~= D.Signature({ sig = "s" }, 11, { customIcon = 6 }, 1, 1), true)

-- 長條名字的退路：暴雪寫進 nil／空字串時用法術名字頂（召喚物第一拍沒名字）；秘密字串與真名不碰
do
    local fs = { log = {} }
    function fs:SetText(v) self.text = v; self.log[#self.log + 1] = v end
    local bi = { Bar = { Name = fs } }
    local br = { barKey = "buffbars", cooldownID = 12 }
    ns.Viewers.frames[bi] = br
    itemIDs[bi] = 12
    local nh2 = #hooks
    D.HookItem(bi, br)
    local nameHook
    for i = nh2 + 1, #hooks do if hooks[i].t == fs then nameHook = hooks[i].fn end end
    check("HookItem 掛上名字的 SetText 後掛勾", nameHook ~= nil)
    fs:SetText(nil); nameHook(fs, nil)
    eq("nil ⇒ 用法術名字頂", fs.text, "法術1200")
    fs:SetText(""); nameHook(fs, "")
    eq("空字串 ⇒ 用法術名字頂", fs.text, "法術1200")
    fs:SetText("真名"); nameHook(fs, "真名")
    eq("真名不碰", fs.text, "真名")
    -- item 自己的 GetSpellID 優先（暴雪寫名字用的就是它），讀不到明文才退 Catalog
    bi.GetSpellID = function() return 4321 end
    fs:SetText(nil); nameHook(fs, nil)
    eq("item:GetSpellID 優先", fs.text, "法術4321")
    bi.GetSpellID = function() return Secret() end
    fs:SetText(nil); nameHook(fs, nil)
    eq("GetSpellID 是秘密值 ⇒ 退 Catalog", fs.text, "法術1200")
    bi.GetSpellID = nil
    local s2 = Secret()
    fs:SetText(s2)
    local ok2, err2 = pcall(nameHook, fs, s2)
    check("秘密字串：掛勾不碰、不拋錯", ok2, err2)
    eq("秘密字串（沒有寬度 API）留著", fs.text, s2)
    -- 秘密字串但明文寬度 0 ＝ 暴雪寫進來的是空的（12.1.5 召喚惡魔暴君第一次）⇒ 疊一行自己的法術名，暴雪的框不碰
    local fill
    local parent = { CreateFontString = function()
        fill = { shown = false }
        function fill:SetAllPoints() end
        function fill:SetFont() return true end
        function fill:SetFontObject() end
        function fill:SetJustifyH(v) self.jh = v end
        function fill:SetTextColor(r, g, b, a) self.color = { r, g, b, a } end
        function fill:SetAlpha(v) self.alpha = v end
        function fill:SetText(v) self.text = v end
        function fill:Show() self.shown = true end
        function fill:Hide() self.shown = false end
        return fill
    end }
    fs.GetParent = function() return parent end
    fs.GetFont = function() return "Fonts\\x.ttf", 12, "OUTLINE" end
    fs.GetJustifyH = function() return "CENTER" end
    fs.GetTextColor = function() return 0.5, 0.6, 0.7, 1 end
    fs.GetAlpha = function() return 0.8 end
    fs.GetStringWidth = function() return 0 end
    fs:SetText(s2); nameHook(fs, s2)
    eq("空的秘密字串（寬 0）⇒ 暴雪的框不碰", fs.text, s2)
    check("空的秘密字串 ⇒ 疊字顯示", fill and fill.shown)
    eq("疊字是法術名", fill and fill.text, "法術1200")
    eq("疊字抄對齊", fill and fill.jh, "CENTER")
    eq("疊字抄 alpha", fill and fill.alpha, 0.8)
    fs.GetStringWidth = function() return 42 end
    fs:SetText(s2); nameHook(fs, s2)
    eq("有寬度的秘密字串留著", fs.text, s2)
    eq("有寬度的秘密字串 ⇒ 疊字藏起來", fill.shown, false)
    fs.GetStringWidth = function() return 0 end
    fs:SetText(s2); nameHook(fs, s2)
    check("又空了 ⇒ 疊字再出來", fill.shown)
    fs:SetText("真名"); nameHook(fs, "真名")
    eq("明文真名 ⇒ 疊字藏起來", fill.shown, false)
    fs.GetStringWidth = function() return Secret() end
    fs:SetText(s2); nameHook(fs, s2)
    eq("寬度是秘密值（錨點秘密）留著", fs.text, s2)
    eq("寬度是秘密值 ⇒ 不疊字", fill.shown, false)
    -- 寫字當下量到的寬度不可靠（實機：第二次召喚量到上一次名字的寬、畫面卻空白）⇒ 下一幀重量
    local function Flush(jobs) for _, j in ipairs(jobs) do j.fn(unpack(j, 1, j.n)) end end
    for i = #deferred, 1, -1 do deferred[i] = nil end
    fs.GetStringWidth = function() return 42 end
    fs:SetText(s2); nameHook(fs, s2)
    local jobs = {}
    for i, j in ipairs(deferred) do jobs[i] = j end
    for i = #deferred, 1, -1 do deferred[i] = nil end
    eq("寬度不是 0 ⇒ 排一次下一幀重量", #jobs, 1)
    eq("排下一幀時先不疊字", fill.shown, false)
    fs.GetStringWidth = function() return 0 end
    Flush(jobs)
    check("下一幀量到 0 ⇒ 疊字", fill.shown)
    -- 中間暴雪又寫了一次 ⇒ 舊的那次重量作廢
    fs.GetStringWidth = function() return 42 end
    fs:SetText(s2); nameHook(fs, s2)
    jobs = {}
    for i, j in ipairs(deferred) do jobs[i] = j end
    for i = #deferred, 1, -1 do deferred[i] = nil end
    fs:SetText("真名"); nameHook(fs, "真名")
    fs.GetStringWidth = function() return 0 end
    Flush(jobs)
    eq("中間有新的寫入 ⇒ 舊的重量不疊字", fill.shown, false)
    -- 下一幀還是有寬度 ⇒ 留著
    fs.GetStringWidth = function() return 42 end
    fs:SetText(s2); nameHook(fs, s2)
    jobs = {}
    for i, j in ipairs(deferred) do jobs[i] = j end
    for i = #deferred, 1, -1 do deferred[i] = nil end
    Flush(jobs)
    eq("下一幀還有寬度 ⇒ 不疊字", fill.shown, false)
    -- 12.1.5 實機（2026-11-04 玩家 log）：框寫過秘密字串後量寬永遠回秘密、上面那套只有 /reload 後第一次接得到
    -- ⇒ 判空改看 GetText：空的秘密字串讀回明文 nil／""（暴君那格 字=nil 寬=秘密）、有字的讀回秘密值（潛獵犬 字=秘密字串）；
    --   GetText 讀不到或回了明文字才退回量寬
    fs.GetStringWidth = function() return Secret() end
    fs.GetText = function() return nil end
    for i = #deferred, 1, -1 do deferred[i] = nil end
    fs:SetText(s2); nameHook(fs, s2)
    check("GetText 明文 nil ⇒ 當場疊字（寬秘密也一樣）", fill.shown)
    eq("GetText 明文 nil ⇒ 不排下一幀重量", #deferred, 0)
    eq("GetText 明文 nil ⇒ 暴雪的框不碰", fs.text, s2)
    fs:SetText("真名"); nameHook(fs, "真名")
    eq("（前置）明文真名 ⇒ 疊字藏", fill.shown, false)
    fs.GetText = function() return "" end
    fs:SetText(s2); nameHook(fs, s2)
    check("GetText 明文空字串 ⇒ 疊字", fill.shown)
    fs.GetText = function() return Secret() end
    fs:SetText(s2); nameHook(fs, s2)
    eq("GetText 秘密值 ⇒ 有字、疊字藏", fill.shown, false)
    eq("GetText 秘密值 ⇒ 不排下一幀重量", #deferred, 0)
    eq("GetText 秘密值 ⇒ 暴雪的框不碰", fs.text, s2)
    fs.GetText = function() return "舊的明文" end
    fs.GetStringWidth = function() return 0 end
    fs:SetText(s2); nameHook(fs, s2)
    check("GetText 回明文字 ⇒ 退回量寬（寬 0 疊字）", fill.shown)
    fs.GetText = nil
    -- 有長條名字的設定樣式（Text.StyleNameFill）⇒ 照設定畫，不從暴雪那行抄
    ns.Text = ns.Text or {}
    local oldStyle, styled = ns.Text.StyleNameFill, nil
    ns.Text.StyleNameFill = function(src, dst) styled = { src, dst }; dst.jh = "SETTING"; return true end
    fs.GetStringWidth = function() return 0 end
    fs:SetText(s2); nameHook(fs, s2)
    check("照設定樣式畫疊字", styled and styled[1] == fs and styled[2] == fill)
    eq("照設定樣式：不再抄暴雪的對齊", fill.jh, "SETTING")
    check("照設定樣式：疊字顯示", fill.shown)
    styled = nil
    D.RestyleNameFill(fs)
    check("RestyleNameFill 跟著換樣式", styled and styled[2] == fill)
    ns.Text.StyleNameFill = oldStyle
    -- /mcdm debug 每格那行的名字現況：秘密字串不讀內容、量到的寬、疊字顯示中的字、暴雪寫過幾次
    fs.IsShown = function() return true end
    fs.GetText = function(self) return self.text end
    fill.IsShown = function(self) return self.shown end
    fill.GetText = function(self) return self.text end
    local okDbg, dbg = pcall(D.BarNameDebug, bi)
    check("BarNameDebug 不拋錯", okDbg, dbg)
    dbg = okDbg and dbg or ""
    check("BarNameDebug：秘密字串", dbg:find("字=秘密字串", 1, true), dbg)
    check("BarNameDebug：寬 0", dbg:find("寬=0 ", 1, true), dbg)
    check("BarNameDebug：疊字顯示中", dbg:find("疊字=顯示「法術1200」", 1, true), dbg)
    check("BarNameDebug：寫過的次數", dbg:find("暴雪寫過 %d+ 次"), dbg)
    eq("BarNameDebug：不是長條 ⇒ 空字串", D.BarNameDebug({}), "")
    fs.IsShown, fs.GetText = nil, nil
    fs.GetStringWidth = nil
    fs.GetParent, fs.GetFont, fs.GetJustifyH, fs.GetTextColor, fs.GetAlpha = nil, nil, nil, nil, nil
    -- 自訂框不掛
    local fs2 = {}
    function fs2:SetText() end
    local ci = { Bar = { Name = fs2 } }
    local cr = { barKey = "buffbars", custom = true }
    ns.Viewers.frames[ci] = cr
    local nh3 = #hooks
    D.HookItem(ci, cr)
    local hooked = false
    for i = nh3 + 1, #hooks do if hooks[i].t == fs2 then hooked = true end end
    eq("自訂框不掛名字掛勾", hooked, false)
end

------------------------------------------------------------
-- 3. 跟著游標
------------------------------------------------------------
check("自訂圖示群組可以", (Cur.Eligible({ kind = "icons", source = "custom" }, false)))
eq("有光環格不行", select(2, Cur.Eligible({ kind = "icons", source = "custom" }, true)), "aura")
eq("可點擊不行", select(2, Cur.Eligible({ kind = "icons", source = "custom", clickable = true }, false)), "click")
eq("內建條不行", select(2, Cur.Eligible({ kind = "icons", source = "essential" }, false)), "kind")
eq("長條群組不行", select(2, Cur.Eligible({ kind = "bars", source = "custom" }, false)), "kind")
eq("沒有表不行", select(2, Cur.Eligible(nil, false)), "kind")
do
    local x, y = Cur.Offsets({})
    eq("位移預設 x", x, 20); eq("位移預設 y", y, -20)
    x, y = Cur.Offsets({ cursor = { x = "a", y = 5 } })
    eq("壞值退回預設", x, 20); eq("y 照存", y, 5)
    x, y = Cur.Point(500, 400, 2, 20, -20)
    eq("游標換算 x（除以縮放＋位移）", x, 270); eq("游標換算 y", y, 180)
    x, y = Cur.Point(100, 100, 0, 0, 0)
    eq("縮放 0 當 1", x, 100)
end

-- 新欄位的預設：自訂圖示群組、內建條都有 cursor（關），舊存檔沒有這欄也當關
local g = DB.CreateBar("icons", "G")
eq("新群組預設關", p.bars[g].cursor.enabled, false)
eq("新群組位移 x", p.bars[g].cursor.x, 20)
eq("內建條也有預設（不讀）", p.bars.essential.cursor.enabled, false)
check("關著 ⇒ 不是 Configured", not Cur.Configured(g))
p.bars[g].cursor = nil
check("舊存檔沒有這欄 ⇒ 不是 Configured", not Cur.Configured(g))
p.bars[g].cursor = { enabled = true, x = 10, y = -10 }
check("開了 ⇒ Configured", Cur.Configured(g))
check("開了 ⇒ Following", Cur.Following(g))
ns.EditMode.active = true
check("編輯模式中不跟", not Cur.Following(g))
check("編輯模式中仍是 Configured（排開穩定）", Cur.Configured(g))
ns.EditMode.active = false
Cur.Init()
callbacks["OptionsShown|cursor"]()
check("設定視窗開著不跟", not Cur.Following(g))
callbacks["OptionsHidden|cursor"]()
check("設定視窗關了又跟", Cur.Following(g))
p.bars[g].clickable = true
check("勾了可點擊 ⇒ 不生效", not Cur.Configured(g))
p.bars[g].clickable = false
local ai = DB.AddCustom({ kind = "aura", spellID = 701, filter = "HELPFUL", placeholder = true, bar = g })
check("上面有光環格 ⇒ 不生效", not Cur.Configured(g))
DB.RemoveCustom(DB.CustomID(ai))
check("光環格拿掉 ⇒ 回來", Cur.Configured(g))
check("內建條開了也不算", (function()
    p.bars.utility.cursor.enabled = true
    local v = Cur.Configured("utility")
    p.bars.utility.cursor.enabled = false
    return not v
end)())

-- 排開：Bars 給 Layout 的設定表把它當不存在（Core/Bars.lua 的 AnchorCfg 同一個判準）
do
    local cfg = {
        essential = { anchor = false },
        [g] = { anchor = { to = "essential", point = "TOP", relPoint = "BOTTOM" } },
        other = { anchor = { to = g, point = "TOP", relPoint = "BOTTOM" } },
        third = { anchor = { to = "essential", point = "TOP", relPoint = "BOTTOM" } },
    }
    local function BarCfg(k) return cfg[k] end
    local function AnchorCfg(k) if Cur.Configured(k) then return nil end return BarCfg(k) end
    local keys = { "essential", g, "other", "third" }
    local function rank(k) if k == g then return 1 end if k == "third" then return 2 end return 3 end
    eq("沒排除時第三條貼在群組那一串的最外面", Lay.StackTarget("third", BarCfg, keys, rank), "other")
    eq("跟著游標的條自己不錨定", Lay.StackTarget(g, AnchorCfg, keys, rank), nil)
    eq("跟著游標的條不佔位：第三條直接貼核心", Lay.StackTarget("third", AnchorCfg, keys, rank), "essential")
    eq("錨著它的條當目標不存在", Lay.AnchorOf("other", AnchorCfg), nil)
end

-- OnUpdate 只在看得到時掛；每幀照游標貼，沒動不重貼
local cont = Frame()
containers[g] = cont
visAlpha[g] = 1
Cur.Refresh()
eq("看得到 ⇒ 掛上", Cur.ActiveCount(), 1)
check("在跟", Cur.IsActive(g))
check("DebugLine 說掛著", (Cur.DebugLine() or ""):find("掛著") ~= nil)
do
    Cur.Place(cont, g)
    local pt = cont.points[1]
    eq("Place：TOPLEFT", pt and pt[1], "TOPLEFT")
    eq("Place：貼 UIParent 的 BOTTOMLEFT", pt and pt[3], "BOTTOMLEFT")
    eq("Place：x ＝ 游標/縮放＋位移", pt and pt[4], 500 / 2 + 10)
    eq("Place：y", pt and pt[5], 400 / 2 - 10)
    -- 每幀：游標沒動不重貼、動了照游標貼
    local drv = Driver()
    check("driver 掛著 OnUpdate", drv ~= nil)
    local calls = cont.setPointCalls
    drv.scripts.OnUpdate(drv, 0.016)
    eq("游標沒動（Place 剛貼過）不重貼", cont.setPointCalls, calls)
    state.cx, state.cy = 600, 300
    drv.scripts.OnUpdate(drv, 0.016)
    eq("游標動了重貼一次", cont.setPointCalls, calls + 1)
    pt = cont.points[1]
    eq("跟著游標 x", pt and pt[4], 600 / 2 + 10)
    eq("跟著游標 y", pt and pt[5], 300 / 2 - 10)
    -- 戰鬥中變成保護框（不該發生）：這條停下來、不寫
    state.combat = true
    protected[cont] = true
    state.cx = 700
    drv.scripts.OnUpdate(drv, 0.016)
    eq("戰鬥中保護框：不寫", cont.setPointCalls, calls + 1)
    eq("戰鬥中保護框：停下來", Cur.ActiveCount(), 0)
    eq("沒有要跟的了：OnUpdate 卸掉", drv.scripts.OnUpdate, nil)
    state.combat = false
    protected[cont] = nil
    notes = {}
    Cur.Refresh()
    eq("脫戰重判又跟", Cur.ActiveCount(), 1)
    state.cx, state.cy = 500, 400
end
visAlpha[g] = 0
Cur.Refresh()
eq("看不到（alpha 0）⇒ 卸掉", Cur.ActiveCount(), 0)
check("DebugLine 說卸了", (Cur.DebugLine() or ""):find("卸了") ~= nil)
visAlpha[g] = 0.5
protected[cont] = true
Cur.Refresh()
eq("保護框 ⇒ 不動", Cur.ActiveCount(), 0)
eq("保護框記一筆 Diag", notes[#notes] and notes[#notes][1], "cursor")
local nNotes = #notes
Cur.Refresh()
eq("同一條只記一次", #notes, nNotes)
protected[cont] = nil
Cur.Refresh()
eq("保護解除 ⇒ 又跟", Cur.ActiveCount(), 1)
ns.EditMode.active = true
Cur.Refresh()
eq("編輯模式 ⇒ 卸掉", Cur.ActiveCount(), 0)
ns.EditMode.active = false
p.bars[g].cursor.enabled = false
Cur.Refresh()
eq("關掉 ⇒ 卸掉", Cur.ActiveCount(), 0)
eq("DebugLine 沒有設定的條 ⇒ nil", Cur.DebugLine(), nil)
-- Visibility 套 alpha 時只理會設了的條
p.bars[g].cursor.enabled = true
Cur.OnAlpha("essential")
eq("別條的 alpha 不觸發", Cur.ActiveCount(), 0)
Cur.OnAlpha(g)
eq("設了的條觸發重判", Cur.ActiveCount(), 1)
p.bars[g].cursor.enabled = false
Cur.Refresh()

------------------------------------------------------------
-- 4. 語音播報
------------------------------------------------------------
local ST = S.Logic.SpeakText
eq("true ⇒ 法術名", ST(true, "聖光術"), "聖光術")
eq("字串 ⇒ 原文", ST("快開", "聖光術"), "快開")
eq("空字串 ⇒ 法術名", ST("", "聖光術"), "聖光術")
eq("只有空白 ⇒ 法術名", ST("   ", "聖光術"), "聖光術")
eq("頭尾空白去掉", ST("  開盾  ", "x"), "開盾")
eq("false ⇒ 不念", ST(false, "聖光術"), nil)
eq("nil ⇒ 不念", ST(nil, "聖光術"), nil)
eq("數字 ⇒ 不念", ST(5, "聖光術"), nil)
eq("true、名字讀不到 ⇒ 不念", ST(true, nil), nil)
eq("空字串、名字是空的 ⇒ 不念", ST("", ""), nil)
eq("語音覆寫分組：音效節", DB.OVERRIDE_GROUP.readySpeak, "sound")
eq("gainSpeak 分組", DB.OVERRIDE_GROUP.gainSpeak, "sound")
eq("沒設 ⇒ false", ns.SpellSetting("essential", 11, "readySpeak"), false)

S.Init()                                  -- 進場：靜音到 102
state.now = 200
check("API 在", S.CanSpeak())
local rec = { cooldownID = 11, claimKey = "essential" }
check("沒設 ⇒ 不要探針", not S.WantsReady(rec))
DB.SetOverride(11, "readySpeak", true)
check("只設語音也要探針", S.WantsReady(rec))
S.OnReady(rec)
eq("就緒念了", #spoken, 1)
local call = spoken[1] or {}
eq("voiceID 照 TTS 設定（Standard）", call[1], 7)
eq("念法術名（目錄的名字）", call[2], "法術1100")
eq("語速照設定", call[3], 2)
eq("音量照設定", call[4], 80)
eq("overlap false", call[5], false)
S.OnReady(rec)
eq("同一格 1.5 秒內不重複", #spoken, 1)
state.now = 202
DB.SetOverride(11, "readySpeak", "  好了 ")
S.OnReady(rec)
eq("念自訂的字", spoken[#spoken] and spoken[#spoken][2], "好了")
p.theme.sound.enabled = false
state.now = 210
S.OnReady(rec)
eq("總開關關掉不念", #spoken, 2)
check("總開關關掉不要探針", not S.WantsReady(rec))
check("試聽不看總開關", S.PreviewSpeak("測試"))
eq("試聽念了", spoken[#spoken] and spoken[#spoken][2], "測試")
p.theme.sound.enabled = true
-- 增益 item 的出現／消失：跟音效同一個批次
DB.SetOverride(31, "gainSpeak", true)
local brec = { barKey = "buffs", cooldownID = 31 }
state.now = 300
local n0 = #spoken
S.PushAura(brec, "gain")
Flush()
eq("出現念了", #spoken, n0 + 1)
eq("念增益的名字", spoken[#spoken] and spoken[#spoken][2], "法術3100")
S.PushAura(brec, "lose"); S.PushAura(brec, "gain")
Flush()
eq("消失又出現抵消不念", #spoken, n0 + 1)
state.now = 305
S.PushAura(brec, "lose")
Flush()
eq("只設了出現：消失不念", #spoken, n0 + 1)
-- API 不在 ⇒ 什麼都不做
local saved = env.C_VoiceChat
env.C_VoiceChat = nil
check("API 不在 ⇒ CanSpeak 假", not S.CanSpeak())
check("API 不在 ⇒ 只設語音不要探針", not S.WantsReady(rec))
check("API 不在 ⇒ 試聽回 false", not S.PreviewSpeak("x"))
env.C_VoiceChat = saved
-- 語音 ID 讀不到（秘密／nil）⇒ 不念、不拋錯
local savedT = env.C_TTSSettings
env.C_TTSSettings = { GetVoiceOptionID = function() return Secret() end }
check("voiceID 讀不到 ⇒ 不念", not S.PreviewSpeak("x"))
env.C_TTSSettings = savedT
-- SpeakText 拋錯（被擋）⇒ pcall 接住
env.C_VoiceChat = { SpeakText = function() error("blocked") end }
check("SpeakText 拋錯 ⇒ 回 false、不往外拋", not S.PreviewSpeak("x"))
env.C_VoiceChat = saved
check("DebugLine 是字串", type(S.DebugLine()) == "string")

------------------------------------------------------------
-- 5. 長條火花
------------------------------------------------------------
eq("增益長條預設不顯示火花", p.bars.buffbars.bar.spark, false)
eq("新長條群組預設不顯示", DB.NewBarTable("bars", "x").bar.spark, false)
do
    local a = D.Resolve("buffbars", true).sig
    p.bars.buffbars.bar.spark = true
    local b = D.Resolve("buffbars", true).sig
    check("火花進條層簽章", a ~= b)
    p.bars.buffbars.bar.spark = false
end
-- 長條的邊緣陰影（bar.shadow／shadowSize／shadowAlpha）：TSig(r.bar) 整張進條層簽章 ⇒ 改了就重套
do
    eq("增益長條預設沒有陰影", p.bars.buffbars.bar.shadow, false)
    local a0 = D.Resolve("buffbars", true).sig
    p.bars.buffbars.bar.shadow = true
    local a1 = D.Resolve("buffbars", true).sig
    p.bars.buffbars.bar.shadowSize = 5
    local a2 = D.Resolve("buffbars", true).sig
    p.bars.buffbars.bar.shadowAlpha = 0.3
    local a3 = D.Resolve("buffbars", true).sig
    check("陰影進條層簽章（開關、粗細、透明度）", a0 ~= a1 and a1 ~= a2 and a2 ~= a3)
    p.bars.buffbars.bar.shadow, p.bars.buffbars.bar.shadowSize, p.bars.buffbars.bar.shadowAlpha = false, 3, 0.6
end

------------------------------------------------------------
-- 6. 增益持續時間的倒數換色
------------------------------------------------------------
do
    local YELLOW = { r = 1, g = 0.85, b = 0.1, a = 1 }
    local MINE = { r = 0.2, g = 0.4, b = 1, a = 1 }
    -- 開關 × 顏色（SpellStyle 解好的生效值）
    eq("開＋有顏色 ⇒ 那個顏色", D.DurationColorOf(true, YELLOW), YELLOW)
    eq("關 ⇒ 不換色", D.DurationColorOf(false, YELLOW), nil)
    eq("開但沒有顏色 ⇒ 不換色", D.DurationColorOf(true, nil), nil)
    eq("壞值當沒顏色", D.DurationColorOf(true, true), nil)

    -- 預設值與覆寫登記（五個欄位逐法術跟條層同一套）
    local ct = p.theme.icon
    eq("主題預設開", ct.colorDuration, true)
    near("增益低秒預設粉 r", ct.durationLowColor.r, 0.95); near("增益低秒預設粉 g", ct.durationLowColor.g, 0.45)
    near("增益轉圈預設淡黃 a", ct.durationSwipeColor.a, 0.5)
    near("主題預設黃 r", ct.durationColor.r, 1); near("g", ct.durationColor.g, 0.85); near("b", ct.durationColor.b, 0.1)
    eq("條讀得到（繼承主題）", ns.Setting("essential", "icon.colorDuration"), true)
    for _, f in ipairs({ "colorDuration", "durationColor", "durationLowColor", "durationSwipeColor" }) do
        eq("SPELL_FALLBACK " .. f, DB.SPELL_FALLBACK[f], "icon." .. f)
        eq("覆寫分組 " .. f, DB.OVERRIDE_GROUP[f], f == "durationLowColor" and "text" or "icon")
    end

    -- 跟隨：SpellStyle 的生效值就是條層的
    local ss = D.SpellStyle("essential", 11)
    eq("跟隨 ⇒ 開關＝條層", ss.colorDuration, true)
    eq("跟隨 ⇒ 字色＝條層", ss.durationColor, ct.durationColor)
    eq("跟隨 ⇒ 低秒色＝條層", ss.durationLowColor, ct.durationLowColor)
    eq("跟隨 ⇒ 背景色＝條層", ss.durationSwipeColor, ct.durationSwipeColor)
    -- 逐法術關：條層開也不換
    DB.SetOverride(11, "colorDuration", false)
    eq("覆寫不換色", ns.SpellOverride(11, "colorDuration"), false)
    eq("SpellStyle 保留 false", D.SpellStyle("essential", 11).colorDuration, false)
    -- 逐法術開＋條層關：照換（覆寫就是覆寫）
    DB.SetOverride(11, "colorDuration", true)
    ct.colorDuration = false
    eq("覆寫開＋條關 ⇒ 開", D.SpellStyle("essential", 11).colorDuration, true)
    eq("條關＋沒覆寫 ⇒ 關", D.SpellStyle("essential", 12).colorDuration, false)
    ct.colorDuration = true
    DB.SetOverride(11, "colorDuration", nil)
    eq("清掉回到跟隨", ns.SpellOverride(11, "colorDuration"), nil)
    -- 三個顏色各自覆寫
    DB.SetOverride(11, "durationColor", MINE)
    DB.SetOverride(11, "durationLowColor", MINE)
    DB.SetOverride(11, "durationSwipeColor", MINE)
    ss = D.SpellStyle("essential", 11)
    eq("覆寫字色", ss.durationColor, MINE)
    eq("覆寫低秒色", ss.durationLowColor, MINE)
    eq("覆寫背景色", ss.durationSwipeColor, MINE)
    DB.SetOverride(11, "durationColor", nil)
    DB.SetOverride(11, "durationLowColor", nil)
    DB.SetOverride(11, "durationSwipeColor", nil)
    eq("顏色清掉回到跟隨", D.SpellStyle("essential", 11).durationColor, ct.durationColor)

    -- 兩段顏色（Decorate.Apply 寫進 rec.style 的那兩張）
    local cdc, durc = D.PhaseColors({ cooldownText = { color = { r = 1, g = 1, b = 1 } } }, { colorDuration = true, durationColor = YELLOW })
    near("冷卻段＝倒數原色", cdc[1], 1); near("a 補 1", cdc[4], 1)
    near("增益段＝黃 g", durc and durc[2], 0.85)
    cdc, durc = D.PhaseColors({}, { colorDuration = false, durationColor = YELLOW })
    eq("關 ⇒ 增益段 nil", durc, nil)
    near("沒有原色 ⇒ 白", cdc[1], 1)
    cdc, durc = D.PhaseColors({}, { colorDuration = true, durationColor = MINE })
    near("自訂色 b", durc and durc[3], 1)
    cdc, durc = D.PhaseColors(nil, nil)
    eq("沒有 style 不炸、不換色", durc, nil)

    -- 覆寫進簽章
    local st = D.Resolve("essential", true)
    local base = { colorDuration = true, durationColor = YELLOW }
    local a = D.Signature(st, 11, base, 30, 30)
    local b = D.Signature(st, 11, { colorDuration = false, durationColor = YELLOW }, 30, 30)
    local c = D.Signature(st, 11, { colorDuration = true, durationColor = MINE }, 30, 30)
    local d = D.Signature(st, 11, { colorDuration = true, durationColor = YELLOW, durationLowColor = MINE }, 30, 30)
    local e = D.Signature(st, 11, { colorDuration = true, durationColor = YELLOW, durationSwipeColor = MINE }, 30, 30)
    check("開關進簽章", a ~= b)
    check("字色進簽章", a ~= c and b ~= c)
    check("低秒色進簽章", a ~= d)
    check("背景色進簽章", a ~= e and d ~= e)

    -- v4 遷移：舊的三態 durationColor（false 不換色／色表 條層關著也換）拆成開關＋顏色，行為不變
    do
        local prof = { spells = { [65] = { overrides = {
            [1] = { durationColor = false },
            [2] = { durationColor = MINE },
            [3] = { durationColor = MINE, colorDuration = false },
            [4] = { borderColor = MINE },
        } } } }
        DB.MIGRATIONS[4](prof)
        local o = prof.spells[65].overrides
        eq("false → 開關關", o[1].colorDuration, false); eq("false → 顏色清掉", o[1].durationColor, nil)
        eq("色表 → 開關開", o[2].colorDuration, true); eq("色表留著", o[2].durationColor, MINE)
        eq("已有開關不碰", o[3].colorDuration, false)
        eq("無關的覆寫不動", o[4].colorDuration, nil)
        DB.MIGRATIONS[4]({})
        check("沒有 spells 不炸", true)
    end
    -- 條層開關進條層簽章
    local s1 = D.Resolve("essential", true).sig
    ct.colorDuration = false
    local s2 = D.Resolve("essential", true).sig
    ct.colorDuration = true
    check("條層開關進簽章", s1 ~= s2)

    -- 掛勾：SetUseAuraDisplayTime 只記旗標，SetCooldown 換色
    Load("Core/Text.lua")
    local fs = { colors = {} }
    function fs:SetTextColor(r, g, b, a2) self.colors[#self.colors + 1] = { r, g, b, a2 } end
    local getterFlag = true
    local cd = {
        SetCooldown = function() end, Clear = function() end,
        SetUseAuraDisplayTime = function() end,
        GetUseAuraDisplayTime = function() return getterFlag end,
        GetCountdownFontString = function() return fs end,
    }
    local item = { Cooldown = cd }
    local rec = { barKey = "essential", cooldownID = 11 }
    ns.Viewers.frames[item] = rec
    local h0 = #hooks
    D.HookItem(item, rec)
    local onFlag, onSet
    for i = h0 + 1, #hooks do
        if hooks[i].t == cd and hooks[i].name == "SetUseAuraDisplayTime" then onFlag = hooks[i].fn end
        if hooks[i].t == cd and hooks[i].name == "SetCooldown" then onSet = hooks[i].fn end
    end
    check("掛了 SetUseAuraDisplayTime", onFlag ~= nil)
    eq("掛上時先問 getter（增益還在）", rec.auraTime, true)
    local fmts, swipes = {}, {}
    cd.SetCountdownFormatter = function(_, f) fmts[#fmts + 1] = f end
    cd.SetSwipeColor = function(_, r, g, b, a) swipes[#swipes + 1] = { r, g, b, a } end
    rec.style = { cdColor = { 1, 1, 1, 1 }, durColor = { 1, 0.85, 0.1, 1 }, cdFmt = "CD", durFmt = "DUR",
                  swipe = { 0, 0, 0, 0.8 }, durSwipe = { 1, 0.9, 0.5, 0.5 } }
    onSet(cd, 1, 2, 1)
    local last2 = fs.colors[#fs.colors]
    near("增益那一段 ⇒ 黃", last2 and last2[2], 0.85)
    eq("增益那一段 ⇒ 增益的 formatter", fmts[#fmts], "DUR")
    near("增益那一段 ⇒ 淡黃轉圈", swipes[#swipes] and swipes[#swipes][2], 0.9)
    onFlag(cd, false)
    eq("旗標 false", rec.auraTime, false)
    onSet(cd, 1, 2, 1)
    last2 = fs.colors[#fs.colors]
    near("冷卻那一段 ⇒ 原色", last2 and last2[2], 1)
    eq("冷卻那一段 ⇒ 冷卻的 formatter", fmts[#fmts], "CD")
    near("冷卻那一段 ⇒ 原轉圈色", swipes[#swipes] and swipes[#swipes][4], 0.8)
    onFlag(cd, true)
    eq("旗標 true", rec.auraTime, true)
    local ok = pcall(onFlag, cd, Secret())
    check("秘密旗標不報錯", ok)
    eq("秘密旗標當 false", rec.auraTime, false)
    onFlag(cd, true)
    rec.style.durColor = nil
    onSet(cd, 1, 2, 1)
    last2 = fs.colors[#fs.colors]
    near("這格不換色（durColor nil）⇒ 原色", last2 and last2[2], 1)
    rec.style.cdColor = nil
    local n0 = #fs.colors
    onSet(cd, 1, 2, 1)
    eq("沒有 cdColor（自訂框／增益類）⇒ 不動", #fs.colors, n0)
    -- 不是我們的 item 不理
    local stranger = { SetCooldown = function() end }
    check("陌生的 Cooldown 不報錯", pcall(onFlag, stranger, true))
    -- getter 回秘密值：掛上時當 false
    getterFlag = Secret()
    local cd2 = {
        SetCooldown = function() end, SetUseAuraDisplayTime = function() end,
        GetUseAuraDisplayTime = function() return getterFlag end,
    }
    local rec2 = { barKey = "utility", cooldownID = 21 }
    local item2 = { Cooldown = cd2 }
    ns.Viewers.frames[item2] = rec2
    D.HookItem(item2, rec2)
    eq("getter 秘密 ⇒ false", rec2.auraTime, false)
    -- 自訂框不掛
    local cd3 = { SetCooldown = function() end, SetUseAuraDisplayTime = function() end }
    local rec3 = { custom = true }
    local h1 = #hooks
    D.HookItem({ Cooldown = cd3 }, rec3)
    local hooked3 = false
    for i = h1 + 1, #hooks do if hooks[i].t == cd3 then hooked3 = true end end
    check("自訂框不掛 Cooldown 的後掛勾", not hooked3)
    ns.Viewers.frames[item], ns.Viewers.frames[item2] = nil, nil

    -- 預覽格：ApplyPreviewIcon 用 cell.durColor
    ns.Media = ns.Media or {}
    ns.Media.SetPixelFont = ns.Media.SetPixelFont or function() end
    ns.Media.ElementFont = ns.Media.ElementFont or function() return nil end
    local function FS()
        local f = { colors = {} }
        function f:SetTextColor(r, g, b, a2) self.colors[#self.colors + 1] = { r, g, b, a2 } end
        function f:ClearAllPoints() end
        function f:SetPoint() end
        function f:SetAlpha(v) self.alpha = v end
        return f
    end
    local cell = { cdText = FS(), onCD = true, durColor = YELLOW }
    ns.Text.ApplyPreviewIcon(cell, { cooldownText = { color = { r = 1, g = 1, b = 1 } } }, {})
    near("預覽增益段 ⇒ 黃", cell.cdText.colors[1][2], 0.85)
    cell.durColor = nil
    ns.Text.ApplyPreviewIcon(cell, { cooldownText = { color = { r = 1, g = 1, b = 1 } } }, {})
    near("預覽其他格 ⇒ 原色", cell.cdText.colors[2][2], 1)
end

------------------------------------------------------------
-- 7. 增益持續中不顯示持續時間
------------------------------------------------------------
do
    -- 預設值與覆寫登記
    eq("主題預設顯示", p.theme.icon.showAuraTime, true)
    eq("條讀得到（繼承主題）", ns.Setting("essential", "icon.showAuraTime"), true)
    eq("SPELL_FALLBACK showAuraTime", DB.SPELL_FALLBACK.showAuraTime, "icon.showAuraTime")
    eq("覆寫分組：圖示節", DB.OVERRIDE_GROUP.showAuraTime, "icon")

    -- 三態 × 條層開關（引擎讀 SpellSetting 的布林）
    eq("跟隨＋條開 ⇒ 顯示", D.SpellStyle("essential", 11).showAuraTime, true)
    p.theme.icon.showAuraTime = false
    eq("跟隨＋條關 ⇒ 不顯示", D.SpellStyle("essential", 11).showAuraTime, false)
    DB.SetOverride(11, "showAuraTime", true)
    eq("覆寫顯示＋條關 ⇒ 顯示", D.SpellStyle("essential", 11).showAuraTime, true)
    eq("三態：覆寫本身讀得到 true", ns.SpellOverride(11, "showAuraTime"), true)
    p.theme.icon.showAuraTime = true
    DB.SetOverride(11, "showAuraTime", false)
    eq("覆寫不顯示＋條開 ⇒ 不顯示", D.SpellStyle("essential", 11).showAuraTime, false)
    eq("三態：覆寫本身讀得到 false", ns.SpellOverride(11, "showAuraTime"), false)
    DB.SetOverride(11, "showAuraTime", nil)
    eq("清掉回到跟隨", ns.SpellOverride(11, "showAuraTime"), nil)

    -- 簽章
    local st0 = D.Resolve("essential", true)
    local a = D.Signature(st0, 11, { showAuraTime = true }, 30, 30)
    local b = D.Signature(st0, 11, { showAuraTime = false }, 30, 30)
    check("顯示持續時間進簽章", a ~= b)

    -- API 替身
    local curDur = { EvaluateRemainingDuration = function() return 1 end }
    local chargeDur = { EvaluateRemainingDuration = function() return 1 end, charge = true }
    local cdInfo = { isActive = true, isOnGCD = false }
    local chargeInfo = nil
    local savedSpell = {}
    for _, k in ipairs({ "GetSpellCooldownDuration", "GetSpellChargeDuration", "GetSpellCooldown", "GetSpellCharges" }) do
        savedSpell[k] = env.C_Spell[k]
    end
    local gcdDur = nil        -- 含 GCD 的那個（沒設 ⇒ 不回，引擎退回 ignoreGCD 的）
    env.C_Spell.GetSpellCooldownDuration = function(id, ignoreGCD)
        if ignoreGCD ~= true then return gcdDur end
        return curDur
    end
    env.C_Spell.GetSpellChargeDuration = function() return chargeDur end
    env.C_Spell.GetSpellCooldown = function() return cdInfo end
    env.C_Spell.GetSpellCharges = function() return chargeInfo end
    local curvePoints = 0
    env.C_CurveUtil = { CreateCurve = function()
        return { SetType = function() end, AddPoint = function() curvePoints = curvePoints + 1 end }
    end }
    env.Enum.LuaCurveType = { Step = 1 }

    local glow = { armed = {}, setCD = 0, cleared = 0, started = 0 }
    ns.Glow = {
        ArmProbe = function(r, d) glow.armed[#glow.armed + 1] = d end,
        OnItemSetCooldown = function() glow.setCD = glow.setCD + 1 end,
        OnItemClear = function() glow.cleared = glow.cleared + 1 end,
        CooldownStarted = function() glow.started = glow.started + 1 end,
    }

    -- 假的暴雪 item：Cooldown 記下每次呼叫；我們掛上的後掛勾由替身方法轉呼（模擬 hooksecurefunc）
    local calls = {}
    local function log(name, ...) calls[#calls + 1] = { name, ... } end
    local function last(name)
        for i = #calls, 1, -1 do if calls[i][1] == name then return calls[i] end end
    end
    local function count(name)
        local n = 0
        for _, c in ipairs(calls) do if c[1] == name then n = n + 1 end end
        return n
    end
    local fs = { colors = {} }
    function fs:SetTextColor(r, g, b2, a2) self.colors[#self.colors + 1] = { r, g, b2, a2 } end
    local cd = {
        SetCooldown = function() end,
        Clear = function() log("Clear") end,
        SetUseAuraDisplayTime = function(_, v) log("SetUseAuraDisplayTime", v) end,
        GetUseAuraDisplayTime = function() return false end,
        SetCooldownFromDurationObject = function(_, d, clearIfZero) log("FromDur", d, clearIfZero) end,
        SetDrawSwipe = function(_, v) log("SetDrawSwipe", v) end,
        SetDrawEdge = function(_, v) log("SetDrawEdge", v) end,
        GetCountdownFontString = function() return fs end,
    }
    local icon = {
        GetObjectType = function() return "Texture" end,
        SetDesaturated = function(_, v) log("SetDesaturated", v) end,
        SetDesaturation = function(_, v) log("SetDesaturation", v) end,
    }
    local item = { Cooldown = cd, Icon = icon }
    local rec = { barKey = "essential", cooldownID = 11 }
    ns.Viewers.frames[item] = rec
    local h0 = #hooks
    D.HookItem(item, rec)
    local onFlag, onSet, onClear, onDesat
    for i = h0 + 1, #hooks do
        local hk = hooks[i]
        if hk.t == cd and hk.name == "SetUseAuraDisplayTime" then onFlag = hk.fn end
        if hk.t == cd and hk.name == "SetCooldown" then onSet = hk.fn end
        if hk.t == cd and hk.name == "Clear" then onClear = hk.fn end
        if hk.t == icon and hk.name == "SetDesaturated" then onDesat = hk.fn end
    end
    check("掛了四支後掛勾", onFlag and onSet and onClear and onDesat)
    do
        local raw1, raw2, raw3 = cd.SetUseAuraDisplayTime, cd.Clear, icon.SetDesaturated
        cd.SetUseAuraDisplayTime = function(self, v) raw1(self, v); onFlag(self, v) end
        cd.Clear = function(self) raw2(self); onClear(self) end
        icon.SetDesaturated = function(self, v) raw3(self, v); onDesat(self, v) end
    end
    eq("掛上時 getter 說沒在增益 ⇒ 不藏", rec.auraHidden, false)

    -- 旗標 true＋藏
    rec.style = { cdColor = { 1, 1, 1, 1 }, durColor = { 1, 0.85, 0.1, 1 }, hideAuraTime = true }
    onFlag(cd, true)
    eq("旗標 true＋藏 ⇒ auraHidden", rec.auraHidden, true)
    eq("換色當冷卻那段", rec.auraTime, false)
    calls = {}
    onSet(cd, 100, 20, 1)
    local u = last("SetUseAuraDisplayTime")
    eq("自己關掉增益持續時間", u and u[2], false)
    eq("自己叫的 SetUseAuraDisplayTime 不清掉記號", rec.auraHidden, true)
    local fd = last("FromDur")
    eq("餵技能冷卻的 duration 物件（原封轉交）", fd and fd[2], curDur)
    eq("clearIfZero", fd and fd[3], true)
    eq("非充能：畫轉圈", last("SetDrawSwipe") and last("SetDrawSwipe")[2], true)
    eq("探針走 ArmProbe（同一個物件）", glow.armed[#glow.armed], curDur)
    eq("不叫 OnItemSetCooldown", glow.setCD, 0)
    eq("明文確認進了冷卻 ⇒ CooldownStarted", glow.started, 1)
    near("倒數原色", fs.colors[#fs.colors][2], 1)
    eq("冷卻中去飽和：曲線求值後 SetDesaturation", last("SetDesaturation") and last("SetDesaturation")[2], 1)
    check("曲線建了", curvePoints == 3)
    -- 顯示要含 GCD（目標一直掛著減益的格不能從此沒有 GCD）；去飽和與探針照舊用不含 GCD 的
    gcdDur = { EvaluateRemainingDuration = function() return 0 end }
    calls = {}
    onSet(cd, 100, 20, 1)
    eq("顯示含 GCD 的物件", last("FromDur") and last("FromDur")[2], gcdDur)
    eq("去飽和照不含 GCD 的", rec.auraDur, curDur)
    eq("探針照不含 GCD 的", glow.armed[#glow.armed], curDur)
    gcdDur = nil

    -- 暴雪接著寫 SetDesaturated(false)（增益期間）：照我們的冷卻重算
    calls = {}
    icon:SetDesaturated(false)
    eq("暴雪寫 false 後重算去飽和", last("SetDesaturation") and last("SetDesaturation")[2], 1)
    -- 秘密的求值結果原樣轉交
    local sv = Secret()
    curDur.EvaluateRemainingDuration = function() return sv end
    calls = {}
    check("秘密求值不報錯", pcall(icon.SetDesaturated, icon, Secret()))
    check("秘密求值原樣交給 SetDesaturation", last("SetDesaturation") and last("SetDesaturation")[2] == sv)
    curDur.EvaluateRemainingDuration = function() return 1 end
    -- 設定關掉冷卻中去飽和 ⇒ 走原本那條（SetDesaturated(false)），不求值
    rec.style.desaturate = false
    calls = {}
    onSet(cd, 100, 20, 1)
    eq("關掉去飽和：蓋掉時不 SetDesaturation", count("SetDesaturation"), 0)
    rec.style.desaturate = nil
    -- 求值失敗 ⇒ 不動、不報錯
    curDur.EvaluateRemainingDuration = function() error("boom") end
    calls = {}
    check("求值失敗不報錯", pcall(onSet, cd, 100, 20, 1))
    eq("求值失敗不 SetDesaturation", count("SetDesaturation"), 0)
    curDur.EvaluateRemainingDuration = function() return 1 end

    -- 探針只在真的冷卻時武裝
    local n = #glow.armed
    cdInfo = { isActive = false, isOnGCD = false }
    onSet(cd, 100, 20, 1)
    eq("技能沒在冷卻 ⇒ 不武裝", #glow.armed, n)
    cdInfo = { isActive = true, isOnGCD = true }
    onSet(cd, 100, 20, 1)
    eq("只是 GCD ⇒ 不武裝", #glow.armed, n)
    cdInfo = { isActive = Secret(), isOnGCD = Secret() }
    check("旗標秘密不報錯", pcall(onSet, cd, 100, 20, 1))
    eq("旗標讀不到 ⇒ 武裝", #glow.armed, n + 1)
    cdInfo = { isActive = true, isOnGCD = false }

    -- 沒有 duration 物件 ⇒ Clear，且不當成轉好
    curDur = nil
    calls = {}
    local cl0 = glow.cleared
    onSet(cd, 100, 20, 1)
    eq("拿不到物件 ⇒ Clear", count("Clear"), 1)
    eq("自己 Clear 不進 Glow.OnItemClear", glow.cleared, cl0)
    eq("沒有物件不武裝", #glow.armed, n + 1)
    calls = {}
    icon:SetDesaturated(false)
    eq("沒有物件：暴雪的 false 不動", count("SetDesaturation"), 0)
    curDur = { EvaluateRemainingDuration = function() return 1 end }
    -- 暴雪自己的 Clear 照舊轉給 Glow
    onClear(cd)
    eq("暴雪的 Clear 照舊轉給 Glow", glow.cleared, cl0 + 1)
    -- 暴雪「到期」那條只 Clear、不寫旗標 ⇒ 旗標歸零（痛苦詛咒掉了還亮著的成因）
    eq("沒寫旗標就 Clear ⇒ 不在增益", rec.auraFlag, false)
    eq("沒寫旗標就 Clear ⇒ 不再藏", rec.auraHidden, false)
    -- 同一次刷新：先寫 true 再 Clear（零長度）⇒ 照暴雪剛寫的
    onFlag(cd, true)
    onClear(cd)
    eq("寫了 true 接著 Clear ⇒ 旗標照舊", rec.auraFlag, true)
    -- 下一次刷新又只 Clear ⇒ 這次才歸零
    onClear(cd)
    eq("下一次只 Clear ⇒ 歸零", rec.auraFlag, false)
    onFlag(cd, true)                     -- 回到「增益中＋藏」讓下面的充能測試照舊

    -- 充能：「還有充能／0 充能」看 GetSpellCooldown 的明文旗標（isActive 且不是 GCD ＝ 0 充能），充能數不讀
    -- （戰鬥中是秘密值）；去飽和一律看「不含 GCD 的技能冷卻」那顆物件（有充能時引擎給零）
    local realInfo = C.Info
    C.Info = function(id) return { spellID = id * 100, charges = true } end
    cdInfo = { isActive = false, isOnGCD = false }                  -- 技能本身沒在冷卻 ＝ 還有充能
    chargeInfo = { currentCharges = Secret(), maxCharges = 2, isActive = true }   -- 回充在跑
    curDur.EvaluateRemainingDuration = function() return 0 end     -- 有充能時不含 GCD 的技能冷卻是零
    calls = {}
    n = #glow.armed
    onSet(cd, 100, 20, 1)
    eq("充能：餵回充的物件", last("FromDur") and last("FromDur")[2], chargeDur)
    eq("充能：不畫轉圈", last("SetDrawSwipe") and last("SetDrawSwipe")[2], false)
    eq("充能：畫邊緣", last("SetDrawEdge") and last("SetDrawEdge")[2], true)
    eq("充能回充中 ⇒ 武裝", glow.armed[#glow.armed], chargeDur)
    eq("充能：去飽和照技能冷卻那顆物件（有充能 ⇒ 0）", last("SetDesaturation") and last("SetDesaturation")[2], 0)
    eq("充能：去飽和的物件是不含 GCD 的技能冷卻", rec.auraDur, curDur)
    chargeInfo = { currentCharges = Secret(), maxCharges = 2, isActive = false }  -- 回充沒在跑 ＝ 滿了
    n = #glow.armed
    onSet(cd, 100, 20, 1)
    eq("充能滿了 ⇒ 不武裝", #glow.armed, n)
    cdInfo = { isActive = true, isOnGCD = false }                   -- 技能本身在真的冷卻 ＝ 0 充能
    chargeInfo = { currentCharges = Secret(), maxCharges = Secret(), isActive = true }
    curDur.EvaluateRemainingDuration = function() return 1 end
    calls = {}
    onSet(cd, 100, 20, 1)
    eq("0 充能 ⇒ 改餵技能冷卻", last("FromDur") and last("FromDur")[2], curDur)
    eq("0 充能 ⇒ 畫轉圈", last("SetDrawSwipe") and last("SetDrawSwipe")[2], true)
    eq("0 充能 ⇒ 去飽和", last("SetDesaturation") and last("SetDesaturation")[2], 1)
    cdInfo = { isActive = true, isOnGCD = true }                    -- 只是 GCD ＝ 還有充能
    calls = {}
    onSet(cd, 100, 20, 1)
    eq("GCD 中還有充能 ⇒ 走回充那條", last("FromDur") and last("FromDur")[2], chargeDur)
    -- 自帶短冷卻的充能技能（閃光術）：兩次施放之間旗標也是「isActive 且不是 GCD」、技能冷卻那顆物件有長度，
    -- 但還有充能 ⇒ 暴雪那一格說「充能在手」就走回充那條、不灰
    cdInfo = { isActive = true, isOnGCD = false }
    chargeInfo = { currentCharges = Secret(), maxCharges = 3, isActive = true }
    curDur.EvaluateRemainingDuration = function() return 1 end      -- 短冷卻：物件有長度
    item.HasVisualDataSource_Charges = function() return true end
    calls = {}
    onSet(cd, 100, 20, 1)
    eq("短冷卻、暴雪說充能在手 ⇒ 走回充那條", last("FromDur") and last("FromDur")[2], chargeDur)
    eq("短冷卻、充能在手 ⇒ 只畫邊緣", last("SetDrawSwipe") and last("SetDrawSwipe")[2], false)
    eq("短冷卻、充能在手 ⇒ 不灰", last("SetDesaturation") and last("SetDesaturation")[2], 0)
    eq("短冷卻、充能在手：記在 rec 上", rec.auraInHand, true)
    calls = {}
    icon:SetDesaturated(false)                                      -- 暴雪增益期間寫 false ⇒ 後掛勾照樣不灰
    eq("充能在手：後掛勾也寫 0", last("SetDesaturation") and last("SetDesaturation")[2], 0)
    -- 暴雪說沒有充能在手（0 層；上限 3 層也準）⇒ 技能冷卻、轉圈、去飽和
    item.HasVisualDataSource_Charges = function() return false end
    calls = {}
    onSet(cd, 100, 20, 1)
    eq("暴雪說沒有充能 ⇒ 改餵技能冷卻", last("FromDur") and last("FromDur")[2], curDur)
    eq("暴雪說沒有充能 ⇒ 畫轉圈", last("SetDrawSwipe") and last("SetDrawSwipe")[2], true)
    eq("暴雪說沒有充能 ⇒ 去飽和", last("SetDesaturation") and last("SetDesaturation")[2], 1)
    eq("暴雪說沒有充能：不記在手", rec.auraInHand, nil)
    item.HasVisualDataSource_Charges = nil
    -- 旗標讀不到：退回比充能數（明文）
    cdInfo = { isActive = Secret(), isOnGCD = Secret() }
    chargeInfo = { currentCharges = 0, maxCharges = 2 }
    calls = {}
    onSet(cd, 100, 20, 1)
    eq("旗標秘密、充能數 0 ⇒ 改餵技能冷卻", last("FromDur") and last("FromDur")[2], curDur)
    chargeInfo = { currentCharges = 1, maxCharges = 2 }
    calls = {}
    onSet(cd, 100, 20, 1)
    eq("旗標秘密、充能數 1 ⇒ 走回充那條", last("FromDur") and last("FromDur")[2], chargeDur)
    -- 全部讀不到 ⇒ 走回充那條、去飽和照樣算（物件另拿）
    chargeInfo = { currentCharges = Secret(), maxCharges = Secret() }
    calls = {}
    check("充能數秘密不報錯", pcall(onSet, cd, 100, 20, 1))
    eq("旗標與充能數都讀不到 ⇒ 走回充那條", last("FromDur") and last("FromDur")[2], chargeDur)
    eq("都讀不到 ⇒ 去飽和的物件照樣是技能冷卻", rec.auraDur, curDur)
    eq("都讀不到 ⇒ 去飽和照樣算", last("SetDesaturation") and last("SetDesaturation")[2], 1)
    cdInfo = { isActive = true, isOnGCD = false }

    -- 暴雪標了「可以有充能」、實際只有一次（武器戰法術反射沒點第二次充能的天賦）：
    -- 回充永遠是零，問它就什麼都畫不出來 ⇒ 照一般技能餵冷卻（2026-10-04 回報）
    chargeInfo = { currentCharges = 1, maxCharges = 1 }
    calls = {}
    onSet(cd, 100, 20, 1)
    eq("上限 1 ⇒ 餵技能冷卻", last("FromDur") and last("FromDur")[2], curDur)
    eq("上限 1 ⇒ 畫轉圈", last("SetDrawSwipe") and last("SetDrawSwipe")[2], true)
    chargeInfo = nil
    calls = {}
    onSet(cd, 100, 20, 1)
    eq("GetSpellCharges 回 nil ⇒ 餵技能冷卻", last("FromDur") and last("FromDur")[2], curDur)
    -- 讀不到（秘密）⇒ 用同一招上次記的；換了一招 ⇒ 不沿用
    local r1 = {}
    chargeInfo = { currentCharges = 1, maxCharges = 1 }
    eq("IsChargeSpell 明文 1", D.IsChargeSpell(r1, 5, true), false)
    chargeInfo = { currentCharges = Secret(), maxCharges = Secret() }
    eq("IsChargeSpell 秘密 ⇒ 沿用上次", D.IsChargeSpell(r1, 5, true), false)
    eq("IsChargeSpell 秘密、換了一招 ⇒ 退回旗標", D.IsChargeSpell(r1, 6, true), true)
    eq("IsChargeSpell 旗標 false ⇒ 不問", D.IsChargeSpell(r1, 6, false), false)
    chargeInfo = { currentCharges = 2, maxCharges = 2 }
    eq("IsChargeSpell 明文 2", D.IsChargeSpell(r1, 6, true), true)

    -- 充能技能、沒在倒光環時間的格：去飽和照暴雪的，不重算（12.1.7 暴雪自己聽 SPELL_UPDATE_CHARGES；
    -- 我們照引擎物件重算會把閃光術兩次施放之間的短冷卻當成真冷卻）
    do
        local icon2 = {
            GetObjectType = function() return "Texture" end,
            SetDesaturated = function(_, v) log("SetDesaturated2", v) end,
            SetDesaturation = function(_, v) log("SetDesaturation2", v) end,
        }
        local cd2 = { SetCooldown = function() end, Clear = function() end, GetCountdownFontString = function() return fs end }
        local item2 = { Cooldown = cd2, Icon = icon2 }
        local rec2 = { barKey = "essential", cooldownID = 12, claimKey = "essential", auraFlag = false,
                       style = { cdColor = { 1, 1, 1, 1 } } }
        ns.Viewers.frames[item2] = rec2
        local h1 = #hooks
        D.HookItem(item2, rec2)
        local onDesat2
        for i = h1 + 1, #hooks do
            if hooks[i].t == icon2 and hooks[i].name == "SetDesaturated" then onDesat2 = hooks[i].fn end
        end
        check("第二格掛了 SetDesaturated 後掛勾", onDesat2 ~= nil)
        chargeInfo = { currentCharges = Secret(), maxCharges = 2, isActive = true }
        curDur.EvaluateRemainingDuration = function() return 1 end
        calls = {}
        onDesat2(icon2, false)
        eq("充能技能：暴雪寫 false ⇒ 不重算", count("SetDesaturation2"), 0)
        onDesat2(icon2, true)
        eq("充能技能：暴雪寫 true ⇒ 不重算", count("SetDesaturation2"), 0)
        check("傳進來的值是秘密也不報錯", pcall(onDesat2, icon2, Secret()))
        eq("沒有回寫 SetDesaturated", count("SetDesaturated2"), 0)
        -- 關掉「冷卻中去飽和」照舊壓回 false
        rec2.style.desaturate = false
        calls = {}
        onDesat2(icon2, true)
        eq("關掉去飽和：照舊壓回 false", last("SetDesaturated2") and last("SetDesaturated2")[2], false)
        rec2.style.desaturate = nil

        -- 暴雪那一格「還有充能在手」（D.ChargesInHand）：方法優先、退回欄位；讀不到 ⇒ nil
        eq("在手：方法回 true", D.ChargesInHand({ HasVisualDataSource_Charges = function() return true end }), true)
        eq("在手：方法回 false", D.ChargesInHand({ HasVisualDataSource_Charges = function() return false end }), false)
        eq("在手：沒有方法 ⇒ 看欄位", D.ChargesInHand({ wasSetFromCharges = true }), true)
        eq("在手：方法拋錯 ⇒ 看欄位", D.ChargesInHand({ HasVisualDataSource_Charges = function() error("x") end,
            wasSetFromCharges = false }), false)
        eq("在手：都沒有 ⇒ nil", D.ChargesInHand({}), nil)
        eq("在手：秘密值 ⇒ nil", D.ChargesInHand({ wasSetFromCharges = Secret() }), nil)
        eq("在手：不是表 ⇒ nil", D.ChargesInHand(nil), nil)

        -- 自訂法術用的階梯（D.DesatCurveFor）：自帶短冷卻的充能技能（閃光術 0.5 秒）往後挪到「短冷卻＋0.1 秒」
        do
            local oldCreate = env.C_CurveUtil.CreateCurve
            local made = {}
            env.C_CurveUtil.CreateCurve = function()
                local c = { pts = {}, SetType = function() end }
                c.AddPoint = function(self, x, y) self.pts[#self.pts + 1] = { x, y } end
                made[#made + 1] = c
                return c
            end
            env.GetSpellBaseCooldown = function() return 500, 0 end
            local keepInfo = cdInfo
            cdInfo = { isActive = false, isOnGCD = false }          -- 沒在冷卻：ShortCD 不會說「0 充能」
            local used = D.DesatCurveFor(1200)
            cdInfo = keepInfo
            eq("短冷卻：另建一顆曲線", #made, 1)
            check("短冷卻：回的是那一顆", used ~= nil and used == made[1])
            eq("短冷卻：階梯在 0.6 秒", used and used.pts[2] and used.pts[2][1], 0.6)
            cdInfo = { isActive = false, isOnGCD = false }
            D.DesatCurveFor(1200)
            cdInfo = keepInfo
            eq("短冷卻：曲線照長度快取", #made, 1)
            -- ShortCD 確認是 0 充能（旗標成立超過間隔）⇒ 原本那顆，準到零
            do
                local keep = cdInfo
                cdInfo = { isActive = true, isOnGCD = false }
                ns.ShortCD.state[1200] = { since = state.now - 5, idle = true }
                check("確認 0 充能 ⇒ 原本那顆（準到零）", D.DesatCurveFor(1200) == D.DesatCurve())
                ns.ShortCD.state[1200] = { idle = false }
                check("間隔內 ⇒ 挪後的那顆", D.DesatCurveFor(1200) == made[1])
                ns.ShortCD.state[1200] = nil
                cdInfo = keep
            end
            env.GetSpellBaseCooldown = function() return 0, 0 end
            check("沒有短冷卻 ⇒ 原本那顆", D.DesatCurveFor(1200) == D.DesatCurve())
            env.GetSpellBaseCooldown = function() return 25000, 0 end
            check("太長不像間隔（天賦才給充能）⇒ 原本那顆", D.DesatCurveFor(1200) == D.DesatCurve())
            env.GetSpellBaseCooldown = function() return Secret() end
            check("讀到秘密值 ⇒ 原本那顆", D.DesatCurveFor(1200) == D.DesatCurve())
            env.GetSpellBaseCooldown = nil
            env.C_CurveUtil.CreateCurve = oldCreate
        end

        -- SPELL_UPDATE_CHARGES：延一幀，只重餵蓋掉增益那一段的格（第一格）；一般的充能格不碰
        local onCharges = events.SPELL_UPDATE_CHARGES and events.SPELL_UPDATE_CHARGES.decorate_desat
        check("登記了 SPELL_UPDATE_CHARGES", onCharges ~= nil)
        deferred = {}
        calls = {}
        onCharges()
        onCharges()
        eq("同一幀只排一次", #deferred, 1)
        eq("事件當下不動", count("SetDesaturation"), 0)
        Flush()
        eq("延一幀：一般的充能格不碰", count("SetDesaturation2"), 0)
        check("延一幀：蓋掉增益那一段的格重餵一次", count("SetDesaturation") >= 1)
        ns.Viewers.frames[item2] = nil
    end

    -- 隱藏 GCD 轉圈：只有一次的「充能旗標」技能要問技能冷卻，不能問回充（回充永遠是零 ⇒ 冷卻框一直藏著）
    do
        local asked
        local saveCD, saveCh = env.C_Spell.GetSpellCooldownDuration, env.C_Spell.GetSpellChargeDuration
        env.C_Spell.GetSpellCooldownDuration = function() asked = "cooldown"; return { IsZero = function() return false end } end
        env.C_Spell.GetSpellChargeDuration = function() asked = "charge"; return { IsZero = function() return true end } end
        local alphaSet
        local gcdCD = { SetAlphaFromBoolean = function(_, z, a, b) alphaSet = z and a or b end, SetAlpha = function() end }
        local grec = { cooldownID = 7, style = { hideGCD = true } }
        chargeInfo = { currentCharges = 1, maxCharges = 1 }
        D.ApplyGCDAlpha({ Cooldown = gcdCD }, grec)
        eq("藏GCD：上限 1 ⇒ 問技能冷卻", asked, "cooldown")
        eq("藏GCD：上限 1、冷卻中 ⇒ 冷卻框看得到", alphaSet, 1)
        chargeInfo = { currentCharges = 1, maxCharges = 2 }
        D.ApplyGCDAlpha({ Cooldown = gcdCD }, grec)
        eq("藏GCD：上限 2 ⇒ 問回充", asked, "charge")
        env.C_Spell.GetSpellCooldownDuration, env.C_Spell.GetSpellChargeDuration = saveCD, saveCh
    end

    -- 裝備欄項目不蓋
    C.Info = function(id) return { spellID = id * 100, equipSlot = 13 } end
    onFlag(cd, true)
    eq("裝備欄項目 ⇒ 不藏", rec.auraHidden, false)
    eq("裝備欄項目照常換色", rec.auraTime, true)
    calls = {}
    local sc0 = glow.setCD
    onSet(cd, 100, 20, 1)
    eq("裝備欄項目不餵物件", count("FromDur"), 0)
    eq("裝備欄項目走正常探針", glow.setCD, sc0 + 1)
    C.Info = realInfo

    -- 不藏 ⇒ 什麼都不蓋
    rec.style.hideAuraTime = false
    onFlag(cd, true)
    eq("不藏 ⇒ auraHidden false", rec.auraHidden, false)
    eq("不藏 ⇒ 增益那段換色", rec.auraTime, true)
    calls = {}
    sc0 = glow.setCD
    onSet(cd, 100, 20, 1)
    eq("不藏：不餵物件", count("FromDur"), 0)
    eq("不藏：不關增益持續時間", count("SetUseAuraDisplayTime"), 0)
    eq("不藏：走正常探針", glow.setCD, sc0 + 1)
    near("不藏：增益那段黃", fs.colors[#fs.colors][2], 0.85)

    -- 秘密旗標 ⇒ 不藏
    rec.style.hideAuraTime = true
    check("秘密旗標不報錯", pcall(onFlag, cd, Secret()))
    eq("秘密旗標 ⇒ 不藏", rec.auraHidden, false)
    -- 增益結束（暴雪寫 false）⇒ 正常路徑
    onFlag(cd, true)
    eq("又進增益 ⇒ 藏", rec.auraHidden, true)
    onFlag(cd, false)
    eq("增益結束 ⇒ 不藏", rec.auraHidden, false)
    eq("增益結束清掉物件", rec.auraDur, nil)

    -- 設定切換（Apply 末尾 SyncAuraHide）：增益中改成不顯示 ⇒ 當場蓋
    rec.style.hideAuraTime = false
    onFlag(cd, true)
    rec.style.hideAuraTime = true
    calls = {}
    D.SyncAuraHide(item, rec)
    eq("切成不顯示 ⇒ 當場蓋", last("FromDur") and last("FromDur")[2], curDur)
    eq("切成不顯示 ⇒ 換色當冷卻", rec.auraTime, false)
    -- 改回顯示：不做事，等暴雪下一次刷新；這之前照原色
    rec.style.hideAuraTime = false
    calls = {}
    D.SyncAuraHide(item, rec)
    eq("切回顯示 ⇒ 不藏", rec.auraHidden, false)
    eq("切回顯示 ⇒ 不碰 Cooldown", #calls, 0)
    eq("切回顯示 ⇒ 暴雪刷新前照原色", rec.auraTime, false)
    onFlag(cd, true)
    eq("暴雪刷新後 ⇒ 增益那段換色", rec.auraTime, true)
    -- 沒在增益：同步什麼都不做
    onFlag(cd, false)
    rec.style.hideAuraTime = true
    calls = {}
    D.SyncAuraHide(item, rec)
    eq("沒在增益 ⇒ 同步不蓋", #calls, 0)

    -- 自訂框不同步
    local crec = { custom = true, style = { hideAuraTime = true }, auraFlag = true }
    calls = {}
    D.SyncAuraHide({ Cooldown = cd }, crec)
    eq("自訂框不同步", #calls, 0)

    ns.Viewers.frames[item] = nil
    ns.Glow = nil
    for k, v in pairs(savedSpell) do env.C_Spell[k] = v end
end

------------------------------------------------------------
-- 8. /mcdm perf
------------------------------------------------------------
do
    env.SlashCmdList = env.SlashCmdList or {}
    ns.L = ns.L or setmetatable({}, { __index = function(_, k) return k end })
    ns.PREFIX_COLOR = ns.PREFIX_COLOR or ""
    Load("Api.lua")

    -- 純函式：計數表 → 文字行
    local lines = ns.PerfLines({
        { key = "a", label = "A", n = 100 },
        { key = "b", label = "B", n = 25, of = "a" },
        { key = "c", label = "C", n = nil },
        { label = "G", n = 3, gauge = true },
        { key = "d", label = "D", n = 5, of = "zero" },
        { key = "zero", label = "Z", n = 0 },
    }, 10)
    eq("perf 行數", #lines, 7)
    eq("perf 第一行是經過秒數", lines[1], "  自上次重設 10.0 秒")
    eq("perf 總數與每秒", lines[2], "  A：100  每秒 10.0")
    eq("perf 佔幾 %", lines[3], "  B：25  每秒 2.5（25%）")
    eq("perf 沒有的計數", lines[4], "  C：—（沒有這個計數）")
    eq("perf 現況值不算每秒", lines[5], "  G：3（現況）")
    eq("perf 分母 0 不印 %", lines[6], "  D：5  每秒 0.5")
    local l0 = ns.PerfLines({ { key = "a", label = "A", n = 4 } }, 0)
    eq("perf 經過 0 秒 ⇒ 不算每秒（標題）", l0[1], "  自上次重設不到一秒（不算每秒）")
    eq("perf 經過 0 秒 ⇒ 不算每秒", l0[2], "  A：4")
    eq("perf 經過秒數不是數字", ns.PerfLines({}, nil)[1], "  自上次重設不到一秒（不算每秒）")

    -- 純函式：脫戰那一行
    eq("perf 脫戰那一行", ns.PerfSummary({
        { key = "Bars.flushes", n = 12 },
        { key = "Decorate.applyCalls", n = 40 },
        { key = "Decorate.applySkipped", n = 30 },
        { key = "Visibility.snapshots" },
    }, 61.4), "這一場 61 秒：Flush 12、Apply 40（跳過 30）")
    eq("perf 脫戰那一行（沒有計數）", ns.PerfSummary({}, nil), "這一場 0 秒：（沒有計數）")

    -- 指令
    local printed = {}
    local savedPrint = env.print
    env.print = function(s) printed[#printed + 1] = tostring(s) end
    local function Has(text)
        for _, s in ipairs(printed) do if s:find(text, 1, true) then return true end end
        return false
    end
    ns.Bars.flushes = 5
    ns.Perf("reset")
    eq("reset 不動模組上的計數（B.flushes 是排版世代）", ns.Bars.flushes, 5)
    ns.Bars.flushes = 8
    state.now = state.now + 3
    printed = {}
    ns.Perf()
    check("reset 之後印的是差值", Has("  排版 Flush：3  每秒 1.0"), table.concat(printed, "\n"))
    check("沒載入的模組印「沒有這個計數」", Has("  征戰聖擊鏡射 OnUpdate：—（沒有這個計數）"))
    check("Decorate 的計數接上了", Has("  SetCooldown 掛勾：") and not Has("  SetCooldown 掛勾：—"))
    printed = {}
    ns.Perf("reset")
    ns.Perf()
    check("再 reset ⇒ 歸零", Has("  排版 Flush：0"))

    -- log 開關＋這一場
    local sv = env.MiliUI_CooldownManager_DB
    sv.perfLog = nil
    ns.Perf("log")
    eq("log 打開", sv.perfLog, true)
    local dis, en = events.PLAYER_REGEN_DISABLED.perf, events.PLAYER_REGEN_ENABLED.perf
    dis()
    ns.Bars.flushes = ns.Bars.flushes + 2
    state.now = state.now + 5
    printed = {}
    en()
    check("脫戰印這一場", Has("這一場 5 秒：Flush 2"), table.concat(printed, "\n"))
    ns.Perf("log")
    eq("log 關掉", sv.perfLog, false)
    dis()
    printed = {}
    en()
    eq("log 關著 ⇒ 脫戰不印", #printed, 0)
    printed = {}
    en()
    eq("沒進戰鬥就脫戰 ⇒ 不印", #printed, 0)
    env.print = savedPrint
end

------------------------------------------------------------
-- 9. 重新取出只補做（效能 #14）：簽章命中＋rec.reacquired ⇒ D.Reattach
--    暴雪取出時的 SetTimerShown 會重寫 SetHideCountdownNumbers（圖示類），只補這一樣
------------------------------------------------------------
do
    local function Cd()
        local cd = { hides = {} }
        function cd:SetHideCountdownNumbers(v) self.hides[#self.hides + 1] = v end
        return cd
    end
    local item = { Cooldown = Cd() }
    local rec = { cooldownID = 11, barKey = "essential" }
    local style = D.Resolve("essential")
    local sig = D.Signature(style, 11, D.SpellStyle("essential", 11), 30, 30)
    rec.decorated, rec.decoratedBar = sig, "essential"
    local skip0, re0 = D.applySkipped, D.applyReattach

    D.Apply(item, rec, "essential", 30, 30)
    eq("沒標重新取出：簽章命中照樣跳過", D.applySkipped, skip0 + 1)
    eq("沒標重新取出：不補做", #item.Cooldown.hides, 0)

    rec.reacquired = true
    D.Apply(item, rec, "essential", 30, 30)
    eq("重新取出＋簽章命中：走 Reattach", D.applyReattach, re0 + 1)
    eq("Reattach：補回倒數數字的開關", #item.Cooldown.hides, 1)
    eq("Reattach：照「隱藏倒數文字」（沒設 ＝ 顯示）", item.Cooldown.hides[1], false)
    eq("Reattach：清掉旗標", rec.reacquired, nil)

    D.Apply(item, rec, "essential", 30, 30)
    eq("清掉之後再命中：不再補做", #item.Cooldown.hides, 1)

    -- 長條：暴雪取出只動 Duration 的 Show（我們只調 alpha）、SetBarContent 有後掛勾 ⇒ 不補，但旗標照清
    local barRec = { reacquired = true }
    D.Reattach({ Cooldown = Cd(), Bar = {} }, barRec, {}, true)
    eq("長條 Reattach：清掉旗標", barRec.reacquired, nil)
    -- 隱藏倒數文字的法術
    local it2 = { Cooldown = Cd() }
    D.Reattach(it2, { reacquired = true }, { hideCooldownText = true }, false)
    eq("隱藏倒數文字：補成藏", it2.Cooldown.hides[1], true)
end

------------------------------------------------------------
-- 10. AfterCooldown 去重（效能修整 E2 #9）：倒數色＋formatter 只在「樣式那包換了／增益↔冷卻那一段換了／
--     重新取出」時重寫；轉圈色與邊緣暴雪每次刷新都重寫（RefreshSpellCooldownInfo／CooldownFrame_Set），照舊每次蓋
------------------------------------------------------------
do
    local fs = { colors = {} }
    function fs:SetTextColor(r, g, b, a2) self.colors[#self.colors + 1] = { r, g, b, a2 } end
    local fmts, swipes, edges = {}, {}, {}
    local cd = {
        SetCooldown = function() end, Clear = function() end,
        SetUseAuraDisplayTime = function() end,
        GetUseAuraDisplayTime = function() return false end,
        GetCountdownFontString = function() return fs end,
        SetCountdownFormatter = function(_, f) fmts[#fmts + 1] = f end,
        SetSwipeColor = function(_, r, g, b, a) swipes[#swipes + 1] = { r, g, b, a } end,
        SetDrawEdge = function(_, v) edges[#edges + 1] = v end,
        SetHideCountdownNumbers = function() end,
    }
    local item = { Cooldown = cd }
    local rec = { barKey = "essential", cooldownID = 12 }
    ns.Viewers.frames[item] = rec
    local h0 = #hooks
    D.HookItem(item, rec)
    local onFlag, onSet
    for i = h0 + 1, #hooks do
        if hooks[i].t == cd and hooks[i].name == "SetUseAuraDisplayTime" then onFlag = hooks[i].fn end
        if hooks[i].t == cd and hooks[i].name == "SetCooldown" then onSet = hooks[i].fn end
    end
    local function Style()
        return { cdColor = { 1, 1, 1, 1 }, durColor = { 1, 0.85, 0.1, 1 }, cdFmt = "CD", durFmt = "DUR",
                 swipe = { 0, 0, 0, 0.8 }, durSwipe = { 1, 0.9, 0.5, 0.5 }, drawEdge = false }
    end
    rec.style = Style()
    onFlag(cd, true)
    local w0, c0 = D.afterCooldownWrites, #fs.colors
    onSet(cd, 1, 2, 1); onSet(cd, 1, 2, 1); onSet(cd, 1, 2, 1)
    eq("去重：同一包樣式、同一段 ⇒ 倒數色只寫一次", #fs.colors, c0 + 1)
    eq("去重：formatter 也只寫一次", #fmts, 1)
    eq("去重：afterCooldownWrites 數實際寫入", D.afterCooldownWrites, w0 + 1)
    eq("轉圈色照舊每次蓋（暴雪每次刷新都重寫）", #swipes, 3)
    eq("邊緣照舊每次蓋（CooldownFrame_Set 每次都重寫）", #edges, 3)
    near("轉圈色：增益那一段", swipes[3][2], 0.9)

    onFlag(cd, false)
    onSet(cd, 1, 2, 1)
    eq("增益 → 冷卻那一段 ⇒ 重寫", #fs.colors, c0 + 2)
    near("冷卻那一段 ⇒ 原色", fs.colors[#fs.colors][2], 1)
    eq("冷卻那一段 ⇒ 冷卻的 formatter", fmts[#fmts], "CD")
    onSet(cd, 1, 2, 1)
    eq("同一段再刷新 ⇒ 不寫", #fs.colors, c0 + 2)
    near("轉圈色：冷卻那一段", swipes[#swipes][4], 0.8)

    rec.style = Style()                 -- D.Apply 套完換成新表
    onSet(cd, 1, 2, 1)
    eq("樣式那包換了 ⇒ 重寫", #fs.colors, c0 + 3)

    D.Reattach(item, rec, {}, false)    -- 重新取出
    onSet(cd, 1, 2, 1)
    eq("重新取出（Reattach）⇒ 重寫", #fs.colors, c0 + 4)
    onSet(cd, 1, 2, 1)
    eq("重新取出之後同一段 ⇒ 不寫", #fs.colors, c0 + 4)

    -- 頂著 A 的增益（allAura）：旗標怎麼變都算增益那一段
    rec.style = Style(); rec.style.allAura = true
    onFlag(cd, false)
    onSet(cd, 1, 2, 1)
    near("allAura ⇒ 增益色", fs.colors[#fs.colors][2], 0.85)
    local n = #fs.colors
    onFlag(cd, true)
    onSet(cd, 1, 2, 1)
    eq("allAura：旗標變了但段落沒變 ⇒ 不寫", #fs.colors, n)
    ns.Viewers.frames[item] = nil
end

------------------------------------------------------------
-- 11. 前置鍵接進 D.Apply：命中數 applyPre；InvalidateAll／覆寫寫入／尺寸變了 ⇒ 不中、照簽章走
------------------------------------------------------------
do
    local function Cd()
        local cd = { hides = {} }
        function cd:SetHideCountdownNumbers(v) self.hides[#self.hides + 1] = v end
        return cd
    end
    local item = { Cooldown = Cd() }
    local rec = { cooldownID = 11, barKey = "essential" }
    rec.decorated, rec.decoratedBar = D.Signature(D.Resolve("essential"), 11, D.SpellStyle("essential", 11), 30, 30), "essential"
    D.Apply(item, rec, "essential", 30, 30)            -- 簽章命中 ⇒ 存前置鍵
    local pre0, skip0 = D.applyPre, D.applySkipped
    D.Apply(item, rec, "essential", 30, 30)
    eq("前置鍵命中", D.applyPre, pre0 + 1)
    eq("前置鍵命中 ⇒ 不再算簽章", D.applySkipped, skip0)
    rec.reacquired = true
    local re0 = D.applyReattach
    D.Apply(item, rec, "essential", 30, 30)
    eq("前置鍵命中＋重新取出 ⇒ Reattach", D.applyReattach, re0 + 1)
    eq("前置鍵命中＋重新取出 ⇒ 補回倒數數字開關（照 SpellSetting）", item.Cooldown.hides[#item.Cooldown.hides], false)
    eq("前置鍵命中＋重新取出 ⇒ 清旗標", rec.reacquired, nil)
    -- 覆寫寫入 ⇒ overrideGen 變 ⇒ 前置鍵不中（之後照簽章：簽章也不同 ⇒ 完整重套，這裡的假框跑不了完整 Apply，只驗不中）
    local function Hit() return D.PreKeyMatch(rec, D.styleGen, DB.overrideGen, 11, 30, 30, nil, "essential", false) end
    check("寫入之前：前置鍵中", Hit())
    DB.SetOverride(11, "hideCooldownText", true)
    check("覆寫寫入 ⇒ 前置鍵不中", not Hit())
    check("覆寫寫入 ⇒ 簽章也不同（照簽章完整重套）",
        D.Signature(D.Resolve("essential"), 11, D.SpellStyle("essential", 11), 30, 30) ~= rec.decorated)
    DB.SetOverride(11, "hideCooldownText", nil)
    ns.Viewers.frames[item] = rec
    D.InvalidateAll()
    ns.Viewers.frames[item] = nil
    eq("InvalidateAll ⇒ rec.decorated 清掉", rec.decorated, nil)
    check("InvalidateAll ⇒ 前置鍵不中", not D.PreKeyMatch(rec, D.styleGen, DB.overrideGen, 11, 30, 30, nil, "essential", false))
end

------------------------------------------------------------
-- 12. 挑選器「背包物品」（F6）
------------------------------------------------------------
do
    ns.L = ns.L or setmetatable({}, { __index = function(_, k) return k end })
    Load("Options/Picker.lua")
    local PK = ns.Picker

    -- BagRows：純函式
    local spells = { [10] = true, [20] = true, [30] = true, [40] = true, [50] = true }
    local names = { [10] = "Zeta", [20] = "alpha", [30] = "Beta", [50] = "Beta" }      -- 40 名字還沒載入
    local counts = { [10] = 3, [20] = 1, [30] = 12, [50] = 2 }
    local asked = {}
    local rows = PK.BagRows({ 10, 20, 10, 60, 30, 40, 50, 20, Secret(), 0, -1 },
        function(id) asked[#asked + 1] = id; return spells[id] == true end,
        function(id) return names[id] end,
        function(id) return counts[id] end,
        function(id) return id == 30 end)
    eq("BagRows：去重＋沒使用效果的不列", #rows, 5)
    eq("BagRows：每個 ID 只問一次有沒有使用效果", #asked, 6)
    eq("BagRows：依名字排（不分大小寫）1", rows[1].id, 20)
    eq("BagRows：同名依 ID 2", rows[2].id, 30)
    eq("BagRows：同名依 ID 3", rows[3].id, 50)
    eq("BagRows：依名字排 4", rows[4].id, 10)
    eq("BagRows：名字沒載入的排最後", rows[5].id, 40)
    eq("BagRows：名字沒載入 ⇒ name nil（畫成 #id）", rows[5].name, nil)
    eq("BagRows：數量", rows[1].count, 1)
    eq("BagRows：數量讀不到 ⇒ nil", rows[5].count, nil)
    eq("BagRows：已加入", rows[2].added, true)
    eq("BagRows：沒加入 ⇒ false", rows[1].added, false)
    eq("BagRows：種類", rows[1].kind, "item")
    eq("BagRows：排序用的欄位不外流", rows[1].sortKey, nil)
    eq("BagRows：空清單", #PK.BagRows({}, function() return true end), 0)
    eq("BagRows：scan 不是表", #PK.BagRows(nil, function() return true end), 0)
    local r2 = PK.BagRows({ 7 }, function() return true end, function() return "" end, nil, nil)
    eq("BagRows：空字串名字當沒載入", r2[1].name, nil)
    eq("BagRows：沒給 added ⇒ false", r2[1].added, false)

    -- ScanBags：bag 0～4（Enum.BagIndex），秘密值與空格跳過
    local bags = { [0] = { 101, nil, 102 }, [1] = { Secret(), 103 }, [4] = { 104 }, [5] = { 999 } }
    local slotsAsked = {}
    env.Enum.BagIndex = { Backpack = 0, Bag_4 = 4 }
    env.C_Container = {
        GetContainerNumSlots = function(bag) slotsAsked[bag] = true; return bags[bag] and 3 or 0 end,
        GetContainerItemID = function(bag, slot) return bags[bag] and bags[bag][slot] end,
    }
    local scan = PK.ScanBags()
    eq("ScanBags：只掃 0～4、跳過空格與秘密值", table.concat(scan, ","), "101,102,103,104")
    check("ScanBags：不掃材料包（5）", not slotsAsked[5])
    env.C_Container = nil
    eq("ScanBags：API 不在 ⇒ 空", #PK.ScanBags(), 0)

    -- PresetRows("bag")：接起來
    env.C_Container = {
        GetContainerNumSlots = function(bag) return bag == 0 and 3 or 0 end,
        GetContainerItemID = function(bag, slot) return ({ 201, 202, 201 })[slot] end,
    }
    local savedItem = env.C_Item
    local requested = {}
    env.C_Item = setmetatable({
        GetItemSpell = function(id) if id == 201 then return "使用", 5001 end end,
        GetItemNameByID = function(id) if id == 201 then return "治療石" end end,
        GetItemCount = function(id, bank, uses) check("GetItemCount 參數", bank == false and uses == true); return 4 end,
        RequestLoadItemDataByID = function(id) requested[#requested + 1] = id end,
        IsItemDataCachedByID = function() return true end,
    }, { __index = savedItem })
    local pr = PK.PresetRows("bag", "essential", "shared")
    eq("PresetRows bag：只列有使用效果的", #pr, 1)
    eq("PresetRows bag：ID", pr[1].id, 201)
    eq("PresetRows bag：名字", pr[1].name, "治療石")
    eq("PresetRows bag：數量", pr[1].count, 4)
    eq("PresetRows bag：圖示", pr[1].icon, 800201)
    eq("PresetRows bag：還沒加", pr[1].added, false)
    eq("PresetRows bag：已快取的不要資料", #requested, 0)
    local e = pr[1].make("essential")
    check("PresetRows bag：make 的形狀同自訂物品 ID", e.kind == "item" and e.itemID == 201 and e.bar == "essential")
    check("加到戰隊層", DB.AddCustomTo("shared", e) ~= nil)
    eq("加入後 ⇒ 已加入", PK.PresetRows("bag", "essential", "shared")[1].added, true)
    eq("加入後換範圍 ⇒ 這個專精看得到，仍然已加入", PK.PresetRows("bag", "essential", "spec")[1].added, true)
    -- 名字沒載入 ⇒ 要資料
    env.C_Item.GetItemNameByID = function() return nil end
    local pr2 = PK.PresetRows("bag", "essential", "shared")
    eq("名字沒載入 ⇒ name nil", pr2[1].name, nil)
    eq("名字沒載入 ⇒ 要資料", requested[1], 201)
    env.C_Item = savedItem
    env.C_Container = nil
end

------------------------------------------------------------
-- 13. 長條的漸層填充（F8a）：清洗、簽章片段、上色出口（兩種頂點色模型都對的呼叫順序）
------------------------------------------------------------
do
    eq("漸層：false ⇒ nil", D.CleanGradient(false), nil)
    eq("漸層：沒有終點色 ⇒ nil", D.CleanGradient({ dir = "H" }), nil)
    local g = D.CleanGradient({ color2 = { r = 1, g = 0.5, b = 0 }, dir = "亂寫" })
    eq("漸層：壞方向 ⇒ H", g.dir, "H")
    eq("漸層：alpha 沒給 ⇒ 1", g.color2.a, 1)
    eq("漸層：V 照收", D.CleanGradient({ color2 = {}, dir = "V" }).dir, "V")
    eq("漸層簽章：關", D.GradientSig(false), "-")
    check("漸層簽章：方向不同就不同",
        D.GradientSig({ color2 = { r = 1, g = 1, b = 1, a = 1 }, dir = "H" }) ~= D.GradientSig({ color2 = { r = 1, g = 1, b = 1, a = 1 }, dir = "V" }))
    eq("預設值：漸層關", DB.NewBarTable("bars", "x").bar.gradient, false)

    local savedCC = env.CreateColor
    env.CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
    local calls = {}
    local tex = {}
    function tex:SetVertexColor(r, g, b, a) calls[#calls + 1] = { "v", r, g, b, a } end
    function tex:SetGradient(o, c1, c2) calls[#calls + 1] = { "g", o, c1, c2 } end
    local bar = { color = { r = 0.2, g = 0.3, b = 0.4, a = 1 }, gradient = { dir = "V", color2 = { r = 1, g = 0, b = 0, a = 0.5 } } }
    D.PaintFill(tex, bar)
    eq("漸層：先白", calls[1][1] .. calls[1][2], "v1")
    eq("漸層：再 SetGradient", calls[2][1], "g")
    eq("漸層：V ⇒ VERTICAL", calls[2][2], "VERTICAL")
    eq("漸層：起點＝條色", calls[2][3].r, 0.2)
    eq("漸層：終點＝color2", calls[2][4].a, 0.5)
    calls = {}
    bar.gradient = false
    D.PaintFill(tex, bar)
    eq("關掉：畫過漸層的先洗成白→白", calls[1][1], "g")
    eq("關掉：白", calls[1][3].r, 1)
    eq("關掉：再單色", calls[2][1] .. tostring(calls[2][2]), "v0.2")
    calls = {}
    D.PaintFill(tex, bar)
    eq("沒畫過漸層：只 SetVertexColor", #calls, 1)
    calls = {}
    bar.gradient = { dir = "H", color2 = { r = 1, g = 1, b = 1, a = 1 } }
    D.PaintFill(tex, bar)
    D.PaintFill(tex, bar, { r = 1, g = 0.5, b = 0, a = 1 })
    eq("提醒色：洗掉漸層", calls[3][1], "g")
    eq("提醒色：單色", calls[4][1] .. tostring(calls[4][2]) .. tostring(calls[4][3]), "v10.5")

    -- 反向填充：起點色跟著填充起點 ⇒ 漸層沿填充方向時兩色對調；跨粗細那一軸不動
    local G = { dir = "H", color2 = { r = 1, g = 0, b = 0, a = 0.5 } }
    eq("對調：沒反向 ⇒ 不對調", D.GradientFlip({ gradient = G }), false)
    eq("對調：反向＋橫條 H ⇒ 對調", D.GradientFlip({ gradient = G, reverseFill = true }), true)
    eq("對調：反向＋橫條 V ⇒ 不對調", D.GradientFlip({ gradient = { dir = "V", color2 = {} }, reverseFill = true }), false)
    eq("對調：反向＋直條 V ⇒ 對調", D.GradientFlip({ gradient = { dir = "V", color2 = {} }, reverseFill = true, vertical = true }), true)
    eq("對調：反向＋直條 H ⇒ 不對調", D.GradientFlip({ gradient = G, reverseFill = true, vertical = true }), false)
    eq("對調：沒漸層 ⇒ 不對調", D.GradientFlip({ gradient = false, reverseFill = true }), false)
    calls = {}
    D.PaintFill(tex, { color = { r = 0.2, g = 0.3, b = 0.4, a = 1 }, gradient = G, reverseFill = true })
    eq("反向：左端（SetGradient 第一色）＝color2", calls[2][3].a, 0.5)
    eq("反向：右端（填充起點）＝條色", calls[2][4].r, 0.2)
    eq("預設值：反向填充關", DB.NewBarTable("bars", "x").bar.reverseFill, false)
    env.CreateColor = savedCC
end

------------------------------------------------------------
-- 14. 直向長條的幾何（F8c）：ApplyBarGeometry 的直向分支、暴雪火花轉向與還原
------------------------------------------------------------
do
    local function R()
        local o = { pts = {} }
        function o:ClearAllPoints() self.pts = {} end
        function o:SetPoint(...) self.pts[#self.pts + 1] = { ... } end
        function o:SetSize(w, h) self.w, self.h = w, h end
        function o:SetAlpha(a) self.alpha = a end
        function o:IsShown() return true end
        function o:SetOrientation(v) self.orient = v end
        function o:SetReverseFill(v) self.rev = v end
        function o:SetRotation(v) self.rot = v end
        function o:SetWidth(v) self.sw = v end
        function o:SetHeight(v) self.sh = v end
        return o
    end
    local item, icon, bar, pip, fill = R(), R(), R(), R(), R()
    bar.Pip = pip
    function bar:GetStatusBarTexture() return fill end
    item.Icon, item.Bar = icon, bar
    D.ApplyBarGeometry(item, nil, { h = 220, w = 20, side = "LEFT", gap = 2, vertical = true })
    eq("直向：條身直向", bar.orient, "VERTICAL")
    check("直向：圖示 w×w", icon.w == 20 and icon.h == 20)
    eq("直向：圖示在上", icon.pts[1][1], "TOP")
    eq("直向：條身頂接圖示底", bar.pts[1][3], "BOTTOMLEFT")
    eq("直向：間距往下", bar.pts[1][5], -2)
    eq("直向：暴雪火花錨填充頂緣", pip.pts[1][3], "TOP")
    check("直向：火花轉 90 度", pip.rot and pip.rot > 1.5)
    D.ApplyBarGeometry(item, nil, { h = 220, w = 20, side = "RIGHT", gap = 2, vertical = true })
    eq("直向 RIGHT：圖示在下", icon.pts[1][1], "BOTTOM")
    D.ApplyBarGeometry(item, nil, { h = 20, w = 220, side = "LEFT", gap = 2 })
    eq("橫向：條身橫向", bar.orient, "HORIZONTAL")
    eq("橫向：火花錨回暴雪原本的 RIGHT", pip.pts[1][3], "RIGHT")
    eq("橫向：火花轉回 0", pip.rot, 0)
    pip.pts = { "untouched" }
    D.ApplyBarGeometry(item, nil, { h = 20, w = 220, side = "LEFT", gap = 2 })
    eq("沒轉過的火花不碰", pip.pts[1], "untouched")
    eq("沒反向：SetReverseFill(false) 照寫", bar.rev, false)

    -- 反向填充：條身 SetReverseFill(true)、暴雪火花錨到填充移動的那一端
    D.ApplyBarGeometry(item, nil, { h = 20, w = 220, side = "LEFT", gap = 2, reverse = true })
    eq("反向：SetReverseFill(true)", bar.rev, true)
    eq("反向：條身照舊橫向", bar.orient, "HORIZONTAL")
    eq("反向：暴雪火花錨填充左緣", pip.pts[1][3], "LEFT")
    eq("反向：火花不轉", pip.rot, 0)
    D.ApplyBarGeometry(item, nil, { h = 220, w = 20, side = "LEFT", gap = 2, vertical = true, reverse = true })
    eq("直向反向：火花錨填充底緣", pip.pts[1][3], "BOTTOM")
    check("直向反向：火花轉 90 度", pip.rot and pip.rot > 1.5)
    D.ApplyBarGeometry(item, nil, { h = 20, w = 220, side = "LEFT", gap = 2 })
    eq("關掉反向：SetReverseFill(false)", bar.rev, false)
    eq("關掉反向：火花錨回 RIGHT", pip.pts[1][3], "RIGHT")

    -- 自己的火花（ownPip）：錨在填充移動的那一端
    local own, f2 = R(), R()
    D.AnchorFillPip(own, f2, false, false)
    eq("自己的火花：橫向錨右上", own.pts[1][3], "TOPRIGHT")
    eq("自己的火花：寬 2", own.sw, 2)
    D.AnchorFillPip(own, f2, false, true)
    eq("自己的火花：反向錨左上", own.pts[1][3], "TOPLEFT")
    eq("自己的火花：反向錨左下", own.pts[2][3], "BOTTOMLEFT")
    D.AnchorFillPip(own, f2, true, false)
    eq("自己的火花：直向錨頂緣", own.pts[1][3], "TOPLEFT")
    eq("自己的火花：直向高 2", own.sh, 2)
    D.AnchorFillPip(own, f2, true, true)
    eq("自己的火花：直向反向錨底緣", own.pts[1][3], "BOTTOMLEFT")
    eq("自己的火花：直向反向另一點", own.pts[2][3], "BOTTOMRIGHT")
end

------------------------------------------------------------
-- 15. 增益持續時間不顯示的格：圖示跟著法術走（D.ApplyHiddenIcon）＋冷卻算在當下的覆蓋法術（HideTarget）
------------------------------------------------------------
do
    local function Tex()
        local t = { log = {} }
        function t:SetTexture(v) self.tex = v; self.log[#self.log + 1] = v end
        function t:GetObjectType() return "Texture" end
        return t
    end
    local savedTex = env.C_Spell.GetSpellTexture
    local item = { Icon = Tex() }
    local rec = { barKey = "essential", cooldownID = 12, auraHidden = true }
    ns.Viewers.frames[item] = rec
    itemIDs[item] = 12
    local nh = #hooks
    D.ApplyHiddenIcon(item, rec)
    eq("換成法術圖示（基本法術交給 GetSpellTexture）", item.Icon.tex, 900000 + 1200)
    eq("掛上 SetTexture 後掛勾", #hooks, nh + 1)
    local onTex = hooks[#hooks].fn
    -- 暴雪 RefreshSpellTexture 寫回減益的圖（可能是秘密值）：蓋回法術圖示
    local sec = Secret()
    item.Icon:SetTexture(sec)
    local ok, err = pcall(onTex, item.Icon, sec)
    check("掛勾不碰秘密參數", ok, err)
    eq("暴雪寫回增益圖 ⇒ 蓋回法術圖示", item.Icon.tex, 900000 + 1200)
    -- 動態圖示（GetSpellTexture 第三個回傳）優先，秘密值原樣交給 SetTexture
    env.C_Spell.GetSpellTexture = function(id) return 1, 2, 3 end
    onTex(item.Icon, 0)
    eq("有動態圖示用動態那個", item.Icon.tex, 3)
    local sc = Secret()
    env.C_Spell.GetSpellTexture = function(id) return 1, 2, sc end
    ok, err = pcall(onTex, item.Icon, 0)
    check("動態圖示是秘密值：不拋錯", ok, err)
    eq("秘密值原樣轉交", item.Icon.tex, sc)
    env.C_Spell.GetSpellTexture = function() return nil end
    item.Icon:SetTexture(4242); onTex(item.Icon, 4242)
    eq("查不到圖示 ⇒ 不動", item.Icon.tex, 4242)
    env.C_Spell.GetSpellTexture = savedTex
    -- 不是藏增益的時候（增益結束、或玩家開著增益持續時間）：暴雪的圖留著
    rec.auraHidden = false
    item.Icon:SetTexture(5555); onTex(item.Icon, 5555)
    eq("沒藏增益 ⇒ 暴雪的圖留著", item.Icon.tex, 5555)
    rec.auraHidden = true
    -- 身分對不上（SetCooldownID 剛換）：不動
    itemIDs[item] = 31
    item.Icon:SetTexture(6666); onTex(item.Icon, 6666)
    eq("身分對不上 ⇒ 不動", item.Icon.tex, 6666)
    itemIDs[item] = 12
    -- 自訂圖示優先
    D.ApplyIconOverride(item, rec, 12, false, 135400)
    item.Icon:SetTexture(7777); onTex(item.Icon, 7777)
    eq("自訂圖示優先", item.Icon.tex, 135400)
    D.ApplyIconOverride(item, rec, 12, false, nil)
    -- 自訂框不碰
    local citem = { Icon = Tex() }
    local crec = { barKey = "essential", cooldownID = 12, auraHidden = true, custom = true }
    itemIDs[citem] = 12
    D.ApplyHiddenIcon(citem, crec)
    eq("自訂框不碰", citem.Icon.tex, nil)

    -- HideTarget：覆蓋法術當下問 C_SpellBook.FindSpellOverrideByID
    local hrec = { cooldownID = 12 }
    eq("沒有 FindSpellOverrideByID ⇒ 目錄的 id", (D.HideTarget(hrec)), 1200)
    env.C_SpellBook.FindSpellOverrideByID = function(id) if id == 1200 then return 4338 end end
    eq("有覆蓋 ⇒ 用當下那一招", (D.HideTarget(hrec)), 4338)
    env.C_SpellBook.FindSpellOverrideByID = function() return Secret() end
    eq("回秘密值 ⇒ 退回目錄", (D.HideTarget(hrec)), 1200)
    env.C_SpellBook.FindSpellOverrideByID = function() error("boom") end
    eq("拋錯 ⇒ 退回目錄", (D.HideTarget(hrec)), 1200)
    env.C_SpellBook.FindSpellOverrideByID = nil
end

------------------------------------------------------------
-- 9b. 卸皮後重拔暴雪的外框圖（D.ReleaseSkin）：Masque 卸皮會把切角外框（IconOverlay）還原，
--     StripBlizzard 只做一次 ⇒ 卸皮之後清旗標、當場重拔（2026-10-08 實機確認的方框）
------------------------------------------------------------
do
    local released = 0
    local savedM = ns.Masque
    ns.Masque = { Release = function(h) released = released + 1; h.msqButton = nil end }
    local overlay = { alpha = 1 }
    function overlay:GetAtlas() return "UI-HUD-CoolDownManager-IconOverlay" end
    function overlay:GetObjectType() return "Texture" end
    function overlay:SetAlpha(a) self.alpha = a end
    local item = { Icon = {} }
    function item:GetRegions() return overlay end
    local rec = { stripped = true, msqButton = item }
    D.ReleaseSkin(item, rec, false)
    eq("卸皮：交還 Masque", released, 1)
    eq("卸皮：外框圖重新熄掉", overlay.alpha, 0)
    eq("卸皮：旗標重新記上", rec.stripped, true)
    ns.Masque = savedM
end

------------------------------------------------------------
-- 16. 挑選器「飾品欄增益」（2026-10-05）：哪幾條換成飾品欄增益、每個槽的增益鈕（純函式）、存檔形狀
------------------------------------------------------------
do
    local PK = ns.Picker
    local bars = ns.profile.bars
    bars.tg_icons = { kind = "icons", source = "custom" }
    bars.tg_bars = { kind = "bars", source = "custom" }
    check("WantsSlotBuff：增益圖示列", PK.WantsSlotBuff("buffs"))
    check("WantsSlotBuff：增益長條", PK.WantsSlotBuff("buffbars"))
    check("WantsSlotBuff：長條群組", PK.WantsSlotBuff("tg_bars"))
    check("WantsSlotBuff：核心照舊是飾品欄", not PK.WantsSlotBuff("essential"))
    check("WantsSlotBuff：輔助照舊是飾品欄", not PK.WantsSlotBuff("utility"))
    check("WantsSlotBuff：圖示群組照舊是飾品欄", not PK.WantsSlotBuff("tg_icons"))
    check("WantsSlotBuff：沒有這條", not PK.WantsSlotBuff("nope"))
    -- 圓環群組只收增益：裝備欄那顆是飾品欄增益；常用預設只留團隊增益、自訂 ID 只留光環與飾品欄增益
    bars.tg_rings = DB.NewBarTable("rings", "r")
    check("WantsSlotBuff：圓環群組", PK.WantsSlotBuff("tg_rings"))
    check("RingButton：團隊增益、光環、裝備欄留著", PK.RingButton("auras") and PK.RingButton("aura") and PK.RingButton("slot"))
    check("RingButton：法術、物品、背包、種族、防禦、藥水不留", not PK.RingButton("spell") and not PK.RingButton("item")
        and not PK.RingButton("bag") and not PK.RingButton("racials") and not PK.RingButton("defensives")
        and not PK.RingButton("items"))
    bars.tg_icons, bars.tg_bars, bars.tg_rings = nil, nil, nil

    -- 每個槽一列、鈕的數量照那件飾品實際有幾個增益（一個、零個、三個以上）
    local per = { [13] = { 1 }, [14] = { 1, 2, 3, 5 } }
    local rows = PK.SlotBuffRows({ 13, 14 }, function(slot) return per[slot] end,
        function(slot, n) return slot == 14 and n == 2 end)
    eq("SlotBuffRows：每個槽一列", #rows, 2)
    eq("SlotBuffRows：一個增益一顆", #rows[1].buffs, 1)
    eq("SlotBuffRows：四個增益四顆（不設上限）", #rows[2].buffs, 4)
    eq("SlotBuffRows：buffSlot 照原值（5 不壓成 4）", rows[2].buffs[4].buff, 5)
    eq("SlotBuffRows：已加入", rows[2].buffs[2].added, true)
    eq("SlotBuffRows：沒加入", rows[2].buffs[1].added, false)
    per[13] = {}
    eq("SlotBuffRows：零個 ⇒ 列在、沒有鈕", #PK.SlotBuffRows({ 13 }, function(slot) return per[slot] end)[1].buffs, 0)
    local e = PK.SlotBuffEntry(14, 3, "buffbars")
    check("SlotBuffEntry：存檔形狀", e.kind == "slotbuff" and e.slot == 14 and e.buff == 3 and e.bar == "buffbars"
        and e.placeholder == true)
    check("SlotBuffEntry：Catalog 收", ns.Catalog.ValidCustom(e))
end

------------------------------------------------------------
-- 17. 逐法術的文字樣式（H）：合併函式 Text.SpellText（覆寫優先序、右鍵清除、快取、fresh、段之間不串）、
--     長條秒數的底與位置（barTime／BarTimePlace）、簽章（OverrideSig → Decorate.Signature）、覆寫分組與清除、
--     SPELL_FALLBACK、Text.ApplyIcon 讀合併值＋隱藏充能
------------------------------------------------------------
do
    local T = ns.Text
    local id = 12
    DB.ResetOverrides(id)
    local base = ns.Setting("essential", "cooldownText")
    local t, hide, own = T.SpellText("essential", id, "cooldownText")
    check("沒覆寫 ⇒ 條層那張表本身", rawequal(t, base))
    eq("沒覆寫 ⇒ 不藏", hide, false)
    eq("沒覆寫 ⇒ own 是空表", next(own), nil)
    check("快取命中：同一張", rawequal(T.SpellText("essential", id, "cooldownText"), t))
    DB.SetOverride(id, "cooldownTextSize", 25)
    DB.SetOverride(id, "cooldownTextLowColor", { r = 0, g = 0, b = 1, a = 1 })
    t, hide, own = T.SpellText("essential", id, "cooldownText")
    eq("覆寫優先：字級", t.size, 25)
    eq("沒覆寫的退條層：小數門檻", t.decimalsBelow, base.decimalsBelow)
    eq("own 只有覆寫的（字級）", own.size, 25)
    eq("own 沒有條層的（小數門檻）", own.decimalsBelow, nil)
    eq("覆寫優先：低秒色", t.lowColor.b, 1)
    check("覆寫後快取命中：同一張", rawequal(T.SpellText("essential", id, "cooldownText"), t))
    local oldDec = base.decimalsBelow
    base.decimalsBelow = 7
    eq("條層原地改值（色票那種）讀得到", t.decimalsBelow, 7)
    base.decimalsBelow = oldDec
    DB.SetOverride(id, "hideCooldownText", true)
    local _, h2 = T.SpellText("essential", id, "cooldownText")
    eq("隱藏倒數（既有欄位）", h2, true)
    -- 右鍵清除（SetOverride nil）：全部清掉 ⇒ 回到條層那張
    for _, f in ipairs({ "cooldownTextSize", "cooldownTextLowColor", "hideCooldownText" }) do DB.SetOverride(id, f, nil) end
    check("右鍵清光 ⇒ 回到條層那張", rawequal(T.SpellText("essential", id, "cooldownText"), base))
    -- fresh：不讀不寫快取
    DB.SetOverride(id, "chargeTextPoint", "TOP")
    local tf = T.SpellText("essential", id, "chargeText", true)
    check("fresh：每次新算、值對", not rawequal(tf, T.SpellText("essential", id, "chargeText", true)) and tf.point == "TOP")
    check("段之間不串：充能的覆寫不影響層數",
        rawequal(T.SpellText("essential", id, "stackText"), ns.Setting("essential", "stackText")))
    DB.SetOverride(id, "chargeTextPoint", nil)
    -- 條層的優先序：條沒跟隨主題、自己存了 ⇒ 底是條自己的；覆寫再蓋過它
    local bt0 = DB.BarTable("essential")
    local follow0 = bt0.follow
    bt0.follow = { text = false }
    DB.OwnSet("essential", "stackText.size", 19)
    D.InvalidateAll()
    eq("條自己的值當底", T.SpellText("essential", id, "stackText").size, 19)
    DB.SetOverride(id, "stackTextSize", 8)
    eq("覆寫蓋過條自己的值", T.SpellText("essential", id, "stackText").size, 8)
    eq("SpellFallbackSource：條自己的", DB.SpellFallbackSource("essential", "stackTextSize"), "bar")
    DB.SetOverride(id, "stackTextSize", nil)
    DB.OwnSet("essential", "stackText.size", nil)
    bt0.follow = follow0
    D.InvalidateAll()
    eq("SPELL_FALLBACK：SpellSetting 退條層", ns.SpellSetting("essential", id, "cooldownTextSize"), base.size)
    -- 長條秒數：底是「長條」節（bar.timeSize），覆寫的倒數字級照收、小數門檻不收
    DB.SetOverride(id, "cooldownTextDecimals", 2)
    DB.SetOverride(id, "cooldownTextSize", 18)
    local bt, _, bo = T.SpellText("essential", id, "barTime")
    eq("長條秒數：字級覆寫", bt.size, 18)
    eq("長條秒數：小數門檻不收（own）", bo.decimalsBelow, nil)
    eq("長條秒數：小數門檻不收（合併）", bt.decimalsBelow, nil)
    DB.SetOverride(id, "cooldownTextSize", nil)
    eq("長條秒數：沒覆寫 ⇒ 長條節的字級（沒設 12）", T.SpellText("essential", id, "barTime").size,
        tonumber((ns.Setting("essential", "bar") or {}).timeSize) or 12)
    -- 長條秒數的位置
    local p, x, y, j = T.BarTimePlace(T.EMPTY, false)
    check("位置：橫向預設右緣內縮 4", p == "RIGHT" and x == -4 and y == 0 and j == "RIGHT")
    p, x, y, j = T.BarTimePlace(nil, true)
    check("位置：直向預設頂端內縮 4", p == "TOP" and x == 0 and y == -4 and j == "CENTER")
    p, x, y = T.BarTimePlace({ x = 2, y = 1 }, false)
    check("位置：只改偏移 ⇒ 疊在預設上", p == "RIGHT" and x == -2 and y == 1)
    p, x, y, j = T.BarTimePlace({ point = "LEFT", x = 3 }, false)
    check("位置：改了錨點 ⇒ 那個錨點＋偏移", p == "LEFT" and x == 3 and y == 0 and j == "LEFT")
    p, x, y = T.BarTimePlace({ x = 2, y = 1 }, false, { x = 1, y = -1 })
    check("位置：整條的秒數位移疊在逐法術偏移下面", p == "RIGHT" and x == -1 and y == 0)
    p, x, y = T.BarTimePlace(nil, true, { x = 0, y = -2 })
    check("位置：直向也吃整條的位移", p == "TOP" and x == 0 and y == -6)
    check("BarOffset：沒存 ⇒ 0, 0", select(1, T.BarOffset(nil)) == 0 and select(2, T.BarOffset(nil)) == 0)
    -- 簽章
    local s1 = T.OverrideSig(id)
    check("OverrideSig：帶著覆寫", s1:find("cooldownTextDecimals=2", 1, true) ~= nil)
    DB.SetOverride(id, "keybindSize", 20)
    eq("OverrideSig：按鍵文字不進（Keybinds.Apply 自己有簽章）", T.OverrideSig(id), s1)
    local style = D.Resolve("essential", true)
    local sigA = D.Signature(style, id, D.SpellStyle("essential", id), 36, 36)
    DB.SetOverride(id, "stackTextColor", { r = 1, g = 0, b = 0, a = 1 })
    local sigB = D.Signature(style, id, D.SpellStyle("essential", id), 36, 36)
    check("Decorate 簽章帶文字覆寫（改了才重套）", sigA ~= sigB)
    DB.SetOverride(id, "stackTextColor", { r = 1, g = 0, b = 0, a = 1 })
    eq("同值 ⇒ 簽章不變", D.Signature(style, id, D.SpellStyle("essential", id), 36, 36), sigB)
    -- 覆寫分組：文字一組，條頁「文字」節的清除覆寫一次清（含按鍵文字），別組留著
    for _, f in ipairs(T.SIG_FIELDS) do eq("分組 " .. f, DB.OVERRIDE_GROUP[f], "text") end
    for _, f in ipairs({ "hideKeybind", "keybindFont", "keybindSize", "keybindPoint", "keybindX", "keybindY" }) do
        eq("分組 " .. f, DB.OVERRIDE_GROUP[f], "text")
    end
    DB.SetOverride(id, "borderColor", { r = 1, g = 1, b = 1, a = 1 })
    check("清除前有文字覆寫", DB.CountOverrides({ id }, "text") == 1)
    DB.ClearOverrides({ id }, "text")
    eq("清文字覆寫：文字全清", DB.CountOverrides({ id }, "text"), 0)
    check("清文字覆寫：圖示那組留著", ns.SpellOverride(id, "borderColor") ~= nil)
    check("清完 ⇒ 合併回條層", rawequal(T.SpellText("essential", id, "chargeText"), ns.Setting("essential", "chargeText")))
    DB.ResetOverrides(id)
    -- Text.ApplyIcon 讀合併值：充能錨點覆寫、隱藏充能
    local function FS()
        local f = {}
        function f:SetTextColor(...) self.color = { ... } end
        function f:ClearAllPoints() self.pts = {} end
        function f:SetPoint(pt) self.point = pt end
        function f:SetAlpha(a) self.alpha = a end
        return f
    end
    local cdfs, chfs = FS(), FS()
    local item = {
        Cooldown = { SetHideCountdownNumbers = function() end, GetCountdownFontString = function() return cdfs end,
                     SetCountdownMillisecondsThreshold = function() end },
        ChargeCount = { Current = chfs },
    }
    DB.SetOverride(id, "chargeTextPoint", "TOPLEFT")
    DB.SetOverride(id, "hideChargeText", true)
    DB.SetOverride(id, "cooldownTextPoint", "BOTTOM")
    T.ApplyIcon(item, D.Resolve("essential", true), D.SpellStyle("essential", id), nil)
    eq("ApplyIcon：充能錨點吃覆寫", chfs.point, "TOPLEFT")
    eq("ApplyIcon：隱藏充能 ⇒ alpha 0", chfs.alpha, 0)
    eq("ApplyIcon：倒數錨點吃覆寫", cdfs.point, "BOTTOM")
    DB.ResetOverrides(id)
    T.ApplyIcon(item, D.Resolve("essential", true), D.SpellStyle("essential", id), nil)
    eq("ApplyIcon：清掉 ⇒ 充能回條層錨點", chfs.point, ns.Setting("essential", "chargeText.point") or "BOTTOMRIGHT")
    eq("ApplyIcon：清掉 ⇒ 充能顯示", chfs.alpha, 1)
end

------------------------------------------------------------
-- 18. 增益持續時間的小數門檻與低秒變色（I／J）：Text.BuffTiming（預設 0／關、開了用自己的 buffLowBelow、不借冷卻的 lowBelow、
--     低秒色退倒數的）、
--     formatter 依值共用（冷卻與增益同值同一顆）、SpellText 合併與簽章、Text.ApplyIcon 依增益類挑哪一組
------------------------------------------------------------
do
    local T = ns.Text
    local id = 12
    DB.ResetOverrides(id)
    local ct = ns.Setting("essential", "cooldownText")
    local PINK = { r = 0.95, g = 0.45, b = 0.70, a = 1 }
    local d, l, lc = T.BuffTiming(ct, PINK)
    eq("預設：增益持續時間沒有小數", d, 0)
    eq("預設：增益持續時間低秒變色開、門檻 5", l, 5)
    check("冷卻倒數照舊有小數與變色", (tonumber(ct.decimalsBelow) or 0) > 0 and (tonumber(ct.lowBelow) or 0) > 0)
    eq("預設：增益持續時間變色秒數 5（關著也存著）", ct.buffLowBelow, 5)
    d, l, lc = T.BuffTiming({ buffDecimalsBelow = 4, buffLowColor = true, buffLowBelow = 8, lowBelow = 6,
                              lowColor = { r = 1, g = 0, b = 0 } }, PINK)
    check("開了：小數門檻與變色秒數都是自己的（不借 lowBelow）、顏色＝增益持續時間低秒顏色", d == 4 and l == 8 and lc == PINK)
    d, l, lc = T.BuffTiming({ buffLowColor = true, buffLowBelow = 6, lowColor = { r = 1, g = 0, b = 0 } }, nil)
    check("沒有增益持續時間低秒顏色 ⇒ 退倒數的低秒色", lc and lc.r == 1 and lc.g == 0)
    d, l = T.BuffTiming({ buffLowColor = true, buffLowBelow = 7, lowBelow = 0 })
    eq("冷卻不變色（lowBelow 0）不影響增益", l, 7)
    d, l = T.BuffTiming({ buffLowColor = true, lowBelow = 6 })
    eq("沒有 buffLowBelow ⇒ 不借 lowBelow（0 ＝ 不變色）", l, 0)
    d, l = T.BuffTiming({ buffLowColor = false, buffLowBelow = 7 })
    eq("開關關著 ⇒ 秒數不算", l, 0)
    d, l = T.BuffTiming(nil)
    check("沒有表 ⇒ 0／0", d == 0 and l == 0)

    -- formatter：假的規則格式器，看分段與快取
    local made = 0
    env.C_StringUtil = { CreateNumericRuleFormatter = function()
        made = made + 1
        local f = { rules = {} }
        function f.AddBreakpoint(self, rule) self.rules[#self.rules + 1] = rule end
        return f
    end }
    env.Enum.NumericRuleFormatRounding = { Down = 0, Up = 1 }
    local cdStyle = { decimalsBelow = 7, lowBelow = 9, lowColor = { r = 1, g = 0, b = 0 } }
    local fc = T.CountdownFormatter(cdStyle)
    local fb = T.BuffFormatter({ decimalsBelow = 7, lowBelow = 9, lowColor = { r = 1, g = 0, b = 0 },
                                 buffDecimalsBelow = 0, buffLowColor = false })
    check("冷卻與增益各一顆", fc and fb and fc ~= fb)
    local hasDec, hasColor = false, false
    for _, r in ipairs(fb.rules) do
        if r.format:find("%.1f", 1, true) then hasDec = true end
        if r.format:find("|cff", 1, true) then hasColor = true end
    end
    check("增益（預設）：沒有小數段、沒有色碼", not hasDec and not hasColor)
    hasDec, hasColor = false, false
    for _, r in ipairs(fc.rules) do
        if r.format:find("%.1f", 1, true) then hasDec = true end
        if r.format:find("|cff", 1, true) then hasColor = true end
    end
    check("冷卻：照舊有小數段與色碼", hasDec and hasColor)
    local n0 = made
    local fb2 = T.BuffFormatter({ decimalsBelow = 2, lowBelow = 3, buffDecimalsBelow = 0, buffLowColor = false })
    eq("快取：增益同值（0／不變色）共用同一顆", fb2, fb)
    eq("快取：沒有多建", made, n0)
    local fb3 = T.BuffFormatter({ decimalsBelow = 7, lowBelow = 9, lowColor = { r = 1, g = 0, b = 0 },
                                  buffDecimalsBelow = 7, buffLowColor = true, buffLowBelow = 9 })
    eq("增益設成跟冷卻同值 ⇒ 跟冷卻同一顆", fb3, fc)
    local fb4 = T.BuffFormatter({ lowBelow = 9, buffDecimalsBelow = 5, buffLowColor = true, buffLowBelow = 9,
                                  lowColor = { r = 1, g = 0, b = 0 } }, PINK)
    hasColor = false
    for _, r in ipairs(fb4.rules) do
        if r.format:find("|cfff273b3", 1, true) then hasColor = true end
    end
    check("增益變色用增益持續時間低秒顏色（粉）", hasColor)

    -- SpellText 合併：覆寫 key 跟條層同名、進簽章、文字那一組
    DB.SetOverride(id, "buffDecimalsBelow", 2)
    DB.SetOverride(id, "buffLowColor", true)
    DB.SetOverride(id, "buffLowBelow", 3)
    local t = T.SpellText("essential", id, "cooldownText")
    check("逐法術：合併後讀得到", t.buffDecimalsBelow == 2 and t.buffLowColor == true and t.buffLowBelow == 3)
    check("逐法術：變色秒數進簽章", T.OverrideSig(id):find("buffLowBelow=3", 1, true) ~= nil)
    eq("逐法術：變色秒數照自己的", select(2, T.BuffTiming(t)), 3)
    check("逐法術：進簽章", T.OverrideSig(id):find("buffLowColor=true", 1, true) ~= nil)
    eq("長條秒數不收", T.SpellText("essential", id, "barTime").buffDecimalsBelow, nil)
    DB.SetOverride(id, "buffLowColor", false)
    eq("覆寫成關（false 也是覆寫）", T.SpellText("essential", id, "cooldownText").buffLowColor, false)
    DB.ClearOverrides({ id }, "text")
    check("清文字覆寫 ⇒ 回條層", rawequal(T.SpellText("essential", id, "cooldownText"), ns.Setting("essential", "cooldownText")))

    -- 冷卻倒數的低秒變色：開關 lowColorOn 跟變色秒數 lowBelow 分兩欄（2026-10-06）。生效門檻＝開著才算秒數
    eq("預設：冷卻低秒變色開", ns.Setting("essential", "cooldownText.lowColorOn"), true)
    eq("預設：生效門檻 5", T.CdLowBelow(ns.Setting("essential", "cooldownText")), 5)
    eq("關著 ⇒ 生效門檻 0（秒數留著也不算）", T.CdLowBelow({ lowColorOn = false, lowBelow = 8 }), 0)
    eq("開著 ⇒ 秒數", T.CdLowBelow({ lowColorOn = true, lowBelow = 8 }), 8)
    eq("沒有開關欄 ⇒ 當開（只帶幾格的表）", T.CdLowBelow({ lowBelow = 8 }), 8)
    eq("沒有表 ⇒ 0", T.CdLowBelow(nil), 0)
    local fOff = T.CountdownFormatter({ decimalsBelow = 7, lowColorOn = false, lowBelow = 9, lowColor = { r = 1, g = 0, b = 0 } })
    local fNone = T.CountdownFormatter({ decimalsBelow = 7, lowBelow = 0, lowColor = { r = 1, g = 0, b = 0 } })
    eq("冷卻關著 ⇒ 跟不變色同一顆（快取鍵用生效門檻）", fOff, fNone)
    hasColor = false
    for _, r in ipairs(fOff.rules) do
        if r.format:find("|cff", 1, true) then hasColor = true end
    end
    check("冷卻關著 ⇒ 沒有色碼", not hasColor)
    eq("冷卻開著 ⇒ 照舊那一顆", T.CountdownFormatter({ decimalsBelow = 7, lowColorOn = true, lowBelow = 9,
        lowColor = { r = 1, g = 0, b = 0 } }), fc)
    -- 逐法術：開關一個覆寫、秒數一個覆寫；關掉不動秒數
    DB.SetOverride(id, "cooldownTextLowBelow", 7)
    DB.SetOverride(id, "cooldownTextLowColorOn", false)
    t = T.SpellText("essential", id, "cooldownText")
    check("逐法術：合併後開關關、秒數留著", t.lowColorOn == false and t.lowBelow == 7)
    eq("逐法術：關著生效門檻 0", T.CdLowBelow(t), 0)
    check("逐法術：開關進簽章", T.OverrideSig(id):find("cooldownTextLowColorOn=false", 1, true) ~= nil)
    eq("逐法術：開關沒覆寫 ⇒ 條層的", ns.SpellSetting("essential", id + 1, "cooldownTextLowColorOn"), true)
    DB.SetOverride(id, "cooldownTextLowColorOn", true)
    eq("逐法術：勾回來還是 7 秒", T.CdLowBelow(T.SpellText("essential", id, "cooldownText")), 7)
    eq("長條秒數不收開關", T.SpellText("essential", id, "barTime").lowColorOn, nil)
    DB.ClearOverrides({ id }, "text")
    eq("清文字覆寫連開關一起清", ns.SpellOverride(id, "cooldownTextLowColorOn"), nil)

    -- ApplyIcon：增益類的 rec 用增益那一組、技能格用冷卻那一組（formatter 不在時退回毫秒門檻）
    env.C_StringUtil = nil
    local function Item()
        local fs = {}
        function fs:SetTextColor() end
        function fs:ClearAllPoints() end
        function fs:SetPoint() end
        local cd = { ms = {} }
        function cd:SetHideCountdownNumbers() end
        function cd:GetCountdownFontString() return fs end
        function cd:SetCountdownMillisecondsThreshold(v) self.ms[#self.ms + 1] = v end
        return { Cooldown = cd }
    end
    local itB, itC = Item(), Item()
    local style = D.Resolve("essential", true)
    local sp = { cooldownText = { decimalsBelow = 3, buffDecimalsBelow = 1, lowBelow = 5 } }
    T.ApplyIcon(itB, style, sp, { barKey = "buffs", cooldownID = 31 })
    T.ApplyIcon(itC, style, sp, { barKey = "essential", cooldownID = 11 })
    eq("增益圖示：增益持續時間的小數門檻", itB.Cooldown.ms[1], 1)
    eq("技能格：冷卻倒數的小數門檻", itC.Cooldown.ms[1], 3)
    local itX = Item()
    T.ApplyIcon(itX, style, sp, { barKey = "buffs", custom = true })
    eq("自訂框不算增益類", itX.Cooldown.ms[1], 3)
end

------------------------------------------------------------
-- 19. 增益圖示的自訂文字（M）：Text.LabelStyle（沒字＝nil、預設值、覆寫、字型退條的通用字型、快取／fresh、只有空白）、
--     LabelPlace（圖示內的角／邊）、覆寫分組 "label"（條頁各節的清除覆寫不清它、還原此法術清）、
--     Decorate 簽章帶自訂文字、ApplyLabel／ItemLabel（只寫自己的 FontString、沒字收起來）、占位那份半透明、預覽只畫增益格
------------------------------------------------------------
do
    local T = ns.Text
    local id = 31
    DB.ResetOverrides(id)
    local savedEF = ns.Media.ElementFont
    ns.Media.ElementFont = function(own, gen)
        if type(own) == "string" and own ~= "" and own ~= "INHERIT" then return own end
        return gen
    end
    eq("沒設 ⇒ nil", T.LabelStyle("buffs", id), nil)
    DB.SetOverride(id, "labelText", "  ")
    eq("只有空白 ⇒ nil", T.LabelStyle("buffs", id), nil)
    DB.SetOverride(id, "labelText", "嗜血")
    local st = T.LabelStyle("buffs", id)
    check("有字 ⇒ 預設：12、白、圖示內下緣、0／-2", st and st.text == "嗜血" and st.size == 12 and st.point == "BOTTOM"
        and st.x == 0 and st.y == -2 and st.color.r == 1 and st.color.g == 1 and st.color.b == 1)
    eq("字型沒設 ⇒ 條的通用字型", st.font, ns.Setting("buffs", "font"))
    eq("描邊吃條的", st.outline, ns.Setting("buffs", "outline") or "")
    check("快取命中：同一張", rawequal(T.LabelStyle("buffs", id), st))
    check("fresh：新算", not rawequal(T.LabelStyle("buffs", id, true), st))
    DB.SetOverride(id, "labelFont", "Fancy")
    DB.SetOverride(id, "labelSize", 18)
    DB.SetOverride(id, "labelColor", { r = 1, g = 0, b = 0, a = 1 })
    DB.SetOverride(id, "labelPoint", "TOPRIGHT")
    DB.SetOverride(id, "labelX", 3)
    DB.SetOverride(id, "labelY", 0)
    local st2 = T.LabelStyle("buffs", id)
    check("覆寫：字型／字級／顏色／錨點／偏移（0 也是覆寫）", st2.font == "Fancy" and st2.size == 18 and st2.color.g == 0
        and st2.point == "TOPRIGHT" and st2.x == 3 and st2.y == 0)
    check("改了 ⇒ 簽章不同", T.LabelSig(st2) ~= T.LabelSig(st))
    eq("沒字的簽章", T.LabelSig(nil), "-")
    DB.SetOverride(id, "labelFont", "INHERIT")
    eq("字型選「跟隨通用字型」（INHERIT）⇒ 條的通用字型", T.LabelStyle("buffs", id).font, ns.Setting("buffs", "font"))
    DB.SetOverride(id, "labelFont", nil)
    DB.SetOverride(id, "labelPoint", "NOPE")
    eq("壞錨點 ⇒ 預設下", T.LabelStyle("buffs", id).point, "BOTTOM")
    -- 九宮格＝圖示內的那個角／邊；對齊照左右
    local p, j = T.LabelPlace("BOTTOMLEFT")
    check("LabelPlace：左下＝左下、靠左", p == "BOTTOMLEFT" and j == "LEFT")
    p, j = T.LabelPlace("RIGHT")
    check("LabelPlace：右＝右、靠右", p == "RIGHT" and j == "RIGHT")
    p, j = T.LabelPlace(nil)
    check("LabelPlace：沒有 ⇒ 下、置中", p == "BOTTOM" and j == "CENTER")

    -- 覆寫分組：自成 "label"；條頁的文字／圖示節清除不碰它，還原此法術才清
    for _, f in ipairs({ "labelText", "labelFont", "labelSize", "labelColor", "labelPoint", "labelX", "labelY" }) do
        eq("分組 " .. f, DB.OVERRIDE_GROUP[f], "label")
        eq("沒有條層值 " .. f, DB.SPELL_FALLBACK[f], nil)
    end
    DB.ClearOverrides({ id }, "text")
    DB.ClearOverrides({ id }, "icon")
    eq("清文字／圖示覆寫 ⇒ 自訂文字留著", ns.SpellOverride(id, "labelText"), "嗜血")
    eq("本條覆寫數（label 組）", DB.CountOverrides({ id }, "label"), 1)

    -- Decorate 簽章帶自訂文字
    local style = D.Resolve("buffs", true)
    local sigA = D.Signature(style, id, D.SpellStyle("buffs", id), 36, 36)
    DB.SetOverride(id, "labelText", "英勇")
    local sigB = D.Signature(style, id, D.SpellStyle("buffs", id), 36, 36)
    check("Decorate 簽章帶自訂文字（改了才重套）", sigA ~= sigB)

    -- ApplyLabel／ItemLabel：只寫我們自己的 FontString
    local function FS()
        local f = { shown = true }
        function f:SetTextColor(...) self.color = { ... } end
        function f:ClearAllPoints() end
        function f:SetPoint(pt, rel, rp, x, y) self.pt = { pt, rel, rp, x, y } end
        function f:SetAlpha(a) self.alpha = a end
        function f:SetText(t) self.text = t end
        function f:SetWordWrap(v) self.wrap = v end
        function f:SetJustifyH(v) self.justify = v end
        function f:Hide() self.shown = false end
        function f:Show() self.shown = true end
        return f
    end
    local made = {}
    local function Holder()
        local h = Frame()
        function h:SetAllPoints() end
        function h:GetFrameLevel() return self.lvl or 1 end
        function h:SetFrameLevel(v) self.lvl = v end
        function h:CreateFontString() local f = FS(); made[#made + 1] = f; return f end
        return h
    end
    local savedCF = env.CreateFrame
    env.CreateFrame = function() return Holder() end
    local item = { name = "item" }
    local rec = { overlay = Holder() }
    T.ItemLabel(item, rec, nil)
    eq("沒字 ⇒ 不建 FontString", rec.labelFS, nil)
    local lst = T.LabelStyle("buffs", id)
    T.ItemLabel(item, rec, lst)
    local lfs = rec.labelFS
    check("有字 ⇒ 建在 overlay 底下的墊高文字框", lfs ~= nil and rec.textHolder ~= nil)
    eq("SetText 玩家打的明文", lfs.text, "英勇")
    check("錨在 item 的圖示內那一點（壞錨點退下）＋偏移", lfs.pt[1] == "BOTTOM" and lfs.pt[2] == item and lfs.pt[3] == "BOTTOM"
        and lfs.pt[4] == 3 * state.scale and lfs.pt[5] == 0)
    check("顏色走 SetTextColor（紅）", lfs.color[1] == 1 and lfs.color[2] == 0)
    eq("不換行", lfs.wrap, false)
    eq("實的", lfs.alpha, 1)
    T.ItemLabel(item, rec, nil)
    eq("清掉 ⇒ 收起來", lfs.shown, false)
    -- 預覽：增益格才畫
    local cell = { labelText = FS() }
    T.ApplyLabel(cell.labelText, cell, nil)
    eq("ApplyLabel(nil) ⇒ 收起來", cell.labelText.shown, false)
    T.ApplyPreviewIcon(cell, style, { label = lst })
    eq("預覽：冷卻格不畫", cell.labelText.shown, false)
    cell.aura = true
    T.ApplyPreviewIcon(cell, style, { label = lst })
    check("預覽：增益格畫", cell.labelText.shown and cell.labelText.text == "英勇")
    eq("占位那份不透明（半透明會透出框線）", T.LABEL_PH_ALPHA, 1)
    env.CreateFrame = savedCF
    DB.ResetOverrides(id)
    eq("還原此法術 ⇒ 自訂文字清掉", T.LabelStyle("buffs", id), nil)
    ns.Media.ElementFont = savedEF
end

------------------------------------------------------------
-- 20. 長條名字的逐法術覆寫（2026-10-07）：登記（SPELL_FALLBACK／OVERRIDE_GROUP／SIG_FIELDS）、
--     Text.SpellText 的 "barName"（三態開關 × 條層開關、字型／字級覆寫、快取跟條層世代）、跟隨來源、
--     簽章（OverrideSig → Decorate.Signature）、Text.ApplyBar 讀合併值（直向一律不畫）、文字組清除
------------------------------------------------------------
do
    local T = ns.Text
    local id = 12
    DB.ResetOverrides(id)
    eq("SPELL_FALLBACK：開關退條層", DB.SPELL_FALLBACK.barShowName, "bar.showName")
    eq("SPELL_FALLBACK：字型退條層", DB.SPELL_FALLBACK.barNameFont, "bar.nameFont")
    eq("SPELL_FALLBACK：字級退條層", DB.SPELL_FALLBACK.barNameSize, "bar.nameSize")
    for _, f in ipairs({ "barShowName", "barNameFont", "barNameSize" }) do
        eq("分組 " .. f, DB.OVERRIDE_GROUP[f], "text")
        local inSig = false
        for _, g in ipairs(T.SIG_FIELDS) do if g == f then inSig = true end end
        check("進簽章欄位 " .. f, inSig)
    end
    local bt = DB.BarTable("buffbars")
    bt.bar = type(bt.bar) == "table" and bt.bar or {}
    local bar = bt.bar
    local saved = { showName = bar.showName, nameSize = bar.nameSize, nameFont = bar.nameFont, vertical = bar.vertical }
    bar.showName, bar.nameSize, bar.nameFont, bar.vertical = true, 16, "INHERIT", nil
    D.InvalidateAll()

    local t, hide, own = T.SpellText("buffbars", id, "barName")
    check("沒覆寫 ⇒ 跟條：顯示、字級 16、字型", t.show == true and t.size == 16 and t.font == "INHERIT")
    eq("沒覆寫 ⇒ 不藏", hide, false)
    eq("沒覆寫 ⇒ own 空", next(own), nil)
    eq("SpellSetting：開關跟條", ns.SpellSetting("buffbars", id, "barShowName"), true)
    eq("跟隨來源：條自己的（bar.* 不跟主題）", DB.SpellFallbackSource("buffbars", "barShowName"), "bar")
    eq("跟隨來源：主題頁照舊", DB.SpellFallbackSource("theme", "barShowName"), "theme")
    eq("既有欄位的跟隨來源不變（跟主題）", DB.SpellFallbackSource("buffbars", "cooldownTextSize"), "theme")

    -- 三態：條開著、這一招關
    DB.SetOverride(id, "barShowName", false)
    t, hide = T.SpellText("buffbars", id, "barName")
    check("條開、覆寫關 ⇒ 不顯示", t.show == false and hide == true)
    -- 條關著：沒覆寫跟著關、覆寫開就這一招顯示
    DB.SetOverride(id, "barShowName", nil)
    bar.showName = false
    D.InvalidateAll()
    t, hide = T.SpellText("buffbars", id, "barName")
    check("條關、沒覆寫 ⇒ 不顯示（條層換值走世代作廢）", t.show == false and hide == true)
    DB.SetOverride(id, "barShowName", true)
    t, hide, own = T.SpellText("buffbars", id, "barName")
    check("條關、覆寫開 ⇒ 這一招顯示", t.show == true and hide == false)
    eq("own 只有開關", own.show, true)
    eq("SpellSetting：覆寫優先", ns.SpellSetting("buffbars", id, "barShowName"), true)
    eq("別的招照條（關）", T.SpellText("buffbars", id + 1, "barName").show, false)

    -- 字型／字級
    DB.SetOverride(id, "barNameSize", 22)
    DB.SetOverride(id, "barNameFont", "Arial Narrow")
    t, _, own = T.SpellText("buffbars", id, "barName")
    check("字級／字型覆寫", t.size == 22 and t.font == "Arial Narrow" and own.size == 22)
    check("段之間不串：秒數不吃名字的字級", T.SpellText("buffbars", id, "barTime").size ~= 22)

    -- 簽章
    local sig = T.OverrideSig(id)
    check("OverrideSig 帶名字覆寫", sig:find("barNameSize=22", 1, true) ~= nil and sig:find("barShowName=true", 1, true) ~= nil)
    local style = D.Resolve("buffbars", true)
    local sA = D.Signature(style, id, D.SpellStyle("buffbars", id), 200, 20)
    DB.SetOverride(id, "barNameSize", 23)
    local sB = D.Signature(style, id, D.SpellStyle("buffbars", id), 200, 20)
    check("Decorate 簽章跟著名字字級變", sA ~= sB)
    DB.SetOverride(id, "barShowName", false)
    check("Decorate 簽章跟著名字開關變", D.Signature(style, id, D.SpellStyle("buffbars", id), 200, 20) ~= sB)
    eq("SpellStyle 帶合併後的名字", D.SpellStyle("buffbars", id).barName.size, 23)

    -- Text.ApplyBar 讀合併值
    local savedPF, savedEF = ns.Media.SetPixelFont, ns.Media.ElementFont
    ns.Media.SetPixelFont = function(fs, size, _, font) fs.size, fs.font = size, font end
    ns.Media.ElementFont = function(own2, gen) return own2 or gen end
    local function FS()
        local f = { pts = {} }
        function f:SetFont() end                  -- Text.SetFont 先看有沒有 SetFont
        function f:SetTextColor() end
        function f:ClearAllPoints() self.pts = {} end
        function f:SetPoint(...) self.pts[#self.pts + 1] = { ... } end
        function f:SetJustifyH() end
        function f:SetAlpha(a) self.alpha = a end
        return f
    end
    local nameFS = FS()
    local item = { Bar = { Name = nameFS, Duration = FS() } }
    local function Apply(sid)
        T.ApplyBar(item, D.Resolve("buffbars", true), D.SpellStyle("buffbars", sid), ns.Setting("buffbars", "bar"), nil)
    end
    DB.SetOverride(id, "barShowName", true)
    Apply(id)
    check("ApplyBar：覆寫開 ⇒ 名字顯示（條關著）", nameFS.alpha == 1)
    eq("ApplyBar：名字字級吃覆寫", nameFS.size, 23)
    eq("ApplyBar：名字字型吃覆寫", nameFS.font, "Arial Narrow")
    Apply(id + 1)
    eq("ApplyBar：別的招照條（關）", nameFS.alpha, 0)
    eq("ApplyBar：別的招照條的字級", nameFS.size, 16)
    bar.vertical = true
    D.InvalidateAll()
    Apply(id)
    eq("ApplyBar：直向一律不畫名字（覆寫開也一樣）", nameFS.alpha, 0)
    bar.vertical = nil
    bar.showName = true
    D.InvalidateAll()
    DB.SetOverride(id, "barShowName", false)
    Apply(id)
    eq("ApplyBar：條開、覆寫關 ⇒ 名字熄", nameFS.alpha, 0)
    DB.SetOverride(id, "barShowName", nil)
    Apply(id)
    eq("ApplyBar：右鍵清掉 ⇒ 回到條的開", nameFS.alpha, 1)
    ns.Media.SetPixelFont, ns.Media.ElementFont = savedPF, savedEF

    -- 文字組清除一起清
    check("清除前有名字覆寫", ns.SpellOverride(id, "barNameSize") ~= nil)
    DB.ClearOverrides({ id }, "text")
    check("清文字覆寫 ⇒ 名字覆寫一起清", ns.SpellOverride(id, "barNameSize") == nil and ns.SpellOverride(id, "barNameFont") == nil)
    DB.ResetOverrides(id)
    bar.showName, bar.nameSize, bar.nameFont, bar.vertical = saved.showName, saved.nameSize, saved.nameFont, saved.vertical
    D.InvalidateAll()
end

------------------------------------------------------------
-- 21. 長條的暴雪樣式（bar.look）
------------------------------------------------------------
do
    -- 生效值：只有「暴雪＋橫向」才是暴雪
    eq("外觀：沒存 ⇒ 米利", D.BarLook({}), "miliui")
    eq("外觀：nil ⇒ 米利", D.BarLook(nil), "miliui")
    eq("外觀：暴雪", D.BarLook({ look = "blizzard" }), "blizzard")
    eq("外觀：暴雪＋直向 ⇒ 米利", D.BarLook({ look = "blizzard", vertical = true }), "miliui")
    eq("外觀：亂寫 ⇒ 米利", D.BarLook({ look = "x" }), "miliui")
    local nb = DB.NewBarTable("bars", "x").bar
    eq("預設值：外觀米利", nb.look, "miliui")
    check("預設值：暴雪樣式的填充色＝原生橘", nb.blizzardColor.r == 1 and nb.blizzardColor.g == 0.5 and nb.blizzardColor.b == 0.25)

    -- 等比尺寸（測試環境沒有 ns.P ⇒ Snap 不動值）
    local m = D.BlizzBarMetrics(30)
    eq("30 高：條身 19", m.thick, 19)
    check("30 高：底的偏移照模板", m.bgL == -2 and m.bgT == 2 and m.bgR == 4 and m.bgB == -7)
    check("30 高：外框圖 6／5", m.ovX == 6 and m.ovY == 5)
    eq("30 高：火花倍率 1", m.pipScale, 1)
    local m2 = D.BlizzBarMetrics(60)
    eq("60 高：條身 38", m2.thick, 38)
    check("60 高：偏移加倍", m2.bgB == -14 and m2.ovX == 12 and m2.pipScale == 2)
    eq("壞值 ⇒ 當 30", D.BlizzBarMetrics(nil).thick, 19)
    eq("0 ⇒ 當 30", D.BlizzBarMetrics(0).thick, 19)

    -- 填充色表／材質／底色
    local mili = { color = { r = 0.1, g = 0.2, b = 0.3, a = 1 }, gradient = { dir = "H", color2 = {} } }
    eq("填充色：米利 ⇒ 條設定本身", D.BarFillStyle(mili), mili)
    local bz = { look = "blizzard", color = mili.color, gradient = mili.gradient, blizzardColor = { r = 0.9, g = 0.8, b = 0.7, a = 1 } }
    local fs = D.BarFillStyle(bz)
    eq("填充色：暴雪 ⇒ blizzardColor", fs.color.r, 0.9)
    eq("填充色：暴雪沒有漸層", fs.gradient, nil)
    eq("填充色：暴雪沒存色 ⇒ 原生橘", D.BarFillStyle({ look = "blizzard" }).color.g, 0.5)
    eq("填充色：直向＋暴雪 ⇒ 照米利", D.BarFillStyle({ look = "blizzard", vertical = true, color = mili.color }).color, mili.color)
    eq("填充色：nil ⇒ 空表", type(D.BarFillStyle(nil)), "table")
    -- 這一招的長條顏色：色表 ⇒ 單色（米利、暴雪樣式都蓋過、漸層不帶）；false ＝ 跟隨條
    local own = { r = 1, g = 0, b = 0, a = 1 }
    eq("填充色：逐法術 ⇒ 那個色", D.BarFillStyle(mili, own).color, own)
    eq("填充色：逐法術蓋過暴雪樣式", D.BarFillStyle(bz, own).color, own)
    eq("填充色：逐法術不帶漸層", D.BarFillStyle({ color = mili.color, gradient = { color2 = own } }, own).gradient, nil)
    eq("填充色：false ⇒ 跟隨條", D.BarFillStyle(mili, false), mili)
    ns.Media = ns.Media or {}
    local savedTex = ns.Media.Texture
    ns.Media.Texture = function(t) return "lsm:" .. tostring(t) end
    eq("填充材質：暴雪 ⇒ 圖集名", D.BarFillTexture(bz), "UI-HUD-CoolDownManager-Bar")
    eq("填充材質：米利 ⇒ LSM 路徑", D.BarFillTexture({ texture = "solid" }), "lsm:solid")
    local r, g, b, a = D.BarBGColor(bz)
    check("底色：暴雪 ⇒ 白", r == 1 and g == 1 and b == 1 and a == 1)
    r, g, b, a = D.BarBGColor({ bgColor = { r = 0.2, g = 0.2, b = 0.2, a = 0.5 } })
    check("底色：米利 ⇒ bgColor", r == 0.2 and a == 0.5)

    -- 假的區塊：記錄錨點、材質、圖集、遮罩
    local function R()
        local o = { pts = {}, masks = {}, regions = {} }
        function o:ClearAllPoints() self.pts = {} end
        function o:SetPoint(...) self.pts[#self.pts + 1] = { ... } end
        function o:SetAllPoints(t) self.pts = { { "ALL", t } } end
        function o:SetSize(w, h) self.w, self.h = w, h end
        function o:SetHeight(v) self.sh = v end
        function o:SetWidth(v) self.sw = v end
        function o:SetAlpha(v) self.alpha = v end
        function o:IsShown() return true end
        function o:Show() self.shown = true end
        function o:Hide() self.shown = false end
        function o:SetOrientation(v) self.orient = v end
        function o:SetReverseFill(v) self.rev = v end
        function o:SetRotation(v) self.rot = v end
        function o:SetTexture(t) self.tex, self.atlas = t, nil end
        function o:SetAtlas(at, useSize) self.atlas, self.tex, self.useSize = at, nil, useSize end
        function o:GetAtlas() return self.atlas end
        function o:SetTexCoord(...) self.tc = { ... } end
        function o:SetVertexColor(r1, g1, b1, a1) self.vc = { r1, g1, b1, a1 } end
        function o:GetObjectType() return "Texture" end
        function o:GetNumMaskTextures() return #self.masks end
        function o:GetMaskTexture(i) return self.masks[i] end
        function o:AddMaskTexture(mk) self.masks[#self.masks + 1] = mk end
        function o:RemoveMaskTexture(mk)
            for i, v in ipairs(self.masks) do if v == mk then table.remove(self.masks, i) return end end
        end
        function o:GetRegions() return unpack(self.regions) end
        function o:CreateMaskTexture() local t = R(); self.madeMask = t; return t end
        function o:CreateTexture() local t = R(); self.madeTex = t; return t end
        return o
    end

    -- 幾何：暴雪分支（細條身、垂直置中、LEFT／RIGHT 錨，高度自己給）
    local item, icon, bar = R(), R(), R()
    item.Icon, item.Bar = icon, bar
    D.ApplyBarGeometry(item, nil, { h = 30, w = 220, side = "LEFT", gap = 3, look = "blizzard" })
    eq("暴雪幾何：條身高 19", bar.sh, 19)
    check("暴雪幾何：圖示 h×h", icon.w == 30 and icon.h == 30)
    eq("暴雪幾何：條身左緣錨圖示右緣", bar.pts[1][1] .. bar.pts[1][3], "LEFTRIGHT")
    eq("暴雪幾何：間距照 iconGap", bar.pts[1][4], 3)
    eq("暴雪幾何：條身右緣錨 item", bar.pts[2][1] .. bar.pts[2][3], "RIGHTRIGHT")
    D.ApplyBarGeometry(item, nil, { h = 30, w = 220, side = "RIGHT", gap = 3, look = "blizzard" })
    eq("暴雪幾何 RIGHT：圖示靠右", icon.pts[1][1], "RIGHT")
    eq("暴雪幾何 RIGHT：條身右緣錨圖示左緣、往左 gap", bar.pts[2][3] .. bar.pts[2][4], "LEFT-3")
    D.ApplyBarGeometry(item, nil, { h = 30, w = 220, side = "NONE", gap = 3, look = "blizzard" })
    check("暴雪幾何 NONE：條身左右貼 item", bar.pts[1][2] == item and bar.pts[2][2] == item)
    eq("暴雪幾何 NONE：圖示熄", icon.alpha, 0)
    D.ApplyBarGeometry(item, nil, { h = 30, w = 220, side = "LEFT", gap = 3 })
    eq("切回米利：條身 TOPLEFT 錨（高度由錨點決定）", bar.pts[1][1], "TOPLEFT")
    eq("切回米利：BOTTOMRIGHT 錨", bar.pts[2][1], "BOTTOMRIGHT")

    -- 外觀：來回切換（自己的條＝ownPip）
    local fill, bg, pip = R(), R(), R()
    bar.BarBG, bar.Pip, bar.ownPip = bg, pip, true
    local sbTex
    function bar:SetStatusBarTexture(t) sbTex = t end
    function bar:GetStatusBarTexture() return fill end
    local savedCT = env.C_Texture
    env.C_Texture = { GetAtlasInfo = function(at) if at == "UI-HUD-CoolDownManager-Bar-Pip" then return { width = 10, height = 24 } end end }
    local cfg = { look = "blizzard", texture = "solid", color = { r = 0.1, g = 0.2, b = 0.3, a = 1 },
                  blizzardColor = { r = 1, g = 0.5, b = 0.25, a = 1 }, bgColor = { r = 0.1, g = 0.1, b = 0.1, a = 0.8 }, spark = true }
    D.ApplyBarLook(item, nil, {}, cfg, 60)
    eq("暴雪外觀：填充傳圖集名", sbTex, "UI-HUD-CoolDownManager-Bar")
    eq("暴雪外觀：填充色＝blizzardColor", fill.vc[2], 0.5)
    eq("暴雪外觀：底換圖集", bg.atlas, "UI-HUD-CoolDownManager-Bar-BG")
    eq("暴雪外觀：底頂點色白", bg.vc[4], 1)
    check("暴雪外觀：底右下凸出（60 高 ⇒ 8, -14）", bg.pts[2][4] == 8 and bg.pts[2][5] == -14)
    eq("暴雪外觀：自己的火花換圖集", pip.atlas, "UI-HUD-CoolDownManager-Bar-Pip")
    check("暴雪外觀：火花照倍率縮（2×）", pip.w == 20 and pip.h == 48)
    eq("暴雪外觀：火花 CENTER 錨填充右緣", pip.pts[1][1] .. pip.pts[1][3], "CENTERRIGHT")
    eq("暴雪外觀：火花 alpha 照 spark", pip.alpha, 1)
    cfg.reverseFill = true
    D.ApplyBarLook(item, nil, {}, cfg, 60)
    eq("暴雪外觀反向：火花錨填充左緣", pip.pts[1][3], "LEFT")
    cfg.reverseFill = nil
    cfg.look = "miliui"
    D.ApplyBarLook(item, nil, {}, cfg, 60)
    eq("切回米利：填充 LSM", sbTex, "lsm:solid")
    eq("切回米利：填充色＝bar.color", fill.vc[1], 0.1)
    eq("切回米利：底白底", bg.tex, "Interface\\BUTTONS\\WHITE8X8")
    check("切回米利：底的 texcoord 全幅", bg.tc and bg.tc[1] == 0 and bg.tc[2] == 1)
    eq("切回米利：底貼滿條身", bg.pts[1][1], "ALL")
    eq("切回米利：底色＝bgColor", bg.vc[4], 0.8)
    eq("切回米利：火花白線", pip.tex, "Interface\\BUTTONS\\WHITE8X8")
    eq("切回米利：火花 2px", pip.sw, 2)
    eq("切回米利：火花錨右上", pip.pts[1][3], "TOPRIGHT")
    -- 自己的火花錨法跟著長相走（充能分段搬火花時走 AnchorOwnPip）
    D.AnchorOwnPip(pip, fill, false, false)
    eq("米利長相：AnchorOwnPip 是 2px 線", pip.pts[1][3], "TOPRIGHT")
    -- 直向＋暴雪存著 ⇒ 照米利畫
    cfg.look, cfg.vertical = "blizzard", true
    D.ApplyBarLook(item, nil, {}, cfg, 60)
    eq("直向＋暴雪：照米利", sbTex, "lsm:solid")
    cfg.vertical = nil

    -- 暴雪條自己的火花（非 ownPip）：只換尺寸，切回來 SetAtlas(…, true) 還原原尺寸
    local bpip = R()
    bar.Pip, bar.ownPip = bpip, nil
    cfg.look = "blizzard"
    D.ApplyBarLook(item, nil, {}, cfg, 15)
    check("暴雪條的火花：縮成一半", bpip.w == 5 and bpip.h == 12)
    cfg.look = "miliui"
    bpip.useSize = nil
    D.ApplyBarLook(item, nil, {}, cfg, 15)
    eq("暴雪條的火花：切回來用圖集原尺寸", bpip.useSize, true)
    bpip.useSize = "untouched"
    D.ApplyBarLook(item, nil, {}, cfg, 15)
    eq("暴雪條的火花：米利樣式沒縮過就不碰", bpip.useSize, "untouched")
    env.C_Texture = savedCT

    -- 遮罩與外框圖：暴雪 item（模板裡的遮罩拔下來記著、再裝回去；外框圖亮／熄＋等比重錨）
    local bItem, bIconFrame, bIcon, mask, ov = R(), R(), R(), R(), R()
    bIconFrame.Icon = bIcon
    bItem.Icon = bIconFrame
    bIcon.masks = { mask }
    ov.atlas = "UI-HUD-CoolDownManager-IconOverlay"
    bIconFrame.regions = { ov }
    local rec = {}
    D.SetBlizzIconArt(bItem, rec, false, 30)
    eq("米利：遮罩拔掉", #bIcon.masks, 0)
    eq("米利：外框圖熄", ov.alpha, 0)
    eq("米利：rec.stripped", rec.stripped, true)
    eq("拔下來的遮罩記著", D.MaskOf(bIcon)[1], mask)
    D.SetBlizzIconArt(bItem, rec, true, 60)
    eq("暴雪：遮罩裝回去", bIcon.masks[1], mask)
    eq("暴雪：外框圖亮", ov.alpha, 1)
    check("暴雪：外框圖等比重錨（60 ⇒ 12／10）", ov.pts[1][4] == -12 and ov.pts[1][5] == 10)
    eq("暴雪：rec.stripped ＝ false", rec.stripped, false)
    D.SetBlizzIconArt(bItem, rec, true, 60)
    eq("暴雪：冪等（不重加）", #bIcon.masks, 1)
    D.SetBlizzIconArt(bItem, rec, false, 60)
    eq("再切米利：又拔掉", #bIcon.masks, 0)
    eq("再切米利：記錄還是模板那一顆", #D.MaskOf(bIcon), 1)

    -- 自己的框（rec nil／自訂框）：懶建一份
    local oItem, oIconFrame, oIcon = R(), R(), R()
    oIconFrame.Icon = oIcon
    oItem.Icon = oIconFrame
    D.SetBlizzIconArt(oItem, nil, false, 30)
    eq("自己的框：米利樣式不建", D.OwnIconArt(oIconFrame), nil)
    D.SetBlizzIconArt(oItem, nil, true, 30)
    local art = D.OwnIconArt(oIconFrame)
    check("自己的框：建了遮罩", art and art.mask and art.mask.atlas == "UI-HUD-CoolDownManager-Mask")
    eq("自己的框：遮罩套上", oIcon.masks[1], art.mask)
    eq("自己的框：外框圖", art.ov.atlas, "UI-HUD-CoolDownManager-IconOverlay")
    eq("自己的框：外框圖顯示", art.ov.shown, true)
    D.SetBlizzIconArt(oItem, { custom = true }, true, 30)
    eq("自訂框也走自己的那份、冪等", #oIcon.masks, 1)
    D.SetBlizzIconArt(oItem, nil, false, 30)
    eq("自己的框切米利：遮罩拿掉", #oIcon.masks, 0)
    eq("自己的框切米利：外框圖藏", art.ov.shown, false)
    D.SetBlizzIconArt(oItem, nil, true, 30)
    eq("自己的框再切暴雪：重用同一份", D.OwnIconArt(oIconFrame), art)

    -- 邊框：暴雪樣式兩圈都藏著，只在無損刷新期間亮
    local laid = {}
    local savedLB = D.LayoutBorder
    local brd1, brd2 = { tag = "b1" }, { tag = "b2" }
    for i = 1, 4 do
        brd1[i] = R(); brd2[i] = R()
    end
    local r2 = { border = brd1, border2 = brd2, borderRGBA = { 0, 0, 0, 1 },
                 hiddenEdges = { icon = { region = "ICON", size = 0 }, bar = { region = "BAR", size = 2 } } }
    ns.Media.BorderInset = ns.Media.BorderInset or function(sz) return sz end
    ns.Media.Border = ns.Media.Border or function() return nil end
    D.RecolorBorder(r2, { r = 1, g = 0, b = 0, a = 1 })
    eq("無損刷新：圖示那圈亮（粗細 0 ⇒ 1）", brd1[1].sh, 1)
    eq("無損刷新：條身那圈亮", brd2[1].sh, 2)
    eq("無損刷新：提醒色", brd2[1].vc[1], 1)
    D.RestoreBorder(r2)
    check("還原：兩圈都藏回去", brd1[1].shown == false and brd2[1].shown == false)
    ns.Media.Texture = savedTex
end

------------------------------------------------------------
-- 隱藏暴雪的就緒閃光（icon.hideReadyFlash，2026-10-14）：預設值、條層簽章、DimReadyFlash 只動 CooldownFlash 的 alpha
------------------------------------------------------------
do
    eq("主題預設不藏", p.theme.icon.hideReadyFlash, false)
    D.InvalidateAll()
    local r0 = D.Resolve("essential")
    eq("Resolve：預設 false", r0.hideReadyFlash, false)
    p.theme.icon.hideReadyFlash = true
    D.InvalidateAll()
    local r1 = D.Resolve("essential")
    eq("Resolve：開了讀到 true", r1.hideReadyFlash, true)
    check("進條層簽章（開關不同 ⇒ 簽章不同）", r0.sig ~= r1.sig)
    p.theme.icon.hideReadyFlash = false
    D.InvalidateAll()

    local function Flash() return { alpha = 1, SetAlpha = function(self, a) self.alpha = a end } end
    local item = { CooldownFlash = Flash() }
    D.DimReadyFlash(item, true)
    eq("藏 ⇒ CooldownFlash alpha 0", item.CooldownFlash.alpha, 0)
    D.DimReadyFlash(item, false)
    eq("還原 ⇒ alpha 1", item.CooldownFlash.alpha, 1)
    D.DimReadyFlash({}, true)                          -- 增益圖示／長條沒有這個子框
    D.DimReadyFlash({ CooldownFlash = 5 }, true)        -- 壞值不炸
    check("沒有 CooldownFlash 的 item 不炸", true)
end

------------------------------------------------------------
-- 滑鼠提示：光環在身上時要問哪些法術（D.TipAuraIDs，順序照暴雪 GetAssociatedAuraSpellPriority）
------------------------------------------------------------
do
    local saved = { Info = C.Info, EquipTrackedOf = C.EquipTrackedOf, SlotBuffIDs = C.SlotBuffIDs,
                    SlotBuffIndices = C.SlotBuffIndices, SlotUseBuffIDs = C.SlotUseBuffIDs, ItemUseBuffIDs = C.ItemUseBuffIDs }
    local function List(t) return table.concat(t, ",") end
    C.Info = function(id)
        if id == 11 then return { spellID = 100, overrideSpellID = 101, overrideTooltipSpellID = 102, linkedSpellIDs = { 103, 104 } } end
        if id == 12 then return { spellID = 200, overrideTooltipSpellID = "x", linkedSpellIDs = { 0, -1 } } end
        return nil
    end
    C.EquipTrackedOf = function(id)
        if id == 801 then return 13, 2 end
        if id == 802 then return 14, nil end
        return nil
    end
    C.SlotBuffIDs = function(slot, n) return { slot * 100 + n * 10, slot * 100 + n * 10 + 1 }, "sig" end
    C.SlotBuffIndices = function(slot) return slot == 14 and { 1, 2 } or {} end
    C.SlotUseBuffIDs = function(slot) return { 7000 + slot }, "sig" end
    C.ItemUseBuffIDs = function(list) return { 9000 + list[1] }, "sig" end

    eq("暴雪 item：linked → tooltip → override → spellID", List(D.TipAuraIDs({ cooldownID = 11 })), "103,104,102,101,100")
    eq("暴雪 item：非正整數與非數字不收", List(D.TipAuraIDs({ cooldownID = 12 })), "200")
    eq("暴雪 item：讀不到 ⇒ 空", #D.TipAuraIDs({ cooldownID = 99 }), 0)
    eq("裝備欄追蹤增益（第 2 個）：那個增益的法術", List(D.TipAuraIDs({ cooldownID = 801 })), "1320,1321")
    eq("裝備欄追蹤增益（全部）：每個增益都問", List(D.TipAuraIDs({ cooldownID = 802 })), "1410,1411,1420,1421")
    eq("自訂飾品欄增益：SlotBuffIDs", List(D.TipAuraIDs({ custom = true, kind = "aura", slotBuff = { slot = 13, buff = 1 } })), "1310,1311")
    eq("自訂飾品冷卻格：使用效果的增益", List(D.TipAuraIDs({ custom = true, kind = "slot", slot = 14 })), "7014")
    eq("自訂物品：用掉之後的增益", List(D.TipAuraIDs({ custom = true, kind = "item", itemID = 5 })), "9005")
    eq("自訂法術：不問", #D.TipAuraIDs({ custom = true, kind = "spell", spellID = 123 }), 0)
    eq("自訂飾品冷卻格沒裝東西：空", #D.TipAuraIDs({ custom = true, kind = "slot" }), 0)
    for k, v in pairs(saved) do C[k] = v end
end


-- 長條的邊緣陰影：D.BarShadow（米利樣式畫、暴雪樣式與非長條收掉、ClearShape 還給暴雪時收掉）。最後才載 Shape，前面的測試不受影響
do
    Load("Core/Shape.lua")
    local SH = ns.Shape
    local savedCF, savedP = env.CreateFrame, ns.P
    ns.P = { Pixel = function(v) return v end, Scale = function(v) return v end }
    local function Fake(parent, level)
        local o = { parent = parent, level = level or 1, shown = true }
        local noop = function() end
        for _, m in ipairs({ "SetTexture", "SetTexCoord", "SetVertexColor", "SetSnapToPixelGrid", "SetTexelSnappingBias",
                             "ClearAllPoints", "SetPoint", "SetSize" }) do o[m] = noop end
        function o:GetFrameLevel() return self.level end
        function o:SetFrameLevel(v) self.level = v end
        function o:Show() self.shown = true end
        function o:Hide() self.shown = false end
        function o:CreateTexture() return Fake(self) end
        return o
    end
    env.CreateFrame = function(_, _, parent) return Fake(parent, (parent and parent.level or 0) + 1) end
    local item = Fake(nil, 500)
    D.BarShadow(item, { shadow = true }, false)
    local sh = SH.shadowOf[item]
    check("BarShadow：米利樣式 ⇒ 整個 item 一圈、item 的子框、層級 item − 1",
        sh and sh.frame.shown and sh.frame.parent == item and sh.frame.level == 499)
    D.BarShadow(item, { shadow = true }, true)
    check("BarShadow：暴雪樣式 ⇒ 收掉", not sh.frame.shown)
    D.BarShadow(item, { shadow = true }, false)
    D.BarShadow(item, nil)
    check("BarShadow：不是長條了 ⇒ 收掉", not sh.frame.shown)
    D.BarShadow(item, { shadow = false }, false)
    check("BarShadow：關 ⇒ 不畫", not sh.frame.shown)
    D.BarShadow(item, { shadow = true }, false)
    D.ClearShape(item, {})
    check("ClearShape（還給暴雪）⇒ 陰影收掉", not sh.frame.shown)
    env.CreateFrame, ns.P = savedCF, savedP
end

------------------------------------------------------------
-- 長條的圖示位置（逐法術 barIconSide，2026-10-24）：SpellStyle 解好的生效值、簽章、長條幾何
------------------------------------------------------------
do
    local ti = p.theme.icon
    local saved = ti.barIconSide
    ti.barIconSide = "LEFT"
    p.bars.buffbars.follow.icon = true
    D.InvalidateAll()
    local id = 4451
    eq("沒覆寫 ⇒ SpellStyle 帶主題", D.SpellStyle("buffbars", id, true).barIconSide, "LEFT")
    eq("Resolve 帶條層生效值", D.Resolve("buffbars", true).barIconSide, "LEFT")
    local a = D.Signature(D.Resolve("buffbars", true), id, D.SpellStyle("buffbars", id, true), 200, 20)
    DB.SetOverride(id, "barIconSide", "NONE")
    eq("覆寫 ⇒ SpellStyle 帶覆寫", D.SpellStyle("buffbars", id, true).barIconSide, "NONE")
    local b = D.Signature(D.Resolve("buffbars", true), id, D.SpellStyle("buffbars", id, true), 200, 20)
    check("簽章帶圖示位置", a ~= b)
    eq("別的招照主題", D.SpellStyle("buffbars", id + 1, true).barIconSide, "LEFT")
    ti.barIconSide = "RIGHT"
    D.InvalidateAll()
    eq("主題換了：沒覆寫的跟著走", D.SpellStyle("buffbars", id + 1, true).barIconSide, "RIGHT")
    check("主題換了：條層簽章跟著變", D.Resolve("buffbars", true).sig ~= D.Resolve("essential", true).sig)
    eq("主題換了：覆寫的不動", D.SpellStyle("buffbars", id, true).barIconSide, "NONE")
    DB.SetOverride(id, "barIconSide", nil)
    ti.barIconSide = saved
    D.InvalidateAll()
    -- 增益圖示的隱藏圖示（逐法術 hideIcon）：SpellStyle 的布林、簽章
    local bid = 4461
    eq("沒覆寫 ⇒ 不藏", D.SpellStyle("buffs", bid, true).hideIcon, false)
    local sa = D.Signature(D.Resolve("buffs", true), bid, D.SpellStyle("buffs", bid, true), 36, 36)
    DB.SetOverride(bid, "hideIcon", true)
    eq("覆寫 ⇒ 藏", D.SpellStyle("buffs", bid, true).hideIcon, true)
    check("簽章帶隱藏圖示", sa ~= D.Signature(D.Resolve("buffs", true), bid, D.SpellStyle("buffs", bid, true), 36, 36))
    DB.SetOverride(bid, "hideIcon", "yes")
    eq("壞值當不藏", D.SpellStyle("buffs", bid, true).hideIcon, false)
    DB.SetOverride(bid, "hideIcon", nil)
end

-- 冷卻格也收隱藏圖示（2026-12-07）：整套 Apply ⇒ 貼圖熄掉、轉圈兩段都透明、不畫邊緣、就緒閃光熄；取消 ⇒ 全部還原
do
    -- 假框：只有「動詞開頭」的鍵才是方法（Bar／Applications 這類欄位照舊是 nil）；Create* 回另一顆假框
    local Stub
    local VERBS = { "Set", "Clear", "Show", "Hide", "Hook", "Register", "Unregister", "Enable", "Add", "Remove", "Stop", "Play" }
    function Stub()
        return setmetatable({}, { __index = function(t, k)
            if type(k) ~= "string" then return nil end
            local f
            if k:match("^Create") then f = function() return Stub() end
            elseif k:match("^GetNum") then f = function() return 0 end
            elseif k:match("^Get") or k:match("^Is") or k:match("^Has") then f = function() return nil end
            else
                for _, v in ipairs(VERBS) do
                    if k:sub(1, #v) == v then f = function() end break end
                end
            end
            if f then rawset(t, k, f) end
            return f
        end })
    end
    local savedCreate = env.CreateFrame
    env.CreateFrame = function() return Stub() end
    ns.Media.Texture = ns.Media.Texture or function() return "white" end
    ns.Media.BorderInset = ns.Media.BorderInset or function() return 1 end
    local icon, flash, cd = Stub(), Stub(), Stub()
    function icon:SetAlpha(a) self.alpha = a end
    function flash:SetAlpha(a) self.alpha = a end
    function cd:SetSwipeColor(r, g, b, a) self.swipeA = a end
    function cd:SetDrawEdge(v) self.edge = v end
    local item = Stub()
    item.Icon, item.Cooldown, item.CooldownFlash = icon, cd, flash
    local hid = 4471
    local rec = { cooldownID = hid, barKey = "essential" }
    DB.SetOverride(hid, "hideIcon", true)
    DB.SetOverride(hid, "colorDuration", true)
    local ok, err = pcall(D.Apply, item, rec, "essential", 30, 30)
    check("冷卻格隱藏圖示：Apply 不報錯 " .. tostring(err), ok)
    eq("冷卻格隱藏圖示：貼圖 alpha 0", icon.alpha, 0)
    eq("冷卻格隱藏圖示：記著要還原", rec.iconHidden, true)
    eq("冷卻格隱藏圖示：轉圈透明", rec.style and rec.style.swipe[4], 0)
    eq("冷卻格隱藏圖示：增益那一段不換背景色", rec.style and rec.style.durSwipe, nil)
    eq("冷卻格隱藏圖示：不畫邊緣", rec.style and rec.style.drawEdge, false)
    eq("冷卻格隱藏圖示：當場寫透明轉圈", cd.swipeA, 0)
    eq("冷卻格隱藏圖示：當場關邊緣", cd.edge, false)
    eq("冷卻格隱藏圖示：就緒閃光熄掉", flash.alpha, 0)
    DB.SetOverride(hid, "hideIcon", nil)
    ok, err = pcall(D.Apply, item, rec, "essential", 30, 30)
    check("取消隱藏：Apply 不報錯 " .. tostring(err), ok)
    eq("取消隱藏：貼圖還回 1", icon.alpha, 1)
    eq("取消隱藏：旗標清掉", rec.iconHidden, nil)
    eq("取消隱藏：就緒閃光還回 1", flash.alpha, 1)
    check("取消隱藏：轉圈色回來", rec.style and rec.style.swipe[4] ~= 0)
    DB.SetOverride(hid, "colorDuration", nil)

    -- 自訂法術／物品格也收；光環格（圖示是引擎畫的）不收
    local function CustomCase(kind)
        local ic, c = Stub(), Stub()
        function ic:SetAlpha(a) self.alpha = a end
        local it = Stub()
        it.Icon, it.Cooldown = ic, c
        local r = { cooldownID = "c:77", barKey = "essential", custom = true, kind = kind }
        local ok2, err2 = pcall(D.Apply, it, r, "essential", 30, 30)
        check("自訂格（" .. kind .. "）：Apply 不報錯 " .. tostring(err2), ok2)
        return ic, r
    end
    DB.SetOverride("c:77", "hideIcon", true)
    local cic, crec = CustomCase("spell")
    eq("自訂法術隱藏圖示：貼圖 alpha 0", cic.alpha, 0)
    eq("自訂法術隱藏圖示：旗標給回充那一顆讀", crec.style and crec.style.hideIcon, true)
    eq("自訂法術隱藏圖示：不畫邊緣", crec.style and crec.style.drawEdge, false)
    cic, crec = CustomCase("item")
    eq("自訂物品隱藏圖示：貼圖 alpha 0", cic.alpha, 0)
    cic, crec = CustomCase("aura")
    eq("光環格不收：貼圖不碰", cic.alpha, nil)
    eq("光環格不收：沒有旗標", crec.style and crec.style.hideIcon, nil)
    DB.SetOverride("c:77", "hideIcon", nil)
    env.CreateFrame = savedCreate
end

------------------------------------------------------------
-- 暴雪的觸發發光框照格子尺寸重設（D.ApplyProcAlert／D.SizeProcAlert，2026-10-24／25）：
-- 暴雪只在建框時照 item 當時的尺寸定 ×1.4，之後不跟 ⇒ 我們每次 Apply 都補；入場爆光圖等比；同尺寸不重寫；Masque 的格不碰；
-- 戰鬥中被擋（SetSize 拋錯）⇒ 不記去重鍵、掛 alertPending，脫戰 RetryProcAlerts 重套；沒有 glowW 時讀 item 自己的尺寸
------------------------------------------------------------
do
    local function Alert()
        local a = { alpha = 1, sets = 0, ProcStartFlipbook = { sets = 0 } }
        function a:SetAlpha(v) self.alpha = v end
        function a:SetSize(w, h)
            if self.blocked then error("attempted to call a protected function") end
            self.sets = self.sets + 1; self.w, self.h = w, h
        end
        function a.ProcStartFlipbook:SetSize(w, h) self.sets = self.sets + 1; self.w, self.h = w, h end
        function a:SetFrameLevel(v)
            if self.blockedLevel then error("attempted to call a protected function") end
            self.levelSets = (self.levelSets or 0) + 1; self.level = v
        end
        return a
    end
    local function Overlay(lvl) return { GetFrameLevel = function() return lvl end } end
    local savedGlow = ns.Glow
    ns.Glow = { ownsProcAlert = true, OwnsProc = function() return false end }     -- 還給暴雪畫
    local alert = Alert()
    local item = { SpellActivationAlert = alert }
    D.ApplyProcAlert(item, { glowW = 40, glowH = 40 }, "essential", 60, 60)
    eq("還給暴雪 ⇒ alpha 1", alert.alpha, 1)
    check("框 ＝ 格子 ×1.5（用傳進來的 w, h）", alert.w == 90 and alert.h == 90)
    check("入場爆光圖跟發光框等比（63 框 ⇒ 150）", math.abs(alert.ProcStartFlipbook.w - 90 * 150 / 63) < 1e-9 and math.abs(alert.ProcStartFlipbook.h - 90 * 150 / 63) < 1e-9)
    D.ApplyProcAlert(item, { glowW = 40, glowH = 40 }, "essential", 60, 60)
    eq("同尺寸不重寫", alert.sets, 1)
    D.ApplyProcAlert(item, { glowW = 40, glowH = 40 }, "essential")
    check("沒給 w, h ⇒ 用 rec.glowW／glowH", alert.sets == 2 and alert.w == 60)
    D.ApplyProcAlert(item, {}, "essential")
    eq("尺寸讀不到 ⇒ 不寫", alert.sets, 2)
    eq("尺寸讀不到 ⇒ 不算待重試", D.alertPending[item], nil)
    D.ApplyProcAlert(item, { glowW = 40, glowH = 40, msqSkinned = true }, "essential", 70, 70)
    eq("Masque 在畫 ⇒ 不碰尺寸", alert.sets, 2)
    ns.Glow.OwnsProc = function() return true end
    D.ApplyProcAlert(item, { glowW = 40, glowH = 40 }, "essential", 70, 70)
    check("我們接管 ⇒ alpha 0，尺寸照樣跟著（之後還給暴雪不必再補）", alert.alpha == 0 and alert.w == 105)
    ns.Glow.OwnsProc = function() return false end

    -- 還沒 Apply 過（沒有 glowW）：讀 item 自己的尺寸
    local a3 = Alert()
    local item3 = { SpellActivationAlert = a3, GetSize = function() return 50, 50 end }
    D.ApplyProcAlert(item3, {}, "essential")
    check("沒有 glowW ⇒ 讀 item 的尺寸 ×1.5", a3.w == 75 and a3.h == 75)
    local a3s = Alert()
    D.ApplyProcAlert({ SpellActivationAlert = a3s, GetSize = function() return Secret(), Secret() end }, {}, "essential")
    eq("item 尺寸是秘密值 ⇒ 不寫", a3s.sets, 0)

    -- 戰鬥中被擋：不記去重鍵、掛待重試；脫戰重套成功就消掉
    local a4 = Alert()
    a4.blocked = true
    local item4 = { SpellActivationAlert = a4 }
    local rec4 = { glowW = 40, glowH = 40, claimKey = "essential" }
    D.ApplyProcAlert(item4, rec4, "essential", 60, 60)
    check("被擋 ⇒ 沒寫、掛 alertPending", a4.sets == 0 and D.alertPending[item4] == rec4)
    D.ApplyProcAlert(item4, rec4, "essential", 60, 60)
    check("被擋期間再叫：還是會再試（沒有去重鍵）、仍待重試", a4.sets == 0 and D.alertPending[item4] == rec4)
    a4.blocked = false
    D.RetryProcAlerts()
    check("脫戰重套 ⇒ 套成功（用 glowW）、alertPending 消掉", a4.w == 60 and D.alertPending[item4] == nil)
    D.ApplyProcAlert(item4, rec4, "essential", 40, 40)
    eq("之後同尺寸 ⇒ 去重生效", a4.sets, 1)
    a4.blocked = true
    D.ApplyProcAlert(item4, rec4, "essential", 80, 80)
    check("換尺寸又被擋 ⇒ 再掛", D.alertPending[item4] == rec4 and a4.w == 60)
    item4.SpellActivationAlert = nil
    D.RetryProcAlerts()
    eq("脫戰時框已經不在 ⇒ 只消掉、不炸", D.alertPending[item4], nil)
    local saveRel = ns.released
    ns.released = true
    D.alertPending[item4] = rec4
    D.RetryProcAlerts()
    eq("已還給暴雪 ⇒ 脫戰不動", D.alertPending[item4], rec4)
    D.alertPending[item4] = nil
    ns.released = saveRel

    -- 層級：墊到 overlay ＋2（跟自己的觸發發光宿主同層、在 1px 邊框之上、文字之下）；同層不重寫；被擋也掛待重試；還給暴雪退回 item ＋1
    local a5 = Alert()
    local item5 = { SpellActivationAlert = a5, GetFrameLevel = function() return 100 end }
    local rec5 = { glowW = 40, glowH = 40, overlay = Overlay(110), claimKey = "essential" }
    D.ApplyProcAlert(item5, rec5, "essential", 40, 40)
    check("發光框墊到 overlay ＋2", a5.level == 112 and a5.levelSets == 1)
    D.ApplyProcAlert(item5, rec5, "essential", 40, 40)
    eq("同層不重寫", a5.levelSets, 1)
    rec5.overlay = Overlay(120)
    D.ApplyProcAlert(item5, rec5, "essential", 40, 40)
    check("overlay 換層 ⇒ 跟著換", a5.level == 122 and a5.levelSets == 2)
    a5.blockedLevel = true
    rec5.overlay = Overlay(130)
    D.ApplyProcAlert(item5, rec5, "essential", 40, 40)
    check("層級被擋 ⇒ 掛待重試、尺寸不受影響", D.alertPending[item5] == rec5 and a5.level == 122 and a5.w == 60)
    a5.blockedLevel = false
    D.RetryProcAlerts()
    check("脫戰重套 ⇒ 層級補上、消掉待重試", a5.level == 132 and D.alertPending[item5] == nil)
    D.ResetProcAlertLevel(item5, a5)
    eq("還給暴雪 ⇒ 退回 item ＋1", a5.level, 101)
    D.ApplyProcAlert(item5, rec5, "essential", 40, 40)
    eq("退回之後再認領 ⇒ 重新墊", a5.level, 132)
    D.ApplyProcAlert({ SpellActivationAlert = Alert() }, { glowW = 40, glowH = 40 }, "essential", 40, 40)
    check("沒有 overlay（還沒建）不炸、不掛待重試", true)

    local a2 = Alert()
    D.SizeProcAlert(a2, 50, 50)
    check("ReleaseAll 的復原：照原尺寸 ×1.5", a2.w == 75 and a2.h == 75)
    D.SizeProcAlert(a2, 0, 50); D.SizeProcAlert(a2, "x", 50); D.SizeProcAlert(nil, 50, 50)
    eq("壞尺寸不寫、不炸", a2.sets, 1)
    D.ApplyProcAlert({}, { glowW = 40, glowH = 40 }, "essential", 60, 60)
    check("沒有發光框（還沒 ShowAlert 過）不炸", true)
    -- /mcdm alertscale：倍率現場改 ⇒ 去重鍵不中、立刻重套；壞值不收
    local a6 = Alert()
    local item6 = { SpellActivationAlert = a6 }
    local rec6 = { glowW = 40, glowH = 40, claimKey = "essential" }
    D.ApplyProcAlert(item6, rec6, "essential")
    eq("倍率改前", a6.w, 60)
    eq("壞值不收", D.SetProcAlertScale("x"), nil)
    eq("超出範圍不收", D.SetProcAlertScale(9), nil)
    eq("倍率沒被壞值動到", D.ALERT_SCALE, 1.5)
    eq("改倍率回新值", D.SetProcAlertScale("2"), 2)
    D.ApplyProcAlert(item6, rec6, "essential")
    check("倍率換了 ⇒ 去重鍵不中、重套", a6.w == 80 and a6.sets == 2)
    D.SetProcAlertScale(1.5)
    ns.Glow = savedGlow
end

print(("Extras_test: %d passed, %d failed"):format(passed, failed))
if failed > 0 then os.exit(1) end
