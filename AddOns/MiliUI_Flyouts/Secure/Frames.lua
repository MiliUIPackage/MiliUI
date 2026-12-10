------------------------------------------------------------
-- 框池：每個 flyout 一組 menu／grip／tail／entry×12，用到第 f 個才建整組，只建不丟
--
-- 為什麼整組預建：戰鬥中不能建保護框（也不能對新框 WrapScript），而 frame 刪不掉
-- （.claude/notes/wow-frame-lifecycle-costs.md）——所以「用到才建、建了不回收、下次重用」。
--
--   menu   SecureHandlerBaseTemplate，parent UIParent；位置、縮放、strata／level 由片段 place 設
--   entry  SecureActionButtonTemplate，parent menu；AnyDown＋AnyUp（鍵盤按下施放、滑鼠放開施放，由殼決定）
--   grip   SecureActionButtonTemplate、**不設 type**：只當宿主的鍵的點擊靶；片段 home 時 SetParent 到宿主
--   tail   尾端的「+」格，parent menu；平時不吃滑鼠（PLAYER_REGEN_DISABLED 打開，DESIGN §6.3）
--
-- 外觀（貼圖、字）不在這裡建：建好一組之後廣播 ns.Fire("FramesCreated", f, set)，
-- Display／Skin／HostOverlay 各自在自己的框上加東西。
--
-- 公開函式
--   Frames.Ensure(f) → set|nil       脫戰才建；戰鬥中回已有的或 nil
--   Frames.Get(f) → set|nil          set = { f, menu, grip, tail, entries = { [i] = button } }
--   Frames.Entry(f, i) → button|nil
--   Frames.count                     建過幾組（/mfly debug）
--   Frames.EnableTail(on)            所有 tail 吃不吃滑鼠（脫戰）
--   Frames.Art(frame) → art          保護框上的「美術層」：普通子框（不吃滑鼠、SetAllPoints），
--                                    外觀的貼圖、線、字都放這裡 —— 子框不繼承保護，戰鬥中改位置／大小／方向
--                                    都不會被擋（保護只往父層與被錨定的框傳，.claude/notes/wow-combat-drag-release.md）
------------------------------------------------------------
local _, ns = ...

local Frames = {}
ns.Frames = Frames

local S = ns.Snippets
local Root = ns.Root
local MAX = ns.Model.MAX

local sets = {}
local tailMouse = false
Frames.count = 0

function Frames.Get(f) return sets[f] end

function Frames.Entry(f, i)
    local set = sets[f]
    return set and set.entries[i]
end

local function NewEntry(f, i, menu)
    local e = CreateFrame("Button", S.ENTRY .. f .. "_" .. i, menu, "SecureActionButtonTemplate")
    e:SetSize(S.GEOM.ICON, S.GEOM.ICON)
    e:RegisterForClicks("AnyDown", "AnyUp")
    e:RegisterForDrag("LeftButton")
    e:SetAttribute("fly", f)
    e:SetAttribute("idx", i)
    -- 自我施法／專注施法修飾鍵跟遊戲的快捷列按鈕一樣（對照表 §3.3）
    e:SetAttribute("checkselfcast", true)
    e:SetAttribute("checkfocuscast", true)
    e:SetAttribute("useOnKeyDown", true)
    -- 坐騎的自訂動作型別（type = A.MOUNT_TYPE）：暴雪 PerformAction 用 rawget 找這個欄位（自己的框，不是暴雪的；決策 H-3）
    e[ns.Actions.MOUNT_TYPE] = ns.Actions.SummonMount
    e:Hide()
    Root.Ref("e" .. f .. "_" .. i, e)
    Root.Wrap(e, "OnClick", S.ENTRY_CLICK_PRE, S.ENTRY_CLICK_POST)
    Root.Wrap(e, "OnDragStart", S.ENTRY_DRAG_PRE)
    Root.Wrap(e, "OnReceiveDrag", S.ENTRY_DROP_PRE)
    return e
end

function Frames.Ensure(f)
    local set = sets[f]
    if set then return set end
    if InCombatLockdown() or not Root.frame then return nil end

    local menu = CreateFrame("Frame", S.MENU .. f, UIParent, "SecureHandlerBaseTemplate")
    menu:SetSize(S.GEOM.ICON, S.GEOM.ICON)
    menu:SetFrameStrata("MEDIUM")
    menu:Hide()
    -- 選單吃滑鼠：點在圖示之間的縫不要穿透到後面的世界（會變成轉視角／選目標）
    menu:EnableMouse(true)

    local grip = CreateFrame("Button", S.GRIP .. f, UIParent, "SecureActionButtonTemplate")
    grip:SetSize(20, 10)
    grip:RegisterForClicks("AnyDown", "AnyUp")
    grip:SetAttribute("fly", f)
    grip:Hide()

    local tail = CreateFrame("Button", S.TAIL .. f, menu, "SecureActionButtonTemplate")
    tail:SetSize(S.GEOM.ICON, S.GEOM.ICON)
    tail:RegisterForClicks("AnyUp")
    tail:SetAttribute("fly", f)
    tail:EnableMouse(tailMouse)

    set = { f = f, menu = menu, grip = grip, tail = tail, entries = {} }
    Root.Ref("menu" .. f, menu)
    Root.Ref("grip" .. f, grip)
    Root.Ref("tail" .. f, tail)
    Root.Wrap(grip, "OnClick", S.GRIP_CLICK_PRE)
    Root.Wrap(grip, "OnReceiveDrag", S.GRIP_DROP_PRE)
    Root.Wrap(tail, "OnClick", S.TAIL_CLICK_PRE)
    Root.Wrap(tail, "OnReceiveDrag", S.GRIP_DROP_PRE)
    for i = 1, MAX do
        set.entries[i] = NewEntry(f, i, menu)
    end
    sets[f] = set
    Frames.count = Frames.count + 1
    ns.Fire("FramesCreated", f, set)
    -- 兩段廣播：FramesCreated 各模組只「建零件」，FramesBuilt 才「上色」。
    -- 廣播的順序不保證（訂閱者存在雜湊表裡）：上色跟建零件擠在同一段時，外觀可能比圖示貼圖先跑，
    -- 圖示就沒被裁邊、冷卻沒對位，整組看起來像沒套外觀，直到玩家去改一次外觀才好（實機 2026-12-09）。
    ns.Fire("FramesBuilt", f, set)
    return set
end

function Frames.Art(frame)
    local art = frame.mfArt
    if art then return art end
    art = CreateFrame("Frame", nil, frame)
    art:SetAllPoints(frame)
    art:EnableMouse(false)
    art:SetFrameLevel(frame:GetFrameLevel() + 3)
    frame.mfArt = art
    return art
end

-- tail 平時不吃滑鼠（選單尾端外側那一格是空的，不該擋住後面）；游標上有東西、或進戰鬥時打開
function Frames.EnableTail(on)
    on = on and true or false
    if on == tailMouse or InCombatLockdown() then return end
    tailMouse = on
    for _, set in pairs(sets) do set.tail:EnableMouse(on) end
end

ns.RegisterCallback("CombatStarting", "Frames", function() Frames.EnableTail(true) end)
ns.RegisterCallback("CombatEnded", "Frames", function()
    Frames.EnableTail(ns.Actions.CursorKind() ~= nil)
end)
