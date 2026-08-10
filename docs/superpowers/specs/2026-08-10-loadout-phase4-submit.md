# loadout — Phase 4 spec: `submit` CLI + scrubber community mode

**Date:** 2026-08-10
**Status:** Approved. Target of the Phase 4 build.
**Parent:** `2026-08-10-loadout-platform-design.md` (roadmap row 4)

## Goal

Let a stranger publish their own Claude Code setup safely, in one flow:
pick items from `~/.claude` → scrub a **copy** (never in place) → eyeball the
redaction **diff** → confirm → land under `contributors/<handle>/` → open a PR
(`gh`, or a printed browser URL). Re-running updates the same branch/PR, never
duplicates. Ship the scrubber's **community mode** that this flow relies on.

Client scrub is **advisory UX**, not the security boundary — CI re-scrub
(strict) + human review (Phase 5) is. This phase must not weaken strict mode.

## Non-goals (Phase 4)

- CI gate (Phase 5), Astro site (Phase 6), counts/compare/remix (Phase 7).
- Cross-contributor remix. Auto-writing *good* item.md prose (we stub it; the
  human fills the "why I use it"). Windows.

---

## Part A — `scrub.py` community mode

Back-compat is a hard invariant: **`scrub.py <dir>` with no new flags is
byte-for-byte identical to today.** All existing `test-scrub.sh` cases stay
green unchanged. Community behavior is strictly opt-in.

### New CLI

```
scrub.py <dir>                              # strict (CI / sync-scrub) — UNCHANGED
scrub.py [--community] [--handle H] <dir>   # advisory (submit) mode
```

Parse flags from `sys.argv` without breaking the positional `<dir>`. Keep
exit-code contract: `0 clean | 1 secret survivor | 2 identity/advisory
survivor | 3 denylist`.

### `--handle H` — preserve own handle as attribution

The contributor's own GitHub handle is attribution they *want* public (it is
also required in their `profile.json`, so redacting it breaks the artifact).

- Any exact whole-word match of `H` is **never redacted** and **never a
  survivor**, in both `redact()` and `rescan()`.
- Other handles stay redacted: `--handle iamakbarsha1` must still redact
  `iamakbarsha0` / `iamakbarsha2` via the existing `gh-handle` pattern.
- Implement by threading a `preserve={H}` set through redact/rescan: a
  `re.sub` replacement function returns the match unchanged when
  `m.group(0) == H`; rescan skips hits whose matched span equals `H`.

### `--community` — advisory false-positive relief

Two shapes are overwhelmingly legitimate content, not secrets. In community
mode they are **left intact** (redacting a git SHA corrupts a real reference)
and reported as **advisory** (klass `identity`, non-fatal exit 2, waivable),
so the run does not hard-abort and the human confirms them in the diff:

- **git-SHA-length hex:** a full lowercase hex SHA — `\b[0-9a-f]{40}\b`
  (SHA-1) or `\b[0-9a-f]{64}\b` (SHA-256). NOT redacted; reported advisory.
  Anything shorter/mixed-case (e.g. the 24-char `deadbeef…` in the strict
  fixture) is unaffected — it is not SHA-shaped, so it stays fatally redacted
  even in community mode.
- **data-URI base64:** the payload inside `data:<mime>;base64,<payload>`
  (`data:[^;,\s]*;base64,[A-Za-z0-9+/]+={0,2}`). The payload is NOT redacted;
  reported advisory. Everything outside a data-URI is unaffected.

Strict mode (no `--community`) still fatally redacts both shapes exactly as
today. Implement community relief as a post-filter on classification, not by
editing the strict patterns:

- In community mode, before `redact()`, record the char spans of git-SHA and
  data-URI matches; a `redact` replacement that would rewrite a byte inside a
  recorded span leaves it intact. Equivalent simpler approach: run
  `redact()`/`rescan()` with a `community` flag that (a) skips the
  git-sha/data-uri spans during substitution and (b) downgrades any
  `base64-blob`/`long-hex`/`high-entropy` survivor whose span is a git-sha or
  sits inside a data-URI from `secret` → `identity`.

### Accepted ceiling (state it loudly in code + README)

In community/advisory mode a real 40/64-char lowercase-hex secret, or a secret
smuggled as a data-URI payload, is left intact client-side. This is
acceptable **only** because (1) community mode is client-side advisory, (2)
strict CI re-scrub (Phase 5) redacts them fatally, and (3) a human reviews
every PR. `# ponytail: advisory ceiling — strict CI re-scrub is the boundary`.

### Tests (`test-scrub.sh`, additive — do not alter existing cases)

