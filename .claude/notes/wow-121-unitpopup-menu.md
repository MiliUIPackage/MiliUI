---
name: wow-121-unitpopup-menu
description: 12.1 右鍵單位選單的完整地雷圖——togglemenu 誤判、tainted 重開的代價、ClickBindings 閘、CopyToClipboard 是保護函式、手把介面模式下代理鈕沒錨點選單就不出現
metadata: 
  node_type: memory
  type: reference
  originSessionId: cf8cd3da-dcd0-4dd8-a660-28913874493c
  modified: 2026-09-13T02:03:21.604Z
---

完整實作在 `MiliUI_UnitFrames/Core/UnitFrame.lua` 的「右鍵選單」區塊（2026-08-26 定案，
多輪實測）。改它之前把這張地雷圖看完，**每一條都是踩過的**。

## 架構：安全開啟 ＋ 只在跳錯時重開

1. **開啟走隱藏代理鈕**：`*type2="macro"` → `/click <代理>`，代理跑 `togglemenu`。
   不能直接 `type2="togglemenu"`——12.0.7 起 `SecureUnitButton_OnClick` 的 menu 動作被
   ClickBindings 閘住，帳號少了「右鍵→開啟選單」互動綁定（**點擊施法設定會洗掉**）就
   靜默丟棄。`SecureActionButton_OnClick` 沒這道閘。
   ⚠ 閘的判準是 `C_ClickBindings.GetBindingType(button, modifiers)` 回不回 `None`
   （`Blizzard_FrameXML/SecureTemplates.lua` 的 `expectBinding` 那三行），**沒有按鍵編號
   豁免**。平常救到左右鍵的是帳號還留著原廠互動綁定，不是「它是第 1／2 鍵」。
   `type="click"` 委派**可以用，但 `clickbutton` 要傳 frame 物件**（`SECURE_ACTIONS.click`
   會對它呼叫 `HasAccessConstraints()`／`HasAnyForbiddenAspects()`）；傳按鈕**名字串**才會
   炸，那正是這裡原本記成「click 動作壞掉」的症狀。2026-08-27 用 Cell 的代理實測確認：
   Shift+右鍵走 `type="click"` ＋ frame 物件，選單正常開。兩條路都可行，挑一條就好。
2. **誤判補救走後掛勾**：`hooksecurefunc("UnitPopup_OpenMenu")`，開出 PET 家族選單而
   GUID 是明文 `Player-` 才重開。引擎的 togglemenu 靠 UnitIsUnit 鏈分類，12.1 對身分
   受限單位回秘密布林 ⇒ 離線／不同區的隊友跳寵物選單。
3. **which 用 GUID 對照隊伍名冊**（離線隊友 GUID 是明文）挑 PARTY/RAID_PLAYER——
   選 PLAYER 的話**踢人項目根本不在選單裡**（踢人＝`C_PartyInfo.UninviteUnit(名字)`，
   不是保護函式，選單開對就能踢）。

4. **代理鈕一定要有錨點（`SetAllPoints(父框)`）**（2026-12-15，玩家回報「只有手把介面模式右鍵沒反應」）：
   togglemenu 拿執行它的那顆鈕當選單的 `ownerFrame`。鍵鼠模式選單跟游標走、不讀那個框；手把介面
   模式（`InputUtil.IsGamepadUIEnabled()`）`OpenContextMenu` 改成照 ownerFrame 在螢幕哪一區決定
   貼哪一邊，`FrameUtil.GetScreenQuadrant` 直接拿 `GetCenter()` 去乘 ⇒ 沒錨點＝nil＝報錯、選單不出現
   （玩家沒開錯誤顯示就只看到「沒反應」）。MUF 與 Cell 的代理鈕都中，都改了；`EnableMouse(false)`
   放在最後，因為它現在蓋著整個框。誤判補救重開的那份也要帶 `ownerFrame`（手把模式才帶），
   不然貼的是 UIParent、跑到螢幕角落。**通則：自己開暴雪選單，owner 給真的在畫面上、有矩形的框**。
