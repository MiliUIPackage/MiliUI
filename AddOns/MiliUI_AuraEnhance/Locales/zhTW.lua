local _, ns = ...
if GetLocale() ~= "zhTW" then return end
local L = ns.L

-- 共用層（MiliUIWidgets）
L["Apply"] = "套用"
L["Okay"] = "確定"
L["Cancel"] = "取消"
L["Can't change settings during combat"] = "戰鬥中無法調整設定"

-- 插件名稱與分頁
L["MiliUI Aura Enhance"] = "米利的光環美化"
L["General"] = "一般"
L["Duration text"] = "時間文字"
L["Stacks"] = "堆疊層數"
L["About"] = "關於"

-- 時間文字分頁
L["Style the duration text"] = "啟用時間文字美化"
L["Restyles the duration text under buff and debuff icons. The text itself is never touched — only the font, size, outline and position change."] = "調整增益／減益圖示下方時間文字的樣式與位置。不修改文字內容，純粹調整外觀。"
L["Font"] = "字型"
L["Install LibSharedMedia (or an addon that bundles it) to get more fonts here."] = "裝了 LibSharedMedia（或任何內含它的插件）就會多出更多字型可以選。"
L["Font size"] = "文字大小"
L["Outline"] = "描邊"
L["None"] = "無"
L["Thick outline"] = "粗描邊"
L["Monochrome outline"] = "單色描邊"
L["Monochrome thick outline"] = "單色粗描邊"
L["An outline keeps the numbers readable over bright icons. The monochrome options turn off anti-aliasing and are meant for pixel fonts."] = "描邊能讓數字壓在亮色圖示上也看得清楚。單色選項會關掉反鋸齒，給像素字體用。"
L["Vertical offset"] = "垂直位移"
L["How far the text sits from the bottom edge of the icon."] = "文字離圖示下緣多遠。"

-- 堆疊層數分頁
L["Move the stack count"] = "啟用層數位置調整"
L["Sets where the stack number sits on the icon, and how the text looks."] = "設定層數文字要放在圖示的哪個位置，以及文字的樣式。"
L["Position"] = "位置"
L["Horizontal offset"] = "水平位移"
L["The offset is measured from the corner you picked above."] = "位移量是從上面選的那個方位算起。"
L["Use Blizzard's font"] = "沿用暴雪字型"

-- 圖示樣式分頁
L["Icon skin"] = "圖示樣式"
L["Frame the aura icons"] = "光環圖示加上邊框"
L["Border thickness"] = "邊框厚度"
L["To change the spacing between icons, use the icon padding setting on the buff and debuff frames in Edit Mode."] = "要調整圖示彼此的間距，請在編輯模式裡點選增益／減益框，用「圖示間距」設定。"
L["Draws a thin border around the buff and debuff icons, matching the rest of the MiliUI package. Weapon enchants get a purple border. Debuffs with a dispel type get a border in that type's colour, replacing Blizzard's own border art."] = "為增益／減益圖示畫上跟套組一致的細邊框，武器附魔用紫色。有驅散類型的減益，邊框會換成該類型的顏色，取代暴雪原本的外框。"
L["Show the dispel type icon"] = "顯示驅散類型圖示"
L["A small icon on the corner of a debuff shows whether it is magic, a curse, a disease, a poison or a bleed."] = "在減益圖示的角落放一個小圖示，標出它是魔法、詛咒、疾病、毒還是流血。"
L["Dispel icon size"] = "驅散類型圖示大小"
L["Hide frames"] = "隱藏框架"
L["Hide buffs"] = "隱藏增益"
L["Hide debuffs"] = "隱藏減益"
L["These two switches change Blizzard's own Edit Mode visibility setting for each frame, so the game itself hides it. Unchecking sets the frame back to always shown."] = "這兩個開關改的是暴雪編輯模式裡各自那個框的顯示設定，由遊戲自己把框收起來。取消勾選會改回總是顯示。"
L["Close Edit Mode first, then try again."] = "請先關閉編輯模式再試一次。"
L["Blizzard's preset layouts can't be changed. Save a copy of the layout in Edit Mode first."] = "暴雪的預設版面不能修改，請先在編輯模式另存一份版面。"
L["This game version has no visibility setting for that frame."] = "這個遊戲版本沒有那個框的顯示設定。"
L["This takes effect after reloading the UI. Reload now?"] = "這項設定要重新載入介面才會生效，現在重新載入嗎？"

-- 方位
L["Top left"] = "左上"
L["Top"] = "上"
L["Top right"] = "右上"
L["Left"] = "左"
L["Right"] = "右"
L["Bottom left"] = "左下"
L["Bottom"] = "下"
L["Bottom right"] = "右下"

-- 關於分頁
L["Restyles the duration and stack text on Blizzard's own buff and debuff icons."] = "美化暴雪增益／減益圖示上的時間文字與堆疊層數。"
L["It only changes how the text looks and where it sits — never what it says."] = "只動文字的外觀與位置，不改文字內容。"
L["Buff and debuff icons can also get a thin package-style border; see the Icon skin tab."] = "增益／減益的圖示也可以加上套組風格的細邊框，見「圖示樣式」分頁。"
L["Commands: |cffffd200/maura|r opens the options, |cffffd200/maura reset|r restores the defaults, |cffffd200/maura debug|r reports recent errors"] = "指令：|cffffd200/maura|r 開啟設定、|cffffd200/maura reset|r 還原預設值、|cffffd200/maura debug|r 印出最近的錯誤"
L["Author: Mili (MiliUI package)"] = "作者：Mili（米利UI套組）"
L["This used to be the \"Aura duration\" section of the MiliUI package; your old settings were imported the first time this addon ran."] = "這組功能原本是米利UI套組設定裡的「光環時間」分頁，第一次啟動時已經把舊設定搬過來了。"
L["Restore defaults"] = "還原預設值"
L["Restore every setting to its default?"] = "要把所有設定還原成預設值嗎？"

-- 訊息
L["Restored the default settings."] = "已還原預設值。"
L["Imported your aura settings from the MiliUI package."] = "已從米利UI套組匯入原本的光環設定。"
L["Imported your settings from the previous version."] = "已匯入舊版本的設定。"
L["The MiliUI package still has its own aura duration module loaded. Update the package — otherwise both will restyle the same text."] = "米利UI套組裡還留著同一組光環時間功能，請更新套組——不然兩邊會互相蓋掉對方的樣式。"
L["No errors recorded"] = "沒有記錄到錯誤"

-- 暴雪「選項 > 插件」入口頁
L["Version: %s"] = "版本：%s"
L["Use /maura to open options"] = "使用 /maura 開啟設定"
L["Open options"] = "開啟設定"

-- 圖示樣式
L["Buffs"] = "增益"
L["Debuffs"] = "減益"
