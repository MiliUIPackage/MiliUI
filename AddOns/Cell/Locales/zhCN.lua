if not LOCALE_zhCN then return end

local L = select( 2, ...).L

L["New version found (%s). Please visit %s to get the latest version."] = "发现新版本 (%s)。 请访问 %s 下载最新版本。"
L["ABOUT"] = "Cell 团队框架的灵感来主要来自 CompactRaid 与 Grid2，同时也稍微参考了 Aptechka 和 VuhDo。\nCell 不轻量，也并非全能，其目标是提供相比以往更好的用户体验。"
L["RESET"] = "从过旧的版本更新，需要重置Cell"
L["RESET_CHARACTER"] = "从过旧的版本更新，需要重置Cell的角色配置"
L["RESET_INCLUDES"] = "这仅包括点击施法与布局自动切换"
L["RESET_YES_NO"] = "|cff22ff22是|r - 重置Cell\n|cffff2222否|r - 我自己搞定"

-------------------------------------------------
-- slash command
-------------------------------------------------
L["Available slash commands"] = "可用的斜杠命令"
L["show Cell options frame"] = "打开Cell选项界面"
L["create a \"Healers\" indicator"] = "创建一个 “Healers” 指示器"
L["reset Cell position"] = "重置Cell位置"
L["These \"reset\" commands below affect all your characters in this account"] = "以下这些“重置”命令会影响该账号下的所有角色"
L["reset all Layouts and Indicators"] = "重置所有布局与指示器"
L["reset all Click-Castings"] = "重置所有点击施法"
L["reset all Raid Debuffs"] = "重置所有副本减益"
L["reset all Code Snippets"] = "重置所有代码片段"
L["reset Quick Assist for current spec"] = "重置快速协助（当前专精）"
L["reset all Cell settings"] = "重置所有Cell设置"

-------------------------------------------------
-- buttons
-------------------------------------------------
L["Options"] = "选项"
L["Raid"] = "团队"

-------------------------------------------------
-- mouse
-------------------------------------------------
L["Left-Click"] = "左键"
L["Right-Click"] = "右键"
L["Left-Drag"] = "左键拖动"
L["Right-Drag"] = "右键拖动"

-------------------------------------------------
-- raid roster
-------------------------------------------------
L["Instant Mode"] = "即时模式"
L["Premade Mode"] = "预编排模式"
L["Waiting for combat to end..."] = "等待战斗结束…"
L["No support for rearrangement of members within a same subgroup"] = "不支持重排序同小队内的成员"
L["No guarantee of the order of members in each subgroup"] = "不保证每个小队成员的顺序"
L["change mode / apply changes"] = "切换模式 / 应用改动"
L["discard changes"] = "放弃改动"
L["raidRosterTips"] = "[右键] 助理，[Alt+右键] 移除。"
L["You don't have permission to do this"] = "你没有权限这样做"

-------------------------------------------------
-- status text
-------------------------------------------------
L["AFK"] = "暂离"
L["FEIGN"]= "假死"
L["DEAD"] = "死亡"
L["GHOST"] = "鬼魂"
L["OFFLINE"] = "离线"
L["PENDING"] = "待定"
L["ACCEPTED"] = "已接受"
L["DECLINED"] = "已拒绝"
L["DRINKING"] = "喝水"

-------------------------------------------------
-- options
-------------------------------------------------
L["Can't change options in combat"] = "无法在战斗中更改设置"
L["Yes"] = "是"
L["No"] = "否"
L["ON"] = "开"
L["OFF"] = "关"
L["Disabled"] = "禁用"
L["Confirm"] = "确认"
L["Reset"] = "重置"
L["Reset All"] = "全部重置"

-------------------------------------------------
-- refresh
-------------------------------------------------
L["refresh unit buttons"] = "刷新单位按钮"
L["Unit buttons refreshed (%s)."] = "单位按钮已刷新（%s）。"
L["Refreshing unit buttons (%s)..."] = "正在刷新单位按钮（%s）…"

-------------------------------------------------
-- general
-------------------------------------------------
L["General"] = "常规"
L["Blizzard Frames"] = "暴雪框体"
L["Hide Blizzard Party"] = "隐藏暴雪小队"
L["Hide Blizzard Raid"] = "隐藏暴雪团队"
L["Hide Raid Manager"] = "隐藏团队管理器"
L["Show Ping Marker"] = "显示信号标记"
L["Ping Marker Duration"] = "信号标记显示秒数"
L["Shows the ping marker on a pinged group member's frame"] = "队友被发信号时，在他的框体上显示信号标记"
L["Blizzard's hidden raid frames keep running in the background while this is on"] = "开启时，被隐藏的游戏内置团队框架会在后台持续运行"
L["Hide Blizzard Frames"] = "隐藏暴雪框体"
L["Require reload of the UI"] = "需要重载界面"
L["Tooltips"] = "鼠标提示"
L["Hide in Combat"] = "战斗中隐藏"
L["Hide tooltips for units"] = "隐藏单位的鼠标提示"
L["This will not affect aura tooltips"] = "不影响增减益的鼠标提示"
L["Anchored To"] = "对齐到"
L["Unit Button"] = "单位按钮"
L["Cursor"] = "鼠标指针"
L["Cursor Left"] = "指针左侧"
L["Cursor Right"] = "指针右侧"
L["Visibility"] = "可见性"
L["Show Spell Tooltip"] = "显示鼠标提示信息"
L["SHOW_SPELL_TOOLTIP_TIPS"] = "鼠标移到图标上会显示该技能的说明。开启时这排图标会吃到鼠标。"
L["Show Solo"] = "单人时显示"
L["Show while not in a group"] = "当不在队伍时显示"
L["To open options frame, use /cell options"] = "用 /cell options 来打开选项窗口"
L["Show Party"] = "小队时显示"
L["Show while in a party"] = "当在小队时显示"
L["Show Raid"] = "团队时显示"
L["Show while in a raid"] = "当在团队时显示"
L["Position"] = "位置"
L["Lock Cell Frames"] = "把它给我锁死"
L["Fade Out Menu"] = "淡出菜单"
L["Fade out menu buttons on mouseout"] = "当鼠标移开时淡出菜单按钮"
L["Menu Position"] = "菜单位置"
L["Always Update Auras"] = "总是更新增益/减益"
L["Ignore UNIT_AURA payloads"] = "无视 UNIT_AURA 事件的负载"
L["This may help solve issues of indicators not updating correctly"] = "可能有助于解决指示器不能正确更新的问题"
-- L["Override"] = "重写"
-- L["Ensure that other addons get the right unit button"] = "确保其他插件获取到正确的单位按钮"
-- L["This may cause unknown issues"] = "可能导致未知问题"
-- L["For addons/WAs not dependent on LibGetFrame, use %s"] = "对于不依赖 LibGetFrame 的插件或WA，使用 %s"
L["Frame priorities for LibGetFrame"] = "指定 LibGetFrame 获取单位按钮的的优先级"
L["Faster Health Updates"] = "快速血条刷新"
L["Use CLEU events to increase health update rate"] = "使用战斗记录事件来增加血条刷新速率"
L["Translit Cyrillic to Latin"] = "将俄文转写为英文"

