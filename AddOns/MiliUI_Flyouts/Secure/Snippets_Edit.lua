------------------------------------------------------------
-- 受限片段（二）：選單內容的增刪換，以及各 handler 的殼
--
-- 規矩同 Snippets.lua 檔頭（不能有那個關鍵字與大括號、5.1、白名單、狀態走屬性）。
--
-- 內容操作只在「frame 順序＝資料順序」的前提下做：拖出一顆就把後面的屬性往前搬一格，
-- 不洗 frame 的順序（同類做法踩過「框的順序跟資料不同」，地雷 55）。插件那側脫戰時從
-- entry 的 ident 讀回來寫進存檔（Layout.Harvest）。
--
-- 戰鬥中只收法術／物品／巨集（受限環境查得到身分與施放方式的三種，地雷 12）；
-- 脫戰時其餘種類交給插件做（CallMethod "OnDropRequest"／"OnDragRequest"）。
-- 「plugindrag」旗標：A3 的 Move／Drop 接手脫戰的拖放（登入後一直開著）：脫戰時殼只 CallMethod 通知插件
--   （OnDropRequest／OnDragRequest）並吃掉事件，戰鬥中照舊由片段做。
--
-- 殼（WrapScript 的前置／後置、狀態驅動器）：
--   HOST_CLICK_PRE/POST   宿主 OnClick       HOST_DRAG_PRE/POST    宿主 OnDragStart
--   HOST_DROP_PRE/POST    宿主 OnReceiveDrag GRIP_CLICK_PRE        grip OnClick
--   GRIP_DROP_PRE         grip／tail OnReceiveDrag（加在最後）     TAIL_CLICK_PRE
--   ENTRY_CLICK_PRE/POST  entry OnClick      ENTRY_DRAG_PRE        entry OnDragStart
--   ENTRY_DROP_PRE        entry OnReceiveDrag PAGER_STATE           pager 的 _onstate-page
--
-- 追蹤模式（root 的 trace 屬性；/mfly trace）：每個殼開頭讀一次旗標，開著才 CallMethod("OnTrace", 殼名, …)
-- 把實際收到的事件與片段看到的狀態交給插件記下來（Modules/Trace.lua）；關著時只多這一次屬性讀取
------------------------------------------------------------
local _, ns = ...

local S = ns.Snippets
local SUB = S.SUBS

-- entry 上換內容時要整批搬／清的屬性（施放屬性＋我們自己的中繼資料）。
-- 施放屬性要跟 Core/Actions.lua 的 A.ATTRS 一致（測試會比對）
S.ENTRY_ATTRS = "type;spell;item;toy;macro;macrotext;equipmentset;action;outfit-index;mountid;typerelease;pressAndHoldAction"
    .. ";ident;alias;ekey;help;harm"

------------------------------------------------------------
-- setentry(f, i, kind, id, alt)：戰鬥中新收的法術／物品／巨集寫進第 i 格
--   法術：id＝基礎法術（身分與施放都用它，覆蓋交給遊戲；決策 H-2），alt＝拖進來當下的覆蓋（只當去重的別名）
------------------------------------------------------------
SUB.setentry = [[
    local f, i, kind, id, alt = ...
    local e = owner:GetFrameRef("e" .. f .. "_" .. i)
    if not e then return end
    for a in gmatch("]] .. S.ENTRY_ATTRS .. [[", "[^;]+") do e:SetAttribute(a, nil) end
    e:SetAttribute("ident", kind .. ":" .. tostring(id))
    if kind == "spell" then
        e:SetAttribute("type", "spell")
        e:SetAttribute("spell", id)
        if alt and alt ~= id then e:SetAttribute("alias", "spell:" .. tostring(alt)) end
        -- 白名單裡的函式在某些版本可能不存在（受限環境讀不存在的全域回 nil）：先問在不在
        e:SetAttribute("help", IsSpellHelpful and IsSpellHelpful(id) and true or nil)
        e:SetAttribute("harm", IsSpellHarmful and IsSpellHarmful(id) and true or nil)
        if IsPressHoldReleaseSpell and IsPressHoldReleaseSpell(id) then
            e:SetAttribute("typerelease", "spell")
            e:SetAttribute("pressAndHoldAction", true)
        end
    elseif kind == "item" then
        e:SetAttribute("type", "item")
        e:SetAttribute("item", "item:" .. tostring(id))
        e:SetAttribute("help", IsHelpfulItem and IsHelpfulItem(id) and true or nil)
        e:SetAttribute("harm", IsHarmfulItem and IsHarmfulItem(id) and true or nil)
    else
        e:SetAttribute("type", "macro")
        e:SetAttribute("macro", id)
    end
]]

