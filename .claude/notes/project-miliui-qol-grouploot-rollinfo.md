---
name: project-miliui-qol-grouploot-rollinfo
description: QoL 骰裝彈窗加強資訊（Modules/GroupLoot_RollInfo.lua，2026-12-06）——只疊在暴雪原生 GroupLootFrame 上、不接管；為什麼不留住彈窗；飄字過濾照暴雪拾取歷史；定稿的視覺數字；待實機項目
metadata:
  node_type: memory
  type: project
  originSessionId: dc0f225d-47c6-43ff-ba44-690fd662a2c4
  modified: 2026-12-06T01:42:11.847Z
---

2026-12-06 從第三方 SanctuaryUI_GroupLoot（tmp/ 裡，Interface 16001）挑四樣功能搬進 QoL「戰利品」頁的「骰裝彈窗」小節：按鈕人數、滑過名單、倒數秒數、隊友擲骰飄字；加字型（暴雪＋LSM）與描邊五選一。四個開關獨立、沒有總開關、預設全開、描邊預設 OUTLINE。

**使用者定案：不介入視窗**（「降低風險」）。原生彈窗選完就收（CANCEL_LOOT_ROLL），不留住、不做替身。理由：
- 暴雪只有四個 GroupLootFrame，第五件起排隊（waitingRolls），留住會卡住後面的骰裝；
- 拔掉 CANCEL_LOOT_ROLL 就得自己收框 ⇒ 從插件執行 GroupLootContainer_RemoveFrame → `layoutParent:Layout()`，那是 UIParentBottomManagedFrameContainer，額外快捷鍵（ExtraAbilityContainer）也在裡面；
- 主天賦需求的 5 秒點數動畫由暴雪自己的 C_Timer 收框，攔不到。
⇒ 飄字只在還沒選的時候看得到（加上主天賦需求那 5 秒）。

**飄字過濾＝暴雪拾取歷史提示的規則**（LootHistory.lua:63-90：只列排第一那一類＋自己）。SanctuaryUI 本身沒有「有需求就不顯示貪婪」，誰選了就飛誰；我們改成照暴雪。自己不飛。拿掉了它的整張框左右震（kickCard）。

**定稿視覺**：人數＝描邊數字（B 款，無底、按鈕右下、14、0 藏）；秒數＝倒數條內置中（B 款、14、往上 1px）；飄字條底用 HUD 面板皮純色不用漸層。次要專精標記用暴雪 `LOOT_HISTORY_OFF_SPEC_FMT`，zhTW 官方詞是「次要專精」、zhCN「副专精」（不是副天賦）。

**實作要點**：子框不掛 OnShow／OnHide（會在 AddFrame／RemoveFrame 的同步 Show/Hide 裡跑、接著就是受管排版）⇒ 只用子框自己的 OnUpdate 每幀比對 rollID；四顆按鈕 HookScript OnEnter（跟 MiliUI_Skin LootRoll「按鈕 0 HookScript」的換皮契約不同，檔頭有寫）。rollID↔拾取歷史沒有 API，照 SanctuaryUI 打分（同 itemID、連結、startTime ≤10 秒、平手不配）。

**待實機**：偏移量與字級、比對法（startTime 單位、兩件同物品平手不畫）、首領戰中 C_LootHistory／rollID／GetLootRollTimeLeft 是否變秘密、戰鬥中骰完看額外快捷鍵有沒有被封、永恆版。點數若要等整件骰完才揭曉，飄字只會有名字（每人只飛一次）。

相關：[[project-miliui-qol]]、[[project-miliui-skin]]、[[wow-121-addon-code-in-secure-stack]]、[[feedback-zhtw-blizzard-terms]]
