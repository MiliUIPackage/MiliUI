#!/bin/bash
# 一鍵出圖：樣式 × 單位的對照圖（含玩家框四種資源組合）＋照實際錨定擺的整個畫面。
#   bash .claude/skills/miliui-uf-style-workflow/scripts/preview.sh <樣式,樣式…> [輸出資料夾] [--castbar|--casting]
# 輸出資料夾預設 $TMPDIR/muf-preview（出圖是驗收用的，不進 repo；agent 請給自己的暫存區）。
# 有選項的樣式寫成 id:值（例 ow,ow:panel）⇒ choices ＝ { variant ＝ 值 }；或 id:鍵=值+鍵=值（例 slant:castbar=separate、
# ow:variant=panel+castbar=separate），見 muf_dump.lua 檔頭。第三個參數照樣傳給兩支出圖（--casting：施法條畫成施法中、小圖示畫出來）。
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ADDON="$(git -C "$HERE" rev-parse --show-toplevel)/AddOns/MiliUI_UnitFrames"
STYLES="${1:?用法：preview.sh <樣式,樣式…> [輸出資料夾] [--castbar]}"
OUT="${2:-${TMPDIR:-/tmp}/muf-preview}"
EXTRA="${3:-}"
mkdir -p "$OUT"
ALL="player,target,focus,pet,party,boss,targettarget,focustarget,pettarget,partytarget,bosstarget,targettargettarget"
SCENE="player,pet,pettarget,target,targettarget,targettargettarget,focus,focustarget"
lua "$HERE/muf_dump.lua" "$ADDON" "$STYLES" "$ALL" > "$OUT/grid.json"
lua "$HERE/muf_dump.lua" "$ADDON" "$STYLES" "$SCENE" > "$OUT/scene.json"
python3 "$HERE/muf_render.py" "$OUT/grid.json" "$ADDON/Media" "$OUT/grid.png" $EXTRA
python3 "$HERE/muf_scene.py" "$OUT/scene.json" "$ADDON/Media" "$OUT/scene.png" mana $EXTRA
