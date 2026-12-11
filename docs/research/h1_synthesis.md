# H1 results: wrong motion, key poses with springs, tuning tools

Date: 11 December 2026. Input: one results file for prompt H1 (`docs/research/outside_research_2026-12-10.md`, section 7), "Procedural Creature Animation and Tooling", run by the owner and exported from Google Docs (tool not stated; one AI, not the two the research plan asks for). Nothing here is a decision. It updates sections 2 to 4 of the outside notes; where it conflicts with this repository, the repository stands.

In short: H1 supports the rule that horror layers go quiet before attacks, narrows "Stillness while watched" to moments outside combat, gives the spring numbers for the key-pose route, and finds no ready-made preset tool for Godot. It adds one idea the outside notes did not have: in group fights, prefer giving the attack to a boss the player can see.

## Coverage

| Question | Answered well | Thin or missing |
| --- | --- | --- |
| 1 Procedural or glitch creature motion | Still Wakes the Deep (kept glitch, fragmented views), INSIDE (physics body with animated limbs), Rain World (thin simulated skeleton, separately drawn limbs) | Signalis and Amnesia: nothing found. ILL and the Coil-Head's rig: undocumented |
| 2 Freeze while watched | Found almost only outside combat; player complaints about fairness | No combat game that keeps it readable |
| 3 Desync, time scaling, overreach during attacks | Engine-side tools (s&box bone-masked, time-controlled layers); telegraph talks | No game documents keeping these readable through an attack |
| 4 Key poses with springs | Overgrowth, Gibbon, t3ssel8r's three-number spring | Nobody documented baking the result into ordinary clips |
| 5 Tuning tools | s&box presets, Rain World debug panel, Maya reset-to-zero controls | No Godot dock or plugin with saved presets |

## What changes in the proposals

### Stillness while watched (outside notes, section 2)

