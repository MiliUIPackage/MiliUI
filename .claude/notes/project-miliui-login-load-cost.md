---
name: project-miliui-login-load-cost
description: 登入時的載入量：2026-12-15 起翻譯檔在 TOC 帶 [AllowLoadTextLocale]，只載玩家自己的語系（繁中 3.64→0.62 MB）；MUF／MCDM 設定介面拆成晚載入評估過先不拆；同日實機拆開重載 8.8 秒（插件約 4 秒、沒有單一元凶），使用者決定先不改
metadata:
  node_type: memory
  type: project
  modified: 2026-12-15T03:27:02.000Z
---

**已做（2026-12-15，使用者拍板「先做語系」）**：自製 21 支＋Cell 的翻譯檔，TOC 那行帶 `[AllowLoadTextLocale koKR]` 這類條件。以前九國翻譯每次登入都整檔解析，執行到開頭守衛才跳出。
- **正式服 2026-12-15 實機確認**：`/reload` 後 Cell、頭像、冷卻管理器的設定都還是中文。永恆與其他語系的客戶端沒實機，只有離線比對（22 支 × 12 語系翻譯表不變）。
- 繁中客戶端要解析的語系檔 3.64 → 0.62 MB，離線量 40 → 7 毫秒（Lua 5.5，當比例看）；只影響登入與 `/reload`，不影響戰鬥幀數。
- **常駐記憶體幾乎不變**（約 0.1 MB）：用不到的翻譯本來就會被回收，省的是登入當下的暫時用量（離線 11 → 2.4 MB）。對外別說成「省記憶體」。對照：YUI_AuctionHelper 晚載入遊戲實測登入 0 MB、開過拍賣場 8.64 MB，那個才是真的省常駐。
- 檔案開頭的守衛留著，條件以守衛為準；底稿（`Locale.lua`、AceLocale 的 `enUS.lua`、Cell 的 `enUS.lua`）不能帶條件。XML 寫不了條件，所以 Cell 與四支 AceLocale 的 `Locales.xml` 攤平到 TOC 後刪了。
- `check_toc.py` 會比對條件與守衛（漏寫語系＝那些玩家靜默變英文）；新增語系檔照做就好，忘了會擋。
- 指令 11.2.0 起就有；Masque、MRT 也這樣寫。`/reload` 就生效，不用重開（沒有新檔案）。
- 讀 TOC 的工具要先拆掉檔名後面的 `[…]` 再比副檔名，不然帶條件的行會整行認不得。

**評估過、先不做：MUF／MCDM 的設定介面拆成晚載入資料夾**
- 省得少：MCDM 的 Options 1.0 MB（21%、約 15 毫秒、約 1.5 MB 記憶體），MUF 0.42 MB（13%、約 5 毫秒、約 0.5 MB）。插件合計佔 290 MB，不差這個。
- 這兩支登入就要畫東西，不能像 YUI_AuctionHelper 那樣整支晚載入（[[project-local-addon-forks]]），要拆 `<插件>_Options` 資料夾、把私有 `ns` 露成全域，約 50 個檔的開頭要改，名冊與開關也要帶上新資料夾。
- MUF 的卡點：`EditMode.lua` 進編輯模式時裸呼叫 `ns.Preview`，預覽要留在主程式或先載入。MCDM 的卡點：`Api.lua` 的除錯指令與小地圖按鈕設定（`IsMinimapButtonShown`／`SetMinimapButtonShown`）在 Options 裡，其餘多半已有守衛。
- 真的要做就只拆 MCDM，等登入時間有感再說。

**讀取條實測（2026-12-15，71 支插件、120107；使用者看完決定先不改）**
- `/reload` 8.8 秒：舊介面收尾＋寫存檔＋暴雪介面 3.7、插件載入 2.2、`VARIABLES_LOADED` 之後的暴雪收尾 0.6、`PLAYER_LOGIN`→`PLAYER_ENTERING_WORLD` 2.1（幾乎都是插件）、到讀取條消失 0.1。
- 插件合計約 4 秒，分散沒有單一元凶。載入＋登入處理：Cell 0.78、Platynator 0.50、Baganator 0.28、MUF 0.22、Auctionator 0.19，其餘都在 0.17 以下。存檔與程式碼大小不是主因（32 MB 存檔離線解析 0.2 秒）。
- 洩漏追蹤開著只多約 0.3 秒（原本猜它是主因，猜錯）。
- **登入 21 秒（同日實測兩次，主城、洩漏追蹤關），插件只佔約 4.3 秒**：按下進入世界→第一支插件 3～3.5、插件載入 2.2（跟重載一樣）、**載完之後等 11 秒才到 `VARIABLES_LOADED`（同一刻就是記錄檔的「Received Server Save Times」）**、暴雪收尾 1.1、登入處理 2.1～2.2、到讀取條消失 1.0～1.3。那 11 秒沒有插件在載入，在等遊戲本身（連線／載地圖，哪一個沒分出來）。
- 所以「讀取條太久」別再從插件下手；而且縮短插件載入那 2.2 秒不保證有感（載世界若是同時在跑，只會變成等更久），登入處理那 2.1 秒才是確定省得到的。
- 評估過沒做的：Platynator 12.1.5 起（`IsMidnightNext`）在 `PLAYER_LOGIN` 同步準備 80 個名條，可改成分批（`Install` 本來就會當場補樣式），估省 0.3 秒；Cell 合併／分組兩套團隊框各 40 顆只用一套，估省 0.1～0.2 秒，有戰鬥保護風險，不建議；停用 HandyNotes 舊資料片與 AdvancedInterfaceOptions 共約 0.3 秒。
- 量法：`Logs/AccountData.log` 的「AccountData_Initialize: Character」＝按下進入世界、之後第一個「Received Server Save Times」＝伺服器資料到齊；`Logs/QuestCache.log` 的「Opened for Append」＝登出／重載那一刻。遊戲內用 `!!!` 開頭（最早載入）的探針記 `ADDON_LOADED` 戳記，登入處理看 `C_AddOnProfiler` 進場後第一筆 `LastTime` 帳單。
- 探針的雷：`hooksecurefunc("collectgarbage")` 直接報 forbidden for hooking；事件派送途中才註冊的框收不到這一次事件；`PeakTime` 重載後數值沒變，別拿來比前後。
