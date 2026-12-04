#!/bin/bash
# 從某個舊提交產生「那一版的預設設定檔」當遷移測試的樣本：
#
#   bash AddOns/MiliUI_UnitFrames/Tests/make_fixture.sh <提交>
#
# 把那個提交的插件解到暫存資料夾，離線跑它的 DB.BuildDefaults()，寫成
# Tests/fixtures/defaults_v<當時的 DB_VERSION>.lua（return { version＝, rev＝, profile＝{ global＝, units＝ } }）。
# 樣本是「當時全新安裝、什麼都沒調過的玩家」的存檔；Migration_test.lua 會把它一路補到現在的版本。
# 不必每版都留：隔一段留一份、涵蓋到的遷移步數夠多就好（每份約數十 KB）。
set -eu
REV="${1:?用法：make_fixture.sh <提交>}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(git -C "$HERE" rev-parse --show-toplevel)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
git -C "$REPO" archive "$REV" AddOns/MiliUI_UnitFrames/Core AddOns/MiliUI_UnitFrames/Libs AddOns/MiliUI_UnitFrames/MiliUI_UnitFrames.toc | tar -x -C "$TMP"
SHORT="$(git -C "$REPO" rev-parse --short "$REV")"
lua - "$HERE" "$TMP/AddOns/MiliUI_UnitFrames" "$SHORT" <<'LUA'
local here, root, rev = arg[1], arg[2], arg[3]
local Env = dofile(here .. "/env.lua")
local ns = Env.Load(root)
local d = ns.DB.BuildDefaults()
local out = here .. "/fixtures/defaults_v" .. ns.DB_VERSION .. ".lua"
local f = assert(io.open(out, "w"))
f:write("-- 由 Tests/make_fixture.sh 產生，不要手改。提交 ", rev, " 的 DB.BuildDefaults()（DB v", ns.DB_VERSION, "）\n")
f:write("return ", Env.Serialize({ version = ns.DB_VERSION, rev = rev, profile = { global = d.global, units = d.units } }), "\n")
f:close()
print("寫好 " .. out)
LUA
