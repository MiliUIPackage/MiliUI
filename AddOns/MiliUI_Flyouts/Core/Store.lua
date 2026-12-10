------------------------------------------------------------
-- ★純邏輯：帳號層的彈出列清單＋每角色的使用記錄（決策 J-1～J-6）
--
-- ⚠ 這支**不得呼叫任何 WoW API**（離線測試直接載入；Tests/Store_test.lua）。
--
-- 存檔形狀（DESIGN §4）
--   sv.flyouts = { [id] = fly }        整個帳號一份清單；id 單調遞增、不重用（sv.nextFly）
--     fly = { id, owner = 建立它的角色鍵, src = 從哪一份複製來的 id?,
--             main, entries, shape?, name?, icon?, tipMode?, tip?, hostIcon?, first?, showLast?, auto? }
--   sv.chars[角色鍵].use    = { { id, host?, slot?, last?, pend? }, … }   這個角色在用哪幾個（陣列順序＝佈置的編號順序）
--     pend＝從頁面拿到游標上、還沒放到按鈕的那一筆 { temp?, ask? }（存檔：拿在游標上時重載，登入清洗把它退掉；決策 K-4）
--   sv.chars[角色鍵].recent = { { id, t, why, again?, slot? }, … } 最近從列上拿掉的（新的在前，最多 RECENT_MAX；
--                                                                 slot＝拿掉時的主列格號，放回時那一格還是它就沿用，決策 F3-5）
--
-- 同步與獨立（決策 J-3）：同步＝好幾個角色的 use 指著同一個 id；獨立＝各自一份（複製成新 id，src 記來源）。
--   沒有「共用旗標」：一個彈出列有沒有在同步，就是看有幾個角色在用它。
--
-- 公開
--   Store.Bind(sv, me) → st                     me＝目前角色的鍵（離線測試可以綁兩個角色在同一份 sv 上）
--   Store.Active() → { fly… }                   遊戲端：目前角色在用的（ns.store 還沒綁時回空表）
--   Store.Clean(sv, cleanFly) → sv              載入清洗：壞的彈出列、懸空的使用記錄、重複、編號
--   Store.Content(fly) → table                  內容的深拷貝（不含 id／owner／src）
--   Store.SameContent(a, b) → bool              兩份內容一不一樣（改成同步前要不要確認）
--   Store.CONTENT                               跟著彈出列走的欄位
--   st:Char(key?) → chars[key]                  沒有就建
--   st:Get(id) → fly|nil
--   st:List() → { fly… }                        目前角色在用的（快取；任何改動之後重建，同一張表）
--   st:UseOf(fly|id, key?) → use|nil, i
--   st:Users(id) → { 角色鍵… }                  正在用它的角色（含自己；排序）                      (d)
--   st:Others(id) → { 角色鍵… }                 不含自己
--   st:Synced(fly|id) → bool                    兩個以上的角色在用
--   st:Mine(key?) → { fly… }                    某個角色的：在用的＋它建立而它沒在用的
--   st:Characters() → { 角色鍵… }               存檔裡有彈出列的角色（用的或建立的；不含自己）
--   st:New(fly) → fly                           編 id、擁有者＝自己，進清單（不用）
--   st:Create(fly, use?) → fly, use             新建並開始用（use＝{ host, slot }）
--   st:Add(id, fields?, pend?) → use|nil        開始用（已經在用就回原本那筆）。pend＝還沒放成（最近拿掉的那筆先留著）
--   st:Settle(fly|id)                           放成了：清掉 pend、最近拿掉的那筆
--   st:Unplace(fly|id)                          沒放成：pend.temp 的整筆刪、其餘只是不再用（最近拿掉的原樣留著；決策 K-1）
--   st:Pending(fly) → pend|nil                  正在游標上、還沒放成的那一筆
--   st:UserCount(id) → n                        幾個角色在用（快取，改動時失效；給對外 API 與頁面）
--   st:Drop(fly|id, why?, now?) → bool          不再用（清單裡還在）；why＝"discard"|"dissolved" 記進 recent
--   st:Copy(id) → fly                           複製一份（新 id、擁有者自己、src＝id），不用
--   (a) 拿別的角色的來用：同步＝st:Add(那個 id)、獨立＝st:Copy 再 Add（實際路徑在 Library.Place／Library.Choose）
--   st:Detach(fly|id) → fly | nil, err          (b) 我這邊改成獨立：複製一份、我的使用記錄改指它
--   st:SyncWith(fly|id, target) → ok, err       (c) 我這份改成跟 target 同步：使用記錄改指 target（host／slot 留著，
--                                               last 在新內容裡沒有就清掉）；原本那份留在清單
--   st:Delete(id) → bool                        從清單刪掉，所有角色的使用記錄、最近拿掉的一起清
--   st:RecentOf(fly|id) → item|nil
--   st:Recent() → { item… }                     最近拿掉的（新的在前；記錄已刪、或又在用的不列）
--   err：missing same auto already alone
------------------------------------------------------------
local _, ns = ...