-------------------------------------------------
-- nickname
-------------------------------------------------
L["Nickname Options"] = "昵称选项"
L["Name or Name-Server"] = "角色名 或 角色名-服务器名"
L["Nickname"] = "昵称"
L["My Nickname"] = "我的昵称"
-- L["Awesome!"] = "太棒了！"
L["Nickname Sync"] = "与他人同步昵称"
L["Custom Nicknames"] = "自定义昵称"
L["Only visible to me"] = "仅对自己可见"
L["Target a player to autofill the name"] = "选中玩家可以自动填入名字"
L["Nickname Blacklist"] = "昵称黑名单"
L["Blacklist Target Player"] = "将目标加入黑名单"

-------------------------------------------------
-- appearance
-------------------------------------------------
L["Appearance"] = "外观"
L["Scale"] = "缩放"
L["Apply Recommended Scale"] = "应用推荐缩放"
L["Strata"] = "层级"
L["Non-integer scaling may result in abnormal display of options UI"] = "非整数缩放可能导致选项界面显示不正常"
L["A UI reload is required.\nDo it now?"] = "需要重载界面。\n现在重载么？"
L["Pixel Perfect"] = "像素精确"
L["Options UI Accent Color"] = "选项界面强调色"
L["Options UI Font Size"] = "选项界面字体尺寸"
L["Use Game Font"] = "使用游戏字体"
L["Unit Button Style"] = "单位按钮样式"
L["Texture"] = "材质"
L["Power Color"] = "能量颜色"
L["Class Color"] = "职业颜色"
L["Class Color (dark)"] = "职业颜色 (暗)"
L["Gradient"] = "渐变"
L["Color Thresholds"] = "颜色阈值"
L["Enable Color Gradient"] = "启用颜色渐变"
L["Custom Color"] = "自定义颜色"
L["Health Bar Color"] = "血条颜色"
L["Health Loss Color"] = "损失血量颜色"
L["Health Bar Alpha"] = "血条透明度"
L["Health Loss Alpha"] = "损失血量透明度"
L["Enable Full Health Color"] = "启用满血颜色"
L["Enable Death Color"] = "启用死亡颜色"
L["Power Color"] = "能量颜色"
L["Power Color (dark)"] = "能量颜色 (暗)"
L["Bar Animation"] = "条动画"
L["Gradient Colors"] = "渐变色"
L["Flash"] = "闪光"
L["Smooth"] = "平滑"
L["Target Highlight Color"] = "目标高亮颜色"
L["Mouseover Highlight Color"] = "鼠标指向高亮颜色"
L["Highlight Size"] = "高亮尺寸"
L["Out of Range Alpha"] = "超出距离透明度"
L["Background Alpha"] = "背景透明度"
L["Aura Icon Options"] = "增减益图标选项"
L["Play Icon Animation When"] = "播放图标动画于"
L["+ Stack & Duration"] = "层数与持续时间增加时"
L["+ Stack"] = "层数增加时"
L["Never"] = "从不"
L["Round Up Duration Text"] = "将持续时间文本向上取整"
L["Display One Decimal Place When"] = "持续时间文本显示一位小数于"
L["Color Duration Text"] = "对持续时间文本着色"
L["Heal Prediction"] = "治疗预估"
L["LibHealComm needs to be installed"] = "需要自行安装 LibHealComm"
L["Heal Absorb"] = "治疗吸收"
L["Invert Color"] = "使用反色"
L["Shield Texture"] = "护盾材质"
L["Reverse Fill"] = "反向填充"
L["Overshield Texture"] = "超过血量上限的护盾材质"
L["[Ctrl+Left-Click] to reset these settings"] = "[Ctrl+左键] 点击此按钮来重置这些设置"
L["Debuff Type Color"] = "减益类型颜色"
L["Curse"] = "诅咒"
L["Poison"] = "中毒"
L["Disease"] = "疾病"
L["Magic"] = "魔法"
L["Bleed"] = "流血"

-------------------------------------------------
-- click-castings
-------------------------------------------------
L["Click-Castings"] = "点击施法"
L["Click-Casting Hints"] = "鼠标施法提示"
L["CLICK_CASTING_HINTS_TIPS"] = "把鼠标点击施法设置的法术排成一列显示在画面上，附上按键与冷却。默认附着在单位框体旁边；取消附着后可以解锁自由拖动。"
L["CLICK_CASTING_HINTS_JUMP_TIPS"] = "点一下前往「工具 > 鼠标施法提示」，可以把下面这些设置显示成画面上的一列图标。"
L["Snap to Cell"] = "附着在团队框体上"
L["Snapped"] = "[已附着]"
L["SNAP_TO_CELL_TIPS"] = "提示条附着在 Cell 上：位置是按小队/团队框体现在的位置算出来的，框体一动它就跟着走。取消勾选就改成自由摆放，用绿色方块拖到任何地方。"
L["Settings For"] = "设置对象"
L["Frame Distance"] = "与框体距离"
L["ATTACH_SIDE_TIPS"] = "提示条贴在单位框体的哪一边。起点跟着布局锚点的那一角，中间遇到 Cell 的菜单方块或战复计时就自动往后让开。"
L["auto"] = "自动"

-------------------------------------------------
-- party targets
-------------------------------------------------
L["Quest"] = "任务"
L["Elite Type"] = "精英类型"
L["Reaction"] = "阵营"
L["quest"] = "任务目标"
L["tapped"] = "已接触"
L["hostile"] = "敌对"
L["unfriendly"] = "不友好"
L["neutral"] = "中立"
L["friendly"] = "友好"
L["boss"] = "首领"
L["miniboss"] = "小首领"
L["caster"] = "施法者"
L["melee"] = "近战"
L["trivial"] = "喽啰"
L["Party Targets"] = "队伍目标"
L["Side"] = "位置"
L["PARTY_TARGETS_TIPS"] = "在每位队友的框架旁边，显示那个人正在打的目标。"
L["PARTY_TARGETS_SIDE_TIPS"] = "目标框在队伍框的哪一边。队伍宠物也在同一边时，会自动排到目标框外侧。队伍框排成横的时候，这里会变成上和下。"
L["PARTY_TARGETS_PANE_TIPS"] = "在每位队友旁边显示他的目标，只画血量与团队标记。副本里依怪的类型上色，副本外依阵营。没有目标时那一颗不出现。"
L["PARTY_TARGETS_DRAG_TIPS"] = "拖动有框线的方块可以移动，拖角落的小方块改大小。"
L["PARTY_TARGETS_ARROW_TIPS"] = "在队友和他的目标中间画一个小箭头，一眼分出谁是队友、谁是目标。"
L["PARTY_TARGETS_ARROW_NO_ROOM"] = "间距太小，放不下箭头。把间距调大就会出现。"
L["PARTY_TARGETS_NOT_IN_PARTY"] = "组成队伍后才会出现在画面上，单人和团队时不显示。"
-- 宠物的两种样式
L["Compact Row"] = "一排小格"
L["Large Frames"] = "大框"
L["PET_COMPACT_TIPS"] = "只显示名字和血量，颜色跟主人的职业一样。接在队伍或团队框的下方，放不下时改放上方。勾选「分离」就可以自己决定位置。"
L["PET_RAID_TIPS"] = "一排小格：接在团队框旁边。大框：显示在单独的窗口，可以在「预览」模式中移动。"
-- 布局设置页的排列示意图：图下方的提示、队内顺序的切换按钮
L["ARRANGEMENT_CORNER_TIPS"] = "点击四个角，选择 1 队的位置"
L["Member Order"] = "队内顺序"
L["MEMBER_ORDER_DOWN"] = "从上到下"
L["MEMBER_ORDER_UP"] = "从下到上"
L["MEMBER_ORDER_RIGHT"] = "从左到右"
L["MEMBER_ORDER_LEFT"] = "从右到左"
L["Groups Per Line"] = "每排队伍数"
-- 队伍目标设置页：样式名称与滑块
L["Same Size"] = "并排"
L["Shorter"] = "矮一截"
L["With Arrow"] = "箭头"
L["Slim Bar"] = "细条"
L["Arrow"] = "箭头指向目标"
L["Up/Down"] = "上下位移"
L["Left/Right"] = "左右位移"
L["Profiles"] = "配置"
L["Use common profile"] = "使用通用配置"
L["Use separate profile for each spec"] = "为每个专精使用独立配置"
L["Always Targeting"] = "总是选中目标"
L["Only available for Spells"] = "仅对法术有效"
L["Left Spell"] = "左键法术"
L["Any Spells"] = "所有法术"
L["Smart Resurrection"] = "不智能复活"
L["Normal + Combat Res"] = "通常 + 战复"
L["Replace click-castings of Spell type with resurrection spells on dead units"] = "对于挂掉的家伙，将法术类型的点击施法替换为复活法术"
L["Current Profile"] = "当前配置"
L["Common"] = "通用"
L["Primary Talents"] = "主天赋"
L["Secondary Talents"] = "副天赋"
L["New"] = "新建"
L["Save"] = "保存"
L["Discard"] = "撤销"
L["Conflicts Detected!"] = "发现冲突！"
L["Remove"] = "移除"

