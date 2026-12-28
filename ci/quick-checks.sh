#!/bin/bash
# The checks that take seconds: scripts, overlays and FPGA simulations.
#   ci/quick-checks.sh             skips a check if its tool is not installed
#   ci/quick-checks.sh --all       fails instead of skipping (used on GitHub)
#   ci/quick-checks.sh --staged    also checks what is about to be committed
# Checks the files as they are on disk, including changes you have not staged.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
mode=${1:-} failed=0
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

check() {   # check NAME TOOL COMMAND...
  local name=$1 tool=$2; shift 2
  if ! command -v "$tool" >/dev/null; then
    echo "skip  $name ($tool is not installed)"
    [ "$mode" != --all ] || failed=1
  elif "$@" >"$tmp/log" 2>&1; then echo "ok    $name"
  else echo "FAIL  $name"; sed 's/^/      /' "$tmp/log" | tail -20; failed=1
  fi
}

python_syntax() {
  python3 - tools/beaglewire tests/*.py examples/*/*.py <<'PY'
import ast, sys
for p in sys.argv[1:]:
    ast.parse(open(p, encoding="utf-8").read(), p)
PY
}

overlays() {
  local f
  for f in overlays/*.dtso; do
    make -s -B "${f%.dtso}.dtbo" || return 1
  done
}

simulate() {
  local src runs=0 p pids=()
  case $1 in
    gateware) src="gateware/selftest_tb.v gateware/selftest.v" ;;
    examples/hdmi) src="$1/tb.v $1/top.v $1/video.v examples/peripherals/wb_bus.v" runs="0 1 2 3" ;;
    examples/seven_segment) src="$1/tb.v $1/top.v $1/seven_segment.v examples/peripherals/wb_bus.v" ;;
    *) src="$1/tb.v $1/top.v $1/wb_bus.v $1/wb_peripherals.v" ;;
  esac
  # shellcheck disable=SC2086
  iverilog -g2012 -o "$tmp/sim" $src gateware/gpmc_to_wishbone.v gateware/cells.v || return 1
  for p in $runs; do vvp -n "$tmp/sim" "+pattern=$p" & pids+=($!); done
  for p in "${pids[@]}"; do wait "$p" || return 1; done
}

# A .bin older than its source is worse than none.
bitstreams() {
  local staged bad=0
  staged=$(git diff --cached --name-only)
  stale() {   # stale BIN SOURCE-PATTERN
    if grep -qE "$2" <<<"$staged" && ! grep -qxF "$1" <<<"$staged"; then
      echo "the source of $1 changed, but it was not rebuilt: make -C $(dirname "$1")"; bad=1
    fi
  }
  stale gateware/selftest.bin '^gateware/(selftest|gpmc_to_wishbone)\.v$|^gateware/pinmap\.pcf$'
  stale examples/peripherals/peripherals.bin \
    '^examples/peripherals/(top|wb_.*)\.v$|^examples/peripherals/pinmap\.pcf$|^gateware/gpmc_to_wishbone\.v$'
  stale examples/seven_segment/seven_segment.bin \
    '^examples/seven_segment/(top|seven_segment)\.v$|^examples/seven_segment/pinmap\.pcf$|^examples/peripherals/wb_bus\.v$|^gateware/gpmc_to_wishbone\.v$'
  stale examples/hdmi/hdmi.bin \
    '^examples/hdmi/(top|video)\.v$|^examples/hdmi/pinmap\.pcf$|^examples/peripherals/wb_bus\.v$|^gateware/gpmc_to_wishbone\.v$'
  [ "$bad" = 0 ] || echo "(if only comments changed: git commit --no-verify)"
  return "$bad"
}

if [ "$mode" = --staged ]; then
  check "whitespace and conflict markers" git git diff --cached --check
  check "bitstreams rebuilt" git bitstreams
fi
check "shell scripts" shellcheck shellcheck --severity=warning kernel/*.sh ci/*.sh .githooks/pre-commit
check "Python syntax" python3 python_syntax
check "overlays compile" dtc overlays
check "self-test simulation" iverilog simulate gateware
check "peripherals simulation" iverilog simulate examples/peripherals
check "7-segment simulation" iverilog simulate examples/seven_segment
check "HDMI simulation" iverilog simulate examples/hdmi
exit "$failed"