-- copy(f, from, to)：把一格的內容整批搬到另一格
SUB.copy = [[
    local f, from, to = ...
    local a1 = owner:GetFrameRef("e" .. f .. "_" .. from)
    local a2 = owner:GetFrameRef("e" .. f .. "_" .. to)
    if not a1 or not a2 then return end
    for a in gmatch("]] .. S.ENTRY_ATTRS .. [[", "[^;]+") do a2:SetAttribute(a, a1:GetAttribute(a)) end
]]

-- rehold(f)：重建「裡面有什麼」的字串集合（;spell:1;item:2;），去重判斷用；目前的覆蓋（alias）也算一份
SUB.rehold = [[
    local f = ...
    local n = owner:GetAttribute("count" .. f) or 0
    local s = ";"
    for i = 1, n do
        local e = owner:GetFrameRef("e" .. f .. "_" .. i)
        local id = e and e:GetAttribute("ident")
        if id then s = s .. id .. ";" end
        local al = e and e:GetAttribute("alias")
        if al then s = s .. al .. ";" end
    end
    owner:SetAttribute("holds" .. f, s)
]]

-- changed(f, 原因, 第幾格)：內容變了之後的共同收尾——去重集合、挑選鍵、位置、綁定、通知插件
--   第幾格＝剛放進去的那一格（插件在那裡閃一下當成功回饋）；移除時沒有
SUB.changed = [[
    local f, why, i = ...
    owner:RunAttribute("sub-rehold", f)
    owner:RunAttribute("sub-keys", f)
    owner:RunAttribute("sub-place", f)
    owner:RunAttribute("sub-bind")
    owner:CallMethod("OnChanged", f, why, i)
]]

-- insert(f, pos, kind, id, alt) → true | "full"
--   上限看 cap<f>：「隱藏沒有的物品」藏著的那幾顆也佔存檔的位子（脫戰會放回原位），看得到的只能到 12 減掉它們
SUB.insert = [[
    local f, pos, kind, id, alt = ...
    local n = owner:GetAttribute("count" .. f) or 0
    if n >= (owner:GetAttribute("cap" .. f) or 12) then return "full" end
    if pos < 1 then pos = 1 end
    if pos > n + 1 then pos = n + 1 end
    for k = n, pos, -1 do owner:RunAttribute("sub-copy", f, k, k + 1) end
    owner:RunAttribute("sub-setentry", f, pos, kind, id, alt)
    owner:SetAttribute("count" .. f, n + 1)
    return true
]]

-- remove(f, i) → "removed" | "dissolved"
--   拿掉之後只剩 ≤ 1 顆就整個解散（地雷 8：count 就是看得到的那幾顆）
SUB.remove = [[
    local f, i = ...
    local n = owner:GetAttribute("count" .. f) or 0
    if i < 1 or i > n then return end
    for k = i, n - 1 do owner:RunAttribute("sub-copy", f, k + 1, k) end
    local last = owner:GetFrameRef("e" .. f .. "_" .. n)
    for a in gmatch("]] .. S.ENTRY_ATTRS .. [[", "[^;]+") do last:SetAttribute(a, nil) end
    last:Hide()
    owner:SetAttribute("count" .. f, n - 1)
    if n - 1 <= 1 then
        owner:SetAttribute("gone" .. f, true)
        local s = owner:GetAttribute("slot" .. f)
        if s and owner:GetAttribute("page-" .. s) == f then owner:SetAttribute("page-" .. s, nil) end
        owner:RunAttribute("sub-unhome", f, "dissolved")
        owner:RunAttribute("sub-bind")
        owner:CallMethod("OnChanged", f, "dissolved")
        return "dissolved"
    end
    return "removed"
]]

------------------------------------------------------------
-- refuse(f, 原因)：拒收（插件畫紅字；原因對 Actions.RejectText）
------------------------------------------------------------
SUB.refuse = [[
    local f, why = ...
    owner:CallMethod("OnRefused", f, why)
    return false
]]

