------------------------------------------------------------
-- /muf 的除錯與量測輸出（debug／secret／bench／maxhp），從 Api.lua 搬出來。
-- 入口掛在 ns.Debug，由 Api.lua 的斜線指令呼叫；TOC 排在 Api.lua 前面。
-- 只在玩家打指令時才跑，不參與任何繪製路徑。
------------------------------------------------------------
local _, ns = ...

------------------------------------------------------------
-- /muf debug：把「被隔離吃掉的錯誤」與各元件現況印出來
------------------------------------------------------------
local function SafeStr(v)
    if v == nil then return "nil" end
    if ns.IsSecret(v) then return "<secret " .. type(v) .. ">" end
    return tostring(v)
end

-- 整扇可以用左鍵拖著走（除錯用的小視窗共用）。拖過就記 userMoved，之後不再自動擺位置
local function MakeMovable(f)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self.userMoved = true
    end)
end

------------------------------------------------------------
-- 秘密值讀出板
--
-- 秘密數字**印不出來**（tostring 只會得到 <secret number>），但 SetFormattedText
-- 是 C 端函式、吃得下秘密值 —— 也就是說「畫在螢幕上」是合法的，只有「讀進 Lua」不行。
-- 疊加層爆條這類問題只能靠這個看實際數字。
------------------------------------------------------------
local READOUT_LINES = 22

local function ShowSecretReadout()
    local pf = ns.frames.player
    if not (pf and pf.hpCalc and UnitGetDetailedHealPrediction) then
        print("|cff4DD2FF[米利頭像]|r 沒有玩家框或計算器，讀不了")
        return
    end

    local f = ns.secretReadout
    if not f then
        f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 160)
        f:SetSize(460, 16 + READOUT_LINES * 19)
        f:SetFrameStrata("DIALOG")
        f:SetBackdrop({ bgFile = ns.Media.WHITE8X8, edgeFile = ns.Media.WHITE8X8, edgeSize = ns.P.Pixel(1) })
        ns.Media.NoSnapBackdrop(f)
        f:SetBackdropColor(0, 0, 0, 0.9)
        f:SetBackdropBorderColor(0.3, 0.8, 1, 1)
        -- 可以拖開、右上角關掉（以前是 30 秒後自己消失：還在抄數字就不見，想早點收又收不掉）
        MakeMovable(f)
        local close = ns.W.CreateButton(f, "關閉", "normal", 44, 18)
        close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
        close:SetScript("OnClick", function() f:Hide() end)
        f.lines = {}
        for i = 1, READOUT_LINES do
            local fs = f:CreateFontString(nil, "OVERLAY")
            ns.Media.SetFont(fs, 12, "OUTLINE", ns.db.global.font)
            fs:SetPoint("TOPLEFT", 10, -8 - (i - 1) * 19)
            fs:SetJustifyH("LEFT")
            f.lines[i] = fs
        end
        ns.secretReadout = f
    end

    local lines, n = f.lines, 0      -- 不要叫 L：會遮蔽檔頭的語系表
    local function line(text)
        n = n + 1
        if lines[n] then lines[n]:SetText(text) end
    end
    -- 秘密數字只能交給 C 端格式化，不能自己串字串
    local function put(fmt, v)
        n = n + 1
        local fs = lines[n]
        if not fs then return end
        if not pcall(fs.SetFormattedText, fs, fmt, v) then
            fs:SetText((fmt:gsub("%%d", "?")))
        end
    end

    ------------------------------------------------------------
    -- ⚠⚠ 哪幾對「應該相等」是這張表的重點，標錯會讓人誤判：
    --
    --   血量兩對   **必須相等**。血條目前走計算器，而我們沒設任何 clamp mode
    --              ⇒ 等價。這就是體檢 P1「能不能改走全域 API」的判準。
    --   吸收盾兩行 **本來就不相等**。calc 的是裁切到**缺少的血量**（maxHP − curHP）
    --              之後的量，滿血時是 0；全域的是未裁切總量 —— Health.lua 正是因為
    --              這個差異才餵全域那顆。
    --   治療吸收   **也不該拿來比**。calc 版在 12.1 回垃圾（無 debuff 卻填滿條），
    --              所以我們走全域。留在這裡只是為了看它到底回什麼。
    ------------------------------------------------------------
    local function block(unit, ufr)
        local c = ufr and ufr.hpCalc
        if not c then line("   |cff888888（沒有框或計算器）|r"); return end
        UnitGetDetailedHealPrediction(unit, "player", c)
        put("  最大血量 calc      = %d", c:GetMaximumHealth())
        put("  最大血量 全域      = %d", UnitHealthMax(unit))
        put("  目前血量 calc      = %d", c:GetCurrentHealth())
        put("  目前血量 全域      = %d", UnitHealth(unit))
        -- ⚠ 第二個回傳是 isClamped（秘密布林），一定要先落地成單一變數
        local dmgAbsorb = c:GetDamageAbsorbs()
        put("  |cff888888吸收盾 calc（裁到缺血量）= %d|r", dmgAbsorb)
        put("  |cff888888吸收盾 全域（未裁切）= %d|r",
            UnitGetTotalAbsorbs and UnitGetTotalAbsorbs(unit) or 0)
        put("  |cff888888治療吸收 calc（不可信）= %d|r", c:GetHealAbsorbs())
        put("  |cff888888治療吸收 全域        = %d|r",
            UnitGetTotalHealAbsorbs and UnitGetTotalHealAbsorbs(unit) or 0)
    end

    for i = 1, READOUT_LINES do if lines[i] then lines[i]:SetText("") end end
    line("|cff4DD2FF秘密值讀出板|r  白字兩兩必須相等（P1 判準）；灰字本來就不相等")
    line("|cff4DD2FF玩家|r")
    block("player", pf)
    line(" ")
    local tf = ns.frames.target
    if UnitExists("target") and tf and tf.hpCalc then
        -- assist 是明文（Cache 消毒過）。計算器對「不可協助」的單位回垃圾是已知的，
        -- 標出來才不會把那個已知問題誤認成 P1 的阻礙
        line(("|cff4DD2FF目標|r（可協助=%s%s）"):format(
            tostring(tf.cache and tf.cache.assist),
            (tf.cache and tf.cache.assist) and "" or "|cffff8800 ← 疊加層數值本來就不可信|r"))
        block("target", tf)
    else
        line("|cff888888目標：沒有目標，或目標框沒生成／沒開血條|r")
    end
    -- 跟 /muf debug 的輸出視窗一起開時靠在它右邊，兩扇不互相蓋住（玩家拖過就不再動它）
    local out = ns.debugWindow
    if not f.userMoved then
        f:ClearAllPoints()
        if out and out:IsShown() then
            f:SetPoint("TOPLEFT", out, "TOPRIGHT", 8, 0)
        else
            f:SetPoint("CENTER", UIParent, "CENTER", 0, 160)
        end
    end
    f:Show()
end
ns.ShowSecretReadout = ShowSecretReadout

------------------------------------------------------------
-- /muf bench：量「該不該為了省成本改寫」的成本
--
-- 體檢的 P1／P3 卡在同一個問題：那條路徑到底貴不貴？沒有數字就只能猜，
-- 而猜錯的代價是「為了奈秒級的差異多開一個分支、多一個要維護的錯誤面」。
--
-- ⚠ `debugprofilestop` 的解析度是**毫秒**，所以一定要跑很多次再除 —— 量單次得到 0。
-- ⚠ 這是**微基準**：量的是單一 API 的呼叫成本，回答得了「A 是不是比 B 貴很多」，
--   回答不了「它佔實際幀時間多少」。後者要開 scriptProfile CVar 看整個插件的 CPU，
--   那是另一件事，別拿這裡的數字去講那個結論。
-- ⚠ 兩邊都包在一層 Lua 函式呼叫裡，所以**絕對值偏高、倍率才是可信的**。
------------------------------------------------------------
local BENCH_N = 5000

local function BenchRun(fn)
    fn()                       -- 暖機：第一次呼叫常含一次性成本
    debugprofilestart()
    for _ = 1, BENCH_N do fn() end
    return debugprofilestop()
end

local function BenchReport(p, nameA, a, nameB, b)
    p(("   %-16s %8.3f ms  %7.4f µs/次"):format(nameA, a, a * 1000 / BENCH_N))
    p(("   %-16s %8.3f ms  %7.4f µs/次"):format(nameB, b, b * 1000 / BENCH_N))
    if b <= 0 then p("   → 分母是 0，量不出倍率（跑更多次再試）"); return end
    local ratio = a / b
    p(("   → 倍率 %.2f×  %s"):format(ratio, ratio < 2
        and "|cff888888低於 2× —— 不值得為它多開一個分支|r"
        or  "|cffffbb00值得考慮|r"))
end

