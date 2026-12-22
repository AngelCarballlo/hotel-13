# Surf Sandbox Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace timed competitions with uninterrupted beach-to-ocean free surf.

**Architecture:** Reuse the existing free-surf initialization and physics with one scene flow. Remove arcade and records UI/wiring and retire their obsolete tests.

**Tech Stack:** Godot 4.8, GDScript, GitHub Actions.

**Spec:** docs/superpowers/specs/2026-12-22-surf-sandbox-design.md

## Global constraints

No points, time limit, mode selection or stored records. Existing water simulation, board selection and settings stay intact.

## Review focus

- Fresh scene must be idle on dry sand without arcade HUD; first drag heads towards sea.
- Real water entry must follow walking and paddling instead of teleporting.
- Long-running sessions do not disable controls at the former 60-second cutoff.
- Pause and returning to beach restore the same sandbox entry, even with old records present.
- Compact and native scenes must both use the same flow.

### Task 1: Beach route and HUD

- [ ] Write `tests/sandbox_play.gd` to instantiate `main.tscn` and assert dry walk spawn, absent mode/records, motion from real touch input, water entry, indefinite control and restart from pause.
- [x] Run compact to confirm the previous arcade behavior fails.
- [ ] Edit `main.gd`, `ui/pause_menu.gd` to remove arcade/record wiring and retain beach return, hints and settings. Delete retired scoring/record implementation and tests. Update `tests/pause_board_resolution.gd`, suite runner, CI and README.
- [ ] Run sandbox suite both profiles, all suites, and inspect errors; verify diff.
- [ ] Commit and publish branch, then merge against main per user request.
