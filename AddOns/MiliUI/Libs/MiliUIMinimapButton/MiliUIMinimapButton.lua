------------------------------------------------------------
-- MiliUIMinimapButton：套組插件的小地圖按鈕（純手刻零依賴，不走 LibDBIcon）
--
-- 套組五支插件原本各抄一份「31×31 的 Button、暴雪圓框、沿小地圖邊緣拖曳、位置存角度」，
-- 而「點了沒反應」的修法（不用 RegisterForDrag、自己量位移＋最短按住時間）與「被收納袋收走之後
-- 不能再往小地圖邊緣 SetPoint」這兩條規則每一份都得各補一次。這裡是唯一 source。
--
-- 這是 vendor 複製：每支插件帶一份（`<插件>/Libs/MiliUIMinimapButton.lua`），掛在自己的
-- `ns.MiliUIMinimapButton` 上，不寫任何全域（按鈕本身要有全域名，那是收納袋的設定鍵）。
-- 唯一 source 在 MiliUI/Libs/MiliUIMinimapButton/，改完跑 `python3 .claude/scripts/sync-widgets.py`。
--
-- 用法：
--   local handle = ns.MiliUIMinimapButton.Create({
--       name  = "MiliUIXX_MinimapButton",            -- 全域名：唯一、結尾 MinimapButton、不以數字結尾
--       icon  = "Interface\\Icons\\…",
--       db    = function() return ns.db.minimap end, -- 存 angle 的表（還沒載入回 nil 就先不建）
--       shown = function() return ns.db.minimap.show end,
--       onClick = function(button) if button == "RightButton" then … else … end end,
--       tooltip = function(tt) tt:AddLine(...) end,
--   })
--   handle:Apply()    -- 登入、設定改變、還原預設值都叫這一支：建／擺位置／Show／Hide
--
-- 位置存**角度**而不是座標：小地圖大小／位置被別的插件改過也還在圈上。
--
-- 跟 MiliUI_Minimap 收納袋的契約（Map/Buttons.lua）：按鈕有全域名（當設定鍵）、是 Button、寬 ≥ 18、
-- 圖示在 `.icon`；另外標 `btn.miliuiMinimapButton = true` 讓它不用猜。被收進袋子之後父層不是
-- Minimap：那時候**不拖、也不重新定位**（SetPoint 回小地圖邊緣等於把它從袋子裡拽出來，格子留一個洞）。
-- 袋子裡拖曳排序時，袋子會把正在拖的那顆 **Disable** 到放開後一下下：停用的按鈕不算點擊
-- （這支自己判點擊，所以要自己守這一條，見 Build 裡「點擊」那段）。
--
-- 順手登記一筆 LibDataBroker 的 launcher（RegisterBroker）：按鈕本身照舊手刻，但資訊列類的顯示器、
-- 主設定視窗右緣的圖示欄、別的整合包的啟動器清單都是列 LDB 物件，登記了它們才看得到我們。
-- **不內嵌函式庫**：場上有別人帶了 LibStub＋LibDataBroker-1.1 才登記，沒有就什麼都不做。
-- 也**不登記 LibDBIcon**——那會在小地圖上多長一顆重複的按鈕。
------------------------------------------------------------
local addonName, ns = ...

local M = {}
ns.MiliUIMinimapButton = M
M.VERSION = 3

local type, pcall, tonumber = type, pcall, tonumber
local rad, deg, cos, sin, atan2, abs = math.rad, math.deg, math.cos, math.sin, math.atan2 or math.atan, math.abs

M.SIZE = 31
M.RADIUS_PAD = 5          -- 圈外多少
M.DRAG_THRESHOLD = 12     -- 位移超過幾 px 才算拖曳（GetCursorPosition 的單位）
M.DRAG_DELAY = 0.12       -- 按住幾秒之後才算拖曳
M.UP_GRACE = 0.2          -- 按下那一顆看到鍵已放開之後，OnMouseUp 最晚還會晚到這麼久（見 IsClick）
M.DEFAULT_ANGLE = 215

local BORDER = "Interface\\Minimap\\MiniMap-TrackingBorder"
local PORTRAIT_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

------------------------------------------------------------
-- 純函式（離線可測）
------------------------------------------------------------
-- 角度（度）＋小地圖寬 → 相對小地圖中心的偏移
function M.OffsetFor(angle, minimapWidth)
    local a = rad(tonumber(angle) or M.DEFAULT_ANGLE)
    local radius = (tonumber(minimapWidth) or 0) / 2 + M.RADIUS_PAD
    return radius * cos(a), radius * sin(a)