------------------------------------------------------------
-- drop(f, where, i, kind, value, x1, x2, x3) → 拖放前置的回傳值（PickupAny 的規則）
--   where："before"／"after"（插在第 i 格前／後）| "center"（取代第 i 格，舊的回到游標）| "tail"（加在最後）
--   游標內容：法術 = "spell", 書內索引, 書種, spellID（目前的覆蓋）, 基礎 spellID；物品 = "item", itemID；巨集 = "macro", 編號
--   法術存基礎（身分 spell:<基礎>、施放基礎），覆蓋那個編號只當別名去重（決策 H-2）
--   戰鬥中剛拖出去的那顆放回同一個選單的正中＝兩顆互換（對照表 §2.4）
------------------------------------------------------------
SUB.drop = [[
    local f, where, i, kind, value, x1, x2, x3 = ...
    if owner:GetAttribute("auto" .. f) then return owner:RunAttribute("sub-refuse", f, "auto") end
    local k2, id, alt
    if kind == "spell" then
        if x1 == "pet" then return owner:RunAttribute("sub-refuse", f, "pet") end
        k2, id, alt = "spell", x2, x2
        if x3 then id = x3 end
    elseif kind == "item" then
        k2, id = "item", value
    elseif kind == "macro" then
        k2, id = "macro", value
    elseif kind == "mount" or kind == "battlepet" or kind == "equipmentset" or kind == "outfit" or kind == "companion" then
        if not PlayerInCombat() then
            owner:CallMethod("OnDropRequest", f, where, i)
            return false
        end
        return owner:RunAttribute("sub-refuse", f, "combat")
    elseif kind then
        return owner:RunAttribute("sub-refuse", f, "unsupported")
    else
        return false
    end
    if not id then return owner:RunAttribute("sub-refuse", f, "secret") end
    local ident = k2 .. ":" .. tostring(id)
    local alias
    if alt and alt ~= id then alias = "spell:" .. tostring(alt) end
    local n = owner:GetAttribute("count" .. f) or 0
    local outf, outi, outid = owner:GetAttribute("st-outf"), owner:GetAttribute("st-outi"), owner:GetAttribute("st-outid")
    local outkey = owner:GetAttribute("st-outkey")
    owner:SetAttribute("st-outf", nil)
    owner:SetAttribute("st-outi", nil)
    owner:SetAttribute("st-outid", nil)
    owner:SetAttribute("st-outkey", nil)
    local back = (outf == f and outid == ident)
    if where == "center" and i >= 1 and i <= n then
        local e = owner:GetFrameRef("e" .. f .. "_" .. i)
        local eid, eal = e:GetAttribute("ident"), e:GetAttribute("alias")
        local ek = e:GetAttribute("ekey")
        if eid == ident or (alias and (eal == alias or eid == alias)) or (eal and eal == ident) then
            return "clear"
        end
        for j = 1, n do
            if j ~= i then
                local o = owner:GetFrameRef("e" .. f .. "_" .. j)
                local oid, oal = o:GetAttribute("ident"), o:GetAttribute("alias")
                if oid == ident or (alias and (oid == alias or oal == alias)) or (oal and oal == ident) then
                    return owner:RunAttribute("sub-refuse", f, "dupe")
                end
            end
        end
        local pk, pid = strmatch(eid or "", "^(%a+):(.+)$")
        if pk ~= "spell" and pk ~= "item" and pk ~= "macro" then
            return owner:RunAttribute("sub-refuse", f, "combat")
        end
        -- 鍵跟著圖示走（對照表 §2.4）：互換＝兩顆各帶自己的鍵；取代＝新的接手那一格的鍵（同脫戰的 Model.Replace）
        if back and outi then
            local oalt
            if eal then oalt = tonumber(strmatch(eal, ":(%d+)$")) end
            owner:RunAttribute("sub-setentry", f, i, k2, id, alt)
            e:SetAttribute("ekey", outkey)
            owner:RunAttribute("sub-insert", f, outi, pk, tonumber(pid), oalt)
            local o = owner:GetFrameRef("e" .. f .. "_" .. outi)
            if o then o:SetAttribute("ekey", ek) end
            owner:RunAttribute("sub-changed", f, "swap", i)
            return "clear"
        end
        owner:RunAttribute("sub-setentry", f, i, k2, id, alt)
        e:SetAttribute("ekey", ek)
        owner:RunAttribute("sub-changed", f, "replace", i)
        return "clear", pk, tonumber(pid)
    end
    local holds = owner:GetAttribute("holds" .. f) or ""
    if strfind(holds, ";" .. ident .. ";", 1, true) or (alias and strfind(holds, ";" .. alias .. ";", 1, true)) then
        return owner:RunAttribute("sub-refuse", f, "dupe")
    end
    if n >= (owner:GetAttribute("cap" .. f) or 12) then return owner:RunAttribute("sub-refuse", f, "full") end
    local pos = n + 1
    if where == "before" then pos = i elseif where == "after" then pos = i + 1 end
    if pos < 1 then pos = 1 end
    if pos > n + 1 then pos = n + 1 end
    owner:RunAttribute("sub-insert", f, pos, k2, id, alt)
    -- 剛從這個選單拖出去的放回來：帶回它自己的鍵
    if back and outkey then
        local o = owner:GetFrameRef("e" .. f .. "_" .. pos)
        if o then o:SetAttribute("ekey", outkey) end
    end
    owner:RunAttribute("sub-changed", f, "add", pos)
    return "clear"
]]

