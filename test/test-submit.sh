#!/usr/bin/env bash
# Drives submit.py's scriptable paths with a fake ~/.claude, a temp repo, and a
# mock `gh` that logs its argv. No network (SUBMIT_NO_PUSH); PR state is mocked.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SUBMIT="$ROOT/scripts/submit.py"
fail() { echo "FAIL: $*" >&2; exit 1; }
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT

# --- mock gh: logs argv to $GH_LOG; PR "exists" once a marker under $GH_STATE is set.
mkdir -p "$tmp/bin"
cat > "$tmp/bin/gh" <<'MOCK'
#!/usr/bin/env bash
echo "$*" >> "$GH_LOG"
case "$1 $2" in
  "auth status") exit 0 ;;
  "api user")    echo "tester"; exit 0 ;;
  "pr list")     [ -f "$GH_STATE/pr" ] && echo "https://github.com/tester/loadout/pull/1"; exit 0 ;;
  "pr create")   touch "$GH_STATE/pr"; echo "https://github.com/tester/loadout/pull/1"; exit 0 ;;
  *) exit 0 ;;
esac
MOCK
chmod +x "$tmp/bin/gh"
export GH="$tmp/bin/gh" SUBMIT_NO_PUSH=1 LOADOUT_DENYLIST=/dev/null
export GH_LOG="$tmp/gh.log" GH_STATE="$tmp/ghstate"; mkdir -p "$GH_STATE"; : > "$GH_LOG"

# fresh git repo standing in for the loadout checkout, with a github-style origin.
new_repo() {
  local d; d="$(mktemp -d "$tmp/repo.XXXX")"
  git -C "$d" init -q
  git -C "$d" config user.email t@e.st; git -C "$d" config user.name tester
  git -C "$d" remote add origin git@github.com:tester/loadout.git
  printf '# loadout\n' > "$d/README.md"
  git -C "$d" add -A; git -C "$d" commit -qm init
  git -C "$d" branch -M main
  echo "$d"
}

# fake ~/.claude source
home="$tmp/home"; mkdir -p "$home/hooks"
printf 'commands reference, nothing secret here\n' > "$home/COMMANDS.md"

frontmatter_ok() {  # $1 = item.md
  head -1 "$1" | grep -qx -- '---' || return 1
  for k in name category source-url; do
    awk '/^---$/{n++; next} n==1' "$1" | grep -qE "^${k}:" || return 1
  done
}

# 1) `add` stages an item (valid item.md) as a COPY — source untouched, not in place.
stg1="$tmp/stg1"
before="$(shasum "$home/COMMANDS.md")"
python3 "$SUBMIT" add "$home/COMMANDS.md" --category config --id commands-ref \
  --handle tester --staging "$stg1" >/dev/null || fail "add exited non-zero"
item="$stg1/contributors/tester/catalog/config/commands-ref/item.md"
[ -f "$item" ] || fail "add did not stage item.md"
frontmatter_ok "$item" || fail "staged item.md fails frontmatter checks"
[ "$(shasum "$home/COMMANDS.md")" = "$before" ] || fail "source file mutated (not a copy)"

# 2) Secret refusal: a staged high-entropy survivor -> exit != 0, no repo write, no branch.
stg2="$tmp/stg2"; repo2="$(new_repo)"
printf 'bare token Xk7pQ2mL9wZ4rT8nB1vC3dE5f here\n' > "$home/leaky.md"
python3 "$SUBMIT" add "$home/leaky.md" --category config --id leaky \
  --handle tester --staging "$stg2" >/dev/null || fail "add(leaky) failed"
LOADOUT_ROOT="$repo2" SUBMIT_STAGING="$stg2" python3 "$SUBMIT" --handle tester --yes >/dev/null 2>&1
rc=$?
[ "$rc" != 0 ] || fail "secret survivor must make submit refuse (non-zero)"
[ -d "$repo2/contributors/tester" ] && fail "refusal must write nothing into contributors/"
git -C "$repo2" branch --list submit/tester | grep -q . && fail "refusal must create no branch"

