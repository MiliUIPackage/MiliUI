------------------------------------------------------------
-- 「說明」分頁（設定視窗第一頁；新手引導，需求 8／U8）：四步圖文＋戰鬥中能做什麼、不能做什麼
-- 第二輪補的四件事（審查 1-5）：按鈕上要先有東西「+」才會出現（第 1 步）；之後點按鈕是開選單、不再直接施放，
-- 原本的技能是第一顆（第 2 步）；拖選單尾端的小把手改方向、丟掉按鈕上的技能＝移除但能還原（第 4 步）。
--
-- 示意圖不用擷圖：用**實際的繪製函式**畫（Skin.Sample／PaintCell、Display.SampleEntry、HostOverlay.Sample），
-- 所以會跟著目前的外觀變，使用者也能拿它檢查樣式（.claude/notes/feedback-preview-shares-real-paint-code.md）。
-- 位置用插件 Lua 擺（實際的選單由片段 place 擺，同一套 Shape.Layout 數字）。
------------------------------------------------------------
local _, ns = ...

local L, W = ns.L, ns.W
local Options = ns.Options

local tab, content
local painters = {}
local HOST = 40
local SPELLS = { 135808, 135812, 136075, 135846 }   -- 示意用的圖示（火球、冰箭、秘法飛彈、霜甲：哪個客戶端都有的老圖）
local MAIN = 136243

local function Box(y, h)
    local box = CreateFrame("Frame", nil, content)
    box:SetPoint("TOPLEFT", content, "TOPLEFT", 16, y)
    box:SetSize(230, h)
    return box
end

local function Host(box, x)
    local host = ns.Skin.Cell(box)
    host:SetSize(HOST, HOST)
    host:SetPoint("LEFT", box, "LEFT", x or 6, 0)
    return host
end

local function StepText(y, num, title, body, h)
    local t = content:CreateFontString(nil, "OVERLAY")
    t:SetFontObject(W.fontTitle)
    t:SetJustifyH("LEFT")
    t:SetPoint("TOPLEFT", content, "TOPLEFT", 262, y - 4)
    t:SetWidth(Options.FORM_W - 280)
    t:SetText(ns.PREFIX_COLOR .. num .. "|r  " .. title)
    local b = content:CreateFontString(nil, "OVERLAY")
    b:SetFontObject(W.fontNormal)
    b:SetJustifyH("LEFT")
    b:SetSpacing(3)
    b:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -6)
    b:SetWidth(Options.FORM_W - 280)
    b:SetText(body)
    local used = 4 + t:GetStringHeight() + 6 + b:GetStringHeight()
    return y - math.max(h, used) - 18
end

local RIGHT = { side = "RIGHT", run = "RIGHT", mid = false }