Every documented use is in exploration, ambush or evasion, not active combat. ULTRAKILL's Mannequins change pose only while dormant and drop the rule once they fight ([ULTRAKILL wiki](https://ultrakill.fandom.com/wiki/Category:Enemies), community wiki), and a player could not read one that vanished and reappeared just before a parry ([r/Ultrakill](https://www.reddit.com/r/Ultrakill/comments/1acqaak/hi_im_looking_to_improve_my_gameplay_what_can_i/), forum). Lethal Company's Coil-Head reads as fair because it stops with a thunk, a spring sound and a wobbling head, but players blame deaths on its line-of-sight check using the torso while they look at its face ([r/lethalcompany](https://www.reddit.com/r/lethalcompany/comments/18jm50o/in_your_opinion_what_are_the_best_variations_of/), forum).

Suggested defaults if the layer is built:
- Only in idle, stalking, arena-intro and between-phase states; off from the first frame of any action, not only its wind-up.
- A stop cue when it freezes: a short sound and a small settle on the head or neck, so the freeze reads as the boss reacting.
- "Watched" tested against several points on the body (head and torso at least), so where the player looks and what the game checks agree.

### Desync, Wrong speed and Overreach (outside notes, section 2)

No game documents keeping these readable during an attack, and telegraph sources agree that one wind-up pose has to mean one outcome ([Crafting Play](https://crafting-play.vercel.app/game-design/combat-design/telegraphing-and-combat-readability/), design blog; [r/godot](https://www.reddit.com/r/godot/comments/1mf3zjq/is_attack_telegraphing_necessary_or_a_distraction/), forum). `TelegraphGuard` today keeps the layers off the weapon bones during a wind-up and fades every layer to 0 only over `fade_time` (0.1 s) before the first active frame. That suits tremor and breath drift, which are small. These three change the whole silhouette, so the suggestion is a per-layer option to fade from the start of the wind-up, with the D-33 floor (1 - telegraph strength) still allowing deliberately hard-to-read moves.

How Wrong speed could be built: s&box samples a clip at a time the designer drives and masks it to chosen bones ([s&box AnimGraph node reference](https://sbox.game/dev/doc/animation/animgraph/node-reference), official docs). The fuller form in section 2 (sample the clip at a scaled time for one bone group) is the same idea. A first-person weapon project drives several timers at different rates from stamina or fear and stops the breath cycle above a speed ([Dev_Unallocated, Project Killhouse](https://www.devunallocated.com/projects/project-killhouse/procedural-weapon-animations-condensed), developer blog); the same could scale `BreathDriftModifier` with dread and quiet it while the boss moves fast.

### Key poses plus springs (outside notes, section 3; input for N3)

t3ssel8r's spring needs three numbers ([video](https://www.youtube.com/watch?v=KPoeNZZ6H4s)): `f`, the speed in Hz; `zeta`, the damping (0.5 overshoots, 1 settles without overshoot); and `r`, the first reaction (0 smooth, -2 pulls back before moving, which gives a strike its anticipation). It is integrated with semi-implicit Euler and kept stable by clamping one coefficient (k2) for the time step. The clamp formula is not in the H1 file: check it against the video before coding. At this project's fixed 60 Hz actor clock (D-03, D-27) the clamped form is deterministic and stable.

Nobody documented baking spring motion into ordinary clips, and sources disagree on baking at all: one Godot guide says bake what does not touch world geometry ([Strayspark](https://www.strayspark.studio/blog/godot-46-inverse-kinematics-procedural-animation), developer blog); Project Killhouse says baking turns the work back into hand animation and bakes only base poses. Here D-11 (hard cuts, dead blending) and D-12 (timing in `ActionDefinition`) still need clips, so the tool idea stands. A ready alternative: a Blender Geometry Nodes port of t3ssel8r's springs exists ([Blender Artists](https://blenderartists.org/t/i-made-t3ssel8rs-springs-for-procedural-animation-in-blender/1546598), forum), so the owner could pose and bake in Blender with no Godot tool. N3 can compare the two.

Overgrowth stores poses in its own binary format ([Wolfire wiki](https://wiki.wolfire.com/Custom_Animations), official docs) and Gibbon's storage is not documented, so neither gives a file format to copy.

### Motion tuning panel (outside notes, section 4)

No Godot plugin, doc or postmortem offers a designer panel with saved presets for `SkeletonModifier3D` layers, so the panel is ours to build. Three patterns worth copying:
- **Presets as overrides:** s&box saves named variations that store only the values changed over one shared graph. Here: one shared layer setup, and a per-boss `.tres` holding only what differs.
- **Reset to default:** rigs that put many joints under a few controls where 0 restores the default pose ([CG Toolkit, The Art of Rigging](https://archive.org/stream/cg-toolkit-art-of-rigging-vol-i-book/CG_Toolkit_-_Art_of_rigging__vol_I__book_djvu.txt), book). Every slider gets a reset.
- **Debug view and a trigger:** the Rain World browser sandbox shows the skeleton through the body, plays at a third of the speed or in steps at 13 fps, and has a button that provokes the creature ([Vibespire](https://vibespire.ai/paper-dolls/how-its-made.html), third-party blog). Here: show the bones over the mesh, and buttons that start a wind-up or a hit reaction on demand.

## New: prefer a visible boss in group fights

God of War (2018) scored which enemy may attack by whether it is on screen, the camera angle and the distance, because close-camera fights could not rely on animation alone ([Mihir Sheth, GDC 2019](https://www.gdcvault.com/play/1026423/Evolving-Combat-in-God-of), official talk; the H1 file read a copy). Nine Sols goes the other way on late bosses, dropping markers and relying on clean wind-ups (forum report above).

Here the fairness gates check that the boss can see the player (`Fairness`, 140° cone) and attack tokens cap how many attack at once (D-32), but nothing prefers a boss the player can see. A possible fix card: when two or more actors want a token, give it first to the one on screen; an off-screen actor's wind-up gets an audio cue or waits. Fits S3.F4 (the M3 playable fights) or the A6 Dread Director work.

## Where H1 is out of date or unsure

- It says Godot 4.8 was at beta 4 on 18 Nov 2026. `docs/research/godot_watch.md` is newer and official.
- Rain World's co-speaker is James Therrien on the GDC listing and "James Primate" in a third-party write-up.
- ILL's backward joints and the Coil-Head's rig are described only by players and fans.

## Still open

- Readable wrong motion during attacks has no outside evidence. The M3 fights and bot playtests are the evidence; watch the sheets for wind-ups the layers blur.
- No horror developer explained a glitch-based creature in detail beyond Still Wakes the Deep's interview.
