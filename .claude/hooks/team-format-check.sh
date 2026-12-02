#!/usr/bin/env bash
# PostToolUse check for the Edit/Write calls of team-* writer agents: runs the
# cheap formatter check for the one file just changed, so a formatting failure
# reaches the agent now instead of CI later.
#
# Deliberately per file, not the project's lint target: a lint run with --fix
# over a whole module rewrites files the task never touched.
# Each tool is looked up from the file's nearest project directory (the one with
# its package.json or pyproject.toml), so a monorepo needs no configuration.
# A check whose tool is not installed is skipped, not failed.
# Exit 2 sends stderr back to the agent.
set -uo pipefail

file=$(python3 -c 'import json,sys; print(json.load(sys.stdin).get("tool_input",{}).get("file_path",""))')
[ -f "$file" ] || exit 0

root="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
out=""

# The nearest directory at or above the file, up to the project root, holding $1.
nearest() {
  local dir
  dir=$(dirname "$file")
  while :; do
    [ -e "$dir/$1" ] && { echo "$dir"; return 0; }
    [ "$dir" = "$root" ] || [ "$dir" = "/" ] && return 1
    dir=$(dirname "$dir")
  done
}

case "$file" in
  *.go)
    if command -v gofmt >/dev/null 2>&1; then
      # gofmt fails on a parse error; report that as-is, not as a formatting nit.
      if ! out=$(gofmt -l "$file" 2>&1); then
        out="gofmt: $out"
      elif [ -n "$out" ]; then
        out="gofmt: needs formatting (run gofmt -w $file)"
      fi
    fi
    ;;
  *.ts|*.tsx|*.js|*.jsx|*.css|*.scss|*.json)
    if dir=$(nearest node_modules/.bin/prettier); then
      out=$(cd "$dir" && node_modules/.bin/prettier --check "$file" 2>&1) \
        && out="" || out="prettier: $out"
    fi
    ;;
  *.py)
    dir=$(nearest pyproject.toml) || dir="$root"
    ruff="$dir/.venv/bin/ruff"
    [ -x "$ruff" ] || ruff=$(command -v ruff || true)
    if [ -n "$ruff" ]; then
      out=$(cd "$dir" && "$ruff" check "$file" 2>&1) \
        && out="" || out="ruff: $out"
    fi
    ;;
  *.rs)
    if command -v rustfmt >/dev/null 2>&1; then
      out=$(rustfmt --check "$file" 2>&1) && out="" || out="rustfmt: needs formatting (run rustfmt $file)"
    fi
    ;;
  *.tf)
    if command -v terraform >/dev/null 2>&1; then
      out=$(terraform fmt -check "$file" 2>&1) && out="" || out="terraform fmt: needs formatting (run terraform fmt $file)"
    fi
    ;;
esac

if [ -n "$out" ]; then
  echo "$out" >&2
  exit 2
fi
exit 0
