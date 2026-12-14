local _, ns = ...
if GetLocale() ~= "zhCN" then return end
local L = ns.L

-- 共用层（MiliUIWidgets）
L["Apply"] = "应用"
L["Okay"] = "确定"
L["Cancel"] = "取消"
L["Can't change settings during combat"] = "战斗中无法调整设置"

-- 插件名称与页签
L["MiliUI Quest Tracker"] = "米利的任务追踪器"
L["Appearance"] = "外观"
L["Folding"] = "自动折叠"
L["Automation"] = "自动化"
L["About"] = "关于"

-- 标题栏
L["Objectives"] = "目标"
L["Auto turn-in"] = "自动交任务"
L["Auto accept"] = "自动接任务"
-- 标题栏挤不下时的短字
L["Turn in"] = "交任务"
L["Accept"] = "接任务"

-- 外观：文字
L["Text"] = "文字"
L["Font"] = "字体"
L["Use Blizzard's font"] = "沿用暴雪的字体"
L["Leave this on Blizzard's font to keep each line's original typeface and only change the sizes below."] = "选「沿用暴雪的字体」时只调整下面的大小，每一行原本的字体都保留——追踪器里的标题、目标、进度条数字本来就不是同一种字体。"
L["Outline"] = "描边"
L["None"] = "无"
L["Thick outline"] = "粗描边"
L["Monochrome outline"] = "单色描边"
L["Monochrome thick outline"] = "单色粗描边"
L["Section header size"] = "分区标题大小"
L["Quest title size"] = "任务标题大小"
L["Objective size"] = "目标文字大小"
L["Changing a size leaves Blizzard's cached row heights slightly off until the next quest update — the gaps close on their own. Forcing the tracker to re-lay out is the one thing this addon must never do."] = "改完大小之后，暴雪缓存的行高会暂时对不上（区块之间多一截空白），下一次任务更新就会自己修正。强制追踪器重新排版是这个插件唯一绝对不能做的事。"

-- 外观：颜色
L["Colours"] = "颜色"
L["Quest title"] = "任务标题"
L["Completed"] = "已完成"
L["Navigating"] = "导航中"
L["Objective text"] = "目标文字"
L["Objective progress"] = "目标进度"
L["Colour objectives by progress"] = "按进度为目标上色"
L["Objectives with a count such as 3/8 shade from red through yellow to green as they fill up, and switch to the Completed colour once done. Lines without a count keep the objective text colour. When off, completed objectives are shown in white."] = "带数量的目标（例如 3/8）会随进度由红转黄再转绿，完成后换成“已完成”的颜色。没有数量的行保持目标文字的颜色。关闭时已完成的目标显示为白色。"
L["Append a percentage to objectives"] = "在目标后面显示百分比"
L["Left off on lines where it would push the text onto another row."] = "目标文字太长、加了会多出一行的，就不加百分比。"
L["Section headers use your class colour"] = "分区标题使用职业色"
L["Section header colour"] = "分区标题颜色"

-- 外观：背景
L["Background"] = "背景"
L["Draw a background"] = "显示背景"
L["Background colour"] = "背景颜色"
L["Background opacity"] = "背景不透明度"
L["Hairline dividers"] = "1 像素分隔线"

-- 外观：音效
L["Sounds"] = "音效"
L["Quest completed"] = "任务完成"
L["Listen"] = "试听"
L["Orc peon: \"Work complete!\""] = "兽人苦工：“工作完成！”"
L["Plays once when a quest in your log becomes ready to turn in. The game's own voice lines come first; sounds other addons register through LibSharedMedia follow."] = "任务日志里有任务变成可以交的那一刻响一声。前面是游戏内置的语音，后面是其他插件通过 LibSharedMedia 注册的音效。"

-- 外观：追踪器
L["Tracker"] = "追踪器"
L["Strip Blizzard's decorations"] = "移除暴雪的装饰"
L["Removes the parchment, ribbons and glows behind the tracker so the flat background reads cleanly."] = "把追踪器后面的羊皮纸、饰带与光晕去掉，纯色背景才看得干净。"
L["Quest type icons"] = "任务类型图标"
L["Marks campaign, legendary, important and recurring quests in the top-right corner of each block. This takes over the spot Blizzard's map pin button uses, so that button is hidden while this is on."] = "在每个区块右上角标出战役／传说／重要／重复任务。这个位置原本是暴雪的地图定位按钮，开启时那颗会被隐藏。"
L["Hide Blizzard's \"All Objectives\" header"] = "隐藏暴雪的「所有目标」标题"
L["Click a section header to collapse it"] = "点击分区标题即可收起该区"
L["Widens the hit area of Blizzard's own +/- button across the whole header row. The click still runs Blizzard's code, not ours."] = "把暴雪原本那颗 +/- 按钮的点击范围撑到整条标题。点下去执行的仍然是暴雪自己的代码，不是我们的。"

