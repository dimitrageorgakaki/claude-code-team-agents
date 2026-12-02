#!/usr/bin/env bash
# Stop hook for team-* agents (runs when the subagent finishes): appends one line
# of token usage for that agent's run to .claude/team-usage.local.jsonl, which the
# *.local.* rule in .gitignore keeps out of commits. Tokens, not dollars: prices
# change, so convert when reading the log.
#
# A transcript holds one row per content block, so one API message appears
# several times; usage is counted once per message id (last row wins, as that
# is where the output count is final).
# The agent's name comes from the hook's own input when it carries one, else from
# the first argument, which each agent passes in its frontmatter.
# Never blocks the agent: any failure is swallowed and exits 0.
set -uo pipefail

root="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"

# The program arrives on stdin, so the hook's JSON travels in the environment.
HOOK_JSON=$(cat) python3 -I - "$root/.claude/team-usage.local.jsonl" "${1:-}" 2>/dev/null <<'PY' || true
import json, os, sys, datetime

out_path = sys.argv[1]
hook = json.loads(os.environ["HOOK_JSON"])

# The subagent's own transcript; fall back to the layout
# <session dir>/subagents/agent-<id>.jsonl beside the parent transcript.
path = hook.get("agent_transcript_path")
if not path and hook.get("transcript_path") and hook.get("agent_id"):
    parent = hook["transcript_path"]
    path = os.path.join(parent[: -len(".jsonl")], "subagents", f"agent-{hook['agent_id']}.jsonl")
if not path or not os.path.isfile(path):
    sys.exit(0)

by_id, model = {}, None
for line in open(path):
    try:
        row = json.loads(line)
    except ValueError:
        continue
    msg = row.get("message") or {}
    if row.get("type") == "assistant" and msg.get("usage") and msg.get("id"):
        by_id[msg["id"]] = msg["usage"]
        model = msg.get("model") or model

total = {"input_tokens": 0, "output_tokens": 0, "cache_creation_input_tokens": 0, "cache_read_input_tokens": 0}
for usage in by_id.values():
    for key in total:
        total[key] += usage.get(key) or 0

record = {
    "ts": datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds"),
    "session_id": hook.get("session_id"),
    "agent_id": hook.get("agent_id"),
    "agent_type": hook.get("agent_type") or sys.argv[2] or None,
    "model": model,
    "api_calls": len(by_id),
    **total,
}
with open(out_path, "a") as f:
    f.write(json.dumps(record) + "\n")
PY
exit 0
