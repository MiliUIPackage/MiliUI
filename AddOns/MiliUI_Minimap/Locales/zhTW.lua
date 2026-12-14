local _, ns = ...
if GetLocale() ~= "zhTW" then return end
local L = ns.L

-- 共用層（MiliUIWidgets）
L["Apply"] = "套用"
L["Okay"] = "確定"
L["Cancel"] = "取消"
L["Can't change settings during combat"] = "戰鬥中無法調整設定"
L["Drag to move"] = "拖曳移動"

-- 插件名稱與分頁
L["MiliUI Minimap"] = "米利的小地圖"
L["Minimap"] = "小地圖"
L["Social bar"] = "社交列"
L["About"] = "關於"

L["Skin the minimap"] = "美化小地圖"
L["Turning this off hands the minimap back to the game. Switching it takes effect after reloading the UI."] =
    "關掉之後小地圖交還給遊戲原本的樣子，切換後要重新載入介面才會生效。"
L["This takes effect after reloading the UI. Reload now?"] = "要重新載入介面才會生效，現在重新載入嗎？"

-- 形狀與尺寸
L["Shape and size"] = "形狀與尺寸"
L["Shape"] = "形狀"
L["Square"] = "方形"
L["Circle"] = "圓形"
L["Map size"] = "地圖尺寸"
L["Scale"] = "整體縮放"
L["Lock in place"] = "鎖定位置"
L["Position is set by dragging: enter Edit Mode, or uncheck \"Lock in place\" below (opening this window unlocks it for you), then drag the map. Right-click the drag overlay to send it back to the top-right corner."] =
    "位置用拖曳的：進入編輯模式，或把下面的「鎖定位置」取消勾選（開著這個視窗時本來就是解鎖的），然後拖動地圖。在拖曳遮罩上按右鍵可以把它送回右上角。"

-- 外觀
L["Appearance"] = "外觀"
L["Background opacity"] = "底色不透明度"
L["Border uses your class colour"] = "框線用職業色"
L["Border colour"] = "框線顏色"
L["Border opacity"] = "框線不透明度"
L["The 1px class-coloured border is the MiliUI house style — the same look as the damage meter windows. Turn the class colour off to pick a fixed colour instead."] =
    "1px 職業色框線是套組統一的視覺語言，跟傷害統計視窗是同一套。關掉職業色就可以自己指定一個固定顏色。"

-- 文字
L["Text"] = "文字"
L["Font"] = "字型"
L["Default (localized)"] = "預設（在地化）"
L["Outline"] = "描邊"
L["None"] = "無"
L["Thick outline"] = "粗描邊"
L["Monochrome outline"] = "單色描邊"
L["Monochrome thick outline"] = "單色粗描邊"
L["Font size"] = "字級"

-- 地圖上的元素
L["Elements on the map"] = "地圖上的元素"
L["Zone name"] = "區域名稱"
L["Coordinates"] = "座標"
L["Clock"] = "時鐘"
L["Always"] = "永遠顯示"
L["Mouseover"] = "滑鼠移過時"
L["Never"] = "不顯示"
L["\"Mouseover\" elements appear while the cursor is anywhere over the map, including the strips themselves."] =
    "「滑鼠移過時」的判定範圍是整張方形地圖，包含上下那兩條資訊帶本身。"

-- 副本難度文字（Map/Difficulty.lua）—— 難度名用暴雪官方詞彙
L["Show instance difficulty as text"] = "副本難度改用文字顯示"
L["Replaces Blizzard's difficulty flag with a short label in the bottom-left corner, such as \"Heroic 5-man\", \"M+12\" or \"Delve 8\"."] =
    "把暴雪的難度旗子換成左下角的一小段文字，例如「英雄 5人」「M+12」「探究 8」。"
L["Normal"] = "普通"
L["Heroic"] = "英雄"
L["Mythic"] = "傳奇"
L["Raid Finder"] = "隨機"
L["Timewalking"] = "時光漫遊"
L["Scenario"] = "事件"
L["Heroic scenario"] = "英雄事件"
L["Mythic scenario"] = "傳奇事件"
L["Follower"] = "追隨者"
L["Story"] = "劇情"
L["Battleground"] = "戰場"
L["Arena"] = "競技場"
L["M+"] = "M+"
L["M+%d"] = "M+%d"
L["Delve"] = "探究"
L["Delve %d"] = "探究 %d"
L["%s %d-man"] = "%s %d人"

