local _, ns = ...
if GetLocale() ~= "zhCN" then return end
local L = ns.L

-- 共用层（MiliUIWidgets）
L["Apply"] = "应用"
L["Okay"] = "确定"
L["Cancel"] = "取消"
L["Can't change settings during combat"] = "战斗中无法调整设置"
L["Drag to move"] = "拖动移动"

-- 插件名称与标签页
L["MiliUI Minimap"] = "米利的小地图"
L["Minimap"] = "小地图"
L["Social bar"] = "社交栏"
L["About"] = "关于"

L["Skin the minimap"] = "美化小地图"
L["Turning this off hands the minimap back to the game. Switching it takes effect after reloading the UI."] =
    "关掉之后小地图交还给游戏原本的样子，切换后要重新载入界面才会生效。"
L["This takes effect after reloading the UI. Reload now?"] = "要重新载入界面才会生效，现在重新载入吗？"

-- 形状与尺寸
L["Shape and size"] = "形状与尺寸"
L["Shape"] = "形状"
L["Square"] = "方形"
L["Circle"] = "圆形"
L["Map size"] = "地图尺寸"
L["Scale"] = "整体缩放"
L["Lock in place"] = "锁定位置"
L["Position is set by dragging: enter Edit Mode, or uncheck \"Lock in place\" below (opening this window unlocks it for you), then drag the map. Right-click the drag overlay to send it back to the top-right corner."] =
    "位置用拖动的：进入编辑模式，或把下面的“锁定位置”取消勾选（开着这个窗口时本来就是解锁的），然后拖动地图。在拖动遮罩上按右键可以把它送回右上角。"

-- 外观
L["Appearance"] = "外观"
L["Background opacity"] = "底色不透明度"
L["Border uses your class colour"] = "边框用职业色"
L["Border colour"] = "边框颜色"
L["Border opacity"] = "边框不透明度"
L["The 1px class-coloured border is the MiliUI house style — the same look as the damage meter windows. Turn the class colour off to pick a fixed colour instead."] =
    "1px 职业色边框是套组统一的视觉语言，跟伤害统计窗口是同一套。关掉职业色就可以自己指定一个固定颜色。"

-- 文字
L["Text"] = "文字"
L["Font"] = "字体"
L["Default (localized)"] = "默认（本地化）"
L["Outline"] = "描边"
L["None"] = "无"
L["Thick outline"] = "粗描边"
L["Monochrome outline"] = "单色描边"
L["Monochrome thick outline"] = "单色粗描边"
L["Font size"] = "字号"

-- 地图上的元素
L["Elements on the map"] = "地图上的元素"
L["Zone name"] = "区域名称"
L["Coordinates"] = "坐标"
L["Clock"] = "时钟"
L["Always"] = "始终显示"
L["Mouseover"] = "鼠标滑过时"
L["Never"] = "不显示"
L["\"Mouseover\" elements appear while the cursor is anywhere over the map, including the strips themselves."] =
    "“鼠标滑过时”的判定范围是整张方形地图，包含上下那两条信息带本身。"

-- 副本难度文字（Map/Difficulty.lua）
L["Show instance difficulty as text"] = "副本难度改用文字显示"
L["Replaces Blizzard's difficulty flag with a short label in the bottom-left corner, such as \"Heroic 5-man\", \"M+12\" or \"Delve 8\"."] =
    "把暴雪的难度旗子换成左下角的一小段文字，例如“英雄 5人”“M+12”“地下堡 8”。"
L["Normal"] = "普通"
L["Heroic"] = "英雄"
L["Mythic"] = "史诗"
L["Raid Finder"] = "随机"
L["Timewalking"] = "时空漫游"
L["Scenario"] = "场景"
L["Heroic scenario"] = "英雄场景"
L["Mythic scenario"] = "史诗场景"
L["Follower"] = "追随者"
L["Story"] = "剧情"
L["Battleground"] = "战场"
L["Arena"] = "竞技场"
L["M+"] = "M+"
L["M+%d"] = "M+%d"
L["Delve"] = "地下堡"
L["Delve %d"] = "地下堡 %d"
L["%s %d-man"] = "%s %d人"

