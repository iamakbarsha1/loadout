# loadout — Phase 3 Implementation Plan (PART 2 of 2)

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:subagent-driven-development or superpowers:executing-plans. Do PART 1 (Task 1) first. Global Constraints + File Structure from PART 1 apply verbatim.

---

## Task 2: Collision-isolation test (proves the namespacing)

**Files:**
- Create: `test/test-collision.sh`

**Interfaces:**
- Consumes: the handle-aware `install.sh` + `LOADOUT_ROOT` override (Task 1). Produces: proof that two contributors shipping an identically-named hook/config can be installed together and uninstalled independently — the core defect the namespacing fixes.

- [ ] **Step 1: Write the failing test** — `test/test-collision.sh`

```bash
#!/usr/bin/env bash
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail() { echo "FAIL: $*" >&2; exit 1; }
root="$(mktemp -d)"; home="$(mktemp -d)"
trap 'rm -rf "$root" "$home"' EXIT
mkdir -p "$root/contributors"
cp -r "$REPO/contributors/iamakbarsha1" "$root/contributors/iamakbarsha1"
cp -r "$REPO/contributors/iamakbarsha1" "$root/contributors/demo"   # same ids under a 2nd handle
export CLAUDE_HOME="$home"
printf '{}\n' > "$home/settings.json"; printf '# CLAUDE.md\n' > "$home/CLAUDE.md"

# Install the SAME bundle (identical hook + config ids) from two contributors.
LOADOUT_ROOT="$root" bash "$REPO/scripts/install.sh" iamakbarsha1/guardrails --apply >/dev/null
LOADOUT_ROOT="$root" bash "$REPO/scripts/install.sh" demo/guardrails --apply >/dev/null

# Both present, tagged per handle; scripts isolated in per-handle dirs.
jq -e '.hooks.PreToolUse|map(select(._loadout=="iamakbarsha1:guardrails"))|length==1' "$home/settings.json" >/dev/null || fail "iamakbarsha1 group missing"
jq -e '.hooks.PreToolUse|map(select(._loadout=="demo:guardrails"))|length==1' "$home/settings.json" >/dev/null || fail "demo group missing"
[ -x "$home/hooks/loadout/iamakbarsha1/block-dangerous-git.sh" ] || fail "iamakbarsha1 hook script missing"
[ -x "$home/hooks/loadout/demo/block-dangerous-git.sh" ] || fail "demo hook script missing"
grep -qF 'loadout:iamakbarsha1:guardrails:stop-slop' "$home/CLAUDE.md" || fail "iamakbarsha1 config missing"
grep -qF 'loadout:demo:guardrails:stop-slop' "$home/CLAUDE.md" || fail "demo config missing"

# Remove ONE contributor's bundle — the other must be entirely untouched.
LOADOUT_ROOT="$root" bash "$REPO/scripts/install.sh" --remove iamakbarsha1/guardrails >/dev/null
jq -e '(.hooks.PreToolUse//[])|map(select(._loadout=="iamakbarsha1:guardrails"))|length==0' "$home/settings.json" >/dev/null || fail "iamakbarsha1 group not removed"
jq -e '.hooks.PreToolUse|map(select(._loadout=="demo:guardrails"))|length==1' "$home/settings.json" >/dev/null || fail "demo group WRONGLY stripped (collision bug)"
[ -f "$home/hooks/loadout/iamakbarsha1/block-dangerous-git.sh" ] && fail "iamakbarsha1 hook script not removed"
[ -x "$home/hooks/loadout/demo/block-dangerous-git.sh" ] || fail "demo hook script WRONGLY deleted (collision bug)"
grep -qF 'loadout:iamakbarsha1:guardrails:stop-slop' "$home/CLAUDE.md" && fail "iamakbarsha1 config not removed"
grep -qF 'loadout:demo:guardrails:stop-slop' "$home/CLAUDE.md" || fail "demo config WRONGLY removed (collision bug)"

echo "PASS: test-collision"
```

- [ ] **Step 2: Run it — verify it passes**