-- 暴雪的東西
L["Blizzard's own bits"] = "暴雪原本的東西"
L["Hide the border art and compass"] = "隱藏外框浮雕與指北針"
L["Hide the zoom buttons"] = "隱藏縮放按鈕"
L["Zoom with the mouse wheel"] = "用滾輪縮放"
L["A square map's corners fall outside the game's own round click area, so the wheel there would zoom the camera instead. This addon covers the full square, which is also what makes mouseover elements work when you enter from a corner."] =
    "方形地圖的四個角落不在遊戲原本的圓形滑鼠判定區裡，滾輪在那裡會變成縮放攝影機。這支插件蓋了一層覆蓋整個方形的滑鼠層，順帶讓「從角落進入地圖」也能觸發滑鼠移過時的元素。"
L["Hide the tracking button"] = "隱藏追蹤按鈕"
L["Hide the mail / crafting order icons"] = "隱藏郵件／製作訂單圖示"
L["Hide the calendar button"] = "隱藏日曆按鈕"
L["The buttons that stay are moved into the map's corners rather than redrawn, so they keep their normal click behaviour. Third-party addon buttons are not touched — use MBB or a similar button bag for those."] =
    "留下來的按鈕是被搬到地圖的四個角落，不是重畫一套，所以點擊行為完全照舊。第三方插件的按鈕不在這裡管——那個交給 MBB 之類的按鈕收納插件。"

-- 重置
L["Reset"] = "重置"
L["All settings"] = "全部設定"
L["Restore defaults"] = "還原預設值"
L["Restore every MiliUI Minimap setting to its default?"] = "把米利的小地圖所有設定還原成預設值？"

-- 社交列
L["Show the social bar"] = "顯示社交列"
L["A single strip under the map, split in two. Left-click a half to open that panel, right-click for a whisper / invite menu, hover for the full list."] =
    "地圖下方一條橫條，切成左右兩半。左鍵開對應的面板，右鍵開密語／邀請選單，滑鼠移過去看完整名單。"
L["Contents"] = "內容"
L["Left half"] = "左半邊"
L["Right half"] = "右半邊"
L["Guild"] = "公會"
L["Friends"] = "好友"
L["Nothing"] = "不顯示"
L["Stick to the bottom of the map"] = "貼在地圖下緣"
L["Unstick it to place the bar somewhere else; it keeps the map's width."] = "取消貼齊就可以把社交列放到別的地方，寬度仍然跟著地圖走。"
L["Position"] = "位置"
L["X"] = "X"
L["Y"] = "Y"
L["Height"] = "高度"
L["Gap below the map"] = "與地圖的間距"
L["Numbers use your class colour"] = "數字用職業色"
L["Labels stay white either way. Colour carries \"what this is\"; the number is the part that changes, so it gets the accent."] =
    "標籤兩種情況下都是白字。顏色負責「這是什麼」，會變動的是數字，所以強調色給數字。"

-- 提示
L["Name list"] = "名單"
L["Show each player's zone"] = "顯示每個人所在的區域"
L["People in your current zone are marked green."] = "跟你在同一個區域的人會標成綠色。"
L["Maximum rows"] = "最多列出幾筆"
L["The list is read when you open it; nothing is tracked in the background."] = "名單在打開的時候才讀取，背景不做事。"
L["No Guild"] = "無公會"
L["Nobody else online."] = "目前沒有其他人在線。"
L["Favorites"] = "我的最愛"
L["...and %d more"] = "……還有 %d 人"
L["Mobile"] = "手機"
L["Whisper"] = "密語"
L["Invite"] = "邀請"
L["Click a name: whisper"] = "點人名：密語"
L["Click beside a name or right-click: invite / details"] = "點人名旁邊或右鍵：邀請／詳情"
L["Details"] = "詳情"
L["BattleTag"] = "BattleTag"
L["Character"] = "角色"
L["Level"] = "等級"
L["Class"] = "職業"
L["Rank"] = "階級"
L["Zone"] = "區域"
L["Activity"] = "動態"
L["Status"] = "狀態"
L["Note"] = "註記"
L["Officer note"] = "幹部註記"
L["Left-click: whisper / invite"] = "左鍵：密語／邀請"
L["Right-click: guild roster"] = "右鍵：公會名冊"
L["Right-click: friends list"] = "右鍵：好友清單"
L["Guild roster"] = "公會名冊"
L["Friends list"] = "好友清單"

