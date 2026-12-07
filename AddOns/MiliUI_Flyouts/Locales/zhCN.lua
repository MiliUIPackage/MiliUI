------------------------------------------------------------
-- 簡體中文
-- key＝英文原句；查不到就退回英文，不會空白。改 key 的時候這裡要一起改。
------------------------------------------------------------
local _, ns = ...
if GetLocale() ~= "zhCN" then return end
local L = ns.L

-- 共用層（MiliUIWidgets）的語系契約：只有這四個
L["Apply"] = "应用"
L["Okay"] = "确定"
L["Cancel"] = "取消"
L["Can't change settings during combat"] = "战斗中无法调整设置"

-- 插件名稱
L["MiliUI Flyouts"] = "米利的弹出动作条"
L["Default"] = "默认"

-- 啟動
L["%s is also loaded. Both would take over the same action buttons, so this add-on is standing down. Disable one of them and reload."] = "%s 也已加载。两者会接管同一批动作条按钮，所以本插件暂停运作。请停用其中一个后重新加载。"
L["Drag a spell onto the + beside an action button to start a flyout. Type /mfly for help."] = "把技能拖到动作条按钮旁边的“+”上，即可创建弹出条。输入 /mfly 查看说明。"
L["The settings window isn't available yet."] = "设置窗口尚未完成。"

-- 斜線指令
L["Commands:"] = "命令："
L["open settings"] = "打开设置"
L["switch profile"] = "切换配置文件"
L["status for bug reports"] = "用于错误报告的状态"
L["Profiles:"] = "配置文件："
L["Now using profile: %s"] = "当前使用的配置文件：%s"
L["No errors recorded"] = "没有记录到错误"

-- 設定檔
L["Profile names can be up to 32 characters."] = "配置文件名称最多 32 个字。"
L["A profile with that name already exists."] = "已经有同名的配置文件了。"
L["Built-in profiles can't be renamed."] = "内置的配置文件不能改名。"
L["Your character's own profile can't be deleted. Use Reset to clear it."] = "角色自己的配置文件不能删除，可以用“重置”清空。"
L["That profile doesn't exist."] = "没有这个配置文件。"
L["That's the profile you're already using."] = "你当前用的就是这个配置文件。"
L["That isn't a valid profile name."] = "这不是有效的配置文件名称。"

-- 動作種類（拒收的原因）
L["Flyouts take spells, items, toys, mounts, pets, equipment sets, outfits and macros."] = "弹出条可以放法术、物品、玩具、坐骑、宠物、装备方案、外观方案和宏。"
L["Mounts, pets, equipment sets and outfits can only be added out of combat."] = "坐骑、宠物、装备方案和外观方案只能在非战斗中加入。"
L["This flyout is full."] = "这个弹出条已满。"
L["That's already in this flyout."] = "这个已经在弹出条里了。"
L["This flyout fills itself."] = "这个弹出条的内容会自动填入。"
L["The game won't tell add-ons what that is right now. Try again out of combat."] = "游戏目前不让插件知道那是什么，请在非战斗中再试一次。"
L["Clear outfit"] = "清除外观"

-- A3 編輯體驗：「+」放置格、拖曳、轉向、提示、快速鍵位綁定模式
L["That's already on this button."] = "这个已经在这个按钮上了。"
L["Drop here to start a flyout on this button."] = "放在这里，在这个按钮上创建弹出条。"
L["Drop here to add it to the end."] = "放在这里，加到最后面。"
L["Open the menu first to put it somewhere else."] = "要放在别的位置，先点开菜单。"
L["Drag to turn the flyout."] = "拖动可以转向。"
L["%s-drag to move it. Drag it off the menu to remove it."] = "%s-拖动可以移动，拖出菜单即可移除。"
L["Drag to move it. Drag it off the menu to remove it."] = "拖动可以移动，拖出菜单即可移除。"
L["Removing this one ends the flyout."] = "移除这一个，这个弹出条就会解散。"
L["Right-click: icon, name and tooltip."] = "右键：图标、名称与鼠标提示。"
L["Hints can be turned off in /mfly."] = "提示可以在 /mfly 关闭。"
L["Own key: %s"] = "自己的按键：%s"
L["Slot key: %s"] = "格位按键：%s"
L["Keys in this flyout follow the slot."] = "这个弹出条的按键跟着格位走。"
L["Press a key to give this icon its own key."] = "按一个键，设为这个图标自己的按键。"
L["Backspace or Delete goes back to the slot key."] = "Backspace 或 Delete 恢复为格位按键。"
