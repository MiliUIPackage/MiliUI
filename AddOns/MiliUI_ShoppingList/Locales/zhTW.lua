local _, ns = ...
if GetLocale() ~= "zhTW" then return end
local L = ns.L

-- 共用層（MiliUIWidgets）
L["Apply"] = "套用"
L["Okay"] = "確定"
L["Cancel"] = "取消"
L["Can't change settings during combat"] = "戰鬥中無法調整設定"

-- 插件名稱與指令
L["MiliUI Shopping List"] = "米利的採購清單"
L["Use /mlist to open the shopping list"] = "輸入 /mlist 開啟採購清單"
L["Version: %s"] = "版本：%s"
L["Open options"] = "開啟設定"
L["Settings"] = "設定"
L["Restored the default settings."] = "已還原成預設設定。"
L["No errors recorded"] = "沒有記錄到錯誤"
L["Default font"] = "預設字型"
L["Loading..."] = "讀取中…"

-- 主視窗
L["Recipes"] = "配方"
L["Shopping"] = "採購"
L["Extra"] = "額外"
L["Extra items"] = "額外物品"
L["units"] = "個"
L["ready"] = "已齊"
L["Shift-click an item to add it"] = "Shift 點物品連結加入"
L["Added to the list: %s x%d"] = "已加入清單：%s ×%d"
L["Clear finished"] = "清除已齊"
L["Removed %d finished recipes."] = "已移除 %d 筆材料備齊的配方。"
L["Clear list"] = "清空清單"
L["Empty the whole shopping list?"] = "要清空整張採購清單嗎？"
L["%d reagents still to buy"] = "還要買 %d 個材料"
L["Everything is ready."] = "材料都齊了。"
L["Nothing here yet. Open a profession window or a crafting order and press \"Add to one-click buy list\"."] = "清單還是空的。打開專業視窗或製作訂單，按「加入一鍵購買清單」。"
L["Nothing left to buy."] = "沒有要買的東西了。"

-- 採購列
L["Reagent"] = "材料"
L["Bags / bank"] = "背包／銀行"
L["Need"] = "需要"
L["Buy"] = "購買"
L["Find"] = "搜尋"
L["Unit price"] = "單價"
L["Listed"] = "在售"
L["for"] = "用於"
L["Estimate"] = "預估"

-- 購買確認
L["Confirm"] = "確認"
L["Confirm the purchase"] = "確認購買"
L["Buy %s x%d for %s"] = "購買 %s ×%d，共 %s"
L["Total"] = "總價"
L["Your gold"] = "身上的金幣"
L["This price is far above the cheapest one seen this session. Check it before buying."] = "這個價格遠高於本次登入看過的最低價，成交前先確認一下。"

-- 拍賣場
L["Auction house"] = "拍賣場"
L["Search all"] = "搜尋全部"
L["Asks the auction house for a price on everything in the list. Needs the auction house open."] = "跟拍賣場問清單上所有材料的報價。需要先打開拍賣場。"
L["Open the auction house to search and buy."] = "要搜尋與購買請先打開拍賣場。"
L["Nothing to buy yet."] = "目前沒有要買的東西。"
L["Searching the auction house..."] = "正在搜尋拍賣場…"
L["Finish the purchase in front of you first."] = "先把眼前這筆購買處理完。"
L["Asking for a quote..."] = "正在取得報價…"
L["Check the price, then confirm."] = "確認價格後按確認。"
L["Not enough gold."] = "金幣不足。"
L["Buying..."] = "購買中…"
L["Purchase cancelled."] = "已取消購買。"
L["Bought %s x%d."] = "已購買 %s ×%d。"
L["The purchase did not go through."] = "購買沒有成功。"
L["Auction house connected."] = "已連上拍賣場。"
L["Prices updated."] = "報價已更新。"
L["The auction house did not answer. Try again."] = "拍賣場沒有回應，請再試一次。"
L["That listing is gone. Search again."] = "那筆掛單已經不在了，請重新搜尋。"