-- 暴雪的东西
L["Blizzard's own bits"] = "暴雪原本的东西"
L["Hide the border art and compass"] = "隐藏外框浮雕与指北针"
L["Hide the zoom buttons"] = "隐藏缩放按钮"
L["Zoom with the mouse wheel"] = "用滚轮缩放"
L["A square map's corners fall outside the game's own round click area, so the wheel there would zoom the camera instead. This addon covers the full square, which is also what makes mouseover elements work when you enter from a corner."] =
    "方形地图的四个角落不在游戏原本的圆形鼠标判定区里，滚轮在那里会变成缩放摄像机。这个插件盖了一层覆盖整个方形的鼠标层，顺带让“从角落进入地图”也能触发鼠标滑过时的元素。"
L["Hide the tracking button"] = "隐藏追踪按钮"
L["Hide the mail / crafting order icons"] = "隐藏邮件／制作订单图标"
L["Hide the calendar button"] = "隐藏日历按钮"
L["The buttons that stay are moved into the map's corners rather than redrawn, so they keep their normal click behaviour. Third-party addon buttons are not touched — use MBB or a similar button bag for those."] =
    "留下来的按钮是被搬到地图的四个角落，不是重画一套，所以点击行为完全照旧。第三方插件的按钮不在这里管——那个交给 MBB 之类的按钮收纳插件。"

-- 重置
L["Reset"] = "重置"
L["All settings"] = "全部设置"
L["Restore defaults"] = "还原默认值"
L["Restore every MiliUI Minimap setting to its default?"] = "把米利的小地图所有设置还原成默认值？"

-- 社交栏
L["Show the social bar"] = "显示社交栏"
L["A single strip under the map, split in two. Left-click a half to open that panel, right-click for a whisper / invite menu, hover for the full list."] =
    "地图下方一条横条，切成左右两半。左键开对应的面板，右键开密语／邀请菜单，鼠标滑过去看完整名单。"
L["Contents"] = "内容"
L["Left half"] = "左半边"
L["Right half"] = "右半边"
L["Guild"] = "公会"
L["Friends"] = "好友"
L["Nothing"] = "不显示"
L["Stick to the bottom of the map"] = "贴在地图下沿"
L["Unstick it to place the bar somewhere else; it keeps the map's width."] = "取消贴齐就可以把社交栏放到别的地方，宽度仍然跟着地图走。"
L["Position"] = "位置"
L["X"] = "X"
L["Y"] = "Y"
L["Height"] = "高度"
L["Gap below the map"] = "与地图的间距"
L["Numbers use your class colour"] = "数字用职业色"
L["Labels stay white either way. Colour carries \"what this is\"; the number is the part that changes, so it gets the accent."] =
    "标签两种情况下都是白字。颜色负责“这是什么”，会变动的是数字，所以强调色给数字。"

-- 提示
L["Name list"] = "名单"
L["Show each player's zone"] = "显示每个人所在的区域"
L["People in your current zone are marked green."] = "跟你在同一个区域的人会标成绿色。"
L["Maximum rows"] = "最多列出几条"
L["The list is read when you open it; nothing is tracked in the background."] = "名单在打开的时候才读取，后台不做事。"
L["No Guild"] = "无公会"
L["Nobody else online."] = "目前没有其他人在线。"
L["Favorites"] = "我的收藏"
L["...and %d more"] = "……还有 %d 人"
L["Mobile"] = "手机"
L["Whisper"] = "密语"
L["Invite"] = "邀请"
L["Click a name: whisper"] = "点人名：密语"
L["Click beside a name or right-click: invite / details"] = "点人名旁边或右键：邀请／详情"
L["Details"] = "详情"
L["BattleTag"] = "战网昵称"
L["Character"] = "角色"
L["Level"] = "等级"
L["Class"] = "职业"
L["Rank"] = "会阶"
L["Zone"] = "区域"
L["Activity"] = "动态"
L["Status"] = "状态"
L["Note"] = "备注"
L["Officer note"] = "官员备注"
L["Left-click: whisper / invite"] = "左键：密语／邀请"
L["Right-click: guild roster"] = "右键：公会名册"
L["Right-click: friends list"] = "右键：好友列表"
L["Guild roster"] = "公会名册"
L["Friends list"] = "好友列表"

