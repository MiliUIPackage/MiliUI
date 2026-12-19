------------------------------------------------------------
-- Panel/Try.lua＋Native.lua＋ReadFallback.lua 的離線測試（不進 TOC）
--
--   lua AddOns/MiliUI_Tooltip/Tests/Try_test.lua
--
-- 覆蓋：開關關掉時對 tooltip 零寫入；reader 回 nil（秘密行、秘密的後加行）→ 不藏原生；
-- 秘密 GetPoint → 不對齊、整格退回；成功 → alpha 0、padding 撐到 panel 尺寸、輪詢登記；
-- 指紋相同不重畫；行數變了輪詢重跑；Release 同幀被認領不拆、沒被認領下一幀拆；
-- tooltip 根本沒顯示出來 → 下一幀退回；padding 只在還是我們設的時候寫回；
-- 別人後加的行進「其他」區；比價框的標籤；售價變錢幣字串。
------------------------------------------------------------
local here = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local H = dofile(here .. "/helpers.lua")
H.here = here
local check, eq = H.check, H.eq
local SECRET = H.SECRET

local function Setup()
    local env = H.Env({ CURRENTLY_EQUIPPED = "Currently Equipped" })
    env.C_CurrencyInfo = { GetCoinTextureString = function(c) return c .. "c" end }
    env.C_Item = { GetItemIconByID = function(id) return 5000 + id end }
    local polls = {}
    local State = {}
    local ns = {
        L = setmetatable({}, { __index = function(_, k) return k end }),
        Media = { WHITE8X8 = "white", NoSnap = function(t) return t end, Font = function() return "default.ttf" end },
        playerClass = "MAGE",
        db = {
            general = { scale = 1, background = { r = 0.133, g = 0.133, b = 0.133, a = 1 },
                borderColor = { r = 0.18, g = 0.18, b = 0.18, a = 1 } },
            item = { panel = true }, spell = { panel = true },
            panel = { separators = true },
        },
        Skin = {
            State = State,
            Poll = function(key, interval, fn) polls[key] = fn end,
            Unpoll = function(key) polls[key] = nil end,
            Each = function(fn) for tip, st in pairs(State) do fn(tip, st) end end,
        },
    }
    for _, f in ipairs({ "Libs/MiliUIWidgets/Secret.lua", "Panel/Patterns.lua", "Panel/Frame.lua",
        "Panel/Render.lua", "Panel/Native.lua", "Panel/ReadFallback.lua", "Panel/Try.lua" }) do
        H.Load(env, ns, f)
    end
    local P = ns.Panel
    local renders, reads = 0, 0
    local render = P.RenderView
    P.RenderView = function(...) renders = renders + 1; return render(...) end
    local read = P.ReadFallback
    P.ReadFallback = function(...) reads = reads + 1; return read(...) end
    local tip = H.Tip(env, "GameTooltip", {
        { left = "Thunderfury", color = { 1, 0.5, 0 } },
        { left = "Binds when picked up" },
        { left = "Item ID: 19019", color = { 1, 0.82, 0 } },    -- 我們自己的 ID 行（AddLine）
    })
    local state = {}
    State[tip] = state
    local data = {
        id = 19019,
        lines = {
            { type = 22, lineIndex = 1, leftText = "Thunderfury", leftColor = { r = 1, g = 0.5, b = 0 } },
            { type = 0, lineIndex = 2, leftText = "Binds when picked up", leftColor = { r = 1, g = 1, b = 1 } },
            { type = 11, leftText = "Sell Price:", price = 12345 },     -- 錢幣框：沒有 lineIndex
        },
    }
    return {
        env = env, ns = ns, P = P, tip = tip, state = state, data = data, polls = polls,
        renders = function() return renders end,
        reads = function() return reads end,
    }
end

local ITEM = 0

------------------------------------------------------------
-- 1. 開關關掉：對 tooltip 零寫入（跟以前逐位元一樣）
------------------------------------------------------------
do
    local t = Setup()
    t.ns.db.item.panel = false
    t.P.Try(t.tip, t.state, ITEM, t.data)
    t.env.FlushTimers()
    eq("開關關：沒畫", t.renders(), 0)
    eq("開關關：alpha 沒寫過", t.tip.alphaCalls, nil)
    eq("開關關：padding 沒寫過", t.tip.padCalls, nil)
    eq("開關關：沒建 panel", t.state.panel, nil)
    -- 沒畫過時的 Restore／Release 也不碰 tooltip
    t.P.Release(t.tip, t.state); t.P.Restore(t.tip, t.state); t.env.FlushTimers()
    eq("開關關：Release／Restore 也不寫", t.tip.alphaCalls, nil)
end

------------------------------------------------------------
-- 2. reader 回 nil ⇒ 不藏原生
------------------------------------------------------------
do
    local t = Setup()
    t.data.lines[2].leftText = SECRET
    t.P.Try(t.tip, t.state, ITEM, t.data)
    eq("秘密行：沒畫", t.renders(), 0)
    eq("秘密行：alpha 沒動", t.tip.alphaCalls, nil)

    local t2 = Setup()
    t2.env.GameTooltipTextLeft3.text = SECRET       -- 別人後加的行是秘密
    t2.P.Try(t2.tip, t2.state, ITEM, t2.data)
    eq("秘密的後加行：沒畫", t2.renders(), 0)
    eq("秘密的後加行：alpha 沒動", t2.tip.alphaCalls, nil)

    local t3 = Setup()
    t3.data.lines[1].leftColor = { r = SECRET, g = 0, b = 0 }
    t3.P.Try(t3.tip, t3.state, ITEM, t3.data)
    eq("秘密顏色：沒畫", t3.renders(), 0)

    local t4 = Setup()
    t4.data.lines = { { type = 0, lineIndex = 1, leftText = "" } }
    t4.tip:SetLines({ { left = "" } })
    t4.P.Try(t4.tip, t4.state, ITEM, t4.data)
    eq("沒有名字：沒畫", t4.renders(), 0)
end