end

-- 游標（已除以縮放）相對小地圖中心 → 角度（度）
function M.AngleFor(px, py, mx, my)
    return deg(atan2(py - my, px - mx))
end

-- 位移與按住時間是否已經算拖曳
function M.IsDrag(dx, dy, held)
    local moved = abs(dx) > M.DRAG_THRESHOLD or abs(dy) > M.DRAG_THRESHOLD
    return moved and held >= M.DRAG_DELAY
end

-- 這一下 OnMouseUp 算不算「點了這一顆」（暴雪 OnClick 的規矩，見 Build 裡「點擊」那段）
--   pressed       這一顆收到 OnMouseDown 時是哪個鍵（nil＝根本不是在這顆按下的）
--   button        OnMouseUp 的鍵
--   sinceRelease  這一顆自己看到鍵放開到現在幾秒（nil＝還沒看到）
--   enabled       按鈕有沒有被停用
--   over          游標還在不在按鈕上
function M.IsClick(pressed, button, sinceRelease, enabled, over)
    if not enabled or not over then return false end
    if pressed == nil or pressed ~= button then return false end
    return sinceRelease == nil or sinceRelease <= M.UP_GRACE
end

------------------------------------------------------------
-- handle
------------------------------------------------------------
local Handle = {}
Handle.__index = Handle

function Handle:Button()
    return self.btn
end

-- 還掛在小地圖上（沒被收納袋收走）
function Handle:OnMinimap()
    return self.btn ~= nil and self.btn:GetParent() == Minimap
end

local function DB(self)
    local fn = self.opts.db
    if type(fn) == "function" then return fn() end
    return fn
end

function Handle:Angle()
    local db = DB(self)
    local key = self.opts.angleKey or "angle"
    local v = db and tonumber(db[key])
    return v or self.opts.defaultAngle or M.DEFAULT_ANGLE
end

function Handle:SetAngle(angle)
    local db = DB(self)
    if not db then return end
    db[self.opts.angleKey or "angle"] = angle
end

function Handle:UpdatePosition()
    if not self:OnMinimap() then return end
    local btn = self.btn
    local x, y = M.OffsetFor(self:Angle(), Minimap:GetWidth())
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

-- 頭像模式：SetPortraitTexture 由 C 端解單位，對 player 不受 12.1 受限身分影響；
-- 登入當下頭像資源可能還沒串流完 → 拿不到就先用圖示，等 PORTRAITS_UPDATED 再補
function Handle:RefreshIcon()
    local btn = self.btn
    if not (btn and btn.portrait) then return end
    btn.portrait:SetTexture(nil)
    local ok = pcall(SetPortraitTexture, btn.portrait, self.opts.portrait)
    local has = ok and btn.portrait:GetTexture() ~= nil
    btn.portrait:SetShown(has)
    btn.icon:SetShown(not has)
end

local function Log(self, ...)
    local fn = self.opts.log
    if fn then fn(...) end
end

