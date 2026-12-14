------------------------------------------------------------
-- 樣式的組裝與套用：套用時的選項（Styles.OPTIONS）、「某某的目標」小號版、首領收尾、
-- 浮空／重疊施法條、BUILDERS 與 Styles.Build、套用與復原。
-- 載入順序在所有樣式檔（Core/Styles.lua、Core/Styles/*.lua）之後：builder 從 Styles.Kit 取回。
------------------------------------------------------------
local _, ns = ...

local Styles = ns.Styles
local Kit = Styles.Kit
local L, DB, DeepCopy, SUPPORTED, KNOWN, TARGET_SIDE = Kit.L, Kit.DB, Kit.DeepCopy, Kit.SUPPORTED, Kit.KNOWN, Kit.TARGET_SIDE
local INK_IDS, INK_STYLE, DefaultAnchor, OwnAnchor, StyleForce, PathSet = Kit.INK_IDS, Kit.INK_STYLE, Kit.DefaultAnchor, Kit.OwnAnchor, Kit.StyleForce, Kit.PathSet
local Put, TextDef, Aura, Icon, SlimBig, SlimParty = Kit.Put, Kit.TextDef, Kit.Aura, Kit.Icon, Kit.SlimBig, Kit.SlimParty
local CardBig, CardPet, CardParty, RectCastbar, NamelineBig, NamelineParty = Kit.CardBig, Kit.CardPet, Kit.CardParty, Kit.RectCastbar, Kit.NamelineBig, Kit.NamelineParty
local BannerBig, BannerParty, TwinBig, TwinParty, BadgeBig, BadgeParty = Kit.BannerBig, Kit.BannerParty, Kit.TwinBig, Kit.TwinParty, Kit.BadgeBig, Kit.BadgeParty
local BignumBig, BignumParty, BlockBig, BlockParty, VersusBig, PlaceVersus = Kit.BignumBig, Kit.BignumParty, Kit.BlockBig, Kit.BlockParty, Kit.VersusBig, Kit.PlaceVersus
local TabBig, TabParty, RosterBig, RosterParty, PanelBig, PanelParty = Kit.TabBig, Kit.TabParty, Kit.RosterBig, Kit.RosterParty, Kit.PanelBig, Kit.PanelParty
local SegmentedBig, SegmentedParty, MastheadBig, MastheadParty, GaugeBig, GaugeParty = Kit.SegmentedBig, Kit.SegmentedParty, Kit.MastheadBig, Kit.MastheadParty, Kit.GaugeBig, Kit.GaugeParty
local PlaqueBig, PlaqueParty, TokenBig, TokenParty, TOKEN_PT_HOST, InkBig = Kit.PlaqueBig, Kit.PlaqueParty, Kit.TokenBig, Kit.TokenParty, Kit.TOKEN_PT_HOST, Kit.InkBig
local InkParty, InkBossFix, SlantBig, SlantParty, PillBig, PillParty = Kit.InkParty, Kit.InkBossFix, Kit.SlantBig, Kit.SlantParty, Kit.PillBig, Kit.PillParty
local PixelBig, PixelParty, BrutalBig, BrutalParty, Neon, Herald = Kit.PixelBig, Kit.PixelParty, Kit.BrutalBig, Kit.BrutalParty, Kit.Neon, Kit.Herald
local Craft, Ow, OwHex = Kit.Craft, Kit.Ow, Kit.OwHex
local RaidParty, RAID_PT_HOST, RaidPartyTargetFix = Kit.RaidParty, Kit.RAID_PT_HOST, Kit.RaidPartyTargetFix

------------------------------------------------------------
-- 套用時的選項（2026-12-01 使用者要求：套用前跳一個彈窗讓玩家挑，Options/StylePicker.lua）
--
-- 一款樣式可以有幾種挑法（對戰搬不搬位置、一個入口底下的兩種變體、以後的施法條樣式…），樣式庫只有一張卡，
-- 按「套用樣式」時彈窗把這款的選項列出來，玩家挑完才套。
-- Styles.OPTIONS[樣式 id] = { 選項, … }，每個選項：
--   key      builder 收到的 choices[key]（BUILDERS[id] ＝ function(u, unitKey, choices)）；
--            沒有 apply 的選項會存進 udb.styleOpts[key]（重新套用時預選、表單那一列的小示意圖照它畫）
--   label    L["…"]：彈窗裡那一節的標題
--   desc     選填 L["…"]：那一節底下的灰字
--   default  預設值（choices 裡某一個的 value）；樣式卡的示意圖畫的就是預設那一個
--   choices  { { value = …, label = L["…"], desc = L["…"]（選填：選中時接在 desc 後面） }, … }
--   units    選填：套用範圍有這些單位才問（搬位置只跟玩家／目標有關）
--   apply    選填：function(u, unitKey, value)，「套用當下才做的動作」：不進 Build、不存、試穿看不到（搬位置）
-- choices 一律先過 Styles.ResolveChoices：每個 key 都有合法的值，builder 不用判 nil。
------------------------------------------------------------
Styles.OPTIONS = {
    versus = {
        { key = "place", label = L["Position"], default = "keep", units = { player = true, target = true },
          desc = L["This style is designed for the top centre of the screen. Move the player and target frames there?"],
          choices = { { value = "move", label = L["Move them"] }, { value = "keep", label = L["Keep position"] } },
          apply = function(u, unitKey, v) if v == "move" then PlaceVersus(u, unitKey) end end },
    },
    -- 鬥陣特攻：浮空（float，預設）＝ 沒有底板；底板（panel）＝ 條的後面墊一塊深色「/」斜底板（見 Ow 那一節）。
    -- 變體的 label 要短：設定頁表單那一列會在樣式名後面用灰字接選中的那一個
    ow = {
        { key = "variant", label = L["Look"], default = "float", choices = {
            { value = "float", label = L["Floating"],
              desc = L["No backplate: bars and text float over the scene, held up by outlines and soft shadows."] },
            { value = "panel", label = L["Backplate"],
              desc = L["A translucent dark slanted panel behind the bars; easier to read on bright scenes."] },
        } },
    },
}

-- 鬥陣特攻 2（六角頭像）跟第一版同一組變體（浮空／底板）
Styles.OPTIONS.ow2 = Styles.OPTIONS.ow

------------------------------------------------------------
-- 每款共用的一題：施法條（2026-12-01 使用者定案）
--
-- 三個選擇（值會存進 udb.styleOpts.castbar，定了就不要改名）：
--   separate 不重疊 ＝ 施法條不蓋血條與能量條：玩家／目標／寵物／隊伍浮在框頂上方（Styles.FloatCastbar，長相跟著這款的血條）、
--                     專注照原本浮在框上方（FocusCastbar）、首領照原本在框下方（BossFix）
--   overlap  重疊   ＝ 施法時蓋住條：多數樣式原本的排法；專注改成蓋住它的條那一欄（Styles.OverlapCastbar）
--   hidden   不顯示 ＝ 施法條關掉（castbar.enabled ＝ false）；排法照原本。**不存進 styleOpts**（開關本身才是事實）
-- 開關（castbar.enabled，在保留清單裡）**只在玩家這次在彈窗裡親手點過這一題時才動**（2026-12-01 使用者定案）：
--   點過 ⇒ 不顯示＝關、重疊／不重疊＝開（這次套用的每個有施法條、能用那個選擇的單位）；沒點過（接受預選）、點卡片試穿 ⇒ 不動，
--   只照選擇改排法。機制：Compose 的第四個參數 ⇒ 表上掛暫時旗標 castbarForce（true／false／nil）⇒ CopyPreserved 最後照它
--   覆寫（預覽孿生重建也走 CopyPreserved，所以試穿看得到）⇒ ApplyMany 寫進存檔前拿掉旗標。
-- 每一款、每個有施法條的單位都問（units）；不能用的選擇在彈窗裡反灰（allow ＝ Styles.CastbarModes，理由見那支）。
-- 彈窗的預選（沒存過、或存的值這次不能用時）走 preselect（Styles.CastbarPreselect）。
-- **沒有預設值**：ResolveChoices 對這題沒給／認不得 ⇒ nil ＝ 每個單位照樣式原本的排法（Styles.CastbarNatural）⇒
--   沒重新套用的人、regress 都一個數字不變、不用遷移。選的跟原本一樣也不動。
-- 範圍裡只有部分單位不能用某個選擇（例：全部套用選「重疊」，首領不能用）⇒ 那些單位當作沒選（照原本的排法）。
-- 沒有 apply ⇒ 跟變體一樣存進 udb.styleOpts（不重疊／重疊；不顯示不存，見 noStore）。
-- ⚠ 掛在 Styles 上、不開檔案層 local：拆檔前是為了繞 main chunk 200 個 local 的上限；現在 Core/Styles/*.lua 各檔也直接叫 Styles.*，別改回 local
------------------------------------------------------------
-- 「重疊」不能選的樣式：膠囊、水彩是使用者特地把施法條搬離血條的（圓頭施法條浮在名字行上方／只蓋名字行）；
-- 頭像牌的牌只有 56 寬，施法條是浮在牌上方的寬條。
-- 值是 true ＝ 整款；是表 ＝ 只有表裡的單位（團隊風格：只有隊伍格（Styles.RAID）是自己的排法，施法條是血條最底下 10 高的一條；
-- 其餘單位是精簡條，照精簡條三個都能選）
Styles.CASTBAR_FIXED = { pill = true, watercolor = true, token = true, raid = { party = true } }
Styles.CASTBAR_OPTION = { key = "castbar", label = L["Cast bar"],
    units = { player = true, target = true, focus = true, pet = true, party = true, boss = true },
    allow = function(styleId, unitKey, value) return Styles.CastbarModes(styleId, unitKey)[value] == true end,
    preselect = function(styleId, unitKey, unitKeys, stored) return Styles.CastbarPreselect(styleId, unitKey, unitKeys, stored) end,
    -- 不存進 styleOpts／lastChoices 的值（Styles.StoredChoices）：不顯示的事實是開關本身
    noStore = { hidden = true },
    choices = {
        { value = "separate", label = L["Separate"],
          desc = L["The cast bar stays off the health and power bars (above the frame for most units, below it for boss frames), shaped like this style's bars. Debuffs and small icons in its way move aside."] },
        { value = "overlap",  label = L["Overlap"],
          desc = L["While casting, the cast bar covers the health and power bars."] },
        { value = "hidden",   label = L["Not shown"],
          desc = L["No cast bar on this frame (same as turning off Show on the cast bar page)."] },
    } }

-- 沒挑過時的選擇（2026-12-04 使用者定案）：不重疊。用在三個地方——彈窗的預選（Styles.CastbarPreselect）、樣式庫點卡片試穿
-- （Options/StylePicker.lua 的 InitialChoices）、全新設定檔的種子（Styles.Fresh）。
-- ⚠ **不是** ResolveChoices 的 default：那邊沒給 ⇒ nil ＝ 照樣式原本的排法，已經套用過的存檔（styleOpts 沒有 castbar）
--   才不會被改動、不用遷移。這個值只在「玩家這次選樣式」與「第一次安裝」時帶進去
Styles.CASTBAR_DEFAULT = "separate"
function Styles.DefaultChoices() return { castbar = Styles.CASTBAR_DEFAULT } end

-- 全新設定檔用哪一款（2026-12-05 使用者定案：鬥陣特攻（六角頭像）＋施法條不重疊；之前是經典）。
-- 選項走 Styles.DefaultChoices（施法條不重疊），樣式自己的選項沒給 ⇒ ResolveChoices 補預設（浮空）
Styles.FRESH_STYLE = "ow2"

-- 把一個單位換成 styleId（照 ApplyMany 寫進存檔的樣子：樣式＋保留清單＋style／styleOpts／styleBase）。
-- old ＝ 目前的單位表（保留清單從它抄；nil ＝ 純樣式）。回傳新表，不動 old
local function Dress(key, styleId, ch, stored, old)
    local u = Styles.Build(key, styleId, ch)
    if not u then return nil end
    u.styleOpts = stored and DeepCopy(stored) or nil
    if old then Styles.CopyPreserved(u, old, key, styleId, ch) end
    u.style = styleId
    -- 基準（Core/Styles/Rebase.lua 比這支晚載入，執行期才拿）：單位恢復預設也走這裡，
    -- 不帶的話要等下次版本號變了才補得到基準
    u.styleBase = Styles.Base and Styles.Base(key, styleId, stored) or nil
    return u
end

-- 全新設定檔的單位表（units ＝ DB.BuildDefaults().units，原地改、回傳同一張）：每個樣式管的單位換成
-- 「Styles.FRESH_STYLE ＋沒挑過時的選擇」那一份，等於第一次安裝就套用過一次（style／styleOpts 照 ApplyMany 寫）。
-- 預設值本身（BuildDefaults）不動：它是每款樣式的底（經典版面）、也是 MergeDefaults 補鍵的來源，動了舊存檔會跟著變
function Styles.Fresh(units)
    local id = Styles.FRESH_STYLE
    local ch = Styles.ResolveChoices(id, Styles.DefaultChoices())
    local stored = Styles.StoredChoices(id, ch)
    for _, key in ipairs(Styles.UNITS) do
        local u = units[key] and Dress(key, id, ch, stored, nil)
        if u then units[key] = u end
    end
    return units
end

------------------------------------------------------------
-- 還在用「原廠經典」的舊設定檔換成現在的全新預設（Core/Migrations.lua 的 v41 遷移叫的）
--
-- 2026-12-05 使用者定案：全新預設從經典改成 Styles.FRESH_STYLE，「之前沒自己改過的」舊存檔也一起換。
-- 「沒改過」只看長相（使用者選的標準）：每個樣式管的單位，去掉保留清單的路徑（位置、顏色、開關、過濾——
-- 那些是對這個框的選擇，換樣式時本來就原樣帶著走）之後，存檔裡有的每一格都還等於經典的原樣。
--   * 經典的原樣有兩份都算：預設值本身（沒有 style 的老存檔）、經典＋施法條不重疊（12-04 之後全新安裝的）；
--     存檔自己記的 styleOpts 再算一份。
--   * 存檔缺的鍵不算改過（比較晚才加進預設值的鍵，還沒補）；多出來、或值不一樣的鍵就算改過。
--   * **整份設定檔一起判**：有任何一個單位改過、或套著別款樣式 ⇒ 整份不動（半套經典半套六角比不換更糟）。
-- 換的時候跟手動「套用到全部單位」同一條路（Build ＋ CopyPreserved）：位置、顏色、開關、光環過濾照留。
-- 回傳 true ＝ 換了
------------------------------------------------------------
local function Subset(saved, ref)
    if type(saved) ~= "table" then
        return Styles.SameValue(saved, ref)
    end
    if type(ref) ~= "table" then return false end
    for k, v in pairs(saved) do
        if not Subset(v, ref[k]) then return false end
    end
    return true
end

local function StockClassic(key, u)
    if type(u) ~= "table" then return false end
    if u.style ~= nil and u.style ~= "classic" then return false end
    -- 存檔去掉保留清單與樣式自己的記帳欄位
    local saved = DeepCopy(u)
    saved.style, saved.styleOpts, saved.styleBase, saved.castbarForce = nil, nil, nil, nil
    for _, path in ipairs(Styles.PRESERVE) do
        local t = saved
        for i = 1, #path - 1 do t = type(t) == "table" and t[path[i]] or nil end
        if type(t) == "table" then t[path[#path]] = nil end
    end
    local tries = { false, Styles.DefaultChoices() }
    if type(u.styleOpts) == "table" then tries[#tries + 1] = u.styleOpts end
    for _, ch in ipairs(tries) do
        local ref = Styles.Base(key, "classic", ch or nil)
        if ref and Subset(saved, ref) then return true end
    end
    return false
end

function Styles.AdoptFresh(units)
    if type(units) ~= "table" or not Styles.Base then return false end
    local id = Styles.FRESH_STYLE
    if id == "classic" then return false end
    local any = false
    for _, key in ipairs(Styles.UNITS) do
        if units[key] ~= nil then
            if not StockClassic(key, units[key]) then return false end
            any = true
        end
    end
    if not any then return false end
    local ch = Styles.ResolveChoices(id, Styles.DefaultChoices())
    local stored = Styles.StoredChoices(id, ch)
    -- 存檔裡還沒有的單位（比這份存檔晚才加進來的：隊伍框、某某的目標…）也一起給新樣式的原樣。
    -- 不給的話之後 MergeDefaults 補進來的是預設值＝經典，整份就變成半套
    local built = {}
    for _, key in ipairs(Styles.UNITS) do
        built[key] = Dress(key, id, ch, stored, units[key])
        if not built[key] then return false end           -- 有一個建不出來就整份不換
    end
    for key, u in pairs(built) do units[key] = u end
    return true
end

-- 這個單位能用哪幾個選擇（{ separate, overlap, hidden } ＝ true／false）。沒有施法條的單位（「某某的目標」）三個都不行。
--   overlap：首領不行（首領一直在施法，蓋住框會擋名字，BossFix 才把它放到框下方）；CASTBAR_FIXED 列的不行（理由見上）
--   separate、hidden：有施法條就行
function Styles.CastbarModes(styleId, unitKey)
    local has = Styles.CASTBAR_OPTION.units[unitKey] == true
    local fixed = Styles.CASTBAR_FIXED[styleId]
    if type(fixed) == "table" then fixed = fixed[unitKey] end
    return { separate = has, overlap = has and unitKey ~= "boss" and not fixed, hidden = has }
end

-- 這個單位實際用哪個選擇：選了而且這個單位能用 ⇒ 那個值；沒選、認不得、這個單位不能用 ⇒ nil（照原本的排法）
function Styles.CastbarChoice(styleId, unitKey, value)
    if value ~= nil and Styles.CastbarModes(styleId, unitKey)[value] then return value end
    return nil
end

-- 施法條原本的樣子（純函式，u ＝ 一張單位設定表）：施法條的矩形跟框的矩形有交集 ⇒ "overlap"，否則 "separate"
function Styles.CastbarNatural(u)
    local cb, f = u and u.elements and u.elements.castbar, u and u.frame
    if type(cb) ~= "table" or type(f) ~= "table" then return nil end
    local x, y, w, h = tonumber(cb.x) or 0, tonumber(cb.y) or 0, tonumber(cb.w) or 0, tonumber(cb.h) or 0
    local fw, fh = tonumber(f.w) or 0, tonumber(f.h) or 0
    return (x < fw and x + w > 0 and y > -fh and y - h < 0) and "overlap" or "separate"
end

-- 這款樣式、這個單位原本的樣子：「重疊」不能選的單位一律算不重疊（不然原本的樣子本身就是一個不能選的選擇）——
--   膠囊／水彩的寵物與隊伍、頭像牌的隊伍，施法條在框裡但只蓋名字行或牌的下緣、不蓋條（使用者設計的「離開血條」那一版）；
--   經典的首領沒有 BossFix，施法條壓在框底、能量條下面，也不蓋條。
-- u 沒給 ⇒ 照這款樣式（不帶選項）建一份
function Styles.CastbarNaturalFor(styleId, unitKey, u)
    if not Styles.CASTBAR_OPTION.units[unitKey] then return nil end
    if not Styles.CastbarModes(styleId, unitKey).overlap then return "separate" end
    return Styles.CastbarNatural(u or Styles.Build(unitKey, styleId))
end

-- 某個選項的某個值，這次套用範圍（unitKeys，沒給 ⇒ 全部單位）能不能用：
--   回傳 any（範圍裡至少一個單位能用 ⇒ 彈窗不反灰）、all（範圍裡用得到這題的單位全部能用）。選項沒有 allow ⇒ 一律能用
function Styles.ChoiceAllowed(styleId, opt, value, unitKeys)
    if not opt.allow then return true, true end
    local any, all = false, true
    for _, key in ipairs(unitKeys or Styles.UNITS) do
        if not opt.units or opt.units[key] then
            if opt.allow(styleId, key, value) then any = true else all = false end
        end
    end
    return any, all
end

-- 彈窗的預選，依序（2026-12-01 使用者定案）：
--   1. 開彈窗的那個單位施法條現在關著 ⇒ 不顯示
--   2. 存過的不重疊／重疊（stored：這次登入挑過的、或這個單位存檔裡套用中的 styleOpts.castbar），這次範圍能用才算
--   3. 不重疊（2026-12-04 使用者定案：能選不重疊就預選不重疊；有施法條的單位一律能選）
--   4. 這一款原本的樣子（Styles.CastbarNaturalFor）
-- 那個單位沒有施法條（「某某的目標」）⇒ 1 與 3 看範圍裡第一個有施法條的單位。預選的值反灰的話 ⇒ 照選項順序第一個能用的
function Styles.CastbarPreselect(styleId, unitKey, unitKeys, stored)
    local key = Styles.CASTBAR_OPTION.units[unitKey] and unitKey or nil
    if not key then
        for _, k in ipairs(unitKeys or Styles.UNITS) do
            if Styles.CASTBAR_OPTION.units[k] then key = k break end
        end
    end
    local function ok(v) return v ~= nil and (Styles.ChoiceAllowed(styleId, Styles.CASTBAR_OPTION, v, unitKeys)) end
    if key then
        local udb = ns.GetUnitDB and ns.GetUnitDB(key)
        local cb = udb and udb.elements and udb.elements.castbar
        if type(cb) == "table" and cb.enabled == false then return "hidden" end
    end
    if (stored == "separate" or stored == "overlap") and ok(stored) then return stored end
    if ok(Styles.CASTBAR_DEFAULT) then return Styles.CASTBAR_DEFAULT end
    local v = key and Styles.CastbarNaturalFor(styleId, key)
    if ok(v) then return v end
    for _, c in ipairs(Styles.CASTBAR_OPTION.choices) do
        if Styles.ChoiceAllowed(styleId, Styles.CASTBAR_OPTION, c.value, unitKeys) then return c.value end
    end
    return nil
end

-- 玩家親手點過施法條那一題時，這個單位的開關要寫成什麼：不顯示 ⇒ false、不重疊／重疊 ⇒ true；
-- 沒選、認不得、這個單位不能用那個選擇（照原本的排法）或沒有施法條 ⇒ nil（不動）。Compose 把它掛成 u.castbarForce
function Styles.CastbarForce(styleId, unitKey, value)
    local mode = Styles.CastbarChoice(styleId, unitKey, value)
    if mode == "hidden" then return false end
    if mode then return true end
    return nil
end

-- 這款樣式套用時的全部選項：樣式自己的（Styles.OPTIONS，排前面）＋ 共用的施法條。
-- 每次給一份新的清單、不快取：選項表在執行期可能換（離線測試會臨時掛假的選項），快取會讀到舊的
function Styles.OptionList(styleId)
    local out = {}
    for _, opt in ipairs(Styles.OPTIONS[styleId] or {}) do out[#out + 1] = opt end
    if KNOWN[styleId] then out[#out + 1] = Styles.CASTBAR_OPTION end
    return out
end

-- 存進 udb.styleOpts 的那幾個（會改長相的、沒有 apply 的；值是 nil 的不存 ⇒ 沒挑施法條、又沒有變體的樣式照舊是 nil；
-- 選項的 noStore 列的值也不存：施法條的「不顯示」，事實是開關本身）。彈窗的 lastChoices 也用這支
function Styles.StoredChoices(styleId, ch)
    local stored
    for _, opt in ipairs(Styles.OptionList(styleId)) do
        local v = type(ch) == "table" and ch[opt.key] or nil
        if not opt.apply and v ~= nil and not (opt.noStore and opt.noStore[v]) then
            stored = stored or {}
            stored[opt.key] = v
        end
    end
    return stored
end

-- 這次套用要問哪些（unitKeys 照 units 過濾；沒給 ⇒ 全部）
function Styles.OptionsFor(styleId, unitKeys)
    local out = {}
    for _, opt in ipairs(Styles.OptionList(styleId)) do
        local ask = not (opt.units and unitKeys)
        if not ask then
            for _, key in ipairs(unitKeys) do
                if opt.units[key] then ask = true break end
            end
        end
        if ask then out[#out + 1] = opt end
    end
    return out
end

-- 每個選項填上合法的值（沒給、認不得 ⇒ default；沒有 default 的（施法條）⇒ nil）。回傳新表，raw 不動
function Styles.ResolveChoices(styleId, raw)
    local out = {}
    for _, opt in ipairs(Styles.OptionList(styleId)) do
        local v = type(raw) == "table" and raw[opt.key] or nil
        local ok = false
        for _, c in ipairs(opt.choices or {}) do
            if c.value == v then ok = true break end
        end
        out[opt.key] = ok and v or opt.default
    end
    return out
end

------------------------------------------------------------
-- 「某某的目標」的小號版本（目標的目標／目標的目標的目標／專注的目標／寵物的目標／隊伍的目標／首領的目標）
--
-- 這些框沒有頭像與施法條，寬度維持各自經典的寬（120／120／70／120／90／120）——它們是貼在主框
-- 旁邊的（frame.anchor，保留清單會留著），寬度變了會擠到隔壁。
--
-- **高度與每一條的位置照抄它的主框**（MINI_HOST；主框＝同一款樣式建出來的那一份）：框一樣高、
-- 血條與能量條一樣高、上緣在同一條線上。隊伍的目標貼在隊伍框右邊（頂緣對齊），兩邊的條不等高的話
-- 一排看過去就是歪的（實機回報：名條／雙條／徽章／大數字／厚條／對戰都歪）。
--   主框的血條上方有一行（名字那一行、橫幅的頭像）⇒ 名字與百分比放那一行的最底下 14 高；
--   沒有 ⇒ 壓在血條裡。主框的百分比字級是大字（大數字）⇒ 這裡也放大一點，但不超過那一行。
-- 寬度不到 90（專注的目標 70）放不下名字＋百分比：只留名字。
------------------------------------------------------------
local MINI_HOST = { targettarget = "target", targettargettarget = "target", focustarget = "focus",
                    pettarget = "pet", partytarget = "party", bosstarget = "boss" }
local MINI = MINI_HOST
-- 隊伍的目標不照隊伍格排的樣式（[樣式] ＝ { w ＝ 框寬, host ＝ 假主框, fix ＝ 排完之後的修正（選填） }）：
--   頭像方塊：牌 79 高、隊伍的目標貼每一格正下方，只要名字一行與兩條（TOKEN_PT_HOST，Core/Styles/Layout.lua）
--   團隊風格：同上，寬 ＝ 格寬（Styles.RAID.W，Core/Styles/Raid.lua）；名字放不下直接裁掉（clip）；團標收進框裡（RaidPartyTargetFix，理由見 Core/Styles/Raid.lua）
local MINI_PT = {
    token = { w = 56, host = TOKEN_PT_HOST },
    raid  = { w = Styles.RAID.W, host = RAID_PT_HOST, fix = RaidPartyTargetFix },
}

-- host：Styles.Build(主框, 同一款樣式) 的結果
local function MiniBuild(u, unitKey, host)
    local hhp, hmp = host.elements.hpbar, host.elements.mpbar
    if not (type(hhp) == "table" and type(hmp) == "table") then return end
    local els = u.elements
    local W = u.frame.w
    local H = host.frame.h
    -- 主框開了底板（面板）⇒ 這裡也開，條照主框的內距往內縮；能量條墊到底板之上
    -- 內距取條兩側留白較小的那邊（儀表的條欄一側讓給讀數窗，那一側不是內距）
    local inset = 0
    if host.frame.panel then
        local l = hhp.x or 0
        inset = math.max(0, math.min(l, (host.frame.w or 0) - l - (hhp.w or 0)))
    end
    local BW = W - 2 * inset
    u.frame.panel = host.frame.panel and true or false
    -- 底板的樣式（像素面板：panelStyle／panelPixel；霓虹面板：panelChamfer／panelFlip）與不透明度跟著主框
    -- （像素的 0.92、霓虹的 0.8 跟預設 0.6 不同，不抄的話小框淡一截）。
    -- 其餘樣式兩邊都是預設值，抄了一樣；主框沒有這個鍵（頭像方塊給隊伍的目標的假主框 TOKEN_PT_HOST）就留自己的
    for _, k in ipairs({ "panelStyle", "panelPixel", "panelAlpha", "panelChamfer", "panelFlip" }) do
        if host.frame[k] ~= nil then u.frame[k] = host.frame[k] end
    end
    local neon = host.frame.panel and host.frame.panelStyle == "neon"
    -- 主框是水墨 ⇒ 這裡也墊同一款墨跡。這些框沒有頭像：Core/Ink.lua 走「貼圖左緣對齊條」那條路
    u.frame.ink = host.frame.ink or "none"
    -- 主框的名字有底板（頁籤）⇒ 名字照樣裝底板，貼著血條頂（跟條共用 1px）。
    -- 底板的樣式（斜切樣式的名牌：boxStyle／boxFlip，Elements/Texts.lua）一起照抄
    local box, boxAccent, boxStyle, boxFlip, nameDef
    for _, t in ipairs(host.elements.texts or {}) do
        if t.box and type(t.pattern) == "string" and t.pattern:find("[name", 1, true) then
            box, boxAccent, boxStyle, boxFlip = true, t.boxAccent, t.boxStyle, t.boxFlip
            nameDef = t
        end
    end
    -- 新粗獷的名牌（白底／黑底、粗框＋硬陰影）：字色與描邊也要抄（白底配預設的白字描邊就看不見），
    -- 位置照主框名牌的 y 與高（見下面）。紋章的緞帶（燕尾、外框 0.9）同理不壓血條：位置照主框，外框色與粗細一起抄。
    -- 朱印的宣紙名條同理（米色紙配預設的白字描邊看不見 ⇒ 墨色字、不描邊照抄；位置照主框，不壓毛筆條）
    local brutal = box and (boxStyle == "brutal" or boxStyle == "brutalDark")
    local ribbon = box and boxStyle == "ribbon"
    local paper = box and boxStyle == "paper"
    local plate = brutal or ribbon or paper
    local T, HP = -(hhp.y or 0), hhp.h          -- 血條上方那一行的高、血條高
    local wide = W >= 90
    -- 經典那份若有狀態文字（首領的目標有），樣式照樣留一條
    local status
    for _, t in ipairs(els.texts or {}) do
        if type(t.pattern) == "string" and t.pattern:find("gray_if", 1, true) then status = t.pattern end
    end
    -- 主框百分比的字級（找不到就 10）：大數字那種才放大
    local hostPct = 10
    for _, t in ipairs(hhp.texts or {}) do
        if type(t.pattern) == "string" and t.pattern:find("[perchp]", 1, true) then hostPct = t.size or 12 end
    end
    -- 文字那一行：血條上方有 11 以上的空間就用它最底下 14 高；不然壓在血條裡
    local above = T >= 11
    -- 有底板的框：那一行的上緣離面板頂至少 3（不然字黏在邊框上）
    local th = above and math.min(T - (inset > 0 and 3 or 0), 14) or HP
    local ty = above and -(T - th) or -T        -- 相對框頂
    box = box and above
    -- 新粗獷的名牌往下凸出粗框＋陰影 4.5：照預設貼著血條頂的話會壓進血條 ⇒ 照主框名牌的 y 與高擺
    -- （離血條的距離跟主框一樣：大框 0..17、血條 22 起），同一行的百分比跟著對齊名牌。
    -- 紋章的緞帶同理（外框 0.9 往下凸、預設那樣壓血條 1 的話會蓋到血條的金框）：大框 3..19、血條 24 起
    if box and plate then
        ty, th = nameDef.y or ty, nameDef.h or th
    end
    -- 主框的百分比壓在血條裡、而且這裡的血條放得下（頁籤）⇒ 百分比也壓在條裡，上面那行整行給名字
    local pctInBar = false
    for _, t in ipairs(hhp.texts or {}) do
        if type(t.pattern) == "string" and t.pattern:find("[perchp]", 1, true) and (t.y or 0) <= 0 then pctInBar = true end
    end
    pctInBar = above and pctInBar and HP >= 11
    local pctSize = (above and hostPct >= 15) and math.max(10, math.min(14, th - 1)) or 10
    local pctW = pctSize >= 13 and 46 or 38     -- 「100%」的寬 ＋ 留邊
    local hpTexts = {}
    if pctInBar then
        hpTexts[1] = TextDef{ pattern = "[perchp]%", x = -3, y = 0, w = BW, h = HP, size = 10,
                              justifyH = "RIGHT", justifyV = "MIDDLE" }
    elseif wide then
        -- 相對血條 TOPLEFT：y = ty + T（在條上方時是正的）
        hpTexts[1] = TextDef{ pattern = "[perchp]%", x = above and -1 or -3, y = ty + T, w = BW, h = th, size = pctSize,
                              justifyH = "RIGHT", justifyV = "MIDDLE" }
    else
        -- 寬度不到 90（專注的目標 70、頭像方塊的隊伍的目標 56）放不下名字＋百分比 ⇒ 百分比照樣給一條、**預設關**
        -- （2026-12-02 使用者：沒有百分比的也要先放好，打勾就能用）。位置挑不跟名字搶的地方：名字在條上方那一行、
        -- 血條放得下字（高 ≥ 10）⇒ 壓在血條裡靠右；不然（名字本來就壓在條裡、或條太細）跟名字同一行靠右
        local inBar = above and HP >= 10
        hpTexts[1] = TextDef{ pattern = "[perchp]%", x = (inBar or not above) and -3 or -1, y = inBar and 0 or (ty + T),
                              w = BW, h = inBar and HP or th, size = inBar and math.min(10, HP - 1) or 10,
                              justifyH = "RIGHT", justifyV = "MIDDLE", enabled = false }
    end
    -- 條的形狀與陰影（斜切／膠囊／分格，Core/Shapes.lua）照抄主框：一排看過去是同一套條。主框的裝飾（frame.decor）不帶。
    -- 分格的格數、粗外框、硬陰影的偏移、外框色（紋章的金框）、尾端亮點（霓虹）一起抄（其餘樣式兩邊都是預設值，抄了一樣）
    -- ⚠ 外框色多數樣式是 nil：共用層的 DeepCopy 收到 nil 會報錯（pairs(nil)）⇒ 先判有沒有再拷
    --   （2026-12-01 實機：霓虹「全部套用」套不上去——建目標的目標時在這裡中斷，整批沒套）
    Put(els.hpbar, { x = inset, y = hhp.y or 0, w = BW, h = HP, barAlpha = 1, texts = hpTexts,
                     ticks = (tonumber(hhp.ticks) or 0) >= 2 and 4 or 0,
                     shape = hhp.shape, shapeFlip = hhp.shapeFlip, shadow = hhp.shadow,
                     segments = hhp.segments, outline = hhp.outline, shadowOffset = hhp.shadowOffset,
                     outlineColor = hhp.outlineColor and DeepCopy(hhp.outlineColor), spark = hhp.spark })
    Put(els.mpbar, { x = inset, y = hmp.y or 0, w = BW, h = hmp.h, texts = {}, level = hmp.level,
                     shape = hmp.shape, shapeFlip = hmp.shapeFlip, shadow = hmp.shadow,
                     segments = hmp.segments, outline = hmp.outline, shadowOffset = hmp.shadowOffset,
                     outlineColor = hmp.outlineColor and DeepCopy(hmp.outlineColor) })
    -- 粗外框的血條（新粗獷）：硬陰影要墊在能量條底下，底色層級一起抄（襯底子框 ＝ 最底層 − 1，理由見 BrutalBig）
    local hostOut = math.max(0, tonumber(hhp.outline) or 0)
    if hostOut > 0 then els.hpbar.bgLevel = hhp.bgLevel end
    -- 斜切：兩條的左斜邊接成同一條線（大框也是這樣排，見 SlantBig）。gap ＝ 血條底到能量條頂（往下為正）
    --   「/」：能量條在下、往左下延伸 ⇒ 血條往右挪 K ×（gap ＋ 能量條高），能量條留在 inset
    --   「\」（鏡像）：往右下延伸 ⇒ 能量條往右挪 K ×（血條高 ＋ gap），血條留在 inset
    if hhp.shape == "slant" and hmp.shape == "slant" and ns.Shapes then
        local K = ns.Shapes.SLANT_K
        local gap = ((hhp.y or 0) - (hhp.h or 0)) - (hmp.y or 0)
        local d = hhp.shapeFlip and K * (HP + gap) or K * (gap + (hmp.h or 0))
        local bar = hhp.shapeFlip and els.mpbar or els.hpbar
        bar.x, bar.w = bar.x + d, bar.w - d
    end
    if box then
        -- 底板：寬到 76 為止（窄框整個框寬）、高＝那一行 ＋ 1（壓在血條最上面那 1px 上）；
        -- 新粗獷的名牌與紋章的緞帶不壓血條（高＝主框名牌的高），字色、描邊、外框色與外框粗細照主框。
        -- 同一行右端有百分比時名牌讓開它：寬 ≤ W − 1 − 百分比寬 − 名牌凸出右緣的量
        --   新粗獷：粗框與陰影 4.5（隊伍的目標 90 寬 ⇒ 46.5；目標的目標 120 寬照舊 76）
        --   緞帶：燕尾外框往右凸出 2.08 × 0.9 ≈ 1.9 取 2（隊伍的目標 90 寬 ⇒ 49）
        --   宣紙：沒有凸出（撕邊在紙的矩形裡）⇒ 0（隊伍的目標 90 寬 ⇒ 51）。百分比是這裡的預設白字描邊，
        --     放在紙外面才看得清楚（主框的朱色字壓在紙上，這裡不抄字色）
        local plateW = math.min(W, 76)
        local plateOut = (brutal and 4.5) or (ribbon and 2) or 0
        if plate and wide and not pctInBar then plateW = math.min(plateW, W - 1 - pctW - plateOut) end
        els.texts = {
            TextDef{ pattern = "[name]", x = 0, y = ty, w = plateW, h = plate and th or (th + 1), size = 10,
                     justifyH = "CENTER", justifyV = "MIDDLE", box = true, boxAccent = boxAccent,
                     boxStyle = boxStyle, boxFlip = boxFlip,
                     color = plate and nameDef.color and DeepCopy(nameDef.color) or nil, flags = plate and nameDef.flags or nil,
                     outlineColor = plate and nameDef.outlineColor and DeepCopy(nameDef.outlineColor) or nil,
                     boxOutline = plate and nameDef.boxOutline or nil },
        }
    else
        local nx = inset + (above and 1 or 3)
        local full = pctInBar or not wide
        els.texts = {
            TextDef{ pattern = "[name]", x = nx, y = ty, w = full and (W - 2 * nx) or (W - nx - inset - pctW), h = th,
                     size = (wide and th >= 13) and 11 or 10, justifyV = "MIDDLE" },
        }
    end
    if status then
        tinsert(els.texts, TextDef{ pattern = status, x = 0, y = ty, w = W, h = th, size = 10,
                                    justifyH = "CENTER", justifyV = "MIDDLE", level = 10 })
    end
    Put(u.frame, { w = W, h = H })
    -- 粗外框＋硬陰影（新粗獷）凸出框外：條的粗框＋陰影凸出框底與右緣 ⇒ 框下方的光環列與團標往外讓 pad
    -- （＝ 血條粗框 ＋ 陰影偏移：大框 1.6 ＋ 3 ＝ 4.6，蓋過能量條底凸出的 1.2 ＋ 2）；名牌的粗框凸出框頂 1.5 ⇒
    -- 框上方的減益列從 1 讓到 3。其餘樣式 pad 0、沒有粗框名牌 ＝ 不動
    local pad = hostOut > 0 and (hostOut + (hhp.shadow == "hard" and (tonumber(hhp.shadowOffset) or 3) or 0)) or 0
    -- 霓虹面板的光暈（寬 4 ＋ 外框 1 實體像素）四邊都凸出框外 ⇒ 光環列與團標往外讓 Neon.AURA_PUSH（同 Neon.Big），
    -- 框上方的減益列從 1 讓到 5
    if neon then pad = math.max(pad, Neon.AURA_PUSH) end
    -- 光環（預設多半是關的）：同經典的擺法，只把框高代進去。
    --   專注的目標：兩排都在框下方（減益貼框底留 1、增益接在下面）；其餘：減益在框上方（y = 1 不動）、增益貼框底留 1
    if unitKey == "focustarget" then
        Aura(els, "debuffs", { y = -(H + 1 + pad) })
        Aura(els, "buffs",   { y = -(H + 1 + pad) - 19 - 1 })
    else
        Aura(els, "buffs", { y = -(H + 1 + pad) })
        if box and brutal then Aura(els, "debuffs", { y = 3 }) end
        if neon then Aura(els, "debuffs", { y = 1 + Neon.AURA_PUSH }) end
    end
    -- 團標：框**右邊外側**、對著名字與兩條那一段垂直置中，大小維持經典。
    -- 不放框頂正中：名字在條上方那一行的樣式，標記會直接壓在名字上（實機回報）。
    -- 這些框都貼在主框的右邊或上方，自己的右邊外側是空的。
    local rt = els.icons and els.icons.raidtarget
    if rt then
        local size = rt.w or 15
        local top = above and ty or 0               -- 那一段的頂（頭像方塊：條在整張牌的最底下）
        Icon(els, "raidtarget", W + 2 + pad, top - ((H + top) - size) / 2, size)
    end
    -- 鬥陣特攻：上面照抄的條的 y／h 與文字列不動，兩條的 x／w 與文字的 x／w 照兩條斜線重算、B 款補底板（Ow.MiniFix）。
    -- 認法：主框的血條帶 edgeCut（前緣切斜，只有鬥陣特攻會寫）；其餘樣式一律不進來
    -- 第一版／第二版從主框的頭像形狀分：六角（hex）是鬥陣特攻 2
    if hhp.edgeCut == true then
        local hpt = host.elements.portrait
        if type(hpt) == "table" and hpt.shape == "hex" then OwHex.MiniFix(u, host) else Ow.MiniFix(u, host) end
    end
end

------------------------------------------------------------
-- 首領框的收尾（每款樣式先照「目標側」排完再過這一支）
--
-- 首領一直在施法，施法條不能蓋在框上（會擋住名字與血量）⇒ 放框的**下方**，寬＝條那一欄。
-- 減益（只看自己的，預設開）在框的上方、右緣對齊框右緣往左長（growth RLBT：x／y 釘右下角）；
-- 增益（預設關）在框左邊外側往左長（RLTB：x 釘整排右緣）；團標在框左邊外側垂直置中，增益再往左讓開。
-- 施法條跟框留 2px 縫：選取邊框（預設 2px）往框外長，要整條落在縫裡（施法條在覆蓋層、比邊框高）。
-- 格距：框高 ＋ 施法條（2 ＋ 14）＋ 下一格的減益列（4 ＋ 18）＋ 層數與空隙 5 ⇒ 框高 ＋ 43
-- （v31 縫從 1 加到 2 時沒動格距，空隙從 6 讓出 1，首領框的位置不變）
------------------------------------------------------------
local BOSS_CB_H = 14
local function BossFix(u)
    local els = u.elements
    local W, H = u.frame.w, u.frame.h
    local hp = els.hpbar
    local cx, cw = hp.x or 0, hp.w or W
    u.frame.spacing = H + 2 + BOSS_CB_H + 4 + 18 + 5
    local cb = els.castbar
    if cb then
        Put(cb, { x = cx, y = -(H + 2), w = cw, h = BOSS_CB_H })
        Put(cb.icon,  { x = 0, y = 0, w = BOSS_CB_H, h = BOSS_CB_H })
        Put(cb.spell, { x = BOSS_CB_H + 3, y = 0, w = math.max(20, cw - BOSS_CB_H - 3 - 44), h = BOSS_CB_H,
                        size = 10, justifyH = "LEFT", justifyV = "MIDDLE" })
        -- 圓頭施法條（膠囊、水彩）：秒數讓開右端的圓頭（半徑 BOSS_CB_H ÷ 2），左端的圓頭就是圓形圖示
        local tx = cb.shape == "pill" and -(BOSS_CB_H / 2) or -3
        Put(cb.time,  { x = tx, y = 0, w = cw, h = BOSS_CB_H, size = 9, justifyH = "RIGHT", justifyV = "MIDDLE" })
        -- 施法目標（預設關）：條內右上角（條上方就是框本身）
        Put(cb.castTarget, { x = -3, y = 0, w = cw, h = 10, size = 9, justifyH = "RIGHT", justifyV = "TOP" })
        -- 斜切施法條（鬥陣特攻兩款，Styles.SlantCastbar）：上面照矩形排的圖示在 x 0、會被左斜邊切掉 ⇒ 同一個矩形照斜切重排
        -- （施法目標一樣在條內）。其餘樣式照舊
        if cb.shape == "slant" then Styles.SlantCastbar(cb, cx, -(H + 2), cw, BOSS_CB_H, true, true) end
    end
    -- 名牌凸出框頂的樣式（掛牌）：減益列再往上讓開它
    local over = 0
    for _, t in ipairs(els.texts or {}) do
        if t.box and (t.y or 0) > over then over = t.y end
    end
    -- 頭像的頭頂凸出框頂（鬥陣特攻 2 的六角頭像 popout，頭像在右端）：減益列原本右緣對齊框右緣、往左長 ⇒ 正好疊在冒出來的頭上。
    -- 右緣改到六角外框的左緣再留 6（＝ 內容區的右緣附近），往左長；不動格距：下一格的頭頂凸出 ≈ 12、碰不到上一格的施法條
    -- （施法條底 H ＋ 16、下一格的頭頂 H ＋ 43 − 12.2 ＝ H ＋ 30.8）。其餘樣式照舊（右緣 ＝ 框右緣）
    local dx = W
    local pt = els.portrait
    if type(pt) == "table" and pt.enabled ~= false and pt.shape == "hex" and (tonumber(pt.popout) or 0) > 0 then
        local rw = ns.Shapes.HexRingSize(pt.w, pt.h)
        dx = (pt.x or 0) + ((pt.w or 0) - rw) / 2 - 6
    end
    Aura(els, "debuffs", { x = dx, y = over > 0 and (over + 3) or 4 })
    local bs = math.min(23, H)
    Aura(els, "buffs", { x = -28, y = 0, w = bs, h = bs })
    Icon(els, "raidtarget", -24, -math.max(0, (H - 20) / 2), 20)
end

-- 斜線格（Styles.FLOAT_CB_LATTICE，鬥陣特攻六角；2026-12-02 使用者：「首領也是」）：BossFix 排好的框下方施法條（y −(H ＋ 2)、高 14）
-- 整條沿斜邊平移、兩端接在血條斜邊的延長線上。條在血條下面 ⇒ 往左移：x 1.8 ⇒ −8.82（左下角凸出框左緣 8.8，
-- 框左邊外側的團標在 −24..−4、高度在框的半高，碰不到）、右端 142.15 ⇒ 132.61
function Styles.BossLattice(u)
    local cb, hp = u.elements.castbar, u.elements.hpbar
    if type(cb) ~= "table" or type(hp) ~= "table" or cb.shape ~= "slant" then return end
    local y, h = tonumber(cb.y) or 0, tonumber(cb.h) or BOSS_CB_H
    local x1, x2 = Styles.LatticeSpan(hp, y - h, y, ns.Shapes.CapSlope("slant"))
    Styles.SlantCastbar(cb, x1, y, x2 - x1, h, true, true)
end

------------------------------------------------------------
-- 浮在框上方的施法條（套用時選「不重疊」、而且這個單位原本是蓋在框上的：玩家／目標／寵物／隊伍；
-- Styles.CASTBAR_OPTION，Styles.Build 在樣式排完之後叫）
--
-- 只改施法條與跟它撞到的東西，其餘照樣式原樣：
--   大小：條高 大框（玩家／目標）13、小框（寵物／隊伍）11；跟框本體的縫 3／2（同膠囊的圓頭施法條）。
--   水平：條那一欄 ＝ 血條的 x..x＋w（同膠囊：頭像在旁邊的款不蓋頭像）。跨在框頂角落的小圖示（隊長、狀態、PvP、觀察鈕）
--     跟條（含外框、硬陰影）有交集 ⇒ 那一端往內縮到離圖示 3（滿版那一欄的款：玩家 22..200（隊長 7..19）、經典的目標 22..177（觀察鈕 180 起））。
--   垂直：條（含外框與硬陰影）的底 ＝ 框本體在條那一段的最高點（Styles.FloatBodyTop）＋ FLOAT_CB_TOP（畫出來的、表裡讀不到的）＋ 縫。
--   長相：從血條抄 FLOAT_CB_LOOK（形狀、鏡像、分格、邊框、粗外框、外框色、陰影）。例外：
--     斜格（pips，鬥陣特攻）⇒ 斜切：斜格的填充前緣要另外補楔形（只有血條有，Elements/Health.lua 的 edgeCut），施法條斜切兩端就好；
--     膠囊 ⇒ 直接走 RoundCastbar（目前會問這題的樣式沒有膠囊血條，留著給以後）；
--     外框色 "unit"：施法條的 ApplyBar 沒有 uf（不登記單位色）⇒ 退回 borderColor／全域邊框色（目前沒有樣式的血條用 "unit"）。
--     填充不透明（barAlpha 1：不蓋東西）、不畫火花（2.2 倍條高，會戳到框和減益；寫 false 不寫 nil，MergeDefaults 會補回預設）。
--   圖示與文字：Styles.ShapedCastbar（圖示 h × h 在頭像那一側、讓開端蓋；頭像是圓的就用圓圖示）。
--   團標：跟條撞到 ⇒ 搬到框外、條的遠端那一側、垂直對齊條的中線（玩家 x ＝ 框寬 ＋ 3；目標 x ＝ −(20 ＋ 3)，
--     但目標的狀態圖示跨在左上角（−8..6）⇒ 再往外推到離它 3：x ＝ −31）。
--     那裡的鄰居：玩家右邊外側是 PvP、目標左邊外側是觀察鈕與 PvP，都在框的半高（OuterIcons）；矮的框（高 ≤ 28）它們的頂
--     貼著框頂，團標的底改成至少離它們 1（中線往上偏 1～1.5）。
--     隊伍：收到框左邊外側下半（同 PartyTail；框頂上方是減益列、右邊外側貼著隊伍的目標）。
--     對戰：兩個框朝中央只隔 16，框外放不下 ⇒ 收在條的遠端、條讓出來（FLOAT_RT_INSIDE）。
--   減益列（往上長、y 釘底邊）：原本在框上方的 ⇒ 新 y ＝ 條頂（含外框）＋ 原本離框本體的縫（＝ 原 y − 框本體在減益列那一段的最高點，
--     至少 FLOAT_DEBUFF_GAP ＝ 2：水墨原本離圓相只有 1，那是對著柔邊的墨跡量的，換成邊緣俐落的施法條看起來擠，2026-12-01 改），
--     但不低於原本的 y（原本已經為了更高的東西讓過的就照原位）。
--   隊伍：格距（frame.spacing，autoSpacing 關掉時的備用）加上減益列往上搬的量；自動步距（ns.AutoStackStep）自己算得到條與減益列。
--   寵物：寵物的目標（預設貼在寵物上方）往上抬同一個量，見 Styles.CastbarAnchor。
-- ⚠ 全部掛在 Styles 上、不開檔案層 local：拆檔前是為了繞 main chunk 200 個 local 的上限；別的樣式檔也直接叫 Styles.*，別改回 local
------------------------------------------------------------
Styles.FLOAT_CB = { big = { h = 13, gap = 3 }, small = { h = 11, gap = 2 } }
Styles.FLOAT_CB_LOOK = { "shape", "shapeFlip", "segments", "border", "borderColor", "outline", "outlineColor",
                         "shadow", "shadowOffset", "shadowAlpha" }
-- [樣式] ＝ 框本體另外凸出框頂多少（畫出來的裝飾，設定表裡讀不到；看出圖補）：
--   霓虹：面板外面一圈光暈 4 ＋ 外框 1 實體像素 ＝ 5 ⇒ 墊 2：大框條底 2 ＋ 3 ＝ 5 剛好在光暈外緣；小框 2 ＋ 2 ＝ 4，
--     只碰到光暈最外面那一格（alpha 剩幾 %，同隊伍、目標的減益列隔 4 的道理，見 Neon 那一節）
Styles.FLOAT_CB_TOP = { neon = 2 }
Styles.FLOAT_RT_INSIDE = { versus = true }
-- [樣式] ＝ 條那一欄改成「斜線格」：血條、魔力條的斜邊（斜率 Shapes.CapSlope）往上延長，施法條兩端的斜切面接在同一條線上
--   ＝ 整條沿斜邊平移、寬不變（血條的 x 是底邊那一端、x＋w 是頂邊那一端，條底高出血條底 Δ ⇒ 左端 ＋KΔ；頂同理；鏡像「\」反過來）。
--   鬥陣特攻（六角頭像）2026-12-02 使用者要的（「讓左側斜切面對齊」）：K ＝ 0.36，大框血條底 −54.5、頂 −43.5，條 4..17 ⇒
--     玩家 x 66.69 ⇒ 87.75（＝ 66.69 ＋ 0.36 × 58.5）、右端 207.04 ⇒ 228.82（＋ 0.36 × 60.5，凸出框右緣 8.8）；
--     目標 1.8 ⇒ 22.86（原本被隊長圖示 7..19 頂到 22）、右端 ⇒ 163.93（六角頭像從 165.37 起）。
--     隊伍（小框：條高 11、條 3..14）43.53 ⇒ 55.41、右端 166.84（凸出框右緣 6.8，懸在隊伍的目標左上角的上方：那裡框頂以上是空的）；
--     寵物 48.73 ⇒ 62.05、右端 157.56（凸出 7.6：寵物右邊隔 10 是玩家框左上角的狀態圖示，條底比它的頂高 3，碰不到）。
--   左右兩端一律在線上、不另外收（使用者 2026-12-02：「施法的左右都要切齊，在六角形模式下」）。
--   專注（條本來就浮在框上方，OwHex.Big）與首領（條在框下方，Styles.BossLattice）也走斜線格。
--   條往中間多伸 21.78 ⇒ 玩家、目標框各往外挪（STYLE_POS），不然中間的冷卻管理器會蓋到
Styles.FLOAT_CB_LATTICE = { ow = true, ow2 = true }
-- 斜線格的兩端：條底 b、條頂 t（框座標、往上為正）時，接在血條 hp 兩條斜邊延長線上的 x1（底邊那一端）、x2（頂邊那一端）。
-- k ＝ 斜率（Shapes.CapSlope）；flip ＝ 鏡像「\」（兩端反過來：x1 是頂邊那一端）。浮空、專注、首領的施法條共用這一支
function Styles.LatticeSpan(hp, b, t, k, flip)
    local hx, hw, hy = tonumber(hp.x) or 0, tonumber(hp.w) or 0, tonumber(hp.y) or 0
    local hb = hy - (tonumber(hp.h) or 0)
    local dB, dT = k * (b - hb), k * (t - hy)
    if flip then return hx - dT, hx + hw - dB end
    return hx + dB, hx + hw + dT
end
Styles.FLOAT_DEBUFF_GAP = 2
-- 水墨的圓相凸出頭像外 0.386R（同 INK_OUT_BIG 等的算式）
Styles.ENSO_OUT = 0.386

-- 頭像（含畫在外面的框）的頂，框座標：圓相 ＋0.386R、六角框的柔光（Shapes.HexRingSize，同心）、
-- 印章框（邊長 ＝ 短邊 ÷ (inner ＋ 重疊量)，同心，同 Elements/Portrait.lua）、像素框／白圈（外擴 ringWidth）；其餘 ＝ 頭像矩形的頂。
-- 3D 頭頂凸出（popout：模型框的上緣 ＝ 頭像矩形頂往上 popout，Elements/Portrait.lua）取兩者較高的
function Styles.PortraitTop(p)
    local y, w, h = tonumber(p.y) or 0, tonumber(p.w) or 0, tonumber(p.h) or 0
    local S, M = ns.Shapes, ns.Media
    local top = y
    if p.ring == "enso" then
        top = y + math.min(w, h) / 2 * Styles.ENSO_OUT
    elseif p.ring == "hex" and S and S.HexRingSize then
        local _, _, _, gh = S.HexRingSize(w, h)
        top = y - h / 2 + gh / 2
    elseif p.ring == "seal" and S and S.SEAL_OVERLAP and M and M.CRAFT_SEAL then
        top = y - h / 2 + math.min(w, h) / (M.CRAFT_SEAL.inner + S.SEAL_OVERLAP) / 2
    elseif p.ring == "pixel" or p.ring == "white" then
        top = y + (tonumber(p.ringWidth) or 2)
    end
    local pop = p.mode == "3d" and tonumber(p.popout) or 0
    if pop > 0 then top = math.max(top, y + pop) end
    return top
end

-- 文字底板（box）的粗框往外凸多少：新粗獷 1.5、緞帶 0.9（同 Elements/Texts.lua 的 BRUTAL_OUTLINE／RIBBON_OUTLINE），其餘 0
function Styles.BoxOutline(t)
    local brutal = t.boxStyle == "brutal" or t.boxStyle == "brutalDark"
    return tonumber(t.boxOutline) or (brutal and 1.5) or (t.boxStyle == "ribbon" and 0.9) or 0
end

-- 框本體在 x1..x2 這一段的最高點（框座標、往上為正，至少 0 ＝ 框頂）：兩條（含粗外框）、兩條與框的文字、
-- 頭像（含畫在外面的框，PortraitTop）、框的裝飾（frame.decor）。小圖示、光環、施法條本身不算（小圖示另外讓、光環跟著條搬）。
-- 文字估字面、不看整個文字框：TOP 對齊 ＝ 文字框的頂；MIDDLE／BOTTOM 照字級（≈ 字面高）從文字框的中線／底往上算
--   （經典的狀態字、寵物的百分比，文字框都比字高很多，照框頂算的話條會被頂到半空中）；
--   有底板的 ＝ 整個底板＋粗框（新粗獷 1.5、緞帶 0.9，同 Elements/Texts.lua 的 BRUTAL_OUTLINE／RIBBON_OUTLINE）
function Styles.FloatBodyTop(u, x1, x2)
    local els = u.elements
    local top = 0
    local function Hit(x, w)
        x = tonumber(x) or 0
        return x < x2 and x + (tonumber(w) or 0) > x1
    end
    local function Text(t, ox, oy)
        if type(t) ~= "table" or t.enabled == false or not Hit(ox + (tonumber(t.x) or 0), t.w) then return end
        local y, h, s = oy + (tonumber(t.y) or 0), tonumber(t.h) or 0, tonumber(t.size) or 12
        if t.box then
            y = y + Styles.BoxOutline(t)
        elseif t.justifyV == "BOTTOM" and h > s then
            y = y - (h - s)
        elseif t.justifyV ~= "TOP" and h > s then
            y = y - (h - s) / 2
        end
        if y > top then top = y end
    end
    for _, name in ipairs({ "hpbar", "mpbar" }) do
        local b = els[name]
        if type(b) == "table" and b.enabled ~= false then
            if Hit(b.x, b.w) then top = math.max(top, (tonumber(b.y) or 0) + math.max(0, tonumber(b.outline) or 0)) end
            for _, t in ipairs(b.texts or {}) do Text(t, tonumber(b.x) or 0, tonumber(b.y) or 0) end
        end
    end
    for _, t in ipairs(els.texts or {}) do Text(t, 0, 0) end
    local p = els.portrait
    if type(p) == "table" and p.enabled ~= false and Hit(p.x, p.w) then top = math.max(top, Styles.PortraitTop(p)) end
    for _, d in ipairs(u.frame.decor or {}) do
        if type(d) == "table" and Hit(d.x, d.w) then top = math.max(top, tonumber(d.y) or 0) end
    end
    return top
end

-- 浮空施法條的圖示與文字（RoundCastbar 的通用版：條是什麼形狀都行，形狀已經寫在 cb.shape）。
--   圖示 h × h 在頭像那一側的端點、讓開端蓋寬（斜切 K·h；矩形、分格、毛筆 0）⇒ 整個落在條身裡；round ＝ 圓圖示（白圈 1）
--   法術名接在圖示後面（＋ 3）、寬到秒數之前；秒數在遠端、讓開端蓋 ＋ 3。字級同 RoundCastbar（大框 11／10、小框 10／9），
--   秒數的字寬也同那邊（40／36）
--   施法目標（預設關）：條的正上方一行、靠遠端（同 RoundCastbar）
--   right ＝ 頭像在右：圖示在右端、法術名靠右、秒數靠左
function Styles.ShapedCastbar(cb, x, y, w, h, right, small, round)
    local cap = ns.Shapes.CapWidth(cb.shape, h)
    local timeW = small and 36 or 40
    local pad = cap + h + 3
    local far = cap + 3
    Put(cb, { x = x, y = y, w = w, h = h, barAlpha = 1, showSpark = false })
    Put(cb.icon, { x = right and (w - cap - h) or cap, y = 0, w = h, h = h })
    if round then Put(cb.icon, { shape = "circle", ringWidth = 1 }) end
    Put(cb.spell, { x = right and (far + timeW) or pad, y = 0, w = math.max(20, w - pad - far - timeW), h = h,
                    size = small and 10 or 11, justifyH = right and "RIGHT" or "LEFT", justifyV = "MIDDLE" })
    Put(cb.time,  { x = right and far or -far, y = 0, w = w, h = h, size = small and 9 or 10,
                    justifyH = right and "LEFT" or "RIGHT", justifyV = "MIDDLE" })
    Put(cb.castTarget, { x = 0, y = 12, w = w, h = 12, size = 9,
                         justifyH = right and "LEFT" or "RIGHT", justifyV = "BOTTOM" })
end

function Styles.FloatCastbar(u, unitKey, styleId)
    local els = u.elements
    local cb, hp = els.castbar, els.hpbar
    local S = ns.Shapes
    if type(cb) ~= "table" or type(hp) ~= "table" or not S then return end
    local W, H = tonumber(u.frame.w) or 0, tonumber(u.frame.h) or 0
    local small = unitKey == "pet" or unitKey == "party"
    local dim = small and Styles.FLOAT_CB.small or Styles.FLOAT_CB.big
    local h, gap = dim.h, dim.gap
    -- 頭像那一側：側邊的頭像（寬不到框寬一半）看它在哪一半（水墨、水彩的寵物頭像在右）；
    -- 滿版的頭像（經典、橫幅、掛牌）或沒有頭像 ⇒ 照目標側
    local right = TARGET_SIDE[unitKey] == true
    local p = els.portrait
    local hasP = type(p) == "table" and p.enabled ~= false
    if hasP and (tonumber(p.w) or 0) < W / 2 then right = (tonumber(p.x) or 0) + (tonumber(p.w) or 0) / 2 > W / 2 end

    -- 長相：照抄血條（表就深拷貝：同一張表掛兩個地方的話，設定頁改一邊另一邊跟著變）
    local look = {}
    for _, k in ipairs(Styles.FLOAT_CB_LOOK) do
        local v = hp[k]
        if type(v) == "table" then v = DeepCopy(v) end
        look[k] = v
    end
    if look.shape == "pips" then look.shape = "slant" end
    local shape = S.Normalize(look.shape)
    -- 條實際畫到哪（框座標）：外框往四邊外擴 t（粗外框；沒有的話端蓋形狀補 1px 襯底，同 Shapes.ApplyBar），
    -- 斜邊那兩端外擴 ex ＝ t(√(1＋k²)＋k)（同 Shapes.Backing）；硬陰影再往右下多 d
    local t = math.max(0, tonumber(look.outline) or 0)
    if t <= 0 and S.AutoBacking(shape) and look.border ~= false then t = 1 end
    local k = S.CapSlope(shape)
    local ex = t * (math.sqrt(1 + k * k) + k)
    local d = look.shadow == "hard" and (tonumber(look.shadowOffset) or S.HARD_OFFSET or 3) or 0
    local x1 = tonumber(hp.x) or 0
    local x2 = x1 + (tonumber(hp.w) or 0)

    -- 垂直：條的底 ＝ 框本體最高點 ＋ 補的凸出量 ＋ 縫 ＋ 條自己往下凸出的（外框、硬陰影）
    local bottom = Styles.FloatBodyTop(u, x1 - ex, x2 + ex + d) + (Styles.FLOAT_CB_TOP[styleId] or 0) + gap + t + d
    -- 斜線格（FLOAT_CB_LATTICE）：整條沿斜邊平移到兩端接在血條斜邊的延長線上；平移後那一段的框本體更高 ⇒ 照新的底再算一次
    if Styles.FLOAT_CB_LATTICE[styleId] and k > 0 then
        for _ = 1, 2 do
            x1, x2 = Styles.LatticeSpan(hp, bottom, bottom + h, k, look.shapeFlip)
            local nb = Styles.FloatBodyTop(u, x1 - ex, x2 + ex + d) + (Styles.FLOAT_CB_TOP[styleId] or 0) + gap + t + d
            if nb <= bottom then break end
            bottom = nb
        end
    end
    local top = bottom + h
    local vB, vT = bottom - t - d, top + t          -- 含外框、陰影的上下緣
    local function Rect(e)                          -- 左、上、右、下
        local x, y = tonumber(e.x) or 0, tonumber(e.y) or 0
        return x, y, x + (tonumber(e.w) or 0), y - (tonumber(e.h) or 0)
    end
    local function Hits(e) return Styles.CornerHits(e, x1, x2, vB, vT, ex, d) end

    -- 跨在框頂角落的小圖示：那一端往內縮到離圖示 3（Styles.ClearCorners）；斜線格的兩端不能縮 ⇒ 改推圖示（Styles.PushCorners）
    local icons = els.icons or {}
    if Styles.FLOAT_CB_LATTICE[styleId] and k > 0 then
        Styles.PushCorners(els, x1, x2, vB, vT, ex, d)
    else
        x1, x2 = Styles.ClearCorners(els, x1, x2, vB, vT, ex, d)
    end

    -- 團標（理由見上面檔頭）
    local rt = icons.raidtarget
    if Hits(rt) then
        local rs = tonumber(rt.w) or 20
        local ry = bottom + h / 2 + rs / 2          -- 垂直對齊條的中線
        if unitKey == "party" then
            Icon(els, "raidtarget", -17, -math.max(11, H - 14), 14)
        elseif Styles.FLOAT_RT_INSIDE[styleId] then
            if right then
                Icon(els, "raidtarget", x1, ry, rs)
                x1 = x1 + rs + 3 + ex
            else
                Icon(els, "raidtarget", x2 - rs, ry, rs)
                x2 = x2 - rs - 3 - ex - d
            end
        else
            local rx = right and -(rs + 3) or (W + 3)
            -- 那一側跨在框角上的小圖示（目標的狀態圖示在 −8..6）：再往外推到離它 3（目標 ⇒ −8 − 3 − 20 ＝ −31）
            for _, e in ipairs({ icons.status or false, icons.leader or false }) do
                if type(e) == "table" and (tonumber(e.y) or 0) > 0 then
                    local l, _, r = Rect(e)
                    if right and l < rx + rs + 3 and r > rx - 3 then rx = math.min(rx, l - 3 - rs) end
                    if not right and r > rx - 3 and l < rx + rs + 3 then rx = math.max(rx, r + 3) end
                end
            end
            -- 框外側的 PvP、觀察鈕在框的半高、團標底下：矮的框（框高 ≤ 28）它們的頂貼著框頂，團標的底至少離它們 1
            for _, e in ipairs({ icons.pvp or false, els.inspect or false }) do
                if type(e) == "table" then
                    local l, tp, r = Rect(e)
                    if l < rx + rs and r > rx and tp + 1 > ry - rs then ry = tp + 1 + rs end
                end
            end
            Icon(els, "raidtarget", rx, ry, rs)
        end
    end

    Put(cb, look)
    if look.shape == "pill" then
        Styles.RoundCastbar(cb, x1, top, x2 - x1, h, right, small)
    else
        Styles.ShapedCastbar(cb, x1, top, x2 - x1, h, right, small, hasP and p.shape == "circle")
    end

    -- 減益列：原本在框上方的搬到條的上面，離條的縫 ＝ 原本離框本體的縫
    local db = els.debuffs
    local lift = math.max(0, vT)
    if type(db) == "table" and (tonumber(db.y) or 0) > 0 then
        local n = math.max(1, math.min(tonumber(db.perRow) or 8, tonumber(db.maxCount) or 8))
        local rw = n * (tonumber(db.w) or 20) + (n - 1) * (tonumber(db.spacing) or 0)
        local dl = tonumber(db.x) or 0
        if (db.growth or "LRBT"):sub(1, 2) == "RL" then dl = dl - rw end        -- 往左長：x 釘右緣
        if dl < x2 + ex + d and dl + rw > x1 - ex then
            -- 不會比原本低：原本已經為了更高的東西往上讓過的（例：頭頂凸出框頂的頭像），條比那個東西矮 ⇒ 照原位
            local oldY = tonumber(db.y)
            local newY = math.max(oldY, vT + math.max(Styles.FLOAT_DEBUFF_GAP, oldY - Styles.FloatBodyTop(u, dl, dl + rw)))
            Aura(els, "debuffs", { y = newY })
            lift = newY - oldY
        end
    end
    if unitKey == "party" and tonumber(u.frame.spacing) then
        u.frame.spacing = u.frame.spacing + lift
    end
end

------------------------------------------------------------
-- 寵物選「不重疊」時，寵物的目標往上抬（2026-12-01 使用者定案）
--
-- 寵物的目標預設貼在寵物**上方**（BOTTOMLEFT 貼寵物的 TOPLEFT、y 22，Core/DB.lua 的 ANCHOR_PAIRS 換算；新粗獷／霓虹再抬 3，
-- SHAPE_ANCHOR）。寵物的施法條浮到框頂上方、框上方的減益列跟著往上搬（FloatCastbar）之後，寵物的目標往上抬**同一個量**，
-- 跟減益列的距離不變：
--   抬多少 ＝ 寵物「框頂上方最高的東西」浮空後 − 原本（Styles.FloatTopExtent：減益列的頂；減益列不在框上方時是施法條頂）
--   例：精簡條 減益列 1..20 ⇒ 14..33，抬 13（y 22 ⇒ 35）；新粗獷 3..22 ⇒ 20.4..39.4，抬 17.4（25 ⇒ 42.4）
-- 只抬貼在寵物**上方**的（宿主是寵物、relPoint 含 TOP）；寵物沒浮空（沒選、選的跟原本一樣、膠囊這種本來就不壓條的）⇒ 不動。
-- 用在兩個地方（同一支，數字才不會兩份）：Styles.Build 寫進寵物的目標的貼法（MiniBuild 的主框走 Styles.Build(MINI_HOST, 樣式, ch)，
-- 選項是同一份）；StyleAnchor（Styles.CopyPreserved 判斷「存檔的貼法是不是上一個樣式帶的」，照存檔的 styleOpts 算，
-- 不然抬過的貼法會被當成玩家拖過的、換樣式時留下來）。
------------------------------------------------------------
function Styles.FloatTopExtent(u)
    local els = u.elements
    local top = 0
    local db = els.debuffs
    if type(db) == "table" and (tonumber(db.y) or 0) > 0 then
        local up = (db.growth or "LRBT"):find("BT", 1, true)
        top = math.max(top, db.y + (up and (tonumber(db.h) or 0) or 0))
    end
    local cb = els.castbar
    if type(cb) == "table" and (tonumber(cb.y) or 0) > 0 then
        top = math.max(top, cb.y + math.max(0, tonumber(cb.outline) or 0))
    end
    return top
end

-- ch：已經過 ResolveChoices 的選項
function Styles.PetFloatLift(styleId, ch)
    if type(ch) ~= "table" or Styles.CastbarChoice(styleId, "pet", ch.castbar) ~= "separate" then return 0 end
    local plain = {}
    for k, v in pairs(ch) do
        if k ~= "castbar" then plain[k] = v end
    end
    local before, after = Styles.Build("pet", styleId, plain), Styles.Build("pet", styleId, ch)
    if not (before and after) then return 0 end
    return math.max(0, Styles.FloatTopExtent(after) - Styles.FloatTopExtent(before))
end

-- 斜線格（Styles.FLOAT_CB_LATTICE）的寵物選「不重疊」：施法條兩端留在斜邊延長線上，右端凸出寵物框（矩形 155.76、六角 157.56），
-- 寵物貼在玩家框左邊 10 外 ⇒ 會撞到玩家框左上角跨出框頂的狀態／隊長圖示（矩形那款 −8..6、y 10..−4；六角那款的在框內 y −10 起，碰不到）
-- ⇒ 寵物往左推到條（外接矩形）離圖示 3：矩形 推 ⌈6.76⌉ ＝ 7（10 ⇒ 17）。2026-12-02 使用者：「施法的左右都要切齊」——不收條、推框。
-- 只算 RIGHT 貼 LEFT（DB.PET_ANCHOR 那種）。回傳要往左推多少（≥ 0）。
-- 會再建一次寵物（Styles.Build 最後又問 CastbarAnchor）⇒ busyPetPush 擋遞迴
function Styles.PetCornerPush(styleId, ch, base)
    if Styles.busyPetPush or not Styles.FLOAT_CB_LATTICE[styleId] or type(ch) ~= "table"
        or Styles.CastbarChoice(styleId, "pet", ch.castbar) ~= "separate" then return 0 end
    local pt, rel = DB.AnchorPoints(base)
    if pt ~= "RIGHT" or rel ~= "LEFT" then return 0 end
    Styles.busyPetPush = true
    local ok, pet, pl = pcall(function() return Styles.Build("pet", styleId, ch), Styles.Build("player", styleId, ch) end)
    Styles.busyPetPush = nil
    local cb = ok and pet and pet.elements.castbar
    if type(cb) ~= "table" or not pl then return 0 end
    local top = ((tonumber(pet.frame.h) or 0) - (tonumber(pl.frame.h) or 0)) / 2 + (tonumber(base.y) or 0)   -- 寵物框頂（玩家框座標）
    local cT = top + (tonumber(cb.y) or 0)
    local cB = cT - (tonumber(cb.h) or 0)
    local cR = (tonumber(base.x) or 0) - (tonumber(pet.frame.w) or 0) + (tonumber(cb.x) or 0) + (tonumber(cb.w) or 0)
    local push = 0
    local icons = pl.elements.icons or {}
    for _, e in ipairs({ icons.status or false, icons.leader or false }) do
        if type(e) == "table" then
            local l, t = tonumber(e.x) or 0, tonumber(e.y) or 0
            if t > cB and t - (tonumber(e.h) or 0) < cT and l < cR + 3 then push = math.max(push, cR + 3 - l) end
        end
    end
    return push
end

-- base：這個樣式本來的貼法（OwnAnchor，沒有就是預設值那份）。要抬（寵物的目標）／推（寵物，PetCornerPush）⇒ 回傳新表；不用 ⇒ nil
function Styles.CastbarAnchor(unitKey, styleId, ch, base)
    if unitKey == "pet" and type(base) == "table" and base.to == "player" then
        local push = Styles.PetCornerPush(styleId, ch, base)
        if push <= 0 then return nil end
        local a = DeepCopy(base)
        a.x = (tonumber(base.x) or 0) - math.ceil(push)
        return a
    end
    if unitKey ~= "pettarget" or type(base) ~= "table" or base.to ~= "pet" then return nil end
    local _, rel = DB.AnchorPoints(base)
    if not (rel and rel:find("TOP", 1, true)) then return nil end
    local lift = Styles.PetFloatLift(styleId, ch)
    if lift <= 0 then return nil end
    local a = DeepCopy(base)
    a.y = (tonumber(base.y) or 0) + lift
    return a
end

------------------------------------------------------------
-- 蓋在條上的施法條（選「重疊」、而且這個單位原本不蓋條：目前只有專注——它的施法條原本浮在框上方，FocusCastbar）
--
-- 範圍 ＝ 專注的「條那一欄」：水平 ＝ 血條的 x／w；垂直 ＝ 血條頂到能量條底（能量條在血條下方、左右跟血條有重疊才算進去，
--   不然只蓋血條）。例：精簡條專注 120 × 27 ⇒ (0, 0, 120, 27)；膠囊那種血條與能量條之間有縫的，縫一起蓋。
--   那一段不到 OVERLAP_CB_MIN（14）高 ⇒ 往上一路蓋到框頂（名字那一行一起蓋，2026-12-01 使用者定案）：細條的款
--   （刊頭、大數字 6、儀表、面板 8、名條 10、掛牌／水墨 11、橫幅／徽章／像素 12）只蓋條的話字與圖示塞不進去。
-- 長相照這款**寵物**那種蓋上去的施法條（使用者指定）：寵物的施法條（Styles.Build("pet", 樣式)）的形狀、邊框、外框、陰影、
--   填充透明度、火花照抄；排法照 RectCastbar（圖示 ＝ 高 − 8、最大 20、垂直置中，窄框的字級）。
--   寵物的施法條是斜切的（之後的鬥陣特攻兩款，Styles.SlantCastbar）就照它排，圖示才不會被斜邊切掉。
--   凸出框頂的名牌（文字底板 box，例：掛牌的名牌凸出框頂 6）跨在施法條的頂邊上 ⇒ 施法條往上蓋到名牌頂（含粗框），
--   不然名牌上半截露在施法條外面，看起來像被切掉一半（2026-12-02 使用者定案）。只跟施法條頂邊共用 1、2 的不算
--   （頁籤的名牌底邊跟血條頂共用 1px 邊框：施法條蓋條那一欄就好，名牌照樣露在上面）。
--   法術名的寬（同 RectCastbar：寬 − 4 − 圖示 − 4 − 秒數 44）不到 OVERLAP_SPELL_MIN（30，約兩個中文字）⇒ 橫向撐到整個框寬
--   （連頭像／名字欄一起蓋，2026-12-02 使用者定案）：名冊（條那一欄 75 ⇒ 法術名 20）、徽章（94 ⇒ 26）法術名與秒數疊在一起；
--   撐開後 120 ⇒ 名冊 66、徽章 58。水墨（37）、鬥陣特攻 2（34）這種還放得下兩三個字的不撐。
-- 光環不動（專注的光環都在框下方）。團標多半原本就為了讓開浮在框上方的施法條搬到框左邊外側（BigTail），那裡照樣空著；
-- 還壓在條那一欄上的（經典的團標跨在框頂正中 (52, 12)）⇒ 搬到同一個位置：框左邊外側、垂直置中（x −20、16 見方）。
------------------------------------------------------------
Styles.OVERLAP_CB_MIN = 14
Styles.OVERLAP_SPELL_MIN = 30
Styles.OVERLAP_CB_LOOK = { "shape", "shapeFlip", "segments", "border", "borderColor", "outline", "outlineColor",
                           "shadow", "shadowOffset", "shadowAlpha", "barAlpha", "showSpark" }
function Styles.OverlapCastbar(u, unitKey, styleId)
    local els = u.elements
    local cb, hp, mp = els.castbar, els.hpbar, els.mpbar
    if type(cb) ~= "table" or type(hp) ~= "table" then return end
    local x, w = tonumber(hp.x) or 0, tonumber(hp.w) or 0
    local top = tonumber(hp.y) or 0
    local bottom = top - (tonumber(hp.h) or 0)
    if type(mp) == "table" and mp.enabled ~= false then
        local mx, mw, mTop = tonumber(mp.x) or 0, tonumber(mp.w) or 0, tonumber(mp.y) or 0
        local mBot = mTop - (tonumber(mp.h) or 0)
        if mTop <= top and mBot < bottom and mx < x + w and mx + mw > x then bottom = mBot end
    end
    if top - bottom < Styles.OVERLAP_CB_MIN then top = 0 end
    for _, t in ipairs(els.texts or {}) do
        if type(t) == "table" and t.box and t.enabled ~= false then
            local tx, tw, ty = tonumber(t.x) or 0, tonumber(t.w) or 0, tonumber(t.y) or 0
            local tTop, tBot = ty + Styles.BoxOutline(t), ty - (tonumber(t.h) or 0)
            if tx < x + w and tx + tw > x and tTop > top and tBot < top - 2 then top = tTop end
        end
    end
    local icon = math.max(8, math.min(top - bottom - 8, 20))
    if Styles.FLOAT_CB_LATTICE[styleId] then
        -- 斜線格（鬥陣特攻六角）：兩條斜邊接在血條斜邊的延長線上（條比血條高、往下蓋到能量條 ⇒ 左端往左 K × 多出來的高）；
        -- 不退回整個框寬（那會蓋到六角頭像）。專注：浮空款 2.16..97.31 ⇒ 0..97.31、底板款 0..150 ⇒ 8.96..91.21
        local x2
        x, x2 = Styles.LatticeSpan(hp, bottom, top, ns.Shapes.SLANT_K)
        w = x2 - x
    elseif w - (4 + icon + 4) - 44 < Styles.OVERLAP_SPELL_MIN then
        x, w = 0, tonumber(u.frame.w) or w
    end
    -- 長相：照抄寵物的施法條（沒有的鍵不寫 nil：MergeDefaults 會補回預設；形狀另外清成矩形）
    local pet = Styles.Build("pet", styleId)
    local pcb = pet and pet.elements.castbar or {}
    for _, k in ipairs(Styles.OVERLAP_CB_LOOK) do
        local v = pcb[k]
        if v ~= nil then cb[k] = type(v) == "table" and DeepCopy(v) or v end
    end
    if pcb.shape == nil and cb.shape ~= nil then cb.shape = "rect" end
    if cb.shape == "slant" and Styles.SlantCastbar then
        Styles.SlantCastbar(cb, x, top, w, top - bottom, true)
    else
        RectCastbar(cb, x, top, w, top - bottom, true)
    end
    local rt = els.icons and els.icons.raidtarget
    if type(rt) == "table" then
        local rx, ry, rw, rh = tonumber(rt.x) or 0, tonumber(rt.y) or 0, tonumber(rt.w) or 0, tonumber(rt.h) or 0
        if rx < x + w and rx + rw > x and ry > bottom and ry - rh < top then
            local H = tonumber(u.frame.h) or 0
            Icon(els, "raidtarget", -20, -(H - 16) / 2, 16)
        end
    end
end

------------------------------------------------------------
-- 組裝
------------------------------------------------------------
local BUILDERS = {
    slim = function(u, unitKey)
        if unitKey == "party" then SlimParty(u) else SlimBig(u, unitKey) end
    end,
    card = function(u, unitKey)
        if unitKey == "party" then CardParty(u)
        elseif unitKey == "pet" then CardPet(u)
        else CardBig(u, unitKey) end
    end,
    nameline = function(u, unitKey)
        if unitKey == "party" then NamelineParty(u) else NamelineBig(u, unitKey) end
    end,
    banner = function(u, unitKey)
        if unitKey == "party" then BannerParty(u) else BannerBig(u, unitKey) end
    end,
    twin = function(u, unitKey)
        if unitKey == "party" then TwinParty(u) else TwinBig(u, unitKey) end
    end,
    badge = function(u, unitKey)
        if unitKey == "party" then BadgeParty(u) else BadgeBig(u, unitKey) end
    end,
    bignum = function(u, unitKey)
        if unitKey == "party" then BignumParty(u) else BignumBig(u, unitKey) end
    end,
    block = function(u, unitKey)
        if unitKey == "party" then BlockParty(u) else BlockBig(u, unitKey) end
    end,
    masthead = function(u, unitKey)
        if unitKey == "party" then MastheadParty(u) else MastheadBig(u, unitKey) end
    end,
    gauge = function(u, unitKey)
        if unitKey == "party" then GaugeParty(u) else GaugeBig(u, unitKey) end
    end,
    plaque = function(u, unitKey)
        if unitKey == "party" then PlaqueParty(u) else PlaqueBig(u, unitKey) end
    end,
    tab = function(u, unitKey)
        if unitKey == "party" then TabParty(u) else TabBig(u, unitKey) end
    end,
    roster = function(u, unitKey)
        if unitKey == "party" then RosterParty(u) else RosterBig(u, unitKey) end
    end,
    panel = function(u, unitKey)
        if unitKey == "party" then PanelParty(u) else PanelBig(u, unitKey) end
    end,
    segmented = function(u, unitKey)
        if unitKey == "party" then SegmentedParty(u) else SegmentedBig(u, unitKey) end
    end,
    token = function(u, unitKey)
        if unitKey == "party" then TokenParty(u)
        elseif unitKey == "boss" then BadgeBig(u, unitKey)
        else TokenBig(u, unitKey) end
    end,
    -- 團隊風格：只有隊伍格是自己的；其餘單位退到精簡條（首領照常再過 BossFix）
    raid = function(u, unitKey)
        if unitKey == "party" then RaidParty(u) else SlimBig(u, unitKey) end
    end,
    versus = function(u, unitKey)
        if unitKey == "party" then SlimParty(u)
        elseif unitKey == "player" or unitKey == "target" then VersusBig(u, unitKey)
        else SlimBig(u, unitKey) end
    end,
    slant = function(u, unitKey)
        if unitKey == "party" then SlantParty(u) else SlantBig(u, unitKey) end
    end,
    pill = function(u, unitKey)
        if unitKey == "party" then PillParty(u) else PillBig(u, unitKey) end
    end,
    pixel = function(u, unitKey)
        if unitKey == "party" then PixelParty(u) else PixelBig(u, unitKey) end
    end,
    brutal = function(u, unitKey)
        if unitKey == "party" then BrutalParty(u) else BrutalBig(u, unitKey) end
    end,
    neon = function(u, unitKey)
        if unitKey == "party" then Neon.Party(u) else Neon.Big(u, unitKey) end
    end,
    herald = function(u, unitKey)
        if unitKey == "party" then Herald.Party(u) else Herald.Big(u, unitKey) end
    end,
    seal = function(u, unitKey)
        if unitKey == "party" then Craft.SealParty(u) else Craft.SealBig(u, unitKey) end
    end,
    watercolor = function(u, unitKey)
        if unitKey == "party" then Craft.WaterParty(u) else Craft.WaterBig(u, unitKey) end
    end,
    -- 鬥陣特攻：choices ＝ 套用時彈窗挑的選項（Styles.OPTIONS.ow，Styles.Build 先過 ResolveChoices ⇒ variant 一定有值；
    -- 保險起見 nil 照樣當浮空）
    ow = function(u, unitKey, choices)
        local panel = (choices and choices.variant) == "panel"
        if unitKey == "party" then Ow.Party(u, panel) else Ow.Big(u, unitKey, panel) end
    end,
    -- 鬥陣特攻 2（六角頭像）：同一組變體
    ow2 = function(u, unitKey, choices)
        local panel = (choices and choices.variant) == "panel"
        if unitKey == "party" then OwHex.Party(u, panel) else OwHex.Big(u, unitKey, panel) end
    end,
}
-- 水墨四款：同一套排法，frame.ink 帶樣式 id（首領另有 InkBossFix，見 Styles.Build）
for _, id in ipairs(INK_IDS) do
    BUILDERS[id] = function(u, unitKey)
        if unitKey == "party" then InkParty(u, id) else InkBig(u, unitKey, id) end
    end
end
-- 專注目標的經典版面沒有頭像元件；這幾個樣式要一個
local FOCUS_NEEDS_PORTRAIT = { card = true, banner = true, badge = true, token = true, plaque = true,
                               slant = true, pill = true, pixel = true, brutal = true, neon = true, herald = true,
                               seal = true, watercolor = true, ow = true, ow2 = true }
for _, id in ipairs(INK_IDS) do FOCUS_NEEDS_PORTRAIT[id] = true end

-- 一張完整的單位設定表（跟 BuildDefaults().units[unitKey] 同形狀、全新的表）。
-- 不含玩家的保留欄位；要套保留清單用 Styles.Compose。
-- choices：套用時的選項（Styles.OPTIONS；nil ＝ 全部預設）。「某某的目標」照主框排，主框用同一份
function Styles.Build(unitKey, styleId, choices)
    if not (SUPPORTED[unitKey] and KNOWN[styleId]) then return nil end
    local ch = Styles.ResolveChoices(styleId, choices)
    local defaults = DB.BuildDefaults().units
    local u = defaults[unitKey]
    if not u then return nil end
    -- 專注目標的經典版面沒有頭像元件；有頭像的樣式要一個 ⇒ 借目標框預設的那份（3D、層級 3…），
    -- 位置與尺寸由各樣式給。回到經典時整張表換掉，這個元件就跟著消失
    if FOCUS_NEEDS_PORTRAIT[styleId] and unitKey == "focus" and not u.elements.portrait then
        u.elements.portrait = defaults.target.elements.portrait
    end
    if MINI[unitKey] then
        -- 經典＝預設值原樣；其餘照主框同一款樣式的那一份排
        if styleId ~= "classic" then
            local host
            local pt = unitKey == "partytarget" and MINI_PT[styleId]
            if pt then
                u.frame.w = pt.w
                host = pt.host
            else
                host = Styles.Build(MINI_HOST[unitKey], styleId, ch)
            end
            if host then MiniBuild(u, unitKey, host) end
            if pt and pt.fix then pt.fix(u) end
        end
    else
        local fn = BUILDERS[styleId]
        if fn then
            fn(u, unitKey, ch)
            if unitKey == "boss" then
                BossFix(u)
                -- 水墨：BossFix 排完之後再讓開圓相（減益列與格距）
                if INK_STYLE[styleId] then InkBossFix(u) end
                -- 鬥陣特攻六角：框下方的施法條走斜線格
                if Styles.FLOAT_CB_LATTICE[styleId] then Styles.BossLattice(u) end
            end
        end
        -- 施法條（套用時選的，Styles.CASTBAR_OPTION）：樣式排完之後再改；經典（沒有 builder）也走。
        -- 沒選、這個單位不能用、選的跟原本一樣 ⇒ 上面排好的原樣，什麼都不動。不顯示的版面照原樣（開關只在玩家親手點過時才關，見 Styles.Compose）
        local mode = Styles.CastbarChoice(styleId, unitKey, ch.castbar)
        if (mode == "separate" or mode == "overlap") and mode ~= Styles.CastbarNaturalFor(styleId, unitKey, u) then
            if mode == "separate" then
                Styles.FloatCastbar(u, unitKey, styleId)
            else
                Styles.OverlapCastbar(u, unitKey, styleId)
            end
        end
    end
    -- 樣式自己帶的貼法（寵物框貼玩家框左側、水墨讓開圓相，理由與數字見 STYLE_ANCHOR／InkAnchor）；
    -- 寵物選「不重疊」時寵物的目標再往上抬（Styles.CastbarAnchor）
    local own = OwnAnchor(unitKey, styleId)
    own = Styles.CastbarAnchor(unitKey, styleId, ch, own or DefaultAnchor(unitKey)) or own
    if own then u.frame.anchor = DeepCopy(own) end
    -- 樣式自己帶的欄位（見 STYLE_FORCE）與框位置（STYLE_POS）
    for _, f in ipairs(StyleForce(unitKey, styleId) or {}) do PathSet(u, f, f.v) end
    u.frame.x = Styles.StylePosX(unitKey, styleId) or u.frame.x
    -- 隊伍框的重要減益／減傷：樣式沒自己擺的，照這款的減益列與框大小擺（放最後：上面的施法條排法會搬減益列）
    if unitKey == "party" and not Styles.OWN_AURA_ROWS[styleId] then Styles.PlaceAuraRows(u) end
    -- 就位確認圖示（只有隊伍框有這個鍵）：每款都照同一條規則擺，見 PlaceReadyCheck
    Styles.PlaceReadyCheck(u)
    return u
end

------------------------------------------------------------
-- 就位確認圖示擺哪裡（只有隊伍框有這個鍵；三十來款樣式都比它早寫，收尾統一算，不各擺各的）
--
-- 有頭像 ⇒ 頭像正中間（暴雪舊的隊伍框就是蓋在頭像上）；沒有頭像 ⇒ 整個框正中間。
-- 不對準血條：一半以上的款式血條只有 5～12 高，對準它的話圖示上半截全壓在名字那一行。
-- 邊長 ＝ 對準的那一塊的短邊 − 4，夾在 14..20：14 以下勾勾就認不出來，寧可凸出一點。
-- 座標取整數（半像素的小圖會糊）。經典（頭像 ＝ 整個框 168 × 36）算出來是 20 見方、(74, −8)，
-- 要跟 Core/DB.lua 的隊伍預設值一模一樣（Styles.Build 的經典＝預設值，判定與測試都靠這個）。
------------------------------------------------------------
local RC_MIN, RC_MAX, RC_PAD = 14, 20, 4

function Styles.PlaceReadyCheck(u)
    local els = u and u.elements
    local icons = type(els) == "table" and els.icons
    local rc = type(icons) == "table" and icons.readycheck
    if type(rc) ~= "table" then return end
    local p, fr = els.portrait, u.frame
    local x, y, w, h
    if type(p) == "table" and p.enabled ~= false and tonumber(p.w) and tonumber(p.h) then
        x, y, w, h = tonumber(p.x) or 0, tonumber(p.y) or 0, tonumber(p.w), tonumber(p.h)
    elseif type(fr) == "table" and tonumber(fr.w) and tonumber(fr.h) then
        x, y, w, h = 0, 0, tonumber(fr.w), tonumber(fr.h)
    else
        return
    end
    local s = math.max(RC_MIN, math.min(RC_MAX, math.floor(math.min(w, h) - RC_PAD)))
    rc.x = math.floor(x + (w - s) / 2 + 0.5)
    rc.y = math.floor(y - (h - s) / 2 + 0.5)
    rc.w, rc.h = s, s
end

------------------------------------------------------------
-- 隊伍框的重要減益與減傷擺哪裡（樣式沒自己擺的時候）
--
-- 二十來款樣式都是在重要減益出現之前寫的，各自只擺了減益列。重要減益接手的正是那一排（v42 起減益列預設關），
-- 所以直接照抄它的 x／y／w／h 與往上／往下長；centerOn 0 ＝ x 就是左緣，跟減益列同一套錨點語意。
-- 減傷擺在框內右緣、垂直置中、往左長（預設關；框矮於 22 時縮小圖示免得凸出框外）。
-- 經典（沒有 builder）也走這裡，算出來要跟 Core/DB.lua 的隊伍預設值一模一樣（v41 的「還是原廠經典」判定與
-- 測試都靠這個）。自己擺這兩列的樣式把 id 加進 OWN_AURA_ROWS：
--   頭像方塊：格子只有 56 寬，照減益列抄的話三顆 20 凸出框、減傷壓在頭像正中（TokenParty 自己擺，Core/Styles/Layout.lua）
--   團隊風格：兩排都收在格子裡（RaidParty，Core/Styles/Raid.lua）
------------------------------------------------------------
Styles.OWN_AURA_ROWS = { token = true, raid = true }

function Styles.PlaceAuraRows(u)
    local els = u and u.elements
    if type(els) ~= "table" then return end
    local deb, imp = els.debuffs, els.important
    if type(deb) == "table" and type(imp) == "table" then
        imp.x, imp.y, imp.w, imp.h = deb.x, deb.y, deb.w, deb.h
        local g = deb.growth or "LRTB"
        imp.growth = g:find("BT", 1, true) and "LRBT" or "LRTB"
        imp.centerOn = 0
        -- 減益列往左長（RL）時 x 是右緣；重要減益只往右長 ⇒ 左緣往左推一整排（目前沒有樣式這樣排，防未來）
        if g:find("RL", 1, true) then
            local n = tonumber(imp.num) or 3
            local sp = tonumber(imp.spacing) or 0
            imp.x = (tonumber(deb.x) or 0) - (n * (tonumber(imp.w) or 20) + (n - 1) * sp)
        end
    end
    local def, fr = els.defensives, u.frame
    if type(def) == "table" and type(fr) == "table" then
        local fw, fh = tonumber(fr.w) or 0, tonumber(fr.h) or 0
        local h = tonumber(def.h) or 18
        if fh < h + 4 then
            h = math.max(8, fh - 4)
            def.h, def.w = h, math.floor(h * 2 / 3 + 0.5)
        end
        def.x, def.y, def.growth = fw - 2, -(fh - h) / 2, "RLTB"
    end
end

-- 樣式 ＋ 玩家現有設定的保留欄位。試穿與套用都用這一份，兩邊才會一模一樣。
-- 套用時的選項（會改長相的那幾個）記在 u.styleOpts：ApplyMany 照樣寫進存檔（同一份）；試穿時預覽孿生每次重建都會
-- 再過一次 CopyPreserved（Options/Preview.lua 的 Rebuild，只帶樣式 id），靠它知道選了什麼（寵物的目標的貼法）。
-- castbarTouched：玩家這次在彈窗裡親手點過施法條那一題 ⇒ 掛暫時旗標 u.castbarForce（Styles.CastbarForce），
--   CopyPreserved 最後照它覆寫開關；沒點過（接受預選）、點卡片試穿 ⇒ 不掛、開關照存檔。⚠ 旗標不能進存檔（ApplyMany 拿掉）
function Styles.Compose(unitKey, styleId, choices, castbarTouched)
    local u = Styles.Build(unitKey, styleId, choices)
    if not u then return nil end
    local ch = Styles.ResolveChoices(styleId, choices)
    u.styleOpts = Styles.StoredChoices(styleId, ch)
    if castbarTouched then u.castbarForce = Styles.CastbarForce(styleId, unitKey, ch.castbar) end
    return Styles.CopyPreserved(u, ns.GetUnitDB(unitKey), unitKey, styleId, ch)
end

------------------------------------------------------------
-- 套用與復原
--
-- 復原快照只留一層、只放記憶體（不進 SavedVariables）：它是「剛剛手滑」的保險，
-- 不是版本紀錄。一次套用多個單位就一次復原那幾個。換設定檔時丟掉（快照是舊設定檔的）。
------------------------------------------------------------
local undo     -- { profile = 名字, units = { [unitKey] = 深拷貝 }, keys = { … } }

-- 原地 wipe 再灌回：uf.db、設定面板的 ctx 都抓著這張表的參照（同 DB.ResetUnit）
local function Replace(live, data)
    wipe(live)
    for k, v in pairs(data) do live[k] = v end
end

local function Finish(keys)
    -- 先放掉試穿（不重建：下面的 ApplySettings 會帶孿生照新的存檔重建一次）
    if ns.Preview and ns.Preview.ClearOverride then
        for _, key in ipairs(keys) do ns.Preview.ClearOverride(key, true) end
    end
    -- ⚠ 先派送再 ApplySettings：設定頁收到 StyleApplied 會先丟掉這幾個單位的快取面板、
    -- 正在顯示的那份排到下一幀重建（Options/Tab_Unit.lua）。反過來的話 SettingsApplied 會因為
    -- 文字條數變了，當場把正在顯示的表單重建一次，下一幀又再建一次
    ns.Fire("StyleApplied", keys)
    for _, key in ipairs(keys) do ns.ApplySettings(key) end
end

-- 回傳 true；戰鬥中或參數不對回 false（呼叫端印訊息）
-- opts.choices＝套用時的選項（Styles.OPTIONS，設定頁的彈窗問過玩家才帶；nil ＝ 全部預設）
-- opts.castbarTouched＝玩家在彈窗裡親手點過施法條那一題（開關才照選擇寫，見 Styles.Compose）
function Styles.ApplyMany(unitKeys, styleId, opts)
    if InCombatLockdown() then return false end
    if not (KNOWN[styleId] and ns.db and type(unitKeys) == "table") then return false end
    local ch = Styles.ResolveChoices(styleId, opts and opts.choices)
    -- 存進 udb.styleOpts 的：會改長相的那幾個（沒有 apply 的，含共用的施法條；沒挑的不存）。搬位置這種動作做完就算，不存
    local list = Styles.OptionList(styleId)
    local stored = Styles.StoredChoices(styleId, ch)
    local keys, built, snap = {}, {}, {}
    for _, key in ipairs(unitKeys) do
        local live = ns.GetUnitDB(key)
        local u = live and Styles.Compose(key, styleId, ch, opts and opts.castbarTouched)
        if u then
            for _, opt in ipairs(list) do
                if opt.apply and (not opt.units or opt.units[key]) then opt.apply(u, key, ch[opt.key]) end
            end
            keys[#keys + 1] = key
            built[key] = u
            snap[key] = DeepCopy(live)
        end
    end
    if #keys == 0 then return false end
    for _, key in ipairs(keys) do
        local u = built[key]
        u.castbarForce = nil       -- Compose 的暫時旗標（開關已經照它寫好了），不進存檔
        u.style = styleId          -- 不進預設值：舊玩家是 nil ＝ 沒有哪一張卡是「目前」
        u.styleOpts = stored and DeepCopy(stored) or nil   -- 同上，不進預設值
        -- 基準（Core/Styles/Rebase.lua）：照**存進去的**選項算，跟之後啟用設定檔時重算的是同一個式子
        u.styleBase = Styles.Base and Styles.Base(key, styleId, stored) or nil
        Replace(ns.GetUnitDB(key), u)
    end
    undo = { profile = ns.profileName, units = snap, keys = keys }
    Finish(keys)
    return true
end

function Styles.Apply(unitKey, styleId)
    return Styles.ApplyMany({ unitKey }, styleId)
end

function Styles.CanUndo()
    return undo ~= nil and undo.profile == ns.profileName
end

-- 復原上一次套用的那幾個單位（快照裡記著是哪幾個）。回傳 true／false
function Styles.Undo()
    if InCombatLockdown() then return false end
    if not Styles.CanUndo() then return false end
    local u = undo
    undo = nil
    for _, key in ipairs(u.keys) do
        local live = ns.GetUnitDB(key)
        if live then Replace(live, u.units[key]) end
    end
    Finish(u.keys)
    return true
end

-- 換設定檔：快照是上一份設定檔的，復原過去等於把它寫進新的這份 ⇒ 丟掉
ns.RegisterCallback("ProfileChanged", "styles", function() undo = nil end)
