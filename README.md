# loadout

The Claude Code setup I actually run: skills, plugins, hooks, and config,
packaged so you can browse and install it as themed bundles.

Sibling project to [whetstone](https://github.com/iamakbarsha1/whetstone)
(my failure-distilled skills), which is one of the items featured here.

## Bundles

- **lazy-mode**: `ponytail` (laziest solution that works) plus `caveman` (terse
  output). Pure Claude Code plugins.
- **guardrails**: a PreToolUse hook that blocks dangerous git commands plus a
  CLAUDE.md anti-slop writing rule. Installed by the merge installer.

## Install a bundle

Bundles are addressed as `<handle>/<bundle>`. Dry-run first (writes nothing, shows the plan):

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

## Contribute your own setup

`submit` publishes your Claude Code config as a new `contributors/<handle>/` in
one flow. Secrets never leave your machine — it scrubs a **copy**, shows you the
redaction diff, and waits for your `y` before writing anything.

```bash
python3 scripts/submit.py                      # pick items from ~/.claude, review, PR
python3 scripts/submit.py --print              # same, but print a browser PR URL (no gh)
python3 scripts/submit.py add ~/.claude/CLAUDE.md --category config --id claude-md
```

What it does: discover items in `~/.claude` → you pick → it stages a **copy**
(never touches your `~/.claude`) → scrubs the copy → shows the diff and any
advisory findings → you confirm → lands under `contributors/<handle>/` →
opens a PR with `gh`, or prints a compare URL. Re-running updates the same
branch/PR, never a duplicate.

The client-side scrub runs in **community mode** (`scrub.py --community
--handle <you>`): your own handle is preserved as attribution, and two shapes
that are almost always legitimate content — full git SHAs and `data:` URI
payloads — are left intact and flagged advisory instead of mangled.

**Ceiling:** community mode is *advisory UX*, not the security boundary. A real
40/64-char lowercase-hex secret, or one smuggled as a data-URI payload, is left
intact client-side. That is safe only because CI re-scrubs every PR in **strict**
mode (which redacts those fatally) and a human reviews before merge. `submit`
still hard-refuses on any other secret-shape survivor.

## How the catalog is kept honest (for me)

Content is synced from my `~/.claude` and scrubbed before publish, never
committed raw:

```bash
scripts/sync-scrub.sh      # copy allowlisted files -> staging/, redact, stop
# then review staging/ by hand and copy what's clean into catalog/
```

The scrubber is fail-closed: any surviving secret shape aborts the run. Real
values live only in a gitignored `.secrets-denylist` as a backstop. Only files
listed (non-`exclude`) in `sources.json` are ever synced.

## License

CC-BY-4.0.