L["Left"] = "左键"
L["Right"] = "右键"
L["Middle"] = "中键"
L["Button"] = "按键"
L["ScrollUp"] = "滚轮上"
L["ScrollDown"] = "滚轮下"

L["Macro"] = "宏"
L["Spell"] = "法术"
L["Item"] = "物品"
L["Custom"] = "自定义"
L["target"] = "目标"
L["focus"] = "焦点"
L["assist"] = "协助"
L["togglemenu"] = "菜单"
L["togglemenu_nocombat"] = "菜单（非战斗中）"

L["Target"] = "目标"
L["Focus"] = "焦点"
L["Assist"] = "协助"
L["Menu"] = "菜单"

L["T"] = "天赋"
L["P"] = "PvP"
L["C"] = "职业"
L["S"] = "专精"
L["H"] = "英雄"

L["Edit"] = "编辑"
L["Extra Action Button"] = "额外按键"
L["Action"] = "动作"
L["Shift+Enter: add a new line"] = "Shift+Enter：添加新行"
L["Enter: apply\nESC: discard"] = "Enter：应用\nESC：取消"
L["Press Key to Bind"] = "点击按键以绑定"

-------------------------------------------------
-- layouts
-------------------------------------------------
L["Layouts"] = "布局"
L["Layout"] = "布局"
-- L["Currently Enabled"] = "当前启用"
L["Share"] = "分享"
L["Enable"] = "启用"
L["Rename"] = "重命名"
L["Delete"] = "删除"
L["Rename layout"] = "重命名布局"
L["Create new layout"] = "新建布局"
L["Delete layout"] = "删除布局"
L["Default layout"] = "默认布局"
L["Inherit: "] = "继承："
L["Tip: Every layout has its own position setting"] = "提示：每个布局都有其单独的位置设置"

-- layout preview
L["Party"] = "小队"
L["Pets"] = "宠物"
L["Friendly NPC Frame"] = "友方 NPC 框体"

-- layout auto switch
L["Layout Auto Switch"] = "布局自动切换"
L["Role"] = "职责"
L["Spec"] = "专精"
L["No Spec"] = "无专精"
L["use separate profile for current spec"] = "为当前专精使用独立配置"
L["Solo"] = "单人"
L["Outdoor"] = "野外"
L["Arena"] = "竞技场"
L["BG 1-15"] = "战场 1-15"
L["BG 16-40"] = "战场 16-40"

-- group filters
L["Group Filters"] = "队伍过滤"

-- layout setup
L["Layout Setup"] = "布局设置"
L["Main"] = "主框体"
L["Pet"] = "宠物"
L["Spotlight"] = "特别关注"
L["Width"] = "宽"
L["Height"] = "高"
L["Power Size"] = "能量条尺寸"
L["Orientation"] = "方向"
L["Vertical"] = "纵向"
L["Horizontal"] = "横向"
L["Unit Spacing"] = "单位间距"
L["Group Columns"] = "队伍列数"
L["Group Rows"] = "队伍行数"
L["Group Spacing"] = "队伍间距"

L["Combine Groups"] = "合并队伍"
L["Sort By Role"] = "按职责排序"
L["Hide Self"] = "隐藏自己"
L["%s is required"] = "需要%s"

L["Use Same Size As Main"] = "使用与主框体相同的尺寸"
L["Use Same Arrangement As Main"] = "使用与主框体相同的排列"

L["Show Solo Pet"] = "显示单人宠物"
L["Show Party/Arena Pets"] = "显示小队/竞技场宠物"
L["Detached"] = "分离"
L["Show Raid Pets"] = "显示团队宠物"
L["Show pets in a separate frame"] = "将宠物显示在一个单独的框体中"

L["Show NPC Frame"] = "显示 NPC 框体"
L["Separate NPC Frame"] = "分离 NPC 框体"
L["Show friendly NPCs in a separate frame"] = "将友方 NPC 显示在一个单独的框体中"
L["You can move it in Preview mode"] = "你可以在“预览”模式中移动它"

L["Enable Spotlight Frame"] = "启用特别关注框体"
L["Hide Placeholder Frames"] = "隐藏占位框"
L["Spotlight Frame"] = "特别关注框体"
L["Show units you care about more in a separate frame"] = "将你特别关注的单位显示在一个单独的框体中"
L["Target of Target"] = "目标的目标"
L["Focus Target"] = "焦点的目标"
L["Unit"] = "指定单位"
L["Unit's Name"] = "指定单位的名字"
L["Unit's Pet"] = "指定单位的宠物"
L["Unit's Target"] = "指定单位的目标"
L["Boss1 Target"] = "Boss1的目标"
L["Clear"] = "清除"
L["Invalid unit."] = "无效单位。"
L["menu"] = "菜单"
L["clear"] = "清除"
L["set unit"] = "设置为目标单位"
L["set unit's name"] = "设置为目标单位的名字"
L["set unit's pet"] = "设置为目标单位的宠物"
L["not in combat"] = "非战斗中"

L["Invalid layout name."] = "无效布局名称。"
L["Profile imported successfully."] = "配置导入成功。"
L["Layout imported: %s."] = "已导入布局：%s。"
L["Layout added: %s."] = "已创建布局：%s。"
L["Layout deleted: %s."] = "已删除布局：%s。"
L["Layout renamed: %s to %s."] = "重命名布局 %s 为 %s。"

-- L["Group Arrangement"] = "队伍排列"
-- L["Button Size"] = "按钮尺寸"
-- L["Pet Button"] = "宠物按钮"
-- L["Spotlight Button"] = "特别关注按钮"
-- L["NPC Button"] = "NPC 按钮"
-- L["Other Frames"] = "其他框体"