-- 製作頁與訂單頁的按鈕
L["Add to one-click buy list"] = "加入一鍵購買清單"
L["Pick a recipe first."] = "請先選一個配方。"
L["Adds this recipe to the shopping list. The count comes from the box next to the craft button."] = "把這個配方加進採購清單。份數取自製作鈕旁邊那個數字框。"
L["Craft count"] = "製作份數"
L["Already in the list"] = "已在清單中"
L["Still missing"] = "還缺"
L["Could not read that recipe."] = "讀不到那個配方。"
L["Added: %s x%d (makes %d)"] = "已加入：%s ×%d（可做 %d 個）"
L["Reagents you can provide for this order:"] = "這筆訂單你可以自備的材料："
L["Missing reagents can be bought at the auction house in one go"] = "缺的材料可以到拍賣場一次買齊"
L["Recraft: %s"] = "重新製作：%s"
L["Adds this recraft to the shopping list."] = "把這次重新製作加進採購清單。"
L["Reagents the item already carries (sparks, embellishments) are left out."] = "裝備身上原本就有的附加材料（火花、裝飾等）不會算進去。"
L["Then open the auction house: the list searches for them and buys them, one confirmation each."] = "接著到拍賣場：清單會幫你搜尋並購買，每一筆都要按確認。"
L["The crafter provides everything for this order."] = "這筆訂單的材料全部由製作者提供。"
L["Click to put the missing reagents on the shopping list."] = "點一下把缺的材料放進採購清單。"
L["Added: %s — %d reagents still to buy."] = "已加入：%s —— 還要買 %d 個材料。"
L["Added: %s — everything is already in your bags."] = "已加入：%s —— 材料背包裡都有了。"

-- 設定頁
L["General"] = "一般"
L["About"] = "關於"
L["Appearance"] = "外觀"
L["Font"] = "字型"
L["Font size"] = "字型大小"
L["Outline"] = "描邊"
L["None"] = "無"
L["Thick outline"] = "粗描邊"
L["Monochrome outline"] = "單色描邊"
L["Monochrome thick outline"] = "單色粗描邊"
L["The list"] = "清單"
L["Count the bank"] = "持有量含銀行"
L["Count the bank, the reagent bank and the warband bank as things you already have"] = "把銀行、材料銀行與戰隊銀行也算進持有量"
L["Off by default: most of the time you are buying reagents to craft right now, and only what is in your bags counts for that. The bank column is always shown either way, so you can see the stack sitting in there."] = "預設關閉：多數時候買材料是為了現在就做，而現在能用的只有背包裡的。銀行那一欄兩種情況都會顯示，所以放在銀行的那疊你還是看得到。"
L["Only what I still need"] = "只看缺少"
L["Hide the reagents you already have enough of"] = "隱藏已經夠用的材料"
L["Follow the game's tracked recipes"] = "同步遊戲的追蹤配方"
L["Add recipes you track in the profession window to this list"] = "把你在專業視窗追蹤的配方加進這張清單"
L["Off by default: the game's tracker tends to hold on to \"maybe some day\" recipes, and those would flood the shopping list."] = "預設關閉：遊戲的追蹤清單常常留著一堆「以後再說」的配方，一開就會把採購清單淹掉。"
L["Search on opening"] = "開啟時自動搜尋"
L["Overprice warning"] = "天價警告"

-- 關於分頁
L["A shopping list for professions: add a recipe from the profession window or from a crafting order, say how many you want to make, and the reagents multiply along with it."] = "專業用的採購清單：從製作頁或製作訂單把配方加進清單，指定要做幾份，材料需求跟著相乘。"
L["Commands: |cffffd200/mlist|r opens the list, |cffffd200/mlist config|r opens the settings"] = "指令：|cffffd200/mlist|r 開啟清單，|cffffd200/mlist config|r 開啟設定"
L["Author: Mili (MiliUI package)"] = "作者：Mili（米利UI套組）"
L["Inspired by Profession Shop."] = "靈感來自 Profession Shop。"
L["Restore default settings"] = "還原預設設定"
L["Restore every setting to its default? Your shopping list is not touched."] = "要把所有設定還原成預設值嗎？採購清單不會被動到。"
L["The list itself is never cleared by this button."] = "這顆按鈕不會清掉清單本身。"

-- 批次購買
L["Buy everything"] = "全部購買"
L["Skip"] = "跳過"
L["The list is bought."] = "清單買完了。"
L["No one is selling %s."] = "拍賣場上沒有人賣 %s。"
L["mail %d"] = "郵件 %d"

-- 拍賣場自動開啟
L["Open at the auction house"] = "在拍賣場自動開啟"
L["Bring the list up beside the auction house window"] = "開拍賣場時把清單叫到視窗旁邊"
L["Ask for prices on the whole list as soon as the list comes up"] = "清單一出現就跟拍賣場問整張表的報價"

