---
name: feedback-update-then-reapply-customizations
description: "第三方插件由使用者直接整包更新（update: 插件），之後叫我「套用客製化」——我負責找出被洗掉的本地修改並重套"
metadata:
  node_type: memory
  type: feedback
  originSessionId: 5b276df7-9578-4b75-a68c-1bdff4e7552f
  modified: 2026-12-15T01:35:20.745Z
---

使用者 2026-12-15 定的分工：第三方插件**使用者自己直接整包覆蓋更新**、commit `update: <插件>`，不用先手動保留本地修改；之後叫我「套用客製化」，由我把被洗掉的補回來。

**Why:** BuffReminders 的主框架預設位置（y = 450）被 `update:` 洗掉四次，前三次都是使用者自己手動 `chore: 預設值調整` 補回；12-15 那次沒人發現，直到使用者自己看到。

**How to apply:** 收到「套用客製化」或看到新的 `update: <插件>` 時：
1. `python3 .claude/scripts/check_forks.py` 看哪筆失敗，對應 `.claude/patches/` 的腳本跑一下（冪等）；沒腳本的照 [[project-local-addon-forks]] 那張表手動重套。
2. 再翻一次 `git log -- AddOns/<插件>` 裡非 `update:` 的 commit，確認表上沒漏記的改動（BuffReminders 的預設位置就是漏記、沒守門才被洗掉沒人發現）；漏的補進三處（改檔帶 `fix from MiliUI`、`check_forks.py`、`.claude/patches/`）。
3. `python3 .claude/scripts/third-party-manifest.py` 重產 `THIRD_PARTY.md`（要在 worktree 跑），再 `check-all.sh`、commit、合 master。