-- 指令回覆
L["Minimap locked."] = "小地圖已鎖定。"
L["Minimap unlocked — drag it, right-click to send it back to the corner."] = "小地圖已解鎖——直接拖動，按右鍵送回角落。"
L["Settings restored to defaults."] = "設定已還原成預設值。"
L["No errors recorded."] = "沒有記錄到錯誤。"

-- 暴雪選項入口
L["Use /mmap to open options"] = "輸入 /mmap 開啟設定"
L["Version: %s"] = "版本：%s"
L["Open options"] = "開啟設定"

-- 關於
L["A square minimap in the MiliUI house style, plus one strip of who is online."] =
    "套組風格的方形小地圖，外加一條「誰在線上」的社交列。"
L["Black translucent panel, 1px border in your class colour, white text, square corners — the same look as the damage meter windows and the unit frames."] =
    "黑色半透明底、1px 職業色框線、白字、直角——跟傷害統計視窗與單位框架是同一套視覺語言。"
L["The social bar reads nothing in the background: the guild and friend lists are only walked while the tooltip is actually open."] =
    "社交列在背景完全不做事：公會與好友名單只有在提示真的打開的那幾秒才會被走過一遍。"
L["Commands: |cffffd200/mmap|r opens the options, |cffffd200/mmap lock|r and |cffffd200/mmap unlock|r toggle dragging, |cffffd200/mmap reset|r restores defaults, |cffffd200/mmap debug|r reports recent errors"] =
    "指令：|cffffd200/mmap|r 開啟設定，|cffffd200/mmap lock|r 與 |cffffd200/mmap unlock|r 切換拖曳，|cffffd200/mmap reset|r 還原預設值，|cffffd200/mmap debug|r 印出最近的錯誤"
L["Author: Mili (MiliUI package)"] = "作者：Mili（米利UI套組）"

-- 插件按鈕收納
L["Addon buttons"] = "插件按鈕"
L["Collect addon buttons"] = "收納插件按鈕"
L["Third-party minimap buttons are moved into a bag that opens from the grid button above the map. Turning this off only hides the bag — buttons already collected stay collected until you /reload."] =
    "第三方插件的小地圖按鈕會被搬進一個收納袋，從地圖上方那顆九宮格鈕打開。關掉這個選項只是把收納袋藏起來，已經收進來的按鈕要 /reload 才會回到地圖上。"
L["Button size"] = "按鈕大小"
L["Spacing"] = "間距"
L["Columns in the bag"] = "收納袋每列幾顆"
-- 整理插件按鈕（2026-12-14：拖曳排序／固定、設定頁兩區＋方位圖）
L["Organize addon buttons"] = "整理插件按鈕"
L["Shown by the map"] = "固定顯示"
L["In the bag"] = "收在收納袋"
L["Click to put it back in the bag"] = "點一下收回袋子"
L["Click to keep it shown"] = "點一下改成固定顯示"
L["Nothing is shown yet. Click a button below and it stays by the map."] = "還沒有固定顯示的按鈕。點下面任何一顆，它就會一直顯示在地圖旁。"
L["Every button is shown by the map."] = "全部都固定顯示了。"
L["Click a side of the map: the buttons you keep shown line up there."] = "點地圖的哪一邊，固定的按鈕就排在那一邊。"
L["While the bag is open, drag an icon to reorder it, or drag it onto the strip by the map to keep it shown."] = "收納袋開著時，按住圖示拖曳可以排順序；拖到地圖旁那一條就固定顯示。"
L["Restore A–Z order"] = "恢復字母順序"
L["Bag appearance"] = "收納袋外觀"
L["Drag an icon to reorder it, or onto the strip by the map to keep it shown"] = "按住圖示拖曳：排順序，或拖到地圖旁固定顯示"
L["Drag here to keep it shown"] = "拖到這裡：固定顯示"
L["Drag here to put it back"] = "拖回這裡就收進袋子"
L["Pinned buttons sit in a single row that is always visible. \"Top\" continues the row from the bag button, so they read as one strip. The row deliberately does not wrap — if it runs past the map's edge, you have pinned too many."] =
    "釘住的按鈕會排成永遠看得見的一排。選「上方」會接在收納袋按鈕右邊，連成同一條。這排刻意不折行——超出地圖邊界就是在告訴你釘太多了。"
