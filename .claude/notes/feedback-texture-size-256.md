---
name: feedback-texture-size-256
description: 插件貼圖預設 256 寬就好（使用者嫌 250KB 太大）；先量畫面上實際顯示多大，再用 PSNR 比 1 倍／2 倍顯示決定要不要更大
metadata:
  node_type: memory
  type: feedback
  originSessionId: 85efe53f-c3d0-4584-ad7d-a4ee2700ea06
  modified: 2026-11-30T21:10:53.152Z
---

做插件貼圖（尤其是 AI 原圖後製的手作材質）時，寬度預設 256，不要直接給 512／1024。

**Why:** 2026-12-01 朱印的宣紙名條第一版 1024 寬、250KB，使用者回「是否能留 256 就夠，250KB 太大了」。
量了之後確實夠：名條畫面上約 160 寬、水彩約 280 寬，256 寬跟 1024 寬比，1080p 下 PSNR 39～43dB 看不出差別，
4K 放大兩倍最差 37dB（水彩的積色深邊略柔）；四張合計 250KB → 55KB。

**How to apply:** 先找出元件在畫面上的實際寬度（樣式的版面數字），用 `wow-png-shrink` 的同一套想法（縮到實際顯示尺寸再比）
在 1 倍與 2 倍各算一次 PSNR；沒有明顯細節（髮絲、文字、細線）的柔和材質就停在 256。真的要更大的要講出理由。
相關：[[feedback-organic-strokes-ai-not-procedural]]。技能 `miliui-uf-craft-textures` 的 `WIDTH` 常數就是這條規則。
