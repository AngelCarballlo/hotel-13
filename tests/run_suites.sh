#!/usr/bin/env bash
# Runs every standalone SceneTree suite exactly as .github/workflows/surf-web.yml does.
# Usage: tests/run_suites.sh [path/to/godot] [name-filter]
# Suites that CI only warns about (legacy free-surf fixtures) are reported as WARN.
set -u
cd "$(dirname "$0")/.."
GODOT="${1:-${GODOT:-godot}}"
FILTER="${2:-}"
LOGDIR="${TMPDIR:-/tmp}/surf-suites"; mkdir -p "$LOGDIR"
pass=0; warn=0; fail=0; failed=()
run() { # args: timeout, test, extra args...
  local limit=$1 test=$2; shift 2
  XDG_DATA_HOME="$LOGDIR/data" timeout "${limit}s" "$GODOT" --headless --path . --script "res://$test" "$@" 2>&1
}
for test in tests/*.gd; do
  grep -q '^extends SceneTree' "$test" || continue
  [[ -n "$FILTER" && "$test" != *"$FILTER"* ]] && continue
  log="$LOGDIR/$(basename "$test" .gd).log"; required=1; rc=0
  case "$test" in
    tests/hydro_trace_v2.gd) run 120 "$test" -- 32f20ebac3fce6acdafb5a808bac534b041d3eb0df874d72bdad8ae00e586e72 >"$log" || rc=1 ;;
    tests/sandbox_play.gd) { run 180 "$test" && run 180 "$test" -- --compact; } >"$log" || rc=1 ;;
    tests/camera_arcade_framing.gd|tests/surf_contact_audio.gd|tests/adaptive_scale.gd|tests/qa_pause.gd|tests/pause_board_resolution.gd) run 120 "$test" >"$log" || rc=1 ;;
    tests/surf_calm_reversal.gd|tests/surf_flat_cruise.gd|tests/swell_train.gd|tests/giant_cuff.gd|tests/camera_large_set.gd|tests/surf_giant_face_entry.gd|tests/surf_local_remount.gd|tests/plunging_impact_scale.gd|tests/rider_golden_trace.gd) run 120 "$test" >"$log" || rc=1 ;;
    tests/swell_train_live.gd|tests/water_train_mesh_fit.gd) { run 180 "$test" -- --free-surf; run 180 "$test" -- --compact --free-surf; } >"$log" || rc=1 ;;
    tests/surf_jump_landing.gd) { run 120 "$test"; run 120 "$test" -- compact; } >"$log" || rc=1 ;;
    *) required=0; args=(); grep -Eq 'res://main\.(tscn|gd)' "$test" && args=(-- --free-surf)
       run 120 "$test" "${args[@]}" >"$log" || rc=1 ;;
  esac
  grep -Eq 'SCRIPT ERROR:|^ERROR:' "$log" && rc=1
  if [[ $rc -eq 0 ]]; then pass=$((pass+1))
  elif [[ $required -eq 0 ]]; then warn=$((warn+1)); echo "WARN  $test"
  else fail=$((fail+1)); failed+=("$test"); echo "FAIL  $test  (log: $log)"; fi
done
echo "ok=$pass warn=$warn fail=$fail"
[[ $fail -eq 0 ]]
