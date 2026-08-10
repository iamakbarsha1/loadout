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

Dry-run first (writes nothing, shows exactly what will change):

```bash
scripts/install.sh guardrails
```

Apply it:

```bash
scripts/install.sh guardrails --apply
```

Remove it:

```bash
scripts/install.sh --remove guardrails
```

For plugin bundles (`lazy-mode`), the installer prints the `/plugin` commands to
paste into Claude Code. Requires `jq`. Every change to `settings.json` /
`CLAUDE.md` is backed up (`*.loadout.bak.*`) and wrapped in `loadout:` markers so
`--remove` is clean. macOS/Linux only.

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
</content>
</invoke>
