#!/bin/sh
# PreToolUse guard: the git stash list is shared by every worktree and session, so a stash in one
# worktree can be popped into another. Revert with a WIP commit or `git checkout <file>` instead.
# Matches only where a command starts (line start, or after ; && || |), not inside quoted text.
python3 -I -c '
import json, re, sys
cmd = json.load(sys.stdin).get("tool_input", {}).get("command", "")
if re.search(r"(?:^|[;&|])\s*git(?:\s+-C\s+\S+)?\s+stash\b", cmd, re.M):
    sys.stderr.write("Blocked: git stash is shared across worktrees. Use a WIP commit or git checkout <file>.\n")
    sys.exit(2)
'
