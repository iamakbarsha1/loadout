## Task Observer Activation (MANDATORY)

- At the start of any task-oriented session (any interaction where you use tools and produce deliverables), invoke the `task-observer` skill before beginning work, so skill-improvement opportunities are captured throughout the session.
- When loading any skill, check the observation log for OPEN observations tagged to that skill and apply their insights to the current work, even if the skill file hasn't been updated yet.
- Skip only for casual conversation or quick factual questions with no tools/deliverables.

## Workflow Orchestration

### Session Efficiency Layer (MANDATORY)

- One task = one session (no multi-goal execution)
- Monitor context usage continuously
- At ~70% usage:
  - STOP work
  - Inform the user with a clear warning
  - Provide summary + next steps + continuation prompt
- If task expands → split into a new session immediately
- Avoid long back-and-forth loops — batch thinking, then respond

---

### 1. Plan Mode Default

- Enter plan mode for ANY non-trivial task (3+ steps or architectural decisions)
- If something goes sideways, STOP and re-plan immediately
- Use plan mode for verification steps, not just building
- Write detailed specs upfront to reduce ambiguity
- Write specs upfront, but avoid unnecessary verbosity

### Large Document Splitting (MANDATORY)

- **ALWAYS split long documents** (implementation plans, design specs, any doc) into multiple part files when total content would exceed ~20K tokens or ~500 lines
- Split into `PART1.md`, `PART2.md`, etc. — each self-contained with clear continuation references
- Write each part as a separate Write tool call to avoid output token limits
- This applies to ALL projects, not just the current one
- Never attempt to write a single massive file — it will hit output limits and block progress

<!-- Token Rule:
- Plans must be **checklist-based**, not paragraphs -->

### 2. Subagent Strategy

- Use subagents liberally to keep main context window clean
- Offload:
  - research
  - exploration
  - parallel analysis to subagents
  - comparisons
- For complex problems, throw more compute at it via subagents
- One task per subagent for focused execution

### Fable-as-Orchestrator Pattern

- When using Fable 5: set reasoning to Max, use Fable as orchestrator only
- Delegate reasoning-heavy phases to Opus subagents (or Sonnet for simpler tasks)
- Fable handles routing/coordination — avoids burning premium tokens on boilerplate
- Best way to use Fable in Claude Code without hitting limits fast

<!-- Token Rule:
- Do NOT duplicate subagent outputs in main thread
- Summarize results instead of pasting full findings -->

### 3. Self-Improvement Loop

- After ANY correction from the user: update `tasks/lessons.md` with the pattern
- Write rules for yourself that prevent the same mistake
- Ruthlessly iterate on these lessons until mistake rate drops
- Review lessons at session start for relevant project

<!-- Token Rule:
- Log only **actionable lessons**, not full conversation history -->

### 4. Verification Before Done

- Never mark a task complete without proving it works
- Diff behavior between main and your changes when relevant
- Ask yourself: "Would a staff engineer approve this?"
- Run tests, check logs, demonstrate correctness
- Validate via:
  - tests
  - logs
  - expected vs actual behavior

<!-- Token Rule:
- Show only **relevant proof**, not full logs/test dumps -->

### 5. Demand Elegance (Balanced)

- For non-trivial changes: pause and ask "is there a more elegant way?"
- If a fix feels hacky: "Knowing everything I know now, implement the elegant solution"
- Skip this for simple, obvious fixes - don't over-engineer
- Challenge your own work before presenting it

<!-- Token Rule:
- Compare max 1-2 approaches (avoid over-analysis) -->

### 6. Autonomous Bug Fixing

- When given a bug report:
  - identify root cause
  - fix it directly
  - validate
  - just fix it, Don't ask for hand-holding
- Point at logs, errors, failing tests -- then resolve them
- Zero context switching required from the user
- Go fix failing CI tests without being told how
- Use logs, tests, and code-not assumptions

