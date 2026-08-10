---
name: rtk-rewrite
category: hook
source-url: self
bundles: []
---

## Why I use it
A PreToolUse hook that transparently rewrites shell commands to route through a
token-optimizing CLI proxy (shown here as `<CLI_PROXY>`) — cutting tokens on
routine dev operations with zero prompt overhead. Display-only: it depends on a
private CLI, so it isn't wired into a bundle.

## Payload
See `rtk-rewrite.sh` in this folder (scrubbed). A clean example of the
delegating-PreToolUse-hook pattern even if you don't run the same proxy.