local Store = {}
ns.Store = Store

local type, pairs, ipairs, tostring = type, pairs, ipairs, tostring
local tsort, tremove = table.sort, table.remove

Store.RECENT_MAX = 10
local RECENT_WHY = { discard = true, dissolved = true }

-- 跟著彈出列走的欄位（內容與外觀；決策 J-4）。掛在哪、主列格號、上次用的跟角色（use）
Store.CONTENT = { "main", "entries", "shape", "name", "icon", "tipMode", "tip", "hostIcon", "first", "showLast", "auto" }

local function deepcopy(t)
    if type(t) ~= "table" then return t end
    local o = {}
    for k, v in pairs(t) do o[k] = deepcopy(v) end
    return o
end

function Store.Content(fly)
    local out = {}
    for _, k in ipairs(Store.CONTENT) do out[k] = deepcopy(fly[k]) end
    return out
end

local function same(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

function Store.SameContent(a, b)
    if not (a and b) then return false end
    for _, k in ipairs(Store.CONTENT) do
        if k ~= "auto" and not same(a[k], b[k]) then return false end
    end
    return a.auto == b.auto
end

------------------------------------------------------------
-- 載入清洗（DB.Init 叫；cleanFly＝DB.CleanFly：壞到不能用回 nil）
------------------------------------------------------------
function Store.Clean(sv, cleanFly)
    if type(sv.flyouts) ~= "table" then sv.flyouts = {} end
    local top = 0
    local list = {}
    for id, fly in pairs(sv.flyouts) do
        if type(id) == "number" and id >= 1 and id % 1 == 0 and type(fly) == "table" then
            if cleanFly then fly = cleanFly(fly) end
            if fly then
                fly.id = id
                if type(fly.owner) ~= "string" then fly.owner = nil end
                if type(fly.src) ~= "number" or fly.src == id then fly.src = nil end
                list[id] = fly
                if id > top then top = id end
            end
        end
    end
    sv.flyouts = list
    if type(sv.nextFly) ~= "number" or sv.nextFly <= top then sv.nextFly = top + 1 end
    -- 拿在游標上時重載（或登出）：還沒放成的那幾筆退掉——為那次放置複製的整筆刪（決策 K-4）
    for _, rec in pairs(type(sv.chars) == "table" and sv.chars or {}) do
        if type(rec) == "table" and type(rec.use) == "table" then
            for _, u in ipairs(rec.use) do
                if type(u) == "table" and type(u.pend) == "table" and u.pend.temp and type(u.id) == "number" then list[u.id] = nil end
            end
        end
    end
    for _, rec in pairs(type(sv.chars) == "table" and sv.chars or {}) do
        if type(rec) == "table" then
            -- 使用記錄：指著不存在的（被別的角色刪掉的）、型別壞的、同一個 id 第二筆，都丟
            local use, seen = {}, {}
            if type(rec.use) == "table" then
                for _, u in ipairs(rec.use) do
                    if type(u) == "table" and type(u.id) == "number" and list[u.id] and not seen[u.id] and u.pend == nil then
                        seen[u.id] = true
                        if type(u.host) ~= "string" then u.host = nil end
                        if type(u.slot) ~= "number" then u.slot = nil end
                        if u.last ~= nil and not (ns.Model and ns.Model.Valid(u.last)) then u.last = nil end
                        use[#use + 1] = u
                    end
                end
            end
            rec.use = use
            local recent = {}
            if type(rec.recent) == "table" then
                for _, r in ipairs(rec.recent) do
                    if type(r) == "table" and type(r.id) == "number" and list[r.id] and type(r.t) == "number"
                        and RECENT_WHY[r.why] and #recent < Store.RECENT_MAX then
                        r.again = r.again == true or nil
                        if type(r.slot) ~= "number" then r.slot = nil end
                        recent[#recent + 1] = r
                    end
                end
            end
            rec.recent = #recent > 0 and recent or nil
            -- 舊模型的每角色欄位（彈出列跟設定檔的時代）：不轉換，直接丟（決策 J-7）
            rec.hosts, rec.last = nil, nil
        end
    end
    return sv
end

------------------------------------------------------------
-- 綁定
------------------------------------------------------------
local St = {}
St.__index = St

-- 每份 sv 的改動版本（執行期，不進存檔）：同一份 sv 綁了好幾個角色時（測試），誰改了大家的人數快取都失效
local version = setmetatable({}, { __mode = "k" })

function Store.Bind(sv, me)
    sv.flyouts = type(sv.flyouts) == "table" and sv.flyouts or {}
    sv.chars = type(sv.chars) == "table" and sv.chars or {}
    if type(sv.nextFly) ~= "number" then sv.nextFly = 1 end
    local st = setmetatable({ sv = sv, me = me, list = {}, uses = {} }, St)
    st:Rebuild()
    return st
end

function St:Char(key)
    key = key or self.me
    local c = self.sv.chars[key]
    if type(c) ~= "table" then
        c = {}
        self.sv.chars[key] = c
    end
    if type(c.use) ~= "table" then c.use = {} end
    return c
end

function St:Get(id)
    return type(id) == "number" and self.sv.flyouts[id] or nil
end

local function IdOf(x) return type(x) == "table" and x.id or x end

-- 執行期快取：目前角色在用的彈出列表（同一張表就地重建：佈置模組抓著它的參考）與 fly → use
function St:Rebuild()
    version[self.sv] = (version[self.sv] or 0) + 1
    local list, uses = self.list, self.uses
    for i = #list, 1, -1 do list[i] = nil end
    for k in pairs(uses) do uses[k] = nil end
    for _, u in ipairs(self:Char().use) do
        local fly = self.sv.flyouts[u.id]
        if fly then
            list[#list + 1] = fly
            uses[fly] = u
        end
    end
    return list
end

function St:List() return self.list end

function St:UseOf(x, key)
    local id = IdOf(x)
    if key == nil or key == self.me then
        local fly = self.sv.flyouts[id]
        local u = fly and self.uses[fly]
        if u then
            for i, v in ipairs(self:Char().use) do if v == u then return u, i end end
        end
        return nil
    end
    local c = self.sv.chars[key]
    for i, u in ipairs(type(c) == "table" and type(c.use) == "table" and c.use or {}) do
        if u.id == id then return u, i end
    end
end

function St:Users(id)
    id = IdOf(id)
    local out = {}
    for key, c in pairs(self.sv.chars) do
        if type(c) == "table" and type(c.use) == "table" then
            for _, u in ipairs(c.use) do
                if u.id == id then out[#out + 1] = key; break end
            end
        end
    end
    tsort(out)
    return out
end

function St:Others(id)
    local out = {}
    for _, k in ipairs(self:Users(id)) do if k ~= self.me then out[#out + 1] = k end end
    return out
end

-- 幾個角色在用（id → 人數的表建一次，任何改動 Rebuild 時失效；對外 API 每次查不必掃所有角色，決策 K-12）
function St:UserCount(x)
    local counts = self.counts
    if not counts or self.countsAt ~= version[self.sv] then
        counts = {}
        for _, c in pairs(self.sv.chars) do
            if type(c) == "table" and type(c.use) == "table" then
                local seen = {}
                for _, u in ipairs(c.use) do
                    if not seen[u.id] then seen[u.id] = true; counts[u.id] = (counts[u.id] or 0) + 1 end
                end
            end
        end
        self.counts, self.countsAt = counts, version[self.sv]
    end
    return counts[IdOf(x)] or 0
end

function St:Synced(x)
    return self:UserCount(x) > 1
end

function St:Pending(x)
    local fly = type(x) == "table" and x or self.sv.flyouts[x]
    local u = fly and self.uses[fly]
    return u and u.pend or nil
end

-- 某個角色的彈出列：在用的（照使用順序）＋它建立、它自己沒在用的（照編號）
function St:Mine(key)
    key = key or self.me
    local out, seen = {}, {}
    local c = self.sv.chars[key]
    for _, u in ipairs(type(c) == "table" and type(c.use) == "table" and c.use or {}) do
        local fly = self.sv.flyouts[u.id]
        if fly and not seen[fly] then seen[fly] = true; out[#out + 1] = fly end
    end
    local rest = {}
    for _, fly in pairs(self.sv.flyouts) do
        if fly.owner == key and not seen[fly] then rest[#rest + 1] = fly end
    end
    tsort(rest, function(a, b) return a.id < b.id end)
    for _, fly in ipairs(rest) do out[#out + 1] = fly end
    return out
end

function St:Characters()
    local set = {}
    for key, c in pairs(self.sv.chars) do
        if key ~= self.me and type(c) == "table" and type(c.use) == "table" then
            for _, u in ipairs(c.use) do
                if self.sv.flyouts[u.id] then set[key] = true; break end
            end
        end
    end
    for _, fly in pairs(self.sv.flyouts) do
        if fly.owner and fly.owner ~= self.me then set[fly.owner] = true end
    end
    local out = {}
    for k in pairs(set) do out[#out + 1] = k end
    tsort(out)
    return out
end

------------------------------------------------------------
-- 改動
------------------------------------------------------------
function St:New(fly)
    local id = self.sv.nextFly
    self.sv.nextFly = id + 1
    fly.id = id
    fly.owner = self.me
    self.sv.flyouts[id] = fly
    return fly
end

local function ForgetRecent(c, id)
    if type(c.recent) ~= "table" then return end
    for i = #c.recent, 1, -1 do
        if c.recent[i].id == id then tremove(c.recent, i) end
    end
    if #c.recent == 0 then c.recent = nil end
end

function St:Add(id, fields, pend)
    id = IdOf(id)
    if not self.sv.flyouts[id] then return nil end
    local c = self:Char()
    for _, u in ipairs(c.use) do if u.id == id then return u end end
    local u = { id = id }
    if fields then
        u.host, u.slot, u.last = fields.host, fields.slot, fields.last
    end
    c.use[#c.use + 1] = u
    -- 還沒放成（拿在游標上）：最近拿掉的那筆先留著，放成才清（沒放成就原樣，決策 K-1）
    if pend then u.pend = pend else ForgetRecent(c, id) end
    self:Rebuild()
    return u
end

function St:Settle(x)
    local u = self:UseOf(x)
    if not u then return end
    u.pend = nil
    ForgetRecent(self:Char(), u.id)
end

function St:Unplace(x)
    local id = IdOf(x)
    local u = self:UseOf(id)
    if not u then return end
    if u.pend and u.pend.temp then self:Delete(id); return end
    local c = self:Char()
    for i = #c.use, 1, -1 do if c.use[i] == u then tremove(c.use, i) end end
    self:Rebuild()
end

function St:Create(fly, fields)
    self:New(fly)
    return fly, self:Add(fly.id, fields)
end

function St:Drop(x, why, now, again)
    local id = IdOf(x)
    local c = self:Char()
    local hit
    for i = #c.use, 1, -1 do
        if c.use[i].id == id then hit = tremove(c.use, i) end
    end
    if hit and RECENT_WHY[why] then
        ForgetRecent(c, id)
        c.recent = c.recent or {}
        table.insert(c.recent, 1, { id = id, t = now or 0, why = why, again = again or nil, slot = hit.slot })
        while #c.recent > Store.RECENT_MAX do tremove(c.recent) end
    end
    if hit then self:Rebuild() end
    return hit ~= nil
end

function St:RecentOf(id)
    id = IdOf(id)
    for _, r in ipairs(self:Char().recent or {}) do if r.id == id then return r end end
end

function St:Copy(id)
    local src = self:Get(IdOf(id))
    if not src then return nil end
    local fly = Store.Content(src)
    fly.src = src.id
    return self:New(fly)
end

-- (b) 我這邊改成獨立：其他人不受影響。只有我在用（本來就是獨立的）回 "alone"
function St:Detach(x)
    local fly = self:Get(IdOf(x))
    if not fly then return nil, "missing" end
    local u = self:UseOf(fly)
    if not u then return nil, "missing" end
    if #self:Others(fly.id) == 0 then return nil, "alone" end
    local copy = self:Copy(fly.id)
    u.id = copy.id
    self:Rebuild()
    return copy
end

-- (c) 我這份改成跟 target 同步（以對方內容為準）。使用記錄的 host／slot 留著，last 在新內容裡沒有就清掉；
-- 原本那份留在清單（沒人用就是「沒在用」）
function St:SyncWith(x, target)
    local fly = self:Get(IdOf(x))
    local to = self:Get(IdOf(target))
    if not (fly and to) then return false, "missing" end
    if fly == to then return false, "same" end
    if fly.auto or to.auto then return false, "auto" end
    if self:UseOf(to) then return false, "already" end
    local u = self:UseOf(fly)
    if not u then return false, "missing" end
    u.id = to.id
    if u.last and not (ns.Model and ns.Model.Find(to.entries or {}, u.last)) then u.last = nil end
    self:Rebuild()
    return true
end

function St:Delete(id)
    id = IdOf(id)
    if not self.sv.flyouts[id] then return false end
    self.sv.flyouts[id] = nil
    for _, c in pairs(self.sv.chars) do
        if type(c) == "table" then
            if type(c.use) == "table" then
                for i = #c.use, 1, -1 do if c.use[i].id == id then tremove(c.use, i) end end
            end
            ForgetRecent(c, id)
        end
    end
    -- 從它複製來的那幾份不再有來源（「改回跟來源同步」的按鈕跟著消失）
    for _, f in pairs(self.sv.flyouts) do if f.src == id then f.src = nil end end
    self:Rebuild()
    return true
end

function St:Recent()
    local out = {}
    local c = self:Char()
    for _, r in ipairs(c.recent or {}) do
        local fly = self.sv.flyouts[r.id]
        if fly and not self.uses[fly] then out[#out + 1] = r end
    end
    return out
end

------------------------------------------------------------
-- 遊戲端
------------------------------------------------------------
local EMPTY = {}
function Store.Active()
    local st = ns.store
    return st and st.list or EMPTY
end