-- 商店貨與手動忽略
L["vendor"] = "商店"
L["ignored"] = "忽略"
L["A vendor sells this — no need to buy it here."] = "商店買得到，不用在這裡買。"
L["Right-click: stop listing this reagent"] = "右鍵：不再列出這個材料"
L["Right-click: list it again"] = "右鍵：放回清單"
L["+%d from a vendor"] = "另有 %d 樣商店買得到"
L["Hide what a vendor sells"] = "隱藏商店買得到的材料"
L["Leave out reagents you can just buy from a merchant"] = "商人那裡就買得到的材料不列進採購清單"
L["There is no API for \"a vendor sells this\" — the game only ever tells an addon what a vendor would pay you. So this is learned: every merchant window you open records what it stocks without limit. Until then, right-click a row to drop it yourself."] = "遊戲沒有「這件東西商店有沒有在賣」的介面可以問——它只告訴插件商店願意用多少錢跟你收。所以這是逛出來的：你每開一次商人視窗，就把那裡無限供應的貨記下來。還沒逛到之前，右鍵那一列可以自己把它丟掉。"

-- 品質切換與忽略的提示
L["Quality %d"] = "%d 星品質"
L["This is the quality being bought."] = "目前買的就是這個品質。"
L["Click to buy this quality instead."] = "點一下改買這個品質。"
L["Click the quality marks to switch which one you buy."] = "點名字左邊的星數可以換要買哪個品質。"
L["Ignored reagents stay out of the list and out of \"buy everything\"."] = "忽略的材料不會出現在清單裡，「全部購買」也會跳過。"

-- 一鍵切換所有材料的品質
L["Quality"] = "品質"
L["Cheapest"] = "最便宜"
L["Every reagent of this recipe goes back to whichever quality is cheapest at the auction house."] = "這個配方的所有材料回到自動：各自挑拍賣場上最便宜的那個品質。"
L["Switch every reagent of this recipe to this quality."] = "把這個配方的所有材料一次換成這個品質。"

-- 只看某個配方／顯示已隱藏
L["Show hidden"] = "顯示已隱藏"
L["Click: show only this recipe's reagents."] = "點一下：只看這個配方的材料。"
L["Only this quality. Pick another one to buy it at the auction house."] = "商店只賣這個品質；想買別的品質就改挑星數，會走拍賣場。"

L["no reagents"] = "沒有材料"
L["This one was added before the reagent list worked. Remove it and add it again."] = "這筆是舊版本加進來的，材料沒讀到。移除後重新加入一次就好。"

-- 批次購買：確認列上的下一筆（按鈕本身寫「購買」）
L["Next: %s"] = "下一筆：%s"
L["Price is in — press buy again."] = "報價回來了，再按一次購買。"
L["Asking the price — press buy again when it comes back."] = "正在問價，回來之後再按一次購買。"

L["Done — %d could not be bought."] = "清單走完了，其中 %d 樣買不到。"

L["%s only has bids, no buyout price."] = "%s 目前只有競標、沒有一口價，買不了。"

-- 購買確認（選項）
L["Ask me before buying"] = "購買前要我確認"
L["Show the price and wait for a click before any gold leaves your bags"] = "花錢之前先把價格顯示出來，等你按一下"
L["Off by default: most of what a shopping list buys is a few dozen gold of reagents, and a second click on every one of them gets old fast. Turn it on if you would rather see each price."] = "預設關閉：採購清單買的多半是幾十金的材料，每一筆都要再按第二下很快就煩了。想每一筆都先看價格再開。"
L["Only ask above this much gold"] = "只有超過這個金額才問"
L["0 asks on every purchase. Set it higher and only the expensive ones stop for a confirmation."] = "0 ＝ 每一筆都問。調高之後只有貴的那幾筆會停下來要你確認。"
L["When the quoted unit price is this many times the cheapest one seen since you logged in, the purchase always stops for a confirmation and the total turns red — even with the setting above turned off. That is the one brake this addon will not let you remove."] = "報價單價超過本次登入看過的最低價這麼多倍時，這一筆一定會停下來要你確認、總價標紅——就算上面那個開關是關的也一樣。這是唯一一道關不掉的煞車。"
L["Walks the list one item at a time. Each purchase needs one press from you — the game does not let an addon chain purchases on its own."] = "一筆一筆走完清單。每一筆都要你按一下——遊戲不允許插件自己連續代按購買。"
L["The list tells you what is still missing, and at the auction house it searches for those reagents and buys them. Every purchase takes one press from you; turn on the confirmation step in the settings if you would rather see each price first."] = "清單會列出還缺什麼；到了拍賣場可以直接搜尋這些材料並購買。每一筆都要你按一下；想在花錢前先看到價格，到設定裡把確認那一步打開。"
