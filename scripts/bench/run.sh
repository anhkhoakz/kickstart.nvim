#!/usr/bin/env bash
# Benchmark harness for the Neovim performance plan (Phase 1 baseline and
# per-phase re-measurement).
#
# Usage: scripts/bench/run.sh <label> [runs]
#
# Collects, into $NVIM_BENCH_DIR/<label>/ (default: $TMPDIR/nvim-bench):
#   1. hyperfine wall times (default 15 runs, 3 warm-ups) for four scenarios:
#        empty_raw    `nvim --headless -c "qa!"`  (init.lua only, quits before VimEnter)
#        empty_ready  no file, quits at VimEnter + drained schedule queue
#        lua_ready    representative tracked Lua file, quits at first-buffer
#                     readiness + first LspAttach (see marks.lua)
#        large_ready  large tracked source file in a throwaway git repo (so
#                     gitsigns sees a real repository)
#   2. five `--startuptime` profiles per scenario
#   3. five internal-mark runs per scenario (scripts/bench/marks.lua),
#      summarized with scripts/bench/summarize.py
#
# The large test file is generated once per $NVIM_BENCH_DIR and shared by all
# labels, so every phase measures against identical input.

set -euo pipefail

CONFIG_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
MARKS="$CONFIG_DIR/scripts/bench/marks.lua"
LABEL="${1:-$(date +%Y%m%d-%H%M%S)}"
RUNS="${2:-15}"
BENCH_ROOT="${NVIM_BENCH_DIR:-${TMPDIR:-/tmp}/nvim-bench}"
OUT="$BENCH_ROOT/$LABEL"
mkdir -p "$OUT"

NVIM="${NVIM:-nvim}"
STARTUPTIME_LOG=""

# --- Test files (shared across labels so every phase sees the same input) --
LUA_FILE="$CONFIG_DIR/lua/core/plugins.lua" # representative tracked source

LARGE_REPO="$BENCH_ROOT/large-repo"
LARGE_FILE="$LARGE_REPO/large.lua"
if [[ ! -f "$LARGE_FILE" ]]; then
  mkdir -p "$LARGE_REPO"
  git -C "$LARGE_REPO" init -q
  : > "$LARGE_FILE"
  # Concatenate the config's own Lua sources until the file is ~60k lines,
  # so the "large" input is representative Lua from this workload.
  while (( $(wc -l < "$LARGE_FILE") < 60000 )); do
    cat "$CONFIG_DIR"/lua/*.lua "$CONFIG_DIR"/lua/kickstart/plugins/*.lua >> "$LARGE_FILE"
  done
  git -C "$LARGE_REPO" add large.lua
  git -C "$LARGE_REPO" -c user.email=bench@local -c user.name=bench commit -qm bench
fi

echo "label=$LABEL runs=$RUNS out=$OUT"
echo "large file: $(wc -l < "$LARGE_FILE") lines, $(wc -c < "$LARGE_FILE") bytes"

# --- Command builders -----------------------------------------------------
# empty_raw: quits via -c before VimEnter (measures init.lua only).
cmd_empty_raw() {
  local extra=""
  if [[ -n "$STARTUPTIME_LOG" ]]; then
    extra="$(printf '%q ' --startuptime "$STARTUPTIME_LOG")"
  fi
  printf '%s --headless %s-c %q' "$NVIM" "$extra" "qa!"
}

# ready: runs marks.lua, quits at first-buffer readiness.
# $STARTUPTIME_LOG (optional) and the marks output file are baked in.
cmd_ready() { # cmd_ready <marks-out> [file]
  local out="$1" file="${2:-}" extra=""
  if [[ -n "$STARTUPTIME_LOG" ]]; then
    extra+="$(printf '%q ' --startuptime "$STARTUPTIME_LOG")"
  fi
  if [[ -n "$file" ]]; then
    extra+="$(printf '%q ' "$file")"
  fi
  printf 'NVIM_BENCH_OUT=%q %q --headless --cmd %q %s' \
    "$out" "$NVIM" "lua dofile('$MARKS')" "$extra"
}

# --- 1. hyperfine ---------------------------------------------------------
hyperfine -S --warmup 3 --runs "$RUNS" --export-json "$OUT/hyperfine.json" \
  -n empty_raw "$(cmd_empty_raw)" \
  -n empty_ready "$(cmd_ready "$OUT/empty_ready.tsv")" \
  -n lua_ready "$(cmd_ready "$OUT/lua_ready.tsv" "$LUA_FILE")" \
  -n large_ready "$(cmd_ready "$OUT/large_ready.tsv" "$LARGE_FILE")"

# --- 2. --startuptime profiles (5 per scenario) ---------------------------
for i in 1 2 3 4 5; do
  STARTUPTIME_LOG="$OUT/startup_empty_raw_$i.log"; eval "$(cmd_empty_raw)"
  STARTUPTIME_LOG="$OUT/startup_empty_ready_$i.log"; eval "$(cmd_ready "$OUT/empty_ready.tsv")"
  STARTUPTIME_LOG="$OUT/startup_lua_ready_$i.log"; eval "$(cmd_ready "$OUT/lua_ready.tsv" "$LUA_FILE")"
  STARTUPTIME_LOG="$OUT/startup_large_ready_$i.log"; eval "$(cmd_ready "$OUT/large_ready.tsv" "$LARGE_FILE")"
  STARTUPTIME_LOG=""
done

# --- 3. internal marks (5 runs per scenario) ------------------------------
for i in 1 2 3 4 5; do
  eval "$(cmd_ready "$OUT/empty_ready_$i.tsv")"
  eval "$(cmd_ready "$OUT/lua_ready_$i.tsv" "$LUA_FILE")"
  eval "$(cmd_ready "$OUT/large_ready_$i.tsv" "$LARGE_FILE")"
done

python3 "$CONFIG_DIR/scripts/bench/summarize.py" "$OUT/hyperfine.json" | tee "$OUT/hyperfine-summary.txt"
python3 "$CONFIG_DIR/scripts/bench/summarize.py" "$OUT/*_?.tsv" | tee "$OUT/marks-summary.txt"

echo
echo "done: $OUT"