------------------------------------------------------------
-- dragout(f, i) → 拖曳前置的回傳值：把這顆拿到游標上並從選單移除（後面的遞補）
--   快捷列鎖定時要按住「拿起動作」的修飾鍵（對照表 §2.6；鎖定狀態脫戰時存成 barslocked）
------------------------------------------------------------
SUB.dragout = [[
    local f, i = ...
    if owner:GetAttribute("auto" .. f) then return false end
    if owner:GetAttribute("barslocked") and not IsModifiedClick("PICKUPACTION") then return false end
    local e = owner:GetFrameRef("e" .. f .. "_" .. i)
    local id = e and e:GetAttribute("ident")
    if not id then return false end
    local pk, pid = strmatch(id, "^(%a+):(.+)$")
    if pk ~= "spell" and pk ~= "item" and pk ~= "macro" then
        if not PlayerInCombat() then
            owner:CallMethod("OnDragRequest", f, i)
            return false
        end
        return owner:RunAttribute("sub-refuse", f, "combat")
    end
    local ek = e:GetAttribute("ekey")
    local r = owner:RunAttribute("sub-remove", f, i)
    if r == "removed" then
        owner:SetAttribute("st-outf", f)
        owner:SetAttribute("st-outi", i)
        owner:SetAttribute("st-outid", id)
        owner:SetAttribute("st-outkey", ek)
        owner:RunAttribute("sub-changed", f, "remove")
    end
    return "clear", pk, tonumber(pid)
]]

------------------------------------------------------------
-- 殼：宿主（暴雪動作按鈕）
------------------------------------------------------------
-- OnClick 前置（self, button, down）
--   * 放下東西後放開滑鼠那一下：吃掉（只吃放開；真的新點擊一定先有按下，按下就把記號清掉——
--     所以就算遊戲的「放下」與「點擊」順序跟假設相反、記號殘留，下一次正常點擊也不會被吃）
--   * 寵物對戰中：交還給遊戲（那時快捷列藏在對戰介面底下，不開選單）
--   * 有 flyout 被拿在手上（戰鬥中）：點擊交還給遊戲，後置再判斷是不是放下了（地雷 20）。
--     但**有 flyout 的宿主**的「按下」吃掉、記 st-ate：拿在手上的其實常常已經丟到地上了（沒有任何框收得到「丟掉」），
--     這時按下交還會把這顆宿主的技能施放出去（預設「按下施放」）；放開照樣交還，後置判斷有沒有放下。
--     沒放下的放開：這一下的按下若被我們吃了（點一下放下在按下那一下放，可能就是因此沒放上去）只標「可疑」、記號留著；
--     已經可疑的再一次才清掉——丟到地上的情況最多多吃一次按下，點一下放失敗的情況記號還在、之後放到別處照樣跟
--   * 游標上有東西（脫戰）：交還給遊戲（原生的放下／交換）
--   * 快速鍵位綁定模式：左右鍵以外的滑鼠鍵交還給遊戲（那是在設宿主自己的鍵）
--   * 右鍵：不施法、不開選單，放開時通知插件（脫戰開圖示視窗；戰鬥中插件不開）
--   * 左鍵：放開時切換開關；宿主自己的技能不施放（它是選單的第一格）
S.HOST_CLICK_PRE = [[
    local name = self:GetName()
    if owner:GetAttribute("trace") then
        local slot = owner:GetAttribute("slot-" .. name)
        owner:CallMethod("OnTrace", "host", name, button, down, slot, owner:RunAttribute("sub-ident", slot))
    end
    local sd = owner:GetAttribute("st-setdown")
    if sd then
        owner:SetAttribute("st-setdown", nil)
        if sd == name and not down then return false end
    end
    if owner:GetAttribute("petbattle") then return end
    if owner:GetAttribute("st-carry") then
        if down and owner:GetAttribute("host-" .. name) then
            owner:SetAttribute("st-ate", name)
            return false
        end
        return nil, "place"
    end
    local f = owner:GetAttribute("host-" .. name)
    if not f then return end
    if owner:GetAttribute("carrying") then return end
    if owner:GetAttribute("binding") and button ~= "LeftButton" and button ~= "RightButton" then return end
    if button == "RightButton" then
        if not down then owner:CallMethod("OnHostMenu", f) end
        return false
    end
    if not down then
        if owner:GetAttribute("open") == f then
            owner:RunAttribute("sub-shut", f)
        else
            owner:RunAttribute("sub-show", f)
        end
    end
    return false
]]