-- 外观：标题栏
L["MiliUI title bar"] = "米利的标题栏"
L["Show the title bar"] = "显示标题栏"
L["Show the number of tracked items"] = "显示追踪中的项目数"
L["Click the title bar to fold the list"] = "点击标题栏折叠整份列表"

-- 自动折叠
L["Fold the list automatically"] = "自动折叠列表"
L["These only fold the list while the situation lasts — it comes back on its own afterwards. Folding it yourself from the title bar is remembered across reloads instead."] = "这些只在该情境持续时把列表折起来，离开就自己展开。从标题栏手动折起来的则会存档，重载之后还在。"
L["During raid boss fights"] = "团队副本首领战中"
L["Anywhere inside a raid"] = "整趟团队副本"
L["Inside dungeons"] = "地下城中"
L["Inside delves"] = "地下堡中"
L["In arenas"] = "竞技场中"
L["In battlegrounds"] = "战场中"
L["Whenever you are in combat"] = "只要在战斗中"
L["During a Mythic+ run"] = "史诗钥石中"
L["While controlling a vehicle"] = "驾驶载具时"
L["Only vehicles that replace your action bar count — sitting on someone's passenger seat does not."] = "只算会换掉动作条的载具 —— 坐在别人的乘客座上不算。"
L["While folded"] = "折叠期间"
L["Keep event progress"] = "保留事件进度"
L["Dungeon bosses, delves and outdoor events stay right where Blizzard draws them instead of folding with the list — only quests, campaigns, achievements and the like fold away. During a Mythic+ run with the timer panel on, the whole list still folds."] = "地下城首领、地下堡、野外事件的进度那一段不跟着折，照暴雪原本的样子留在原位；折起来的只有任务、战役、成就这些。史诗钥石中有计时面板时照样整份折起来。"
L["Clicking the title bar during an automatic fold only peeks: opening it and folding it again are never saved. Once the situation ends the list goes back to how you had it, and the next time it starts the list folds again."] = "自动折叠期间点标题栏只算「偷看」：打开、再折起来都不会存档。离开该情境后列表回到原本的样子，下一次条件成立时会再折起来。"
L["One limitation worth knowing: if Edit Mode has the tracker anchored to an action bar, the game marks it protected and refuses to let addons re-parent it mid-combat. It still fades out, but a fold that landed before the fight cannot be opened again until combat ends."] = "有一个限制要先知道：如果你在编辑模式里把追踪器锚在动作条上，游戏会把它标记为受保护框体，战斗中不允许插件更换它的父框体。淡出照样有效，但如果是在开打之前就已经折起来的，要等脱离战斗才展得开。"