local function Build(self)
    if self.btn or not Minimap then return end
    local opts = self.opts

    local btn = CreateFrame("Button", opts.name, Minimap)
    self.btn = btn
    btn.miliuiMinimapButton = true       -- 收納袋（MiliUI_Minimap）認這個記號
    btn.miliuiHandle = self
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:SetSize(M.SIZE, M.SIZE)
    -- 不用 RegisterForDrag：WoW 只要按下時滑鼠微移就判定成拖曳、把 OnClick 吃掉，
    -- 快速點／觸控板常「點了沒反應」。改成自己量距離＋最短按住時間，點擊統一在 OnMouseUp 判斷
    btn:RegisterForClicks()

    local icon = btn:CreateTexture(nil, "BACKGROUND")
    btn.icon = icon                       -- 收納袋照 .icon 找圖
    icon:SetTexture(opts.icon)
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 0, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    if opts.portrait then
        -- 主要圖示：單位的 2D 頭像，圓形裁切填滿圓環；icon 退成拿不到頭像時的退路
        local portrait = btn:CreateTexture(nil, "BACKGROUND")
        portrait:SetSize(21, 21)
        portrait:SetPoint("CENTER", 0, 1)
        portrait:SetMask(PORTRAIT_MASK)
        portrait:Hide()
        btn.portrait = portrait
    end

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetTexture(BORDER)
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    btn.border = border

    -- ── 點擊：自己判，所以暴雪 OnClick 的規矩要自己守 ──
    -- RegisterForClicks() 清空之後，「點一下」只剩 OnMouseUp 這個訊號；但 OnMouseUp 的意思只是
    -- 「有一顆滑鼠鍵在我身上放開了」，不是「我被點了」。暴雪的 OnClick 另外還要：
    --   ① 按鈕沒被停用 —— 停用的 Button 照樣收得到 OnMouseDown／OnMouseUp，只有 OnClick 不送
    --   ② 按下也是在這一顆、同一個鍵 —— 在別處按下、拖過來放在這顆上，這顆一樣收到 OnMouseUp
    --   ③ 放開時游標還在這一顆上
    -- 2026-12-14 實機：少了這三條，小地圖收納袋拖曳排序時，袋子已經把拖的那顆停用了，放開照樣
    -- 跳出我們的視窗（別家插件走 OnClick 的就不會）；別顆放到我們的按鈕上也會被當成點了它。
    -- 判定在 M.IsClick。按下的記錄要會過期（②）：按下後游標移出、在外面放開時，這顆收不到
    -- OnMouseUp，記錄不清掉的話，下次別顆拖過來放上來就對上了 —— 所以按著的期間一律掛 OnUpdate
    -- 自己看鍵放開了沒，記下時間；OnMouseUp 晚到 UP_GRACE 秒以內才認。
    btn:SetScript("OnMouseDown", function(b, button)
        Log(self, "minimap DOWN button=%s", tostring(button))
        b.dragging = false
        b.pressed, b.releasedAt = button, nil
        -- 沿小地圖邊緣拖：只有左鍵、只有還掛在小地圖上的時候（收進袋子的由袋子管）
        local ring = button == "LeftButton" and self:OnMinimap()
        local sx, sy = GetCursorPosition()
        local downAt = GetTime()
        b:SetScript("OnUpdate", function()
            -- 游標移出按鈕才放開時 OnMouseUp 不一定進得來 —— 自己看鍵放開了沒。
            -- ⚠ dragging、pressed **不在這裡清**：OnMouseUp 可能在這之後才到（同一幀或下一幀），
            --   還要靠它們分辨「拖完」「點一下」「別處按下的」；下一次 OnMouseDown 會重設
            if not IsMouseButtonDown(button) then
                b:SetScript("OnUpdate", nil)
                b.releasedAt = GetTime()
                return
            end
            if not ring then return end
            local px, py = GetCursorPosition()
            if not b.dragging then
                if not M.IsDrag(px - sx, py - sy, GetTime() - downAt) then return end
                b.dragging = true
                Log(self, "minimap 進入拖曳 dx=%.0f dy=%.0f", abs(px - sx), abs(py - sy))
                if GameTooltip:IsOwned(b) then GameTooltip:Hide() end
            end
            local mx, my = Minimap:GetCenter()
            local scale = Minimap:GetEffectiveScale()
            self:SetAngle(M.AngleFor(px / scale, py / scale, mx, my))
            self:UpdatePosition()
        end)
    end)

    btn:SetScript("OnMouseUp", function(b, button)
        b:SetScript("OnUpdate", nil)
        local wasDragging, pressed, releasedAt = b.dragging, b.pressed, b.releasedAt
        b.dragging, b.pressed, b.releasedAt = false, nil, nil
        Log(self, "minimap UP button=%s dragging=%s pressed=%s", tostring(button), tostring(wasDragging), tostring(pressed))
        if wasDragging then return end
        local since = releasedAt and (GetTime() - releasedAt) or nil
        if not M.IsClick(pressed, button, since, b:IsEnabled(), b:IsMouseOver()) then return end
        if opts.onClick then opts.onClick(button, b) end
    end)

    -- 按著的時候被藏起來（收納袋被收掉）：OnUpdate 跟著停，按下的記錄就沒人過期了 —— 直接作廢
    btn:SetScript("OnHide", function(b)
        b:SetScript("OnUpdate", nil)
        b.dragging, b.pressed, b.releasedAt = false, nil, nil
    end)

    btn:SetScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_LEFT")
        if opts.tooltip then opts.tooltip(GameTooltip, self:OnMinimap()) end
        GameTooltip:Show()
    end)
    -- 游標移出按鈕才放開時，OnMouseUp 不會進來 → 清掉拖曳狀態，避免卡住
    btn:SetScript("OnLeave", function(b)
        if GameTooltip:IsOwned(b) then GameTooltip:Hide() end
        if not IsMouseButtonDown("LeftButton") then
            b:SetScript("OnUpdate", nil)
            b.dragging = false
        end
    end)

    if opts.portrait then
        -- 頭像資源串流完成／換裝變形／換角色進場都重抓一次。
        -- ⚠ UNIT_PORTRAIT_UPDATE 一定要綁單位：掛全域等於團隊裡每個單位的每一次都進 Lua
        local ev = CreateFrame("Frame")
        ev:RegisterEvent("PORTRAITS_UPDATED")
        ev:RegisterEvent("PLAYER_ENTERING_WORLD")
        if ev.RegisterUnitEvent then
            ev:RegisterUnitEvent("UNIT_PORTRAIT_UPDATE", opts.portrait)
        end
        ev:SetScript("OnEvent", function() self:RefreshIcon() end)
        self.events = ev
    end

    self:UpdatePosition()
    self:RefreshIcon()