Run: `bash test/test-collision.sh`
Expected: PASS — `PASS: test-collision`. (Task 1's per-handle marker + per-handle hook dir + tag-filtered remove make this green. If it fails, the collision defect is present — fix the dedup/marker/remove logic in `install.sh`, not the test.)

- [ ] **Step 3: Run the whole suite**

Run: `bash test/run.sh`
Expected: `ALL TESTS PASSED`.

- [ ] **Step 4: Commit**

```bash
git add test/test-collision.sh
git commit -m "test: per-handle uninstall isolation (two contributors, identical ids)"
```

---

## Task 3: README + final verification

**Files:**
- Modify: `README.md`

**Interfaces:** Consumes everything; documents the new addressing. Produces the updated front door.

- [ ] **Step 1: Update `README.md`**

Change the install examples to the `<handle>/<bundle>` form and add a contributors note. Replace the "Install a bundle" section body with:

```markdown
## Install a bundle

Bundles are addressed as `<handle>/<bundle>`. Dry-run first (writes nothing — shows the plan):

```bash
scripts/install.sh iamakbarsha1/guardrails
```

Apply it:

```bash
scripts/install.sh iamakbarsha1/guardrails --apply
```

Remove it:

```bash
scripts/install.sh --remove iamakbarsha1/guardrails
```

Every contributor's items live under `contributors/<handle>/`. Installs are namespaced
per contributor: markers and copied hook scripts carry the handle, so two people can ship
an identically-named hook and you can install or remove each independently. Requires `jq`;
every change to `settings.json` / `CLAUDE.md` is backed up and reversible. macOS/Linux only.
```

- [ ] **Step 2: De-slop the README**

Run the `humanizer` skill on `README.md` and apply its edits (standing rule). Keep it terse.

- [ ] **Step 3: Final verification**

Run: `bash test/run.sh`
Expected: `ALL TESTS PASSED`.

Real dry-run smoke check (safe — writes nothing):
Run: `scripts/install.sh iamakbarsha1/lazy-mode`
Expected: prints the four `/plugin …` lines, no file changes.

- [ ] **Step 4: Commit**

```bash
git add README.md
git commit -m "docs: README — <handle>/<bundle> addressing + per-contributor namespacing"
```

---

## Self-Review (run against the Phase 3 spec before declaring done)

**1. Spec coverage:**
- `contributors/<handle>/` layout + migration → Task 1 (git mv + profile.json).
- `profile.json` schema + `handle==dirname` → Task 1 (test-config validates).
- Namespaced identity (`<handle>/<bundle>` addressing, `loadout:<handle>:<bundle>:<id>`, `_loadout:"<handle>:<bundle>"`, per-handle hook dir) → Task 1 installer + test-install asserts each.
- Per-handle uninstall isolation → Task 2 collision test.
- Preserved installer guarantees (dry-run, backup, idempotent, byte-exact remove, jq, CLAUDE_HOME) → carried in Task 1's installer; test-install asserts them.
- `LOADOUT_ROOT` override → Task 1 (used by Task 2).
- README addressing → Task 3.
- Non-goals (CLI, scrub community mode, CI, site) → untouched.

**2. Placeholder scan:** only intentional token is `__HOOKDIR__` (expanded by `apply_hook`, now to the per-handle dir; asserted expanded in test-install). No TBD/TODO.

**3. Type/name consistency:** marker format `loadout:<handle>:<bundle>:<id>` identical in `begin_marker`/`end_marker`/test greps; `_loadout` tag `"<handle>:<bundle>"` written by `apply_hook`, filtered by `remove_hook`, asserted by both tests; hook dedup key is the per-handle path `$HOOKDIR/$script` (handle-scoped, so cross-contributor dedup can't false-positive); addressing split `${REF%%/*}` / `${REF#*/}` guarded by the `"$HANDLE/$BUNDLE" = "$REF"` check (rejects multi-slash / missing part).

**4. Ambiguity:** bundle-internal item refs stay local ids (resolved under the addressed handle's catalog); cross-contributor refs are explicitly out of scope until Phase 7.

Fix any gaps inline.

## Execution Handoff

1. **Subagent-Driven (recommended)** — fresh subagent per task + review (superpowers:subagent-driven-development).
2. **Inline** — executing-plans with checkpoints.
