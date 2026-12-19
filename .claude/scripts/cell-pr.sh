#!/bin/bash
# 把 Cell-Fan-Update（Cell 的鏡像 repo）上的 PR 收進套組的 AddOns/Cell。
#
# 鏡像的內容永遠以套組為準（.github/scripts/cell-mirror.py），所以 PR 不在那邊按 Merge，
# 而是套進這裡、push 到 master，鏡射會自動把它帶回去。作者／訊息／時間照原樣保留。
#
# 用法：
#   bash .claude/scripts/cell-pr.sh <PR 編號 | PR 網址 | .patch 檔>            先看：改了什麼、套不套得上
#   bash .claude/scripts/cell-pr.sh <PR 編號 | PR 網址 | .patch 檔> --apply    真的套（git am，一個 PR commit 一個 commit）
#
# 套完之後：讀過修改（外來的程式碼，12.1 秘密值的地雷照查）→ /reload 實測 →
# check-all.sh → 合進 master 並 push → 到 GitHub 把 PR 手動 Close 並附上鏡射回去的 commit
# （SHA 不同，GitHub 不會自己標成 Merged）。
set -euo pipefail

MIRROR="MiliChang/Cell-Fan-Update"
PREFIX="AddOns/Cell"

SRC="${1:-}"
MODE="${2:-}"
if [ -z "${SRC}" ] || { [ -n "${MODE}" ] && [ "${MODE}" != "--apply" ]; }; then
    sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'
    exit 2
fi

cd "$(git rev-parse --show-toplevel)"

PATCH="$(mktemp -t cell-pr.XXXXXX)"
trap 'rm -f "${PATCH}"' EXIT

if [ -f "${SRC}" ]; then
    cp "${SRC}" "${PATCH}"
else
    NUM="$(printf '%s' "${SRC}" | grep -oE '[0-9]+$' || true)"
    if [ -z "${NUM}" ]; then
        echo "❌ 看不懂「${SRC}」：給 PR 編號、PR 網址或 .patch 檔" >&2
        exit 2
    fi
    if ! curl -fsSL "https://github.com/${MIRROR}/pull/${NUM}.patch" -o "${PATCH}"; then
        echo "❌ 抓不到 ${MIRROR} 的 PR #${NUM}" >&2
        exit 1
    fi
fi

if ! grep -q '^From [0-9a-f]\{40\} ' "${PATCH}"; then
    echo "❌ 抓到的不是 patch（PR 不存在或沒有 commit？）" >&2
    exit 1
fi

# .github/ 是鏡射時從套組帶過去的（release workflow），PR 動到那裡不收
# （--exclude 比對的是加上 --directory 之後的路徑）
OPTS=(--directory="${PREFIX}" --exclude="${PREFIX}/.github/*")

echo "── commit"
python3 - "${PATCH}" <<'PY'
import email, email.header, mailbox, sys
for m in mailbox.mbox(sys.argv[1]):
    dec = lambda v: str(email.header.make_header(email.header.decode_header(v or ""))).replace("\n", "")
    print(f"   {dec(m['Subject']).replace('[PATCH] ', '')}  —— {dec(m['From'])}")
PY
echo "── 檔案（已換成套組裡的路徑）"
git apply --stat "${OPTS[@]}" "${PATCH}" | sed 's/^/  /'
if grep -q '^diff --git a/\.github/' "${PATCH}"; then
    echo "⚠ 這個 PR 動了 .github/，那部分會略過（要改請改套組的 .github/cell-mirror/）"
fi

if [ "${MODE}" != "--apply" ]; then
    echo "── 套得上嗎"
    if git apply --check "${OPTS[@]}" "${PATCH}" 2>/dev/null; then
        echo "   ✅ 可以直接套"
    else
        echo "   ⚠ 跟目前的 ${PREFIX} 有出入，--apply 時會走三方合併，可能要手動解衝突"
    fi
    echo
    echo "還沒套。確認要收就加 --apply 再跑一次。"
    exit 0
fi

if [ -n "$(git status --porcelain -- "${PREFIX}")" ]; then
    echo "❌ ${PREFIX} 有還沒 commit 的修改，先處理掉再套" >&2
    exit 1
fi

if git am -3 "${OPTS[@]}" "${PATCH}"; then
    echo
    echo "✅ 已套用。接著：讀過修改 → 實測 → check-all.sh → 合進 master 並 push → 關 PR"
else
    echo
    echo "⚠ 有衝突。解完 git add 再 git am --continue；要放棄就 git am --abort" >&2
    exit 1
fi