-- 1. 拖上去建立：宿主旁的「+」格（滑入時的樣子：底亮、換成游標那顆的圖）
local function Step1(y)
    local box = Box(y, 70)
    local host = Host(box)
    local plus = ns.Skin.Cell(box)
    plus:SetSize(HOST, HOST)
    plus:SetPoint("LEFT", host, "RIGHT", 2, 0)
    local idle = ns.Skin.Cell(box)
    idle:SetSize(HOST, HOST)
    idle:SetPoint("LEFT", plus, "RIGHT", 24, 0)
    painters[#painters + 1] = function()
        ns.Skin.PaintCell(host, host, "icon", MAIN, 1)
        ns.Skin.PaintCell(plus, plus, "hot", SPELLS[1], 1)
        ns.Skin.PaintCell(idle, idle, "plus")
    end
    return StepText(y, "1", L["Drag onto the +"],
        L["Pick up a spell, item, toy, mount or macro and move it over an action button that already has something on it. A + appears beside the button: drop it there, and the button becomes a flyout of its own action plus the new one."], 70)
end

-- 2. 點開：宿主的箭頭（開著反指）＋選單
local function Step2(y)
    local box = Box(y, 70)
    local host = Host(box)
    local grip = ns.HostOverlay.Sample(box, host)
    local set = ns.Skin.Sample(box)
    painters[#painters + 1] = function()
        ns.Skin.PaintCell(host, host, "icon", MAIN, 1)
        ns.HostOverlay.PaintSample(grip, "RIGHT", true, HOST * 0.3, HOST * 0.6)
        ns.Skin.PaintSample(set)
        ns.Skin.LayoutSample(set, host, 3, RIGHT, { size = 1 })
        ns.Display.SampleEntry(set.entries[1], MAIN, "1")
        ns.Display.SampleEntry(set.entries[2], SPELLS[1], "2")
        ns.Display.SampleEntry(set.entries[3], SPELLS[2], "3")
    end
    return StepText(y, "2", L["Click to open"],
        L["From now on, clicking the button or pressing its key opens the menu instead of casting. The button's own action is the first icon (press 1). Close it with Esc, another click, or a click elsewhere (out of combat)."], 70)
end

-- 3. 按數字挑選：鍵位文字、第二顆按下
local function Step3(y)
    local box = Box(y, 70)
    local host = Host(box)
    local set = ns.Skin.Sample(box)
    painters[#painters + 1] = function()
        ns.Skin.PaintCell(host, host, "icon", MAIN, 1)
        ns.Skin.PaintSample(set)
        ns.Skin.LayoutSample(set, host, 4, RIGHT, { size = 1 })
        ns.Display.SampleEntry(set.entries[1], MAIN, "1")
        -- 按 2 的那一下：實際按下去是壓暗（mfPushed），不是取代目標的白色提亮
        ns.Display.SampleEntry(set.entries[2], SPELLS[1], "2", "down")
        ns.Display.SampleEntry(set.entries[3], SPELLS[2], "3")
        ns.Display.SampleEntry(set.entries[4], SPELLS[3], "4")
    end
    return StepText(y, "3", L["Press 1, 2, 3"],
        L["While it's open, press 1, 2, 3... to use an icon, or click it. Hold the button's key down to use several in a row. All of this works in combat."], 70)
end

-- 4. 拖出移除／放到「+」加入：浮起的那顆、尾端的「+」
local function Step4(y)
    local box = Box(y, 90)
    local host = Host(box)
    host:ClearAllPoints()
    host:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 6, 4)
    local set = ns.Skin.Sample(box)
    local float = ns.Skin.Cell(box)
    painters[#painters + 1] = function()
        ns.Skin.PaintCell(host, host, "icon", MAIN, 1)
        ns.Skin.PaintSample(set)
        ns.Skin.LayoutSample(set, host, 2, RIGHT, { size = 1, tail = true })
        ns.Display.SampleEntry(set.entries[1], MAIN, "1")
        ns.Display.SampleEntry(set.entries[2], SPELLS[1], "2")
        ns.Skin.TailState(set, "hot")
        -- 浮起的那顆跟實際拖曳一樣大：選單裡一顆圖示 × Move.SHRINK（審查 外觀 11）
        local size = set.entries[2]:GetWidth() * set.menu:GetEffectiveScale() / box:GetEffectiveScale() * ns.Move.SHRINK
        float:SetSize(size, size)
        float:ClearAllPoints()
        float:SetPoint("BOTTOMLEFT", set.entries[2], "TOPRIGHT", 6, 8)
        ns.Skin.PaintCell(float, float, "icon", SPELLS[2], 0.9)
    end
    -- 遊戲預設鎖定快捷列，那時拖圖示要按住「拿起動作」修飾鍵（同提示行的寫法，審查 外觀 二-8）
    local mod = ns.Bars.PickupModifier()
    local modText = _G[(mod or "SHIFT") .. "_KEY_TEXT"]
    return StepText(y, "4", L["Drag to rearrange"],
        L["Drag an icon to move it, or off the menu to remove it (hold %s while your action bars are locked). To add more, drop things on the + at the end of the open menu, or between two icons. Drag the small handle at the menu's far end to change which way it opens. Right-click the button for its icon, name and tooltip."]:format(type(modText) == "string" and modText or (mod or "Shift"))
            .. "\n" .. L["Taking the button's own spell off the bar takes the flyout off too. It stays in Your flyouts, and /mfly undo puts it back."], 90)
end

local function CanList()
    return {
        L["Open, close and use icons"],
        L["Add spells, items and macros (open the menu, drop on the +)"],
        L["Drag icons out, swap and replace them"],
        L["Move the button: the flyout follows"],
        L["Change the style and \"show the last one used\""],
    }
end
local function CannotList()
    return {
        L["Make a new flyout"],
        L["Add mounts, pets, equipment sets and outfits"],
        L["Change which way it opens, its size or keys"],
        L["Switch profiles or open the icon window"],
        L["Close the menu by clicking outside it"],
    }
end

local function Columns(y)
    local title = W.CreateGroupLabel(content, L["In combat"])
    title:SetPoint("TOPLEFT", 8, y)
    y = y - 24
    local colW = (Options.FORM_W - 48) / 2
    local function col(x, head, list, r, g, b)
        local h = content:CreateFontString(nil, "OVERLAY")
        h:SetFontObject(W.fontNormal)
        h:SetTextColor(r, g, b)
        h:SetPoint("TOPLEFT", content, "TOPLEFT", x, y)
        h:SetText(head)
        local lines = {}
        for _, s in ipairs(list) do lines[#lines + 1] = "· " .. s end
        local fs = content:CreateFontString(nil, "OVERLAY")
        fs:SetFontObject(W.fontNormal)
        fs:SetJustifyH("LEFT")
        fs:SetSpacing(4)
        fs:SetWidth(colW - 8)
        fs:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -6)
        fs:SetText(table.concat(lines, "\n"))
        return 20 + fs:GetStringHeight()
    end
    local h1 = col(16, L["You can"], CanList(), 0.45, 1, 0.45)
    local h2 = col(16 + colW + 16, L["Only out of combat"], CannotList(), 1, 0.45, 0.45)
    return y - math.max(h1, h2) - 16
end

local function PaintAll()
    for _, fn in ipairs(painters) do xpcall(fn, ns.ReportError) end
end

local function Init()
    if tab then return end
    local scroll
    tab, scroll = Options.MakeFormTab(L["How to use"])
    content = CreateFrame("Frame", nil, scroll.child)
    content:SetPoint("TOPLEFT")
    content:SetSize(Options.FORM_W, 1)
    local y = -10
    y = Step1(y)
    y = Step2(y)
    y = Step3(y)
    y = Step4(y)
    y = Columns(y)
    -- 「你的彈出列」頁的流程（決策 J-13）：拉別的角色的、放下時問一次獨立／同步、之後在哪裡切換
    local lib = content:CreateFontString(nil, "OVERLAY")
    lib:SetFontObject(W.fontSmall)
    lib:SetJustifyH("LEFT")
    lib:SetWidth(Options.FORM_W - 40)
    lib:SetPoint("TOPLEFT", content, "TOPLEFT", 16, y)
    lib:SetText(L["The Your flyouts tab lists every flyout on your account, by character. Drag one to an action bar to use it on this character. Taking another character's asks once: keep a separate copy (the default), or sync so a change on one character shows up on the other. You can switch later on that tab or in the button's right-click window."])
    y = y - lib:GetStringHeight() - 10
    local more = content:CreateFontString(nil, "OVERLAY")
    more:SetFontObject(W.fontSmall)
    more:SetJustifyH("LEFT")
    more:SetWidth(Options.FORM_W - 40)
    more:SetPoint("TOPLEFT", content, "TOPLEFT", 16, y)
    more:SetText(L["Only Blizzard's own action bars can hold flyouts. Keys for each icon: the Keys tab, or Blizzard's Quick Keybind mode (hover an icon and press a key). Type /mfly help for chat commands."])
    y = y - more:GetStringHeight() - 16
    content:SetHeight(-y)
    scroll:SetContentHeight(-y)
end

ns.RegisterCallback("ShowOptionsTab", "guideTab", function(id)
    if id ~= "guide" then if tab then tab:Hide() end return end
    Init()
    tab:Show()
    PaintAll()
end)
ns.RegisterCallback("SkinChanged", "guideTab", function() if tab and tab:IsShown() then PaintAll() end end)