Append community-mode cases:
- `--handle alice`: a fixture containing `alice` and `iamakbarsha1` →
  `alice` survives verbatim, `iamakbarsha1` is redacted. Exit 0/2 (not 1).
- `--community`: a 40-char lowercase hex SHA and a `data:image/png;base64,…`
  blob are **present verbatim** after the run (not redacted) and the run does
  not exit 1; the same fixture in strict mode redacts both (exit non-zero or
  placeholders present).
- Regression: the full existing red-team fixture run in **strict** mode still
  exits 0 with every listed leak gone (existing case, must not change).

---

## Part B — `scripts/submit.py`

Python 3 (3.10, stdlib only — no pip deps). Invoked `python3
scripts/submit.py`, matching `install.sh`/`scrub.py`. No fake `loadout`
binary. Structure = pure, testable core + a thin interactive shell.

### Commands

```
python3 scripts/submit.py [--handle H] [--print] [--yes] [--bundle NAME]
        # interactive: discover ~/.claude → pick → stage → scrub-copy → diff
        # → confirm → land under contributors/<handle>/ → branch + PR
python3 scripts/submit.py add <src> --category CAT --id ID [--handle H] [--staging DIR]
        # non-interactive: stage ONE item from a ~/.claude path (scriptable/testable)
python3 scripts/submit.py --help
```

Env for tests: `LOADOUT_ROOT` (repo root), `CLAUDE_HOME` (source of items),
`GH` (path to a mock `gh`), `SUBMIT_STAGING` (fixed staging dir).

### Never-in-place invariant (load-bearing)

- Items are only ever **read** from `~/.claude`; submit never opens a
  `$CLAUDE_HOME/*` path for writing.
- Scrubbing happens only inside a `tempfile.mkdtemp()` staging tree that
  mirrors `contributors/<handle>/`. `scrub.py` is never pointed at
  `$CLAUDE_HOME` nor at the live `<repo>/contributors/`.
- The live `contributors/<handle>/` is written **only after** confirm, by
  copying the already-scrubbed staging content in.

### Handle resolution

`--handle H` → else `gh api user --jq .login` → else error with a clear
message. The handle names `contributors/<handle>/` and (Phase 5) must equal
the PR author, so it must be the GitHub login.

### Discovery (hybrid: full `~/.claude` scan + curated + `add`)

Walk `$CLAUDE_HOME` and classify candidates by category; present a grouped,
numbered multi-select picker (space toggles, enter confirms):

- **config:** top-level publishable files — `*.md`, `*.json`, `*.sh` at
  `$CLAUDE_HOME` root, MINUS a hard exclude denylist (`.credentials.json`,
  `.claude.json`, `history.jsonl`, `*.log`, `*.bak`, `settings.json.bak*`).
  `sources.json` `sensitivity:"exclude"` entries are also excluded.
- **skills:** each `$CLAUDE_HOME/skills/*/` dir.
- **hooks:** hook scripts under `$CLAUDE_HOME/hooks/` and hook groups in
  `settings.json` (derive `snippet.json` `event`/`matcher`/`command` from the
  settings entry, rewriting the script path to the `__HOOKDIR__/<script>`
  token).
- **mcp:** each server in `$CLAUDE_HOME/.mcp.json`.
- **plugins:** discovered plugin names under `$CLAUDE_HOME/plugins/`; on pick,
  prompt for the `add` + `install` marketplace refs (cannot be reliably
  auto-derived). `# ponytail: prompt, don't guess plugin refs`.

`submit add <src> …` bypasses the picker and stages one item — this is the
scriptable path the tests drive.

### Staging one item (`stage_item`)

Into `STG/contributors/<handle>/catalog/<category>/<id>/`:
- copy the payload (file → same name; dir → recursive);
- write a **stub `item.md`**: valid frontmatter (`name: <id>`, `category:
  <cat>`, `source-url: self`) + a `## Why I use it` prose stub
  (`<!-- one line: why this earns a slot -->`) + `## Payload` note. Must pass
  `test-catalog.sh` frontmatter rules.
- category specifics: **config** → also write `snippet.md` (the text to append
  to CLAUDE.md — the copied payload, or a pointer); **hooks** → write
  `snippet.json` (event/matcher/`__HOOKDIR__` command/script) + the script;
  **mcp** → write `mcp.json`.

### Scrub-copy + diff

1. Snapshot `STG` → `STG_orig` (copy).
2. `scrub.py --community --handle H STG` (advisory).
3. Per file, `difflib.unified_diff(STG_orig, STG)` → show only changed files.
4. Parse scrub stderr `LEAK …` lines → show advisory findings grouped
   (secret survivors block; identity/advisory findings are shown for
   confirmation).
