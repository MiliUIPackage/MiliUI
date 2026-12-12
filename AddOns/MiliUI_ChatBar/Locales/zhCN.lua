-- 简体中文
local L = LibStub("AceLocale-3.0"):NewLocale("MiliUI_ChatBar", "zhCN")
if not L then return end

-- Addon Name
L["ADDON_NAME"] = "米利的快捷聊天栏"

-- 密語回覆降級（見 Fix_ReplyTell.lua）
L["ADDON_TITLE"] = "快捷聊天栏"

-- Settings Categories
L["SETTINGS_CHANNELS"] = "频道设置"
L["SETTINGS_MAIN_DESC"] = "快捷聊天栏插件设置"

-- Main Panel

-- General Settings
L["GENERAL_SETTINGS_TITLE"] = "常规设置"
L["LOCK_UNLOCK"] = "锁定/解锁"
L["LOCK_UNLOCK_DESC"] = "切换是否可以拖拽移动聊天栏"
L["RESET_POSITION"] = "重置位置"
L["RESET_POSITION_DESC"] = "将聊天栏移回默认位置"
L["FONT_SIZE"] = "字体大小"
L["BUTTON_WIDTH"] = "按钮宽度"
L["BUTTON_HEIGHT"] = "按钮高度"
L["PADDING"] = "边缘留白"
L["PADDING_DESC"] = "按钮到聊天栏边缘的距离"
L["RESET_ALL"] = "重置所有设置"
L["RESET_ALL_DESC"] = "将所有设置恢复默认值"
L["CONFIRM_RESET_ALL"] = "确定要重置所有设置吗？"

-- Channel Settings
L["CHANNEL_SETTINGS_TITLE"] = "频道设置"
L["CHANNEL_SETTINGS_DESC"] = "显示或隐藏各个频道按钮"

-- Context Menu
L["CONTEXT_OPEN_SETTINGS"] = "打开设置"

-- Messages
L["MSG_LOCKED"] = "|cff00ff00米利的快捷聊天栏:|r 已锁定"
L["MSG_UNLOCKED"] = "|cff00ff00米利的快捷聊天栏:|r 已解锁"
L["MSG_RESET"] = "|cff00ff00米利的快捷聊天栏:|r 位置已重置"

-- Channel Names
L["CHANNEL_SAY"] = "说"
L["CHANNEL_YELL"] = "喊"
L["CHANNEL_PARTY"] = "队伍"
L["CHANNEL_INSTANCE"] = "副本"
L["CHANNEL_RAID"] = "团队"
L["CHANNEL_RAID_WARNING"] = "团队警告"
L["CHANNEL_GUILD"] = "公会"
L["CHANNEL_WHISPER"] = "密语"
L["CHANNEL_EMOTE"] = "表情"
L["CHANNEL_ROLL"] = "骰子"
L["CHANNEL_DBM"] = "DBM 开怪"
L["CHANNEL_RESET"] = "重置副本"
L["CHANNEL_COMBATLOG"] = "战斗记录"

-- Short Labels (Button Text)
L["SHORT_SAY"] = "说"
L["SHORT_YELL"] = "喊"
L["SHORT_PARTY"] = "队"
L["SHORT_INSTANCE"] = "副"
L["SHORT_RAID"] = "团"
L["SHORT_GUILD"] = "公"
L["SHORT_WHISPER"] = "密"
L["SHORT_REPLY"] = "回"
L["SHORT_OFFICER"] = "官"
L["SHORT_ROLL"] = "骰"
L["SHORT_DBM"] = "开"
L["SHORT_RESET"] = "重"

-- Tooltips
L["TIP_DBM"] = "左键:确认 | 中键:倒数5秒 | 右键:倒数10秒"
L["TIP_DBM_FORMAT"] = "左键:确认 | 中键:倒数5秒 | 右键:倒数%d秒"
L["TIP_RESET"] = "左键:重置副本 | 右键:战斗记录"

-- Pull Timer (native countdown)
L["DBM_PULL_SECONDS"] = "开怪倒数秒数"
L["DBM_PULL_SECONDS_DESC"] = "设置开怪倒数秒数（右键）"

-- MiliUIWidgets 共用层（组件库只查这四个 key）
L["Apply"]  = "应用"
L["Okay"]   = "确定"
L["Cancel"] = "取消"
L["Can't change settings during combat"] = "战斗中无法调整设置"

-- 设置窗口
L["TAB_GENERAL"]       = "常规"
L["TAB_ABOUT"]         = "关于"
L["ORIENTATION"]       = "排列方向"
L["ORIENT_HORIZONTAL"] = "横向"
L["ORIENT_VERTICAL"]   = "竖向"

-- 按鈕樣式（代號在 Styles.lua 的 S.ORDER；名稱只在這裡，改名不影響存檔）
L["STYLE"]         = "按钮样式"
L["STYLE_DESC"]    = "“经典”与“充能”的字在色条上方；其他样式的字在按钮里，按钮会自动撑高到放得下字，而且不画底条。“蜂巢”的按钮宽度固定，不跟着聊天窗口平分。"
L["STYLE_CLASSIC"] = "经典"
L["STYLE_CHIP"]    = "彩旗"
L["STYLE_PLATE"]   = "夜幕"
L["STYLE_TAG"]     = "名牌"
L["STYLE_PIPS"]    = "充能"
L["STYLE_HEX"]     = "蜂巢"

L["SECTION_SIZE"]      = "尺寸"
L["SECTION_RESET"]     = "重置"
L["SECTION_BACKGROUND"] = "底色"
L["BG_COLOR"]           = "底色"
L["BG_OPACITY"]         = "底色不透明度"
L["BG_DESC"]            = "聊天栏本身与按钮底都用这个颜色。默认是跟聊天窗口、信息栏一样的深灰，三者并排才会像同一块。"
L["RESET_BG"]           = "恢复默认底色"
L["VERSION_FORMAT"]    = "版本：%s"
L["OPEN_HINT"]         = "输入 /mchatbar 打开设置"
L["BTN_OPEN_OPTIONS"]  = "打开设置"
L["ABOUT_USAGE"]       = "点一格色块就切到那个聊天频道。解锁后可以拖动，右键聊天栏会弹出快捷菜单。"
L["ABOUT_TAB"]         = "命令：|cffffd200/mchatbar|r 打开设置，|cffffd200/mchatbar reset|r 把聊天栏放回默认位置。"
L["ABOUT_AUTHOR"]      = "作者：米利（米利UI套组）"
-- 磁吸与自适应宽度
L["MENU_LOCK"]              = "锁定聊天栏"
L["GROUP_WITH_CHAT"]        = "聊天栏与聊天窗口同组"
L["GROUP_WITH_CHAT_DESC"]   = "聊天栏吸附在聊天窗口上，聊天窗口被拖动或改变大小时跟着走。拖动时按住 Shift 松开就不吸附。"
L["MATCH_CHAT_WIDTH"]       = "总宽度对齐聊天窗口"
L["MATCH_CHAT_WIDTH_DESC"]  = "仅横向排列：聊天栏的总宽度跟聊天窗口一样宽。"
L["AUTO_BUTTON_WIDTH"]      = "按钮宽度自适应"
L["AUTO_BUTTON_WIDTH_DESC"] = "把总宽度平分给可见的按钮，此时“按钮宽度”由程序决定、不能调整。"
