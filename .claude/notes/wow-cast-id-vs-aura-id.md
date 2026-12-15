---
name: wow-cast-id-vs-aura-id
description: 施放 ID ≠ 光環 ID：12.1 光環容器只認數字 ID，名字比對的清單會靜默不顯示；怎麼用 wago.tools 查出真正的光環 ID（正式服與永恆同一招），以及 Cell 的兩處對照表
metadata:
  type: reference
---

光環容器的 `includeSpellIDs` 只認**掛在身上的那個光環 ID**，沒有名字比對。舊清單靠名字追蹤（`trackByName`）的項目，
只要施放 ID 跟光環 ID 不同，搬到容器之後就靜默不顯示，不報錯。2026-12-15 玩家回報惡魔獵人殘影（施放 198589、光環 212800），
順著把整份清單掃過一次，同類有十幾個。

## 四種長相

1. 施放只觸發另一個法術：殘影 198589 → 212800。
2. 地板／圖騰／腳本型，施放的法術完全沒有光環效果：反魔法力場 51052 → 145629、真言術：壁 62618 → 81782、
   靈魂連結圖騰 98008 → 325174、振奮咆哮 97462 → 97463、癒合禱言 33076 → 41635。
3. **掛在自己和隊友身上的是不同 ID**，只列一個就是半邊不見：黑暗 196718（自己）／209426（隊友）、共生關係 474754（德魯伊自己）／
   474750（隊友）、信念屏障 148039（聖騎士自己）／395180、388536（吸收盾）。
4. 同名但各專精是不同法術：聖佑術 498（神聖）／403876（懲戒）。另外也會改版變被動：再生烈焰 374348 → 374349。

## 怎麼查（不用進遊戲）

wago.tools 的 DB2 頁面，`?filter[欄]=exact:值&build=版本`；拿掉 `exact:` 就是「包含」。加標頭 `X-Inertia: true`＋
`X-Inertia-Partial-Component: DB2/DB2`＋`X-Inertia-Partial-Data: data`（版本號在頁面 `data-page` 的 `version`）只回 JSON，
一頁 25 筆；`&locale=zhTW` 拿官方繁中名。併發 3 以下，多了會斷線。**build 要自己指定**，預設是最新的 PTR。永恆是 1.60.1.x，同一套表。

- `SpellEffect`（SpellID）：有沒有 `Effect` 6／35／65（光環）。一個都沒有＝這個 ID 永遠不會出現在身上。`EffectTriggerSpell` 指向真正的那個。
  `ImplicitTarget_0` 1＝自己、21＝友方單體。
- `SpellName`（Name_lang）撈同名全部，再用 `SpellMisc.Attributes_0 & 0x40` 剔掉被動。
- 是不是現在學得到的：`TraitDefinition`／`SpecializationSpells`／`SkillLineAbility`（SpellID）；`Spell` 的 `Description_lang` 包含某 ID
  ＝誰的說明引用它。**永恆客戶端裡留著探索賽季的法術**（`SkillLineAbility.AcquireMethod` 3、沒有 TraitDefinition）：生命之花 408124、
  大地之盾 408514、痛苦鎮壓 402004 都查得到名字但學不到。
- 遊戲內佐證：`/cab audit` 的 `self=0`（`C_Spell.IsSelfBuff`）出現在「自身減傷」清單上，多半就是只有施放 ID。

## Cell 的兩處對照

- 內建的減傷／外部減傷／爆發技：`Defaults/Indicator_DefaultSpells.lua` 的巢狀表（外層＝設定頁那一條、裡面＝光環 ID）。
- 玩家自訂清單（含「治療者」）與快速施法：`Utils.lua` 的 `F.ExpandAuraIDs`，餵容器時才展開，**不動存檔**，所以舊玩家也直接生效。
  永恆那支是 `F.ExpandSpellRanks`（各階＋同組表 `AURA_GROUPS`）。逐法術上色（邊框、進度條組）把展開的 ID 併進同一筆 record，不佔上限。
- ⚠ 永恆的預設清單另外列 ID（正式服的被濾掉）；**加進預設只到得了新建的版面**（12-13 的癒合禱言就是這樣，使用者自己 12-14 的存檔裡沒有它）。
  既有的「治療者」由 `Revise.lua` 的一次性標記 `CellDB["miliuiForeverHealers"]` 補齊（2026-12-15 使用者拍板）；之後再加新法術，
  那顆標記已經立起來了，要換新標記或版本號才補得到，動之前照 [[feedback-ask-before-migration]] 先問。
- 浩劫的惡魔化身 162264 只有加速，沒有減傷效果，歸在爆發技（預設關閉），不放減傷。

相關：[[wow-121-aura-containers]]、[[project-cell-auracontainer-rewrite]]、[[wow-cell-neergy-fork]]。
