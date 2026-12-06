------------------------------------------------------------
-- 光環時間文字／堆疊層數樣式
--
-- 調整暴雪增益／減益圖示的時間文字與層數文字的字型、大小、描邊與位置，
-- **不修改文字內容**。
--
-- 策略：hook 每個 FontString 的 SetPoint / SetFontObject / SetText。
-- 暴雪每次重設時 hook 立刻覆寫回我們的樣式，零延遲零抖動——比起用 OnUpdate
-- 每幀去校正，這樣既不會抖也幾乎沒有成本（只有暴雪真的動它時才跑）。
------------------------------------------------------------
local _, ns = ...

local Media = ns.Media

ns.AuraStyle = {}
local AuraStyle = ns.AuraStyle

-- ns.db.duration / ns.db.count。hook 是熱路徑，抓成 upvalue 少兩層查表。
-- ⚠ DB.ResetAll 只覆寫這兩張表的內容、不換表，就是為了這裡。
local DUR, CNT

-- 層數字型的世代號：設定每套用一次就 +1。層數文字的 SetText 掛勾每次光環更新都會跑，
-- SetFont 會讓文字重新排版，所以只在這顆的字型落後（新按鈕、設定剛改過）時才重設；
-- 位置照舊每次都校正。
local countGen = 1

------------------------------------------------------------
-- 字型
------------------------------------------------------------
-- 安全套用字型：路徑失效（例：LSM 字型被移除）時退回在地化預設字型，
-- 不然 SetFont 失敗會讓那行文字整個消失
local function SetFontSafe(fs, path, size, flags)
    if not path or path == "" then return false end
    if fs:SetFont(path, size, flags) then return true end
    return fs:SetFont(Media.DEFAULT_FONT, size, flags)
end

-- 我們自己的狀態一律放弱鍵表，不寫在暴雪的光環按鈕／FontString 上
-- （暴雪框上多一個插件寫的欄位就多一個污染來源）。弱鍵：按鈕被回收時 entry 自動消失
local origFontOf  = setmetatable({}, { __mode = "k" })   -- FontString → { GetFont() }
local fontApplied = setmetatable({}, { __mode = "k" })   -- FontString → 我們套過字型了
local countGenOf  = setmetatable({}, { __mode = "k" })   -- 層數 FontString → 套用時的世代
local overlayOf   = setmetatable({}, { __mode = "k" })   -- 按鈕 → 墊高文字用的空框

-- 記下暴雪原本的字型。選「沿用暴雪字型」時要拿它當來源，停用時要拿它還原。
local function RememberOrigFont(fs)
    local orig = origFontOf[fs]
    if not orig then
        orig = { fs:GetFont() }
        origFontOf[fs] = orig
    end
    return orig
end

-- 時間文字的字型路徑：沒選自訂字型就沿用暴雪的。
--
-- ⚠ 「暴雪的」要讀**當下**那支，不能用第一次掛勾時記下來的那份：暴雪會依剩餘時間
--   在兩個字型物件之間切換（樣板繼承的那支只是起點，跑起來會被換掉），釘在起點
--   等於把字臉鎖成另一支字型 —— 症狀是「更新完字型變了」。
--   記下來的那份只有一個用途：停用時還原。
local function DurationFontPath(dur)
    local custom = Media.OptionalFont(DUR.font)
    if custom then return custom end
    return (dur:GetFont()) or Media.DEFAULT_FONT
end

-- 層數文字的字型路徑：沒選自訂字型就沿用暴雪的。
--
-- ⚠ 這裡跟時間文字不一樣，**不能**讀當下的 GetFont()：層數的字型是樣板
--   （NumberFontNormal）給的，暴雪跑起來不會再 SetFontObject 一次 ⇒ 我們自己套過
--   之後 GetFont() 回的就是我們套進去的那支。拿它當「暴雪的」，玩家把字型選回
--   「沿用暴雪字型」時就換不回來了。記在 origFontOf 的那份才是原字型。
local function CountFontPath(cnt)
    local custom = Media.OptionalFont(CNT.font)
    if custom then return custom end
    return RememberOrigFont(cnt)[1] or Media.DEFAULT_FONT
end

-- 套用層數的字型、大小與描邊
local function ApplyCountFont(cnt)
    SetFontSafe(cnt, CountFontPath(cnt), CNT.fontSize, Media.Outline(CNT.outline))
    fontApplied[cnt] = true
    countGenOf[cnt] = countGen
    if Media.Outline(CNT.outline) ~= "" then
        cnt:SetShadowOffset(1, -1)
        cnt:SetShadowColor(0, 0, 0, 0.6)
    else
        cnt:SetShadowOffset(0, 0)
    end
end

-- 還原成記下來的暴雪原字型
local function RestoreOrigFont(fs)
    if not fontApplied[fs] then return end
    local orig = origFontOf[fs]
    if orig and orig[1] then
        fs:SetFont(orig[1], orig[2] or 14, orig[3] or "")
    end
    fontApplied[fs] = false
end