5. **Refuse** (non-zero exit, no repo writes, no branch) if any **secret**
   (klass, exit 1) survives — a genuine secret shape the human should fix
   before publishing. Advisory (identity) findings only require the confirm.

### Confirm gate

Print the diff + findings, then require an explicit `y` on stdin (`--yes`
bypasses, for automation/tests that assert the happy path — but a dedicated
test must also exercise the interactive `n` → abort path with no writes).

### Bundle step (prompt-to-bundle)

After picking, prompt for `name` + `description`; write
`STG/contributors/<handle>/bundles/<name>.json` = `{name, description,
plugins:[{add,install}…], hooks:[id…], config:[id…]}` from the picked items.
Must pass `test-config.sh` bundle rules. `--bundle NAME` presets the name.

### Land + PR

On confirm:
1. copy `STG/contributors/<handle>/` → `<repo>/contributors/<handle>/`
   (overwrite; this is the only write into the repo);
2. `git -C <repo> checkout -B submit/<handle>`;
3. `git add contributors/<handle>` + `git commit -m "submit: <handle> …"`;
4. PR, via a pure planner `plan_pr(handle, upstream, gh_ok, print_mode,
   pr_exists) -> {mode:'create'|'update'|'print', argv|url}`:
   - **gh + auth + no existing PR:** `git push -u origin submit/<handle>`;
     `gh pr create --base main --head submit/<handle> --title … --body …`.
   - **gh + existing PR:** push (PR auto-updates); print its URL — do NOT
     create a second PR (**idempotency**).
   - **`--print` or no gh:** push (if possible); print
     `https://github.com/<owner>/<repo>/compare/main...submit/<handle>?expand=1`
     and stop — no `gh auth`, no fork pollution.

`upstream` = parse `git -C <repo> remote get-url origin` → `<owner>/<repo>`
(handle `git@host:owner/repo.git` and `https://host/owner/repo.git`, strip
`.git`).

### Idempotent re-submit

`checkout -B` resets the branch; re-copy + new commit; `gh pr create` is
skipped when a PR for the head already exists (`gh pr list --head`). Result:
same branch, same PR, updated content — never a duplicate.

### Tests (`test/test-submit.sh`, new; must join `run.sh` green)

Drive the scriptable paths with a fake `$CLAUDE_HOME`, a temp `LOADOUT_ROOT`
clone, and a **mock `gh`** on `$GH` that logs its argv:
1. `submit add` stages an item whose `item.md` passes `test-catalog.sh`
   frontmatter checks; the staged tree lives under the staging dir, and the
   source `$CLAUDE_HOME` file's mtime/content is **unchanged** (copy, not
   move; not in place).
2. **Secret refusal:** a staged file with a planted live-shape secret →
   submit exits non-zero, writes nothing into `contributors/`, creates no
   branch.
3. **Community handle-preserve:** a staged file mentioning the handle → after
   scrub-copy the handle survives verbatim in the staged (candidate) content.
4. **`--print`:** prints a `…/compare/main...submit/<handle>?expand=1` URL and
   the mock `gh pr create` is **never** called; branch may exist, no PR.
5. **PR planner:** `plan_pr` returns `create` with correct argv when no PR
   exists, `update` (no create) when one does — asserted directly.
6. **Bundle:** the written `bundles/<name>.json` passes `test-config.sh` rules
   and references the picked ids.
7. **Idempotency:** two `submit` runs → one branch `submit/<handle>`, mock
   `gh pr create` invoked at most once.

---

## Rollout / acceptance

- `bash test/run.sh` → `ALL TESTS PASSED` (existing 6 + `test-submit`).
- `scrub.py <dir>` strict output byte-identical to `main` (diff the redactor
  on a fixture).
- README documents `python3 scripts/submit.py`, the submit flow, community
  mode + its ceiling. `sync-scrub.sh` (author's existing path) stays; submit
  is the community generalization.
- Nothing pushed to `origin` / merged by the build itself — land on
  `phase-4`, human merges.

## Task breakdown (for the build workflow)

- **T1** scrub.py community mode (`--community`/`--handle`) + additive
  test-scrub cases. Adversarial review: strict mode byte-identical? own-handle
  preserved yet other handles redacted? git-sha/data-uri only downgraded in
  community mode? no new strict-mode bypass?
- **T2** submit.py (core pure fns + interactive shell + discovery + picker +
  bundle + scrub-copy/diff/confirm + land + PR planner). Review: never-in-place
  invariant, secret-refusal gate, `--print` no-PR, idempotency, handle
  resolution, valid scaffolds.
- **T3** test-submit.sh + README/docs. 
- **T4** whole-branch review vs `main` + full `run.sh` green.