-- 自动化
L["Another addon is doing this too"] = "有别的插件也在做这件事"
L["When you logged in, Leatrix Plus had its own quest automation switched on, so the matching switches below stand aside and leave those quests to it. Two addons answering the same NPC means duplicate calls and the odd stray error. To use the ones here instead, turn Leatrix Plus's \"Automate quests\" off and reload."] = "登录时检测到 Leatrix Plus 自己的任务自动化是开着的，所以下面对应的开关会让路，那些任务交给它处理。两个插件同时回应同一个 NPC 会重复调用，偶尔会弹出没头没尾的错误信息。想改用这里的，请把 Leatrix Plus 的“自动任务”关掉再重新加载界面。"
L["Turning quests in"] = "交任务"
L["Turn quests in automatically"] = "自动交任务"
L["Picks the finished quest out of the dialogue, presses Continue, and takes the reward. Quests that let you choose between rewards are always left for you."] = "从对话里挑出已完成的任务、按「继续」、领走奖励。有多个奖励可以挑的任务一律留给你自己选。"
L["Never hand over gold, currency or reagents"] = "不自动交出金币、货币或材料"
L["Some quests take money or materials when you hand them in. That cannot be undone, so those are always left for you to confirm."] = "有些任务交出去的当下会收金币或材料，而且收了就拿不回来，所以这类一律留给你自己确认。"
L["Picking quests up"] = "接任务"
L["Accept quests automatically"] = "自动接任务"
L["Skip when the NPC offers several quests"] = "NPC 有多个任务时不自动挑"
L["With several quests on offer there is no right guess, so nothing is picked and the list stays open."] = "有好几个任务可接时没有「猜对」这回事，所以一个都不挑，列表留着让你自己点。"
L["Both"] = "两者共用"
L["Hold Shift to pause"] = "按住 Shift 暂停自动化"
L["Dialogue windows with a coloured or bracketed option — skip-ahead prompts, faction choices — are always left alone."] = "对话里出现带颜色或尖括号的选项时（跳过剧情、阵营选择这类）一律不动作。"
L["Switches on the title bar"] = "标题栏上的开关"
L["Show the auto turn-in switch"] = "显示自动交任务开关"
L["Show the auto accept switch"] = "显示自动接任务开关"
L["Leatrix Plus is automating quests, so the quest automation here is standing aside. Turn its \"Automate quests\" off and reload to use this one."] = "Leatrix Plus 正在自动处理任务，这里的任务自动化先让路。想改用这里的，请把它的“自动任务”关掉再重新加载界面。"

-- 关于
L["Blizzard still draws the tracker. This addon restyles it, puts a MiliUI title bar on top of it, and decides when to fold it away."] = "追踪器仍然由暴雪绘制。这个插件负责换它的外观、在上面加一条米利的标题栏，以及决定什么时候把它折起来。"
L["Nothing here reads or changes your quests — the list you see is the game's own."] = "这里不读也不改你的任务数据，你看到的列表就是游戏自己那份。"
L["Author: Mili (MiliUI package)"] = "作者：Mili（米利UI套组）"
L["Restore defaults"] = "还原默认值"
L["Restore every setting to its default?"] = "把所有设置还原成默认值？"
L["Restored the default settings."] = "已还原成默认值。"
L["No errors recorded"] = "没有记录到报错"

-- 暴雪设置入口
L["Use /mquest to open options"] = "输入 /mquest 打开设置"
L["Version: %s"] = "版本：%s"
L["Open options"] = "打开设置"

-- 需要重载才生效的提示
L["Blizzard's decorations only come back after a UI reload."] = "暴雪的装饰要重新载入界面才会回来。现在重载吗？"

-- 右键菜单
L["Fold the list"] = "折叠列表"
L["Unfold the list"] = "展开列表"

-- 位置与搬家遮罩
L["Drag to move"] = "拖动移动"
L["Right-click: hand the position back to Edit Mode"] = "右键：把位置交还给编辑模式"
L["Hand the position back to Edit Mode"] = "把位置交还给编辑模式"
L["Hand back to Edit Mode"] = "交还给编辑模式"
L["Position"] = "位置"
L["Open this window and a coloured overlay appears on the tracker: drag it to move, right-click to hand the position back to Edit Mode."] = "打开这个窗口时，追踪器上会盖一层职业色遮罩：左键拖动移动，右键把位置交还给编辑模式。"
L["Edit Mode owns the tracker's position until you drag it once. After that this addon keeps putting it back where you left it, including after Edit Mode applies a layout."] = "追踪器的位置本来是编辑模式在管的。你用遮罩拖过一次之后就改由这个插件接管——包含编辑模式套用布局之后，它都会把追踪器贴回你放的地方。"
L["\"Navigating\" is the quest the map arrow points at — only one at a time, and it moves to whatever you accept next."] = "「导航中」是地图箭头指向的那一条，同时只会有一条，接新任务会自动切过去。"

-- 追蹤指令
L["Quest automation trace ON — reproduce the problem, then paste the lines here."] = "任务自动化追踪：已开启。重现一次问题，然后把打印出来的行贴给我。"
L["Quest automation trace off."] = "任务自动化追踪：已关闭。"
L["Commands: |cffffd200/mquest|r opens the options, |cffffd200/mquest fold|r folds or unfolds the list, |cffffd200/mquest trace|r logs the quest automation, |cffffd200/mquest reset|r restores the defaults, |cffffd200/mquest debug|r opens the diagnostic report"] = "命令：|cffffd200/mquest|r 打开设置，|cffffd200/mquest fold|r 折叠或展开列表，|cffffd200/mquest trace|r 追踪任务自动化，|cffffd200/mquest reset|r 还原默认值，|cffffd200/mquest debug|r 打开诊断报告"