end

-- LibDataBroker launcher：場上有函式庫才登記，登記成功一次就不再試。
-- 物件名用按鈕的全域名（唯一）；label 預設是所屬插件的 TOC 標題（剝色碼與「[標籤]」）。
-- 小地圖按鈕被玩家關掉（shown 回 false）也照樣登記：launcher 是另一個入口，不跟著按鈕藏。
local function BrokerLabel(opts)
    if type(opts.label) == "string" then return opts.label end
    local title = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Title")
    if type(title) ~= "string" or title == "" then return addonName end
    title = title:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s*%[.-%]%s*", "")
    return title ~= "" and title or addonName
end

local function RegisterBroker(self)
    if self.broker ~= nil then return end
    local stub = _G.LibStub
    if type(stub) ~= "table" and type(stub) ~= "function" then return end
    local okLib, ldb = pcall(stub, "LibDataBroker-1.1", true)
    if not okLib or type(ldb) ~= "table" or type(ldb.NewDataObject) ~= "function" then return end
    local opts = self.opts
    local label = BrokerLabel(opts)
    local ok, obj = pcall(ldb.NewDataObject, ldb, opts.name, {
        type  = "launcher",
        icon  = opts.icon,
        label = label,
        text  = label,
        miliuiMinimapButton = true,
        OnClick = function(frame, button)
            if opts.onClick then opts.onClick(button, frame) end
        end,
        OnTooltipShow = function(tt)
            if opts.tooltip then opts.tooltip(tt, false) else tt:AddLine(label) end
        end,
    })
    -- 同名已存在時 NewDataObject 回 nil：記 false，別每次 Apply 都重試
    self.broker = (ok and obj) or false
end

-- 登入、設定改變、還原預設值都走這一支：該顯示就（建、）擺位置、Show；不該就 Hide
function Handle:Apply()
    local opts = self.opts
    RegisterBroker(self)
    local show = true
    if opts.shown then show = opts.shown() and true or false end
    if show then
        if not DB(self) then return end        -- 存檔還沒就位就先不建
        Build(self)
        if self.btn then
            self:UpdatePosition()
            self.btn:Show()
        end
    elseif self.btn then
        self.btn:Hide()
    end
end

function Handle:IsShown()
    return self.btn ~= nil and self.btn:IsShown()
end

------------------------------------------------------------
-- Create(opts) → handle（不立刻建按鈕，Apply 才建）
--
-- opts：
--   name          全域名（必填）：唯一、結尾 MinimapButton、不以數字結尾（收納袋的判定）
--   icon          圖示路徑／fileID
--   portrait      選用：單位 token（"player"），顯示 2D 頭像，拿不到退回 icon
--   db            function() → 存角度的表，或直接給表；回 nil 時 Apply 不建
--   angleKey      預設 "angle"；defaultAngle 預設 215
--   shown         function() → 要不要顯示（預設永遠顯示）
--   onClick       function(button, btn)  點一下沒拖
--   tooltip       function(GameTooltip, onMinimap)  在 SetOwner 之後、Show 之前加行
--                 （LDB 顯示器來要提示時 onMinimap 是 false，別加「拖曳移動」那種行）
--   label         選用：LDB launcher 的顯示名，預設是所屬插件的 TOC 標題
--   log           function(fmt, ...)  除錯記錄
------------------------------------------------------------
function M.Create(opts)
    if type(opts) ~= "table" or type(opts.name) ~= "string" then return nil end
    return setmetatable({ opts = opts }, Handle)
end

return M
