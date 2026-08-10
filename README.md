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