-- 命令回复
L["Minimap locked."] = "小地图已锁定。"
L["Minimap unlocked — drag it, right-click to send it back to the corner."] = "小地图已解锁——直接拖动，按右键送回角落。"
L["Settings restored to defaults."] = "设置已还原成默认值。"
L["No errors recorded."] = "没有记录到错误。"

-- 暴雪选项入口
L["Use /mmap to open options"] = "输入 /mmap 打开设置"
L["Version: %s"] = "版本：%s"
L["Open options"] = "打开设置"

-- 关于
L["A square minimap in the MiliUI house style, plus one strip of who is online."] =
    "套组风格的方形小地图，外加一条“谁在线上”的社交栏。"
L["Black translucent panel, 1px border in your class colour, white text, square corners — the same look as the damage meter windows and the unit frames."] =
    "黑色半透明底、1px 职业色边框、白字、直角——跟伤害统计窗口与单位框体是同一套视觉语言。"
L["The social bar reads nothing in the background: the guild and friend lists are only walked while the tooltip is actually open."] =
    "社交栏在后台完全不做事：公会与好友名单只有在提示真的打开的那几秒才会被走过一遍。"
L["Commands: |cffffd200/mmap|r opens the options, |cffffd200/mmap lock|r and |cffffd200/mmap unlock|r toggle dragging, |cffffd200/mmap reset|r restores defaults, |cffffd200/mmap debug|r reports recent errors"] =
    "命令：|cffffd200/mmap|r 打开设置，|cffffd200/mmap lock|r 与 |cffffd200/mmap unlock|r 切换拖动，|cffffd200/mmap reset|r 还原默认值，|cffffd200/mmap debug|r 打印最近的错误"
L["Author: Mili (MiliUI package)"] = "作者：Mili（米利UI套组）"

-- 插件按钮收纳
L["Addon buttons"] = "插件按钮"
L["Collect addon buttons"] = "收纳插件按钮"
L["Third-party minimap buttons are moved into a bag that opens from the grid button above the map. Turning this off only hides the bag — buttons already collected stay collected until you /reload."] =
    "第三方插件的小地图按钮会被搬进一个收纳袋，从地图上方那颗九宫格钮打开。关掉这个选项只是把收纳袋藏起来，已经收进来的按钮要 /reload 才会回到地图上。"
L["Button size"] = "按钮大小"
L["Spacing"] = "间距"
L["Columns in the bag"] = "收纳袋每行几颗"
-- 整理插件按钮（2026-12-14：拖曳排序／固定、设置页两区＋方位图）
L["Organize addon buttons"] = "整理插件按钮"
L["Shown by the map"] = "固定显示"
L["In the bag"] = "收在收纳袋"
L["Click to put it back in the bag"] = "点一下收回袋子"
L["Click to keep it shown"] = "点一下改成固定显示"
L["Nothing is shown yet. Click a button below and it stays by the map."] = "还没有固定显示的按钮。点下面任何一颗，它就会一直显示在地图旁。"
L["Every button is shown by the map."] = "全部都固定显示了。"
L["Click a side of the map: the buttons you keep shown line up there."] = "点地图的哪一边，固定的按钮就排在那一边。"
L["While the bag is open, drag an icon to reorder it, or drag it onto the strip by the map to keep it shown."] = "收纳袋开着时，按住图标拖曳可以排顺序；拖到地图旁那一条就固定显示。"
L["Restore A–Z order"] = "恢复字母顺序"
L["Bag appearance"] = "收纳袋外观"
L["Drag an icon to reorder it, or onto the strip by the map to keep it shown"] = "按住图标拖曳：排顺序，或拖到地图旁固定显示"
L["Drag here to keep it shown"] = "拖到这里：固定显示"
L["Drag here to put it back"] = "拖回这里就收进袋子"
L["Pinned buttons sit in a single row that is always visible. \"Top\" continues the row from the bag button, so they read as one strip. The row deliberately does not wrap — if it runs past the map's edge, you have pinned too many."] =
    "钉住的按钮会排成永远看得见的一排。选“上方”会接在收纳袋按钮右边，连成同一条。这排刻意不折行——超出地图边界就是在告诉你钉太多了。"
