#!/usr/bin/env python3
"""把 AddOns/Cell 的歷史鏡射到獨立的 Cell repo（MiliChang/Cell-Fan-Update）。

由 .github/workflows/cell-mirror.yml 呼叫；本機也能跑（見 --help）。

做法
  沿來源分支的「主線」（first-parent）走，每個讓 AddOns/Cell 內容改變的 commit，
  在鏡像 repo 產生一個對應的 commit：
    - 內容＝那個 commit 當下的 AddOns/Cell，放在鏡像 repo 的根目錄
      （外加 .github/workflows/release.yml，鏡像那邊打 tag 時自己建 Release 用）
    - 訊息、作者、時間照抄；同時改了別的插件的 commit，只有 Cell 那部分會過去
    - 合併 commit 的訊息換成被合進來、有動到 Cell 的那幾個 commit 的訊息
    - 訊息尾端記 `MiliUI-Commit: <來源 SHA>`，下次從那裡接著走
  來源的 `Cell-r<N>_MiliUI` tag 在鏡像對應的 commit 上打成 `r<N>_MiliUI`。

為什麼不用 git subtree split：這個 repo 六千多個 commit，拆一次要八分鐘；
這支只看新的 commit，平常幾秒。

鏡像 repo 的歷史只由這支腳本寫。有人直接在那邊 commit 的話，下一次鏡射的
commit 會接在它後面、內容照樣以這裡為準（等於把那個修改蓋掉）。
"""
import argparse
import os
import re
import subprocess
import sys
import tempfile

PREFIX = "AddOns/Cell"
TRAILER = "MiliUI-Commit"
MIRROR_REF = "refs/cell-mirror/head"
TAG_RE = re.compile(r"^Cell-(r\d[\w.\-]*_MiliUI)$")
RELEASE_WORKFLOW_SRC = ".github/cell-mirror/release.yml"
RELEASE_WORKFLOW_DST = ".github/workflows/release.yml"


