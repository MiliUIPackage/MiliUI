------------------------------------------------------------
-- 繁體中文
-- key＝英文原句；查不到就退回英文，不會空白。改 key 的時候這裡要一起改。
-- 用暴雪官方詞彙（.claude/notes/feedback-zhtw-blizzard-terms.md）：快捷列、巨集、坐騎、裝備設定。
------------------------------------------------------------
local _, ns = ...
if GetLocale() ~= "zhTW" then return end
local L = ns.L

-- 共用層（MiliUIWidgets）的語系契約：只有這四個
L["Apply"] = "套用"
L["Okay"] = "確定"
L["Cancel"] = "取消"
L["Can't change settings during combat"] = "戰鬥中無法調整設定"

-- 插件名稱
L["MiliUI Flyouts"] = "米利的彈出快捷列"
L["Default"] = "預設"

-- 啟動
L["%s is also loaded. Both would take over the same action buttons, so this add-on is standing down. Disable one of them and reload."] = "%s 也已載入。兩支會接管同一批快捷列按鈕，所以這支先停用。請停用其中一支後重新載入。"
L["Drag a spell onto the + beside an action button to start a flyout. Type /mfly for help."] = "把技能拖到快捷列按鈕旁邊的「+」上，就能建立彈出列。輸入 /mfly 查看說明。"
L["The settings window isn't available yet."] = "設定視窗還沒做好。"

-- 斜線指令
L["Commands:"] = "指令："
L["open settings"] = "開啟設定"
L["switch profile"] = "切換設定檔"
L["status for bug reports"] = "給錯誤回報用的狀態"
L["Profiles:"] = "設定檔："
L["Now using profile: %s"] = "目前使用的設定檔：%s"
L["No errors recorded"] = "沒有記錄到錯誤"

-- 設定檔
L["Profile names can be up to 32 characters."] = "設定檔名稱最多 32 個字。"
L["A profile with that name already exists."] = "已經有同名的設定檔了。"
L["Built-in profiles can't be renamed."] = "內建的設定檔不能改名。"
L["Your character's own profile can't be deleted. Use Reset to clear it."] = "角色自己的設定檔不能刪除，可以用「重置」清空。"
L["That profile doesn't exist."] = "沒有這個設定檔。"
L["That's the profile you're already using."] = "你現在用的就是這個設定檔。"
L["That isn't a valid profile name."] = "這不是有效的設定檔名稱。"

-- 動作種類（拒收的原因）
L["Flyouts take spells, items, toys, mounts, pets, equipment sets, outfits and macros."] = "彈出列可以放法術、物品、玩具、坐騎、寵物、裝備設定、外觀方案和巨集。"
L["Mounts, pets, equipment sets and outfits can only be added out of combat."] = "坐騎、寵物、裝備設定和外觀方案只能在非戰鬥中加入。"
L["This flyout is full."] = "這個彈出列滿了。"
L["That's already in this flyout."] = "這個已經在彈出列裡了。"
L["This flyout fills itself."] = "這個彈出列的內容會自動填入。"
L["The game won't tell add-ons what that is right now. Try again out of combat."] = "遊戲現在不讓插件知道那是什麼，請在非戰鬥中再試一次。"
L["Clear outfit"] = "清除外觀"

-- A3 編輯體驗：「+」放置格、拖曳、轉向、提示、快速鍵位綁定模式
L["That's already on this button."] = "這個已經在這顆按鈕上了。"
L["Drop here to start a flyout on this button."] = "放在這裡，在這顆按鈕上建立彈出列。"
L["Drop here to add it to the end."] = "放在這裡，加到最後面。"
L["Open the menu first to put it somewhere else."] = "要放在別的位置，先點開選單。"
L["Drag to turn the flyout."] = "拖曳可以轉向。"
L["%s-drag to move it. Drag it off the menu to remove it."] = "%s-拖曳可以移動，拖出選單就移除。"
L["Drag to move it. Drag it off the menu to remove it."] = "拖曳可以移動，拖出選單就移除。"
L["Removing this one ends the flyout."] = "拿掉這一顆，這個彈出列就會解散。"
L["Right-click: icon, name and tooltip."] = "右鍵：圖示、名稱與滑鼠提示。"
L["Hints can be turned off in /mfly."] = "提示可以在 /mfly 關掉。"
L["Own key: %s"] = "自己的鍵：%s"
L["Slot key: %s"] = "格位鍵：%s"
L["Keys in this flyout follow the slot."] = "這個彈出列的鍵跟著格位走。"
L["Press a key to give this icon its own key."] = "按一個鍵，設成這顆自己的鍵。"
L["Backspace or Delete goes back to the slot key."] = "Backspace 或 Delete 還原成格位鍵。"