5. **owner 藏著的安全選單：換錨點＋換 OnUpdate，不要重開**（2026-12-15，未實機）：永恆手把快捷列的
   「目標選單」鈕直接呼叫 `TargetFrame_OpenMenu(TargetFrame)`，原生目標框被我們藏起來 ⇒ 選單的 OnUpdate
   看到 owner 不可見，一開就自己關。`Core/HideBlizzard.lua` 的 `HookTargetMenu` 後掛勾**當場**（延一幀就
   已經關了）把錨點改貼我們的目標框、關閉條件換成「沒有目標」。選單還是暴雪開的那份，保護項目不受影響。
   ⚠ 對開著的選單框**只能叫引擎方法**（SetPoint／SetScript）：它的 metatable 被 Compositor 換過，讀到框上
   原有的鍵（mixin 方法 GetOwnerRegion、Close、子框 ScrollBox…）會 `rawset` 進暫存表 ⇒ 那一份是我們的 taint，
   子選單接著讀到就整份變髒。要關走 `Menu.GetManager():CloseMenu(menu)`。

## 哪些 token 會被誤判（源碼可查，不用猜）

`SECURE_ACTIONS.togglemenu` **先拿 token 字串分類，比中就結束**，比不中才問 `UnitIsUnit` 鏈，
而 `TARGET` 的判斷排在寵物家族**後面**：

| token | 走哪條 | 會不會誤判 |
|---|---|---|
| `partyN` / `bossN` / `focus` / `arenaN` | 字串早退出，一次 `UnitIsUnit` 都不呼叫 | 不會 |
| `player`（自己） | 鏈的第一格就答對 | 不會 |
| `raidN` | **沒有早退出分支**，走完整條鏈 | **會** |
| `target` / `targettarget` / `focustarget` | 走完整條鏈，TARGET 排在寵物後面 | **會** |
| `pet` / `partypetN` / `raidpetN` | 走鏈，但寵物選單本來就是對的 | 不要碰 |

為什麼結果是寵物而不是「自己」：跟自己的單位比對（`player`/`vehicle`/`pet`）答得出明文
false，讀對方本質的（`UnitIsOtherPlayersBattlePet`/`UnitIsOtherPlayersPet`）在身分受限時回
秘密布林，**秘密布林在 `if` 裡是 truthy** ⇒ 第一個問對方本質的分支吃掉整條鏈，真正該答對的
`UnitIsPlayer` 排在它們後面，永遠問不到。（順序是事實；哪一支變秘密是從症狀反推。）

**誰涵蓋誰（2026-08-27 定案）**：兩份實作，同一套邏輯。

- `MiliUI_UnitFrames/Core/UnitFrame.lua` —— 原始那份。
- `Cell/RaidFrames/UnitPopupFix.lua` —— Cell 自己的一份。**Cell 由我們維護、當單體插件走，
  不用 `MiliUI/Fix/` 掛勾**（使用者決定）。Cell 需要它是因為團隊框是 `raidN`，而 Spotlight
  可以被指到 `target`／`targettarget`／`focustarget`。

⚠ **不能兩份都救**：各重開一次會開出兩層選單。而這種 hook **只看 token 不看是誰的框**，
兩邊 token 又重疊（Spotlight vs MiliUI 的目標框都是 `target`），**沒辦法按插件切一半**。
所以 Cell 載入時豎 `_G.CellUnitPopupClassifierFix`，MiliUI 的 hook 進來第一行看到旗標就
整組 return；Cell 沒載入才由 MiliUI 接。失效方向是安全的：Cell 裝不起來就不豎旗標。

要再加第三個實作的話照同一個規矩，別自己再發明一套旗標。

## 死路（都實測過，不要重走）

- **自己開整份選單**：正確但整份 tainted，保護項目跳「Blizzard UI 專屬動作遭封鎖」
  強制彈窗（勸玩家關插件）。`securecallfunction` 包住也救不回來。
- **`menu-function` 屬性路線**：ExecuteAttribute 用「寫入屬性者」的 taint 跑。

## 重開的 tainted 選單裡誰會壞（Menu.ModifyMenu 灰掉，reopenUnit 閘住只動那一份）

