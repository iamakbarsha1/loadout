# loadout — community platform design (north star)

**Date:** 2026-08-10
**Status:** Approved direction (brainstorming + 4-lens adversarial red-team). Supersedes the single-user framing.

## Vision

Turn loadout from a single-user showcase into **the place to share and discover Claude Code setups** — safely, and installable in one command. The novel primitive already shipped: a fail-closed **scrubber** (share real config without leaking secrets) + a dry-run-default **bundle installer**.

## Decisions (after red-teaming all 4 subsystems)

| Subsystem | Decision | Why (red-team) |
|---|---|---|
| **Data model** | **Monorepo**, content in-repo under `contributors/<handle>/`. NOT a registry. | Only layout where a green CI check == a verified artifact. Registry/submodules break the trust gate via TOCTOU on mutable upstreams. |
| **Identity** | Item id = `<handle>/<category>/<id>` everywhere; installer marker `loadout:<handle>:<bundle>:<id>`; hook scripts land in `~/.claude/hooks/loadout/<handle>/`. CI: handle must equal `pull_request.user.login`, PR may only touch its own dir. | Bare ids collide across contributors; a handle-less `--remove` can strip another contributor's identically-named hook; PR defacement of a rival's item. |
| **Trust gate** | **No auto-merge.** Every PR is human-reviewed; CI only annotates (fail-closed scrub + structural allowlist + a **capability report**: network/eval/secret-path/`skipDangerousModePermissionPrompt`/added-marketplace). Never `pull_request_target`; never execute submitted code in CI; pin MCP refs (reject `@latest`); fuzzy-match ids for typosquats. | `scrub.py` guards secrets *leaving*, not malice *entering*. Auto-merging installable hooks/MCP/CLAUDE.md = a malware channel; first incident is catastrophic. At solo/~20-item scale, auto-merge solves a throughput problem that doesn't exist. |
| **Submission** | Python `loadout submit`: scrub a **copy** (never `~/.claude` in place), show the redaction **diff**, human confirms, then PR. `gh` happy-path; degrade to `--print` (prefilled browser PR URL, no `gh auth`, no fork pollution). Idempotent (update existing PR). Client scrub is **advisory UX**, not the security boundary. | Client scrub is attacker-controlled; the boundary is CI re-scrub + human review. In-place scrub would corrupt the live config. gh-only is an onboarding wall. |
| **Site** | **Astro → GitHub Pages + GoatCounter** (islands only for compare/remix + search). NOT Next.js/Vercel. **Sanitize/escape** community markdown (stored-XSS). | No feature needs SSR/ISR/edge/serverless. Reuses the existing free stack; Next adds a second vendor + React runtime + the largest npm tree on a trust-branded project. |
| **Counts** | **Cosmetic only.** Views (GoatCounter) baked for lists, live on detail; optional "reported installs" ping on `--apply`, labeled honestly. **Never rank or gate on counts.** | Unauthenticated, forgeable by a scripted loop; any ranking built on them is gamed day one. |

### Accepted ceilings / risks (stated, not hidden)
- Content + any scrub miss is **permanent in shared git history** (ToS must say submission = permanent public history; identity-class scrub findings route through a human, never silent auto-merge).
- Claude Code hooks run with the user's full privileges — **no sandbox**. The honest defense is: human review of every executable payload + `install.sh` dry-run default + a printed capability report + an "unverified / runs code on your machine" badge until reviewed.
- Scrubber needs a **community mode** before public submissions (Phase 4): fix false positives (git-SHA-length hex, data-URIs) via the advisory diff + easy waiver, and **preserve the contributor's own handle** as attribution (don't redact it).

## Roadmap

| Phase | Delivers |
|---|---|
| **3 — Multi-user foundation** *(this cycle)* | `contributors/<handle>/` restructure, `profile.json` schema, namespaced item identity, handle-aware installer + marker + per-handle hook dir, migrate the existing author, counts kept out of git. Pure git; no site/CLI/CI yet. |
| **4 — `loadout submit` CLI** | Client-side scrub-a-copy + redaction-diff + confirm; `gh` PR with `--print` browser fallback; idempotent; scrubber community mode. |
| **5 — CI annotation gate** | Actions: fail-closed scrub + structural allowlist (own-dir-only, never touch `scrub.py`/`install.sh`/`.github`) + capability report + typosquat check. No auto-merge. |
| **6 — Astro site** | Contributor profiles, browse + tag filter + client search, sanitized markdown, stable ids + tombstones. |
| **7 — Social layer** | Cosmetic counts (views + reported installs), compare-two-setups diff, remix (fork a bundle → prefilled PR). |

Each phase ships something usable. 3–5 = "strangers can safely contribute." 6–7 = the UI.
