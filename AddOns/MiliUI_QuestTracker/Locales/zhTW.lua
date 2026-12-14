local _, ns = ...
if GetLocale() ~= "zhTW" then return end
local L = ns.L

-- 共用層（MiliUIWidgets）
L["Apply"] = "套用"
L["Okay"] = "確定"
L["Cancel"] = "取消"
L["Can't change settings during combat"] = "戰鬥中無法調整設定"

-- 插件名稱與分頁
L["MiliUI Quest Tracker"] = "米利的任務追蹤器"
L["Appearance"] = "外觀"
L["Folding"] = "自動摺疊"
L["Automation"] = "自動化"
L["About"] = "關於"

-- 標題列
L["Objectives"] = "目標"
L["Auto turn-in"] = "自動交任務"
L["Auto accept"] = "自動接任務"
-- 標題列擠不下時的短字
L["Turn in"] = "交任務"
L["Accept"] = "接任務"

-- 外觀：文字
L["Text"] = "文字"
L["Font"] = "字型"
L["Use Blizzard's font"] = "沿用暴雪的字型"
L["Leave this on Blizzard's font to keep each line's original typeface and only change the sizes below."] = "選「沿用暴雪的字型」時只調整下面的大小，每一行原本的字型都保留——追蹤器裡的標題、目標、進度條數字本來就不是同一支字型。"
L["Outline"] = "描邊"
L["None"] = "無"
L["Thick outline"] = "粗描邊"
L["Monochrome outline"] = "單色描邊"
L["Monochrome thick outline"] = "單色粗描邊"
L["Section header size"] = "區段標題大小"
L["Quest title size"] = "任務標題大小"
L["Objective size"] = "目標文字大小"
L["Changing a size leaves Blizzard's cached row heights slightly off until the next quest update — the gaps close on their own. Forcing the tracker to re-lay out is the one thing this addon must never do."] = "改完大小之後，暴雪快取的行高會暫時對不上（區塊之間多一截空白），下一次任務更新就會自己修正。強迫追蹤器重新排版是這支插件唯一絕對不能做的事。"

-- 外觀：顏色
L["Colours"] = "顏色"
L["Quest title"] = "任務標題"
L["Completed"] = "已完成"
L["Navigating"] = "導航中"
L["Objective text"] = "目標文字"
L["Objective progress"] = "目標進度"
L["Colour objectives by progress"] = "依進度為目標上色"
L["Objectives with a count such as 3/8 shade from red through yellow to green as they fill up, and switch to the Completed colour once done. Lines without a count keep the objective text colour. When off, completed objectives are shown in white."] = "帶數量的目標（例如 3/8）會隨進度由紅轉黃再轉綠，完成後換成「已完成」的顏色。沒有數量的行維持目標文字的顏色。關閉時已完成的目標顯示為白色。"
L["Append a percentage to objectives"] = "在目標後面顯示百分比"
L["Left off on lines where it would push the text onto another row."] = "目標文字太長、加了會多出一行的，就不加百分比。"
L["Section headers use your class colour"] = "區段標題使用職業色"
L["Section header colour"] = "區段標題顏色"

-- 外觀：背景
L["Background"] = "背景"
L["Draw a background"] = "顯示背景"
L["Background colour"] = "背景顏色"
L["Background opacity"] = "背景不透明度"
L["Hairline dividers"] = "1px 分隔線"

-- 外觀：音效
L["Sounds"] = "音效"
L["Quest completed"] = "任務完成"
L["Listen"] = "試聽"
L["Orc peon: \"Work complete!\""] = "獸人苦工：「工作完成！」"
L["Plays once when a quest in your log becomes ready to turn in. The game's own voice lines come first; sounds other addons register through LibSharedMedia follow."] = "任務記錄裡有任務變成可以交的那一刻響一聲。前面是遊戲內建的語音，後面是其他插件透過 LibSharedMedia 註冊的音效。"