-- 診斷用的延遲調整
L["Wait before accepting set to %.2fs."] = "接受任务前的等待改成 %.2f 秒。"
L["Usage: /mquest delay <seconds 0-10>"] = "用法：/mquest delay <秒数 0-10>"


-- 延時接任務的 NPC 名單（指令）
L["Cleared the delayed-accept NPC list."] = "已清空延时接任务的 NPC 列表。"
L["NPCs whose quests wait %.2fs before accepting: %s"] = "给的任务会先等 %.2f 秒再接的 NPC：%s"

-- 延時接任務的 NPC 名單（設定頁）
L["Quest givers that need a moment"] = "需要稍等一下的任务 NPC"
L["A few quests — weekly ones especially — refuse to be accepted the instant their window opens: the window flashes and nothing happens. Quests are accepted immediately by default; the ones offered by the NPCs listed below get a short wait first."] = "少数任务（尤其是周常）在窗口一跳出来的瞬间接不上：窗口闪一下就关，什么也没发生。默认一律秒接；只有下面列表里的 NPC 给的任务会先等一下再接。"
L["The list is shared by every character on the account. New built-in entries arrive with updates; the ones you remove stay removed."] = "这张列表是整个账号共用的。内置的 NPC 会随更新补上；你移除过的不会再被加回来。"
L["Wait first"] = "先等多久"
L["Seconds, and only for the NPCs listed below — everything else is still accepted the moment it appears. If a quest from a listed NPC fails even after waiting, this goes up by 0.1 on its own."] = "单位是秒，而且只套用在下面列表里的 NPC——其余任务仍然是一跳出来就接。列表里的 NPC 给的任务如果等了还是没接到，这个值会自己加 0.1。"
L["NPC list"] = "NPC 列表"
L["Edit"] = "编辑"
L["Add current target"] = "加入当前目标"
L["Add by ID"] = "输入 ID 添加"
L["Add an NPC"] = "添加 NPC"
L["Edit the NPC"] = "编辑 NPC"
L["NPC ID"] = "NPC ID"
L["The number in the NPC's Wowhead address (npc=12345)."] = "Wowhead 上该 NPC 网址里的数字（npc=12345）。"
L["Name (optional)"] = "名称（选填）"
L["That is not a valid NPC ID."] = "这不是有效的 NPC ID。"
L["Target the quest giver first."] = "请先把任务 NPC 设为目标。"
L["%s (%d) is already on the list."] = "%s（%d）已经在列表里了。"
L["Added %s (%d) to the list."] = "已把 %s（%d）加入列表。"
L["Remove"] = "移除"
L["Clear the list"] = "清空列表"
L["Remove every NPC from the list? Built-in entries will not come back on their own."] = "把列表里的 NPC 全部移除？内置的 NPC 也不会自己再加回来。"
L["Nothing yet — every quest is accepted instantly."] = "目前是空的——所有任务都是秒接。"

-- 接失败时的提示

-- 傳奇鑰石面板（Modules/MythicPlus.lua、Options/Tab_MythicPlus.lua）
L["Mythic+"] = "史诗钥石"
L["Mythic+ timer"] = "史诗钥石计时"
L["While a keystone is running the list folds away and this panel takes its place under the title bar: timer with +2/+3 splits, key level and affixes, deaths, bosses with kill times, and the enemy forces bar. It needs \"During a Mythic+ run\" on the Folding tab to be on."] = "钥石进行中列表会折起来，这块面板接在标题栏底下取代它：计时（含 +2／+3 分段）、钥石等级与词缀、死亡数、首领与击杀时间、敌军条。需要“自动折叠”分页的“史诗钥石中”开着。"
L["Show the panel"] = "显示面板"
L["Enemy forces in unit tooltips"] = "单位提示显示敌军数"
L["Insert keystone"] = "自动放入钥石"
L["Put your keystone in the slot as soon as the keystone window opens."] = "打开钥石窗口时，自动把背包里的钥石放进去。"
L["Text alignment"] = "文字对齐"
L["Right"] = "靠右"
L["Left"] = "靠左"
L["Pick Left when the tracker sits on the left side of the screen. The three timer bars keep their order: they run left to right with time."] = "追踪器放在屏幕左侧时选靠左。三段计时条的顺序不变：它们是时间轴，一律从左往右走。"
L["Sizes"] = "尺寸"
L["Timer size"] = "计时字号"
L["Key level size"] = "钥石等级字号"
L["Text size"] = "文字字号"
L["Boss list size"] = "首领列表字号"
L["Bar height"] = "条的高度"
L["Font and outline follow the Appearance tab."] = "字体与描边跟着“外观”分页走。"
L["Colors"] = "颜色"
L["Timer bars"] = "计时条"
L["Enemy forces bar"] = "敌军条"
L["%d deaths"] = "%d 次死亡"
L["Deaths"] = "死亡"
L["%d unnamed"] = "另有 %d 次认不出是谁"
L["Enemy forces"] = "敌军"