-- OnClick 後置（self, message, button, down）：點一下放下的判斷；放開那一下沒有任何變動＝
-- 游標上多半沒有東西了（被丟掉），把 st-carry 清掉免得之後每次點宿主都交還給遊戲（「可疑」規則見前置）
S.HOST_CLICK_POST = [[
    if message == "place" then
        local name = self:GetName()
        local moved = owner:RunAttribute("sub-settle", name)
        if not moved and not down then
            local ate = owner:GetAttribute("st-ate") == name
            owner:SetAttribute("st-ate", nil)
            if ate and not owner:GetAttribute("st-sus") then
                owner:SetAttribute("st-sus", true)
            else
                owner:SetAttribute("st-carry", nil)
                owner:SetAttribute("st-sus", nil)
            end
        end
        if owner:GetAttribute("trace") then
            owner:CallMethod("OnTrace", "hostpost", name, message, down, moved, owner:GetAttribute("st-carry"))
        end
    end
]]

-- OnDragStart：戰鬥中宿主被拖走 → 後置判斷格子變了沒（鎖定快捷列時拖不起來，格子沒變就什麼都不做）。
-- 脫戰交給插件（Follow 聽動作格事件），兩邊不各做一次
-- 拖走前先記下格子的身分（st-cid）：會變身的法術，拿走的可能是目前的覆蓋，放到別顆時動作格回報的就是它，
-- 跟脫戰發佈的 lead 對不上也要認得（決策 H-2）
S.HOST_DRAG_PRE = [[
    if owner:GetAttribute("trace") then owner:CallMethod("OnTrace", "hdrag", self:GetName(), button) end
    if not PlayerInCombat() then return end
    local name = self:GetName()
    if owner:GetAttribute("host-" .. name) then
        owner:SetAttribute("st-cid", owner:RunAttribute("sub-ident", owner:GetAttribute("slot-" .. name)))
        return "message", "drag"
    end
]]
S.HOST_DRAG_POST = [[
    owner:RunAttribute("sub-settle", self:GetName())
]]

-- OnReceiveDrag：宿主上放東西（脫戰也要記放下的位置，放開那一下的點擊不能變成開關選單）
S.HOST_DROP_PRE = [[
    local name = self:GetName()
    if owner:GetAttribute("trace") then owner:CallMethod("OnTrace", "hdrop", name, kind, value) end
    local f = owner:GetAttribute("host-" .. name)
    if f then owner:SetAttribute("st-setdown", name) end
    if not PlayerInCombat() then return end
    if f or owner:GetAttribute("st-carry") then return "message", "drop" end
]]
S.HOST_DROP_POST = S.HOST_DRAG_POST