-- 外觀：追蹤器
L["Tracker"] = "追蹤器"
L["Strip Blizzard's decorations"] = "移除暴雪的裝飾"
L["Removes the parchment, ribbons and glows behind the tracker so the flat background reads cleanly."] = "把追蹤器後面的羊皮紙、緞帶與光暈拿掉，純色背景才看得乾淨。"
L["Quest type icons"] = "任務類型圖示"
L["Marks campaign, legendary, important and recurring quests in the top-right corner of each block. This takes over the spot Blizzard's map pin button uses, so that button is hidden while this is on."] = "在每個區塊右上角標出戰役／傳奇／重要／重複任務。這個位置原本是暴雪的地圖圖釘按鈕，開啟時那顆會被藏起來。"
L["Hide Blizzard's \"All Objectives\" header"] = "隱藏暴雪的「所有目標」標題"
L["Click a section header to collapse it"] = "點區段標題就收合那一段"
L["Widens the hit area of Blizzard's own +/- button across the whole header row. The click still runs Blizzard's code, not ours."] = "把暴雪原本那顆 +/- 鈕的點擊範圍撐到整條標題。點下去跑的仍然是暴雪自己的程式，不是我們的。"

-- 外觀：標題列
L["MiliUI title bar"] = "米利的標題列"
L["Show the title bar"] = "顯示標題列"
L["Show the number of tracked items"] = "顯示追蹤中的項目數"
L["Click the title bar to fold the list"] = "點標題列摺疊整份清單"

-- 自動摺疊
L["Fold the list automatically"] = "自動摺疊清單"
L["These only fold the list while the situation lasts — it comes back on its own afterwards. Folding it yourself from the title bar is remembered across reloads instead."] = "這些只在該情境持續時把清單摺起來，離開就自己展開。從標題列手動摺起來的則會存檔，重載之後還在。"
L["During raid boss fights"] = "團本首領戰中"
L["Anywhere inside a raid"] = "整趟團隊副本"
L["Inside dungeons"] = "地城副本中"
L["Inside delves"] = "探究中"
L["In arenas"] = "競技場中"
L["In battlegrounds"] = "戰場中"
L["Whenever you are in combat"] = "只要在戰鬥中"
L["During a Mythic+ run"] = "傳奇鑰石中"
L["While controlling a vehicle"] = "駕駛載具時"
L["Only vehicles that replace your action bar count — sitting on someone's passenger seat does not."] = "只算會換掉快捷列的載具 —— 坐在別人的乘客座上不算。"
L["While folded"] = "摺疊期間"
L["Keep event progress"] = "保留事件進度"
L["Dungeon bosses, delves and outdoor events stay right where Blizzard draws them instead of folding with the list — only quests, campaigns, achievements and the like fold away. During a Mythic+ run with the timer panel on, the whole list still folds."] = "地城首領、探究、戶外事件的進度那一段不跟著摺，照暴雪原本的樣子留在原位；摺起來的只有任務、戰役、成就這些。傳奇鑰石中有計時面板時照樣整份摺起來。"
L["Clicking the title bar during an automatic fold only peeks: opening it and folding it again are never saved. Once the situation ends the list goes back to how you had it, and the next time it starts the list folds again."] = "自動摺疊期間點標題列只算「偷看」：打開、再摺起來都不會存檔。離開該情境後清單回到原本的樣子，下一次條件成立時會再摺起來。"
L["One limitation worth knowing: if Edit Mode has the tracker anchored to an action bar, the game marks it protected and refuses to let addons re-parent it mid-combat. It still fades out, but a fold that landed before the fight cannot be opened again until combat ends."] = "有一個限制要先知道：如果你在編輯模式把追蹤器錨在快捷列上，遊戲會把它標成受保護框，戰鬥中不允許插件更換它的父層。淡出照樣有效，但如果是在開打之前就已經摺起來的，要等脫離戰鬥才展得開。"