| 項目 | 壞法 |
|---|---|
| 設為焦點／跟隨 | 保護函式 → FORBIDDEN 彈窗 |
| 標記目標圖示 | 子選單勾選比較 `GetRaidTargetIndex`（秘密數字）→ LUA_WARNING 刷屏＋fontString nil 連鎖 |
| 檢視房屋 | tainted 初始化污染房屋清單**到重登**，之後連安全選單的拜訪都被擋 |
| 複製角色名稱 | `CopyToClipboard` 是**保護函式**（插件從來寫不進剪貼簿）→ 灰掉＋自己補一顆開反白編輯框彈窗 |
| 悄悄話 | tainted 的 `SendTell` → `ActivateChat` 在我們的堆疊上寫 `LAST_ACTIVE_CHAT_EDIT_BOX` → 之後按 R 回覆秘密名字就炸、髒到 /reload（[[wow-121-chat-reply-secret-taint]]）→ 灰掉（2026-09-16，兩份都改）。**安全選單裡的悄悄話沒事**：暴雪的 `UnitPopupWhisperButtonMixin:OnClick` 在乾淨執行下跑，`Menu.ModifyMenu` 的回呼又包在 `securecallfunction` 裡，RaiderIO／Plumber 加項目不會把它弄髒 |

灰化走訪要**遞迴**——複製名稱藏在「其他選項」子選單裡，掃第一層碰不到。

### ~~「密語」刻意不灰（使用者決定 2026-09-13）~~ ⚠ 已被 2026-09-16 推翻：兩份 `GreyBrokenItems` 都把 `WHISPER` 灰掉了（見上表），以下留作歷史

重開選單裡的密語會用 tainted 執行跑 `SendTell` → `ActivateChat` 把 `LAST_ACTIVE_CHAT_EDIT_BOX`
染成 Cell 的，**一路髒到 /reload**（後果見 [[wow-121-chat-reply-secret-taint]]：按 R 對秘密
名字要靠 MiliUI_ChatBar 填 `/r` 降級）。使用者會從頭像（MiliUI_UnitFrames 目標框）右鍵密語，
覺得「戰鬥中不能密語很怪」，選擇保留功能、接受髒聊天狀態。**不要再主動提議灰掉它**，除非
出現實際壞掉的回報。

⚠ **怪罪 Cell 不代表是從 Cell 框開的**：使用者的 Cell 框右鍵已改成別的功能，根本不開選單。
走的是頭像 —— Cell 的 hook 是全域的、豎了旗標之後 MiliUI 的 hook 讓位，所以目標框的
`target` token 誤判（非隊友玩家身分受限 → 跳寵物選單）也由 Cell 重開，污染記在 Cell 頭上。

證據是推論不是實測：2026-09-12 raid 的 taint.log 從第一筆（登入後一兩分鐘送出聊天）起
聊天全域就已經是 Cell 的，前面沒有任何「讀到髒值」紀錄 ⇒ 那次輸入框是被 tainted 程式
直接打開的；Cell 會開聊天框的只有這裡跟版面分享。要坐實就登入後 dump
`issecurevariable("LAST_ACTIVE_CHAT_EDIT_BOX")`、右鍵別區團員密語、再 dump 一次。
⚠ 讀 taint.log 的通則：`Execution tainted by X while reading Y` 只在**乾淨執行讀到髒值**時
才記，**弄髒的那一次寫入不會留紀錄**，源頭要從「第一筆之前缺了什麼」反推。

## 零碎但會炸的

- 重開必傳**全新 context 表**：OpenMenu 就地塞 playerLocation/accountInfo、入口斷言
  它們是 nil，重用第一張表 → assertion failed。
- context 要自己補 `name`（暴雪開的會帶，我們只給 unit）。
- 12.x StaticPopup 的編輯框欄位是**大寫 `EditBox`**（舊版 `editBox`），OnShow 裡拿錯是 nil。
- ModifyMenu 回呼在 OpenMenu **裡面同步**跑，旗標包住呼叫就夠。
- 剪貼簿：**寫封死**（所以全天下插件都用反白編輯框讓玩家 Ctrl+C）、**讀是開的**（編輯框收 Ctrl+V）。

相關：[[wow-121-unit-api-secrets]]、[[project-raidtarget-secure]]
