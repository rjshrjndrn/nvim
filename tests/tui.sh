#!/usr/bin/env bash
# Run a spec in a real TUI (tmux) for features that need an attached UI (ui2).
# Usage: tests/tui.sh tests/x_spec.lua
set -u
spec=$1
sess="nvimtest$$"
out=$(mktemp) rc=$(mktemp)
trap 'tmux kill-session -t "$sess" 2>/dev/null; rm -f "$out" "$rc"' EXIT
tmux new-session -d -s "$sess" -x 120 -y 40 \
  "NVIM_APPNAME=nvim-revamped SPEC_OUT=$out nvim -c 'lua vim.defer_fn(function() local ok, e = pcall(dofile, \"$spec\") if not ok then io.open(\"$out\", \"a\"):write(\"FAIL \" .. tostring(e) .. \"\\n\") vim.cmd(\"cq!\") end end, 300)'; echo \$? > $rc"
for _ in $(seq 1 300); do [ -s "$rc" ] && break; sleep 0.1; done
cat "$out"
[ -s "$rc" ] || { echo "FAIL timeout"; exit 1; }
exit "$(cat "$rc")"