-- 自動化
L["Another addon is doing this too"] = "有別的插件也在做這件事"
L["When you logged in, Leatrix Plus had its own quest automation switched on, so the matching switches below stand aside and leave those quests to it. Two addons answering the same NPC means duplicate calls and the odd stray error. To use the ones here instead, turn Leatrix Plus's \"Automate quests\" off and reload."] = "登入時偵測到 Leatrix Plus 自己的任務自動化是開著的，所以下面對應的開關會讓路，那些任務交給它處理。兩支插件同時回應同一個 NPC 會重複呼叫，偶爾會跳沒頭沒尾的錯誤訊息。想改用這裡的，請把 Leatrix Plus 的「自動化任務」關掉再重新載入介面。"
L["Turning quests in"] = "交任務"
L["Turn quests in automatically"] = "自動交任務"
L["Picks the finished quest out of the dialogue, presses Continue, and takes the reward. Quests that let you choose between rewards are always left for you."] = "從對話裡挑出已完成的任務、按「繼續」、領走獎勵。有多個獎勵可以挑的任務一律留給你自己選。"
L["Never hand over gold, currency or reagents"] = "不自動交出金幣、貨幣或材料"
L["Some quests take money or materials when you hand them in. That cannot be undone, so those are always left for you to confirm."] = "有些任務交出去的當下會收金幣或材料，而且收了就拿不回來，所以這類一律留給你自己確認。"
L["Picking quests up"] = "接任務"
L["Accept quests automatically"] = "自動接任務"
L["Skip when the NPC offers several quests"] = "NPC 有多個任務時不自動挑"
L["With several quests on offer there is no right guess, so nothing is picked and the list stays open."] = "有好幾個任務可接時沒有「猜對」這回事，所以一個都不挑，清單留著讓你自己點。"
L["Both"] = "兩者共用"
L["Hold Shift to pause"] = "按住 Shift 暫停自動化"
L["Dialogue windows with a coloured or bracketed option — skip-ahead prompts, faction choices — are always left alone."] = "對話裡出現帶顏色或角括號的選項時（跳過劇情、陣營選擇這類）一律不動作。"
L["Switches on the title bar"] = "標題列上的開關"
L["Show the auto turn-in switch"] = "顯示自動交任務開關"
L["Show the auto accept switch"] = "顯示自動接任務開關"
L["Leatrix Plus is automating quests, so the quest automation here is standing aside. Turn its \"Automate quests\" off and reload to use this one."] = "Leatrix Plus 正在自動處理任務，這裡的任務自動化先讓路。想改用這裡的，請把它的「自動化任務」關掉再重新載入介面。"

-- 關於
L["Blizzard still draws the tracker. This addon restyles it, puts a MiliUI title bar on top of it, and decides when to fold it away."] = "追蹤器仍然由暴雪繪製。這支插件負責換它的外觀、在上面加一條米利的標題列，以及決定什麼時候把它摺起來。"
L["Nothing here reads or changes your quests — the list you see is the game's own."] = "這裡不讀也不改你的任務資料，你看到的清單就是遊戲自己那份。"
L["Author: Mili (MiliUI package)"] = "作者：Mili（米利UI套組）"
L["Restore defaults"] = "還原預設值"
L["Restore every setting to its default?"] = "把所有設定還原成預設值？"
L["Restored the default settings."] = "已還原成預設值。"
L["No errors recorded"] = "沒有記錄到錯誤"

-- 暴雪選項入口
L["Use /mquest to open options"] = "輸入 /mquest 開啟設定"
L["Version: %s"] = "版本：%s"
L["Open options"] = "開啟設定"

-- 需要重載才生效的提示
L["Blizzard's decorations only come back after a UI reload."] = "暴雪的裝飾要重新載入介面才會回來。現在重載嗎？"

-- 右鍵選單
L["Fold the list"] = "摺疊清單"
L["Unfold the list"] = "展開清單"

-- 位置與搬家遮罩
L["Drag to move"] = "拖曳移動"
L["Right-click: hand the position back to Edit Mode"] = "右鍵：把位置交還給編輯模式"
L["Hand the position back to Edit Mode"] = "把位置交還給編輯模式"
L["Hand back to Edit Mode"] = "交還給編輯模式"
L["Position"] = "位置"
L["Open this window and a coloured overlay appears on the tracker: drag it to move, right-click to hand the position back to Edit Mode."] = "開著這個視窗時，追蹤器上會蓋一層職業色遮罩：左鍵拖曳移動，右鍵把位置交還給編輯模式。"
L["Edit Mode owns the tracker's position until you drag it once. After that this addon keeps putting it back where you left it, including after Edit Mode applies a layout."] = "追蹤器的位置本來是編輯模式在管的。你用遮罩拖過一次之後就改由這支插件接管——包含編輯模式套用版面之後，它都會把追蹤器貼回你放的地方。"
L["\"Navigating\" is the quest the map arrow points at — only one at a time, and it moves to whatever you accept next."] = "「導航中」是地圖箭頭指向的那一條，同時只會有一條，接新任務會自動切過去。"

-- 追蹤指令
L["Quest automation trace ON — reproduce the problem, then paste the lines here."] = "任務自動化追蹤：已開啟。重現一次問題，然後把印出來的行貼給我。"
L["Quest automation trace off."] = "任務自動化追蹤：已關閉。"
L["Commands: |cffffd200/mquest|r opens the options, |cffffd200/mquest fold|r folds or unfolds the list, |cffffd200/mquest trace|r logs the quest automation, |cffffd200/mquest reset|r restores the defaults, |cffffd200/mquest debug|r opens the diagnostic report"] = "指令：|cffffd200/mquest|r 開啟設定，|cffffd200/mquest fold|r 摺疊或展開清單，|cffffd200/mquest trace|r 追蹤任務自動化，|cffffd200/mquest reset|r 還原預設值，|cffffd200/mquest debug|r 開啟診斷報告"

