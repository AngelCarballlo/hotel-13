# Hotel 13 · Optional guest ledger

**Goal:** Let a player leave immediately or spend a dangerous beat pulling the guest register from a drawer to learn why Room 13 knows their name. Keep the two existing ways of powering the exit, the original escape ending, and the one-tap D-pad.

**Design:** One ledger tile at (5,7), near the patrol in the central lobby, not on the shortest route to either exit switch. Opening from a neighboring square begins a brief local action while the watcher keeps moving; beginning it makes a clack close enough to attract him. You may retreat and try again. A real bell can temporarily distract him from the clack. Picking up the ledger changes the escaped ending, never clears the stalker or opens the shutter. No dialogue box or inventory screen in the chase. Clear all evidence when retrying, including a caught run.

- [x] Red rules: the interaction is local, needs time, aborts on moving / getting caught, carries through a successful exit, and does not substitute for power.
- [x] Implement the independent timer and noise, keeping movement and the alarm behavior; check both original routes.
- [x] Red input scene test: physically solve the optional route using a real distraction if necessary, open the real drawer and see the evidence ending. Verify ordinary escapes still use the old ending and caught runs do not show evidence as delivered.
- [x] Add an understated map glyph and progress/action feedback. At 320×568, the line of text in the ending must fit and the retry stays safe.
- [ ] Verify deterministic input paths, then export a separate candidate. No publishing or claiming real device verification from emulation.
