#!/usr/bin/env python3
"""自製插件的 TOC 檢查：載入清單對得上磁碟嗎、Interface 版本號有沒有漏。

    python3 .claude/scripts/check_toc.py

四件事：

1. **TOC 列了但檔案不存在** —— 遊戲會靜默略過那一行，插件少半套功能而且不報錯。
2. **檔案在磁碟上但沒進 TOC** —— 通常是新增檔案忘了掛，症狀同上（而且更難發現，
   因為你「明明寫了」）。⚠ 經由 `.xml` 間接載入的檔案不算漏，所以要把 XML 裡的
   `<Script file="..."/>` 一起收進來。
3. **有插件沒跟上最新的 Interface 版本號** —— 那幾支在新改版上線時會顯示「過期」。
   2026-08-28 體檢時有三支停在 `120007, 120100`，就是這樣漏掉的。

   ⚠ 判準是「**有沒有人落後**」，不是「是不是全都一樣」。舊插件多列一個 `120007`
   （還支援 12.0.7）跟新插件只列 `120100, 120105`（12.1 之後才寫的、用了那時候才有的
   API）兩種都對，硬要對齊反而會把「這支在舊版跑不起來」這個事實抹掉。
   所以只比最大的那個號碼，向下相容的部分各自決定。

   ⚠ 要 bump 用 `.claude/skills/wow-toc-interface-bump` 的腳本，不要手改
   （六位數 retail／五位數 classic 的規則很容易弄錯）。
4. **語系檔的載入條件要跟檔案自己的守衛一致**（Cell 也查）—— 翻譯檔在 TOC 帶
   `[AllowLoadTextLocale zhTW]`，別的語言的玩家連解析都不用（2026-12-15 加；全套組繁中玩家
   每次登入省約 3 MB Lua）。條件漏寫一個語系，那些玩家會靜默變成英文；反過來，把底稿
   （AceLocale 的 enUS、Cell 的 enUS、`Locale.lua`）也加了條件，別的語言就整支報錯。
   檔案開頭的守衛留著：條件是省時間用的，守衛才是對的那一份，這裡拿它當標準答案。
   ⚠ XML 裡寫不了這個條件，所以語系檔一律直接列在 TOC，不要再包一層 Locales.xml。
"""

import os
import re
import sys
from collections import defaultdict

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
ADDONS = os.path.join(REPO, "AddOns")

SCRIPT_RE = re.compile(r'<Script\s+file\s*=\s*"([^"]+)"', re.I)
INCLUDE_RE = re.compile(r'<Include\s+file\s*=\s*"([^"]+)"', re.I)

# TOC 檔名後面的逐檔條件：`Locales\\esES.lua [AllowLoadTextLocale esES, esMX]`
DIRECTIVE_RE = re.compile(r'\s*\[(\w+)\s+([^\]]*)\]')
LOCALE_FILE_RE = re.compile(r'(?:^|/)Locales/([a-z]{2}[A-Z]{2})\.lua$')
# 語系檔的三種守衛：自寫的 GetLocale()、AceLocale 的 NewLocale（第三參數 true＝底稿）、Cell 的 LOCALE_xx
GUARD_RE = re.compile(r'if\s+((?:GetLocale\(\)\s*~=\s*"\w+"\s*(?:and\s+)?)+)then\s+return\s+end')
ACE_RE = re.compile(r':NewLocale\(\s*"[^"]+"\s*,\s*"(\w+)"\s*(,\s*true)?')
CELL_RE = re.compile(r'if\s+not\s+LOCALE_(\w+)\s+then\s+return\s+end')


def norm(p):
    return p.replace("\\", "/").strip()


def read(path):
    with open(path, encoding="utf-8-sig", errors="replace") as fh:
        return fh.read()


def xml_refs(addon_root, rel_xml, seen):
    """把一個 .xml 裡 <Script>/<Include> 指到的檔案攤平（路徑相對於該 xml 所在目錄）。"""
    out = set()
    if rel_xml in seen:
        return out
    seen.add(rel_xml)
    full = os.path.join(addon_root, rel_xml)
    if not os.path.isfile(full):
        return out
    base = os.path.dirname(rel_xml)
    text = read(full)
    for m in list(SCRIPT_RE.finditer(text)) + list(INCLUDE_RE.finditer(text)):
        ref = norm(os.path.normpath(os.path.join(base, norm(m.group(1)))))
        out.add(ref)
        if ref.lower().endswith(".xml"):
            out |= xml_refs(addon_root, ref, seen)
    return out


def toc_entries(text):
    """TOC 的載入清單：[(檔案, {條件名: [值, …]})]，條件從檔名後面拆下來。"""
    out = []
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        path = DIRECTIVE_RE.sub("", line).strip()
        if path.lower().endswith((".lua", ".xml")):
            conds = {k: [v.strip() for v in vals.split(",") if v.strip()]
                     for k, vals in DIRECTIVE_RE.findall(line)}
            out.append((norm(path), conds))
    return out


def locale_guard(path):
    """這個語系檔給哪些語系用；None＝底稿（沒有守衛，或 AceLocale 的 default）。"""
    src = re.sub(r'--\[(=*)\[.*?\]\1\]', '', read(path), flags=re.S)
    src = re.sub(r'--[^\n]*', '', src)
    m = GUARD_RE.search(src)
    if m:
        return set(re.findall(r'"(\w+)"', m.group(1)))
    m = ACE_RE.search(src)
    if m:
        return None if m.group(2) else {m.group(1)}
    m = CELL_RE.search(src)
    return {m.group(1)} if m else None


