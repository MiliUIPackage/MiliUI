---
name: feedback-organic-strokes-ai-not-procedural
description: 毛筆／水墨這類有機筆觸的材質，形狀用 AI 生圖（白底黑墨）＋腳本後製；純程序算的筆畫收尾被嫌突兀
metadata:
  node_type: memory
  type: feedback
  originSessionId: 85efe53f-c3d0-4584-ad7d-a4ee2700ea06
  modified: 2026-11-30T17:59:11.499Z
---

水墨筆觸材質（墨跡底、圓相、筆畫）的形狀交給 AI 生圖，腳本只做後製（亮度轉 alpha、裁切、拆層、量錨點）。

**Why:** 2026-12-01 做 GW2UI 風格的水墨框草稿，第一版用 Pillow＋numpy 刷毛模擬（墨量耗盡出飛白），使用者看完說「自製的收尾都有一點太突兀」，改要 prompt 自己去 Gemini 生圖。Gemini 出的四張（潑墨、水墨濃淡、圓相、五種收尾樣本）收尾明顯自然，白底乾淨、角落沒浮水印，亮度直接轉 alpha 就能用。

**How to apply:** 幾何、規則的材質（長條漸層、遮罩、圓環、圖示）照舊腳本算；有機筆觸先給使用者 prompt（英文、純白底純黑墨、四邊留白、明講不要紅印章／紙紋／文字、標比例）。原圖要進技能資料夾當來源，後製一律走腳本，跟 [[miliui-damagemeter-spec-icons]] 同一路線。拿到圖先量錨點（頭像中心、血條尾端、主幹中線、圓相內緣擬合圓），再照實際框大小畫草稿，見 [[feedback-watermark-mock-heights]]。GW2UI 本身沒有授權檔、材質是手繪，只能參考不能拿。
