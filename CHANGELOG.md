# Changelog

## 0.1.0 (2026-12-13)

- First version: a button and key that run the hunting macro (/targetexact your quarry, skip it if dead, mark it) with the name filled in.
- Pick a quarry from your target (its nameplate name when the target's own name is secret), the next creature you target, your quest objectives, a recent list, or /oq <name>.
- Several quarries at once: the search targets the first one found alive, in list order.
- Follow a quest (right-click > From quests, or /oq quest <n or title>): hunts its kill objectives that aren't done yet and drops each one as its count fills; stops when the quest is turned in or abandoned.
- Out of combat, the search tries the nearest quarry in sight first (within about 10 yards, then 28, then farther), then the ones not in sight.
- Watches nameplates: sound, warning text and a glowing button when your quarry comes into sight.
