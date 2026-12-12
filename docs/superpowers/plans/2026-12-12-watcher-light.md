# Hotel 13 · Make danger readable before the step

**Goal:** A first-time player should notice a dangerous cross-aisle before stepping into it. Give the watcher a restrained light footprint on walkable tiles he could actually see. Preserve the existing closet, wall, lighting and distraction rules; no fake cone through walls or big tutorial text.

**Design:** One model predicate for the actual detection and the visual map. On approaching the watcher, low-key amber floor corners mark tiles in his line of sight. They stop at closed doors/walls and never mark a refuge. A successful bell suppresses distant sight; the loud service relay still attracts the watcher without blinding it. While spotted, keep the old red sight line. The marks are game lighting, not a new consumable or HUD button.

- [x] Red rules: check a real wall, lit extension, closet, and how bells/relays differ; actual detection and the map must agree.
- [x] Extract the shared rule and add the watchable tiles without changing detection. Keep tests for all existing escape paths.
- [x] Red scene test: on a controlled patrol position, a real D-pad tap from an unmarked into marked square causes detection and the retreat clears it. Add the subtle near-range mark renderer.
- [ ] Verify portrait/short layouts and an actual browser capture where possible; preserve the published build.
