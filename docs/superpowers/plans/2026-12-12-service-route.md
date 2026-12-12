# Hotel 13 · Service route implementation plan

**Goal:** Keep the existing two-floor escape intact. Give the player a meaningful choice on the lobby floor: go to the usual breaker in the east wing, or take an emergency service reset near the west corridor that powers the shutters sooner but calls the watcher to the switch.

**Architecture:** Add one lobby tile F at (2,10) in escape/escape_run.gd. Both P and F restore power only if it is still off; the emergency relay forces a sustained sound from the exact position. No duplicate key, inventory system, new floor or invisible teleport. Use old panel art with an amber/beacon treatment and short contextual copy in escape/main.gd, not a new sprite style.

**Review focus:** Service reset from distance or after normal breaker is a no-op; panel click is not repeatable; long quiet route remains winnable; service route saves a detour and can be won by moving straight through cover; standing exposed after the reset can get caught; retry resets both routes. Never force activation from directional input and keep one step per D-pad tap. Preserve existing published game, source and initial floor.

- [x] Red model test in tests/service_route.gd: both forks are initially legal and one is closer, service reset restores the same shutter, makes directional noise, staying exposed risks losing, and the unused route cannot turn on again.
- [x] Implement the map marker, action and existing noise mechanics; verify model behavior and normal route regressions. Use no new timers beyond the sound clock that exists.
- [ ] Red scene test: physically walk through laundry and lobby, see the distinct panel/action, touch it, take the refuge/exit and retry; separately prove the original route remains playable. Render panel with recognizable existing art and distinct color; tell the player it draws attention before activation and confirm briefly after.
- [ ] Test safe-area/phone sizes and practical reactions. Export candidate in the isolated worktree. No claim about real iPhone until verified.