------------------------------------------------------------
-- 每個 FontString 的 reactive hook
------------------------------------------------------------
-- Weak keys：暴雪回收按鈕時 FontString 被 GC，這裡的 entry 自動消失
local hookedDurations = setmetatable({}, { __mode = "k" })
local hookedCounts    = setmetatable({}, { __mode = "k" })

-- 遞歸防護（WoW 單執行緒，單一 flag 即可）
local overriding = false

-- 文字要壓在圖示上方，但 FontString 的繪製層改不贏子框——所以掛一個 level 更高的
-- 空框當家（見 .claude/notes 的「frame 與貼圖的疊層」）
local function EnsureOverlay(btn)
    local ov = overlayOf[btn]
    if ov then return ov end
    ov = CreateFrame("Frame", nil, btn)
    ov:SetAllPoints(btn)
    ov:SetFrameLevel(btn:GetFrameLevel() + 5)
    overlayOf[btn] = ov
    return ov
end

-- 新掛上的按鈕要立刻套一次，定義在下面
local ApplyDurationStyle

local function HookDuration(btn)
    if btn.isAuraAnchor then return end
    local dur = btn.Duration
    if not dur or hookedDurations[dur] then return end

    RememberOrigFont(dur)

    -- SetPoint：暴雪每次重設位置時我們立刻覆寫
    hooksecurefunc(dur, "SetPoint", function(self)
        if overriding or not DUR or not DUR.enabled then return end

        overriding = true
        self:SetParent(EnsureOverlay(btn))
        self:ClearAllPoints()
        self:SetPoint("TOP", btn.Icon, "BOTTOM", 0, DUR.yOffset)
        overriding = false
    end)

    -- SetFontObject：暴雪切換字型物件時我們覆寫回自訂字型
    hooksecurefunc(dur, "SetFontObject", function(self)
        if overriding or not DUR or not DUR.enabled then return end

        overriding = true
        -- 這支掛勾在部分語系是每幀每顆光環跑一次：描邊字串只算一次
        local outline = Media.Outline(DUR.outline)
        SetFontSafe(self, DurationFontPath(self), DUR.fontSize, outline)
        fontApplied[self] = true
        if outline ~= "" then
            self:SetShadowOffset(1, -1)
            self:SetShadowColor(0, 0, 0, 0.6)
        else
            self:SetShadowOffset(0, 0)
        end
        overriding = false
    end)

    hookedDurations[dur] = true

    -- ⚠ 不能等暴雪的 SetFontObject 來觸發：它只在部分語系（有定義
    --   SMALLER_AURA_DURATION_FONT_MIN_THRESHOLD 的）每幀呼叫，其他語系的新按鈕
    --   會一直停在樣板字型 —— 症狀是「別人剛刷的增益時間字比設定大，/reload 才好」
    --   （新增益擴大了按鈕池，reload 時的 Apply 掃不到這顆）
    if DUR and DUR.enabled then ApplyDurationStyle(btn) end
end

local function HookCount(btn)
    if btn.isAuraAnchor then return end
    local cnt = btn.Count
    if not cnt or hookedCounts[cnt] then return end

    RememberOrigFont(cnt)

    -- SetPoint 與 SetText 做同一件事（層數變動時位置不能跑掉）——共用 closure
    local function reapply(self)
        if overriding or not CNT or not CNT.enabled then return end

        overriding = true
        local ov = EnsureOverlay(btn)
        if self:GetParent() ~= ov then self:SetParent(ov) end
        self:SetWidth(0)
        self:ClearAllPoints()
        self:SetPoint(CNT.anchor, btn.Icon, CNT.anchor, CNT.x, CNT.y)
        if countGenOf[self] ~= countGen then ApplyCountFont(self) end
        overriding = false
    end

    hooksecurefunc(cnt, "SetPoint", reapply)
    hooksecurefunc(cnt, "SetText",  reapply)

    hooksecurefunc(cnt, "SetFontObject", function(self)
        if overriding or not CNT or not CNT.enabled then return end

        overriding = true
        ApplyCountFont(self)
        overriding = false
    end)

    hookedCounts[cnt] = true
end

------------------------------------------------------------
-- 主動套用 / 還原（給初始化和設定變更用）
------------------------------------------------------------
-- 不看 IsShown：池裡暫時藏著的按鈕下次被拿出來時，暴雪不一定會再 SetFontObject
function ApplyDurationStyle(btn)
    local dur = btn.Duration
    if not dur then return end

    overriding = true

    RememberOrigFont(dur)
    dur:SetParent(EnsureOverlay(btn))
    SetFontSafe(dur, DurationFontPath(dur), DUR.fontSize, Media.Outline(DUR.outline))
    fontApplied[dur] = true

    if Media.Outline(DUR.outline) ~= "" then
        dur:SetShadowOffset(1, -1)
        dur:SetShadowColor(0, 0, 0, 0.6)
    else
        dur:SetShadowOffset(0, 0)
    end

    dur:ClearAllPoints()
    dur:SetPoint("TOP", btn.Icon, "BOTTOM", 0, DUR.yOffset)

    overriding = false
end

