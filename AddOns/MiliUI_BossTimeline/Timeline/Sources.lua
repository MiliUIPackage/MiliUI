------------------------------------------------------------
-- 外部計時倉：別的首領插件自己的計時（DBM／BigWigs／EXBoss）與 MRT 統計的預測
--
-- 暴雪時間軸上的事件在 Events.lua；這裡收的是「不在暴雪時間軸上、但玩家想一起看」的計時。
-- 一個來源一支轉接器（Timeline/Sources/*.lua），轉接器只做兩件事：
--   * 把對方的計時翻成記錄丟進來（Upsert／Remove／RemoveAll）
--   * 目前場景用不到這個來源時停掉自己的監聽或輪詢（Stop），這裡順手清空那個來源的記錄
--
-- 記錄欄位：
--   key       "<來源>:<id>"（字串，不會跟暴雪的數字事件 ID 撞）
--   source    dbm／bigwigs／exboss／mrt（＝畫面項目的 kind）
--   name／icon  可能是秘密值：只存、只往下傳給 SetText／SetTexture
--   spell     明文法術 ID、"pull"（開怪倒數，各家互相合併用）或 nil
--   count     第幾次（明文正整數）或 nil：轉接器給的計數欄位，沒有就從明文文字尾端的「(N)」解析（TrailingCount）。
--             只給「外部來源顯示法術原名」用（origName＝法術名 (N)，見 OrigName）
--   keepName  true＝就算有法術 ID 也不換成法術原名（DBM 的階段／過場計時：ID 是轉階段的法術，文字「第二階段」才有用）
--   duration  總長（明文）
--   expires   GetTime 基準的到期時間；暫停時看 pausedRem
--   nativeID  對應的暴雪時間軸事件 ID（明文數字）或 nil
--   hold      到 0 之後要不要留著當「排隊中」（最多 HOLD_MAX 秒）
--   trash     是不是小怪計時（轉接器給 data.trash；給 nil 就看「收進來那一刻有沒有在打首領」，
--             開怪倒數一律不算）：只在五人副本裡有差，決定這筆看「地城首領」還是「地城小怪」那一格
--
-- 每個場景可以同時用好幾個外部來源（2026-12-13 起多選；之前是一格一個下拉 sourcePick）：
--   db.display.sourceOn[格][來源]  勾了沒＝「願意用」，對應插件有安裝才生效（之後才裝也自動生效，不需要「自動」）
--   db.display.sourceOrder[格]     玩家排的順序（陣列，不含 MRT）：越前面越優先，同一個技能合併時採用它的時間
--   raid     團隊副本，以及五人副本以外的所有地方（野外、探究、事件）
--   dungeon  五人副本裡、不是小怪計時的
--   trash    五人副本裡的小怪計時（MRT 只有首領戰資料，沒有這一格）
-- 每一格「實際用哪些」看 Used（勾了而且有安裝的，照玩家的順序；MRT 是預測，永遠排最後）。
-- 轉接器只在「目前場景有任何一格用到它」時啟動（地城看首領、小怪兩格）；
-- 每筆畫不畫看「這筆所屬的那一格（RecordCell）有沒有用它的來源」。
-- 目前場景在進世界／換區域時算好存起來（不每幀問 IsInInstance），變了就重新判斷轉接器、重算合併、通知畫面。
--
-- 合併（暴雪對外部；地城首領與小怪用了不同來源時的外部對外部）：見 Evaluate。
-- ⚠ HasAny 與 Collect 共用 Evaluate 的結果：顯示與否跟畫什麼一定要同一套條件
--   （以前分成兩套，脫戰時畫面上留了一條空刻度）。
------------------------------------------------------------
local _, ns = ...

local S = ns.Secret

ns.Sources = {}
local SRC = ns.Sources

-- 合併時時間取優先順序高的那筆（數字小的贏）：暴雪 1、外部來源＝它在那一格的名次＋1（見 Used）、MRT 固定最後。
-- TIEBREAK 只在名次相同時分高下（地城首領與小怪兩格各自的第一名碰在一起），加在名次後面的小數
local BLIZZARD_PRIO = 1
local MRT_PRIO      = 99
local TIEBREAK      = { bigwigs = 0.1, dbm = 0.2, exboss = 0.3 }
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
local FIELDS = { "name", "icon", "spell", "count", "keepName", "duration", "expires", "paused", "pausedRem", "nativeID", "hold", "module" }

------------------------------------------------------------
-- 法術原名（db.display.originalNames）
-- 外部來源的文字常是作者自取的提示名；開關開著時，有明文法術 ID 且查得到法術名的改顯示「法術名 (N)」。
-- 組好的字串快取在 rec.origName（origDone＝算過了），spell／count 改了才作廢；開關關著完全不算。
------------------------------------------------------------
local spellNames = {}   -- [法術 ID] = 名稱，或 false（查不到：nil、空字串、秘密值）

local function SpellName(id)
    local v = spellNames[id]
    if v == nil then
        local name = C_Spell and S.PlainText(S.SafeCall(C_Spell.GetSpellName, id))
        v = (name and name ~= "") and name or false
        spellNames[id] = v
    end
    return v or nil
end

-- 明文文字尾端的計數：「(2)」或全形「（2）」（只認純數字；(1/3)、(左) 不算）。秘密值、非字串回 nil
-- ⚠ 全形括號是多位元組，只能當字面序列比對，不能放進 []
function SRC.TrailingCount(text)
    text = S.PlainText(text)
    if not text then return end
    local n = text:match("%((%d+)%)%s*$") or text:match("（(%d+)）%s*$")
    return n and tonumber(n) or nil
end

-- 計數只收明文正整數
local function NormCount(c)
    c = S.PlainNumber(c)
    if c and c > 0 and c == math.floor(c) then return c end
end

local function OrigName(rec)
    if not rec.origDone then
        rec.origDone = true
        local spell = rec.spell
        -- keepName：轉接器說這條的文字比法術名有用（階段、過場這類），不換
        local name = not rec.keepName and type(spell) == "number" and SpellName(spell) or nil
        if name and rec.count then name = ("%s (%d)"):format(name, rec.count) end
        rec.origName = name
    end
    return rec.origName
end

-- 名稱改了（DBM_TimerUpdateName）：計數跟著換，原名快取作廢
function SRC.Rename(rec, name, cnt)
    rec.name = name
    rec.count = NormCount(cnt)
    rec.origDone, rec.origName = nil, nil
end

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
    local wasSpell, wasCount = rec.spell, rec.count
    for _, f in ipairs(FIELDS) do rec[f] = data[f] end
    rec.count = NormCount(rec.count)
    if isNew or rec.spell ~= wasSpell or rec.count ~= wasCount then
        rec.origDone, rec.origName = nil, nil
    end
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
-- 場景與每一格的來源
------------------------------------------------------------
SRC.CELLS = { "raid", "dungeon", "trash" }

-- 預設的順序（玩家沒排過、或存檔裡的順序缺項時用）。MRT 不在裡面：它是預測，永遠排最後
SRC.DEFAULT_ORDER = {
    raid    = { "bigwigs", "dbm", "exboss" },
    dungeon = { "exboss", "bigwigs", "dbm" },
    trash   = { "exboss", "dbm", "bigwigs" },
}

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

-- 目前場景用得到的格子
local SCENE_CELLS = { raid = { "raid" }, dungeon = { "dungeon", "trash" } }
function SRC.SceneCells()
    return SCENE_CELLS[scene]
end

function SRC.SceneLabel()
    local L = ns.L
    return scene == "dungeon" and L["Dungeon"] or L["Raid or outside dungeons"]
end

function SRC.CellLabel(cell)
    local L = ns.L
    if cell == "dungeon" then return L["Dungeon bosses"] end
    if cell == "trash" then return L["Dungeon trash"] end
    return L["Raids"]
end

-- 來源的顯示名稱（插件名不翻）
function SRC.SourceLabel(source)
    if source == "mrt" then return ns.L["MRT timeline (prediction)"] end
    return SRC.LABEL[source] or tostring(source)
end

function SRC.HideStateLabel(state)
    local L = ns.L
    if state == "yes" then return L["yes"] end
    if state == "waiting" then return L["waiting for its bars"] end
    return L["no"]
end

local function Installed(source)
    local a = adapters[source]
    return a and a.Installed and a.Installed() or false
end
SRC.Installed = Installed

-- 這一格的順序（不含 MRT）：存檔裡認得的、不重複的照玩家排的，缺的照預設順序補在後面。
-- 回傳的是新表，呼叫端可以改（設定頁拖曳時就是改完整張寫回去）
function SRC.Order(cell)
    local d = ns.db and ns.db.display
    local t = d and type(d.sourceOrder) == "table" and d.sourceOrder[cell]
    local out, seen = {}, {}
    if type(t) == "table" then
        for i = 1, #t do
            local v = t[i]
            if type(v) == "string" and TIEBREAK[v] and not seen[v] then
                seen[v] = true
                out[#out + 1] = v
            end
        end
    end
    for _, v in ipairs(SRC.DEFAULT_ORDER[cell]) do
        if not seen[v] then out[#out + 1] = v end
    end
    return out
end

-- 這一格有沒有勾這個來源（勾＝願意用，不管裝了沒）
function SRC.IsOn(cell, source)
    if not SRC.HasCell(cell, source) then return false end
    local d = ns.db and ns.db.display
    local t = d and type(d.sourceOn) == "table" and d.sourceOn[cell]
    return type(t) == "table" and t[source] == true
end

-- 解析快取：[格] = { list = 實際使用的來源（依序）, prio = { [來源] = 合併優先順序 }, ticked = 勾了幾個 }。
-- 勾選、順序、安裝狀態只會在 Refresh（設定改了、插件載入）與 UpdateScene 時變，所以在那裡清掉
local resolved = {}
local EMPTY = { list = {}, prio = {}, ticked = 0 }

local function Compute(cell)
    local r = { list = {}, prio = {}, ticked = 0 }
    for _, src in ipairs(SRC.Order(cell)) do
        if SRC.IsOn(cell, src) then
            r.ticked = r.ticked + 1
            if Installed(src) then
                local n = #r.list + 1
                r.list[n] = src
                r.prio[src] = BLIZZARD_PRIO + n + TIEBREAK[src]
            end
        end
    end
    if SRC.IsOn(cell, "mrt") then
        r.ticked = r.ticked + 1
        if Installed("mrt") then
            r.list[#r.list + 1] = "mrt"
            r.prio.mrt = MRT_PRIO
        end
    end
    return r
end

local function Resolved(cell)
    local r = resolved[cell]
    if not r then
        if not ns.db then return EMPTY end
        r = Compute(cell)
        resolved[cell] = r
    end
    return r
end

-- 這一格實際使用的來源（依優先順序；空表＝不用外部來源）。回傳的是快取，不要改
function SRC.Used(cell)
    return Resolved(cell).list
end

-- 這一格有沒有用這個來源
function SRC.Uses(cell, source)
    return Resolved(cell).prio[source] ~= nil
end

-- 這個來源在目前場景有沒有被用到（地城首領、小怪任一格都算）：轉接器啟動、清單標示用（藏原條看 AnyUsedHere）
function SRC.UsedHere(source)
    for _, cell in ipairs(SCENE_CELLS[scene]) do
        if SRC.Uses(cell, source) then return true end
    end
    return false
end

-- 設定頁與 /mbt check 的「目前實際使用」那一句
function SRC.Describe(cell)
    local L = ns.L
    local r = Resolved(cell)
    if #r.list > 0 then
        local names = {}
        for i, src in ipairs(r.list) do names[i] = SRC.SourceLabel(src) end
        return L["Currently using: %s"]:format(table.concat(names, " > "))
    end
    if r.ticked > 0 then return L["None of the ticked sources is installed: only Blizzard's entries show."] end
    return L["Nothing ticked here: only Blizzard's entries show."]
end

-- 這筆記錄屬於哪一格
local function RecordCell(rec)
    if scene == "dungeon" then return rec.trash and "trash" or "dungeon" end
    return "raid"
end
SRC.RecordCell = RecordCell

-- 這筆在它那一格的合併優先順序；nil＝那一格沒用它的來源（不畫）
local function RecordPrio(rec)
    return Resolved(RecordCell(rec)).prio[rec.source]
end

-- 目前場景有沒有任何一格用到外部來源（不管是哪一個；MRT 也算）：藏原條用
function SRC.AnyUsedHere()
    for _, cell in ipairs(SCENE_CELLS[scene]) do
        if #Resolved(cell).list > 0 then return true end
    end
    return false
end

------------------------------------------------------------
-- 藏 DBM／BigWigs 原本的計時條（db.display.hideNativeBars，一個開關管兩家）
-- 跟「資料由誰提供」脫鉤：時間軸本身啟用、開關開著、那個插件有裝、而且目前場景至少有一格
-- 用到外部來源（任何來源都算，不必是它自己）就藏；任何一個不成立就還原。
-- 目前場景每一格都沒用到來源（什麼都沒勾，或勾的都沒裝）＝時間軸沒在接管外部計時，不動它們。
-- 輸入變了要重新評估：Refresh（勾選、順序、開關、時間軸啟用、ResetStyle、插件載入）與 UpdateScene（換場景）都會叫 RefreshHide。
-- ⚠ 2026-12-05 以前是 hideNative = { dbm, bigwigs } 兩個開關、只藏「目前場景實際在用」的那家；舊存檔殘留的不讀、不遷移
-- 怎麼藏是轉接器的事（adapter.SetHidden(want)、adapter.HideState() → 有沒有藏住）
------------------------------------------------------------
function SRC.HideWanted(source)
    local d = ns.db and ns.db.display
    if not d or not d.enabled or d.hideNativeBars ~= true then return false end
    if not Installed(source) then return false end
    return SRC.AnyUsedHere()
end

function SRC.RefreshHide()
    if not ns.db then return end
    for source, a in pairs(adapters) do
        if a.SetHidden then xpcall(a.SetHidden, ns.ReportError, SRC.HideWanted(source)) end
    end
end

-- /mbt check 與一般分頁用：開關開沒開、實際有沒有藏住（"yes"／"no"／"waiting"）
function SRC.HideStatus(source)
    local d = ns.db and ns.db.display
    local on = d and d.hideNativeBars == true or false
    local a = adapters[source]
    local state = a and a.HideState and a.HideState() or "no"
    return on, state
end

-- 目前場景用得到的轉接器開著、用不到的停掉（停掉時清空那個來源的記錄）
local function ApplyAdapters()
    for source, a in pairs(adapters) do
        local want = SRC.UsedHere(source)
        if want and not running[source] then
            local ok = xpcall(a.Start, ns.ReportError)
            running[source] = ok or nil
        elseif not want and running[source] then
            running[source] = nil
            xpcall(a.Stop, ns.ReportError)
            SRC.RemoveAll(source)
        end
    end
end

-- 勾選或順序改了、目標插件載入與否改變時叫：重新解析每一格，該開的開、該關的關
function SRC.Refresh()
    if not ns.db then return end
    dirty = true        -- 選擇改了：合併結果要重算（filter 是同一支函式，快取認不出來）
    wipe(resolved)
    scene = ComputeScene()
    ApplyAdapters()
    SRC.RefreshHide()
end

local function Signature()
    return table.concat(SRC.Used("raid"), ",") .. "/" .. table.concat(SRC.Used("dungeon"), ",")
        .. "/" .. table.concat(SRC.Used("trash"), ",")
end

-- 進世界、換區域：場景變了就重新判斷轉接器、重算合併並通知畫面；藏原條每次都重新判斷（對方的條可能剛建好）。
-- 解析也順手重算一次：有的插件是登入後才把對外的物件建好（Installed 從 false 變 true 不一定有事件）
function SRC.UpdateScene()
    if not ns.db then return end
    local before = Signature()
    wipe(resolved)
    local now = ComputeScene()
    local sceneChanged = now ~= scene
    scene = now
    if sceneChanged or Signature() ~= before then
        ApplyAdapters()
        Changed()
        if sceneChanged then ns.Fire("SourceSceneChanged", scene) end
    end
    SRC.RefreshHide()
end

function SRC.Running(source)
    return running[source] == true
end

-- /mbt check 與一般分頁用：已安裝、轉接器有沒有掛上、目前場景有沒有用到
function SRC.Status(source)
    local a = adapters[source]
    local active = running[source] == true
    if active and a and a.Active then active = a.Active() and true or false end
    return Installed(source), active, SRC.UsedHere(source)
end

------------------------------------------------------------
-- 合併
--
-- 每筆外部記錄依序判斷：
--   0. 自身：這筆所屬的那一格（RecordCell）有用它的來源、還沒過期（排隊中的最多 HOLD_MAX 秒）、玩家沒設「在時間軸上隱藏」這個法術
--   1. 同一個暴雪事件：nativeID 指到的暴雪記錄畫得出來 → 不畫（暴雪那條就是它）；
--      編輯模式的示範事件、玩家藏掉的技能一律不畫；暴雪沒勾就畫外部這筆
--   2. 外部對外部：nativeID 相同，或法術相同而且到期時間差 MERGE_WINDOW 內 → 只畫優先順序高的
--      （優先順序＝玩家在那一格排的名次；地城首領與小怪兩格的記錄也互相比，名次相同看 TIEBREAK）
--   3. 外部對已認出的暴雪事件：法術等於 rec.ident.spell、到期時間差 MERGE_WINDOW 內 → 不畫
--   4. MRT 的預測：上面 2、3 的時間差放寬到 MRT_WINDOW
-- 比的對象只看「自身條件成立」的那筆（所以那一格沒選它、畫不出來的記錄不會讓別人讓位），不看它自己有沒有被併掉：被併掉代表有更高順位的在畫，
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
    local prio = RecordPrio(rec)
    rec.prio = prio
    if not prio then return false end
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
            if rem then IndexAdd(spell, BLIZZARD_PRIO, now + rem) end
        end
    end

    -- 外部記錄的自身條件
    for _, rec in pairs(records) do
        local alive = Alive(rec, now)
        rec.alive, rec.drawn = alive, false
        if alive then
            rec.due = now + rec.rem
            local prio = rec.prio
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
    local d = ns.db and ns.db.display
    local orig = d and d.originalNames == true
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
            it.name, it.icon, it.color = orig and OrigName(rec) or rec.name, rec.icon, nil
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