-- 診斷用的延遲調整
L["Wait before accepting set to %.2fs."] = "接受任務前的等待改成 %.2f 秒。"
L["Usage: /mquest delay <seconds 0-10>"] = "用法：/mquest delay <秒數 0-10>"


-- 延時接任務的 NPC 名單（指令）
L["Cleared the delayed-accept NPC list."] = "已清空延時接任務的 NPC 名單。"
L["NPCs whose quests wait %.2fs before accepting: %s"] = "給的任務會先等 %.2f 秒再接的 NPC：%s"

-- 延時接任務的 NPC 名單（設定頁）
L["Quest givers that need a moment"] = "需要稍等一下的任務 NPC"
L["A few quests — weekly ones especially — refuse to be accepted the instant their window opens: the window flashes and nothing happens. Quests are accepted immediately by default; the ones offered by the NPCs listed below get a short wait first."] = "少數任務（尤其是週任）在視窗一跳出來的瞬間接不起來：視窗閃一下就關，什麼也沒發生。預設一律秒接；只有下面名單裡的 NPC 給的任務會先等一下再接。"
L["The list is shared by every character on the account. New built-in entries arrive with updates; the ones you remove stay removed."] = "這張名單是整個帳號共用的。內建的 NPC 會隨更新補上；你移除過的不會再被加回來。"
L["Wait first"] = "先等多久"
L["Seconds, and only for the NPCs listed below — everything else is still accepted the moment it appears. If a quest from a listed NPC fails even after waiting, this goes up by 0.1 on its own."] = "單位是秒，而且只套用在下面名單裡的 NPC——其餘任務仍然是一跳出來就接。名單裡的 NPC 給的任務如果等了還是沒接到，這個值會自己加 0.1。"
L["NPC list"] = "NPC 名單"
L["Edit"] = "編輯"
L["Add current target"] = "加入當前目標"
L["Add by ID"] = "輸入 ID 新增"
L["Add an NPC"] = "新增 NPC"
L["Edit the NPC"] = "編輯 NPC"
L["NPC ID"] = "NPC ID"
L["The number in the NPC's Wowhead address (npc=12345)."] = "Wowhead 上該 NPC 網址裡的數字（npc=12345）。"
L["Name (optional)"] = "名稱（選填）"
L["That is not a valid NPC ID."] = "這不是有效的 NPC ID。"
L["Target the quest giver first."] = "請先把任務 NPC 設為目標。"
L["%s (%d) is already on the list."] = "%s（%d）已經在名單裡了。"
L["Added %s (%d) to the list."] = "已把 %s（%d）加入名單。"
L["Remove"] = "移除"
L["Clear the list"] = "清空清單"
L["Remove every NPC from the list? Built-in entries will not come back on their own."] = "把名單裡的 NPC 全部移除？內建的 NPC 也不會自己再加回來。"
L["Nothing yet — every quest is accepted instantly."] = "目前是空的——所有任務都是秒接。"


-- 傳奇鑰石面板（Modules/MythicPlus.lua、Options/Tab_MythicPlus.lua）
L["Mythic+"] = "傳奇鑰石"
L["Mythic+ timer"] = "傳奇鑰石計時"
L["While a keystone is running the list folds away and this panel takes its place under the title bar: timer with +2/+3 splits, key level and affixes, deaths, bosses with kill times, and the enemy forces bar. It needs \"During a Mythic+ run\" on the Folding tab to be on."] = "鑰石進行中清單會摺起來，這塊面板接在標題列底下取代它：計時（含 +2／+3 分段）、鑰石等級與詞綴、死亡數、首領與擊殺時間、敵軍條。需要「自動摺疊」分頁的「傳奇鑰石中」開著。"
L["Show the panel"] = "顯示面板"
L["Enemy forces in unit tooltips"] = "單位提示顯示敵軍數"
L["Insert keystone"] = "自動放入鑰石"
L["Put your keystone in the slot as soon as the keystone window opens."] = "打開鑰石視窗時，自動把背包裡的鑰石放進去。"
L["Text alignment"] = "文字對齊"
L["Right"] = "靠右"
L["Left"] = "靠左"
L["Pick Left when the tracker sits on the left side of the screen. The three timer bars keep their order: they run left to right with time."] = "追蹤器擺在螢幕左側時選靠左。三段計時條的順序不變：它們是時間軸，一律由左往右走。"
L["Sizes"] = "尺寸"
L["Timer size"] = "計時字級"
L["Key level size"] = "鑰石等級字級"
L["Text size"] = "文字字級"
L["Boss list size"] = "首領清單字級"
L["Bar height"] = "條的高度"
L["Font and outline follow the Appearance tab."] = "字型與描邊跟著「外觀」分頁走。"
L["Colors"] = "顏色"
L["Timer bars"] = "計時條"
L["Enemy forces bar"] = "敵軍條"
L["%d deaths"] = "%d 次死亡"
L["Deaths"] = "死亡"
L["%d unnamed"] = "另有 %d 次認不出是誰"
L["Enemy forces"] = "敵軍"