local function Bench()
    local p = print
    if not (debugprofilestart and debugprofilestop) then
        p("|cff4DD2FF[米利頭像]|r 這個客戶端沒有 debugprofilestart／stop，量不了")
        return
    end
    p(("|cff4DD2FF[米利頭像 bench]|r 每項 %d 次；倍率可信、絕對值偏高（見原始碼註解）"):format(BENCH_N))

    ------------------------------------------------------------
    -- P1：血條的兩條路。沒設任何 clamp mode ⇒ 兩者理論上等價
    -- （等不等價用 /muf secret 的讀出板對數字，這裡只量成本）
    ------------------------------------------------------------
    local calc = ns.frames.player and ns.frames.player.hpCalc
    if calc and UnitGetDetailedHealPrediction then
        p("  P1 血條取值：")
        local a = BenchRun(function()
            UnitGetDetailedHealPrediction("player", "player", calc)
            local _ = calc:GetMaximumHealth()
            local _ = calc:GetCurrentHealth()
        end)
        local b = BenchRun(function()
            local _ = UnitHealthMax("player")
            local _ = UnitHealth("player")
        end)
        BenchReport(p, "計算器", a, "全域 API", b)
    else
        p("  P1：沒有玩家框或計算器，跳過")
    end

    ------------------------------------------------------------
    -- P3：職業色的慢路。只有 cache 沒有明文 classFile（受限身分單位）才會走到，
    -- 所以這個數字要在副本／戰場裡量才代表實際情況。
    ------------------------------------------------------------
    local GCC = C_ClassColor and C_ClassColor.GetClassColor
    if GCC and UnitExists("target") then
        p("  P3 職業色（慢路 vs 查表）：")
        local a = BenchRun(function()
            local raw = UnitClassBase("target")
            if raw ~= nil then pcall(GCC, raw) end
        end)
        local b = BenchRun(function()
            local _ = RAID_CLASS_COLORS[ns.playerClass]
        end)
        BenchReport(p, "UnitClassBase", a, "查表", b)
    else
        p("  P3：需要一個目標才量得了，跳過")
    end
end

------------------------------------------------------------
-- 最大生命值損失（Elements/Health.lua）：「中了 debuff 卻沒畫出損失段」時看這裡
--   api=secret     ⇒ 文件沒標、實際卻是秘密值 —— 這個功能在這個情境做不到
--   api=0、事件=0  ⇒ 那個效果不走暴雪這套系統（暴雪預設框應該也沒畫）
--   api>0、寬=0    ⇒ 我們自己的版面沒跟上（看 raw 與 pct 是不是對得起來）
-- 事件是 UNIT_MAX_HEALTH_MODIFIERS_CHANGED 的累計次數，讀取含換人時的重問
------------------------------------------------------------
local function MaxHPState(p)
    p("  最大生命值損失（現在）：")
    for _, key in ipairs({ "player", "target", "focus" }) do
        local xf = ns.frames[key]
        local hp = xf and xf.elements and xf.elements.hpbar
        if hp then
            local api = "no-api"
            if GetUnitTotalModifiedMaxHealthPercent then
                local ok, v = pcall(GetUnitTotalModifiedMaxHealthPercent, xf.unit)
                api = ok and (ns.IsSecret(v) and "secret" or tostring(v)) or "error"
            end
            p(("   %-7s api=%s raw=%s pct=%s 寬=%s 事件=%d 讀取=%d 開關=%s"):format(key, api,
                SafeStr(hp.maxLossRaw), tostring(hp.maxLossPct), tostring(hp.maxLossW),
                hp.maxLossEvents or 0, hp.maxLossReads or 0,
                tostring(xf.db.elements.hpbar and xf.db.elements.hpbar.showMaxHealthLoss)))
        end
    end
end