-- bar orientation
L["Bar Orientation"] = "条方向"
L["Rotate Texture"] = "旋转材质"

-- misc
L["Misc"] = "其他"
L["Power Bar Filters"] = "能量条过滤"
L["PET"] = "宠物"
L["VEHICLE"] = "载具"

-------------------------------------------------
-- send/receive
-------------------------------------------------
L["To transfer across realm, you need to be in the same group"] = "跨服传输数据需要在同一个队伍里"
L["It will be renamed if this layout name already exists"] = "如果该布局名已存在，将自动重命名"
L["built-in(s)"] = "内置"
L["custom(s)"] = "自定义"
L["Data transfer failed..."] = "数据传输失败……"
L["Type: "] = "类型："
L["Name: "] = "名称："
L["From: "] = "来自："
L["Request"] = "请求"
L["Cancel"] = "取消"

-------------------------------------------------
-- import/export
-------------------------------------------------
L["Import"] = "导入"
L["Export"] = "导出"
L["Overwrite Layout"] = "覆盖布局"
L["Overwrite Click-Casting"] = "覆盖点击施法"
L["|cff1Aff1AYes|r - Overwrite"] = "|cff1Aff1A是|r - 覆盖"
L["|cffff1A1ANo|r - Create New"] = "|cffff1A1A否|r - 新建"
L["Error"] = "错误"
L["Incompatible Version"] = "版本不兼容"

-------------------------------------------------
-- indicators
-------------------------------------------------
L["Sync With"] = "同步"
L["Sync Status"] = "同步状态"
L["Indicator Sync"] = "指示器同步"
L["syncTips"] = "在这里设置主布局\n从布局的所有指示器将与主布局完全同步\n这种同步是双向的，但在设置主布局时会导致从布局的所有指示器丢失"
L["All indicators of %s will be replaced with those in %s"] = "%s 布局的所有指示器将被 %s 布局的替换"
L["Indicators"] = "指示器"
L["Preview"] = "预览"
L["Show All"] = "显示全部"
L["Create"] = "创建"
L["Copy"] = "复制"
L["Copy indicators from one layout to another"]= "将指示器从一个布局复制到另一个布局"
L["Custom indicators will not be overwritten, even with same name"] = "即使同名，自定义指示器也不会被覆盖"
L["This may overwrite built-in indicators"] = "这可能会覆盖内置指示器"
L["Close"] = "关闭"
L["From"] = "从"
L["To"] = "到"
L["ALL"] = "全选"
L["INVERT"] = "反选"
L["Indicator Settings"] = "指示器设置"
L["Name Text"] = "名字"
L["Status Text"] = "状态文字"
L["Health Text"] = "血量文字"
L["Power Text"] = "能量文字"
L["Status Icon"] = "状态图标"
L["Role Icon"] = "职责图标"
L["Party Assignment Icon"] = "职位图标"
L["Leader Icon"] = "队长图标"
L["Combat Icon"] = "战斗图标"
L["Ready Check Icon"] = "就位确认图标"
L["Raid Icon (player)"] = "团队标记 (玩家)"
L["Raid Icon (target)"] = "团队标记 (目标)"
L["Aggro (blink)"] = "仇恨 (闪烁)"
L["Aggro (bar)"] = "仇恨 (条)"
L["Aggro (border)"] = "仇恨 (边框)"
L["Shield Bar"] = "护盾条"
L["PW:S"] = "真言术：盾"
L["AoE Healing"] = "AoE 治疗"
L["External Cooldowns"] = "减伤 (来自他人)"
L["Defensive Cooldowns"] = "减伤 (自身)"
L["Externals + Defensives"] = "减伤 (全部)"
L["Tank Active Mitigation"] = "坦克主动减伤"
L["Dispels"] = "驱散"
L["Debuffs"] = "减益"
L["Private Auras"] = "个人光环" -- 私有光环？
L["Targeted Spells"] = "被法术选中"
L["Target Counter"] = "目标计数"
L["Crowd Controls"] = "群体控制"
L["Important Debuffs"] = "重要减益"
L["Boss/Role Debuffs"] = "首领/职责减益"
L["Priority Debuffs"] = "优先减益"
L["Raid-wide Debuffs"] = "团队减益"
L["Dispellable"] = "可驱散"
L["Short Debuffs"] = "短时效减益"
L["Duration Limit"] = "持续时间上限"
L["Max Seconds"] = "最长秒数"
L["shortDebuffsTips"] = "暴雪没有归入上面任何一类、\n持续时间不超过所设秒数的 NPC 减益（例如炸弹标记）。\n排在最前面，最多 1 个。\n减益指示器也会照常显示。"
L["durationLimitTips"] = "持续时间超过所设秒数、或没有持续时间的\n首领/职责减益与优先减益，不再显示在这里。\n群体控制与可驱散减益不受限制。\n开启后，减益指示器会改为显示所有首领/职责与优先减益。"
L["Actions"] = "动作"
L["Consumables"] = "消耗品"
L["Health Thresholds"] = "血量阈值"
L["Missing Buffs"] = "缺失增益"

L["Create new indicator"] = "创建新指示器"
L["Rename indicator"] = "重命名指示器"
L["Delete indicator"] = "删除指示器"
L["Buff"] = "增益"
L["Debuff"] = "减益"
L["Buff List"] = "增益列表"
L["Debuff List"] = "减益列表"
L["Spell List"] = "法术列表"
L["Input spell id"] = "输入法术ID"
L["Invalid"] = "无效"
L["Highlight Filter (blacklist)"] = "高亮过滤器 (黑名单)"
L["Debuff Filter (blacklist)"] = "减益过滤器 (黑名单)"
L["Big Debuffs"] = "放大显示的减益"
L["Icon"] = "图标"
L["Rect"] = "矩形"
L["Bar"] = "进度条"
L["Text"] = "文本"
L["Icons"] = "图标组"
L["Bars"] = "进度条组"
L["Overlay"] = "叠加层"
L["Block"] = "色块"
L["Blocks"] = "色块组"

