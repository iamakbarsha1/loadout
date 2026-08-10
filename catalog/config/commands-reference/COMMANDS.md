# Claude Code — Personal Command Reference

## GSD Workflow Commands (Most Used)

| Command | What it does |
|---------|-------------|
| `/gsd:next` | Auto-advance to the next logical step |
| `/gsd:progress` | Check project progress, show context, route to next action |
| `/gsd:execute-phase` | Execute all plans in a phase (wave-based parallelization) |
| `/gsd:plan-phase <N>` | Create detailed PLAN.md for a phase |
| `/gsd:discuss-phase <N>` | Gather context before planning (use --auto to skip questions) |
| `/gsd:verify-work` | Validate built features via conversational UAT |
| `/gsd:ship` | Create PR, run review, prepare for merge |
| `/gsd:quick` | Execute a quick task (atomic commits, state tracking, no subagents) |
| `/gsd:fast` | Execute a trivial inline task (zero overhead) |
| `/gsd:stats` | Show project statistics — phases, plans, git metrics, timeline |
| `/gsd:help` | Show all available GSD commands |

## GSD Planning & Phase Management

| Command | What it does |
|---------|-------------|
| `/gsd:add-phase` | Add a new phase to end of current milestone |
| `/gsd:insert-phase` | Insert urgent work as decimal phase (e.g., 17.1) between existing phases |
| `/gsd:remove-phase` | Remove a future phase and renumber subsequent ones |
| `/gsd:research-phase` | Research how to implement a phase (standalone) |
| `/gsd:add-backlog` | Add idea to backlog parking lot (999.x numbering) |
| `/gsd:review-backlog` | Review and promote backlog items to active milestone |

## GSD Session & Context

| Command | What it does |
|---------|-------------|
| `/gsd:resume-work` | Resume from previous session with full context restoration |
| `/gsd:pause-work` | Create context handoff when pausing mid-phase |
| `/gsd:session-report` | Generate session report with token usage + work summary |
| `/gsd:audit-uat` | Cross-phase audit of all outstanding UAT items |
| `/gsd:health` | Diagnose planning directory health and optionally repair |
| `/gsd:check-todos` | List pending todos and select one to work on |

## GSD Milestone Management

| Command | What it does |
|---------|-------------|
| `/gsd:new-milestone` | Start new milestone cycle |
| `/gsd:audit-milestone` | Audit milestone completion against original intent |
| `/gsd:complete-milestone` | Archive completed milestone and prepare for next version |
| `/gsd:milestone-summary` | Generate comprehensive project summary for onboarding |
| `/gsd:cleanup` | Archive accumulated phase directories from completed milestones |

## Superpowers Skills (invoke via Skill tool)

| Skill | When to use |
|-------|-------------|
| `superpowers:brainstorming` | Before any feature/component creation |
| `superpowers:writing-plans` | Before touching code on multi-step tasks |
| `superpowers:executing-plans` | When running a written plan in a new session |
| `superpowers:test-driven-development` | Before writing any implementation code |
| `superpowers:systematic-debugging` | When encountering any bug or test failure |
| `superpowers:verification-before-completion` | Before claiming work is done / before PRs |
| `superpowers:requesting-code-review` | After completing features or before merging |
| `superpowers:dispatching-parallel-agents` | When 2+ independent tasks can run in parallel |
| `superpowers:finishing-a-development-branch` | When implementation is complete, deciding how to integrate |
| `superpowers:using-git-worktrees` | Before feature work needing isolation |

## claude-mem Commands (when re-enabled)

| Skill | When to use |
|-------|-------------|
| `claude-mem:mem-search` | Search past decisions, bugs, and research from previous sessions |
| `claude-mem:make-plan` | Create phased implementation plan with documentation discovery |
| `claude-mem:do` | Execute a phased plan using subagents |
| `claude-mem:smart-explore` | Token-optimized structural code search using AST parsing |
| `claude-mem:timeline-report` | Generate narrative report of full project development history |

### claude-mem Configuration (~/.claude-mem/settings.json)

| Key | Default | Recommended | Effect |
|-----|---------|-------------|--------|
| `CLAUDE_MEM_CONTEXT_OBSERVATIONS` | `50` | `10` | Observations loaded per session (~500t per observation) |
| `CLAUDE_MEM_CONTEXT_SESSION_COUNT` | `10` | `10` | Max sessions shown in index |
| `CLAUDE_MEM_CONTEXT_FULL_COUNT` | `0` | `0` | Full narrative load count (keep 0 = index only) |
| `CLAUDE_MEM_CONTEXT_SHOW_SAVINGS_PERCENT` | `true` | `true` | Show compression savings % |

Token cost at different observation counts:
- 50 observations = ~25,000 tokens (current default — expensive)
- 10 observations = ~5,000 tokens (lean — recommended if re-enabling)
- 5 observations  = ~2,500 tokens (minimal)

### Re-enable claude-mem (disabled by default)

Option A — Re-enable with lean 10-observation limit (balanced):
1. Edit ~/.claude-mem/settings.json: set "CLAUDE_MEM_CONTEXT_OBSERVATIONS" to "10"
2. Edit ~/.claude/settings.json: set "claude-mem@thedotmack" to true
3. Restart Claude Code

Option B — Re-enable for one session only (deep research):
1. Edit ~/.claude/settings.json: set "claude-mem@thedotmack" to true
2. Restart, do your research session
3. Edit back to false when done

## Claude Code Native Commands

| Command | What it does |
|---------|-------------|
| `/clear` | Clear conversation context (start fresh, keep files) |
| `/compact` | Compress conversation to summary (free up context) |
| `/help` | Claude Code help |
| `/cost` | Show token usage and cost for current session |
| `/model` | Show or switch current model |
| `/doctor` | Check Claude Code installation health |

## Token Usage Tips

- claude-mem auto-load cost: ~25,790 tokens per session (disabled by default now)
- MEMORY.md auto-loads: costs only what's written (~1-2k tokens)
- CLAUDE.md (global + project): ~3-4k tokens fixed per session
- System prompt + plugins: ~5-8k tokens fixed overhead
- Use /compact when context nears 70% to extend session
- Use /clear only when starting a completely different task

## When to Re-enable claude-mem

Re-enable temporarily when:
- Starting a completely new complex phase and need full historical context
- Debugging a recurring issue you've solved before
- Reviewing past architectural decisions before making a similar one

Always disable again after the session to keep costs low.
