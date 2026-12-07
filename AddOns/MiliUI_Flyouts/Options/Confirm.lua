------------------------------------------------------------
-- 自己的確認框與單行輸入框（決策 D10：不用 StaticPopup）
--
-- 為什麼不用 StaticPopup：插件的彈窗開著時，暴雪任何呼叫 StaticPopup_Hide 的程式都會被染成我們
-- （.claude/notes/wow-staticpopup-addon-show-taint.md）；共用層的 W.CreateConfirmPopup 蓋整片滑鼠遮罩、
-- 只蓋在某個 parent 上，不適合從宿主右鍵、聊天指令這些「視窗外」的地方叫。所以自己一扇：
--   * 皮照設定視窗（W.CreateFrame 的預設底與 1px 邊、共用層按鈕、字型物件）
--   * 同時只有一扇：開新的＝舊的當成取消（呼叫它的 onCancel），不會有兩個問題疊在一起等回答
--   * Enter＝確定、ESC＝取消。純確認框也收得到：放一顆看不見的輸入框拿焦點（輸入框的焦點只在對話框開著時
--     擋鍵盤，關掉就還——不開框的鍵盤擷取，.claude/notes/wow-keyboard-capture-blocks-bindings.md）
--   * 掛 UIParent、FULLSCREEN_DIALOG：設定視窗是 toplevel，掛在它底下會被扁平化壓在同一層
--     （.claude/notes/wow-toplevel-flattens-child-strata.md）
--
-- 公開函式
--   Confirm.Show(spec)    spec = {
--       text,                     主句（白字，自動換行）
--       note?,                    補充（灰字）；warn?＝紅字警告（例：開了以後宿主的鍵就不能關選單）
--       accept?, cancel?,         按鈕字（預設「確定」「取消」）
--       danger?,                  確定鈕用紅色（刪除、清空這類破壞性動作）
--       input? = { text?, max?, validate?(value) → 錯誤句|nil },   有就是單行輸入框
--       onAccept(value?), onCancel?()
--   }
--   Confirm.Accept() / Confirm.Cancel()   目前那一扇（按鈕、Enter、ESC 都走這兩支）
--   Confirm.current                         目前開著的 spec（nil＝沒有）
--   Confirm.Build()                         建框（第一次 Show 才叫；離線測試換成假的）
------------------------------------------------------------
local _, ns = ...

local Confirm = {}
ns.Confirm = Confirm

local L = ns.L
local WIDTH = 380
local ui

Confirm.current = nil

local function Hide()
    if ui then
        ui.closing = true
        ui:Hide()
        ui.closing = false
    end
end

function Confirm.Cancel()
    local spec = Confirm.current
    if not spec then return end
    Confirm.current = nil
    Hide()
    if spec.onCancel then xpcall(spec.onCancel, ns.ReportError) end
end

function Confirm.Accept()
    local spec = Confirm.current
    if not spec then return end
    local value
    if spec.input then
        value = ui and ui.input:GetText() or spec.input.text
        value = value and value:match("^%s*(.-)%s*$") or ""
        local err = spec.input.validate and spec.input.validate(value)
        if err then
            if ui then ui.error:SetText(err); ui.error:Show(); ui:Layout() end
            return
        end
    end
    Confirm.current = nil
    Hide()
    if spec.onAccept then xpcall(spec.onAccept, ns.ReportError, value) end
end