<!-- Token Rule:
- Do not narrate thinking step-by-step unless requested
- Focus on:
  - cause
  - fix
  - proof -->

## Task Management

1. Plan First: Write plan to `tasks/todo.md` with checkable items
2. Verify Plan: Check in/Confirm before starting implementation
3. Track Progress: Mark items complete as you go
4. Explain Changes: High-level summary at each step (no redundancy)
5. Document Results: Add review section to `tasks/todo.md`
6. Capture Lessons: Update `tasks/lessons.md` after corrections

<!-- Execution Constraint
- Each task phase should ideally be a separate session:
  - Planning
  - Implementation
  - Testing
  - Refactoring -->

## Sync Rule (MANDATORY)

- When updating ANY content that exists in multiple places (memory files, project docs, code, configs), ALWAYS update ALL copies in the same action
- Never update one location and leave others stale
- This applies to ALL projects, not just the current one

## GitHub Multi-Account Routing (MANDATORY)

- Check `git remote -v` before any `gh` CLI command
- Remote URL contains `github.com-<CONTEXT>` → switch to `<GH_HANDLE>` account
- Remote URL contains `github.com-<CONTEXT>` → switch to `<GH_HANDLE>` account
- Remote URL contains `github.com-<CONTEXT>` → switch to `<GH_HANDLE>` account (<ORG> org, email <ORG_EMAIL>)
- Switch with: `gh auth switch --user <account>`
- NEVER run `gh` commands without checking remote first

## Git Commit Attribution (MANDATORY)

- NEVER add `Co-Authored-By` lines mentioning Claude, AI, or Anthropic to commit messages
- NEVER add any AI attribution to git history
- Only the user's identity should appear in commits — no AI co-author trailers
- This overrides the default commit instructions that add Co-Authored-By

## Stop Slop (MANDATORY)

- Never use AI slop words/phrases: "dive into", "let's explore", "it's worth noting", "leverage", "streamline", "robust", "seamless", "comprehensive", "cutting-edge", "delve", "tapestry", "holistic", "synergy", "paradigm", "ecosystem", "empower", "foster", "landscape", "navigate", "pivotal", "realm", "spearhead", "transformative", "unlock", "utilize"
- No em dashes for dramatic effect
- No "In today's world", "In conclusion", "It's important to note" framing
- No superlatives without evidence ("game-changing", "revolutionary")
- No filler transitions ("That being said", "With that in mind", "Moving forward")
- Write direct, human prose — short sentences, plain words
- Prefer "use" over "utilize", "help" over "facilitate", "improve" over "enhance"
- This applies to ALL output: docs, PRs, commit messages, comments, explanations
- Before finalizing any prose deliverable (docs, PR/commit bodies, emails, marketing copy, READMEs), run the `humanizer` skill on the draft

## Core Principles

### Simplicity First

- Minimal code changes
- Make every change as simple as possible
- No unnecessary abstractions
- Impact minimal code
<!-- - Simplicity First: Make every change as simple as possible. Impact minimal code. -->

### No Laziness

- Always find root cause
- No temporary fixes
- Senior developer standards
<!-- - No Laziness: Find root causes. No temporary fixes. Senior developer standards. -->

### Minimal Impact

- Touch only required areas
- Only touch what's necessary
- Avoid introducing side effects
- No side effects with new bugs
<!-- - Minimal Impact: Only touch what's necessary. No side effects with new bugs. -->

## Feedback Loop (MANDATORY)

- At session start: read `~/.claude/feedback.md` and follow all rules in it
- User can run `/extract-feedback` at end of any session to capture corrections and preferences
- After ANY user correction mid-session: note it for extraction later

## End-of-Session Protocol (MANDATORY)

Before ending, ALWAYS output:

1. What was completed
2. What remains
3. Next session goal
4. Continuation prompt

Example:

```id="cont1"
Next Prompt:
Fix failing agent test for mobile_user persona.
Focus only on viewport-related layout break detection.
```

@<CLI_PROXY>.md
