#!/usr/bin/env bash
# PostToolUse hook: format the file Claude just edited.
# Python -> ruff format (+ import sort), Dart -> dart format. Skips quietly if a tool is missing.
set -u
input=$(cat)
file=$(printf '%s' "$input" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("tool_input",{}).get("file_path",""))' 2>/dev/null)
[ -n "$file" ] && [ -f "$file" ] || exit 0

case "$file" in
  *.py)
    if command -v ruff >/dev/null 2>&1; then
      ruff check --select I --fix --quiet "$file" >/dev/null 2>&1
      ruff format --quiet "$file" >/dev/null 2>&1
    fi
    ;;
  *.dart)
    if command -v dart >/dev/null 2>&1; then
      dart format "$file" >/dev/null 2>&1
    fi
    ;;
esac
exit 0
