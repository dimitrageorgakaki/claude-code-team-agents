#!/usr/bin/env bash
# PreToolUse guard for the Bash calls of team-* agents.
#   readonly: reviewer, security, architect - blocks commands that write files,
#             change git state, or install packages.
#   infra:    devops - blocks infrastructure applies, cloud writes (GCP, AWS,
#             Azure, Kubernetes), deploys, commits, pushes and pull-request changes.
#   writer:   backend, frontend, services, qa - the same as infra: builds and
#             tests run, while commits, pushes, PRs and deploys are left to the
#             orchestrator (all agents share one checkout).
# A best-effort pattern match that stops accidents; it is not a sandbox.
# Exit 2 blocks the call and sends stderr back to the agent.
set -uo pipefail

mode="${1:?usage: team-bash-guard.sh readonly|infra|writer}"
cmd=$(python3 -c 'import json,sys; print(json.load(sys.stdin).get("tool_input",{}).get("command",""))')

# Redirections to /dev/null or between fds are harmless; drop them before looking for a real ">".
scrubbed=$(printf '%s' "$cmd" | sed -E 's#[0-9]*>>?[[:space:]]*/dev/null##g; s#[0-9]*>&[0-9]##g')
# A ">" inside quotes is an argument (grep '->'), not a redirection; look for one only outside them.
unquoted=$(printf '%s' "$scrubbed" | sed -E "s#'[^']*'##g; s#\"[^\"]*\"##g")

start='(^|[;&|(`[:space:]])'

case "$mode" in
  readonly)
    pattern="${start}(rm|mv|cp|mkdir|touch|chmod|chown|tee|dd|truncate|ln)[[:space:]]"
    pattern+="|sed[^|;&]*[[:space:]]-[a-zA-Z]*i"
    pattern+="|git([[:space:]]+-C[[:space:]]+[^[:space:]]+)?[[:space:]]+(add|commit|push|checkout|switch|reset|restore|stash|merge|rebase|cherry-pick|apply|clean|rm|mv|tag)"
    pattern+="|curl[^|;&]*[[:space:]](-[a-zA-Z]*[oO]|--output|--remote-name)"
    pattern+="|find[^|;&]*[[:space:]]-delete"
    pattern+="|python3?[[:space:]].*(write_text|write_bytes|open\([^)]*['\"][wax])"
    pattern+="|(npm|pnpm|yarn|pip|pip3|uv)[[:space:]]+(install|i|add|ci)"
    pattern+="|terraform[[:space:]]+(apply|destroy)"
    pattern+="|gh[[:space:]]+pr[[:space:]]+(create|ready|merge|edit)"
    redirect='>'
    ;;
  infra|writer)
    pattern="terraform[[:space:]]+(apply|destroy|import|taint|untaint|force-unlock|state[[:space:]]+(rm|mv|push))"
    pattern+="|gcloud[[:space:]].*[[:space:]](create|delete|update(-[a-z-]+)?|deploy|submit|import|export|enable|disable|add-iam-policy-binding|remove-iam-policy-binding|set-iam-policy)([[:space:]]|$)"
    pattern+="|gcloud[[:space:]]+storage[[:space:]]+(cp|mv|rm|rsync)"
    pattern+="|gsutil[[:space:]].*(cp|mv|rm|rsync|setmeta|acl|iam)([[:space:]]|$)"
    pattern+="|bq[[:space:]]+(rm|mk|load|insert|update|cp|truncate)"
    pattern+="|aws[[:space:]]+s3[[:space:]]+(cp|mv|rm|sync)"
    pattern+="|aws[[:space:]].*[[:space:]](create|delete|put|update|attach|detach|deploy)-[a-z-]+"
    pattern+="|az[[:space:]].*[[:space:]](create|delete|update|deploy|set)([[:space:]]|$)"
    pattern+="|kubectl[[:space:]].*(apply|create|delete|edit|patch|replace|scale|rollout)([[:space:]]|$)"
    pattern+="|helm[[:space:]]+(install|upgrade|uninstall|rollback)"
    pattern+="|pulumi[[:space:]]+(up|destroy|import)"
    pattern+="|git([[:space:]]+-C[[:space:]]+[^[:space:]]+)?[[:space:]]+(commit|push)"
    pattern+="|docker[[:space:]]+push"
    pattern+="|gh[[:space:]]+pr[[:space:]]+(create|ready|merge)"
    redirect=''
    ;;
  *)
    echo "team-bash-guard: unknown mode '$mode'" >&2
    exit 2
    ;;
esac

if printf '%s' "$scrubbed" | grep -Eq "$pattern" \
  || { [ -n "$redirect" ] && printf '%s' "$unquoted" | grep -q "$redirect"; }; then
  echo "team-bash-guard($mode): blocked. This agent may not run: $cmd" >&2
  echo "Report what you need to the orchestrator instead of working around the guard." >&2
  exit 2
fi
exit 0