------------------------------------------------------------
-- 殼：grip（宿主邊上的箭頭；宿主的鍵實際點的是它）
------------------------------------------------------------
-- OnClick 前置（self, button, down）
--   滑鼠左鍵：按下時切換；右鍵：放開時跟宿主右鍵一樣（插件開圖示視窗）——grip 縮進宿主裡時蓋住宿主的一條邊
--   關閉鍵（ckeys）：放開時關（按下就關的話，放開會落到遊戲原本的 ESC）
--   宿主的鍵（按鍵名＝鍵名）：
--     按下：關著 → 開並進入「按住」（st-held／st-hkey）；開著 → 關
--     放開：結束按住；按住期間挑過 → 關，沒挑過 → 維持開著，並把這個鍵綁回挑選鍵／上次那顆
S.GRIP_CLICK_PRE = [[
    local f = self:GetAttribute("fly")
    if owner:GetAttribute("trace") then
        owner:CallMethod("OnTrace", "grip", self:GetName(), button, down, owner:GetAttribute("st-held"), owner:GetAttribute("st-hkey"))
    end
    local sd = owner:GetAttribute("st-setdown")
    if sd then
        owner:SetAttribute("st-setdown", nil)
        if sd == self:GetName() and not down then return false end
    end
    if not f or not owner:GetAttribute("host" .. f) then return false end
    local open = owner:GetAttribute("open")
    if button == "LeftButton" or button == "RightButton" or button == "MiddleButton" or strmatch(button or "", "^Button%d") then
        if button == "LeftButton" and down then
            if open == f then owner:RunAttribute("sub-shut", f) else owner:RunAttribute("sub-show", f) end
        elseif button == "RightButton" and not down then
            owner:CallMethod("OnHostMenu", f)
        end
        return false
    end
    local ck = owner:GetAttribute("ckeys") or ""
    if strfind(ck, ";" .. button .. ";", 1, true) and open == f then
        if not down then owner:RunAttribute("sub-shut", f) end
        return false
    end
    if down then
        if open == f then
            owner:RunAttribute("sub-shut", f)
        else
            -- 先記「按住」再開：show 最後那一次重綁就會跳過按住的這個鍵，不必再綁一次
            owner:SetAttribute("st-held", f)
            owner:SetAttribute("st-hkey", button)
            owner:SetAttribute("st-picked", nil)
            owner:RunAttribute("sub-show", f)
            if owner:GetAttribute("open") ~= f then
                owner:SetAttribute("st-held", nil)
                owner:SetAttribute("st-hkey", nil)
            end
        end
    elseif owner:GetAttribute("st-held") == f and owner:GetAttribute("st-hkey") == button then
        owner:SetAttribute("st-held", nil)
        owner:SetAttribute("st-hkey", nil)
        if owner:GetAttribute("st-picked") then
            owner:RunAttribute("sub-shut", f)
        else
            owner:RunAttribute("sub-bind")
        end
    end
    return false
]]

-- grip／tail 的 OnReceiveDrag：加在最後（戰鬥中選單關著時 grip 是備用落點，DESIGN §6.3）。
-- 脫戰且 plugindrag：只通知插件（Drop 有預覽、知道游標上是什麼），放開那一下的點擊照樣吃掉
S.GRIP_DROP_PRE = [[
    local f = self:GetAttribute("fly")
    if owner:GetAttribute("trace") then owner:CallMethod("OnTrace", "gdrop", self:GetName(), kind, value) end
    if not f or not owner:GetAttribute("host" .. f) then return false end
    owner:SetAttribute("st-setdown", self:GetName())
    if not PlayerInCombat() and owner:GetAttribute("plugindrag") then
        owner:CallMethod("OnDropRequest", f, "tail", 0)
        return false
    end
    return owner:RunAttribute("sub-drop", f, "tail", 0, kind, value, ...)
]]

-- tail 的 OnClick：點擊不做事（戰鬥中點擊拿不到游標內容，地雷 53；脫戰的「點一下放下」由插件做，A3）
S.TAIL_CLICK_PRE = [[
    if owner:GetAttribute("trace") then owner:CallMethod("OnTrace", "tail", self:GetName(), button, down) end
    local sd = owner:GetAttribute("st-setdown")
    if sd then owner:SetAttribute("st-setdown", nil) end
    if not down then owner:CallMethod("OnTailClick", self:GetAttribute("fly")) end
    return false
]]

