------------------------------------------------------------
-- 外部計時倉：別的首領插件自己的計時（DBM／BigWigs／EXBoss）與 MRT 統計的預測
--
-- 暴雪時間軸上的事件在 Events.lua；這裡收的是「不在暴雪時間軸上、但玩家想一起看」的計時。
-- 一個來源一支轉接器（Timeline/Sources/*.lua），轉接器只做兩件事：
--   * 把對方的計時翻成記錄丟進來（Upsert／Remove／RemoveAll）
--   * 來源被取消勾選時停掉自己的監聽或輪詢（Stop），這裡順手清空那個來源的記錄
--
-- 記錄欄位：
--   key       "<來源>:<id>"（字串，不會跟暴雪的數字事件 ID 撞）
--   source    dbm／bigwigs／exboss／mrt（＝畫面項目的 kind）
--   name／icon  可能是秘密值：只存、只往下傳給 SetText／SetTexture
--   spell     明文法術 ID、"pull"（開怪倒數，各家互相合併用）或 nil
--   duration  總長（明文）
--   expires   GetTime 基準的到期時間；暫停時看 pausedRem
--   nativeID  對應的暴雪時間軸事件 ID（明文數字）或 nil
--   hold      到 0 之後要不要留著當「排隊中」（最多 HOLD_MAX 秒）
--   trash     是不是小怪計時（轉接器給 data.trash；給 nil 就看「收進來那一刻有沒有在打首領」，
--             開怪倒數一律不算）：只在五人副本裡有差，決定這筆看「地城首領」還是「地城小怪」那一格
--
-- 依場景分開勾（db.display.external[場景][來源]）：
--   raid     團隊副本，以及五人副本以外的所有地方（野外、探究、事件）
--   dungeon  五人副本裡、不是小怪計時的
--   trash    五人副本裡的小怪計時（MRT 只有首領戰資料，沒有這一格）
-- 轉接器在「任何一格有勾」時就啟動；每筆畫不畫看「目前場景＋這筆是不是小怪」對到的那一格。
-- 目前場景在進世界／換區域時算好存起來（不每幀問 IsInInstance），變了就重算合併、通知畫面。
--
-- 合併（勾了好幾個來源時一個技能只畫一條）：見 Evaluate。
-- ⚠ HasAny 與 Collect 共用 Evaluate 的結果：顯示與否跟畫什麼一定要同一套條件
--   （以前分成兩套，脫戰時畫面上留了一條空刻度）。
------------------------------------------------------------
local _, ns = ...

local S = ns.Secret

ns.Sources = {}
local SRC = ns.Sources

-- 時間取優先順序高的那筆（數字小的贏）
SRC.PRIORITY = { blizzard = 1, bigwigs = 2, dbm = 3, exboss = 4, mrt = 5 }
-- 設定頁與清單的排列順序
SRC.ORDER = { "dbm", "bigwigs", "exboss", "mrt" }
-- 畫面上名稱前的灰色標籤（插件名，不翻譯）
SRC.LABEL = { dbm = "DBM", bigwigs = "BigWigs", exboss = "EXBoss", mrt = "MRT" }
-- 藏得了原本計時條的來源（EXBoss 不代藏：請玩家到它自己的設定關掉）
SRC.HIDE_ORDER = { "dbm", "bigwigs" }

local MERGE_WINDOW = 1.5   -- 秒：兩筆到期時間差這麼多以內算同一次施放
local MRT_WINDOW   = 4.0   -- 秒：MRT 的預測比較會漂，讓位放寬
local HOLD_MAX     = 15    -- 秒：到 0 之後最多排隊多久
local SWEEP_EVERY  = 0.2

local PRIORITY = SRC.PRIORITY
local MRT_PRIO = PRIORITY.mrt

local records  = {}   -- [key] = rec
local count    = 0
local adapters = {}   -- [source] = { Installed, Start, Stop, Active }
local running  = {}   -- [source] = true：轉接器已啟動

local dirty = true
local batching, batchedFire = false, false
local function Changed()
    dirty = true
    if batching then
        batchedFire = true
    else
        ns.Fire("TimelineChanged")
    end
end

-- 一次改很多筆（MRT 開戰時一口氣放上整場的預測）：畫面只通知一次
function SRC.Batch(fn, ...)
    if batching then return fn(...) end
    batching, batchedFire = true, false
    local ok, err = pcall(fn, ...)
    batching = false
    if batchedFire then
        batchedFire = false
        ns.Fire("TimelineChanged")
    end
    if not ok then error(err, 0) end
end

------------------------------------------------------------
-- 記錄
------------------------------------------------------------
local FIELDS = { "name", "icon", "spell", "duration", "expires", "paused", "pausedRem", "nativeID", "hold", "module" }

-- 現在是不是在打首領（判斷「查不到是不是小怪」的計時用）
function SRC.InEncounter()
    if ns.Identify and ns.Identify.Fight() then return true end
    return S.ToBool(S.SafeCall(IsEncounterInProgress)) == true
end

function SRC.Key(source, id)
    return source .. ":" .. tostring(id)
end

function SRC.Get(source, id)
    return records[SRC.Key(source, id)]
end

-- 外部記錄對到的暴雪事件還沒有名稱，就拿這筆的明文名稱補上（DBM 與 MRT 走 Identify 自己的路、受辨識設定管）
local function Fill(rec)
    local nid = rec.nativeID
    if not nid or rec.filled == nid then return end
    if rec.source == "dbm" or rec.source == "mrt" then return end
    local text = S.PlainText(rec.name)
    if not text then return end
    local brec = ns.Events.Get(nid)
    if not brec or brec.kind ~= "blizzard" then return end
    rec.filled = nid
    ns.Identify.Offer(brec, {
        name = text,
        spell = type(rec.spell) == "number" and rec.spell or nil,
        icon = S.PlainNumber(rec.icon) or S.PlainText(rec.icon),
        source = rec.source,
    })
end

-- data 的欄位整份蓋過去（沒給的欄位清成 nil）。新增或結構有變才通知畫面
function SRC.Upsert(source, id, data)
    local key = SRC.Key(source, id)
    local rec = records[key]
    local isNew = rec == nil
    if isNew then
        -- 收進來那一刻不在首領戰裡：轉接器分不出來時當小怪計時
        rec = { key = key, source = source, added = GetTime(), outside = not SRC.InEncounter() }
        records[key] = rec
        count = count + 1
    end
    local wasPaused, wasNative, wasTrash = rec.paused, rec.nativeID, rec.trash
    for _, f in ipairs(FIELDS) do rec[f] = data[f] end
    -- ⚠ 不能寫成 `data.trash ~= nil and data.trash or rec.outside`：false 會被吃掉
    if rec.spell == "pull" then
        rec.trash = false
    elseif data.trash ~= nil then
        rec.trash = data.trash and true or false
    else
        rec.trash = rec.outside
    end
    rec.miss = nil
    if rec.nativeID ~= wasNative then rec.filled = nil end
    Fill(rec)
    if isNew or wasPaused ~= rec.paused or wasNative ~= rec.nativeID or wasTrash ~= rec.trash then
        Changed()
    else
        dirty = true
    end
    SRC.Wake()
    return rec, isNew
end

function SRC.Remove(source, id)
    local key = SRC.Key(source, id)
    if records[key] then
        records[key] = nil
        count = count - 1
        Changed()
    end
end

-- pred(rec) 回傳 true 的才刪；沒給就整個來源清空
function SRC.RemoveAll(source, pred)
    local any = false
    for key, rec in pairs(records) do
        if rec.source == source and (not pred or pred(rec)) then
            records[key] = nil
            count = count - 1
            any = true
        end
    end
    if any then Changed() end
end

function SRC.SetPaused(source, id, paused)
    local rec = SRC.Get(source, id)
    if not rec or (rec.paused and true or false) == (paused and true or false) then return end
    local now = GetTime()
    if paused then
        rec.pausedRem = rec.expires - now
        rec.paused = true
    else
        rec.expires = now + (rec.pausedRem or 0)
        rec.paused, rec.pausedRem = nil, nil
    end
    Changed()
end

-- 剩餘秒數改了（DBM 的延長／縮短）
function SRC.SetRemaining(source, id, rem, total)
    local rec = SRC.Get(source, id)
    if not rec then return end
    if rec.paused then rec.pausedRem = rem else rec.expires = GetTime() + rem end
    if total then rec.duration = total end
    Changed()
end

function SRC.SetNative(source, id, nativeID)
    local rec = SRC.Get(source, id)
    if not rec or rec.nativeID == nativeID then return end
    rec.nativeID, rec.filled = nativeID, nil
    Fill(rec)
    Changed()
end

function SRC.Iterate()
    return pairs(records)
end

function SRC.Count(source)
    local n = 0
    for _, rec in pairs(records) do
        if rec.source == source then n = n + 1 end
    end
    return n
end

local function Remaining(rec, now)
    if rec.paused then return rec.pausedRem or 0 end
    return (rec.expires or now) - now
end
SRC.Remaining = Remaining

------------------------------------------------------------
-- 轉接器
------------------------------------------------------------
function SRC.Register(source, adapter)
    adapters[source] = adapter
end

------------------------------------------------------------
-- 場景與勾選
------------------------------------------------------------
SRC.CELLS = { "raid", "dungeon", "trash" }

-- 這一格有沒有這個來源（MRT 只有首領戰資料，沒有小怪那一格）
function SRC.HasCell(cell, source)
    return not (cell == "trash" and source == "mrt")
end

local scene = "raid"      -- raid／dungeon：進世界、換區域時算好存著

local function ComputeScene()
    local _, itype = S.SafeCall(IsInInstance)
    return S.PlainText(itype) == "party" and "dungeon" or "raid"
end

function SRC.Scene()
    return scene
end

function SRC.SceneLabel()
    local L = ns.L
    return scene == "dungeon" and L["Dungeon"] or L["Raid or outside dungeons"]
end

function SRC.HideStateLabel(state)
    local L = ns.L
    if state == "yes" then return L["yes"] end
    if state == "waiting" then return L["waiting for its bars"] end
    return L["no"]
end

-- 這一格勾了沒（存檔沒有那一格就當沒勾）
function SRC.Allowed(cell, source)
    if not SRC.HasCell(cell, source) then return false end
    local ext = ns.db and ns.db.display and ns.db.display.external
    local row = type(ext) == "table" and ext[cell]
    return type(row) == "table" and row[source] == true or false
end

-- 任何一格有勾：轉接器要不要啟動
function SRC.EnabledAnywhere(source)
    for _, cell in ipairs(SRC.CELLS) do
        if SRC.Allowed(cell, source) then return true end
    end
    return false
end

-- 目前場景有沒有勾（五人副本裡首領、小怪任一格都算）：藏原條、清單標示用
function SRC.EnabledHere(source)
    if scene == "dungeon" then
        return SRC.Allowed("dungeon", source) or SRC.Allowed("trash", source)
    end
    return SRC.Allowed("raid", source)
end

-- 這筆記錄在它所屬的那一格有沒有勾
local function RecordCell(rec)
    if scene == "dungeon" then return rec.trash and "trash" or "dungeon" end
    return "raid"
end
SRC.RecordCell = RecordCell

local function RecordEnabled(rec)
    return SRC.Allowed(RecordCell(rec), rec.source)
end

local function Installed(source)
    local a = adapters[source]
    return a and a.Installed and a.Installed() or false
end
SRC.Installed = Installed

------------------------------------------------------------
-- 藏對方原本的計時條（db.display.hideNative[來源]）
-- 選項開著、時間軸本身啟用、而且那個來源在目前場景有勾，三個都成立才藏；任何一個不成立就還原。
-- 怎麼藏是轉接器的事（adapter.SetHidden(want)、adapter.HideState() → 有沒有藏住）
------------------------------------------------------------
function SRC.HideWanted(source)
    local d = ns.db and ns.db.display
    if not d or not d.enabled then return false end
    local h = d.hideNative
    if type(h) ~= "table" or h[source] ~= true then return false end
    return SRC.EnabledHere(source) and Installed(source)
end

function SRC.RefreshHide()
    if not ns.db then return end
    for source, a in pairs(adapters) do
        if a.SetHidden then xpcall(a.SetHidden, ns.ReportError, SRC.HideWanted(source)) end
    end
end

-- /mbt check 與一般分頁用：選項開沒開、實際有沒有藏住（"yes"／"no"／"waiting"）
function SRC.HideStatus(source)
    local d = ns.db and ns.db.display
    local on = d and type(d.hideNative) == "table" and d.hideNative[source] == true or false
    local a = adapters[source]
    local state = a and a.HideState and a.HideState() or "no"
    return on, state
end

-- 勾選狀態、目標插件載入與否改變時叫：該開的開、該關的關（關掉時清空那個來源的記錄）
function SRC.Refresh()
    if not ns.db then return end
    dirty = true        -- 勾選改了：合併結果要重算（filter 是同一支函式，快取認不出來）
    scene = ComputeScene()
    for source, a in pairs(adapters) do
        local want = SRC.EnabledAnywhere(source) and Installed(source)
        if want and not running[source] then
            local ok = xpcall(a.Start, ns.ReportError)
            running[source] = ok or nil
        elseif not want and running[source] then
            running[source] = nil
            xpcall(a.Stop, ns.ReportError)
            SRC.RemoveAll(source)
        end
    end
    SRC.RefreshHide()
end

-- 進世界、換區域：場景變了就重算合併並通知畫面；藏原條每次都重新判斷（對方的條可能剛建好）
function SRC.UpdateScene()
    if not ns.db then return end
    local now = ComputeScene()
    if now ~= scene then
        scene = now
        Changed()
        ns.Fire("SourceSceneChanged", scene)
    end
    SRC.RefreshHide()
end

function SRC.Running(source)
    return running[source] == true
end

-- /mbt check 與一般分頁用：任一格有勾、已安裝、轉接器有沒有掛上、目前場景有沒有勾
function SRC.Status(source)
    local a = adapters[source]
    local active = running[source] == true
    if active and a and a.Active then active = a.Active() and true or false end
    return SRC.EnabledAnywhere(source), Installed(source), active, SRC.EnabledHere(source)
end

------------------------------------------------------------
-- 合併
--
-- 每筆外部記錄依序判斷：
--   0. 自身：這筆在目前場景所屬的那一格有勾（RecordCell）、還沒過期（排隊中的最多 HOLD_MAX 秒）、玩家沒設「在時間軸上隱藏」這個法術
--   1. 同一個暴雪事件：nativeID 指到的暴雪記錄畫得出來 → 不畫（暴雪那條就是它）；
--      編輯模式的示範事件、玩家藏掉的技能一律不畫；暴雪沒勾就畫外部這筆
--   2. 外部對外部：nativeID 相同，或法術相同而且到期時間差 MERGE_WINDOW 內 → 只畫優先順序高的
--   3. 外部對已認出的暴雪事件：法術等於 rec.ident.spell、到期時間差 MERGE_WINDOW 內 → 不畫
--   4. MRT 的預測：上面 2、3 的時間差放寬到 MRT_WINDOW
-- 比的對象只看「自身條件成立」的那筆（所以在目前場景沒勾、畫不出來的記錄不會讓別人讓位），不看它自己有沒有被併掉：被併掉代表有更高順位的在畫，
-- 一路往上總會停在某一條畫出來的（暴雪或最高順位的外部記錄）。
--
-- 同一幀（GetTime 不變）、同一個 filter、資料沒變就沿用上次結果：
-- Screen 一幀裡會先問 HasAny 再 Collect。
------------------------------------------------------------
local stampT, stampF

-- 法術 → 這一幀有哪些「即時記錄」（暴雪已認出的＋外部的）：優先順序與到期時間的平行陣列
local idxN, idxPrio, idxDue = {}, {}, {}
local byNative = {}      -- [暴雪事件 ID] = 這一幀優先順序最高的外部記錄

local function IndexAdd(spell, prio, due)
    local n = (idxN[spell] or 0) + 1
    idxN[spell] = n
    local p, d = idxPrio[spell], idxDue[spell]
    if not p then
        p, d = {}, {}
        idxPrio[spell], idxDue[spell] = p, d
    end
    p[n], d[n] = prio, due
end

local function IsHidden(spell)
    local A = ns.Abilities
    return type(spell) == "number" and A and A.IsHiddenSpell(spell) or false
end

-- ⚠ 外部來源不走 filter（Screen.Filter 只管暴雪／自己／其他插件三種）：存檔可能還留著
--   舊版的 sources.dbm 之類，拿 kind 去問會誤判
local function Alive(rec, now)
    if not RecordEnabled(rec) then return false end
    local rem = Remaining(rec, now)
    rec.rem = rem
    if rem <= 0 and not rec.paused then
        if not rec.hold or rem < -HOLD_MAX then return false end
    end
    if IsHidden(rec.spell) then return false end
    return true
end

function SRC.Evaluate(filter)
    local now = GetTime()
    if not dirty and stampT == now and stampF == filter then return end
    stampT, stampF, dirty = now, filter, false
    if count == 0 then return end

    local E = ns.Events
    for k in pairs(idxN) do idxN[k] = 0 end
    wipe(byNative)

    -- 暴雪已認出、而且畫得出來的
    for id, brec in E.Iterate() do
        local spell = brec.ident and brec.ident.spell
        if type(spell) == "number" and E.Drawable(brec, filter) then
            local rem = S.PlainNumber(S.SafeCall(C_EncounterTimeline.GetEventTimeRemaining, id))
            if rem then IndexAdd(spell, PRIORITY.blizzard, now + rem) end
        end
    end

    -- 外部記錄的自身條件
    for _, rec in pairs(records) do
        local alive = Alive(rec, now)
        rec.alive, rec.drawn = alive, false
        if alive then
            rec.due = now + rec.rem
            local prio = PRIORITY[rec.source] or MRT_PRIO
            rec.prio = prio
            -- MRT 的預測不是「即時記錄」，別人不會因為它讓位（它本來就最低順位）
            if rec.spell ~= nil and prio < MRT_PRIO then IndexAdd(rec.spell, prio, rec.due) end
            local nid = rec.nativeID
            if nid then
                local best = byNative[nid]
                if not best or prio < best.prio then byNative[nid] = rec end
            end
        end
    end

    -- 決定畫不畫
    for _, rec in pairs(records) do
        if rec.alive then
            local drawn = true
            local nid = rec.nativeID
            if nid then
                local brec = E.Get(nid)
                if brec then
                    if brec.kind == "editmode" or E.Drawable(brec, filter)
                        or (brec.ident and IsHidden(brec.ident.spell)) then
                        drawn = false
                    end
                end
                if drawn and byNative[nid] ~= rec then drawn = false end
            end
            local spell = rec.spell
            if drawn and spell ~= nil then
                local n = idxN[spell] or 0
                if n > 0 then
                    local window = rec.prio == MRT_PRIO and MRT_WINDOW or MERGE_WINDOW
                    local p, d = idxPrio[spell], idxDue[spell]
                    for i = 1, n do
                        if p[i] < rec.prio and math.abs(d[i] - rec.due) <= window then
                            drawn = false
                            break
                        end
                    end
                end
            end
            rec.drawn = drawn
        end
    end
end

function SRC.HasAny(filter)
    if count == 0 then return false end
    SRC.Evaluate(filter)
    for _, rec in pairs(records) do
        if rec.drawn then return true end
    end
    return false
end

-- 接在 Events.Collect 產出的 n 項後面；回傳新的 n。欄位同 Events.Collect
local itemPool = {}

function SRC.Collect(out, n, filter)
    if count == 0 then return n end
    SRC.Evaluate(filter)
    local m = 0
    for _, rec in pairs(records) do
        if rec.drawn then
            m = m + 1
            local it = itemPool[m]
            if not it then
                it = {}
                itemPool[m] = it
            end
            local rem = rec.rem
            -- id 只給確定是暴雪事件的（Display 拿它貼職責／致命小圖示）
            it.key, it.id, it.kind, it.owner = rec.key, rec.nativeID, rec.source, nil
            it.name, it.icon, it.color = rec.name, rec.icon, nil
            it.rem, it.duration = rem, rec.duration
            it.paused = rec.paused and true or false
            it.queued = rem <= 0 and not it.paused
            it.mock = nil
            n = n + 1
            out[n] = it
        end
    end
    return n
end

------------------------------------------------------------
-- 過期的掃掉：沒有記錄時整個停（框藏起來就不跑 OnUpdate）
------------------------------------------------------------
local sweeper = CreateFrame("Frame")
sweeper:Hide()
local acc = 0

local function Sweep()
    local now = GetTime()
    local any = false
    for key, rec in pairs(records) do
        if not rec.paused then
            local rem = Remaining(rec, now)
            if (rem <= 0 and not rec.hold) or rem < -HOLD_MAX then
                records[key] = nil
                count = count - 1
                any = true
            end
        end
    end
    if any then Changed() end
    if count == 0 then sweeper:Hide() end
end

sweeper:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < SWEEP_EVERY then return end
    acc = 0
    xpcall(Sweep, ns.ReportError)
end)

function SRC.Wake()
    if count > 0 and not sweeper:IsShown() then
        acc = 0
        sweeper:Show()
    end
end

------------------------------------------------------------
-- 暴雪事件晚於外部記錄到：回頭補名稱；任何時間軸變動都讓合併結果重算
------------------------------------------------------------
ns.RegisterCallback("TimelineEventAdded", "sources", function(brec)
    if count == 0 then return end
    for _, rec in pairs(records) do
        if rec.nativeID == brec.id then
            rec.filled = nil
            Fill(rec)
        end
    end
end)

ns.RegisterCallback("TimelineChanged", "sources", function()
    dirty = true
end)

ns.RegisterCallback("Init", "sources", SRC.Refresh)

-- 目標插件比我們晚載入（或按需載入）：載入後重新判斷一次
local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGIN")
-- 場景：進世界、換區域
loader:RegisterEvent("PLAYER_ENTERING_WORLD")
loader:RegisterEvent("ZONE_CHANGED_NEW_AREA")
loader:SetScript("OnEvent", function(_, event)
    if not ns.db then return end
    if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        SRC.UpdateScene()
    else
        SRC.Refresh()
    end
end)
