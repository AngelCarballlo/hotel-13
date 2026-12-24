#!/usr/bin/env bash
# Runs the same suites locally and on CI. SUITE_JOBS=1 for serial diagnostics.
# Usage: tests/run_suites.sh [path/to/godot] [name-filter]
set -eu
cd "$(dirname "$0")/.."
GODOT="${1:-${GODOT:-godot}}"
FILTER="${2:-}"
LOGDIR=$(mktemp -d "${TMPDIR:-/tmp}/surf-suites.XXXXXXXX")
trap 'rm -rf -- "$LOGDIR"' EXIT
workers="${SUITE_JOBS:-$(nproc)}"
[[ "$workers" =~ ^[1-9][0-9]*$ ]] || { echo "Invalid SUITE_JOBS: $workers" >&2; exit 2; }
(( workers <= 4 )) || workers=4
run() {
  local limit=$1 test=$2; shift 2
  timeout "${limit}s" "$GODOT" --headless --path . --script "res://$test" "$@" 2>&1
}
suite() {
  local test=$1 name log required=1 rc=0 status=PASS
  name=$(basename "$test" .gd)
  log="$LOGDIR/$name.log"
  export XDG_DATA_HOME="$LOGDIR/$name/data" XDG_CONFIG_HOME="$LOGDIR/$name/config"
  mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" || return 1
  case "$test" in
    tests/analytic_sandbox_route.gd) { run 30 "$test" -- --legacy-sea && run 30 "$test" -- --analytic-sea --compact left && run 30 "$test" && run 30 "$test" -- --analytic-sea pocket --compact right && run 30 "$test" -- --analytic-sea pocket left; } >"$log" || rc=1 ;;
    tests/analytic_free_heading.gd) { run 30 "$test" && run 30 "$test" -- --compact; } >"$log" || rc=1 ;;
    tests/analytic_mobile_presentation.gd) run 30 "$test" -- --compact >"$log" || rc=1 ;;
    tests/analytic_*.gd) run 30 "$test" >"$log" || rc=1 ;;
    tests/hydro_trace_v2.gd) run 120 "$test" -- 32f20ebac3fce6acdafb5a808bac534b041d3eb0df874d72bdad8ae00e586e72 >"$log" || rc=1 ;;
    tests/sandbox_play.gd|tests/camera_shell_route.gd) { run 180 "$test" && run 180 "$test" -- --compact; } >"$log" || rc=1 ;;
    tests/reef_peel.gd|tests/spray_v2_contract.gd|tests/surf_breaking_contact.gd|tests/water_v2_render_row.gd|tests/camera_arcade_framing.gd|tests/surf_contact_audio.gd|tests/adaptive_scale.gd|tests/qa_pause.gd|tests/pause_board_resolution.gd) run 120 "$test" >"$log" || rc=1 ;;
    tests/surf_calm_reversal.gd|tests/surf_flat_cruise.gd|tests/swell_train.gd|tests/giant_cuff.gd|tests/camera_large_set.gd|tests/surf_giant_face_entry.gd|tests/surf_local_remount.gd|tests/plunging_impact_scale.gd|tests/rider_golden_trace.gd) run 120 "$test" >"$log" || rc=1 ;;
    tests/swell_train_live.gd|tests/water_train_mesh_fit.gd) { run 180 "$test" -- --free-surf && run 180 "$test" -- --compact --free-surf; } >"$log" || rc=1 ;;
    tests/surf_linked_line.gd) { run 30 "$test" -- --analytic-sea --compact left && run 30 "$test" -- --analytic-sea right; } >"$log" || rc=1 ;;
    tests/surf_jump_landing.gd) { run 120 "$test" && run 120 "$test" -- compact; } >"$log" || rc=1 ;;
    *) required=0; args=(); grep -Eq 'res://main\.(tscn|gd)' "$test" && args=(-- --free-surf)
       run 120 "$test" "${args[@]}" >"$log" || rc=1 ;;
  esac
  if grep -Eq '(SCRIPT|SHADER) ERROR:|^ERROR:' "$log"; then status=FAIL
  elif (( rc != 0 )); then
    if (( required )); then status=FAIL; else status=WARN; fi
  fi
  printf '%s\n' "$status" > "$LOGDIR/$name.result"
  [[ "$status" != FAIL ]]
}
export GODOT LOGDIR
export -f suite run

# Start the longest measured fixtures first; filenames do not control coverage.
suites=()
for test in tests/*.gd; do
  [[ "$test" == *"$FILTER"* ]] && grep -q '^extends SceneTree' "$test" || continue
  case "$test" in
    */sandbox_play.gd|*/swell_train_live.gd|*/surf_paddle_intent.gd|*/water_v2_breaker_coast.gd) suites=("$test" "${suites[@]}");;
    *) suites+=("$test");;
  esac
done
(( ${#suites[@]} )) || { echo "No SceneTree suites match '$FILTER'" >&2; exit 1; }
rc=0
printf '%s\0' "${suites[@]}" | xargs -0 -P "$workers" -n1 bash -c 'suite "$1"' _ || rc=1
pass=0 warn=0 fail=0
for test in "${suites[@]}"; do
  name=$(basename "$test" .gd)
  status=$(cat "$LOGDIR/$name.result" 2>/dev/null || echo FAIL)
  case "$status" in
    PASS) pass=$((pass+1));;
    WARN) warn=$((warn+1)); echo "::warning::Regression failed: $test";;
    *) fail=$((fail+1)); rc=1; echo "::error::Failed: $test";;
  esac
  if [[ -n "${GITHUB_ACTIONS:-}" || "$status" != PASS ]]; then
    echo "::group::$status $test"
    cat "$LOGDIR/$name.log" || rc=1
    echo '::endgroup::'
  fi
done
echo "ok=$pass warn=$warn fail=$fail"
exit "$rc"