# 3) Community handle-preserve: own handle survives verbatim; a different handle redacts.
stg3="$tmp/stg3"; repo3="$(new_repo)"
printf 'me: iamakbarsha1 pushed; not me: iamakbarsha0\n' > "$home/whoami.md"
python3 "$SUBMIT" add "$home/whoami.md" --category config --id whoami \
  --handle iamakbarsha1 --staging "$stg3" >/dev/null || fail "add(whoami) failed"
LOADOUT_ROOT="$repo3" SUBMIT_STAGING="$stg3" python3 "$SUBMIT" \
  --handle iamakbarsha1 --yes --print >/dev/null 2>&1 || fail "clean submit(print) should exit 0"
landed="$repo3/contributors/iamakbarsha1/catalog/config/whoami"
grep -rq 'iamakbarsha1' "$landed" || fail "own handle should survive scrub verbatim"
grep -rq 'iamakbarsha0' "$landed" && fail "a different handle must still be redacted"

# 4) --print: prints the compare URL and NEVER calls `gh pr create`.
stg4="$tmp/stg4"; repo4="$(new_repo)"; : > "$GH_LOG"
python3 "$SUBMIT" add "$home/COMMANDS.md" --category config --id commands-ref \
  --handle tester --staging "$stg4" >/dev/null || fail "add(4) failed"
out="$(LOADOUT_ROOT="$repo4" SUBMIT_STAGING="$stg4" python3 "$SUBMIT" --handle tester --yes --print 2>&1)"
echo "$out" | grep -q 'compare/main\.\.\.submit/tester?expand=1' \
  || fail "--print must print the compare URL"
grep -q 'pr create' "$GH_LOG" && fail "--print must never call gh pr create"

# 5) plan_pr: create (with argv) when no PR; update (no create) when one exists.
py() { PYTHONPATH="$ROOT/scripts" python3 -c "$1"; }
m="$(py 'import submit,json; print(submit.plan_pr("h","o/r",True,False,False)["mode"])')"
[ "$m" = create ] || fail "plan_pr no-PR should be create, got $m"
py 'import submit; a=submit.plan_pr("h","o/r",True,False,False)["argv"]; assert a[:5]==["pr","create","--base","main","--head"] and a[5]=="submit/h", a' \
  || fail "plan_pr create argv wrong"
m="$(py 'import submit; p=submit.plan_pr("h","o/r",True,False,True); print(p["mode"], "argv" in p)')"
[ "$m" = "update False" ] || fail "plan_pr existing-PR should be update with no argv, got: $m"

# 6) Bundle: `add --bundle` writes a bundle passing test-config rules, referencing the id.
stg6="$tmp/stg6"
python3 "$SUBMIT" add "$home/COMMANDS.md" --category config --id commands-ref \
  --handle tester --staging "$stg6" --bundle mybundle --bundle-desc "my picks" >/dev/null \
  || fail "add --bundle failed"
bj="$stg6/contributors/tester/bundles/mybundle.json"
[ -f "$bj" ] || fail "bundle json not written"
jq -e 'has("name") and has("description") and (.plugins|type=="array") and (.hooks|type=="array") and (.config|type=="array")' "$bj" >/dev/null \
  || fail "bundle missing required keys"
jq -e '.config | index("commands-ref")' "$bj" >/dev/null || fail "bundle config[] must reference the picked id"

# 7) Idempotency: two submits -> one branch, gh pr create called at most once.
stg7="$tmp/stg7"; repo7="$(new_repo)"; : > "$GH_LOG"; rm -f "$GH_STATE/pr"
python3 "$SUBMIT" add "$home/COMMANDS.md" --category config --id commands-ref \
  --handle tester --staging "$stg7" >/dev/null || fail "add(7) failed"
for run in 1 2; do
  LOADOUT_ROOT="$repo7" SUBMIT_STAGING="$stg7" python3 "$SUBMIT" --handle tester --yes >/dev/null 2>&1 \
    || fail "idempotent submit run $run should exit 0"
done
n="$(git -C "$repo7" branch --list submit/tester | grep -c .)"
[ "$n" = 1 ] || fail "expected exactly one submit/tester branch, got $n"
creates="$(grep -c 'pr create' "$GH_LOG")"
[ "$creates" -le 1 ] || fail "gh pr create must run at most once, ran $creates"
[ "$creates" = 1 ] || fail "first submit should have created the PR once"

echo "PASS: test-submit"
