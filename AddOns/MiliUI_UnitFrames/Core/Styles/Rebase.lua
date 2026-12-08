------------------------------------------------------------
-- 樣式基準與三方合併：改了樣式的數字，已經套用那款樣式的玩家自動跟上，不用再寫遷移。
-- 依賴 Core/Styles/Assemble.lua 的 Styles.Build 與 Core/Styles.lua 的 PRESERVE；由 Core/DB.lua 的 DB.Activate 呼叫。
--
-- 問題：套用樣式是把整包值寫進存檔（Styles.ApplyMany）。之後改樣式的任何數字，套用過的玩家吃不到，
-- 每次都得手寫一條值閘遷移（DB v33～v39 幾乎全是這種）。
--
-- 做法：存檔裡多留一份「這款樣式當時算出來的原樣」（udb.styleBase，基準）。啟用設定檔時用現在的程式
-- 重算一次（新基準），跟舊基準逐欄比：
--   樣式自己改了（舊基準 ≠ 新基準）而且玩家那格還等於舊基準 ⇒ 換成新值
--   玩家調過的（存檔 ≠ 舊基準）⇒ 不動
--   樣式沒改的 ⇒ 不動
-- 然後把基準換成新的。等於每一格都自動有一條「版本閘＋值閘」。
--
-- 範圍：
--   * 只管有 udb.style 的單位（套用過樣式、或全新安裝的經典）。沒套過樣式的舊玩家照舊——預設值的改動
--     仍然要手寫遷移（Core/Migrations.lua 的 PROFILE_MIGRATIONS）。
--   * 保留清單（PRESERVE：位置、顏色、開關、過濾…）的路徑不進基準、永遠不動：那些是玩家對這個框的選擇。
--     ⇒ 樣式自己帶的貼法／位置（STYLE_ANCHOR／STYLE_FORCE／STYLE_POS）改了**不會**自動跟，那種還是要遷移。
--   * 文字清單（鍵名 texts，條數由玩家決定）：整串還是樣式的原樣 ⇒ 整串換新；條數三邊一樣 ⇒ 逐條逐欄合併；
--     其餘（玩家增刪過、或樣式改了條數）⇒ 不動。
--   * 舊存檔沒有基準：第一次啟用時拿當下的樣式當基準（不改任何值），從那之後才開始自動跟。
--   * 匯出字串帶著基準一起走：匯入舊字串時，基準是匯出那一版的樣式 ⇒ 匯入後照樣補到現在。
--
-- ⚠ 以後改樣式的數字＝所有沒動過那格的玩家都會變。「這次故意不讓舊玩家跟」目前沒有開關；真有需要時
--   做成新的選項值（Styles.OPTIONS）或新樣式 id，不要在這裡加例外表。
-- ⚠ 要在 MergeDefaults **之前**跑：樣式新給的鍵，存檔還沒有（nil ＝ 舊基準也沒有）才認得出「沒動過」；
--   先補預設值的話那格已經是預設值，就被當成玩家的選擇了。
------------------------------------------------------------
local _, ns = ...

local Styles = ns.Styles
local Kit = Styles.Kit
local DeepCopy, KNOWN, SUPPORTED = Kit.DeepCopy, Kit.KNOWN, Kit.SUPPORTED