L["No addon buttons found yet. Addons that load on demand only register theirs once you open them."] =
    "目前还没收到任何插件按钮。需要时才加载的插件，要开过一次才会注册自己的图标。"
L["%d in the bag, %d pinned"] = "收纳袋 %d 颗，钉住 %d 颗"
L["Left-click: open the bag"] = "左键：打开收纳袋"
L["Right-click: settings"] = "右键：设置"
L["MiliUI settings"] = "米利UI设置"
L["Minimap settings"] = "小地图设置"
L["Other version"] = "其他版本"
L["Show Blizzard's addon compartment"] = "显示暴雪的“插件”按钮"
L["Blizzard's own addon list button. Off by default: it is a text label sitting next to a skinned map, and what it does overlaps with the button bag above."] =
    "暴雪自己的插件列表按钮。默认关闭——它是一块写着“插件”的文字招牌，贴在美化过的地图旁边很突兀，而且做的事跟上面的收纳袋重叠。"
L["Drag the bottom-left corner to resize"] = "拉左下角调整大小"
L["The map canvas has to stay square: the terrain projection and the player arrow both depend on it, so a rectangle would need a fixed-aspect crop mask. Drag the corner for size, or use Scale above to shrink everything including the text."] =
    "地图画布必须是正方形——地形投影与玩家箭头都吃这个前提，长方形得另外做一张固定比例的裁切遮罩。要改大小拉角落，要连文字一起缩放用上面的“整体缩放”。"

-- 社交栏三格
L["Slot 1"] = "第一格"
L["Slot 2"] = "第二格"
L["Slot 3"] = "第三格"
L["A single strip under the map, split into three slots. Left-click a slot to open that panel, right-click for a whisper / invite menu, hover for the full list."] =
    "地图下方一条横条，切成三格。左键开对应的面板，右键开密语／邀请菜单，鼠标滑过去看完整名单。"
L["The addon-button slot is a fixed square; the others split whatever width is left evenly. A slot set to \"Nothing\" takes up no space at all, so the rest fill the bar."] =
    "“插件按钮”那格是固定宽的正方形，其余的平分剩下的宽度。选“不显示”的格子完全不占位置，剩下的会自动填满整条。"
L["If no slot shows the addon buttons, the bag has no way to open — /mmap bag still works."] =
    "三格都没放“插件按钮”的话，收纳袋就没有入口了——这时候还可以用 /mmap bag 打开。"
L["Commands: |cffffd200/mmap|r opens the options, |cffffd200/mmap bag|r opens the addon-button bag, |cffffd200/mmap lock|r and |cffffd200/mmap unlock|r toggle dragging, |cffffd200/mmap reset|r restores defaults, |cffffd200/mmap debug|r reports recent errors"] =
    "命令：|cffffd200/mmap|r 打开设置，|cffffd200/mmap bag|r 打开插件按钮收纳袋，|cffffd200/mmap lock|r 与 |cffffd200/mmap unlock|r 切换拖动，|cffffd200/mmap reset|r 还原默认值，|cffffd200/mmap debug|r 打印最近的错误"
L["Drag to resize"] = "拉这里调整大小"
L["Bag icon uses your class colour"] = "收纳袋图标用职业色"
L["Third-party minimap buttons are moved into a bag that opens from the grid slot in the social bar. Turning this off only hides the bag — buttons already collected stay collected until you /reload."] =
    "第三方插件的小地图按钮会被搬进一个收纳袋，从社交栏那格九宫格打开。关掉这个选项只是把收纳袋藏起来，已经收进来的按钮要 /reload 才会回到地图上。"
L["A single strip under the map, split into three slots. Left-click a slot for its whisper / invite menu, right-click to open the full panel, hover for the list."] =
    "地图下方一条横条，切成三格。左键开该格的密语／邀请菜单，右键开完整面板，鼠标滑过去看名单。"
L["A single strip under the map, split into three slots. Click a slot to open its list or the addon-button bag, right-click for settings. In a list, click a name to whisper, or click beside it to invite or see details; the button at the bottom opens the full panel."] =
    "地图下方一条横条，切成三格。点一下打开名单或插件按钮收纳袋，右键开设置菜单。名单里点人名密语，点人名旁边可以邀请或看详情；最底下的按钮开完整面板。"