------------------------------------------------------------
-- 殼：entry（選單裡的一格）
------------------------------------------------------------
-- OnClick 前置（self, button, down）
--   鍵盤（按鍵名 "Key"／"KeyMod"）：按下就施放（useOnKeyDown＝true）；放開時照常交給按鈕（按住施放的法術要收得到放開）。
--     "KeyMod"＝自動補的修飾鍵版本：不做自我／專注施法的修飾鍵判斷（玩家按著修飾鍵是因為宿主的鍵帶著它）
--   滑鼠：按下不施放（才能從按下轉成拖曳，地雷 33）、記 armed；放開時 armed 對得上才施放（useOnKeyDown＝false）
--     ⚠ 插件的 SecureActionButton 拿不到「這是滑鼠」的旗標，useOnKeyDown 對滑鼠一樣生效，所以每次都要設
--   蓄力法術（pressAndHoldAction，喚能師）＋滑鼠：按下就施放、放開交給按鈕（遊戲照 typerelease 放開蓄力，決策 R1-6）；
--     這幾顆不能從按下直接拖，要按住「拿起動作」修飾鍵（按著修飾鍵的點擊不施放）
--   滑鼠指向施法：遊戲設定開著、游標下有單位、（沒設修飾鍵或正按著）→ 增益對可協助、傷害對可攻擊、
--     兩種都是的看游標下能打還是能幫；兩種都不是（自我增益、地面法術、多數消耗品）不改目標，跟暴雪的快捷列一樣；巨集不介入
--   游標上有東西（脫戰）：滑鼠點＝取代（通知插件，A3）；鍵盤照常施放（手上拿著東西順手按 2 不該把第 2 格換掉）
--   快速鍵位綁定模式：滑鼠點都不施放（跟暴雪自己的按鈕一樣；那時是在設鍵）
S.ENTRY_CLICK_PRE = [[
    local name = self:GetName()
    if owner:GetAttribute("trace") then
        owner:CallMethod("OnTrace", "entry", name, button, down, self:GetAttribute("ident"), self:GetAttribute("type"),
            owner:GetAttribute("st-held"), owner:GetAttribute("st-armed"))
    end
    local sd = owner:GetAttribute("st-setdown")
    if sd then
        owner:SetAttribute("st-setdown", nil)
        if sd == name and not down then return false end
    end
    local f = self:GetAttribute("fly")
    local key = (button == "Key" or button == "KeyMod")
    if owner:GetAttribute("carrying") and not key then
        if not down then owner:CallMethod("OnEntryPlace", f, self:GetAttribute("idx")) end
        return false
    end
    if not key and owner:GetAttribute("binding") then return false end
    if key and not down then return nil, "ku" end
    local hold = self:GetAttribute("pressAndHoldAction")
    if hold and not key then
        if IsModifiedClick("PICKUPACTION") then
            owner:SetAttribute("st-armed", nil)
            return false
        end
        if not down then return nil, "hu" end
        owner:SetAttribute("st-armed", nil)
        self:SetAttribute("useOnKeyDown", true)
    elseif not key then
        if down then
            self:SetAttribute("useOnKeyDown", false)
            owner:SetAttribute("st-armed", name)
            return false
        end
        local armed = owner:GetAttribute("st-armed")
        owner:SetAttribute("st-armed", nil)
        if armed ~= name then return false end
    else
        self:SetAttribute("useOnKeyDown", true)
    end
    local plain = (button ~= "KeyMod")
    self:SetAttribute("checkselfcast", plain)
    self:SetAttribute("checkfocuscast", plain)
    local unit
    local t = self:GetAttribute("type")
    if t ~= "macro" and owner:GetAttribute("mousecast") and UnitExists("mouseover")
        and (not owner:GetAttribute("mousemod") or IsModifiedClick("MOUSEOVERCAST")) then
        local help, harm = self:GetAttribute("help"), self:GetAttribute("harm")
        if help and not harm then
            if PlayerCanAssist("mouseover") then unit = "mouseover" end
        elseif harm and not help then
            if PlayerCanAttack("mouseover") then unit = "mouseover" end
        elseif help and harm then
            if PlayerCanAttack("mouseover") or PlayerCanAssist("mouseover") then unit = "mouseover" end
        end
    end
    self:SetAttribute("unit", unit)
    if key then return nil, "kd" end
    if hold then return nil, "hd" end
    return nil, "mu"
]]

-- OnClick 後置（self, message, button, down）
--   施放了：記成上次用的、按住中記「挑過」；不是按住中的話，滑鼠放開當場關、鍵盤等放開再關
--   （按下就關的話，放開會落到玩家原本綁在那個鍵上的快捷列）
S.ENTRY_CLICK_POST = [[
    local f = self:GetAttribute("fly")
    local held = owner:GetAttribute("st-held") == f
    if owner:GetAttribute("trace") then owner:CallMethod("OnTrace", "entrypost", self:GetName(), message, down, held) end
    if message == "kd" or message == "mu" or message == "hd" then
        owner:SetAttribute("lastid" .. f, self:GetAttribute("ident"))
        if held then owner:SetAttribute("st-picked", true) end
        owner:CallMethod("OnPicked", f, self:GetAttribute("idx"))
        if message == "mu" and not held then owner:RunAttribute("sub-shut", f) end
    elseif message == "ku" or message == "hu" then
        if not held and owner:GetAttribute("open") == f then owner:RunAttribute("sub-shut", f) end
    end
]]

