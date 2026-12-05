# git recording workload, offline: a repo of about 1.5k files (python stdlib copies) with history,
# then what agents run: status, diff, add, commit, log, show, blame, grep, branch/switch, merge,
# rebase, cherry-pick, stash, tag, describe, reset, clean, worktree, clone/fetch/pull/push over
# file://, format-patch/am, archive, gc, fsck.
f() { echo "FAIL git: $*"; }
G=/tmp/gitwl; rm -rf $G; mkdir -p $G && cd $G || exit 1
export HOME=/tmp/gitwl/home; mkdir -p $HOME
git config --global user.email agent@example.invalid; git config --global user.name agent
git config --global init.defaultBranch main; git config --global --add safe.directory '*'
git init -q repo && cd repo || f init
for c in a b; do mkdir $c; tar -C /usr/lib/python3.12 --exclude=site-packages --exclude=__pycache__ --exclude=test -cf - . | tar -xf - -C $c; done
n=0; for d in $(ls -d */*); do git add -A "$d"; n=$((n + 1)); [ $((n % 60)) -eq 0 ] && git commit -qm "import batch $n"; done
git add -A && git commit -qm "import rest" || f "initial commits"
echo "repo: $(git ls-files | wc -l) files, $(git rev-list --count HEAD) commits"
git init -q --bare $G/remote.git && git remote add origin $G/remote.git && git push -q origin HEAD:main || f "push to bare"
for r in 1 2; do
    for i in 1 2 3; do git status --short > /dev/null; git status > /dev/null; done
    for x in $(git ls-files 'a/json/*.py' 'a/email/*.py' | head -40); do echo "# touched round $r" >> $x; done
    git diff --stat > /dev/null; git diff > /dev/null; git diff --word-diff a/json > /dev/null
    git add -A && git commit -qm "agent: round $r" || f "commit round $r"
done
git log --oneline -20 > /dev/null; git log -p -3 > /dev/null; git log --graph --all --decorate --oneline > /dev/null
git log --stat --since='1 year ago' --author=agent > /dev/null; git shortlog -sn > /dev/null
git show --stat HEAD > /dev/null; git show HEAD~1:a/json/decoder.py > /dev/null || f show
git blame a/json/decoder.py > /dev/null || f blame
git grep -n 'def ' -- '*.py' | wc -l > /dev/null; git grep -c -E 'import (os|sys)' > /dev/null; git grep -w -i error a/json > /dev/null
git switch -q -c feature && sed -i 's/^import /import  /' a/json/encoder.py && git commit -qam "feature: spacing" || f "feature branch"
echo "x = 1" > a/newfile.py && git add a/newfile.py && git commit -qm "feature: new file"
git switch -q main && echo "# main change" >> b/os.py && git commit -qam "main: change" || f "main commit"
git merge -q --no-ff -m "merge feature" feature || f merge
git switch -q -c topic HEAD~3 2>/dev/null || git switch -q -c topic main~2
echo "# topic" >> b/abc.py && git commit -qam "topic work" && git rebase -q main || f rebase
git switch -q main && git cherry-pick topic > /dev/null || f cherry-pick
echo "# wip" >> b/ast.py && git stash -q && git stash list | grep -q stash && git stash pop -q || f stash
git tag -a v1.0 -m "release 1.0" && git describe --tags > /dev/null || f tag
git commit -qam "wip" ; git reset -q --hard HEAD~1 || f reset
touch junk1 junk2; git clean -fdq || f clean
git worktree add -q $G/wt feature && git -C $G/wt log --oneline -1 > /dev/null && git worktree remove $G/wt || f worktree
git push -q origin main feature --tags || f push
git clone -q file://$G/remote.git $G/clone || f clone
cd $G/clone && echo "# from clone" >> a/os.py && git commit -qam "clone change" && git push -q origin HEAD:main || f "clone push"
cd $G/repo && git fetch -q origin && git pull -q --rebase origin main || f "fetch/pull"
git switch -q -c series && for k in 1 2 3; do echo "# series $k" >> a/json/scanner.py; git commit -qam "series $k"; done
git format-patch -q -3 -o $G/patches && git switch -q -c applied series~3 && git am -q $G/patches/*.patch || f "format-patch/am"
git switch -q main
git archive --format=tar.gz -o $G/repo.tgz HEAD a/json && [ -s $G/repo.tgz ] || f archive
git rev-list --all --objects | wc -l > /dev/null; git count-objects -v > /dev/null
git gc -q && git fsck --no-progress > /dev/null 2>&1 || f "gc/fsck"
git clone -q --depth 1 file://$G/remote.git $G/shallow || f "shallow clone"
cd /; rm -rf $G
echo git-train-ok