L["Enabled"] = "启用"
L["Anchor Point"] = "锚点"
L["Relative Point"] = "相对锚点"
L["Relative To"] = "相对于"
L["To UnitButton's"] = "到单位按钮的"
L["To HealthBar's"] = "到血条的"
L["vehicle name"] = "载具名称"
L["Vehicle Name Position"] = "载具名称位置"
L["Status Text Position"] = "状态文字位置"
L["Hide"] = "隐藏"
L["Text Width"] = "文字宽度"
L["Unlimited"] = "无限制"
L["Percentage"] = "百分比"
L["Non-En"] = "中"
L["En"] = "英"
L["Name Width / UnitButton Width"] = "名字宽度 / 单位按钮宽度"
L["Font"] = "字体"
L["Font Outline"] = "字体轮廓"
L["Font Size"] = "字体尺寸"
L["Shadow"] = "阴影"
L["Outline"] = "轮廓"
L["Monochrome"] = "单色"
L["stackFont"] = "层数字体"
L["stackText"] = "层数文本"
L["durationFont"] = "持续时间字体"
L["durationText"] = "持续时间文本"
L["This setting will be ignored, if the %1$s option in %2$s tab is enabled"] = "如果启用了%2$s页面下的%1$s选项，此设置将被忽略"
L["Name Color"] = "名字颜色"
L["Use Custom Textures"] = "使用自定义材质"
L["BOTTOM"] = "下"
L["BOTTOMLEFT"] = "左下"
L["BOTTOMRIGHT"] = "右下"
L["CENTER"] = "中"
L["LEFT"] = "左"
L["RIGHT"] = "右"
L["TOP"] = "上"
L["TOPLEFT"] = "左上"
L["TOPRIGHT"] = "右上"
L["X Offset"] = "X 偏移"
L["Y Offset"] = "Y 偏移"
L["Frame Level"] = "层级"
L["Size"] = "尺寸"
L["Size (Big)"] = "尺寸（大）"
L["Border"] = "边框"
L["Alpha"] = "透明度"
L["Max Displayed"] = "最大显示个数"
L["Displayed Per Line"] = "每行/列显示个数"
L["Format"] = "格式"
L["Healers"] = "治疗者"
L["Health"] = "生命值"
L["Shields"] = "护盾"
L["shields"] = "护盾"
L["Heal Absorbs"] = "治疗吸收"
L["Delimiter"] = "分隔符"
L["Effective"] = "有效"
L["hideIfEmptyOrFull"] = "当值为满或空时隐藏"
L["Color"] = "颜色"
L["Border Color"] = "边框颜色"
L["Background Color"] = "背景颜色"
L["Remaining Time"] = "剩余时间"
L["sec"] = "秒"
L["Always"] = "总是"
L["hide icon animation"] = "隐藏图标动画"
L["Anchor To"] = "定位到"
L["Health Bar"] = "血条"
L["Loss"] = "损失"
L["Entire"] = "整体"
L["Half"] = "半高"
L["Solid"] = "纯色"
L["Vertical Gradient"] = "垂直渐变"
L["Horizontal Gradient"] = "水平渐变"
L["Change Over Time"] = "随时间变化"
L["Debuff Type"] = "减益类型"
L["Rotation"] = "旋转"
L["Even if disabled, the settings below affect \"Externals + Defensives\" indicator"] = "即使被禁用，下列设置也会对“减伤 (全部)”指示器生效"
L["Built-in Spells"] = "内置法术"
L["Highlight Type"] = "高亮类型"
L["Icon Style"] = "图标样式"
L["Shape"] = "形状"
L["To show shield value, |cffff2727Glyph of Power Word: Shield|r is required"] = "需要有|cffff2727真言术：盾雕文|r才能显示盾值"
L["Cast By"] = "来源"
L["Me"] = "我"
L["Anyone"] = "任何人"
L["Others"] = "其他人"
L["smooth"] = "平滑"
L["Color By"] = "着色"
L["Color by Remaining Time"] = "按照持续时间上色"
L["Pandemic"] = "无损刷新"
L["Recolor while the aura is in the window where recasting wastes none of its remaining time (Blizzard calls this \"Pandemic\")."] = "光环进入重新施放后不会浪费剩余时间的区间时换色（暴雪称为“Pandemic”）"
L["Remaining Percent"] = "剩余百分比"
L["Remaining Seconds"] = "剩余秒数"
L["Several colors can apply at once: the smaller threshold of a type wins, and between types it is seconds > Pandemic > percent."] = "同时符合多个条件时：同类型以较小的阈值优先，不同类型之间是 秒数 > 无损刷新 > 百分比。"
L["Glow Timing"] = "发光时机"
L["While the aura is present"] = "光环存在时"
L["During the Pandemic window"] = "无损刷新期间"
L["Set Bar Max Value"] = "设置进度条最大值"
L["Allow smaller value"] = "允许更小的值"

L["Click to preview"] = "点击预览"
L["Debug Mode"] = "调试模式"

L["showGroupNumber"] = "显示队伍编号"
L["showTimer"] = "显示计时器"
L["showBackground"] = "显示背景"
L["dispellableByMe"] = "只显示我能驱散的减益"
L["excludeImportant"] = "排除重要减益"
L["listOrder"] = "按法术列表排序"
L["listOrderTips"] = "图标按法术列表从上到下排列。|每个法术显示一个图标，总数不受最大显示个数限制。|最多 10 个法术，超过时保持游戏决定的顺序。"
L["BUFF_ICONS_ORDER_TIPS"] = "图标顺序由游戏决定，勾选“%s”后改为按列表排列。"
L["BUFF_SINGLE_ORDER_TIPS"] = "列表中有多个增益同时存在时，由游戏决定显示哪一个。"
L["bossBadge"] = "首领技能感叹号"
L["bossBadgeTips"] = "“首领/职责减益”这一类的图标，|左上角会加一个黑边的黄色小感叹号。"
-- fix from MiliUI: debuff lists that match friendly debuffs by spell ID
L["SECRET_DEBUFF_LIST_TIPS"] = "12.1 起游戏对插件隐藏了队友身上大部分的首领与副本减益：首领战、史诗钥石、竞技场中这个指示器不会更新，ID 标成橙色的减益也不一定认得到。这些请改用“%s”“%s”或“%s”。"
L["SECRET_DEBUFF_BLACKLIST_TIPS"] = "ID 标成橙色的减益被游戏对插件隐藏，这份列表不一定挡得掉。"
L["SECRET_DEBUFF_MATCH"] = "游戏对插件隐藏了这个减益，这个指示器不一定认得到。"
L["SECRET_DEBUFF_BLACKLIST"] = "游戏对插件隐藏了这个减益，黑名单不一定挡得掉。"
L["dispelBadge"] = "可驱散加号"
L["dispelBadgeTips"] = "你当前专精能驱散的减益，|图标右上角会加一个黑边的白色“＋”。|这里显示的每一类减益都适用。"
L["showTooltipTips"] = "鼠标移到图标上，显示该光环的鼠标提示。|由游戏本身绘制，战斗中同样有效。|图标仍然可以点击穿透。"
L["castByMe"] = "只显示我施放的增益"
L["buffByMe"] = "只显示我能施放的增益"
L["trackByName"] = "匹配法术名称"
L["showDuration"] = "显示持续时间文本"
L["showAnimation"] = "显示冷却动画效果"
L["showStack"] = "显示层数文本"
-- L["Show duration text instead of icon animation"] = "用持续时间文本取代图标动画"
L["enableHighlight"] = "高亮单位按钮"
L["onlyShowTopGlow"] = "仅为优先级最高的减益显示发光效果"
L["circledStackNums"] = "用带圈数字显示层数"
L["Require font support"] = "需要字体支持"
L["showTooltip"] = "显示鼠标提示"
L["This will make these icons not click-through-able"] = "将会使这些图标无法点击穿透"
L["Tooltips need to be enabled in General tab"] = "需要先启用常规页面中的鼠标提示功能"
L["Added |T%d:0|t|cFFFF3030%s(%d)|r into debuff blacklist."] = "已将 |T%d:0|t|cFFFF3030%s(%d)|r 添加至减益黑名单。"
L["enableBlacklistShortcut"] = "黑名单：Alt+Ctrl+右键"
L["Only one threshold is displayed at a time"] = "同一时间只显示一个阈值"
L["hideDamager"] = "隐藏伤害输出"
L["hideInCombat"] = "战斗中隐藏"
L["fadeOut"] = "随时间淡出"
L["shieldByMe"] = "只显示我施放的真言术：盾"
L["onlyShowOvershields"] = "只显示超过血量上限的护盾"
L["onlyEnableNotInCombat"] = "仅当我不在战斗中"
L["showAllSpells"] = "显示所有法术"
L["Glow is only available to the spells in the list below"] = "发光仅对列表的中的法术有效"
L["Uncategorized"] = "未分类"

