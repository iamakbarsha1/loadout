#!/bin/bash
# Injects task-observer activation instruction at every session start.
# Description-level skill matching is not enforceable; this hook guarantees it.
cat <<'JSON'
{
  "hookSpecificOutput": {
    "hookEventName": "SessionStart",
    "additionalContext": "TASK-OBSERVER ACTIVATION: At the start of any task-oriented session — any interaction where you will use tools and produce deliverables — invoke the task-observer skill before beginning work, so skill-improvement opportunities are captured throughout the session. When loading any skill, check the observation log for OPEN observations tagged to that skill and apply their insights to the current work even if the skill file hasn't been updated yet. Skip only for casual conversation or quick factual questions with no tools/deliverables."
  }
}
JSON
