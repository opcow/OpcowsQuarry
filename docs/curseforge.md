# Opcow's Quarry

**A button and key that target the creatures you're hunting, follow your quest kills, and alert you when they come into sight, for WoW: Forever.**

## Searching

- **No more editing macros.** The button runs the classic hunting macro with your quarries filled in: `/cleartarget`, `/targetexact <name>`, `/cleartarget [dead]`, `/stopmacro [noexists]`, `/tm 8`.
- **A key too.** Bind "Search for your quarries" under Key Bindings > AddOns > Opcow's Quarry.
- **Several at once.** Hunt more than one creature; a search targets one that's alive and skips the dead.
- **Nearest first.** Out of combat, the search tries quarries whose nameplates are showing first, nearest first (within about 10 yards, then 28, then farther), then the rest in list order. In combat it keeps the order it had when the fight started.
- **Raid icon.** A found quarry gets a skull; `/oq mark <0-8>` picks another icon or none.
- **"not found"** shows on the button for a moment when a search finds nothing.

## Picking quarries

Right-click the button:

- **Add my target**, or with nothing targeted, the next creature you target. If the game hides a target's name, it's read from its nameplate.
- **From quests:** your quests with creatures to kill. Tick **Hunt all its kills not done yet** and the quest's kill objectives are hunted until each count fills; finished ones drop off by themselves ("Slitherblade Naga: done."). The quest stops being hunted when you turn it in or abandon it. Or add one of its creatures on its own.
- **Recent:** your last 10 quarries.
- **Stop hunting:** remove one creature or quest, or all.
- Or type `/oq Shadowmaw Panther`. A second key binding adds your target.

## Watching

- When a quarry's nameplate shows up you hear the raid warning sound and see "Slitherblade Naga is near!" on screen, once a minute at most for the same creature.
- The button glows and shows which quarry is in sight while its nameplate is showing.
- Turn the watch, the sound and the warning text on or off from the menu. Enemy nameplates need to be on.
- The game only lets you target with a click or key press, so the addon tells you and you press.

## Placing it

- **Drag** the button to move it while it's unlocked. **Shift-click** locks or unlocks it.
- Once locked, a **click** searches. While unlocked it doesn't, so moving it won't clear your target.
- The tooltip lists your quarries in the order the next search tries them.

## Commands

- `/oq <name>` adds a quarry, `/oq remove <name>` removes one, `/oq clear` removes all.
- `/oq pick` adds your target (or the next creature you target).
- `/oq quests` lists your quests with creatures to kill; `/oq quest <number or part of the title>` hunts or stops hunting one.
- `/oq watch`, `/oq sound`, `/oq warn` turn the nameplate watch, sound and warning text on or off.
- `/oq mark <0-8>` sets the raid icon (0 = none); `/oq automark` also marks a quarry as soon as its nameplate shows up.
- `/oq lock`, `/oq unlock`, `/oq scale <0.5-3>`, `/oq show`, `/oq hide`, `/oq reset`.
- `/quarry` works the same as `/oq`.