-- /mquest debug 的診斷報告
L["Diagnostic report"] = "診斷報告"
L["Select all"] = "全選"
L["Select all, copy (Ctrl+C), and paste the whole thing to the author."] = "全選、複製（Ctrl+C），把整段貼給作者。"
L["Diagnostic report is open — copy the whole window and paste it to the author."] = "診斷報告已開啟，把視窗裡的內容整段複製貼給作者。"
L["Verdict A: the game API reports no scenario (IsInScenario=false, GetScenarioInfo=nil, %d tracker widgets shown); last scenario event %s. If you are not in the event this is expected — run /mquest debug again while the problem is on screen. If you are in the event, the client was never told: try /reload — if that fixes it the problem is Lua-side (tell us), if only a full re-login does it is a client/server sync problem (tell Blizzard)."] = "判定 A：遊戲 API 說不在場景裡（IsInScenario=false、GetScenarioInfo=nil、追蹤器 widget 顯示中 %d 個）；上一次收到場景事件是 %s。人不在事件裡的話這是正常的 —— 請在症狀出現的當下再打一次 /mquest debug。人在事件裡的話，就是用戶端從頭到尾沒被通知：先試一次 /reload —— /reload 就好表示問題在 Lua 端（回報給我們），非得重新登入才好表示是用戶端與伺服器的同步問題（回報給暴雪）。"
L["Verdict B: the scenario module never received an Update — the tracker's dispatch loop is broken. Look at the taint list and errors."] = "判定 B：場景模組從頭到尾沒收到 Update，追蹤器的派送迴圈壞了。看報告裡的 taint 清單與錯誤。"
L["Verdict B: the API has scenario data but Blizzard's scenario module is not displayed (state=%s, hasContents=%s). Look at the taint list and errors — re-login clearing it fits taint."] = "判定 B：API 有場景資料，但暴雪的場景模組沒有顯示（state=%s，hasContents=%s）。看報告裡的 taint 清單與錯誤；重新登入就好正是 taint 的指紋。"
L["Verdict B: the game reports %d objective-tracker widget(s) shown, but Blizzard's UIWidget module is empty (state=%s, hasContents=%s). Look at the taint list and errors — re-login clearing it fits taint."] = "判定 B：遊戲說追蹤器的 widget 有 %d 個顯示中，但暴雪的 UIWidget 模組是空的（state=%s，hasContents=%s）。看報告裡的 taint 清單與錯誤；重新登入就好正是 taint 的指紋。"
L["Verdict C: the scenario module rendered but the tracker is hidden by this addon (folded / alpha / parent). This is our bug."] = "判定 C：場景模組有畫出來，但追蹤器被這支插件藏起來了（摺疊／alpha／父層）。這是我們的 bug。"
L["Verdict C: the tracker rendered but sits off-screen. This is our position override."] = "判定 C：追蹤器有畫出來，但位置在螢幕外。這是我們的位置接管出了問題。"
L["Verdict D: nothing fits — %s tried to lay out but no block fit in the tracker's height (%s), so Blizzard's tracker hid itself. No error is raised on this path. The height is computed from the parent frame — see \"OTF height inputs\" in the report."] = "判定 D：排不進去——%s 試過排版，但追蹤器的高度（%s）連一個區塊都放不下，所以暴雪的追蹤器把自己整個藏起來了。這條路不會報錯。高度是從父層框算出來的，請看報告裡的「OTF height inputs」那一行。"
L["Verdict: API, module and tracker all agree it is visible. If the screen still looks wrong, take a screenshot."] = "判定：API、模組、追蹤器三方都說看得見。畫面還是不對的話請截圖。"
