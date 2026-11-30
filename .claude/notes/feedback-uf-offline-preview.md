---
name: feedback-uf-offline-preview
description: 動 MUF 樣式／版面一律先跑離線出圖（實際 Styles.Build／BodyBounds 算的對照圖＋照錨定擺的整個畫面）、給使用者看再交件；流程照技能 miliui-uf-style-workflow
metadata:
  node_type: memory
  type: feedback
  originSessionId: 85efe53f-c3d0-4584-ad7d-a4ee2700ea06
  modified: 2026-11-30T20:12:22.801Z
---

動 MiliUI_UnitFrames 的樣式或版面時，交件前跑 `.claude/skills/miliui-uf-style-workflow/scripts/preview.sh`，
把 `grid.png`（樣式 × 十二種單位、玩家框四種資源組合的光暈範圍）與 `scene_<樣式>.png`（照實際錨定擺的整個畫面）給使用者看；
再跑 `regress.py` 確認原有樣式沒被動到。

**Why:** 2026-12-01 水墨四款交件時附了這兩種圖，使用者實機看完回「效果非常好……像是生成圖2圖3來確認，就很棒」，
要我把流程整理成以後照做的標準。那兩張圖是跑真的 Lua（本機 Lua 5.5 載入 Core/DB、Styles、UnitFrame、Ink）算出來的，
不是另外手擺的草稿，所以能在進遊戲前抓到對齊、光暈範圍、凸出物撞框的問題。

**How to apply:** 流程與對齊清單（十二種單位怎麼排、視覺框體收什麼、能量條＋魔力四種組合、凸出物讓位、疊層）都在技能
`miliui-uf-style-workflow` 的 SKILL.md。草稿階段（給使用者挑款式）照 [[feedback-watermark-mock-heights]] 用 Python 自由畫；
選定之後的驗收一律用 preview.sh。出圖證明的是數字與規則，觀感還是要實機。相關：[[project-miliui-uf-ink-styles]]、[[feedback-plan-opus-verify-workflow]]。