L["left-to-right"] = "从左到右"
L["right-to-left"] = "从右到左"
L["top-to-bottom"] = "从上到下"
L["bottom-to-top"] = "从下到上"

L["Show countdown swipe"] = "显示倒计时动画"
L["Show countdown number"] = "显示倒计时文本"
L["Due to restrictions of the private aura system, this indicator can only use Blizzard style."] = "由于个人光环系统的限制，该指示器只能使用暴雪样式。"

L["You can config debuffs in %s"] = "你可以在 %s 里设置减益"
L["Indicator settings are part of Layout settings which are account-wide."] = "指示器设置是布局设置的一部分，它们是账号配置而非角色。"
L["The spells list of a icons indicator is unordered (no priority)."] = "图标组指示器的法术列表是无序的（无优先级）。"
L["The priority of spells decreases from top to bottom."] = "法术优先级从上到下递减。"
L["Check all visible enemy nameplates."] = "检查所有可见的敌方姓名板。"
L["cleuAurasTips"] = "通过战斗记录事件匹配不可见的法术效果"
L["%s in Utilities must be enabled to make this indicator work."] = "要使用此指示器，必须先启用工具页面下的%s功能。"
L["If you are a paladin or warrior, and the unit has no buffs from you, a %s icon will be displayed."] = "如果你是圣骑士或战士，且该单位没有来自你的增益时，将会显示一个%s图标。"
L["Play animation when the unit uses a specific spell/item. The list is global shared, not layout-specific."] = "当单位使用特定的法术/物品时，播放动画。这个列表是全局共享的，而非每个布局独立。"
L["Display a gradient texture when the unit receives a heal from your certain healing spells."] = "当单位受到你特定治疗法术的治疗时，显示一个渐变材质。"

L["Would you like Cell to create a \"Healers\" indicator (icons)?"] = "需要 Cell 为你创建一个 “Healers” 指示器（图标组）？"

-------------------------------------------------
-- raid debuffs
-------------------------------------------------
L["Raid Debuffs"] = "副本减益"
L["Show Current Instance"] = "显示当前副本"
L["RAID_DEBUFFS_TIPS"] = "提示：[拖动]减益可以调整顺序，[双击]副本名可以打开地下城手册，[Shift+左键]副本名或首领名可以分享减益，[Alt+左键]副本名或首领名可以重置减益。常规减益的优先级比首领减益的优先级更高。"
-- L["Enable All"] = "全部启用"
-- L["Disable All"] = "全部禁用"
L["Track by ID"] = "匹配法术ID"
L["Use Elapsed Time"] = "存在时间"
L["Display elapsed time since debuff applied"] = "显示自持有该减益以来所经过的时间"
L["Only affects duration text"] = "仅影响持续时间文本"
L["Condition"] = "条件"
L["Glow Type"] = "发光类型"
L["Glow Color"] = "发光颜色"
L["None"] = "无"
L["Normal"] = "通常"
L["Pixel"] = "像素"
L["Shine"] = "闪耀"
L["Proc"] = "触发"
L["Glow Condition"] = "发光条件"
L["Stack"] = "层数"
L["Lines"] = "线条数"
L["Particles"] = "粒子数"
L["Duration"] = "持续时间"
L["Frequency"] = "速度"
L["Length"] = "长度"
L["Thickness"] = "粗细"
L["Create new debuff (id)"] = "创建新减益 (id)"
L["Delete debuff?"] = "删除减益？"
L["Invalid spell id."] = "无效的法术id。"
L["Debuff already exists."] = "减益已存在。"
L["Instance Name"] = "副本名称"
L["Boss Name"] = "首领名称"
L["Current Boss"] = "当前首领"
L["All Bosses"] = "全部首领"
L["No custom debuffs to export!"] = "没有能够导出的减益！"
L["This will overwrite your debuffs"] = "这将覆盖你的副本减益"
L["Raid Debuffs updated: %s."] = "已更新副本减益：%s。"
L["Reset debuffs?"] = "重置减益？"
L["Current Season"] = "当前赛季"
L["Want to help improve Raid Debuffs?"] = "想要帮忙完善副本减益么？"
L["Use %s addon"] = "用这个插件 %s"
L["Then create a PR or submit a ticket on GitHub"] = "然后在GitHub上提交PR或Issue就可以啦"

-------------------------------------------------
-- utilities
-------------------------------------------------
L["Utilities"] = "工具"
L["Spotlight frames are not supported"] = "不支持特别关注框体"

-------------------------------------------------
-- raid tools
-------------------------------------------------
L["Tools"] = "工具"
L["Raid Tools"] = "团队工具"
L["only in group"] = "仅在队伍中"
L["Only show when you have permission to do this"] = "仅在你有权限这样做时显示"
L["ReadyCheck and PullTimer buttons"] = "就位确认 与 开怪倒数 按钮"
L["pullTimerTips"] = "\n|r开怪倒数\n左键: |cffffffff开始倒计时|r\n右键: |cffffffff取消倒计时|r"
L["readyCheckTips"] = "\n|r就位确认\n左键: |cffffffff就位确认|r\n右键: |cffffffff职责确认|r"
L["Ready"] = "就位"
L["Pull"] = "倒数"
L["Pull in %d sec"] = "%d秒后开怪"
L["Pull timer cancelled"] = "取消开怪"
L["Marks Bar"] = "标记工具条"
L["Target Marks"] = "目标标记"
L["World Marks"] = "世界标记"
L["Both"] = "全部"
L["marksTips"] = "\n|r目标标记\n左键: |cffffffff在目标上设置标记|r"
L["Mover"] = "移动框"
L["Unlock"] = "解锁"
L["Lock"] = "锁定"
L["Battle Res Timer"] = "战复计时器"
L["Only show during encounter or in mythic+"] = "仅在首领战或者史诗钥石地下城中显示"
L["BR"] = "战复"
L["HIGH CPU USAGE"] = "高CPU占用"
L["MODERATE CPU USAGE"] = "中等CPU占用"
L["Death Report"] = "死亡通报"
L["Disabled in battlegrounds and arenas"] = "战场与竞技场中将禁用"
L["Report deaths to group"] = "向队伍通报死亡信息"
L["Use |cFFFFB5C5/cell report X|r to set the number of reports during a raid encounter"] = "用 |cFFFFB5C5/cell report X|r 来设定团队战中的通报个数"
L["Current"] = "当前"
L["all"] = "全部"
L["first %d"] = "前 %d 个"
L["Cell will report all deaths during a raid encounter."] = "Cell 将会通报团队战中的全部死亡信息。"
L["Cell will report first %d deaths during a raid encounter."] = "Cell 将会通报团队战中的前 %d 个死亡信息。"
L["A 0-40 integer is required."] = "需要一个0到40的整数。"
L["instakill"] = "秒杀"
L["Buff Tracker"] = "增益检查"
L["Check if your group members need some raid buffs"] = "检查队伍成员是否需要某些团队增益"
L["|cffffb5c5Left-Click:|r cast the spell"] = "|cffffb5c5左键：|r施放技能"
L["|cffffb5c5Right-Click:|r report unaffected"] = "|cffffb5c5右键：|r报告缺少该增益的玩家"
L["Unaffected"] = "未获得此增益"
L["Missing Buff"] = "缺少增益"
L["many"] = "很多"
L["Use |cFFFFB5C5/cell buff X|r to set icon size"] = "用 |cFFFFB5C5/cell buff X|r 来设定图标尺寸"
L["Buff Tracker icon size is set to %d."] = "将增益检查图标的尺寸设置为 %d。"
L["A positive integer is required."] = "需要一个正整数。"
L["Fade Out These Buttons"] = "淡出这些按钮"
L["%s lock %s on %s."] = "%s将%s锁定在%s。"
L["%s unlock %s from %s."] = "%s将%s从%s解锁。"
L["You"] = "你"
-- L["Pull Timer"] = "开怪倒数"