-- 數字過存檔來回可能差一點尾數，容許極小的誤差（版面數字都是整數或一兩位小數）
local EPS = 1e-6
local function Same(a, b)
    if a == b then return true end
    local ta = type(a)
    if ta ~= type(b) then return false end
    if ta == "number" then return math.abs(a - b) < EPS end
    if ta ~= "table" then return false end
    for k, v in pairs(a) do
        if not Same(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end
Styles.SameValue = Same

-- 這款樣式在這個單位上的原樣（不含保留清單的路徑）。choices ＝ 存檔裡的 udb.styleOpts
function Styles.Base(unitKey, styleId, choices)
    local u = Styles.Build(unitKey, styleId, choices)
    if not u then return nil end
    for _, path in ipairs(Styles.PRESERVE) do
        local t = u
        for i = 1, #path - 1 do
            t = type(t) == "table" and t[path[i]] or nil
        end
        if type(t) == "table" then t[path[#path]] = nil end
    end
    return u
end

-- 把「old → new 之間樣式自己的改動」套到 cur 上還沒被玩家動過的格子。回傳改了幾格
local function Merge(cur, old, new)
    local n = 0
    for k, nv in pairs(new) do
        local ov, cv = old[k], cur[k]
        if not Same(ov, nv) then
            if k == "texts" and type(nv) == "table" then
                if Same(cv, ov) then
                    cur[k] = DeepCopy(nv)
                    n = n + 1
                elseif type(cv) == "table" and type(ov) == "table" and #cv == #ov and #ov == #nv then
                    n = n + Merge(cv, ov, nv)
                end
            elseif type(nv) == "table" and type(ov) == "table" and type(cv) == "table" then
                n = n + Merge(cv, ov, nv)
            elseif type(nv) == "table" and ov == nil and type(cv) == "table" then
                -- 樣式新給的一張子表，存檔卻已經有一部分（遷移先寫了其中幾格，例如 v42 只寫 important.enabled）：
                -- 舊基準當成空表逐格併——存檔有的那幾格不動，其餘照樣式補上（不然會被 MergeDefaults 補成經典的數字）
                n = n + Merge(cv, {}, nv)
            elseif Same(cv, ov) then
                -- 一般的值；也包含「樣式新給的鍵」（存檔與舊基準都沒有）與整張子表原封不動的情況
                cur[k] = type(nv) == "table" and DeepCopy(nv) or nv
                n = n + 1
            end
        end
    end
    -- 樣式拿掉的鍵：存檔還是樣式當時給的值才跟著拿掉
    for k, ov in pairs(old) do
        if new[k] == nil and cur[k] ~= nil and Same(cur[k], ov) then
            cur[k] = nil
            n = n + 1
        end
    end
    return n
end

-- 一份設定檔的 units：每個套用過樣式的單位對一次基準。回傳 { [單位] = 改了幾格 }（沒改的不列）。
-- 每個單位各自 pcall：一款樣式算基準時炸掉不該讓整份設定檔啟用不了，錯誤記進 ns.errors（/muf debug）
function Styles.Rebase(units)
    local report = {}
    if type(units) ~= "table" then return report end
    for key, u in pairs(units) do
        if type(u) == "table" and SUPPORTED[key] then
            if KNOWN[u.style] then
                local ok, new = pcall(Styles.Base, key, u.style, u.styleOpts)
                if ok and new then
                    local old = u.styleBase
                    if type(old) == "table" and not Same(old, new) then
                        local okMerge, n = pcall(Merge, u, old, new)
                        if okMerge then
                            if n > 0 then report[key] = n end
                        else
                            ok, new = false, n
                        end
                    end
                    if ok then u.styleBase = new end
                end
                if not ok then
                    ns.errors = ns.errors or {}
                    tinsert(ns.errors, ("樣式基準 %s／%s 失敗：%s"):format(tostring(key), tostring(u.style), tostring(new)))
                end
            else
                u.styleBase = nil       -- 沒有樣式（或認不得的 id）：留著舊基準沒有意義
            end
        end
    end
    Styles.lastRebase = report
    return report
end

------------------------------------------------------------
-- 一份設定檔對基準（DB.Activate 叫的入口）
--
-- 重算 12 個單位的樣式要幾毫秒，而絕大多數登入樣式根本沒變 ⇒ 設定檔記一個簽章（插件版本＋DB 版本，
-- p.styleSig），簽章沒變、而且每個套過樣式的單位都有基準，就整段跳過。
--   * 版本號沒 bump 期間改了樣式（開發中、或玩家在兩次發佈之間拉 master）⇒ 先不跟，等版本號變了那次登入
--     才跟：基準還是上次對過的那份，三方合併照樣正確，只是晚一點。開發時要立刻看到用 `/muf rebase`。
--   * 匯入的設定檔沒有簽章（Share.Import 只帶 global／units）⇒ 一定會對。
--   * 少了基準的單位（舊存檔第一次、或別的路徑寫進來的）⇒ 不管簽章，照對。
------------------------------------------------------------
local function Signature()
    return tostring(ns.VERSION) .. "/" .. tostring(ns.DB_VERSION)
end

local function MissingBase(units)
    for key, u in pairs(units) do
        if type(u) == "table" and SUPPORTED[key] and KNOWN[u.style] and type(u.styleBase) ~= "table" then
            return true
        end
    end
    return false
end

-- 回傳 Styles.Rebase 的報表；跳過時回 nil（Styles.lastRebaseSkipped ＝ true，給 /muf debug）
function Styles.RebaseProfile(p, force)
    if type(p) ~= "table" or type(p.units) ~= "table" then return nil end
    local sig = Signature()
    if not force and p.styleSig == sig and not MissingBase(p.units) then
        Styles.lastRebaseSkipped = true
        return nil
    end
    Styles.lastRebaseSkipped = false
    local report = Styles.Rebase(p.units)
    p.styleSig = sig
    return report
end