local function RestoreDurationStyle(btn)
    local dur = btn.Duration
    if not dur then return end

    overriding = true

    -- 不 re-parent：overlay 與 btn 同區域，直接還原位置和字型即可。
    -- re-parent 回去會讓 WoW 的渲染出問題（踩過）。
    RestoreOrigFont(dur)
    if DEFAULT_AURA_DURATION_FONT then
        dur:SetFontObject(DEFAULT_AURA_DURATION_FONT)
    end

    dur:SetShadowOffset(0, 0)
    dur:SetShadowColor(0, 0, 0, 1)
    dur:ClearAllPoints()
    dur:SetPoint("TOP", btn, "BOTTOM", 0, -2)

    overriding = false
end

local function ApplyCountStyle(btn)
    local cnt = btn.Count
    if not cnt or not cnt:IsShown() then return end

    overriding = true
    RememberOrigFont(cnt)
    cnt:SetParent(EnsureOverlay(btn))
    cnt:SetWidth(0)
    cnt:ClearAllPoints()
    cnt:SetPoint(CNT.anchor, btn.Icon, CNT.anchor, CNT.x, CNT.y)
    ApplyCountFont(cnt)
    overriding = false
end

local function RestoreCountStyle(btn)
    local cnt = btn.Count
    if not cnt then return end

    overriding = true
    -- 同樣不 re-parent
    cnt:SetWidth(0)
    cnt:ClearAllPoints()
    cnt:SetPoint("BOTTOMRIGHT", btn.Icon, "BOTTOMRIGHT", -2, 2)
    cnt:SetShadowOffset(0, 0)
    cnt:SetShadowColor(0, 0, 0, 1)
    RestoreOrigFont(cnt)
    overriding = false
end

-- { 容器, 是不是減益 }。外觀樣式那邊要分增益／減益兩個群組，所以這裡要把來源帶出去。
local function Containers()
    return { { BuffFrame, false }, { DebuffFrame, true } }
end

local function ForEachAuraButton(func)
    for _, entry in ipairs(Containers()) do
        local container, isDebuff = entry[1], entry[2]
        if container and container.AuraContainer then
            for _, btn in ipairs({ container.AuraContainer:GetChildren() }) do
                if btn.Icon and not btn.isAuraAnchor then
                    func(btn, isDebuff)
                end
            end
        end
    end
end

------------------------------------------------------------
-- 安裝 hooks
------------------------------------------------------------
local function InstallHooks()
    -- 先掛 UpdateGridLayout 攔截未來新建的按鈕
    for _, entry in ipairs(Containers()) do
        local container, isDebuff = entry[1], entry[2]
        if container and container.AuraContainer then
            hooksecurefunc(container.AuraContainer, "UpdateGridLayout", function(self, auras)
                if not auras then return end
                for _, aura in ipairs(auras) do
                    -- ⚠ 這份清單不是只有光環按鈕：整併圖示（開了「合併增益」時會被排在
                    --   第一個）與私人光環的錨點也在裡面，兩者的父層都不是容器本身。
                    --   整併圖示帶自訂的 TexCoord，被我們當成光環處理會畫錯。
                    --   只認容器自己的孩子，日後暴雪再塞別的東西進來也不會中招。
                    if aura and aura.Icon and not aura.isAuraAnchor and aura:GetParent() == self then
                        if aura.Duration then HookDuration(aura) end
                        if aura.Count    then HookCount(aura) end
                    end
                end
            end)
        end
    end

    -- 現有按鈕：掛 hook ＋ 立刻套用（單次迭代）
    -- 停用時什麼都不做：這時候還沒動過任何東西，跑 Restore 反而是拿我們猜的
    -- 「暴雪預設」去蓋掉暴雪真正的預設。
    ForEachAuraButton(function(btn)
        if btn.Duration then
            HookDuration(btn)
            if DUR.enabled then ApplyDurationStyle(btn) end
        end
        if btn.Count then
            HookCount(btn)
            if CNT.enabled then ApplyCountStyle(btn) end
        end
    end)
end

------------------------------------------------------------
-- 對外：設定改完一律叫這支（設定頁的 ctx.apply 就是它）
------------------------------------------------------------
function AuraStyle.Apply()
    if not DUR then return end
    countGen = countGen + 1
    ForEachAuraButton(function(btn)
        if DUR.enabled then ApplyDurationStyle(btn) else RestoreDurationStyle(btn) end
        if CNT.enabled then ApplyCountStyle(btn) else RestoreCountStyle(btn) end
    end)
end

------------------------------------------------------------
-- 啟動
-- Init（PLAYER_LOGIN）：接上設定
-- PLAYER_ENTERING_WORLD：暴雪的 BuffFrame 完成首輪佈局之後才掛 hook
------------------------------------------------------------
ns.RegisterCallback("Init", "auraStyle", function()
    DUR, CNT = ns.db.duration, ns.db.count

    local loader = CreateFrame("Frame")
    loader:RegisterEvent("PLAYER_ENTERING_WORLD")
    loader:SetScript("OnEvent", function(self)
        self:UnregisterEvent("PLAYER_ENTERING_WORLD")
        InstallHooks()
    end)
end)