def git(*args, env=None, check=True, stdin=None):
    e = dict(os.environ)
    if env:
        e.update(env)
    r = subprocess.run(["git", *args], env=e, input=stdin, text=True,
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if check and r.returncode != 0:
        sys.exit(f"git {' '.join(args)} 失敗：\n{r.stderr}")
    return r.stdout.rstrip("\n") if r.returncode == 0 else None


def remote_refs(target):
    """{ref 名: sha}；空的 repo 回空表。"""
    out = git("ls-remote", target)
    refs = {}
    for line in out.splitlines():
        sha, ref = line.split("\t")
        refs[ref] = sha
    return refs


def mirror_map(tip):
    """鏡像歷史裡 [(鏡像 SHA, 來源 SHA)]，新的在前。"""
    if not tip:
        return []
    out = git("log", f"--format=%H %(trailers:key={TRAILER},valueonly,separator=%x20)", tip)
    pairs = []
    for line in out.splitlines():
        parts = line.split()
        if len(parts) >= 2:
            pairs.append((parts[0], parts[-1]))
    return pairs


def changed_commits(source, last):
    """主線上 Cell 內容有變的 [(來源 SHA, Cell 的 tree SHA)]，舊的在前。"""
    rng = f"{last}..{source}" if last else source
    revs = git("rev-list", "--reverse", "--first-parent", rng).split()
    if not revs:
        return []
    probe = [last] if last else []
    probe += revs
    out = git("cat-file", "--batch-check=%(objectname) %(objecttype)",
              stdin="".join(f"{r}:{PREFIX}\n" for r in probe))
    trees = [l.split()[0] if l.endswith(" tree") else None for l in out.splitlines()]
    prev = trees.pop(0) if last else None
    result = []
    for rev, tree in zip(revs, trees):
        if tree and tree != prev:
            result.append((rev, tree))
        if tree:
            prev = tree
    return result


def message_for(rev):
    parents = git("rev-list", "--parents", "-n", "1", rev).split()[1:]
    if len(parents) > 1:
        merged = git("log", "--no-merges", "--reverse", "--format=%H",
                     f"{parents[0]}..{rev}", "--", PREFIX).split()
        if len(merged) == 1:
            return git("log", "-1", "--format=%B", merged[0]).strip()
        if merged:
            subjects = [git("log", "-1", "--format=%s", m) for m in merged]
            return (f"{subjects[0]}（共 {len(subjects)} 項）\n\n"
                    + "\n".join(f"- {s}" for s in subjects))
    return git("log", "-1", "--format=%B", rev).strip()


def with_release_workflow(tree, blob):
    """Cell 的 tree 加上鏡像那邊的 release workflow。"""
    with tempfile.TemporaryDirectory() as tmp:
        env = {"GIT_INDEX_FILE": os.path.join(tmp, "index")}
        git("read-tree", tree, env=env)
        git("update-index", "--add", "--cacheinfo", f"100644,{blob},{RELEASE_WORKFLOW_DST}", env=env)
        return git("write-tree", env=env)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--target", required=True, help="鏡像 repo 的網址或路徑")
    ap.add_argument("--source", default="HEAD", help="來源分支（預設 HEAD）")
    ap.add_argument("--branch", default="main", help="鏡像 repo 的分支（預設 main）")
    ap.add_argument("--dry-run", action="store_true", help="只印出會做什麼，不 push")
    args = ap.parse_args()

    refs = remote_refs(args.target)
    head_ref = f"refs/heads/{args.branch}"
    tip = None
    if head_ref in refs:
        git("fetch", "--no-tags", args.target, f"+{head_ref}:{MIRROR_REF}")
        tip = git("rev-parse", MIRROR_REF)

    pairs = mirror_map(tip)
    last = pairs[0][1] if pairs else None
    if last and git("cat-file", "-e", f"{last}^{{commit}}", check=False) is None:
        sys.exit(f"鏡像記的來源 commit {last} 在這裡找不到（來源歷史被改寫過？）")
    if last and git("merge-base", "--is-ancestor", last, args.source, check=False) is None:
        sys.exit(f"鏡像記的來源 commit {last} 不在 {args.source} 的歷史上，停下來不亂接")

    blob = git("rev-parse", f"{args.source}:{RELEASE_WORKFLOW_SRC}")
    todo = changed_commits(args.source, last)
    new_pairs = []
    for rev, tree in todo:
        fmt = git("log", "-1", "--format=%an%x00%ae%x00%aI", rev).split("\x00")
        env = {
            "GIT_AUTHOR_NAME": fmt[0], "GIT_AUTHOR_EMAIL": fmt[1], "GIT_AUTHOR_DATE": fmt[2],
            "GIT_COMMITTER_NAME": fmt[0], "GIT_COMMITTER_EMAIL": fmt[1], "GIT_COMMITTER_DATE": fmt[2],
        }
        msg = f"{message_for(rev)}\n\n{TRAILER}: {rev}\n"
        cmd = ["commit-tree", with_release_workflow(tree, blob), "-F", "-"]
        if tip:
            cmd += ["-p", tip]
        tip = git(*cmd, env=env, stdin=msg)
        new_pairs.append((tip, rev))
    print(f"新的 commit：{len(new_pairs)} 個")
    for mirror, rev in new_pairs[-10:]:
        print(f"  {rev[:9]} → {mirror[:9]}  {git('log', '-1', '--format=%s', mirror)}")

    # tag：指到「來源 tag 那個 commit 當下」鏡像已經有的最新一個 commit
    pairs = list(reversed(new_pairs)) + pairs
    new_tags = []
    for line in git("for-each-ref", "--format=%(refname:short) %(*objectname) %(objectname)",
                    "refs/tags/Cell-*").splitlines():
        parts = line.split()
        m = TAG_RE.match(parts[0])
        if not m or f"refs/tags/{m.group(1)}" in refs:
            continue
        commit = parts[1]          # annotated tag 是 %(*objectname)，lightweight 只有一欄
        for mirror, rev in pairs:
            if git("merge-base", "--is-ancestor", rev, commit, check=False) is not None:
                new_tags.append((m.group(1), mirror))
                break
    print(f"新的 tag：{len(new_tags)} 個 {' '.join(t for t, _ in new_tags[-10:])}")

    if args.dry_run:
        print("（--dry-run，不 push）")
        return
    if new_pairs:
        git("push", args.target, f"{tip}:{head_ref}")
    # GitHub 一次收到三個以上的 tag 不會發 push 事件（＝不會建 Release）。
    # 第一次補歷史正好要這樣；平常一次一個，鏡像那邊的 release workflow 會跑。
    if new_tags:
        git("push", args.target, *[f"{sha}:refs/tags/{name}" for name, sha in new_tags])
    print("已推上鏡像")


if __name__ == "__main__":
    main()
