# Hotel 13: Case Depth Implementation Plan

**Goal:** Replace one memorized turn with three fair, replayable eight-case shifts without losing the desk-and-pixel-art identity.
**Architecture:** Shift owns cases, protocol and verdicts. The Godot scene renders the booking, guest, ledger and evidence; it never scores an animation. Record owns versioned local state. No plugins, extra frameworks or network.
**Tech stack:** Godot 4.7 / GDScript; Pillow for original pixel art sources and GIF export.

## Global constraints

- Portrait 390 × 844 logical layout. Source of evidence must be visually distinct: signed desk note, booking and actual lift observation.
- All shifts can be selected immediately. Shift 1 teaches matching, Shift 2 adds validity of a signed transfer, Shift 3 adds a post-midnight knock rotation controlled by the arrival timestamp. Correctly applied exceptions must admit plausible guests, while cases that superficially match the original paperwork can fail.
- Practice has no timer and cannot establish a timed record. Timed ranking is per shift, first by accuracy, then by lower elapsed time. Existing v1 records migrate safely.
- Gesture alternatives, text equivalence for sound, readable clue lines at 390px. Door movement remains brief and optional. No real ads, iOS claims or fake OS indicators.

## Steps and review focus

1. **Rules/save:** tests first in tests/test_depth.gd. Verify exact balanced verdict sequences (4/4 each shift), accepted/unsigned switch, obsolete room, valid revised signal at cutoff, untimed record protection, old data preservation and tie breaks. Implement in game/shift.gd and game/record.gd. Re-run existing suite.
2. **Scene:** tests first for two advanced shifts started and completed through actual buttons, purposeful ledger and practice. Wire title, paper tab, visible arrival time vs remaining and physically separate evidence, end report/case review. Assert pause, disabled duplicate decision, longest evidence and replay. 
3. **Graphical proof:** use the project scene with authenticated desktop X11 runner. Capture title, reservation, changed rule and score report at 390 × 844. Capture actual door frames for GIF and visually inspect widest labels, nested sheets and interruption paths. Update Spanish README and report only what is verified.