-- /muf maxhp：現在的狀態＋實機記錄（Health.lua 的 LogMaxHealthLoss 寫進帳號層 SV）
local MAXHP_PRINT_LINES = 20
local function MaxHPReport(clear)
    local p = print
    local db = MiliUI_UnitFrames_DB
    if clear then
        if db then db.maxHPLog = nil end
        p(ns.PREFIX_COLOR .. "[米利頭像]|r 最大生命值損失記錄已清空")
        return
    end
    p(ns.PREFIX_COLOR .. "[米利頭像]|r 最大生命值損失")
    MaxHPState(p)
    local log = db and db.maxHPLog
    if type(log) ~= "table" or #log == 0 then
        p("  記錄：還沒有（事件一次都沒來過，或換人時都是 0）")
        return
    end
    p(("  記錄（新→舊，最多 %d 行；完整 %d 行在存檔裡，/reload 之後寫進 WTF）："):format(
        MAXHP_PRINT_LINES, #log))
    for i = #log, math.max(1, #log - MAXHP_PRINT_LINES + 1), -1 do
        p("   " .. log[i])
    end
end

-- /muf debug 的一段：版本、樣式跟上的格數、延後派送、隔離器吃到的錯誤
local function DebugHeader(p)
    p("|cff4DD2FF[米利頭像 debug]|r v" .. ns.VERSION
        .. "  DB schema=" .. tostring(MiliUI_UnitFrames_DB and MiliUI_UnitFrames_DB.schemaVersion)
        .. "/" .. ns.DB_VERSION .. "  設定檔=" .. tostring(ns.profileName))

    do
        -- 這次啟用設定檔時，樣式基準帶著改了幾格（Core/Styles/Rebase.lua；沒有＝樣式沒改、或那幾格玩家都調過）
        local parts = {}
        for key, n in pairs(ns.Styles and ns.Styles.lastRebase or {}) do parts[#parts + 1] = key .. "×" .. n end
        table.sort(parts)
        p("  樣式跟上的格數：" .. (ns.Styles and ns.Styles.lastRebaseSkipped and "這次沒對（版本沒變；/muf rebase 強制對一次）"
            or (#parts > 0 and table.concat(parts, "  ") or "無")))
        -- 延後派送的頻率（Core/Events.lua 的 stats）：每筆配置一張小表，這裡看它到底多頻繁
        local st = ns.Events and ns.Events.stats
        if st then
            local secs = math.max(1, GetTime() - st.since)
            local top = {}
            for event, n in pairs(st.byEvent) do top[#top + 1] = { event, n } end
            table.sort(top, function(a, b) return a[2] > b[2] end)
            local names = {}
            for i = 1, math.min(3, #top) do names[i] = top[i][1] .. "×" .. top[i][2] end
            p(("  延後派送：全域事件 %.1f 筆/秒、Defer %.1f 筆/秒（登入至今 %d 秒）%s"):format(
                st.global / secs, st.deferred / secs, secs, #names > 0 and ("　最多：" .. table.concat(names, " ")) or ""))
        end
    end

    if #ns.errors == 0 then
        p("  錯誤：無（隔離器沒吃到任何錯）")
    else
        p("  最近錯誤（新→舊）：")
        for i = #ns.errors, 1, -1 do
            p("   |cffff5555" .. ns.errors[i] .. "|r")
        end
    end
end

-- /muf debug 的一段：單位框一覽、載具期間的事件來源、載具現況
local function DebugUnits(p)
    local units = {}
    for _, unit in ipairs(ns.FRAME_KEYS) do
        local uf = ns.frames[unit]
        if uf then
            -- uf.unit 會被載具切換改掉（EvalActiveUnit）。它跟 baseUnit 不一樣時
            -- 標出來——「這個框在讀誰的資料」錯了，症狀就是別人的資料跑進來
            local tag = ""
            -- 比 baseUnit 不比框鍵：隊伍裡的自己那格框鍵是 partyplayer、畫的本來就是 player，不算被重新對應
            if uf.unit ~= (uf.baseUnit or unit) then tag = "|cffff8800→" .. tostring(uf.unit) .. "|r" end
            tinsert(units, unit .. (uf:IsShown() and "|cff44ff44●|r" or "|cff888888○|r") .. tag)
        else
            tinsert(units, unit .. "|cffff5555✕|r")
        end
    end
    p("  單位框（●顯示 ○隱藏 ✕沒生成；→ 表示實際讀的單位不同）：" .. table.concat(units, " "))
    -- 隊伍裡的自己那格「接在最後」的戰鬥中歸位（Core/PartySelf.lua 的安全狀態框）
    local me = ns.frames.partyplayer
    if me and ns.PartySelf.SlotDriverState then
        local on, state, pending = ns.PartySelf.SlotDriverState()
        p(("  隊伍自己那格：第 %s 格　戰鬥中歸位 state driver=%s 人數狀態=%s%s"):format(
            tostring(me.stackIndex), on and "掛著" or "沒掛", tostring(state), pending and " |cffff8800!待脫戰補寫|r" or ""))
    end

    ------------------------------------------------------------
    -- 載具期間的事件來源（Core/Events.lua 那道閘要不要收緊的證據）
    --
    -- 2026-08-20 已量到答案：兩個 token 都會派送，閘**不能**收緊。這張表留著是因為
    -- 它同時也是「施法條為什麼長在別格」那類問題的第一手證據（見 Castbar 的
    -- AcceptCastEvent），不是還沒回答的問題。
    --
    -- 表在框被重新對應（uf.unit ≠ baseUnit）時才累積，下車後仍然留著，
    -- 所以坐完一趟再打 /muf debug 就看得到。
    ------------------------------------------------------------
    local census = {}
    for _, unit in ipairs(ns.FRAME_KEYS) do
        local cf = ns.frames[unit]
        if cf and cf.tokenCensus then
            local parts = {}
            for tok, n in pairs(cf.tokenCensus) do
                parts[#parts + 1] = ("%s×%d"):format(tostring(tok), n)
            end
            table.sort(parts)
            census[#census + 1] = unit .. "=" .. table.concat(parts, ",")
        end
    end
    if #census > 0 then
        p("  載具期間的事件來源：" .. table.concat(census, "  "))
        p("   |cff888888兩個 token 都會派送＝已知結論，閘維持全放行（收緊會擋掉 player 那半）|r")
    else
        p("  載具期間的事件來源：（還沒上過載具）")
    end

    ------------------------------------------------------------
    -- 載具現況
    --
    -- 「人在載具上，玩家框卻還是自己」有兩種可能，靠這段分辨：
    --   HasVehicleUI=false ⇒ 暴雪自己也不換（坐騎式載具、計程車、單純掛在寵物欄的
    --                        受控生物），玩家框顯示自己就是正確的
    --   HasVehicleUI=true 但 mod 沒換 ⇒ 換不成，是這邊的問題
    -- 對照 SecureTemplates.lua：swap 的條件就是 UnitHasVehicleUI(該單位)
    -- ＋ toggleForVehicle 屬性，兩者缺一就不對調。
    ------------------------------------------------------------
    do
        local function Probe(fn, ...)
            if type(fn) ~= "function" then return "|cffff5555無此 API|r" end
            local ok, v = pcall(fn, ...)
            if not ok then return "|cffff5555呼叫失敗|r" end
            return SafeStr(v)
        end
        p(("  載具現況：InVehicle=%s HasVehicleUI=%s vehicle單位存在=%s 可下車=%s"):format(
            Probe(UnitInVehicle, "player"), Probe(UnitHasVehicleUI, "player"),
            Probe(UnitExists, "vehicle"), Probe(CanExitVehicle)))
        local guid = UnitGUID("pet")
        local kind
        if guid == nil then
            kind = "（寵物欄空的）"
        elseif ns.IsSecret(guid) then
            kind = "<secret>"
        else
            kind = guid:match("^(%a+)") or "?"
        end
        p("   寵物欄 GUID 類型=" .. kind
            .. "　Secure API：GetUnit=" .. (SecureButton_GetUnit and "有" or "|cffff5555無|r")
            .. " GetModifiedUnit=" .. (SecureButton_GetModifiedUnit and "有" or "|cffff5555無|r"))
        for _, key in ipairs({ "player", "partyplayer", "pet" }) do
            local vf = ns.frames[key]
            if vf then
                p(("   %s框 base=%s 現在讀=%s │ secure real=%s mod=%s"):format(
                    key, tostring(vf.baseUnit), tostring(vf.unit),
                    Probe(SecureButton_GetUnit, vf), Probe(SecureButton_GetModifiedUnit, vf)))
            end
        end
    end
end

-- /muf debug 的一段：玩家文字、召喚物槽、施法條圖示、觀察按鈕
local function DebugElements(p)
    -- 三個清單（框層 texts／血條 hpbar／能量條 mpbar，見 Elements/Texts.lua）各印一段。
    -- ⚠ 用 pairs 不用 ipairs：停用第 1 條時 frames[1] 是 nil，ipairs 一格都不印
    local uf = ns.frames.player
    if uf then
        for _, list in ipairs(ns.TEXT_LISTS) do
            local frames = ns.TextFramesOf(uf, list)
            if frames then
                p(("  玩家文字［%s］："):format(list))
                for i, f in pairs(frames) do
                    local fs = f.fontstring
                    local path = fs:GetFont()
                    p(("   #%d shown=%s font=%s text=%s"):format(
                        i, tostring(f:IsShown()), SafeStr(path), SafeStr(fs:GetText())))
                end
            else
                p(("  玩家文字［%s］：沒有文字框"):format(list))
            end
        end
    else
        p("  玩家文字：玩家框不存在")
    end

    ------------------------------------------------------------
    -- 玩家框疊層：「文字有畫（上面 shown／font／text 都正常）但畫面上看不到」時看這裡
    --   visible=false           ⇒ 某一層祖先藏著（看最下面的祖先鏈）
    --   有效alpha=0／字色 a=0    ⇒ 透明
    --   矩形跑到框外／寬高 0     ⇒ 錨點或尺寸錯
    --   以上都正常              ⇒ 被別的東西蓋住：比文字與頭像模型的 strata／level
    -- 讀回來的值可能是秘密（12.1.7 的 FrameStrata 面向、戰鬥中的矩形）⇒ 一律 pcall＋SafeStr，只印不算
    ------------------------------------------------------------
    if uf then
        local function Get(obj, method)
            if not obj or type(obj[method]) ~= "function" then return "無" end
            local ok, a, b, c, d = pcall(obj[method], obj)
            if not ok then return "失敗" end
            if method == "GetRect" or method == "GetTextColor" then
                local parts = {}
                for i, v in ipairs({ a, b, c, d }) do
                    parts[i] = (not ns.IsSecret(v) and type(v) == "number") and ("%.1f"):format(v) or SafeStr(v)
                end
                return table.concat(parts, ",")
            end
            if not ns.IsSecret(a) and type(a) == "number" then return ("%.2f"):format(a) end
            return SafeStr(a)
        end
        local function Layer(tag, f)
            if not f then p("   " .. tag .. "：沒建"); return end
            p(("   %s shown=%s visible=%s strata=%s level=%s alpha=%s 有效alpha=%s 縮放=%s 矩形=%s"):format(
                tag, Get(f, "IsShown"), Get(f, "IsVisible"), Get(f, "GetFrameStrata"), Get(f, "GetFrameLevel"),
                Get(f, "GetAlpha"), Get(f, "GetEffectiveAlpha"), Get(f, "GetEffectiveScale"), Get(f, "GetRect")))
        end
        p("  玩家框疊層（文字有畫卻看不到時看這段）：")
        Layer("單位框", uf)
        Layer("文字 holder", uf.elements.texts)
        local pf = uf.elements.portrait
        Layer("頭像框", pf)
        if pf then
            Layer("頭像模型", pf.model)
            p(("     模型 fileID=%s modelAlpha=%s 2D圖顯示=%s 底色顯示=%s 設定 mode=%s level=%s shape=%s"):format(
                Get(pf.model, "GetModelFileID"), SafeStr(pf.modelAlpha),
                Get(pf.tex2d, "IsShown"), Get(pf.bg, "IsShown"),
                SafeStr(uf.db.elements.portrait and uf.db.elements.portrait.mode),
                SafeStr(uf.db.elements.portrait and uf.db.elements.portrait.level),
                SafeStr(uf.db.elements.portrait and uf.db.elements.portrait.shape)))
        end
        Layer("血條", uf.elements.hpbar)
        Layer("能量條", uf.elements.mpbar)
        local firstText
        for _, list in ipairs(ns.TEXT_LISTS) do
            for i, f in pairs(ns.TextFramesOf(uf, list) or {}) do
                firstText = firstText or f
                Layer(("文字[%s#%d]"):format(list, i), f)
                local fs = f.fontstring
                local _, size = fs:GetFont()
                p(("     字串 visible=%s alpha=%s 字級=%s 字色=%s 層=%s 裁切=%s"):format(
                    Get(fs, "IsVisible"), Get(fs, "GetAlpha"), SafeStr(size), Get(fs, "GetTextColor"),
                    Get(fs, "GetDrawLayer"), tostring(f.clipFrame and f.clipFrame:IsShown() or false)))
            end
        end
        -- 祖先鏈：從文字框一路往上到 UIParent，哪一層藏著／透明／strata 不同一眼看得出來
        if firstText then
            p("   祖先鏈（文字框 → UIParent）：")
            local node, depth = firstText:GetParent(), 0
            while node and depth < 10 do
                Layer("    ↑ " .. SafeStr(node.GetName and node:GetName() or nil), node)
                if node == UIParent then break end
                node, depth = node:GetParent(), depth + 1
            end
        end
    end

    -- 召喚物：倒數改由引擎跑（duration 物件）之後，「沒有數字」有好幾種斷法，
    -- 每一段都印出來才分得出是哪一段
    if ns.TotemsDebug then
        local rows, cvar = ns.TotemsDebug()
        p(("  召喚物槽（暴雪冷卻數字 CVar countdownForCooldowns=%s%s）：")
            :format(tostring(cvar),
                    cvar == "0" and " |cffff5555← 關著，引擎不會畫數字|r" or ""))
        for _, r in ipairs(rows) do
            p(("   #%d icon=%s start=%s dur=%s modRate=%s"):format(
                r.i, SafeStr(r.icon), SafeStr(r.start), SafeStr(r.dur), SafeStr(r.modRate)))
            p(("      槽=%s 啟用=%s duo=%s armed=%s set=%s bar=%s cd=%s 數字=%s 條值=%s"):format(
                tostring(r.hasSlot), tostring(r.active), tostring(r.hasDuo),
                r.armed and "|cff44ff44是|r" or "|cffff5555否|r",
                tostring(r.set), tostring(r.bar), tostring(r.cd),
                r.numbersOn == nil and "?" or (r.numbersOn and "開" or "關"),
                SafeStr(r.barValue)))
            if r.err then p("      |cffff5555set 失敗：" .. r.err .. "|r") end
        end
    else
        p("  召喚物槽：這個職業沒有召喚物欄位（Totems 模組沒載入）")
    end
    -- 施法條圖示：貼圖值、圖示框尺寸、邊框顏色（判斷「沒圖示」還是「圖示本身長那樣」）
    local bc = ns.db and ns.db.global.borderColor
    p(("  全域邊框色 r=%s g=%s b=%s a=%s"):format(
        SafeStr(bc and bc.r), SafeStr(bc and bc.g), SafeStr(bc and bc.b), SafeStr(bc and bc.a)))
    for _, unit in ipairs({ "player", "target", "focus" }) do
        local cbf = ns.frames[unit] and ns.frames[unit].elements.castbar
        if cbf then
            local w, h = cbf.iconFrame:GetSize()
            local r, g, b = cbf.iconFrame:GetBackdropBorderColor()
            p(("  施法條[%s] shown=%s icon=%s iconFrame=%sx%s border=%s,%s,%s"):format(
                unit, tostring(cbf:IsShown()), SafeStr(cbf.icon:GetTexture()),
                SafeStr(w), SafeStr(h), SafeStr(r), SafeStr(g), SafeStr(b)))
        end
    end
    -- 觀察按鈕：「選了樣式卻沒變」要分得出是設定沒寫進去、按鈕沒生成、
    -- 還是畫出來了但你看的是另一顆（預覽孿生／戰鬥中排隊）
    do
        local idb = ns.db and ns.db.units.target and ns.db.units.target.elements.inspect
        p(("  觀察按鈕：enabled=%s style=%s %sx%s @%s,%s"):format(
            SafeStr(idb and idb.enabled), SafeStr(idb and idb.style),
            SafeStr(idb and idb.w), SafeStr(idb and idb.h),
            SafeStr(idb and idb.x), SafeStr(idb and idb.y)))
        -- 圖檔樣式各自的來源（圓底問號沒有圖檔，整顆是畫的）
        for style, def in pairs(ns.INSPECT_STYLE_DEFS or {}) do
            p(("   [%s] 圖檔 %s"):format(style, SafeStr(def.texture)))
        end
        local function DumpButton(tag, btn)
            if not btn then p("   " .. tag .. "：沒生成"); return end
            local w, h = btn:GetSize()
            p(("   %s shown=%s %sx%s icon=%s/%s iconShown=%s 圓底=%s 問號=%s"):format(
                tag, tostring(btn:IsShown()), SafeStr(w), SafeStr(h),
                SafeStr(btn.icon and btn.icon.GetAtlas and btn.icon:GetAtlas()),
                SafeStr(btn.icon and btn.icon:GetTexture()),
                tostring(btn.icon and btn.icon:IsShown()),
                btn.disc and tostring(btn.disc:IsShown()) or "沒建",
                btn.glyph and tostring(btn.glyph:IsShown()) or "沒建"))
        end
        DumpButton("目標框", ns.frames.target and ns.frames.target.elements.inspect)
        local previewOpen = ns.Preview and ns.Preview.IsOpen and ns.Preview.IsOpen()
        if previewOpen then
            ns.Preview.EachTwin(function(twin, key)
                if key == "target" then DumpButton("預覽孿生", twin.elements.inspect) end
            end)
        end
        p(("   預覽開著=%s（開著時畫面上那顆是孿生）　戰鬥中=%s（戰鬥中改設定會排到脫戰才套用）"):format(
            tostring(previewOpen and true or false),
            tostring(InCombatLockdown() and true or false)))
    end
end

-- /muf debug 的一段：目標取值（type / secret）、目標頭像、目標文字
local function DebugTarget(p)
    -- 取值 log：目標單位各 API 的原始回傳（型別／是否秘密），
    -- 「副本裡看不到名字」這類問題一眼就能看出是哪個值被消毒掉
    if UnitExists("target") then
        local function Probe(label, v)
            p(("   %-14s %s%s"):format(label, type(v),
                ns.IsSecret(v) and " |cffff8800(secret)|r" or ("=" .. tostring(v))))
        end
        p("  目標取值（type / secret）：")
        Probe("UnitName", UnitName("target"))
        Probe("UnitClass", (UnitClass("target")))
        Probe("UnitRace", (UnitRace("target")))
        Probe("CreatureType", UnitCreatureType("target"))
        Probe("UnitLevel", UnitLevel("target"))
        Probe("Classification", UnitClassification("target"))
        -- ⚠ 這條是「首領戰時目標框有沒有 3D 頭像」的關鍵。
        -- boss1-5 走 uf.bossIndex 直接對到 EJ 的 displayID，但目標／專注框沒有
        -- bossIndex，只能問「目標是不是 bossN」—— 而那個判斷若在受限內容回秘密值，
        -- Portrait 的 EncounterDisplayFor 就會跳過，於是掉回一般路徑被身分閘擋下，
        -- 結果是「boss 框有模型、選中同一隻的目標框卻空白」。
        for i = 1, 5 do
            if UnitExists("boss" .. i) then
                Probe("IsUnit(boss" .. i .. ")", UnitIsUnit("target", "boss" .. i))
            end
        end
        Probe("UnitReaction", UnitReaction("target", "player"))
        Probe("UnitIsPlayer", UnitIsPlayer("target"))
        Probe("UnitHealth", UnitHealth("target"))
        Probe("HealthPercent", UnitHealthPercent("target", false,
            CurveConstants and CurveConstants.ScaleTo100))
        Probe("UnitPowerType", UnitPowerType("target"))
        Probe("CastingInfo[1]", (UnitCastingInfo("target")))
        -- 治療預估計算器（粉紫背景之謎：看 overlay 到底拿到什麼值）
        local tuf0 = ns.frames.target
        local calc = tuf0 and tuf0.hpCalc
        if calc and UnitGetDetailedHealPrediction then
            -- ⚠ healer 一定要傳 "player"。傳 nil 會讓 GetHealAbsorbs 回垃圾，而這裡
            -- 灌的是**正在使用中的** hpCalc ⇒ 接下來幾幀的疊加層都會拿到假值。
            -- 傳 "player" 也才跟實際繪製路徑一致，探針看到的才是真的那份資料。
            UnitGetDetailedHealPrediction("target", "player", calc)
            Probe("calc.MaxHealth", calc:GetMaximumHealth())
            Probe("calc.CurHealth", calc:GetCurrentHealth())
            Probe("calc.IncHeals", calc:GetIncomingHeals())
            Probe("calc.Absorbs", calc:GetDamageAbsorbs())
            Probe("UnitCanAssist", UnitCanAssist("player", "target"))
        end
        -- 治療預估專用計算器（有 clamp）vs 全域（無 clamp）——白條亂填時比這兩個
        local hc = tuf0 and tuf0.healCalc
        if hc and UnitGetDetailedHealPrediction then
            pcall(function()
                if hc.SetIncomingHealClampMode then hc:SetIncomingHealClampMode(0) end
                if hc.SetIncomingHealOverflowPercent then hc:SetIncomingHealOverflowPercent(1.0) end
                UnitGetDetailedHealPrediction("target", "player", hc)
                Probe("healCalc.Inc", hc:GetIncomingHeals())
                Probe("healCalc.Max", hc:GetMaximumHealth())
            end)
        end
        Probe("g.IncHeals", UnitGetIncomingHeals and UnitGetIncomingHeals("target"))
        Probe("g.Absorbs", UnitGetTotalAbsorbs and UnitGetTotalAbsorbs("target"))
        Probe("g.HealAbsorb", UnitGetTotalHealAbsorbs and UnitGetTotalHealAbsorbs("target"))
        -- 3D 頭像：副本小怪到底是「被擋」還是「我們自己的閘擋掉」
        local pf = tuf0 and tuf0.elements and tuf0.elements.portrait
        if pf and pf.model then
            p(("  目標頭像：connected=%s visible=%s 名字secret=%s → 我方閘=%s"):format(
                tostring(UnitIsConnected("target")), SafeStr(UnitIsVisible("target")),
                tostring(ns.IsSecret(UnitName("target"))),
                ns.IsSecret(UnitName("target")) and "擋下" or "放行"))
            -- 硬試一次 SetUnit（不管閘），看 C 端到底給不給模型
            local probe = ns.portraitProbe
            if not probe then
                probe = CreateFrame("PlayerModel", nil, UIParent)
                probe:SetSize(64, 64)
                probe:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -200, 200)  -- 畫面外但保持 Shown
                ns.portraitProbe = probe
            end
            pcall(probe.ClearModel, probe)
            local sok, sret = pcall(probe.SetUnit, probe, "target")
            local fid = probe.GetModelFileID and probe:GetModelFileID()
            local myFid = select(2, pcall(function()
                pcall(probe.ClearModel, probe); pcall(probe.SetUnit, probe, "player")
                return probe.GetModelFileID and probe:GetModelFileID()
            end))
            p(("   SetUnit ok=%s ret=%s → modelFileID=%s（玩家自己=%s%s）"):format(
                tostring(sok), SafeStr(sret), SafeStr(fid), SafeStr(myFid),
                (fid and myFid and fid == myFid) and " |cffff8800← 退回成玩家模型|r" or ""))
            -- 2D 呢？暴雪自己的目標框用的是這條
            local t2ok = pcall(SetPortraitTexture, pf.tex2d, "target")
            p(("   SetPortraitTexture ok=%s tex=%s"):format(
                tostring(t2ok), SafeStr(pf.tex2d and pf.tex2d:GetTexture())))
        end
        local tuf = ns.frames.target
        if tuf then
            for _, list in ipairs(ns.TEXT_LISTS) do
                for i, f in pairs(ns.TextFramesOf(tuf, list) or {}) do
                    if f:IsShown() then
                        -- 後面那三欄是「畫這行字的當下看的是誰」：
                        -- 畫面上的字跟現在的目標對不起來時，看 u= 與 isPlayer=
                        -- 就知道是渲染時讀錯單位，還是那次刷新根本沒發生（bucket 停在舊的）
                        Probe(("target %s#%d [u=%s isPlayer=%s bucket=%s t=%s gen=%s]"):format(
                            list, i, tostring(f.lastUnit), tostring(f.lastIsPlayer), tostring(f.lastBucket),
                            f.lastT and ("%.2f"):format(f.lastT % 1000) or "?", tostring(f.lastGen)),
                            f.fontstring:GetText())
                    end
                end
            end
        end
    else
        p("  目標取值：沒有目標（選一個敵人再打一次）")
    end
end

-- /muf debug 的一段：換單位的帳、重畫時間線
local function DebugRefresh(p)
    ------------------------------------------------------------
    -- 換單位的帳：最後一次 unitchanged 畫的是誰、被閘掉幾次、看門狗抓到幾次
    --
    -- 「名字停在上一個單位」時看這裡：
    --   lastUC 的 guid ≠ 現在的 guid  ⇒ 換人之後那次全量重畫沒跑（看時間線找哪道閘）
    --   lastUC 的 guid ＝ 現在的 guid  ⇒ 重畫跑了但畫錯，問題在元件本身
    ------------------------------------------------------------
    p("  換單位的帳（unitchanged）：　看門狗" .. (ns.WatchdogOn and ns.WatchdogOn() and "開" or "關（/muf watch 切換；關著時「看門狗抓到」永遠是 0）"))
    for _, key in ipairs({ "target", "focus", "targettarget", "targettargettarget", "focustarget", "pettarget" }) do
        local xf = ns.frames[key]
        if xf then
            local j = xf.lastUC
            local nowGuid = UnitExists(key) and ns.LogStr(UnitGUID(key)) or "nil"
            local mark = (j and j.guid ~= nowGuid) and " |cffff5555← 跟現在的 guid 對不上|r" or ""
            p(("   %-18s 現在 guid=%s 名字=%s"):format(key, nowGuid,
                UnitExists(key) and ns.LogStr(UnitName(key)) or "nil"))
            if j then
                p(("     最後 UC t=%.2f gen=%s src=%s name=%s guid=%s 次數=%d%s"):format(
                    j.t % 1000, tostring(j.gen), tostring(j.src), tostring(j.name),
                    tostring(j.guid), j.n or 0, mark))
            else
                p("     最後 UC：|cffff5555從來沒跑過|r")
            end
            p(("     略過：不可見×%d 同幀去重×%d　看門狗抓到×%d%s"):format(
                xf.ucSkipHidden or 0, xf.ucSkipStamp or 0, xf.wdMiss or 0,
                xf.wdLastT and ("（最後 t=%.2f）"):format(xf.wdLastT % 1000) or ""))
        end
    end
    p(("   現在 t=%.2f gen=%d（跟上面的 t／gen 對時用）"):format(GetTime() % 1000, ns.PaintGen()))

    -- 重畫時間線：事件收到／flush、OnShow、閘框、輪詢、每次 unitchanged 與被略過的
    if ns.refreshLog and #ns.refreshLog > 0 then
        p("  重畫時間線（新→舊，最多 30 行；完整 60 行在 MiliUIUF.refreshLog）：")
        for i = #ns.refreshLog, math.max(1, #ns.refreshLog - 29), -1 do
            p("   " .. ns.refreshLog[i])
        end
    else
        p("  重畫時間線：（還沒有記錄）")
    end
end

-- /muf debug 的一段：輪詢與超出距離、頭像模型重載、顯示條件
local function DebugPolling(p)
    ------------------------------------------------------------
    -- ⚠ 以下三段跟「有沒有目標」無關，一定要留在 if 外面。
    -- 曾經整段縮排錯位掉進 `if UnitExists("target")` 裡面，症狀是沒選目標時
    -- /muf debug 少印一半——而「淡出沒反應」「頭像閃爍」恰好常常發生在沒目標的時候。
    ------------------------------------------------------------

    -- 輪詢項目：超出距離的文字與淡出都靠 Metro。沒掛上去的話狀態就會凍結在
    -- 最後一次 unitchanged，症狀是「選目標當下對，之後走動都不變」
    do
        local entries, alive = ns.Metro.Debug()
        p(("  輪詢（ticker=%s）：%s"):format(
            alive and "|cff44ff44轉|r" or "|cffff5555停|r",
            #entries > 0 and table.concat(entries, " ") or "（空）"))
        local tuf = ns.frames.target
        if tuf then
            p(("   目標框 oor=%s range=%s"):format(
                tostring(ns.Cache.IsOOR(tuf)),
                tostring(ns.Range.Check(tuf.unit))))
        end
        -- 超出距離的暗色遮罩現況。回報過「遮罩卡住不消失」，而且是那種
        -- 「看得到但查不出誰畫的」——把每個框的遮罩逐一列出來就一目了然。
        -- appliedScrim=nil 代表邏輯上是關的；若此時還有 shown=true，那就是卡住了。
        for _, unit in ipairs(ns.FRAME_KEYS) do
            local uf = ns.frames[unit]
            local list = uf and uf.oorScrims
            if list then
                local parts = {}
                for name, sc in pairs(list) do
                    parts[#parts + 1] = ("%s=%s"):format(name, sc:IsShown() and "顯示" or "藏")
                end
                if #parts > 0 then
                    p(("   遮罩[%s] appliedScrim=%s  %s"):format(
                        unit, tostring(uf.appliedScrim), table.concat(parts, " ")))
                end
            end
        end
        -- melee 解得出來時它才是實際在用的那顆（近戰專精）；nil 有三種可能：
        -- 不是近戰專精、這個職業沒列近戰探針、列了但這個專精沒學到
        local h, hp, m = ns.Range.Probes()
        p(("   探針技能 harm=%s help=%s melee=%s"):format(
            tostring(h), tostring(hp), tostring(m)))
    end

    -- 模型重載計數：頭像閃爍時看這裡。下兩次 /muf debug 之間如果數字一直跳，
    -- 就是擋板沒生效，lastBucket 會指出是哪條路在推。
    -- 「載不到」是其中「SetUnit 給不出模型」的次數（副本敵人＝受限身分）——那種不會閃，
    -- 會閃的是「重載 − 載不到」。
    p("  頭像模型重載次數（框：次數／載不到／key／上次來源）：")
    for _, u in ipairs({ "player", "target", "focus", "pet" }) do
        local uf = ns.frames[u]
        local pfx = uf and uf.elements and uf.elements.portrait
        if pfx then
            p(("   %-8s 重載=%-4s 載不到=%-4s key=%s last=%s fid=%s"):format(u,
                tostring(pfx.modelReloads or 0),
                tostring(pfx.modelBlanks or 0),
                SafeStr(pfx.modelKey), tostring(pfx.modelLastBucket),
                SafeStr(pfx.model and pfx.model.GetModelFileID and pfx.model:GetModelFileID())))
            if pfx.modelFailWhy then
                p(("            上次載不到：%s（桶=%s）"):format(
                    tostring(pfx.modelFailWhy), tostring(pfx.modelFailBucket)))
            end
        end
    end

    -- 顯示閘：「框不見了」要分得出是條件擋掉、unit watch 判定不存在，還是元件沒建起來。
    -- 格式 單位=模式/外層內層(附加條件)待補 alpha；外層是巨集條件驅動、內層是 Lua 判斷
    if ns.Visibility then
        local rows, specs = ns.Visibility.Debug()
        p(("  顯示條件（內層條件=%s，騎乘藏=%s，脫戰淡出=%s）：")
            :format(tostring(ns.Visibility.anyConditions), tostring(ns.Visibility.anyMountedHide),
                    tostring(ns.Visibility.anyOocFade)))
        p("   " .. (#rows > 0 and table.concat(rows, "  ") or "（沒有框）"))
        for _, line in ipairs(specs) do p("   外層 " .. line) end
    end
end

-- /muf debug 的一段：仇恨提醒、血條上色
local function DebugHealthBar(p)
    -- 仇恨提醒（Elements/HealthThreat.lua）：「被打了卻沒亮／怪死了還在閃」先看這行。
    -- 秘密命中 > 0 ＝ 玩家自己的仇恨在某個情境回了秘密值，那時一律不亮（fail closed）；
    -- 目前的判斷是「實務上讀得到」，這個數字就是驗證它的地方。
    do
        local puf = ns.frames.player
        local hp = puf and puf.elements and puf.elements.hpbar
        local edb = puf and puf.db.elements and puf.db.elements.hpbar
        local status = UnitThreatSituation(puf and puf.unit or "player")
        local statusStr = ns.IsSecret(status) and "<secret>" or tostring(status)
        -- 判定＝上一次重算停在哪一關（Elements/HealthThreat.lua 的 IsActive）
        local WHY = {
            aggro = "|cff44ff44怪在打你 → 亮|r", test = "測試中",
            off = "|cffff8800功能關著|r", preview = "預覽孿生不亮",
            scope = "|cffff8800擋在「何時提醒」|r", tank = "|cffff8800擋在「坦克專精不提醒」|r",
            nothreat = "不在任何仇恨表上", low = "在仇恨表上但沒被打（0/1）",
            secret = "|cffff5555仇恨是秘密值 → 不亮|r",
        }
        -- 何時提醒的三個勾選：副本／隊伍／單人野外，符合任一個就亮
        local function tick(v, def)
            if v == nil then v = def end
            return v and "|cff44ff44✓|r" or "✗"
        end
        p(("  仇恨提醒：開=%s 何時=副本%s隊伍%s單人野外%s 坦克不亮=%s ｜ 現在 status=%s 秘密命中=%d"):format(
            tostring(edb and edb.threatWarn),
            tick(edb and edb.threatInInstance, true), tick(edb and edb.threatInGroup, true),
            tick(edb and edb.threatSolo, false),
            tostring(edb and edb.threatSkipTank), statusStr, ns.threatSecretHits or 0))
        local inGroup, inInst, isTank = ns.HealthThreat.Gates()
        p(("   上次判定=%s 亮=%s 閃爍中=%s ｜ 重算%s次（仇恨事件%s次）｜ 現在 隊伍中=%s 副本中=%s 坦克專精=%s"):format(
            WHY[hp and hp.threatWhy] or tostring(hp and hp.threatWhy),
            tostring(hp and hp.threatActive),
            tostring(hp and hp.threatAnim and hp.threatAnim:IsPlaying()),
            tostring(hp and hp.threatEvals or 0), tostring(hp and hp.threatBucketN or 0),
            tostring(inGroup), tostring(inInst), tostring(isTank)))
    end

    -- 血條上色：「顏色不對」要分得出是沒有職業（classFile nil）、主人解不出來
    -- （ownerClass nil）、還是被陣營色短路（reaction 2/4 走 reactish）。
    -- ⚠ 玩家框一起印，因為載具期間它讀的就是 vehicle ——「載具血條是什麼色」只能從這裡看。
    -- 非玩家沒有自己的職業（classFile 一定 nil，UnitClassBase 對 NPC 回的是假職業，
    -- 見 Cache.lua 的警語），顏色全靠 ownerClass：OwnerClassOf 對 unit=="vehicle" 回主人職業。
    for _, ckey in ipairs({ "player", "pet" }) do
        local cuf = ns.frames[ckey]
        local c = cuf and cuf.cache
        if c then
            local hp = cuf.db and cuf.db.elements and cuf.db.elements.hpbar
            local r, g, b = ns.Colors.Get(hp and hp.colorMethod, cuf, hp, c.frachp, "barColor", "barAlpha")
            -- petSpec：寵物專精色沒生效時，分得出是 cache 沒填（框不是自己的寵物／載具中）
            -- 還是 API 本身就回不出來（「現問」那格也是 nil ＝ 不是獵人寵物或資料沒到）
            p(("  %s框上色（現在讀=%s）：classFile=%s ownerClass=%s reaction=%s pc=%s isPlayer=%s petSpec=%s（現問=%s）"):format(
                ckey, SafeStr(cuf.unit),
                SafeStr(c.classFile), SafeStr(c.ownerClass), SafeStr(c.reaction),
                tostring(c.pc), tostring(c.isPlayer),
                SafeStr(c.petSpec), SafeStr(ns.Cache.PlayerPetSpec())))
            p(("   法=%s → rgb=%s,%s,%s%s"):format(
                SafeStr(hp and hp.colorMethod),
                SafeStr(r and math.floor(r * 255)), SafeStr(g and math.floor(g * 255)),
                SafeStr(b and math.floor(b * 255)),
                c.ownerClass and ("　（" .. tostring(c.ownerClass) .. " 主人色）") or ""))
        else
            p(("  %s框上色：沒有這個框"):format(ckey))
        end
    end
end

-- /muf debug 的一段：斷法就緒、施法目標、吸收盾細條
local function DebugCastAndAbsorb(p)
    -- 斷法就緒（C8）：「條沒換色」要分得出是這個職業／專精沒有斷法（spellID nil）、
    -- API 不在，還是 IsReady 拿到了但值是秘密（那就是正常的，色由曲線函式決定）
    if ns.Interrupt then
        local id = ns.Interrupt.SpellID()
        local ok, ready, has = pcall(ns.Interrupt.IsReady)
        p(("  斷法就緒：spellID=%s 取得=%s 有值=%s 值=%s%s"):format(
            tostring(id), tostring(ok), tostring(ok and has),
            ok and SafeStr(ready) or "-",
            (ok and ns.IsSecret(ready)) and "（秘密，正常）" or ""))
        local cb = ns.frames.target and ns.frames.target.elements
                   and ns.frames.target.elements.castbar
        p(("   目標施法條 showInterruptReady=%s Eval=%s"):format(
            tostring(cb and cb.showInterruptReady),
            tostring(C_CurveUtil and C_CurveUtil.EvaluateColorValueFromBoolean ~= nil)))
        -- 重要法術：清單是暴雪的，我們只轉交 spellID。API 不在就整個功能沒作用
        p(("   重要法術 API=%s showImportantCast=%s 目前 spellID=%s"):format(
            tostring(C_Spell and C_Spell.IsSpellImportant ~= nil),
            tostring(cb and cb.showImportantCast),
            SafeStr(cb and cb.castSpellID)))
    end

    -- 施法目標（C4）：分得出是沒開、單位沒有 target token，還是名字取不到
    do
        local rows = {}
        for _, u in ipairs({ "player", "target", "focus", "pet" }) do
            local cb = ns.frames[u] and ns.frames[u].elements and ns.frames[u].elements.castbar
            if cb and cb.targetText then
                rows[#rows + 1] = ("%s=%s/%s"):format(u, tostring(cb.showCastTarget),
                    SafeStr(cb.targetText:GetText()))
            end
        end
        p("  施法目標（單位=開關/現值）：" .. (#rows > 0 and table.concat(rows, "  ") or "（沒有施法條）"))
    end

    -- 吸收盾獨立細條（C6）：位置設了卻看不到 → 看 shown 與 value
    do
        local rows = {}
        for _, u in ipairs({ "player", "target", "focus", "pet" }) do
            local uf = ns.frames[u]
            local hp = uf and uf.elements and uf.elements.hpbar
            local edb = uf and uf.db.elements and uf.db.elements.hpbar
            if hp then
                rows[#rows + 1] = ("%s=%s/%s/%s"):format(u,
                    tostring(edb and edb.absorbBarPosition or "none"),
                    tostring(hp.absorbStrip and hp.absorbStrip:IsShown()),
                    hp.absorbStrip and SafeStr(hp.absorbStrip:GetValue()) or "-")
            end
        end
        p("  吸收盾細條（單位=位置/顯示/值）：" .. table.concat(rows, "  "))
    end
end

-- /muf debug 的一段：編輯模式吸附、受限狀態、治療吸收、玩家 calc、點擊流程
local function DebugMisc(p)
    -- 編輯模式吸附：開關是我們的，間距讀暴雪的（我們沒有自己的格線）
    do
        local mgr = EditModeManagerFrame
        local space
        if mgr then
            local ok, v = pcall(function()
                return mgr:GetAccountSettingValue(Enum.EditModeAccountSetting.GridSpacing)
            end)
            space = ok and v or (mgr.Grid and mgr.Grid.gridSpacing)
        end
        p(("  編輯模式吸附：開關=%s 間距=%s（暴雪的格線設定）"):format(
            tostring(ns.db.global.snapToGrid), tostring(space)))
    end

    p("  受限狀態 HasSecretRestrictions=" .. tostring(C_Secrets and C_Secrets.HasSecretRestrictions())
        .. " ShouldAurasBeSecret=" .. tostring(C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret()))

    -- 治療吸收三種來源對照（整條紅時就是它們對不起來）
    do
        local puf0 = ns.frames.player
        local c0 = puf0 and puf0.hpCalc
        if c0 and UnitGetDetailedHealPrediction then
            local function one(healer)
                local ok, v = pcall(function()
                    UnitGetDetailedHealPrediction("player", healer, c0)
                    return c0:GetHealAbsorbs()
                end)
                return ok and SafeStr(v) or "err"
            end
            p(("  玩家治療吸收：healer=\"player\" → %s ／ healer=nil → %s ／ 全域 → %s"):format(
                one("player"), one(nil),
                SafeStr(UnitGetTotalHealAbsorbs and UnitGetTotalHealAbsorbs("player"))))
            -- 復原成正常路徑的灌值方式
            pcall(UnitGetDetailedHealPrediction, "player", "player", c0)
        end
    end

    -- 玩家的計算器值（明文）＋三條 overlay 的實際 StatusBar 狀態
    local puf = ns.frames.player
    if puf and puf.hpCalc then
        -- 同上：不要用 nil 灌正在使用中的計算器
        UnitGetDetailedHealPrediction("player", "player", puf.hpCalc)
        local c = puf.hpCalc
        p(("  玩家 calc：max=%s cur=%s dmgAbsorb=%s healAbsorb=%s incHeals=%s"):format(
            SafeStr(c:GetMaximumHealth()), SafeStr(c:GetCurrentHealth()),
            SafeStr(c.GetDamageAbsorbs and c:GetDamageAbsorbs()),
            SafeStr(c.GetHealAbsorbs and c:GetHealAbsorbs()),
            SafeStr(c.GetIncomingHeals and c:GetIncomingHeals())))
        local hp = puf.elements.hpbar
        for _, key in ipairs({ "shieldbar", "shieldbarR", "incbar", "healAbsorbBar" }) do
            local b = hp and hp[key]
            if b then
                local mn, mx = b:GetMinMaxValues()
                p(("   %-14s shown=%s min=%s max=%s value=%s reverse=%s"):format(
                    key, tostring(b:IsShown()), SafeStr(mn), SafeStr(mx), SafeStr(b:GetValue()),
                    tostring(b.GetReverseFill and b:GetReverseFill())))
            end
        end
    end

    -- 小地圖點擊／開窗流程（抓「點了沒開」）
    if ns.clickLog and #ns.clickLog > 0 then
        p("  點擊流程（新→舊）：")
        for i = #ns.clickLog, math.max(1, #ns.clickLog - 14), -1 do
            p("   " .. ns.clickLog[i])
        end
    else
        p("  點擊流程：（還沒有記錄）")
    end
end

-- /muf debug 的一段：光環容器、驅散類型高亮
local function DebugAuras(p)
    -- 光環容器現況：容器狀態 + 最後一次換單位怎麼重掃的
    do
        local any = false
        for _, unitKey in ipairs(ns.FRAME_KEYS or {}) do
            local uf = ns.frames[unitKey]
            for _, name in ipairs(ns.AURA_ELEMENTS or { "buffs", "debuffs" }) do
                local entry = uf and uf.auraContainers and uf.auraContainers[name]
                if entry then
                    if not any then p("  光環容器："); any = true end
                    local c = entry.container
                    p(("   %-10s %-10s shown=%s visible=%s 重掃=%s%s"):format(
                        unitKey, name, tostring(c:IsShown()), tostring(c:IsVisible()),
                        (ns.auraPokeLog and ns.auraPokeLog[unitKey .. "/" .. name]) or "—",
                        entry.gateHidden and " |cffff5555身分閘藏|r" or ""))
                    -- ⚠ filter 字串一定要把 `|` 跳脫成 `||`，否則 `|R`（RAID…）會被聊天
                    -- 視窗當色碼吃掉，"HARMFUL|RAID_PLAYER_DISPELLABLE" 印成
                    -- "HARMFULAID_PLAYER_DISPELLABLE"，看起來像壞掉
                    local recs = entry.records or {}
                    if #recs > 1 then
                        -- 多組（重要減益、減傷）：每組一行，含預算與角標
                        local budgets = ns.AuraRecords and ns.AuraRecords.Budgets(recs,
                            uf.db and uf.db.elements and uf.db.elements[name] and uf.db.elements[name].num) or {}
                        for i, rec in ipairs(recs) do
                            p(("        %-8s ×%s filter=%s%s%s"):format(tostring(rec.key), tostring(budgets[i] or "?"),
                                (tostring(rec.filter):gsub("|", "||")),
                                rec.cand and (" cf" .. ns.AuraRecords.Serialize(rec.cand)) or "",
                                rec.badge and " [!]" or ""))
                        end
                    else
                        p(("        filter=%s%s"):format(
                            (tostring(entry.filter or "?"):gsub("|", "||")),
                            entry.hasCand and " +candidateFilters" or ""))
                    end
                end
            end
        end
        if ns.AuraDispelKey then p("   我能驅散（「+」角標）：" .. (ns.AuraDispelKey() ~= "" and ns.AuraDispelKey() or "（無）")) end
        if ns.auraGroupErrors and next(ns.auraGroupErrors) then
            for k, err in pairs(ns.auraGroupErrors) do p("   |cffff5555組被拒|r " .. k .. "：" .. tostring(err)) end
        end
        if ns.aurasLastError then p("   建立失敗：" .. tostring(ns.aurasLastError)) end
        -- 被客戶端拒絕的 filter 字串。被拒 = 那一組靜默全空（容器建得起來、事件也收得到，
        -- 就是一顆都不進來），所以這一行是「光環整排不見」時第一個要看的地方
        if ns.auraRejectedFilters and next(ns.auraRejectedFilters) then
            local bad = {}
            for f, n in pairs(ns.auraRejectedFilters) do
                bad[#bad + 1] = ("%s×%d"):format(tostring(f):gsub("|", "||"), n)
            end
            table.sort(bad)
            p("   |cffff5555客戶端拒絕的 filter：|r" .. table.concat(bad, "  "))
        end
    end

    -- 驅散類型高亮（Elements/DispelHighlight.lua）。沒亮的時候要分得出是：開關關著、
    -- 還沒建（設定面板開著／戰鬥中會延後）、被敵我分流擋掉（敵方只看激怒），
    -- 還是容器根本不可見（沒收到光環事件）
    do
        local any = false
        for _, unitKey in ipairs(ns.FRAME_KEYS or {}) do
            local uf = ns.frames[unitKey]
            local st = uf and uf.dispelHL
            if st then
                if not any then p("  驅散類型高亮："); any = true end
                local function cstate(e)
                    if not e then return "未建" end
                    return ("visible=%s 重掃=%s"):format(tostring(e.container:IsVisible()),
                        (ns.auraPokeLog and ns.auraPokeLog[e.tag]) or "—")
                end
                p(("   %-10s 開=%s 建過%d次 待建=%s 分流=%s ｜ 減益 %s ｜ 激怒 %s"):format(
                    unitKey, tostring(uf.db.frame.dispelHighlight ~= false), st.builds or 0,
                    tostring(st.dirty),
                    ({ enrage = "可攻擊→只看激怒", debuff = "可協助→只看減益", none = "兩者皆非→都不亮" })[st.side or ""] or "—",
                    cstate(st.entries.debuff), cstate(st.entries.enrage)))
                -- 分流靠每一側外層 wrap 的動畫（藏＝hold 在播、亮＝breath 在播或都沒播）。
                -- 「分流說不亮、畫面卻亮」時看這行：hold 該播沒播 ⇒ 切換沒跑到；有播還亮 ⇒ 動畫也壓不住那一側
                local function side(kind)
                    local w = st.wraps and st.wraps[kind]
                    if not w then return "—" end
                    local ok, a = pcall(w.GetAlpha, w)
                    local ok2, ha = pcall(st[kind].GetAlpha, st[kind])
                    return ("wrap=%s holder=%s 藏=%s 呼吸=%s"):format(SafeStr(ok and a or nil), SafeStr(ok2 and ha or nil),
                        tostring(w.hold:IsPlaying()), tostring(w.breath:IsPlaying()))
                end
                p(("              減益側 %s ｜ 激怒側 %s"):format(side("debuff"), side("enrage")))
            end
        end
        if ns.DispelHighlight and ns.DispelHighlight.lastError then
            p("   |cffff5555建立失敗：|r" .. ns.DispelHighlight.lastError)
        end
    end
end

-- /muf debug 的一段：光環過濾的第一手診斷（玩家回報「減傷列跑出精煉／藥水」這類問題時要看的）
--   ① 隊伍框每個光環元件的設定值（過濾送什麼是設定決定的：篩選模式、只顯示我放的、名單筆數、顆數與大小）
--   ② 引擎實測：對自己與隊友身上每一顆增益，問引擎「這條 filter 認不認它」（C_UnitAuras.IsAuraFilteredOutByInstanceID）
--      —— 過濾在 C 端做，「某個 token 到底放行了什麼」只有這裡問得到。
-- 光環受限時（戰鬥中、副本裡）資料是秘密值、依 index 取光環會直接報錯 ⇒ 每一步都 pcall、秘密的那一顆跳過；
-- 要在城裡或野外脫戰時跑。只讀不寫，不碰任何框。
local PROBE_FILTERS = {
    { "BIG",    "HELPFUL|BIG_DEFENSIVE" },
    { "EXT",    "HELPFUL|EXTERNAL_DEFENSIVE" },
    { "EXT-B",  "HELPFUL|EXTERNAL_DEFENSIVE|!BIG_DEFENSIVE" },
    { "RIC",    "HELPFUL|RAID_IN_COMBAT" },
    { "RIC+P",  "HELPFUL|RAID_IN_COMBAT|PLAYER" },
    { "PLAYER", "HELPFUL|PLAYER" },
    { "RAID",   "HELPFUL|RAID" },
    { "CANCEL", "HELPFUL|CANCELABLE" },
}
local PROBE_MAX = 40

local function DumpAuraSettings(p, edb)
    local keys = {}
    for k in pairs(edb) do keys[#keys + 1] = tostring(k) end
    table.sort(keys)
    local parts = {}
    for _, k in ipairs(keys) do
        local v = edb[k]
        if type(v) == "table" then
            if k == "blacklist" or k == "whitelist" then
                local n = 0
                for _, on in pairs(v) do if on then n = n + 1 end end
                parts[#parts + 1] = k .. "=#" .. n
            elseif k == "cats" then
                local c = {}
                for ck, cv in pairs(v) do c[#c + 1] = tostring(ck) .. ":" .. tostring(cv) end
                table.sort(c)
                parts[#parts + 1] = "cats{" .. table.concat(c, ",") .. "}"
            end
        else
            parts[#parts + 1] = k .. "=" .. tostring(v)
        end
    end
    return table.concat(parts, " ")
end

local function ProbeUnit(p, unit)
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex and C_UnitAuras.IsAuraFilteredOutByInstanceID) then
        p("   （這個客戶端沒有 IsAuraFilteredOutByInstanceID，測不了）")
        return
    end
    local shown, skipped = 0, 0
    for i = 1, PROBE_MAX do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
        if not ok then
            p("   " .. unit .. "：讀不到光環（受限中？）" .. SafeStr(aura))
            return
        end
        if not aura then break end
        local iid, id, name = aura.auraInstanceID, aura.spellId, aura.name
        if ns.IsSecret(iid) or ns.IsSecret(id) or ns.IsSecret(name) then
            skipped = skipped + 1
        else
            local pass = {}
            for _, t in ipairs(PROBE_FILTERS) do
                local fok, out = pcall(C_UnitAuras.IsAuraFilteredOutByInstanceID, unit, iid, t[2])
                if not fok then
                    pass[#pass + 1] = t[1] .. "?"
                elseif ns.IsSecret(out) then
                    pass[#pass + 1] = t[1] .. "<secret>"
                elseif not out then
                    pass[#pass + 1] = t[1]
                end
            end
            local flags = {}
            if C_UnitAuras.AuraIsBigDefensive then
                local fok, v = pcall(C_UnitAuras.AuraIsBigDefensive, id)
                if fok and v == true then flags[#flags + 1] = "bigDef" end
            end
            if C_Spell and C_Spell.IsExternalDefensive then
                local fok, v = pcall(C_Spell.IsExternalDefensive, id)
                if fok and v == true then flags[#flags + 1] = "extDef" end
            end
            shown = shown + 1
            p(("   %-7s %-8s %-28s 通過[%s]%s"):format(unit, tostring(id), tostring(name),
                table.concat(pass, " "), #flags > 0 and (" 旗標[" .. table.concat(flags, " ") .. "]") or ""))
        end
    end
    if shown == 0 and skipped == 0 then p("   " .. unit .. "：沒有增益") end
    if skipped > 0 then p(("   %s：%d 顆是秘密值、跳過"):format(unit, skipped)) end
end

local function DebugAuraFilters(p)
    p("  光環過濾診斷：")
    -- ① 設定值：隊伍框五格共用一份設定，印一次就好（自己那格優先）
    local uf = ns.frames.partyplayer or ns.frames.party1
    local els = uf and uf.db and uf.db.elements
    if els then
        p("   隊伍框設定（" .. tostring(uf.frameKey or uf.unit) .. "）：")
        for _, name in ipairs(ns.AURA_ELEMENTS or { "buffs", "debuffs" }) do
            if type(els[name]) == "table" then
                p(("    %-10s %s"):format(name, DumpAuraSettings(p, els[name])))
            end
        end
    else
        p("   （沒有隊伍框）")
    end
    -- ② 引擎實測
    if InCombatLockdown() then
        p("   戰鬥中，跳過引擎實測（脫戰後再跑一次 /muf debug）")
        return
    end
    local legend = {}
    for _, t in ipairs(PROBE_FILTERS) do legend[#legend + 1] = t[1] .. "=" .. t[2]:gsub("|", "||") end
    p("   引擎實測（每顆增益通過哪幾條 filter）：" .. table.concat(legend, "  "))
    ProbeUnit(p, "player")
    for i = 1, 4 do
        local unit = "party" .. i
        if UnitExists(unit) then ProbeUnit(p, unit) end
    end
end

-- /muf debug 的一段：資源條
local function DebugResources(p)
    -- 資源條：這個專精/型態/天賦下，每個資源為什麼在或不在
    if ns.ResourceCandidates then
        local list, specID = ns.ResourceCandidates()
        p(("  資源條（專精 %s）：實際顯示 %s"):format(
            tostring(specID), #list > 0 and table.concat(list, ", ") or "（無）"))
        for key, why in pairs(ns.ResourceGateLog and ns.ResourceGateLog() or {}) do
            local info = ns.ResourceInfo and ns.ResourceInfo(key)
            p(("   %-16s %s  %s"):format(key, (info and info.name) or "?", why))
        end
        -- 顏色從哪來 ＋ 現在哪幾格是充能格：玩家回報「顏色不對」「看不出充能」時
        -- 這兩行就能分辨是設定問題、冷卻管理器的值、還是根本沒讀到充能索引
        if ns.ResourceFollowsCDM then
            local follow, avail = ns.ResourceFollowsCDM()
            local src = ns.ResourceCDMSource and ns.ResourceCDMSource()
            local who
            if not avail then
                who = "自己（沒有冷卻管理器插件）"
            elseif not follow then
                who = "自己（取消了跟隨）"
            else
                who = "冷卻管理器（" .. (src or "已載入、尚未就緒 ⇒ 暫用自己") .. "）"
            end
            p("   顏色來源：" .. who)
        end
        if ns.ResourceChargedDebug then
            p("   充能格：" .. (ns.ResourceChargedDebug() or "（無）"))
        end
        -- 條件規則：有幾條、從哪來、現在命中第幾條。
        -- 「規則沒成立」跟「根本沒讀到規則」在畫面上長得一模一樣，這一行是唯一分得出來的地方
        if ns.ResourceConditionDebug then
            for _, key in ipairs(list) do
                local n, src, hit = ns.ResourceConditionDebug(key)
                p(("   %-16s 條件 %d 條（來源：%s），目前命中%s"):format(
                    key, n, src, hit and ("第 " .. hit .. " 條") or "無"))
            end
        end
        if GetShapeshiftFormID then
            p("   目前型態 formID=" .. tostring(GetShapeshiftFormID()))
        end
    end
end

-- /muf debug 的一段：遭遇戰模型、首領頭像、游標下的框、召喚物框
local function DebugEncounter(p)
    -- 遭遇戰 EJ 模型表
    if ns.GetEncounterDisplays then
        local active, list, dbg = ns.GetEncounterDisplays()
        p("  遭遇戰 EJ displayID：active=" .. tostring(active)
            .. " [" .. table.concat(list, ", ") .. "]  " .. tostring(dbg))
    end
    -- ⚠ 上面那行在**戰鬥結束後**一定是 active=false []（ENCOUNTER_END 清掉了），
    -- 所以真正有用的是下面這份快照 —— 它記的是開戰／收尾當下的狀況。
    if ns.GetEncounterSnapshot then
        local snap = ns.GetEncounterSnapshot()
        p(("  └ 上次遭遇戰快照（%s）：active=%s  displayID %d 個 [%s]"):format(
            tostring(snap.when), tostring(snap.active), snap.n or 0, tostring(snap.ids)))
        p("    " .. tostring(snap.dbg))
        if (snap.n or 0) == 0 then
            p("    |cffffbb00→ 一個 displayID 都沒拿到：問題在 EJ 查詢（看上面 journalEnc 是不是 nil），"
                .. "不是模型畫不出來|r")
        end
    end
    -- 每個首領框的 3D 狀態（上面那份只講「有沒有拿到 ID」，這裡講「拿到之後畫了沒」）
    for i = 1, 5 do
        local buf = ns.frames["boss" .. i]
        local bf = buf and buf.elements and buf.elements.portrait
        if bf and bf.model then
            local fid = bf.model.GetModelFileID and bf.model:GetModelFileID()
            p(("  boss%d 頭像：顯示=%s displayID=%s(%s) 套用ok=%s fileID=%s key=%s%s"):format(
                i, tostring(buf:IsVisible()),
                tostring(bf.lastDisplayID), tostring(bf.lastDisplaySrc),
                tostring(bf.lastDisplayOK), tostring(fid), tostring(bf.modelKey),
                bf.modelFailWhy and ("  失敗=" .. tostring(bf.modelFailWhy)) or ""))
        end
    end

    -- 滑鼠底下是誰（把游標放在可疑的框上再打 /muf debug）
    local foci = GetMouseFoci and GetMouseFoci()
    if foci and foci[1] then
        local f = foci[1]
        local name = f.GetName and f:GetName()
        local parent = f.GetParent and f:GetParent()
        local pname = parent and parent.GetName and parent:GetName()
        p("  游標下的框：" .. tostring(name) .. "  parent=" .. tostring(pname))
    end

    local tf = ns.db and ns.db.units.totem and ns.db.units.totem.frame
    p("  召喚物框：" .. (ns.totemFrame
        and (ns.totemFrame:IsShown() and "顯示" or "隱藏") or "沒生成")
        .. (tf and ("  設定座標 x=" .. tostring(tf.x) .. " y=" .. tostring(tf.y)) or ""))
end

-- /muf debug 主體：照原本的順序一段一段印
------------------------------------------------------------
-- /muf debug 的輸出視窗
--
-- 以前幾百行直接印到聊天視窗：要回報得從聊天記錄一段一段選，還會被別的訊息插隊。
-- 現在收成一段文字放進可捲動的輸入框，「全選」之後 Ctrl+C 就能整份貼走。
--   * 文字是唯讀的：被輸入就還原（停用的輸入框連選取都做不到，寫法同共用層的複製框）
--   * 色碼拿掉：複製出去的是純文字，貼到別處不會夾一堆 |cff…
--   * 收集時逐個參數過 SafeStr：各段都已經自己消毒，這裡是最後一道——秘密值進了字串，
--     整段文字就變成秘密值，輸入框裡什麼都複製不了
------------------------------------------------------------
local OUT_W, OUT_H = 700, 520

local function ShowDebugWindow(text)
    local f = ns.debugWindow
    if not f then
        local W = ns.W
        f = W.CreateFrame(nil, UIParent, OUT_W, OUT_H)
        f:SetFrameStrata("DIALOG")
        f:SetPoint("CENTER", UIParent, "CENTER", -200, 0)
        MakeMovable(f)

        local title = f:CreateFontString(nil, "OVERLAY")
        title:SetFontObject(W.fontNormal)
        title:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -9)
        title:SetText("|cff4DD2FF米利頭像 debug|r　全選後 Ctrl+C 複製；拖曳空白處可移動")

        local close = W.CreateButton(f, "關閉", "normal", 60, 20)
        close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -6)
        close:SetScript("OnClick", function() f:Hide() end)

        local box = W.CreateScrollEditBox(f, OUT_W - 16, OUT_H - 44)
        box:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -34)
        local eb = box.editBox
        eb:SetScript("OnTextChanged", function(self, userInput)
            if userInput then
                self:SetText(f.text or "")
                self:SetCursorPosition(0)
            end
        end)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)

        local all = W.CreateButton(f, "全選", "primary", 60, 20)
        all:SetPoint("RIGHT", close, "LEFT", -6, 0)
        all:SetScript("OnClick", function()
            eb:SetFocus()
            eb:HighlightText()
        end)
        f.editBox, f.scroll = eb, box.scroll
        ns.debugWindow = f
    end
    f.text = text
    f.editBox:SetText(text)
    f.editBox:SetCursorPosition(0)
    if f.scroll.SetVerticalScroll then f.scroll:SetVerticalScroll(0) end
    f:Show()
    f:Raise()
end

local function Debug()
    local lines = {}
    local function p(...)
        local n = select("#", ...)
        if n == 1 then
            lines[#lines + 1] = SafeStr((...))
        else
            local parts = {}
            for i = 1, n do parts[i] = SafeStr((select(i, ...))) end
            lines[#lines + 1] = table.concat(parts, " ")
        end
    end
    -- 一段炸掉不能讓整份出不來：記一行、接著跑下一段
    local function run(fn)
        local ok, err = pcall(fn, p)
        if not ok then lines[#lines + 1] = "  （這一段輸出失敗：" .. SafeStr(err) .. "）" end
    end
    run(DebugHeader)
    run(DebugUnits)
    run(DebugElements)
    run(DebugTarget)
    run(MaxHPState)
    run(DebugRefresh)
    run(DebugPolling)
    run(DebugHealthBar)
    run(DebugCastAndAbsorb)
    run(DebugMisc)
    run(DebugAuras)
    run(DebugAuraFilters)
    run(DebugResources)
    run(DebugEncounter)
    local text = table.concat(lines, "\n")
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    ShowDebugWindow(text)
end

ns.Debug = {
    Run    = Debug,               -- /muf debug
    Secret = ShowSecretReadout,   -- /muf secret（/muf debug 也會順便開）
    Bench  = Bench,               -- /muf bench
    MaxHP  = MaxHPReport,         -- /muf maxhp [clear]
}
