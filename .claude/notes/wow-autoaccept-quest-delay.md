---
name: wow-autoaccept-quest-delay
description: 自動接任務要延後約 0.5 秒才按，立刻接會被伺服器丟掉；含七輪實測打掉的六個假設；實作形狀（2026-12-04 改版）＝認 NPC 不認任務：slowNPCs 名單上的 NPC 先等共用秒數、其餘秒接；內建名單＋dismissedNPCs；**共用秒數只在「等過還失敗」才加**、questID 讀不到時不查勤
metadata: 
  node_type: memory
  type: reference
  originSessionId: 115994b3-d41f-4e67-b636-6c325885e05b
  modified: 2026-10-14T00:00:00.000Z
---

**在 `QUEST_DETAIL` 裡直接呼叫 `AcceptQuest()` 會失敗**，而且失敗得很難認：
不報錯、伺服器不送任何訊息、任務視窗閃一下就關、任務沒進日誌。

**延後約 0.5 秒再按就穩定。**（2026-08-30 實測：0 / 0.25 秒失敗，0.5 / 1 / 3 秒成功。）

## 病徵

同一條任務**第一次必定失敗、第二次必定成功**；放棄之後重演；手動點永遠第一次就成功（人手移動滑鼠至少要一秒）。
實測案例是週任「至暗之夜：阿塔烏特克寶庫」(98232)，但成因跟任務本身無關。

## ⚠ 六個看起來很合理、但實測都錯的假設

| 假設 | 被什麼打掉 |
|---|---|
| `QuestGetAutoAccept()` 殘留，害我們走 `CloseQuest()` | 旗標兩次都是 `false` |
| 對話／多選一的選取邏輯有問題 | 那條任務**完全沒有 `GOSSIP_SHOW`**，直接 `QUEST_DETAIL` |
| 我們搶在暴雪的 `QuestFrame` 前面，詳情頁還沒建好 | 兩次的 `QuestFrame:IsShown()` 與接受鈕的顯示／可按都是 `true`；延後一幀也沒改善 |
| 合成點擊 vs 硬體點擊（`btn:Click()` 不算數） | 等 3 秒之後我們自己按也會成功 |
| 獎勵資料還沒到齊 | 失敗與成功那兩次的 `GetNumQuestChoices` / `GetNumQuestRewards` / `GetQuestMoneyToGet` 完全一樣 |
| 任務資料非同步載入（`RequestLoadQuestByID` ＋ `QUEST_DATA_LOAD_RESULT`） | 那個事件在 **0.00 秒**就回 `success=true` |

**客戶端看得到的東西兩次完全一致，唯一能改變結果的是時間。** 有一個**只有伺服器知道的暖機**，客戶端沒有任何訊號可以事先判斷
—— 所以只能延遲，沒有「等訊號」的漂亮解法。

## 實作的形狀（`MiliUI_QuestTracker/Modules/AutoQuest.lua`＋`Core/DB.lua`）

**2026-12-04 改版：認 NPC 不認任務**（使用者指定）。帳號層級的 `automation.slowNPCs`（npcID → 備註名稱或 `true`）上的 NPC
給的任務先等共用的 `acceptWait` 再按，其餘 NPC 一律秒接。原本的逐條學習（`slowQuests`／`dismissedSlow`、內建 16 條 questID）整套拿掉，
`Normalize` 把舊存檔的兩個鍵清掉。理由：週任 questID 會輪替、要蒐集好幾輪；發任務的 NPC 就那幾個。

- npcID 從 `UnitGUID("npc")`（退 `"questnpc"`）拆，**GUID 先過 IsSecret、秘密的當成不知道是誰 ⇒ 秒接**；只拿拆出來的數字查表，不拿 GUID 當 key。
- 內建名單寫在 `DB.lua` 的 `slowNPCs` 預設值（值一律 `true`、名稱留註解，顯示時用 `C_TooltipInfo.GetHyperlink("unit:Creature-0-0-0-0-<id>-0000000000")` 查當地語系的名字）。
  `MergeDefaults` 只補 nil ⇒ 加一行所有玩家下次登入就收到；玩家移除過的記在 `dismissedNPCs` 擋著不被併回來，自己加回來（`AQ.AddNPC`）就解除。
  增刪一律走 `AQ.AddNPC`／`AQ.RemoveNPC`。**使用者會在遊戲裡加好 NPC 再請我寫成預設。**
- 設定頁「自動化」分頁：名單（編輯 ID＋備註／移除）、「加入當前目標」、「輸入 ID 新增」、清空。`/mquest slow`、`/mquest slow clear` 改列／清 NPC。
- **沒接到不提示玩家**（使用者 2026-12-04 指定拿掉：判定有誤報——伺服器回得慢、接受後還要確認的任務）。查勤只剩「等過的那次」才做，用途只有加共用秒數。
- **共用秒數只在「等過還失敗」才加** `WAIT_STEP` 0.1（`BASE_WAIT` 0.5～`MAX_WAIT` 2.0）；秒接失敗跟秒數夠不夠無關，不能拿來加。加到上限還不行就代表成因不是等待時間。
- **`questID` 讀不到時退成 0 照樣按，但不查勤**：`InLog(0)` 永遠 nil，會把成功罵成失敗。
- ⚠ **QUEST_DETAIL 當下的 `"npc"` 不一定拆得出發任務的人**（2026-12-04 實測）：莉雅德倫女士 (256203) 的至暗之夜週任是「對話選任務 93744 → 對話關閉 → 約 3 秒後伺服器推來另一個 questID 93769 的詳情」，那一刻 `"npc"` 拆不出 npcID ⇒ 誤判不在名單。
  修法：GOSSIP_SHOW／QUEST_GREETING 時先記下 NPC（`RememberNPC`），詳情頁問不到時 60 秒內沿用（使用者指定）。工具提示查名字仍未實機驗證。

## 通則

- **狀態相同而結果不同 ⇒ 找時序，不要繼續找狀態。** 前三個假設都在找「哪裡不一樣」，而根本沒有不一樣。
- **排除一個方向之前，先確認自己的推論沒有踩到未驗證的前提。** 一度用「第二次也只等一幀卻成功」排除「等太快」，那建立在「就緒窗口每次各自計算」這個從沒驗證過的假設上。
- **要聽伺服器講話。** `UI_ERROR_MESSAGE` / `UI_INFO_MESSAGE` 應該一開始就掛上去。（這次沒說，那本身也是資訊。）
- **對照組要能區分變因。** 「關掉自動接、手動點」證明是我們造成的；「開著自動接、拉長延遲、手動點」才證明不是我們其他程式碼弄壞的。
- **不要把少數任務的成本攤到全部任務上。** 「一律先等 0.5 秒」練等時每條都慢半拍看得出來。
- **量出來的常數不是普世常數。** 0.5 是在某一條連線上量的，只能當起點與下限，讓它各自收斂。
- **學習機制要分清「觸發條件」與「調整量」的證據**：一次失敗只證明「需要等」，證明不了「等得不夠」；拿錯證據調參數會單調漂移。

## 別的插件

同一個寫法（`QUEST_DETAIL` 進來直接 `AcceptQuest()`、零延遲）在 **EllesmereUI** 與 **Leatrix Plus** 都是這樣，兩支都會中。
**ElvUI 沒有自動接任務功能**。Reddit 與各開發者論壇搜不到討論——這個失敗不報錯也不留訊息，看起來只像「偶爾沒接到」。

實作見 [[project-miliui-questtracker]]。相關：[[wow-gettime-stamp-multipacket]]（同樣是「看起來是狀態、其實是時序」那一類）。