-- OnDragStart：拖出選單（戰鬥中由這裡做）。脫戰且 plugindrag：通知插件（Move 的浮起、讓位、拖出）
-- 蓄力法術：按下那一下已經開始施放了，要按住「拿起動作」修飾鍵才拖得動（決策 R1-6）
S.ENTRY_DRAG_PRE = [[
    if owner:GetAttribute("trace") then owner:CallMethod("OnTrace", "edrag", self:GetName(), button) end
    owner:SetAttribute("st-armed", nil)
    if self:GetAttribute("pressAndHoldAction") and not IsModifiedClick("PICKUPACTION") then return false end
    if not PlayerInCombat() and owner:GetAttribute("plugindrag") then
        owner:CallMethod("OnDragRequest", self:GetAttribute("fly"), self:GetAttribute("idx"))
        return false
    end
    return owner:RunAttribute("sub-dragout", self:GetAttribute("fly"), self:GetAttribute("idx"))
]]

-- OnReceiveDrag：放到某一格上。沿排列方向兩端各 Shape.EDGE（10%）＝之間（插入），中間＝正中（取代）。
-- 比例跟插件側的 Shape.HitTest 是同一個常數：載入時組進字串（片段裡不能讀插件的表；決策 I-4）。
-- 脫戰且 plugindrag：把算好的落點通知插件（Drop 有讓位預覽時以預覽為準）
local EDGE = tostring(ns.Shape.EDGE)
local EDGE_FAR = tostring(1 - ns.Shape.EDGE)
S.ENTRY_DROP_PRE = [[
    local f, i = self:GetAttribute("fly"), self:GetAttribute("idx")
    if owner:GetAttribute("trace") then owner:CallMethod("OnTrace", "edrop", self:GetName(), kind, value) end
    owner:SetAttribute("st-setdown", self:GetName())
    local where = "center"
    local x, y = self:GetMousePosition()
    if x and y then
        local run = owner:GetAttribute("run" .. f)
        local t = 1 - y
        if run == "RIGHT" then t = x elseif run == "LEFT" then t = 1 - x elseif run == "TOP" then t = y end
        if t < ]] .. EDGE .. [[ then where = "before" elseif t > ]] .. EDGE_FAR .. [[ then where = "after" end
    end
    if not PlayerInCombat() and owner:GetAttribute("plugindrag") then
        owner:CallMethod("OnDropRequest", f, where, i)
        return false
    end
    return owner:RunAttribute("sub-drop", f, where, i, kind, value, ...)
]]

------------------------------------------------------------
-- pager：狀態驅動器換值 → root 的 page 子程序（跑在 root 的環境）
------------------------------------------------------------
S.PAGER_STATE = [[
    self:GetFrameRef("root"):RunAttribute("sub-page")
]]

-- 自動收起的心跳框：_onstate-unitexists（管理器寫 true＝一拍）。自己寫回 false，下一拍值才會又不同；
-- 寫回 false 也會再進來一次（newstate 是 false），那一次直接回
S.BEAT_STATE = [[
    if not newstate then return end
    self:SetAttribute("state-unitexists", false)
    local root = self:GetFrameRef("root")
    if root then root:RunAttribute("sub-beat") end
]]

-- 狀態驅動器的條件字串：值本身不重要，只要每一種會換頁的狀況值都不同（頁碼在子程序裡用 API 算）
-- [petbattle] 排第一：寵物對戰時頁碼不變，但要讓 page 子程序收掉宿主的鍵（決策 R1-5）
S.PAGER_DRIVER = "[petbattle] pb; [vehicleui] v; [overridebar] o; [possessbar] p; [shapeshift] s; "
    .. "[bar:2] 2; [bar:3] 3; [bar:4] 4; [bar:5] 5; [bar:6] 6; "
    .. "[bonusbar:1] b1; [bonusbar:2] b2; [bonusbar:3] b3; [bonusbar:4] b4; [bonusbar:5] b5; 1"