-------------------------------------------------
-- spell request
-------------------------------------------------
L["Glows"] = "发光"
L["Type"] = "类型"
L["Glow"] = "发光"
L["Glow Options"] = "发光选项"
L["Icon Options"] = "图标选项"
L["Animation"] = "动画"
L["Beat"] = "跳动"
L["Bounce"] = "弹跳"
L["Blink"] = "闪烁"
L["Spell Request"] = "法术请求"
L["Glow unit button when a group member sends a %s request"] = "当队内成员请求%s时高亮其单位按钮"
L["Shows only one spell request on a unit button at a time"] = "每个单位按钮上同一时间只能显示一个法术请求"
L["Check If Exists"] = "检查增益是否存在"
L["Do nothing if requested spell/buff already exists on requester"] = "若增益已存在于请求者身上，则不发光"
L["Free Cooldown Only"] = "仅当法术不在冷却时"
L["Known Spells Only"] = "仅限学会的法术"
L["If disabled, no check, no reply, just glow"] = "如禁用，则不检查冷却，也不回复密语，只显示发光"
L["Reply With Cooldown"] = "回复剩余冷却时间"
L["Reply After Cast"] = "施放技能后发送密语"
L["Respond to all requests from group members"] = "响应所有队内成员的请求"
L["Respond to requests that are only sent to me"] = "仅响应对我发出的请求"
L["Respond to whispers"] = "响应密语"
L["Response Type"] = "响应类型"
L["Timeout"] = "超时"
L["Contains"] = "包含"
L["Spells"] = "法术"
L["SPELL"] = "大宝剑"
L["Add"] = "添加"
L["[Alt+Left-Click] to edit"] = "[Alt+左键] 修改"
L["Add new spell"] = "添加新法术"
L["Edit spell"] = "修改法术"
L["SpellId and BuffId are the same in most cases"] = "大部分情况下法术ID与增益ID是相同的"
L["The spell is required to apply a buff on the target"] = "要求添加的法术能够在目标上施加增益效果"
L["Spell already exists."] = "法术已存在。"
L["Delete spell?"] = "删除法术？"

-------------------------------------------------
-- dispel request
-------------------------------------------------
L["Dispel Request"] = "驱散请求"
L["DISPEL"] = "驱散"
L["Dispellable By Me"] = "仅当我能驱散时"
L["Respond to all dispellable debuffs"] = "响应所有的可驱散减益"
L["Respond to specific dispellable debuffs"] = "仅响应指定的可驱散减益"
L["IDs separated by whitespaces"] = "用空格分隔多个法术ID"
L["Text Options"] = "文本选项"

-------------------------------------------------
-- quick assist
-------------------------------------------------
L["Quick Assist"] = "快速协助"
L["Setup"] = "设置"
L["Style"] = "样式"
L["Name List"] = "名字列表"
L["Units Per Row"] = "每行单位数"
L["Max Rows"] = "最大行数"
L["Units Per Column"] = "每列单位数"
L["Max Columns"] = "最大列数"
L["Filter Auto Switch"] = "过滤自动切换"
L["Unit Filter"] = "单位过滤"
L["Role Filter"] = "按职责"
L["Class Filter"] = "按职业"
L["Spec Filter"] = "按专精"
L["Name Filter"] = "按名字"
L["toggle"] = "切换"
L["change the order"] = "调整顺序"
L["Buffs Tracker"] = "增益监控"
L["mine"] = "我的"
L["Offensives Tracker"] = "爆发监控"
L["Buffs"] = "增益"
L["Casts"] = "施法"
L["Reset Offensive Spells"] = "重置爆发法术"

-------------------------------------------------
-- quick cast
-------------------------------------------------
L["Quick Cast"] = "快捷施法"
L["Create several buttons for quick casting and buff monitoring"] = "创建几个快捷施法按钮，并具有简单的增益监控功能"
L["These settings are spec-specific"] = "这些设置是每个专精独立的"
L["Max Buttons"] = "按钮数量"
L["Spacing"] = "间距"
L["Rows"] = "行数"
L["Columns"] = "列数"
L["cast Outer spell"] = "施放外圈法术"
L["cast Inner spell"] = "施放内圈法术"
L["set unit"] = "设置单位"
L["clear unit"] = "清空单位"
L["move"] = "移动"
L["Outer Buff"] = "外圈增益"
L["Inner Buff"] = "内圈增益"
L["Glow Buffs"] = "增益发光"
L["Glow Casts"] = "施法发光"
L["Tip: right-click to delete"] = "提示：右键删除"
L["You can't do that while in combat."] = "你不可以在战斗中这么做。"

-------------------------------------------------
-- about
-------------------------------------------------
L["About"] = "关于"
L["Author"] = "作者"
L["Special Thanks"] = "特别感谢"
L["Supporters"] = "感谢小伙伴们"
L["Translators"] = "翻译"
L["Slash Commands"] = "斜杠命令"
L["Bug Report & Suggestion"] = "问题报告与建议"
L["Links"] = "链接"
L["Import & Export All Settings"] = "导入导出所有设置"
L["Cell settings will be overwritten!"] = "Cell 设置将被覆盖！"
L["Unselected settings will remain"] = "未选中项的配置将与现在保持一致"
L["Remember to backup your profile"] = "记得备份你的配置"
-- L["Autorun will be disabled for all code snippets"] = "将禁用所有代码片段的自动运行"
L["Include Nickname Settings"] = "包含昵称设置"
L["Include Character Settings"] = "包含角色设置"
L["Backups"] = "备份"
L["Create Backup"] = "创建备份"
L["Restore backup"] = "恢复备份"
L["Delete backup"] = "删除备份"
L["BACKUP_TIPS"] = "备份并不总是可靠，尤其当它们的年代过于久远时。推荐时常备份你的配置。当分享配置时，这些备份不包含在内。"
L["BACKUP_TIPS2"] = "怀旧服玩家请注意：备份不包含其他角色的点击施法与布局自动切换"

-------------------------------------------------
-- code snippets
-------------------------------------------------
L["Code Snippets"] = "代码片段"
L["SNIPPETS_TIPS"] = "[双击]改名，[Shift+左键]删除。所有已勾选的代码片段将会在 Cell 初始化阶段的最后自动执行（即 ADDON_LOADED 事件中）。"
L["Run"] = "执行"
L["unnamed"] = "未命名"
L["All snippets have been disabled, due to the version update"] = "由于版本更新，所有的代码片段已被禁用"