------------------------------------------------------------
-- 3. 秘密 GetPoint ⇒ 不對齊、整格退回
------------------------------------------------------------
do
    local t = Setup()
    t.tip:ClearAllPoints()
    t.tip:SetPoint("TOPLEFT", SECRET, "TOPLEFT", 0, 0)
    t.P.Try(t.tip, t.state, ITEM, t.data)
    check("秘密錨點：panel 沒顯示", not t.state.panel.shown)
    eq("秘密錨點：panel 沒錨", #t.state.panel.points, 0)
    eq("秘密錨點：alpha 沒動", t.tip.alphaCalls, nil)
    eq("秘密錨點：沒登記輪詢", next(t.polls), nil)
end

------------------------------------------------------------
-- 4. 成功：藏原生、撐 padding、輪詢、讀到的內容
------------------------------------------------------------
local t = Setup()
do
    t.P.Try(t.tip, t.state, ITEM, t.data)
    local panel = t.state.panel
    eq("成功：畫了一次", t.renders(), 1)
    check("成功：panel 顯示", panel.shown)
    eq("成功：原生 alpha 0", t.tip.alpha, 0)
    eq("成功：panel 錨在 tooltip 上", panel.points[1][2], t.tip)
    eq("成功：寬撐到 panel 寬", t.tip.w, panel.width)
    -- 有別人加的行 ⇒ 附屬框；原生要撐到「主面板＋縫＋附屬框」
    check("成功：附屬框顯示", panel.extrasBox and panel.extrasBox.shown)
    eq("成功：totalHeight＝主高＋縫＋附高", panel.totalHeight, panel.height + 6 + panel.extrasBox.height)
    eq("成功：高撐到整組高", t.tip.h, panel.totalHeight)
    check("成功：登記輪詢", t.polls[t.state] ~= nil)

    local function has(text)
        for _, f in ipairs({ panel, panel.extrasBox }) do
            for i = 1, f.textsUsed do if f.texts[i].shown and f.texts[i].text == text then return f.texts[i] end end
        end
    end
    check("內容：名字", has("Thunderfury"))
    check("內容：後加的 ID 行一行都沒丟", has("Item ID: 19019"))
    local inBox
    for i = 1, panel.extrasBox.textsUsed do if panel.extrasBox.texts[i].text == "Item ID: 19019" then inBox = true end end
    check("內容：後加的行在附屬框裡", inBox)
    local price = has("12345c")
    check("內容：售價變錢幣字串", price ~= nil)
    check("內容：名字是品質色", has("Thunderfury").textColor[2] == 0.5)
    check("內容：圖示", panel.icon.shown and panel.icon.texture == 5000 + 19019)
end

------------------------------------------------------------
-- 5. 指紋相同不重畫（比價風暴：清空再填同一件）
------------------------------------------------------------
do
    local readsBefore = t.reads()
    t.P.Release(t.tip, t.state)          -- OnTooltipCleared
    t.P.Try(t.tip, t.state, ITEM, t.data) -- 同一幀 post-call 認領
    t.env.FlushTimers()
    eq("風暴：沒有重畫", t.renders(), 1)
    eq("風暴：連解析都沒跑", t.reads(), readsBefore)
    check("風暴：panel 還在", t.state.panel.shown)
    eq("風暴：原生還是 alpha 0", t.tip.alpha, 0)

    -- 同一件但文字變了：當幀不畫，下一幀 Reconcile 才重畫
    t.data.lines[2].leftText = "Soulbound"
    t.env.GameTooltipTextLeft2.text = "Soulbound"
    t.P.Try(t.tip, t.state, ITEM, t.data)
    eq("內容變：當幀不畫", t.renders(), 1)
    t.env.FlushTimers()
    eq("內容變（同行數）：下一幀還不畫，要穩定一陣子", t.renders(), 1)
    t.env.now = t.env.now + 0.35
    t.env.FlushTimers()
    eq("內容變（同行數）：穩定 0.3 秒後重畫", t.renders(), 2)
    t.env.FlushTimers()
end

------------------------------------------------------------
-- 6. 輪詢：別人後加行 → 重跑；alpha 被改回來 → 重壓
------------------------------------------------------------
do
    local lines = {
        { left = "Thunderfury", color = { 1, 0.5, 0 } }, { left = "Soulbound" },
        { left = "Item ID: 19019" }, { left = "Score: 123.4", color = { 0.5, 1, 0.5 } },
    }
    t.tip:SetLines(lines)
    t.tip.alpha = 1
    t.polls[t.state]()
    eq("輪詢：alpha 重壓 0", t.tip.alpha, 0)
    eq("輪詢：行數變了先排 Reconcile、不直接畫", t.renders(), 2)
    t.env.FlushTimers()
    eq("輪詢：下一幀重畫", t.renders(), 3)
    local found
    local panel = t.state.panel
    local box = panel.extrasBox
    for i = 1, box.textsUsed do if box.texts[i].text == "Score: 123.4" then found = box.texts[i] end end
    check("輪詢：新加的行進來了", found ~= nil)
    check("輪詢：顏色照它自己的", found and found.textColor[1] == 0.5 and found.textColor[2] == 1)
    t.polls[t.state]()
    t.env.FlushTimers()
    eq("輪詢：沒變就不重畫", t.renders(), 3)

    -- 點／拖 ItemRefTooltip 時暴雪抬它的 level：panel 要跟著，不然 alpha 0 的原生框吃掉 × 的點擊
    eq("層級：render 時 = tip + 5", t.state.panel.level, t.tip:GetFrameLevel() + 5)
    t.tip.level = 40
    t.polls[t.state]()
    eq("層級：tip 被抬高後輪詢跟上", t.state.panel.level, 45)
    eq("層級：跟上不算重畫", t.renders(), 3)
    t.tip.GetFrameLevel = function() return SECRET end
    t.polls[t.state]()
    eq("層級：秘密 level 不動", t.state.panel.level, 45)
    t.tip.GetFrameLevel = nil
end

------------------------------------------------------------
-- 7. Release 沒被認領 → 下一幀退回；padding 只在還是我們設的時候寫回
------------------------------------------------------------
do
    local padBefore = t.tip.padCalls
    t.P.Release(t.tip, t.state)
    check("Release：當下還沒拆", t.state.panel.shown)
    t.env.FlushTimers()
    check("Release：下一幀拆", not t.state.panel.shown)
    eq("Release：alpha 寫回 1", t.tip.alpha, 1)
    eq("Release：padding 寫回 0", t.tip.padding[1], 0)
    eq("Release：padding 寫一次", t.tip.padCalls, padBefore + 1)
    eq("Release：輪詢拿掉", t.polls[t.state], nil)

    -- 別人（暴雪的內嵌物品框）在我們之後改了 padding：不搶
    local t2 = Setup()
    t2.P.Try(t2.tip, t2.state, ITEM, t2.data)
    t2.tip.padding = { 77, 0, 0, 0 }
    local calls = t2.tip.padCalls
    t2.P.Restore(t2.tip, t2.state)
    eq("別人改過的 padding 不寫回", t2.tip.padCalls, calls)
    eq("別人改過的 padding 留著", t2.tip.padding[1], 77)

    -- tooltip 隱藏時（暴雪 OnHide 已經 ClearPadding）不寫 padding
    local t3 = Setup()
    t3.P.Try(t3.tip, t3.state, ITEM, t3.data)
    t3.tip.shown = false
    calls = t3.tip.padCalls
    t3.P.Restore(t3.tip, t3.state)
    eq("隱藏時不寫 padding", t3.tip.padCalls, calls)
    eq("隱藏時 alpha 照樣寫回", t3.tip.alpha, 1)
end

------------------------------------------------------------
-- 7b. skin OnHide 也延一幀：清單刷新時游標那一列先藏、下一幀 OnEnter 重設同一件 ⇒ 認領、不閃；沒人認領才拆
------------------------------------------------------------
do
    local t5 = Setup()
    t5.P.Try(t5.tip, t5.state, ITEM, t5.data)
    t5.env.FlushTimers()
    local rendersBefore = t5.renders()
    t5.P.OnSkinHide(t5.tip, t5.state)                  -- GameTooltip:Hide()（列被重新配置）
    check("OnHide：當下不拆", t5.state.panel.shown)
    eq("OnHide：原生 alpha 還是 0", t5.tip.alpha, 0)
    t5.P.Try(t5.tip, t5.state, ITEM, t5.data)          -- 下一幀 OnEnter 重設同一件
    t5.env.FlushTimers()
    check("OnHide：同一件回來 ⇒ 認領、面板還在", t5.state.panel.shown)
    eq("OnHide：認領不重畫", t5.renders(), rendersBefore)
    eq("OnHide：認領後 alpha 仍 0", t5.tip.alpha, 0)

    t5.P.OnSkinHide(t5.tip, t5.state)                  -- 真的收掉
    check("OnHide：當下還沒拆", t5.state.panel.shown)
    t5.env.FlushTimers()
    check("OnHide：下一幀沒人認領 ⇒ 拆", not t5.state.panel.shown)
    eq("OnHide：alpha 寫回 1", t5.tip.alpha, 1)
    eq("OnHide：輪詢拿掉", t5.polls[t5.state], nil)

    -- 藏了之後換一件：新件照畫、舊的排定拆除不會把新面板拆掉
    t5.P.Try(t5.tip, t5.state, ITEM, t5.data)
    t5.env.FlushTimers()
    t5.P.OnSkinHide(t5.tip, t5.state)
    local data2 = { id = 20000, lines = { { type = 22, lineIndex = 1, leftText = "Other", leftColor = { r = 1, g = 1, b = 1 } } } }
    t5.tip:SetLines({ { left = "Other" } })
    t5.P.Try(t5.tip, t5.state, ITEM, data2)
    t5.env.FlushTimers()
    check("OnHide 後換一件：新面板還在", t5.state.panel.shown)
    eq("OnHide 後換一件：原生 alpha 0", t5.tip.alpha, 0)
end

------------------------------------------------------------
-- 7c. 同一件重設的 post-call 當下內容不完整（別家的行同一幀稍後才加）：padding 照上次對帳量到的自然高度算，
--     原生總高整幀恆定（夾在螢幕上緣時否則面板掉一幀）；真的變少時下一幀對帳才修
------------------------------------------------------------
do
    local t6 = Setup()
    t6.P.Try(t6.tip, t6.state, ITEM, t6.data)
    t6.env.FlushTimers()
    t6.polls[t6.state]()                               -- 輪詢量一次＝對帳後的自然高度
    local pad, total, calls = t6.tip.padding[2], t6.tip.h, t6.tip.padCalls
    check("前提：padding 已撐", pad > 0, pad)
    -- 重設：post-call 當下內容矮 30（行還沒進來）
    t6.tip.h = t6.tip.h - 30
    t6.P.Try(t6.tip, t6.state, ITEM, t6.data)
    eq("partial：padding 不變（用上次量到的自然高度）", t6.tip.padding[2], pad)
    eq("partial：連 SetPadding 都不呼叫", t6.tip.padCalls, calls)
    -- 行進來了 ⇒ 總高剛好回到目標，對帳也不用動 padding
    t6.tip.h = t6.tip.h + 30
    t6.env.FlushTimers()
    eq("行回來：總高＝目標", t6.tip.h, total)
    eq("行回來：對帳沒動 padding", t6.tip.padCalls, calls)
    -- 真的變少（修飾鍵放開）：post-call 當下仍照上次的，下一幀對帳量到新值才補 padding 撐回目標
    t6.tip.h = t6.tip.h - 30
    t6.P.Try(t6.tip, t6.state, ITEM, t6.data)
    eq("真的變少：post-call 當下 padding 仍不變", t6.tip.padding[2], pad)
    t6.env.FlushTimers()
    eq("真的變少：下一幀對帳補 padding 撐回目標", t6.tip.padding[2], pad + 30)
    eq("真的變少：總高回到目標", t6.tip.h, total)
    -- 之後的重設照新的自然高度算，padding 不再跳
    t6.tip.h = t6.tip.h - 10
    calls = t6.tip.padCalls
    t6.P.Try(t6.tip, t6.state, ITEM, t6.data)
    eq("之後的重設：仍不動 padding", t6.tip.padCalls, calls)
    t6.tip.h = t6.tip.h + 10
    t6.env.FlushTimers()
end

------------------------------------------------------------
-- 8. post-call 之後 tooltip 根本沒顯示 → 下一幀退回
------------------------------------------------------------
do
    local t4 = Setup()
    t4.tip.shown = false              -- post-call 在 Show 之前；這次 Show 沒來
    t4.P.Try(t4.tip, t4.state, ITEM, t4.data)
    check("沒顯示：當下 panel 先顯示", t4.state.panel.shown)
    eq("沒顯示：padding 等顯示後才撐", t4.tip.padCalls, nil)
    t4.env.FlushTimers()
    check("沒顯示：下一幀退回", not t4.state.panel.shown)
    eq("沒顯示：alpha 寫回", t4.tip.alpha, 1)

    -- 第一次顯示：OnShow 清掉 padding（暴雪），下一幀補回
    local t5 = Setup()
    t5.P.Try(t5.tip, t5.state, ITEM, t5.data)
    t5.tip:SetPadding(0, 0, 0, 0)     -- GameTooltip_OnShow → ClearPadding
    t5.env.FlushTimers()
    eq("OnShow 清掉後下一幀補回寬", t5.tip.w, t5.state.panel.width)
end

------------------------------------------------------------
-- 9. 比價框標籤、型別開關分開、不認得的型別
------------------------------------------------------------
do
    local t6 = Setup()
    local shop = H.Tip(t6.env, "ShoppingTooltip1", {
        { left = "Currently Equipped" }, { left = "Old Sword" },
    })
    H.CompareHeader(shop, "Equipped")
    local st = {}
    t6.ns.Skin.State[shop] = st
    t6.P.Try(shop, st, ITEM, { id = 1, lines = {
        { type = 0, lineIndex = 1, leftText = "Currently Equipped" },
        { type = 22, lineIndex = 2, leftText = "Old Sword" },
    } })
    check("比價框：標籤照抄原生標頭的字", st.panel.tag and st.panel.tag.shown and st.panel.tag.text.text == "Equipped")
    -- K1：第二顆（可一起裝備）是「Equipped With」；標頭沒顯示就不畫；標頭的字讀不到退 EQUIPPED
    local shop2 = H.Tip(t6.env, "ShoppingTooltip2", { { left = "Blade" } })
    local header2 = H.CompareHeader(shop2, "Equipped With")
    local st2 = {}
    t6.ns.Skin.State[shop2] = st2
    local d2 = { id = 2, lines = { { type = 22, lineIndex = 1, leftText = "Blade" } } }
    t6.P.Try(shop2, st2, ITEM, d2)
    eq("K1：第二顆標籤＝同時裝備", st2.panel.tag and st2.panel.tag.text.text, "Equipped With")
    eq("K1：CompareHeaderText", t6.P.CompareHeaderText(shop2), "Equipped With")
    header2.Label.text = SECRET
    t6.env.EQUIPPED = "Equipped"
    eq("K1：讀不到字（秘密）退 EQUIPPED", t6.P.CompareHeaderText(shop2), "Equipped")
    header2.shown = false
    eq("K1：標頭沒顯示 ⇒ 沒有標籤", t6.P.CompareHeaderText(shop2), nil)
    eq("K1：一般 tooltip 沒有標頭", t6.P.CompareHeaderText(t6.tip), nil)
    t6.P.Restore(shop2, st2)
    local nameShown
    for i = 1, st.panel.textsUsed do if st.panel.texts[i].text == "Old Sword" then nameShown = true end end
    check("比價框：名字跳過「目前裝備」那一行", nameShown)

    local r0 = t6.renders()
    t6.ns.db.spell.panel = false
    t6.P.Try(t6.tip, t6.state, 1, t6.data)
    eq("法術開關關：物品開著也不畫法術", t6.renders(), r0)
    t6.P.Try(t6.tip, t6.state, 99, t6.data)
    eq("不認得的型別：不畫", t6.renders(), r0)
    t6.P.Try(t6.tip, t6.state, 2, t6.data)
    eq("單位型別沒經過 TryUnit（沒有明文 token）：不畫", t6.renders(), r0)

    -- 設定一改（ApplyAll 會 +1）：同樣內容也重畫
    t6.P.Try(t6.tip, t6.state, ITEM, t6.data)
    t6.env.FlushTimers()                 -- 兩個 tooltip 排著的 Reconcile 先跑完
    local r = t6.renders()
    t6.P.settingsVersion = t6.P.settingsVersion + 1
    t6.P.Try(t6.tip, t6.state, ITEM, t6.data)
    t6.env.FlushTimers()
    eq("設定版本變：重畫", t6.renders(), r + 1)

    -- 內嵌物品框顯示中：暴雪在用 padding，不接
    t6.P.Restore(t6.tip, t6.state)
    t6.tip.ItemTooltip = H.Region("Frame"); t6.tip.ItemTooltip.shown = true
    t6.P.Try(t6.tip, t6.state, ITEM, t6.data)
    check("內嵌物品框：不接", not t6.state.panel.shown)
end

------------------------------------------------------------
-- 10. 比價重建的閃爍（2026-10-18 實機）：ClearLines → ProcessInfo（我們的 post-call 在這裡）→
--     同一幀暴雪補「若你更換此裝備…」、別家 post-call 補行。部分版不准蓋掉完整版
------------------------------------------------------------
do
    local t7 = Setup()
    local base = {
        { left = "Thunderfury", color = { 1, 0.5, 0 } }, { left = "Binds when picked up" },
        { left = "Item ID: 19019", color = { 1, 0.82, 0 } },
    }
    local full = {
        base[1], base[2], base[3], { left = " " },
        { left = "If you replace this item, the following stat changes will occur:" }, { left = "+20 Haste" },
    }
    -- 第一次顯示：當幀畫部分版、下一幀補齊（首次最多閃一次）
    t7.P.Try(t7.tip, t7.state, ITEM, t7.data)
    eq("首次：當幀就畫", t7.renders(), 1)
    t7.tip:SetLines(full)                       -- 同一幀暴雪補上比較行
    t7.env.FlushTimers()
    eq("首次：下一幀補齊重畫一次", t7.renders(), 2)
    eq("首次：完整行數記下來", t7.state.panelFullLines, 6)

    -- 之後每一輪重建：清空 → post-call（部分）→ 同一幀補齊 ⇒ 0 次重畫
    for round = 1, 5 do
        t7.P.Release(t7.tip, t7.state)
        t7.tip:SetLines(base)
        t7.P.Try(t7.tip, t7.state, ITEM, t7.data)
        t7.tip:SetLines(full)
        t7.env.FlushTimers()
    end
    eq("風暴五輪：0 次重畫", t7.renders(), 2)
    check("風暴五輪：panel 一直在", t7.state.panel.shown)

    -- 比較行晚一幀才來：部分版的那一幀不重畫
    t7.P.Release(t7.tip, t7.state)
    t7.tip:SetLines(base)
    t7.P.Try(t7.tip, t7.state, ITEM, t7.data)
    t7.env.FlushTimers()                        -- 這一幀還是部分版
    eq("晚一幀：部分版不蓋掉完整版", t7.renders(), 2)
    t7.tip:SetLines(full)
    t7.env.FlushTimers()                        -- 下一幀補齊
    eq("晚一幀：補齊後也不用重畫", t7.renders(), 2)

    -- 行數真的變少（修飾鍵放開、冷卻行消失）：連續 0.3 秒才接受
    t7.tip:SetLines(base)
    t7.env.now = 10
    t7.polls[t7.state]()
    t7.env.FlushTimers()
    eq("變少：0 秒不接受", t7.renders(), 2)
    t7.env.now = 10.2
    t7.env.FlushTimers()
    eq("變少：0.2 秒還不接受", t7.renders(), 2)
    t7.env.now = 10.35
    t7.env.FlushTimers()
    eq("變少：超過 0.3 秒接受並重畫", t7.renders(), 3)
    eq("變少：完整行數重設", t7.state.panelFullLines, 3)
    t7.env.FlushTimers()
    eq("變少：接受後不再排", #t7.env.timers, 0)

    -- 換一件（key 不同）：當幀立刻畫，完整行數歸零重算
    t7.P.Release(t7.tip, t7.state)
    t7.tip:SetLines({ { left = "Ashkandi" } })
    t7.P.Try(t7.tip, t7.state, ITEM, { id = 19364, lines = {
        { type = 22, lineIndex = 1, leftText = "Ashkandi", leftColor = { r = 0.64, g = 0.21, b = 0.93 } },
    } })
    eq("換一件：當幀立刻畫", t7.renders(), 4)
    eq("換一件：完整行數重算", t7.state.panelFullLines, 1)
    t7.env.FlushTimers()
    check("換一件：沒被下一幀拆掉", t7.state.panel.shown)

    -- 同一個 state 同時只排一個 Reconcile
    t7.P.Try(t7.tip, t7.state, ITEM, t7.state.panelData)
    t7.P.Try(t7.tip, t7.state, ITEM, t7.state.panelData)
    t7.polls[t7.state]()
    eq("Reconcile 合併：只排一個", #t7.env.timers, 1)
    t7.env.FlushTimers()

    -- 沒有明文 id 也沒有連結：每次都當不同件（立刻畫）
    eq("Key：秘密 id 沒連結 → nil", t7.P.Key("item", { id = SECRET }), nil)
    eq("Key：用連結", t7.P.Key("item", { id = SECRET, hyperlink = "item:1" }), "item:item:1")
    eq("Key：用 id", t7.P.Key("spell", { id = 133 }), "spell:133")
end

------------------------------------------------------------
-- 11. 暴雪的 Show／SetShown 把 alpha 改回 1（實機：比價框縫裡閃）→ 後掛勾同一幀壓回
------------------------------------------------------------
do
    local t8 = Setup()
    -- 模擬遊戲：Show／SetShown(true) 會把 alpha 重設成 1
    local tip = t8.tip
    function tip:Show() self.shown = true; self.alpha = 1 end
    function tip:SetShown(v) self.shown = v and true or false; if v then self.alpha = 1 end end
    t8.P.Try(tip, t8.state, ITEM, t8.data)
    eq("掛勾前提：面板生效、alpha 0", tip.alpha, 0)
    tip:Show()
    eq("Show 之後同一幀就壓回 0", tip.alpha, 0)
    tip:SetShown(true)
    eq("SetShown(true) 之後也壓回 0", tip.alpha, 0)
    -- 面板退回之後，掛勾什麼都不做
    t8.P.Restore(tip, t8.state)
    tip:Show()
    eq("面板沒在用：Show 之後照暴雪的 1", tip.alpha, 1)
    -- 同一個 tooltip 只掛一次
    local calls = 0
    local show = tip.Show
    tip.Show = function(self) calls = calls + 1; return show(self) end
    t8.P.Try(tip, t8.state, ITEM, t8.data)
    t8.P.Try(tip, t8.state, ITEM, { id = 99, lines = t8.data.lines })
    tip:Show()
    eq("只掛一次（沒有疊好幾層）", calls, 1)
end

------------------------------------------------------------
-- 12. padding 被暴雪清掉（SetOwner／ClearLines／OnShow）→ 當幀補回上次的值、不重算（G2）
------------------------------------------------------------
do
    local t9 = Setup()
    local tip = t9.tip
    t9.P.Try(tip, t9.state, ITEM, t9.data)
    t9.env.FlushTimers()
    local set = t9.state.paddingSet
    check("前提：設過 padding", set and set[2] > 0)
    local setR, setB = set[1], set[2]
    -- 暴雪清掉 padding；GetHeight 還是舊的（假框照 padding 縮回去，模擬「讀到的尺寸不可信」）
    tip.padding = { 0, 0, 0, 0 }
    tip.h = 999
    local calls = tip.padCalls
    t9.P.Release(tip, t9.state)
    t9.P.Try(tip, t9.state, ITEM, t9.data)       -- 同一件的 post-call
    eq("當幀補回上次的 padding（右）", tip.padding[1], setR)
    eq("當幀補回上次的 padding（下）", tip.padding[2], setB)
    eq("只 SetPadding 一次（沒有拿舊高度重算）", tip.padCalls, calls + 1)
    -- Show 後掛勾：OnShow（GameTooltip_CalculatePadding）又清一次 → 同一幀補回
    local t11 = Setup()
    local tip2 = t11.tip
    function tip2:Show() self.shown = true; self.alpha = 1; self.padding = { 0, 0, 0, 0 } end   -- 掛勾裝上之前就是這樣
    t11.P.Try(tip2, t11.state, ITEM, t11.data)
    t11.env.FlushTimers()
    local want = t11.state.paddingSet and t11.state.paddingSet[2]
    check("前提：Show 掛勾那顆設過 padding", want and want > 0)
    tip2:Show()
    eq("Show 清掉之後掛勾當幀補回", tip2.padding[2], want)
    eq("Show 之後 alpha 也壓回", tip2.alpha, 0)
    -- 我們沒設過（panel 比原生小、不用撐）：被清掉也不動
    local t10 = Setup()
    t10.P.Try(t10.tip, t10.state, ITEM, t10.data)
    t10.state.paddingSet = nil
    t10.tip.padding = { 0, 0, 0, 0 }
    check("沒設過就不補", not t10.P.Native.RestoreClearedPadding(t10.tip, t10.state))
end

------------------------------------------------------------
-- 13. /mtip panel 診斷：秘密值不讀、只標 <secret>
------------------------------------------------------------
do
    local t12 = Setup()
    local tip = t12.tip
    t12.ns.Skin.State[tip] = t12.state
    t12.P.Try(tip, t12.state, ITEM, t12.data)
    local lines = {}
    eq("診斷：印出一顆", t12.P.DebugDump(function(s) lines[#lines + 1] = s end), 1)
    check("診斷：原生的點", lines[1] and lines[1]:find("BOTTOMLEFT→UIParent:BOTTOMLEFT", 1, true), lines[1])
    check("診斷：padding 與我們設的值", lines[2] and lines[2]:find("我們設的=", 1, true))
    check("診斷：panel 貼在哪", lines[3] and lines[3]:find("貼在 BOTTOMLEFT→GameTooltip:BOTTOMLEFT", 1, true), lines[3])
    tip.GetTop = function() return SECRET end
    lines = {}
    t12.P.DebugDump(function(s) lines[#lines + 1] = s end)
    check("診斷：秘密值標 <secret>、不炸", lines[2] and lines[2]:find("top=<secret>", 1, true), lines[2])
    t12.P.Restore(tip, t12.state)
    lines = {}
    eq("診斷：沒有顯示中的面板", t12.P.DebugDump(function(s) lines[#lines + 1] = s end), 0)
end

------------------------------------------------------------
-- 14. 徹底的抖動規則（H1～H4）：同一件的幾何只長不縮；同行數的內容變化要持續才採用
------------------------------------------------------------
do
    local t13 = Setup()
    local tip, P, env = t13.tip, t13.P, t13.env
    local short = { { left = "Hammer", color = { 0.12, 1, 0 } }, { left = "Bind" } }
    local data = { id = 262452, lines = {
        { type = 22, lineIndex = 1, leftText = "Hammer", leftColor = { r = 0.12, g = 1, b = 0 } },
        { type = 0, lineIndex = 2, leftText = "Bind" },
    } }
    tip:SetLines(short)
    P.Try(tip, t13.state, ITEM, data)
    env.FlushTimers()
    local w0, total0 = t13.state.panel.width, t13.state.panel.totalHeight
    -- 別家加了一行很長的（附屬框）：長大、立刻重畫、寬度變大
    local long = { short[1], short[2], { left = string.rep("Bonus ID: 2, 40, 3125, 38, 4 ", 2) } }
    tip:SetLines(long)
    t13.polls[t13.state]()
    env.FlushTimers()
    eq("H4：行數變多立刻重畫", t13.renders(), 2)
    local w1, total1 = t13.state.panel.width, t13.state.panel.totalHeight
    check("前提：變寬變高", w1 > w0 and total1 > total0, ("%s>%s %s>%s"):format(w1, w0, total1, total0))
    -- 那行不見了（0.3 秒後才接受）：重畫成短版，但寬度不縮、原生高度不縮
    tip:SetLines(short)
    t13.polls[t13.state]()
    env.FlushTimers()
    env.now = env.now + 0.35
    env.FlushTimers()
    eq("變少：0.3 秒後接受", t13.renders(), 3)
    eq("H1：同一件寬度只長不縮", t13.state.panel.width, w1)
    check("H2：內容變矮了", t13.state.panel.totalHeight < total1)
    eq("H2：原生仍撐在最大總高", tip.h, total1)
    -- 換一件：歸零
    local other = { id = 1, lines = { { type = 22, lineIndex = 1, leftText = "X" } } }
    tip:SetLines({ { left = "X" } })
    P.Release(tip, t13.state)
    P.Try(tip, t13.state, ITEM, other)
    check("換一件：寬度重算（變回下限）", t13.state.panel.width < w1, t13.state.panel.width)
    eq("換一件：最大總高歸零重記", t13.state.panelMaxTotalHeight, t13.state.panel.totalHeight)
    env.FlushTimers()
end

do
    -- 同行數、A／B 每 0.2 秒交替 1 秒：一次都不重畫
    local t14 = Setup()
    local tip, P, env = t14.tip, t14.P, t14.env
    local A = { { left = "Hammer" }, { left = "Bind" }, { left = "Auction" } }
    local B = { { left = "Hammer" }, { left = "Bind" }, { left = "Auction x1" } }
    local data = { id = 7, lines = {
        { type = 22, lineIndex = 1, leftText = "Hammer" }, { type = 0, lineIndex = 2, leftText = "Bind" },
    } }
    tip:SetLines(A)
    P.Try(tip, t14.state, ITEM, data)
    env.FlushTimers()
    local base = t14.renders()
    for step = 1, 50 do                 -- 每幀 0.02 秒、共 1 秒；每 0.2 秒（10 幀）換一次
        env.now = env.now + 0.02
        if step % 10 == 0 then
            tip:SetLines((step / 10) % 2 == 1 and B or A)
            P.Release(tip, t14.state)
            P.Try(tip, t14.state, ITEM, data)     -- 背包每 0.2 秒重設一次提示
        end
        env.FlushTimers()
    end
    eq("H3：A／B 每 0.2 秒交替 1 秒 → 0 次重畫", t14.renders(), base)
    -- 同行數、持續 0.35 秒的變化：重畫一次
    tip:SetLines(B)
    P.Try(tip, t14.state, ITEM, data)
    for _ = 1, 18 do env.now = env.now + 0.02; env.FlushTimers() end
    eq("H3：同行數的新內容持續 0.36 秒 → 重畫一次", t14.renders(), base + 1)
    for _ = 1, 20 do env.now = env.now + 0.02; env.FlushTimers() end
    eq("H3：採用之後不再重畫", t14.renders(), base + 1)
    -- 設定改了：不等
    P.settingsVersion = P.settingsVersion + 1
    P.Try(tip, t14.state, ITEM, data)
    env.FlushTimers()
    eq("設定版本變：下一幀就重畫", t14.renders(), base + 2)
end

------------------------------------------------------------
-- 15. 鏡射錨點（I1）與原生的夾邊（I2：原生照暴雪夾邊，我們只設範圍——四邊呼吸、上緣多留比價標籤、沿鏈收到根）
------------------------------------------------------------
do
    local t15 = Setup()
    local env, P = t15.env, t15.P
    local main = t15.tip                         -- GameTooltip：BOTTOMLEFT→UIParent（從下緣錨定）
    main.clamped = true
    main.clampInsets = { 0, 0, 25, 0 }           -- 假裝暴雪原本設的範圍
    P.Try(main, t15.state, ITEM, t15.data)
    env.FlushTimers()
    local mainPanel = t15.state.panel
    eq("I2：接管時原生仍照暴雪夾邊", main.clamped, true)
    check("I2：面板自己不夾", not mainPanel.clamped and mainPanel.clampInsets == nil)
    local M = mainPanel.clampMargin
    check("L2：邊緣呼吸換算過、大於 0", M and M > 0, M)
    eq("L2：原生的範圍左緣往外一圈呼吸", main.clampInsets[1], -M)
    eq("L2：右緣往外一圈呼吸", main.clampInsets[2], M)
    eq("L2：沒有標籤時上緣只有呼吸", main.clampInsets[3], M)
    eq("L2：下緣往外一圈呼吸（附屬框已在原生撐高的總高裡）", main.clampInsets[4], -M)

    -- 比價框：TOP→GameTooltip:TOP、RIGHT→GameTooltip:LEFT
    local shop = H.Tip(env, "ShoppingTooltip1", { { left = "Old Sword" } })
    H.CompareHeader(shop, "Equipped")
    shop.clamped = true
    shop:ClearAllPoints()
    shop:SetPoint("TOP", main, "TOP", 0, 0)
    shop:SetPoint("RIGHT", main, "LEFT", 0, 0)
    local st = {}
    t15.ns.Skin.State[shop] = st
    local shopData = { id = 5, lines = { { type = 22, lineIndex = 1, leftText = "Old Sword" } } }
    P.Try(shop, st, ITEM, shopData)
    env.FlushTimers()
    local sp = st.panel
    eq("I1：比價面板的點數照原生", #sp.points, 2)
    eq("I1：TOP 貼到主面板", sp.points[1][2], mainPanel)
    eq("I1：TOP→TOP", sp.points[1][1] .. ">" .. sp.points[1][3], "TOP>TOP")
    eq("I1：RIGHT 貼到主面板的 LEFT", sp.points[2][2], mainPanel)
    eq("I1：RIGHT→LEFT", sp.points[2][1] .. ">" .. sp.points[2][3], "RIGHT>LEFT")
    eq("I1：記下鏡射對象", sp.mirrorOf, mainPanel)
    eq("N1：TOP→TOP 同邊對齊不推", sp.points[1][5], 0)
    eq("N1：RIGHT→LEFT 相鄰邊往外推 6", sp.points[2][4], -6)
    check("I1：比價面板自己記下標籤高", sp.clampOwnTop and sp.clampOwnTop > 0, sp.clampOwnTop)
    eq("L1：比價框的原生：上緣＝自己的標籤高＋呼吸", shop.clampInsets[3], sp.clampOwnTop + M)
    t15.polls[t15.state]()                       -- 主提示下一次輪詢（Fit）把依附者的標籤收進自己的範圍
    eq("L1：主提示的原生替帶標籤的依附者預留上緣（標籤高＋呼吸）", main.clampInsets[3], sp.clampOwnTop + M)
    check("L1：比價面板自己不夾", not sp.clamped and sp.clampInsets == nil)
    eq("L1：比價框的原生沒被關掉夾邊", shop.clamped, true)

    -- 串鏈：第二顆比價框貼第一顆 ⇒ 預留收到根（主提示）
    local shopB = H.Tip(env, "ShoppingTooltip4", { { left = "Ring" } })
    H.CompareHeader(shopB, "Equipped together")
    shopB:ClearAllPoints()
    shopB:SetPoint("TOPRIGHT", shop, "TOPLEFT", 0, 0)
    local stB = {}
    t15.ns.Skin.State[shopB] = stB
    P.Try(shopB, stB, ITEM, { id = 7, lines = { { type = 22, lineIndex = 1, leftText = "Ring" } } })
    env.FlushTimers()
    eq("L1：第二顆鏡射在第一顆上", stB.panel.mirrorOf, sp)
    eq("N1：鏈的第二顆 TOPRIGHT→TOPLEFT 也往外推 6", ("%g,%g"):format(stB.panel.points[1][4], stB.panel.points[1][5]), "-6,0")
    stB.panel.clampOwnTop = sp.clampOwnTop + 9      -- 假裝第二顆的標籤更高
    t15.polls[t15.state]()
    eq("L1：串鏈的預留收到根", main.clampInsets[3], sp.clampOwnTop + 9 + M)
    P.Restore(shopB, stB)
    eq("I2：第二顆退回 ⇒ 它的原生範圍寫回原值", shopB.clampInsets[3], 0)
    t15.polls[t15.state]()
    eq("L1：第二顆退回 ⇒ 根的預留回到第一顆的", main.clampInsets[3], sp.clampOwnTop + M)
    t15.ns.Skin.State[shopB] = nil

    -- 主提示的原生自然寬高變了（重設時短暫變）、主面板寬高不變 ⇒ 比價面板不動
    local before = {}
    for i, p in ipairs(sp.points) do before[i] = table.concat({ p[1], tostring(p[2]), p[3], p[4], p[5] }, ",") end
    main.h, main.w = main.h + 37, main.w + 23
    main.top = main.top + 37
    t15.polls[st]()
    env.FlushTimers()
    local same = true
    for i, p in ipairs(sp.points) do
        if table.concat({ p[1], tostring(p[2]), p[3], p[4], p[5] }, ",") ~= before[i] then same = false end
    end
    check("I1：對方原生寬高變了、對方面板沒變 ⇒ 比價面板的錨點一模一樣", same)

    -- 主面板退回 ⇒ 比價面板當場改回貼自己的原生；主提示的原生範圍寫回暴雪的
    P.Restore(main, t15.state)
    eq("I2：退回時原生的夾邊範圍寫回原值（上緣 25）", main.clampInsets[3], 25)
    eq("I2：退回時原生的夾邊範圍寫回原值（左緣 0）", main.clampInsets[1], 0)
    eq("I1：主面板沒了 ⇒ 比價面板貼自己的原生", sp.points[1][2], shop)
    eq("I1：照被錨定的那一角（TOP＋RIGHT）", sp.points[1][1], "TOPRIGHT")
    eq("I1：不再記鏡射對象", sp.mirrorOf, nil)
    eq("L1：比價框的原生範圍仍是自己的標籤高＋呼吸", shop.clampInsets[3], sp.clampOwnTop + M)

    -- 對方面板沒顯示時第一次對齊：貼自己的原生
    local shop2 = H.Tip(env, "ShoppingTooltip2", { { left = "Other" } })
    shop2:ClearAllPoints()
    shop2:SetPoint("TOPRIGHT", main, "TOPLEFT", 0, 0)
    local st2 = {}
    t15.ns.Skin.State[shop2] = st2
    P.Try(shop2, st2, ITEM, { id = 6, lines = { { type = 22, lineIndex = 1, leftText = "Other" } } })
    eq("I1：對方面板沒顯示 ⇒ 貼自己的原生", st2.panel.points[1][2], shop2)
    P.Restore(shop2, st2)
    P.Restore(shop, st)
    eq("I2：比價框退回也寫回夾邊範圍", shop.clampInsets[3], 0)

    -- 秘密錨點：整格退回（照舊）
    local shop3 = H.Tip(env, "ShoppingTooltip3", { { left = "S" } })
    shop3:ClearAllPoints()
    shop3:SetPoint("TOP", SECRET, "TOP", 0, 0)
    local st3 = {}
    t15.ns.Skin.State[shop3] = st3
    P.Try(shop3, st3, ITEM, { id = 7, lines = { { type = 22, lineIndex = 1, leftText = "S" } } })
    check("秘密錨點：不顯示", not (st3.panel and st3.panel.shown))
end

------------------------------------------------------------
-- 16. J3：原生暫時沒有點（暴雪 SetOwner(ANCHOR_NONE) 之後、post-call 之後才 SetPoint）⇒ 不改貼法
------------------------------------------------------------
do
    local t16 = Setup()
    local env, P = t16.env, t16.P
    local tip = t16.tip
    P.Try(tip, t16.state, ITEM, t16.data)
    env.FlushTimers()
    local panel = t16.state.panel
    local sets, clears = 0, 0
    local setPoint, clearAll = panel.SetPoint, panel.ClearAllPoints
    panel.SetPoint = function(...) sets = sets + 1; return setPoint(...) end
    panel.ClearAllPoints = function(...) clears = clears + 1; return clearAll(...) end
    local saved = tip.points
    -- 有點 → 無點 → 有點
    tip.points = {}
    check("J3：原生沒有點時對齊照樣成功", P.Align(panel, tip))
    tip.points = saved
    P.Align(panel, tip)
    eq("J3：有點→無點→有點：一次都沒重貼", sets + clears, 0)
    -- 沒有點、而且還沒排版（GetLeft 回 nil）
    local getLeft = tip.GetLeft
    tip.GetLeft = function() return nil end
    P.Align(panel, tip)
    tip.GetLeft = getLeft
    eq("J3：還沒排版也不重貼", sets + clears, 0)
    -- 重畫（RenderView 會 Detach 掉錨點）的那一刻原生剛好沒有點：照上次的貼法貼回去，不是暫貼
    local lastArgs = panel.anchorArgs[1]
    tip.points = {}
    P.RenderView(panel, tip, P.ViewFallback(P.ReadFallback(tip, t16.data, "item")), t16.state)
    P.Align(panel, tip)
    eq("J3：重畫時原生沒有點 ⇒ 照上次的貼回去", panel.points[1][1], lastArgs[1])
    eq("J3：貼回同一個對象", panel.points[1][2], lastArgs[2])
    tip.points = saved
    panel.SetPoint, panel.ClearAllPoints = setPoint, clearAll

    -- 第一次顯示就沒有點：暫貼、下一次有點就改成正式貼法
    local t17 = Setup()
    local tip2 = t17.tip
    tip2.points = {}
    t17.P.Try(tip2, t17.state, ITEM, t17.data)
    eq("J3：第一次就沒有點 ⇒ 暫貼", t17.state.panel.alignSig, "provisional")
    tip2:SetPoint("BOTTOMLEFT", t17.env.UIParent, "BOTTOMLEFT", 100, 100)
    t17.P.Align(t17.state.panel, tip2)
    eq("J3：之後有點 ⇒ 正式貼法（下緣）", t17.state.panel.points[1][1], "BOTTOMLEFT")
    eq("J3：正式貼法對象是自己的原生", t17.state.panel.points[1][2], tip2)
end

------------------------------------------------------------
-- 17. K2：原生自己的寬高也只長不縮（暴雪拿比價框原生的寬算推移量，原生寬一抖整條鏈就動）
------------------------------------------------------------
do
    local t18 = Setup()
    local tip, P, env = t18.tip, t18.P, t18.env
    P.Try(tip, t18.state, ITEM, t18.data)
    env.FlushTimers()
    -- 原生的自然寬比面板寬（不換行的比價說明）：600。
    -- （paddingSet 先清掉：「padding 被清掉當幀補回」那條在第 12 節測過，這裡只驗 K2）
    t18.state.paddingSet = nil
    tip.padding = { 0, 0, 0, 0 }
    tip.w = 600
    t18.polls[t18.state]()
    eq("前提：原生比面板寬時不撐", tip.padding[1], 0)
    -- 重設的那一刻自然寬短暫變 500（晚一幀補回的行還沒來）
    t18.state.paddingSet = nil
    tip.padding = { 0, tip.padding[2], 0, 0 }
    tip.w = 500
    t18.polls[t18.state]()
    eq("K2：原生寬撐回這件看過的最大值 600", tip.w, 600)
    eq("K2：靠 padding 撐（右 100）", tip.padding[1], 100)
    -- 換一件：歸零
    P.Release(tip, t18.state)
    tip.padding = { 0, 0, 0, 0 }
    tip.w = 200
    P.Try(tip, t18.state, ITEM, { id = 999, lines = t18.data.lines })
    check("K2：換一件之後不再撐到上一件的 600", tip.w < 600, tip.w)
end

------------------------------------------------------------
-- 18. 比價框換邊不繞成圈（2026-10-21 實機：「Cannot anchor to a region dependent on it」）。
-- 暴雪兩顆比價框：放右邊時 ShoppingTooltip1 TOPLEFT→2 TOPRIGHT、放左邊時反過來 2 TOPRIGHT→1 TOPLEFT。
-- 每顆面板在自己的時機照原生重算 ⇒ 換邊那一刻第二顆照新的點要貼第一顆的面板、第一顆還照舊的點貼著第二顆
------------------------------------------------------------
do
    local t19 = Setup()
    local env, P = t19.env, t19.P
    local main = t19.tip                         -- 主提示不接管：比價框的 TOP 照舊貼原生（實機的情況）
    local function Shop(name, id)
        local tip = H.Tip(env, name, { { left = name } })
        local st = {}
        t19.ns.Skin.State[tip] = st
        return tip, st, { id = id, lines = { { type = 22, lineIndex = 1, leftText = name } } }
    end
    local shop1, st1, data1 = Shop("ShoppingTooltip1", 31)
    local shop2, st2, data2 = Shop("ShoppingTooltip2", 32)
    local function Right()
        shop1:ClearAllPoints(); shop2:ClearAllPoints()
        shop1:SetPoint("TOP", main, "TOP", 0, 0)
        shop2:SetPoint("TOP", main, "TOP", 0, 0)
        shop2:SetPoint("LEFT", main, "RIGHT", 0, 0)
        shop1:SetPoint("TOPLEFT", shop2, "TOPRIGHT", 0, 0)
    end
    local function Left()
        shop1:ClearAllPoints(); shop2:ClearAllPoints()
        shop1:SetPoint("TOP", main, "TOP", 0, 0)
        shop2:SetPoint("TOP", main, "TOP", 0, 0)
        shop1:SetPoint("RIGHT", main, "LEFT", 0, 0)
        shop2:SetPoint("TOPRIGHT", shop1, "TOPLEFT", 0, 0)
    end
    local function Has(panel, rel)
        for _, p in ipairs(panel.points) do if rawequal(p[2], rel) then return true end end
        return false
    end

    Right()
    P.Try(shop1, st1, ITEM, data1)
    P.Try(shop2, st2, ITEM, data2)
    env.FlushTimers()
    local y, x = st1.panel, st2.panel
    check("前提：放右邊時第一顆面板鏡射在第二顆上", Has(y, x))

    -- 換到左邊，第二顆先重算（輪詢的 Fit）
    Left()
    local ok, err = pcall(t19.polls[st2])
    check("換邊：第二顆先重算不報錯", ok, err)
    check("換邊：第二顆鏡射在第一顆的面板上", Has(x, y))
    check("換邊：第一顆先照自己的原生重算過（不再貼第二顆）", not Has(y, x))
    eq("換邊：第二顆的鏡射照常（不是暫時的）", x.alignSig:find("untangled", 1, true), nil)
    eq("換邊：相鄰邊照樣留縫", x.points[2][4], -6)

    -- 換回右邊，第一顆先重算
    Right()
    ok, err = pcall(t19.polls[st1])
    check("換回右邊：第一顆先重算不報錯", ok, err)
    check("換回右邊：第一顆鏡射在第二顆上", Has(y, x))
    check("換回右邊：第二顆不再貼第一顆", not Has(x, y))

    -- J3 沿用上次的貼法（原生暫時沒有點）而那份是舊的：對方照新的點正貼著自己 ⇒ 那一點改貼對方的原生
    Left()
    t19.polls[st2]()
    check("前提：放左邊、第二顆鏡射在第一顆上", Has(x, y))
    -- 第一顆重畫（RenderView 先 Detach 保留記憶）的那一刻原生沒有點；記憶裡是「貼第二顆的面板」（右邊時的）
    y.anchorArgs = { { "TOPLEFT", x, "TOPRIGHT", 6, 0 } }
    y.alignSig = "mirror:stale"
    P.Detach(y, true)
    shop1:ClearAllPoints()
    ok, err = pcall(P.Align, y, shop1)
    check("J3 舊記憶：不報錯", ok, err)
    check("J3 舊記憶：改貼第二顆的原生", Has(y, shop2) and not Has(y, x))
    check("J3 舊記憶：sig 標成暫時的", y.alignSig:find("untangled", 1, true) ~= nil, y.alignSig)
    -- 原生有點了 ⇒ 照常重算（放左邊：第一顆貼主提示的原生）
    shop1:SetPoint("TOP", main, "TOP", 0, 0)
    shop1:SetPoint("RIGHT", main, "LEFT", 0, 0)
    P.Align(y, shop1)
    check("J3 舊記憶：有點之後回到正式貼法", Has(y, shop1) and not Has(y, shop2))

    -- 主提示也接管、放左邊：第二顆同時貼主面板（TOP）與第一顆（TOPRIGHT），mirrorOf 只記得其中一個。
    -- 主面板退回 ⇒ 兩顆都要當場改貼，不能留一點錨在清掉錨點的主面板上
    P.Try(main, t19.state, ITEM, t19.data)
    env.FlushTimers()
    local m = t19.state.panel
    Left()
    t19.polls[st1]()
    t19.polls[st2]()
    check("前提：第二顆貼主面板", Has(x, m))
    check("前提：第二顆也貼第一顆", Has(x, y))
    P.Restore(main, t19.state)
    check("主面板退回：第一顆不再貼主面板", not Has(y, m))
    check("主面板退回：第二顆也不再貼主面板（mirrorOf 不是它也要改）", not Has(x, m))
    check("主面板退回：第二顆的 TOP 改貼主提示的原生", Has(x, main))
end

------------------------------------------------------------
-- 19. 戰鬥中隱藏（2026-10-24 玩家回報「對 Bartender 沒用」）：Anchor 把原生藏了（SetOwner(ANCHOR_NONE)＋Hide），
-- 暴雪 ProcessInfo 的 post-call 照進、之後再 Show；原生沒有錨點畫不出來，但面板是獨立的框 ⇒ 以前照畫、
-- 還沿用上一次的貼法。現在 Try 先問 Anchor.ShouldHideNow，是就不接（已經顯示的面板也拆）
------------------------------------------------------------
do
    local t = Setup()
    local hideNow = false
    t.ns.Anchor = { ShouldHideNow = function() return hideNow end }
    -- 先在戰鬥外接手一次（面板顯示中）
    t.P.Try(t.tip, t.state, ITEM, t.data)
    t.env.FlushTimers()
    eq("戰鬥隱藏：戰鬥外先畫", t.renders(), 1)
    check("戰鬥隱藏：面板顯示中", t.state.panel and t.state.panel.shown)
    -- 進戰鬥、Anchor 藏了原生（旗標）、按鈕每 0.2 秒重設 ⇒ post-call 再進來
    hideNow = true
    local alphaBefore = t.tip.alphaCalls
    local ok = t.P.Try(t.tip, t.state, ITEM, t.data)
    eq("戰鬥隱藏：Try 回 false", ok, false)
    eq("戰鬥隱藏：不重畫", t.renders(), 1)
    check("戰鬥隱藏：面板拆掉", not t.state.panel.shown)
    eq("戰鬥隱藏：原生 alpha 還原", t.tip.alpha, 1)
    eq("戰鬥隱藏：輪詢拆掉", next(t.polls), nil)
    -- 同一幀的 Release／OnHide 延幀拆除不會再動它
    t.P.Release(t.tip, t.state); t.P.OnSkinHide(t.tip, t.state); t.env.FlushTimers()
    eq("戰鬥隱藏：延幀拆除沒再寫 alpha", t.tip.alphaCalls, alphaBefore + 1)
    -- 旗標清掉（脫戰／別的路徑重設 owner）⇒ 照接
    hideNow = false
    t.P.Try(t.tip, t.state, ITEM, t.data)
    eq("戰鬥隱藏：旗標清掉後照畫", t.renders(), 2)
    check("戰鬥隱藏：面板回來", t.state.panel.shown)
end

------------------------------------------------------------
-- 20. 世界任務獎勵的比價框：主提示留原生（有內嵌物品框），比價框走面板。
-- 暴雪把比價框的 owner 設成內嵌框，點是 TOP→內嵌框、LEFT／RIGHT→主提示 ⇒ 貼原生的話上緣比主提示低一大截（2026-11-02 實機截圖）；
-- 這條鏈的幾何實機讀不到過，退回的話面板畫一幀就拆、每 0.2 秒一次＝閃爍（2026-11-02 實機 log）。
-- 面板要直接排在主提示旁、上緣對齊主提示，而且原生讀不到也不退回
------------------------------------------------------------
do
    local function Rig()
        local t = Setup()
        local env, P = t.env, t.P
        env.GetScreenWidth = function() return 2000 end
        env.cursorX = 500
        env.GetCursorPosition = function() return env.cursorX, 300 end
        local main = t.tip
        local item = env.CreateFrame("Frame", nil, main)
        local embedded = env.CreateFrame("GameTooltip", "GameTooltipItemTooltipTooltip", item)
        embedded.IsEmbedded = true
        local rig = { t = t, env = env, P = P, main = main, embedded = embedded }
        local function Shop(name, id)
            local tip = H.Tip(env, name, { { left = name } })
            tip:ClearAllPoints()
            tip.GetOwner = function() return rig.owner or embedded end
            H.CompareHeader(tip, "Equipped")
            local st = {}
            t.ns.Skin.State[tip] = st
            return tip, st, { id = id, lines = { { type = 22, lineIndex = 1, leftText = name } } }
        end
        rig.shop1, rig.st1, rig.data1 = Shop("ShoppingTooltip1", 41)
        rig.shop2, rig.st2, rig.data2 = Shop("ShoppingTooltip2", 42)
        embedded.shoppingTooltips = { rig.shop1, rig.shop2 }
        -- 暴雪的順序：SetOwner＋ClearAllPoints → ClearLines → ProcessInfo（post-call）→ 之後才 SetPoint
        function rig.PostCall()
            rig.shop1:ClearAllPoints(); rig.shop2:ClearAllPoints()
            local a = P.Try(rig.shop1, rig.st1, ITEM, rig.data1)
            local b = P.Try(rig.shop2, rig.st2, ITEM, rig.data2)
            return a, b
        end
        function rig.Right()
            rig.shop1:SetPoint("TOP", embedded, "TOP", 0, 0)
            rig.shop2:SetPoint("TOP", embedded, "TOP", 0, 0)
            rig.shop2:SetPoint("LEFT", main, "RIGHT", 0, 0)
            rig.shop1:SetPoint("TOPLEFT", rig.shop2, "TOPRIGHT", 0, 0)
        end
        function rig.Left()
            rig.shop1:SetPoint("TOP", embedded, "TOP", 0, 0)
            rig.shop2:SetPoint("TOP", embedded, "TOP", 0, 0)
            rig.shop1:SetPoint("RIGHT", main, "LEFT", 0, 0)
            rig.shop2:SetPoint("TOPRIGHT", rig.shop1, "TOPLEFT", 0, 0)
        end
        return rig
    end
    local function Only(panel, point, rel, relPoint, x, y, name)
        eq(name .. "：只有一個點", #panel.points, 1)
        local p = panel.points[1]
        eq(name .. "：點", p[1], point)
        check(name .. "：對象", rawequal(p[2], rel))
        eq(name .. "：對方點", p[3], relPoint)
        eq(name .. "：x", p[4], x)
        eq(name .. "：y", p[5], y)
    end

    -- 放右邊：第二顆貼主提示右邊、第一顆貼第二顆，上緣都跟主提示齊
    local r = Rig()
    local a, b = r.PostCall()
    check("內嵌比價：兩顆都接", a and b)
    Only(r.st1.panel, "TOPLEFT", r.main, "TOPRIGHT", 6, 0, "內嵌比價：post-call 當下先暫排在主提示旁")
    r.Right()
    r.env.FlushTimers()
    local p1, p2 = r.st1.panel, r.st2.panel
    check("內嵌比價：面板顯示中", p1.shown and p2.shown)
    eq("內嵌比價：原生藏起來", r.shop1.alpha, 0)
    check("內嵌比價：標籤照畫", p1.tag and p1.tag.shown)
    Only(p2, "TOPLEFT", r.main, "TOPRIGHT", 6, 0, "內嵌比價放右邊：第二顆貼主提示")
    Only(p1, "TOPLEFT", p2, "TOPRIGHT", 6, 0, "內嵌比價放右邊：第一顆貼第二顆的面板")
    check("內嵌比價：第一顆鏡射在第二顆上", p1.mirrorOf == p2)

    -- 地圖標記每 0.2 秒重建：不拆、不重畫、不動
    local renders, sig1, sig2 = r.t.renders(), p1.alignSig, p2.alignSig
    for _ = 1, 5 do
        a, b = r.PostCall()
        check("內嵌比價重建：同一件照接", a and b)
        r.Right()
        r.env.FlushTimers()
        check("內嵌比價重建：面板一直在", p1.shown and p2.shown)
    end
    eq("內嵌比價重建：不重畫", r.t.renders(), renders)
    eq("內嵌比價重建：第一顆不重貼", p1.alignSig, sig1)
    eq("內嵌比價重建：第二顆不重貼", p2.alignSig, sig2)

    -- 自己夾邊（原生的夾邊管不到）：範圍兩顆一樣高，上緣留標籤
    eq("內嵌比價：面板自己夾", p1.clamped, true)
    eq("內嵌比價：第二顆也夾", p2.clamped, true)
    local top1 = p1.clampInsets[3]
    check("內嵌比價：夾邊上緣有留標籤", top1 > (p1.clampMargin or 0))
    p1.totalHeight = (p2.totalHeight or p2.height) + 50
    r.P.Align(p2, r.shop2)
    H.near("內嵌比價：矮的那顆下緣範圍留到高的那顆的底",
        p2.clampInsets[4], p2.height - p1.totalHeight - (p2.clampMargin or 0))

    -- 換到一般比價（滑到背包的裝備）：改貼原生那一路、夾邊還原
    r.owner = r.env.UIParent
    r.P.Align(p1, r.shop1)
    eq("內嵌比價換一般：不再自己夾", p1.clamped, false)
    eq("內嵌比價換一般：夾邊範圍還原", p1.clampInsets[3], 0)
    r.owner = nil

    -- 退回：夾邊也還原
    r.P.Align(p2, r.shop2)
    eq("內嵌比價：前提第二顆在夾", p2.clamped, true)
    r.P.Restore(r.shop2, r.st2)
    eq("內嵌比價退回：不再自己夾", p2.clamped, false)
    eq("內嵌比價退回：原生 alpha 還原", r.shop2.alpha, 1)
    local bad = false
    for _, q in ipairs(p1.points) do
        if rawequal(q[2], p2) then bad = true end
    end
    check("內嵌比價退回：另一顆不再貼拆掉的面板", not bad)

    -- 放左邊：第一顆貼主提示左邊、第二顆貼第一顆
    local l = Rig()
    l.PostCall()
    l.Left()
    l.env.FlushTimers()
    Only(l.st1.panel, "TOPRIGHT", l.main, "TOPLEFT", -6, 0, "內嵌比價放左邊：第一顆貼主提示")
    Only(l.st2.panel, "TOPRIGHT", l.st1.panel, "TOPLEFT", -6, 0, "內嵌比價放左邊：第二顆貼第一顆的面板")

    -- 換邊不繞成圈
    l.shop1:ClearAllPoints(); l.shop2:ClearAllPoints()
    l.Right()
    local ok, err = pcall(l.t.polls[l.st1])
    check("內嵌比價換邊：第一顆先重算不報錯", ok, err)
    ok, err = pcall(l.t.polls[l.st2])
    check("內嵌比價換邊：第二顆重算不報錯", ok, err)
    Only(l.st2.panel, "TOPLEFT", l.main, "TOPRIGHT", 6, 0, "內嵌比價換邊：第二顆貼主提示")
    Only(l.st1.panel, "TOPLEFT", l.st2.panel, "TOPRIGHT", 6, 0, "內嵌比價換邊：第一顆貼第二顆")

    -- 只有一顆：貼主提示
    local o = Rig()
    o.shop2.shown = false
    o.P.Try(o.shop1, o.st1, ITEM, o.data1)
    o.shop1:SetPoint("TOP", o.embedded, "TOP", 0, 0)
    o.shop1:SetPoint("LEFT", o.main, "RIGHT", 0, 0)
    o.env.FlushTimers()
    Only(o.st1.panel, "TOPLEFT", o.main, "TOPRIGHT", 6, 0, "內嵌比價單顆：貼主提示")

    -- 主提示的角在半像素上：修到整數像素
    local f = Rig()
    f.main.left, f.main.top = 100.4, 500.3
    f.PostCall()
    f.Right()
    f.env.FlushTimers()
    H.near("內嵌比價：x 修到整數像素", f.st2.panel.points[1][4], 6 + (math.floor(f.main:GetRight() + 0.5) - f.main:GetRight()), 0.001)
    H.near("內嵌比價：y 修到整數像素", f.st2.panel.points[1][5], 500 - 500.3, 0.001)

    -- 原生的點全讀不到（實機 log 的情況）：不退回、自己選邊。主提示左邊界 100、右邊空間大 ⇒ 放右邊
    local s = Rig()
    s.PostCall()
    s.Right()
    for _, shop in ipairs({ s.shop1, s.shop2 }) do
        shop.GetPoint = function() return SECRET, SECRET, SECRET, SECRET, SECRET end
    end
    s.env.FlushTimers()
    check("內嵌比價讀不到點：面板還在", s.st1.panel.shown and s.st2.panel.shown)
    eq("內嵌比價讀不到點：原生還壓著", s.shop1.alpha, 0)
    Only(s.st2.panel, "TOPLEFT", s.main, "TOPRIGHT", 6, 0, "內嵌比價讀不到點：第二顆貼主提示")
    Only(s.st1.panel, "TOPLEFT", s.st2.panel, "TOPRIGHT", 6, 0, "內嵌比價讀不到點：第一顆貼第二顆")
    check("內嵌比價讀不到點：log 認得出來", s.st2.panel.alignSig:find("guess", 1, true))
    -- 重建幾輪也不拆
    renders = s.t.renders()
    for _ = 1, 3 do
        s.shop1.points, s.shop2.points = {}, {}
        s.P.Try(s.shop1, s.st1, ITEM, s.data1)
        s.P.Try(s.shop2, s.st2, ITEM, s.data2)
        s.env.FlushTimers()
        check("內嵌比價讀不到點重建：面板一直在", s.st1.panel.shown and s.st2.panel.shown)
    end
    eq("內嵌比價讀不到點重建：不重畫", s.t.renders(), renders)

    -- 主提示靠螢幕右邊、點讀不到 ⇒ 放左邊
    local g = Rig()
    g.main.left = 1700
    g.PostCall()
    g.Right()
    for _, shop in ipairs({ g.shop1, g.shop2 }) do
        shop.GetPoint = function() return SECRET, SECRET, SECRET, SECRET, SECRET end
    end
    g.env.FlushTimers()
    Only(g.st1.panel, "TOPRIGHT", g.main, "TOPLEFT", -6, 0, "內嵌比價猜邊：靠右邊放左邊")
    Only(g.st2.panel, "TOPRIGHT", g.st1.panel, "TOPLEFT", -6, 0, "內嵌比價猜邊：第二顆貼第一顆")

    -- 主提示的位置也讀不到：看游標，修正量是 0
    local c = Rig()
    c.main.GetLeft = function() return SECRET end
    c.main.GetRight = function() return SECRET end
    c.main.GetTop = function() return SECRET end
    c.env.cursorX = 1800
    c.PostCall()
    c.Right()
    for _, shop in ipairs({ c.shop1, c.shop2 }) do
        shop.GetNumPoints = function() return SECRET end
    end
    c.env.FlushTimers()
    Only(c.st1.panel, "TOPRIGHT", c.main, "TOPLEFT", -6, 0, "內嵌比價全秘密：看游標放左邊")

    -- 原生的寬高也讀不到：不撐原生，面板不退回
    local w = Rig()
    w.PostCall()
    w.Right()
    w.env.FlushTimers()
    local pads = w.shop1.padCalls or 0
    w.shop1.GetWidth = function() return SECRET end
    w.shop1.GetHeight = function() return SECRET end
    local okPoll, errPoll = pcall(w.t.polls[w.st1])
    check("內嵌比價尺寸秘密：輪詢不報錯", okPoll, errPoll)
    check("內嵌比價尺寸秘密：面板還在", w.st1.panel.shown)
    eq("內嵌比價尺寸秘密：不撐原生", w.shop1.padCalls or 0, pads)

    -- owner 讀不到（秘密、沒有這支 API）不算內嵌，走一般路徑
    local t2 = Setup()
    t2.tip.GetOwner = function() return SECRET end
    eq("內嵌比價：秘密 owner 走一般路徑", t2.P.Try(t2.tip, t2.state, ITEM, t2.data), true)
    eq("內嵌比價：一般路徑不自己夾", t2.state.panel.clamped, nil)

    -- 一般比價的尺寸秘密照舊退回（只有排在主提示旁的不靠原生）
    local t3 = Setup()
    t3.P.Try(t3.tip, t3.state, ITEM, t3.data)
    t3.env.FlushTimers()
    t3.tip.GetWidth = function() return SECRET end
    eq("一般面板尺寸秘密：照舊回 false", t3.P.Native.Fit(t3.tip, t3.state), false)
end

------------------------------------------------------------
-- 21. 附掛件的凸出也進原生的夾邊範圍（2026-12-18）：3D 全身模型（往上凸）與血條（離框一截）
--     面板接管、舊樣式兩條路都算；原值兩條路共用一份，沒凸出就寫回
------------------------------------------------------------
do
    local t = Setup()
    local env, P, ns = t.env, t.P, t.ns
    local tip, state = t.tip, t.state
    tip.clamped = true
    tip.clampInsets = { 0, 0, 25, 0 }           -- 假裝暴雪原本設的範圍
    local modelRef = H.Region("Frame", env.UIParent)
    local barRef = H.Region("Frame", env.UIParent)
    local model, bar             -- 目前凸出量；nil＝沒顯示
    ns.Model = { Overhang = function() if model then return modelRef, model[1], model[2], model[3], model[4] end end }
    ns.Bar = { Overhang = function() if bar then return barRef, bar[1], bar[2], bar[3], bar[4] end end }
    local function Insets()
        local c = tip.clampInsets
        return ("%g,%g,%g,%g"):format(c[1], c[2], c[3], c[4])
    end

    -- 舊樣式（沒接面板）：只有凸出的那幾邊放大（原值＋凸出＋呼吸 4），其餘照原值
    model = { 0, 8, 84, 0 }
    P.Native.UpdateClamp(tip, state)
    eq("舊樣式：模型凸出 ⇒ 右、上放大，左下照原值", Insets(), "0,12,113,0")
    bar = { 0, 0, 0, 9 }
    P.Native.UpdateClamp(tip, state)
    eq("舊樣式：再加血條 ⇒ 下緣也放大", Insets(), "0,12,113,-13")
    model, bar = nil, nil
    P.Native.UpdateClamp(tip, state)
    eq("舊樣式：都沒了 ⇒ 寫回原值", Insets(), "0,0,25,0")
    eq("舊樣式：寫回後不留原值", state.clampOrig, nil)
    local writes = 0
    local set = tip.SetClampRectInsets
    tip.SetClampRectInsets = function(self, ...) writes = writes + 1; return set(self, ...) end
    P.Native.UpdateClamp(tip, state)
    eq("舊樣式：沒凸出、也沒寫過 ⇒ 不碰", writes, 0)

    -- 面板接管：上緣取標籤預留與凸出的較大者，四邊再加呼吸
    P.Try(tip, state, ITEM, t.data)
    env.FlushTimers()
    local M = state.panel.clampMargin
    eq("面板：沒凸出時跟以前一樣", Insets(), ("%g,%g,%g,%g"):format(-M, M, M, -M))
    model, bar = { 0, 8, 84, 0 }, { 0, 0, 0, 9 }
    P.Native.UpdateClamp(tip, state)           -- 模型／血條開關時自己叫（ratio 這裡自己算）
    eq("面板：模型＋血條", Insets(), ("%g,%g,%g,%g"):format(-M, M + 8, 84 + M, -(M + 9)))
    state.panel.clampOwnTop = 100              -- 假裝標籤比模型高
    P.Native.UpdateClamp(tip, state)
    eq("面板：上緣取標籤與模型的較大者，不相加", tip.clampInsets[3], 100 + M)
    state.panel.clampOwnTop = 0
    t.polls[state]()                           -- 輪詢的 Fit 也算得到附掛件
    eq("面板：Fit 也把附掛件算進去", Insets(), ("%g,%g,%g,%g"):format(-M, M + 8, 84 + M, -(M + 9)))

    -- 量的框的有效縮放跟原生不同 ⇒ 換成原生的單位
    modelRef:SetScale(2)
    P.Native.UpdateClamp(tip, state)
    eq("面板：模型的縮放是原生的兩倍 ⇒ 凸出量加倍", tip.clampInsets[3], 168 + M)
    modelRef:SetScale(1)

    -- 面板退回、附掛件還在（單位提示退回舊樣式）⇒ 舊樣式那條：原值＋凸出＋呼吸，原值還是暴雪的那份
    P.Restore(tip, state)
    eq("退回：轉成舊樣式的範圍（原值是暴雪的 25，不是面板寫的）", Insets(), "0,12,113,-13")
    model, bar = nil, nil
    P.Native.UpdateClamp(tip, state)
    eq("退回後附掛件也收掉 ⇒ 寫回原值", Insets(), "0,0,25,0")

    -- 面板退回、沒有附掛件 ⇒ 直接寫回原值（跟以前一樣）
    P.Try(tip, state, ITEM, t.data)
    env.FlushTimers()
    P.Restore(tip, state)
    eq("退回、沒有附掛件 ⇒ 寫回原值", Insets(), "0,0,25,0")

    -- 設定頁的預覽不碰
    local pv = Setup()
    pv.state.isPreview = true
    pv.tip.clampInsets = { 1, 2, 3, 4 }
    pv.ns.Model = ns.Model
    model = { 0, 8, 84, 0 }
    pv.P.Native.UpdateClamp(pv.tip, pv.state)
    eq("預覽：不碰夾邊範圍", table.concat(pv.tip.clampInsets, ","), "1,2,3,4")

    -- 原值讀不到（秘密）⇒ 整個不碰
    local sc = Setup()
    sc.ns.Model = ns.Model
    sc.tip.GetClampRectInsets = function() return SECRET, 0, 0, 0 end
    sc.P.Native.UpdateClamp(sc.tip, sc.state)
    eq("原值秘密：不寫", sc.tip.clampInsets, nil)
    model = nil
end

------------------------------------------------------------
-- 22. 一份提示由好幾段資料串成（2026-12-19 玩家回報：巔峰天賦每 2～3 秒閃一次）。
--     暴雪：SetOwner → 標題 → 每個階段一次 ProcessInfo（各自的法術 ID，post-call 各進一次）→ 操作說明行 → Show。
--     以前每一段都當成換了一件當幀重畫，重建時少操作說明行一幀
------------------------------------------------------------
do
    local t = Setup()
    local SPELL = "spell"
    local s1 = { { left = "Tiger's Eye Brew (1/4)" }, { left = "Rank 1" }, { left = "Stage one text" } }
    local s2 = { s1[1], s1[2], s1[3], { left = "Rank 2" }, { left = "Stage two text" } }
    local done = { s2[1], s2[2], s2[3], s2[4], s2[5], { left = " " }, { left = "Click to learn" } }
    local function Data(id, i, text)
        return { id = id, lines = { { type = 0, lineIndex = i, leftText = text, leftColor = { r = 1, g = 1, b = 1 } } } }
    end
    local d1, d2 = Data(1001, 3, "Stage one text"), Data(1002, 5, "Stage two text")
    local function Build()
        t.P.Release(t.tip, t.state)
        t.tip:SetLines(s1); t.P.Try(t.tip, t.state, SPELL, d1)
        t.tip:SetLines(s2); t.P.Try(t.tip, t.state, SPELL, d2)
        t.tip:SetLines(done)
        t.env.FlushTimers()
    end
    Build()
    eq("串接：第一次每段當幀畫、下一幀補說明行", t.renders(), 3)
    eq("串接：主 key 是第一段", t.state.panelKey, "spell:1001")
    check("串接：第二段記進名單", t.state.panelKeys and t.state.panelKeys["spell:1002"])
    eq("串接：完整行數", t.state.panelFullLines, 7)
    for _ = 1, 5 do Build() end
    eq("串接：重建五輪 0 次重畫", t.renders(), 3)
    check("串接：panel 一直在", t.state.panel.shown)

    -- 清過之後來的不同 key＝真的換一件：立刻畫、名單歸零
    t.P.Release(t.tip, t.state)
    t.tip:SetLines({ { left = "Other spell" } })
    t.P.Try(t.tip, t.state, SPELL, Data(2000, 1, "Other spell"))
    eq("串接：清過再來的不同 key 當幀重畫", t.renders(), 4)
    eq("串接：換一件主 key 換掉", t.state.panelKey, "spell:2000")
    eq("串接：換一件名單歸零", t.state.panelKeys, nil)
    eq("串接：換一件完整行數重算", t.state.panelFullLines, 1)
    t.env.FlushTimers()
    t.P.Restore(t.tip, t.state)
    eq("串接：退回清名單", t.state.panelKeys, nil)
end

------------------------------------------------------------
-- 23. 同一件重設的 post-call 當下原生的位置是暫時的（2026-12-20 實機 log：提示很長、被夾在螢幕上緣，
--     內容還沒加完時下緣跟著高度跑）⇒ 不照它重算像素修正；真的移動了下一幀對帳才重算
------------------------------------------------------------
do
    local t = Setup()
    t.P.Try(t.tip, t.state, ITEM, t.data)
    t.env.FlushTimers()
    t.polls[t.state]()
    local panel = t.state.panel
    local sig, top = panel.alignSig, t.tip.top
    check("前提：貼自己的原生", sig:find("^own:") ~= nil, sig)
    for _ = 1, 3 do
        t.tip.top = top + 209.3                 -- post-call 當下：位置暫時跑掉
        t.P.Try(t.tip, t.state, ITEM, t.data)
        eq("暫時的位置：post-call 當下不重貼", panel.alignSig, sig)
        t.tip.top = top                         -- 同一幀內容加完，回到原位
        t.env.FlushTimers()
        eq("暫時的位置：對帳也不用重貼", panel.alignSig, sig)
    end
    -- 真的移動了：post-call 當下沿用，下一幀對帳重算
    t.tip.top = top + 209.3
    t.P.Try(t.tip, t.state, ITEM, t.data)
    eq("真的移動：post-call 當下沿用", panel.alignSig, sig)
    t.env.FlushTimers()
    check("真的移動：對帳重算像素修正", panel.alignSig ~= sig, panel.alignSig)
end

H.finish("Try_test")