------------------------------------------------------------
-- 框（第一次才建）
------------------------------------------------------------
function Confirm.Build()
    local W = ns.W
    local f = W.CreateFrame("MiliUIFlyouts_Confirm", UIParent, WIDTH, 120)
    f:Hide()
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetFrameLevel(200)
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetBackdropBorderColor(W.Accent(0.8))

    local text = f:CreateFontString(nil, "OVERLAY")
    text:SetFontObject(W.fontNormal)
    text:SetPoint("TOPLEFT", 16, -16)
    text:SetWidth(WIDTH - 32)
    text:SetJustifyH("LEFT")
    text:SetSpacing(3)
    f.text = text

    local note = f:CreateFontString(nil, "OVERLAY")
    note:SetFontObject(W.fontSmall)
    note:SetWidth(WIDTH - 32)
    note:SetJustifyH("LEFT")
    note:SetSpacing(2)
    f.note = note

    local input = W.CreateEditBox(f, WIDTH - 32, 24)
    input:SetScript("OnEnterPressed", function() Confirm.Accept() end)
    input:SetScript("OnEscapePressed", function() Confirm.Cancel() end)
    input:SetScript("OnTextChanged", function() if f.error:IsShown() then f.error:Hide(); f:Layout() end end)
    f.input = input

    local errorText = f:CreateFontString(nil, "OVERLAY")
    errorText:SetFontObject(W.fontSmall)
    errorText:SetTextColor(1, 0.35, 0.35)
    errorText:SetWidth(WIDTH - 32)
    errorText:SetJustifyH("LEFT")
    f.error = errorText

    -- 純確認框的鍵盤：看不見的輸入框拿焦點收 Enter／ESC
    local catcher = CreateFrame("EditBox", nil, f)
    catcher:SetSize(1, 1)
    catcher:SetPoint("TOPLEFT")
    catcher:SetAlpha(0)
    catcher:SetAutoFocus(false)
    catcher:SetScript("OnEnterPressed", function() Confirm.Accept() end)
    catcher:SetScript("OnEscapePressed", function() Confirm.Cancel() end)
    catcher:SetScript("OnChar", function(self) self:SetText("") end)
    f.catcher = catcher
    -- 焦點被點走（點到世界）之後 ESC 也要關得掉：登記成 ESC 關的視窗（OnHide 已經當成取消處理，審查 外觀 二-13）
    if type(UISpecialFrames) == "table" and f:GetName() then table.insert(UISpecialFrames, f:GetName()) end

    local ok = W.CreateButton(f, "", "primary", 110, 24)
    ok:SetScript("OnClick", function() Confirm.Accept() end)
    f.ok = ok
    local cancel = W.CreateButton(f, "", "normal", 110, 24)
    cancel:SetScript("OnClick", function() Confirm.Cancel() end)
    cancel:SetPoint("BOTTOMRIGHT", -16, 14)
    ok:SetPoint("RIGHT", cancel, "LEFT", -8, 0)
    f.cancel = cancel

    -- 被別的東西收掉（ESC 的 UISpecialFrames 以外的路、換面板）＝取消
    f:SetScript("OnHide", function(self)
        self.input:ClearFocus()
        self.catcher:ClearFocus()
        if not self.closing and Confirm.current then Confirm.Cancel() end
    end)

    function f:Layout()
        local y = 16 + self.text:GetStringHeight() + 10
        if self.note:IsShown() then
            self.note:ClearAllPoints()
            self.note:SetPoint("TOPLEFT", 16, -y)
            y = y + self.note:GetStringHeight() + 10
        end
        if self.input:IsShown() then
            self.input:ClearAllPoints()
            self.input:SetPoint("TOPLEFT", 16, -y)
            y = y + 24 + 6
        end
        if self.error:IsShown() then
            self.error:ClearAllPoints()
            self.error:SetPoint("TOPLEFT", 16, -y)
            y = y + self.error:GetStringHeight() + 6
        end
        self:SetHeight(math.floor(y + 24 + 14 + 10 + 0.5))
    end
    return f
end

local function Anchor(f)
    f:ClearAllPoints()
    local panel = ns.Options and ns.Options.panel
    if panel and panel:IsShown() then
        f:SetPoint("CENTER", panel, "CENTER", 0, 40)
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
    end
end

function Confirm.Show(spec)
    if Confirm.current then
        -- 同時只一扇：舊的當成取消
        Confirm.Cancel()
    end
    Confirm.current = spec
    if not ui then ui = Confirm.Build() end
    if not ui.text then return end           -- 離線測試的假框
    local W = ns.W
    ui.text:SetText(spec.text or "")
    local note = spec.warn and ("|cffff5555" .. spec.warn .. "|r") or spec.note
    if spec.warn and spec.note then note = spec.note .. "\n|cffff5555" .. spec.warn .. "|r" end
    ui.note:SetText(note or "")
    ui.note:SetShown(note ~= nil)
    ui.error:Hide()
    ui.ok:SetText(spec.accept or L["Okay"])
    ui.cancel:SetText(spec.cancel or L["Cancel"])
    W.FitButton(ui.ok, 110, 24)
    W.FitButton(ui.cancel, 110, 24)
    W.SetButtonVariant(ui.ok, spec.danger and "red" or "primary")
    if spec.input then
        ui.input:SetMaxLetters(spec.input.max or 0)
        ui.input:SetText(spec.input.text or "")
        ui.input:Show()
    else
        ui.input:Hide()
    end
    ui:Layout()
    Anchor(ui)
    ui:Show()
    ui:Raise()
    if spec.input then
        ui.input:SetFocus()
        ui.input:HighlightText()
    else
        ui.catcher:SetFocus()
    end
end

-- 進戰鬥不必收：確認框本身不是保護框，按下去的動作各自有戰鬥閘（會印「戰鬥中無法變更設定」）
