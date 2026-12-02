---
name: wow-playermodel-race-sample-textures
description: 要在 PlayerModel 秀「某種族某體型」的範例模型：ChrModel 的 displayID 是白色剪影、SetCustomRace 已經沒有了，改用同種族 NPC 的 displayID
metadata:
  node_type: memory
  type: reference
  originSessionId: 94b7d615-62cf-4318-a49c-fb0fdc70f0a2
  modified: 2026-12-02T02:44:11.342Z
---

要在 PlayerModel 秀「某種族、某體型」的範例模型（沒有對應的單位可以 SetUnit）時：

- **ChrModel 的 DisplayID 不能用**（例：人類男 57899）。`SetDisplayInfo` 載得出模型，但整隻是**白色剪影**：
  玩家種族的膚色、臉、頭髮是自訂外觀當場合成的貼圖，那個 displayID 本身沒有貼圖。2026-12-02 種族鏡頭表實機看到。
- **`PlayerModel:SetCustomRace` 已經沒有了**：暴雪產生的 API 文件（FrameAPICharacterModelBase／DressUpModel）沒列，
  wiki 也沒頁面；AppearanceTooltip 還留著呼叫，但它的「自訂種族」選項整段註解掉了。
  11.2.5 起 customRaceID 改成 `ModelSceneActorBase:SetModelByUnit` 的第 7 個參數（只能換種族、不能換性別，而且是 ModelScene 的 actor，不吃 SetPortraitZoom）。
- **可行的做法：挑同種族的 NPC displayID**（貼圖烘好、帶裝備）。wago.tools 三張表：
  `CreatureDisplayInfo`（ID、ModelID、ExtendedDisplayInfoID、CreatureModelScale）→
  `CreatureDisplayInfoExtra`（DisplayRaceID、DisplaySexID 0／1、DisplayClassID、BakeMaterialResourcesID／HDBakeMaterialResourcesID）→
  `NpcModelItemSlotDisplayInfo`（NpcModelID ＝ Extra 的 ID、ItemSlot 0 ＝ 頭、1 ＝ 肩、2 ＝ 襯衣、3 ＝ 胸、10 ＝ 披風）。
  篩選：`CreatureModelData.FileDataID` 跟 ChrModel 那顆一樣（⇒ 同一個 portrait 鏡頭）、烘焙貼圖兩欄**任一**非 0
  （新種族只填 BakeMaterialResourcesID，只看 HD 那欄會整批濾光）、縮放 1、DisplayClassID 0、沒有頭盔。
- 實作與挑好的表：`MiliUI_UnitFrames/Options/RaceCam.lua` 的 RACES（每種族每體型四個，「換範例」輪流）。

相關：[[project-miliui-uf-shape-styles]]
