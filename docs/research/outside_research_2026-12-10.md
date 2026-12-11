# Outside research, 10 December 2026

Research done outside this repository on 10 Dec 2026, before the owner shared it here: an initial research plan (kept in the owner's Notion) and a note on code-made animation (a Claude Doc). This file keeps only what the repository did not already have, within scope (systems, engine, animation and design research; not story, art or fiction). Nothing here is a decision. Each item says where it would plug in and which existing decision it must respect. Sources were opened or found by search on 10 Dec 2026; confidence is marked as in `godot_watch.md` (**official**, **forum**, **secondary**).

No existing file was changed, so this merges cleanly. If an item is taken up, the usual route applies: a card in `docs/plan/build_plan.md`, a decision in `docs/decisions.md`, a prompt in `docs/plan/research_plan.md`.

## 1. Already covered here

Most of the outside research is already built or planned in this repository, usually in more depth.

| Outside item | Where it is here |
| --- | --- |
| Inertialization for instant, clean cancels | Dead blending, D-11, TD §8.3 (built) |
| Attack timing lives in data; animation follows it | D-12, D-28 (built) |
| Wind-up must read; horror effects quiet during the frames that warn | `TelegraphGuard`, D-14, D-17, D-33 (built) |
| Stutter (held poses), twitch, breathing drift, snaps | `StepHoldModifier`, `TremorModifier`, `BreathDriftModifier`, `SnapModifier` (built) |
| Hit-stop, spring-like flinch on hits | D-16, `HitFlinch`, `ReactionLayerModifier` (built) |
| Deterministic motion at a fixed rate | D-03, D-27, `DeterministicRng` (built) |
| IK, look-at and aim on bones; many-legged walking | TD §8.1, §8.5, §8.8; `SurfaceCrawler`, `SerpentChain` (built) |
| No motion matching | D-11 (agrees) |
| Meter that fills more slowly when spammed | D-08 staleness model (built) |
| Audio, distortion, narrative, cutscenes and panels, achievements | A5, A6, A7, A8, A9 in the research plan |
| Low-poly look in shaders | TD §10.3, S4.5, C6, N1, N2 |
| One-person animation pipeline, uncanny motion references | N3, N4 |
| Tool versions and recurring checks | C2, Godot watch, the recurring checks |

## 2. Five more uncanny layers (proposal)

The `UncannyModifier` family covers held poses, tremor, breath drift and snaps. The outside research listed five more ways to make motion feel wrong that are not here yet. Each is a number per boss, so a boss can start almost natural and get worse with phase or dread (the Dread Director's animation channel already scales `intensity`).

| Layer | On screen | How | Fits as |
| --- | --- | --- | --- |
| Desync | Limbs move out of step with each other | Each chosen bone follows its animated pose through its own critically damped spring with its own half-life, so some limbs trail the body | `UncannyModifier` subclass; uses the same spring maths as `DeadBlend` |
| Wrong speed | One part moves at normal speed while the rest crawls (or the reverse) | Per-bone-group time scale; simplest form is a per-group `StepHoldModifier` rate, fuller form samples the clip at a scaled time for that group only | `UncannyModifier` subclass, or an option on `StepHoldModifier` |
| Overreach | Joints bend past where a body should | Opt-in extra rotation on chosen joints beyond the clip, applied after `AngularLimitModifier` | `UncannyModifier` subclass; N1 already asks for topology that survives joints bending wrong |
| Stillness while watched | The boss stops dead while the camera looks straight at it and moves when it does not | Idle and recovery layers freeze when the boss is near the screen centre; presentation only, the simulation never pauses | A small node that sets the uncanny layers' `time_scale` from the camera; never during an action's wind-up or active windows |
| Breathing mass and lag-and-stretch | The body swells off rhythm; trailing parts stretch with speed and snap back | Vertex displacement in the boss material, driven by a time uniform and the body's velocity | An optional term in `psx_material.gdshader` after S4.5 lands (S4.5 is in an open pull request, so not touched here) |

Rules each must keep:
- Timing never changes (D-12, D-17). These are cosmetic; hit volumes read the final pose through `SkeletonSockets`, so Overreach and Desync must stay small on bones that carry hurt capsules or weapon sockets, or be excluded from them like weapon bones are today.
- `TelegraphGuard` applies to all five; Stillness while watched must also release before any wind-up starts, or it would hide one (D-22, D-33).
- Order: after IK, with the other uncanny layers (AGENTS.md modifier order).

Evidence that deliberately "broken" motion reads as horror: the creature movement in Still Wakes the Deep came from a technical glitch the team kept because it unnerved everyone ([GamesRadar, 2024](https://gamesradar.com/games/horror/still-wakes-the-deeps-creature-movements-were-created-by-a-technical-glitch-and-they-were-so-good-it-immediately-unnerved-everyone), **secondary**). Stillness while watched is an idea, not a sourced technique; A6 or N4 can confirm whether it has been used.

## 3. Key poses plus springs, as an authoring route (input for N3)

The owner does not animate. N3 compares Blender and Cascadeur keyframing. A third route is worth adding to N3: a few key poses per move, posed in the editor, with springs filling the motion between them. Shipped games show it works:

- Overgrowth builds a full move set from a handful of poses and procedural motion between them ([David Rosen, GDC 2014, "Animation Bootcamp: An Indie Approach to Procedural Animation"](https://gdcvault.com/play/1020049/Animation-Bootcamp-An-Indie-Approach), **official** talk).
- Spring and second-order dynamics give weight, overshoot and settle with three numbers (speed, bounce, anticipation) ([Daniel Holden, "Spring-It-On", 2021](https://theorangeduck.com/page/spring-roll-call); [t3ssel8r's second-order dynamics, via Hackaday, 2022](https://hackaday.com/2022/06/30/a-math-based-personality-for-games), **secondary**).
- Gameplay runs on a few points while the full skeleton follows them ([Gibbon: Beyond the Trees, 2022](https://hemispheregames.com/2022/03/19/physics-based-animation-in-gibbon-beyond-the-trees), developer blog).
- Creatures built from shared procedural scripts ([Rain World, Unity blog, 2025](https://unity.com/blog/exploring-procedural-design-rain-world), **secondary**).

How it fits without changing D-11: a tool bakes the key poses and spring settings into ordinary `Animation` clips (the same kind `ProceduralClips` makes today), so the runtime keeps hard cuts plus dead blending and `ActionDefinition` windows stay the timing source. The owner would pose and tune; the tool writes the clips. Possible home: a Stage 7 tool card, or part of the handover plan (S8.2).

## 4. A motion tuning panel for the handover

After handover, content is filled in by someone who does not program. The sandbox has debug keys for a readout, slow motion, hit volumes and a reset. For tuning motion by eye, the outside plan listed:

- Sliders for each uncanny layer's `intensity` and settings, the dead-blend half-lives and blend time, and per-boss reaction strength, changed while the game runs.
- A key that saves the current values as a preset `.tres`, so a good accident is never lost (the Still Wakes the Deep lesson above).
- Keys that switch each modifier layer on and off, to see what each adds.
- Single-frame step on the actor clock, beside the existing 25% slow motion, to judge wind-ups and first active frames.

Possible home: Stage 7 (tools) or S8.2.

## 5. Engine and tool findings

| Finding | Confidence | Means for us |
| --- | --- | --- |
| Godot 4.6 brought back built-in IK (`TwoBoneIK3D`, `ChainIK3D`, `FABRIK3D`, `CCDIK3D`), beside the bone tools that already existed (`SpringBoneSimulator3D`, `LookAtModifier3D`) ([Godot blog](https://godotengine.org/article/inverse-kinematics-returns-to-godot-4-6/)) | official | Already used here; the project's own two-bone solver stays (see section 6) |
| Active ragdolls with Jolt work but users report fiddly tuning ([forum](https://forum.godotengine.org/t/active-ragdolls-in-godot-jolt-is-it-even-possible/117047)) | forum | Supports keeping ragdoll to partial, isolated layers (TD §8.1) |
| Motion matching in Godot exists only as community GDExtensions, for example [godot-motion-matching](https://github.com/GuilhermeGSousa/godot-motion-matching) (targets 4.4, MIT, needs root motion, no tagged releases) | official repo | Agrees with D-11 |
| Animation sources for a non-animator ([Cinevva guide, Sep 2026](https://app.cinevva.com/guides/ai-animation-generators-3d)): Mixamo is humanoid-only and in maintenance; Meshy auto-rigs quadrupeds and stylised characters; text-to-motion tools make 1-10 s humanoid clips; video mocap (DeepMotion, Plask, Rokoko Vision) slides on fast moves; Cascadeur is free for non-commercial use, about EUR 12 a month for indies | secondary, check prices | Input for B3 and N3: creature bosses have no mocap shortcut, which is a further reason for section 3 |
| fmod-gdextension 6.1.0 targets Godot 4.5 and FMOD 2.03 ([releases](https://github.com/utopia-rise/fmod-gdextension/releases)) | official repo | Check support for 4.7.2 before FMOD is chosen over Wwise (D-21, C4) |
| Amnesia: The Bunker plays a near-inaudible Shepard tone while the lights are on and cuts it when they go out, so the change itself adds tension ([GamesRadar, Jul 2023](https://gamesradar.com/amnesia-the-bunker-uses-a-sound-illusion-from-scary-movies-and-mario-64-to-quietly-stress-you-out)) | secondary | The Shepard-Risset riser is planned (S4.3); this adds the idea of cutting it on a state change as a Dread Director cue (A5, A6) |

## 6. Where the outside research disagrees with this repository

In each case the repository's choice stands; it was made later and with more evidence.

| Outside research said | Repository | Note |
| --- | --- | --- |
| Godot 4.6 | Godot 4.7.2, forward-compatible with 4.8 (D-01) | 4.6 was the version the owner's other games use |
| Use the engine's `TwoBoneIK3D` | Own `TwoBoneIK` solver, because `TwoBoneIK3D` folded the arm behind the head on the mannequin (build plan, S3.7e engine notes) | The outside note did not test it |
| Full ragdoll for knockdowns and deaths | Hard cuts into stagger and fall clips; ragdoll only on isolated layers (TD §8.1, §8.6) | No change suggested |
| Run the build with the owner's Megalophilia task files and AGENTS.md | This repository's own runbook, build plan and AGENTS.md | Dropped |

## 7. A research prompt for what is still open (optional)

Sections 2 to 4 rest on one pass of searching. If they are taken up, this prompt fills the gaps. It does not repeat A2 (finished), N3 or N4. Route G (or L), in the research plan's format; ID H1 so it does not clash with existing IDs.

```text
ROLE: Technical animator for 3D action games, working with procedural animation.

CONTEXT: A horror boss fighter in Godot 4.7.2 (moving to 4.8), made by one developer who does
not animate, with AI models writing GDScript. Combat timing lives in data; clips are played as
hard cuts with dead blending; deliberately "wrong" motion comes from SkeletonModifier3D layers
after IK (held poses, tremor, breath drift, snaps), faded out before every attack's wind-up.

GOAL: Evidence for three additions: more kinds of wrong motion, a key-pose-plus-springs way to
author clips without keyframing, and tools that let a non-programmer tune motion by eye.

QUESTIONS
1. Which horror or action games built unsettling creature motion procedurally or from kept
   glitches (for example Still Wakes the Deep, Rain World, Inside, Amnesia, Signalis), how was
   each built, and what did the developers say made it work?
2. Has "freezes while watched, moves while unwatched" been used in games, and how did players
   read it in combat rather than exploration?
3. Per-limb desync, per-limb time scaling and joints bent past their limits: documented uses,
   and how they were kept readable when the creature attacks.
4. Authoring moves as a few key poses with spring or second-order interpolation (Overgrowth,
   Gibbon, t3ssel8r): how the poses and spring settings were stored, and whether anyone baked
   the result into ordinary clips.
5. Runtime or in-editor tuning tools that let designers tune procedural motion with sliders and
   saved presets: examples, and what they exposed.

RULES: Prefer developer talks, postmortems, official docs and developer blogs; label forum posts
and news sites as such. Give a working URL and date for every claim. Say plainly what you could
not find.

OUTPUT FORMAT: (1) one table per question: case, technique, how it was built, source;
(2) contradictions between sources; (3) what could not be found.
```

## 8. Left out on purpose

Fiction, art and content research from the outside plan (lists of inspiring games, fiction, artists and composers; creature, place and achievement-name surveys; the boss-pair scope maths) is out of scope here and already has a home in the research plan's F and N tables and in A7.