def check_locale_conditions(addon, root, entries):
    """語系檔的 [AllowLoadTextLocale …] 對不對得上檔案自己的守衛。回傳（問題數, 有條件的檔數）。"""
    bad = conditional = 0
    via_xml = set()
    for rel, conds in entries:
        if rel.lower().endswith(".xml"):
            via_xml |= xml_refs(root, rel, set())
            continue
        if not LOCALE_FILE_RE.search(rel) or not os.path.isfile(os.path.join(root, rel)):
            continue
        guard = locale_guard(os.path.join(root, rel))
        cond = set(conds["AllowLoadTextLocale"]) if "AllowLoadTextLocale" in conds else None
        conditional += cond is not None
        if guard == cond:
            continue
        bad += 1
        if guard is None:
            print(f"!! {addon}: {rel} 是底稿（沒有語系守衛），每個人都要載入，TOC 那行不能帶 AllowLoadTextLocale")
        else:
            print(f"!! {addon}: {rel} 的守衛是 {', '.join(sorted(guard))}，TOC 那行要寫成 "
                  f"[AllowLoadTextLocale {', '.join(sorted(guard))}]（現在是 "
                  f"{', '.join(sorted(cond)) if cond is not None else '沒有條件'}）")
    for rel in sorted(via_xml):
        if LOCALE_FILE_RE.search(rel) and "Libs/" not in rel:
            print(f"!! {addon}: {rel} 經由 XML 載入，加不了語系條件，改成直接列在 TOC")
            bad += 1
    return bad, conditional


def main():
    problems = 0
    locale_files = locale_addons = 0
    interfaces = defaultdict(list)

    for addon in sorted(os.listdir(ADDONS)):
        if addon != "MiliUI" and not addon.startswith("MiliUI_"):
            continue
        root = os.path.join(ADDONS, addon)
        if not os.path.isdir(root):
            continue
        tocs = [f for f in os.listdir(root) if f.endswith(".toc")]
        if not tocs:
            print(f"!! {addon} 沒有 .toc")
            problems += 1
            continue
        toc = os.path.join(root, tocs[0])
        text = read(toc)

        m = re.search(r"^##\s*Interface\s*:\s*(.+)$", text, re.M)
        if m:
            vals = tuple(sorted(v.strip() for v in m.group(1).split(",") if v.strip()))
            interfaces[vals].append(addon)
        else:
            print(f"!! {addon} 的 TOC 沒有 ## Interface")
            problems += 1

        # TOC 直接列的檔案
        entries = toc_entries(text)
        listed = {rel for rel, _ in entries}

        bad, n = check_locale_conditions(addon, root, entries)
        problems += bad
        locale_files += n
        locale_addons += n > 0

        referenced = set(listed)
        seen = set()
        for rel in list(listed):
            if rel.lower().endswith(".xml"):
                referenced |= xml_refs(root, rel, seen)

        for rel in sorted(referenced):
            if not os.path.isfile(os.path.join(root, rel)):
                print(f"!! {addon}: TOC/XML 指到不存在的檔案 → {rel}")
                problems += 1

        # Tests/ 是離線測試（`lua Tests/xxx_test.lua` 直接跑，stub 掉 WoW API），
        # 刻意不進 TOC —— 遊戲載入它只會拿到一堆假的全域。
        on_disk = set()
        for dirpath, dirnames, filenames in os.walk(root):
            dirnames[:] = [d for d in dirnames if d not in ("Libs", "Tests")]
            for name in filenames:
                if name.endswith((".lua", ".xml")):
                    on_disk.add(norm(os.path.relpath(os.path.join(dirpath, name), root)))

        for rel in sorted(on_disk - referenced):
            print(f"!! {addon}: 檔案沒被載入（TOC 與 XML 都沒列）→ {rel}")
            problems += 1

    # Cell 的其他檢查在 check_cell.py；語系條件這條規則一樣，在這裡一起查
    cell = os.path.join(ADDONS, "Cell")
    if os.path.isdir(cell):
        bad, n = check_locale_conditions("Cell", cell, toc_entries(read(os.path.join(cell, "Cell.toc"))))
        problems += bad
        locale_files += n
        locale_addons += n > 0

    print()
    print(f"語系檔：{locale_addons} 支、{locale_files} 個翻譯檔只給自己的語系載入")
    # 只看 retail（六位數）；五位數是經典服，混在一起比會得到胡說八道的答案
    retail = {v for vals in interfaces for v in vals if re.fullmatch(r"\d{6}", v)}
    if not retail:
        print("!! 一個 retail Interface 版本都沒讀到")
        return 1
    newest = max(retail)
    behind = [(addon, vals) for vals, addons in interfaces.items()
              for addon in addons if newest not in vals]
    if behind:
        print(f"最新的 Interface 是 {newest}，下列沒跟上（新改版一上線就會顯示過期）：")
        for addon, vals in sorted(behind):
            print(f"  {addon:36s} {', '.join(vals)}")
        print("\n用 .claude/skills/wow-toc-interface-bump 的腳本 bump，不要手改。")
        problems += 1
    else:
        n = sum(len(v) for v in interfaces.values())
        print(f"Interface：{n} 支全部含 {newest}")
        for vals, addons in sorted(interfaces.items()):
            print(f"  {', '.join(vals):26s}  {len(addons)} 支")

    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