-- /mquest debug 的诊断报告
L["Diagnostic report"] = "诊断报告"
L["Select all"] = "全选"
L["Select all, copy (Ctrl+C), and paste the whole thing to the author."] = "全选、复制（Ctrl+C），把整段贴给作者。"
L["Diagnostic report is open — copy the whole window and paste it to the author."] = "诊断报告已打开，把窗口里的内容整段复制贴给作者。"
L["Verdict A: the game API reports no scenario (IsInScenario=false, GetScenarioInfo=nil, %d tracker widgets shown); last scenario event %s. If you are not in the event this is expected — run /mquest debug again while the problem is on screen. If you are in the event, the client was never told: try /reload — if that fixes it the problem is Lua-side (tell us), if only a full re-login does it is a client/server sync problem (tell Blizzard)."] = "判定 A：游戏 API 说不在场景里（IsInScenario=false、GetScenarioInfo=nil、追踪器 widget 显示中 %d 个）；上一次收到场景事件是 %s。人不在事件里的话这是正常的 —— 请在症状出现的当下再打一次 /mquest debug。人在事件里的话，就是客户端从头到尾没被通知：先试一次 /reload —— /reload 就好表示问题在 Lua 端（回报给我们），非得重新登录才好表示是客户端与服务器的同步问题（回报给暴雪）。"
L["Verdict B: the scenario module never received an Update — the tracker's dispatch loop is broken. Look at the taint list and errors."] = "判定 B：场景模块从头到尾没收到 Update，追踪器的派发循环坏了。看报告里的 taint 列表与报错。"
L["Verdict B: the API has scenario data but Blizzard's scenario module is not displayed (state=%s, hasContents=%s). Look at the taint list and errors — re-login clearing it fits taint."] = "判定 B：API 有场景数据，但暴雪的场景模块没有显示（state=%s，hasContents=%s）。看报告里的 taint 列表与报错；重新登录就好正是 taint 的指纹。"
L["Verdict B: the game reports %d objective-tracker widget(s) shown, but Blizzard's UIWidget module is empty (state=%s, hasContents=%s). Look at the taint list and errors — re-login clearing it fits taint."] = "判定 B：游戏说追踪器的 widget 有 %d 个显示中，但暴雪的 UIWidget 模块是空的（state=%s，hasContents=%s）。看报告里的 taint 列表与报错；重新登录就好正是 taint 的指纹。"
L["Verdict C: the scenario module rendered but the tracker is hidden by this addon (folded / alpha / parent). This is our bug."] = "判定 C：场景模块有画出来，但追踪器被这个插件藏起来了（折叠／alpha／父层）。这是我们的 bug。"
L["Verdict C: the tracker rendered but sits off-screen. This is our position override."] = "判定 C：追踪器有画出来，但位置在屏幕外。这是我们的位置接管出了问题。"
L["Verdict D: nothing fits — %s tried to lay out but no block fit in the tracker's height (%s), so Blizzard's tracker hid itself. No error is raised on this path. The height is computed from the parent frame — see \"OTF height inputs\" in the report."] = "判定 D：排不进去——%s 试过排版，但追踪器的高度（%s）连一个区块都放不下，所以暴雪的追踪器把自己整个藏起来了。这条路不会报错。高度是从父层框算出来的，请看报告里的“OTF height inputs”那一行。"
L["Verdict: API, module and tracker all agree it is visible. If the screen still looks wrong, take a screenshot."] = "判定：API、模块、追踪器三方都说看得见。画面还是不对的话请截图。"