L["No addon buttons found yet. Addons that load on demand only register theirs once you open them."] =
    "目前還沒收到任何插件按鈕。需要時才載入的插件，要開過一次才會註冊自己的圖示。"
L["%d in the bag, %d pinned"] = "收納袋 %d 顆，釘住 %d 顆"
L["Left-click: open the bag"] = "左鍵：打開收納袋"
L["Right-click: settings"] = "右鍵：設定"
L["MiliUI settings"] = "米利UI設定"
L["Minimap settings"] = "小地圖設定"
L["Other version"] = "其他版本"
L["Show Blizzard's addon compartment"] = "顯示暴雪的「插件」按鈕"
L["Blizzard's own addon list button. Off by default: it is a text label sitting next to a skinned map, and what it does overlaps with the button bag above."] =
    "暴雪自己的插件清單按鈕。預設關閉——它是一塊寫著「插件」的文字招牌，貼在美化過的地圖旁邊很突兀，而且做的事跟上面的收納袋重疊。"
L["Drag the bottom-left corner to resize"] = "拉左下角調整大小"
L["The map canvas has to stay square: the terrain projection and the player arrow both depend on it, so a rectangle would need a fixed-aspect crop mask. Drag the corner for size, or use Scale above to shrink everything including the text."] =
    "地圖畫布必須是正方形——地形投影與玩家箭頭都吃這個前提，長方形得另外做一張固定比例的裁切遮罩。要改大小拉角落，要連文字一起縮放用上面的「整體縮放」。"

-- 社交列三格
L["Slot 1"] = "第一格"
L["Slot 2"] = "第二格"
L["Slot 3"] = "第三格"
L["A single strip under the map, split into three slots. Left-click a slot to open that panel, right-click for a whisper / invite menu, hover for the full list."] =
    "地圖下方一條橫條，切成三格。左鍵開對應的面板，右鍵開密語／邀請選單，滑鼠移過去看完整名單。"
L["The addon-button slot is a fixed square; the others split whatever width is left evenly. A slot set to \"Nothing\" takes up no space at all, so the rest fill the bar."] =
    "「插件按鈕」那格是固定寬的正方形，其餘的平分剩下的寬度。選「不顯示」的格子完全不佔位置，剩下的會自動填滿整條。"
L["If no slot shows the addon buttons, the bag has no way to open — /mmap bag still works."] =
    "三格都沒放「插件按鈕」的話，收納袋就沒有入口了——這時候還可以用 /mmap bag 打開。"
L["Commands: |cffffd200/mmap|r opens the options, |cffffd200/mmap bag|r opens the addon-button bag, |cffffd200/mmap lock|r and |cffffd200/mmap unlock|r toggle dragging, |cffffd200/mmap reset|r restores defaults, |cffffd200/mmap debug|r reports recent errors"] =
    "指令：|cffffd200/mmap|r 開啟設定，|cffffd200/mmap bag|r 打開插件按鈕收納袋，|cffffd200/mmap lock|r 與 |cffffd200/mmap unlock|r 切換拖曳，|cffffd200/mmap reset|r 還原預設值，|cffffd200/mmap debug|r 印出最近的錯誤"
L["Drag to resize"] = "拉這裡調整大小"
L["Bag icon uses your class colour"] = "收納袋圖示用職業色"
L["Third-party minimap buttons are moved into a bag that opens from the grid slot in the social bar. Turning this off only hides the bag — buttons already collected stay collected until you /reload."] =
    "第三方插件的小地圖按鈕會被搬進一個收納袋，從社交列那格九宮格打開。關掉這個選項只是把收納袋藏起來，已經收進來的按鈕要 /reload 才會回到地圖上。"
L["A single strip under the map, split into three slots. Left-click a slot for its whisper / invite menu, right-click to open the full panel, hover for the list."] =
    "地圖下方一條橫條，切成三格。左鍵開該格的密語／邀請選單，右鍵開完整面板，滑鼠移過去看名單。"
L["A single strip under the map, split into three slots. Click a slot to open its list or the addon-button bag, right-click for settings. In a list, click a name to whisper, or click beside it to invite or see details; the button at the bottom opens the full panel."] =
    "地圖下方一條橫條，切成三格。點一下打開名單或插件按鈕收納袋，右鍵開設定選單。名單裡點人名密語，點人名旁邊可以邀請或看詳情；最底下的按鈕開完整面板。"
