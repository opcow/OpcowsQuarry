# Opcow's Quarry

A button and key that target the creatures you're hunting, follow your quest kills, and alert you when they come into sight.

The button runs this macro with your quarry's name filled in, so you never edit it again:

```
/cleartarget
/targetexact <quarry>
/cleartarget [dead]
/stopmacro [noexists]
/tm 8
```

## Use

- **Pick quarries:** right-click the button. Add your target (or the next creature you target), a mob from your quest objectives, or a recent one. Or type `/oq Shadowmaw Panther`. You can hunt several at once. Out of combat a search goes for the nearest one whose nameplate is showing (in steps: about 10 yards, 28 yards, farther), otherwise the first in the list it finds alive. In combat it keeps the order it had when the fight started.
- **Hunt for a quest:** right-click > From quests > a quest > Hunt all its kills not done yet (or `/oq quests`, then `/oq quest <number or part of the title>`). It hunts each kill objective until its count fills, and stops when you turn the quest in.
- **Search:** click the button (once it's locked) or press the key you bind under Key Bindings > AddOns > Opcow's Quarry. A second binding makes your target the quarry.
- **Watch:** while your quarry's nameplate is in sight, the button glows; the first time each one shows up you get a sound and warning text. Targeting needs a click or key press, so the addon can't target it for you.
- **Move:** drag the button while it's unlocked; Shift-click locks or unlocks it.

## Commands

`/oq <name>`, `/oq remove <name>`, `/oq pick`, `/oq quests`, `/oq quest <n or title>`, `/oq clear`, `/oq watch`, `/oq sound`, `/oq warn`, `/oq mark <0-8>` (raid icon, 0 = none), `/oq automark` (mark it when its nameplate shows up), `/oq lock | unlock | scale <n> | show | hide | reset`.