-------------------------------------------------
-- CHANGELOGS
-------------------------------------------------
L["Changelogs"] = "更新记录"
L["Click to view recent changelogs"] = "点击查看近期更新记录"
L["Click to view older changelogs"] = "点击查看远古更新记录"

-- <h1>About the M+ Afflicted Souls</h1>
-- <p>I've received some requests about showing Afflicted Souls on Cell. Simply put, due to the limitation of the plugin API, it is not possible. I can make them display on Cell, but these buttons will not be clickable, so there is no need. It is better to use WA.</p>
-- <br/>
-- <h1>关于受难之魂</h1>
-- <p>最近收到些“让Cell显示受难之魂”的请求。简单地说就是，由于插件API的限制，做不了。让Cell“显示”它们是可行的，但这些按钮是不可交互的，因此没有必要做，不如用WA。</p>
-- <br/>



--[[
r25-release
+ 为指示器预览添加透明度选项
+ 每个布局现在有独立定位
+ 可自定义框体增长方向
+ 添加了预览模式
* 自定义指示器现在检查法术ID而不再是法术名称
* 更新点击施法，现在支持键盘与多键鼠标
* 修复中央debuff的图标显示问题

r24-release
* 更新本地化翻译

r23-release
* 重命名指示器“目标标记”为“团队标记 (玩家)”
* 添加新指示器“团队标记 (目标)”

r22-release
* 优化 暂离/离线 计时器
* 更新指示器文件结构
* 将 目标标记 添加为指示器
* 添加 目标/鼠标指向高亮颜色的选项
* 修复滑动条文本框的显示问题
* 修复AoE治疗指示器不显示的问题
+ 为团队添加行列数的选项

r21-release
* 修复单位框体计时器
+ 更新繁中

r20-release
* 修复就位、倒数、标记的位置记忆功能
* 修复版本检查
* 修复当前布局文字高亮

r19-release
* 修复指示器预览按钮尺寸等没有刷新的问题
* 修复坦克主动减伤条的颜色
* 修复滑动条文本框回车后没反应的问题
+ 添加框体锁

r18-release
* 修复了版本检查
* 修复了宠物名字颜色(当名字颜色设置为职业颜色时)
* 更新了隐藏暴雪框体的相关功能
* 更新了框体缩放
+ 添加了布局自动切换
+ 为滑动条添加了文本框

r17-release
* 修复了宠物框体的位面图标
* 修复了点击施法的错误(出现在进入/离开随机副本、战场时，且所选天赋与当前天赋不一致时)

r16-release
* 修复了能量条的可见性(当能量高度为0时)

r15-release
* 修复宠物单位按钮的可见性
+ 添加了能量条高度的选项
+ 为驱散指示器添加了高亮框体的选项
+ 添加指示器类型: 文字、矩形、进度条、图标组
* 优化了指示器数据库

r14-release
+ 添加选项：“单人时显示”、“小队时显示”、“显示宠物”
* 修复了当更新到更新版本时数据库没有更新的问题
* 修复了单位按钮的着色问题
* 更改坦克主动减伤的颜色为职业颜色

r13-release
* 修复队伍排列
* 更新单位间距可选范围(0-7)
* 更新数据结构
+ 添加自定义颜色

r12-release
修复了在野外被施加debuff时报错的问题
更新点击施法内置法术列表至当前版本

r11-release
添加了横向队伍的支持，副本减益模块已经可以使用(减益列表以后更新)

r7-alpha
适配9.0。

r6-alpha
添加文字宽度选项，重写团队工具，修复状态文字与队长图标。

r5-alpha
基本完成团队工具，添加团队构成文字。

r4-alpha
添加减益过滤器，为增益指示器提供“仅显示自己施加的增益”选项。

r3-alpha
中文化基本完成，修复debuff刷新的bug
]]

-- fix from MiliUI: per-indicator cooldown animation style / icon ring colour
L["Cooldown Animation"] = "冷却动画"
L["Border Countdown"] = "边框倒数"
L["Clock Sweep"] = "时钟扫描"
L["Falling Shadow"] = "阴影下落"
L["By Aura Type"] = "按光环类型"

-- fix from MiliUI: 分享按鈕不再自己開聊天輸入框
L["Open the chat edit box first (press Enter), then click Share."] = "请先按 Enter 打开聊天输入框，再按分享。"

-- fix from MiliUI: 最大生命值降低
L["Max Health Reduction"] = "最大生命值降低"
L["Debuffs that lower maximum health, e.g. some dungeon trash."] = "压低最大生命值的减益效果，例如部分地下城小怪。"
L["The bar shortens by that share; the lost part takes this color."] = "血条会按比例缩短，少掉的那段画成这个颜色。"

-- fix from MiliUI: 除錯主控台
L["Debug Console"] = "调试控制台"
L["Select All"] = "全选"
L["Group"] = "群组"
L["Auras"] = "光环"
L["Comm"] = "通讯"
L["DEBUG_COMBAT_MARK"] = "战"
L["%d lines skipped (over the per-second limit)"] = "略过 %d 行（超过每秒上限）"
L["—— Above: log from before the last reload ——"] = "—— 以上是上次 reload 前的记录 ——"
L["toggle the debug console"] = "开关调试控制台"
L["aura display diagnostics (inspect, gate, test...)"] = "光环显示调试工具（inspect、gate、test…）"
L["show this command list"] = "显示这份命令列表"

-- fix from MiliUI: 光環倒數的時間格式
L["Duration Text Format"] = "持续时间文本格式"
L["Minutes (%s)"] = "分钟（%s）"
L["Minutes:Seconds (%s)"] = "分:秒（%s）"

-- fix from MiliUI: 永恆的名字显示姓氏
L["Show surnames in names"] = "名字显示姓氏"
L["Adds the surname after every name. Turn it off if names get cut short; players with a nickname still show only the nickname."] = "所有名字后面都会接上姓氏。名字被截断的话可以关掉；有昵称的人照样只显示昵称。"

-- fix from MiliUI: 套组后来加的功能里漏翻的
-- 爆发技指示器
L["Offensive Cooldowns"] = "爆发技 (攻击)"
L["Show major damage cooldowns, so you can see who is bursting."] = "显示主要的输出爆发技，让你看得出谁正在爆发。"
-- 鼠标施法提示
L["Show Keybind"] = "显示快捷键"
L["Keybind Position"] = "快捷键位置"
L["Duration Position"] = "倒计时位置"
L["Duration Threshold"] = "剩几秒显示"
L["Left Button"] = "左键"
L["Right Button"] = "右键"
L["Middle Button"] = "中键"
L["SHOW_KEYBIND_TIPS"] = "在每个图标上标出按键组合"
L["KEY_LABEL_TIPS"] = "鼠标键留空就画图标。只显示「法术」类型的绑定。"
L["Restore Defaults"] = "恢复默认"
L["RESTORE_DEFAULTS_CONFIRM"] = "把这个工具的设置全部改回套组默认？\n你自己填的键名与摆放位置会消失。"
-- 代码片段
L["Autorun will be disabled for all code snippets"] = "将停用所有代码片段的自动执行"
