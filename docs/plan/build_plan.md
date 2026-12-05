# Build plan (core and frameworks)

Version 2, 4 December 2026; status updated for code version 0.5. This plan covers everything that can be built without characters, story text, art or audio: the rest of the core and every framework. Content work (bosses, fiction, art, sound) comes after it and gets its own handover plan (step S8.2).

Version 2 adds what the boss reference images (45, reviewed 4 Dec) need: scale tiers up to colossal, climbable colossi, more body types, fights with several enemies, arena devices, and the camera work these need. Changed or new cards are marked **(v2)**. Version 0.5 of the code builds every v2 addition that falls in stages 0-2, on top of stages 1 and 2 from versions 0.3 and 0.4.

Research still to run is in `docs/plan/research_plan.md`; none of it blocks a step here.

## Done so far

| Version | Area | Built | Tests |
| --- | --- | --- | --- |
| 0.2 | Project and services | `project.godot`, logging, event bus, time service, input actions, saves (versioned, atomic, migrations), settings with comfort options, boot scene | `test_combat_clock`, `test_time_scale_stack`, `test_deterministic_rng`, `test_input_actions`, `test_save_store`, `test_settings` |
| 0.2 | Data schemas | Actions and all windows, sweeps, payloads, freeze, telegraphs, defence, input, meter, posture, stats, hurt capsules, specials, prompts, sequences, bosses, phases, moves, branches, enrage, reactions, arena swaps, run and scaling config, moveset | `test_schemas`, `test_placeholder_moves` |
| 0.2 | Combat logic | Input buffer, action executor, geometry, sweeps, hit detection, pools, posture, special meter, defence, damage resolver, hit feel, run scaling | `test_input_buffer`, `test_action_executor`, `test_geometry`, `test_sweep_evaluator`, `test_hit_detector`, `test_pools`, `test_posture`, `test_special_meter`, `test_defense`, `test_damage_resolver`, `test_hit_feel`, `test_scaling`, `test_combatant` |
| 0.2 | Combat scene layer | Fixed-order combat step, combat actor and world nodes, player brain and input driver, scripted dummy, camera rig with lock-on and shake, sandbox, debug overlay and wireframes, placeholder exporter | `test_combat_simulation`, `test_lock_on_selector`, `test_camera_shake`, `test_sandbox_smoke` |
| 0.2 | Tools | Test runner and scripts, static check with the engine API index, content validator | Run by `tools/run_tests.sh` |
| 0.3 | Stage 1 | Run length choice, difficulty by boss position, combat HUD | `test_scaling`, `test_schemas`, `test_combat_hud` |
| 0.4 | Stage 2 | Mannequins, procedural clips, animation driver, dead blending, motion warping, bone sockets and capsules, hit flinch, uncanny layers and telegraph guard, giant IK pieces, mannequin sandbox | `test_mannequin`, `test_procedural_clips`, `test_animation_driver`, `test_dead_blend`, `test_motion_warp`, `test_skeleton_sockets`, `test_reaction_layer`, `test_uncanny`, `test_giant_rig`, `test_sandbox_mannequins` |
| 0.5 | v2 in stages 0-2 | D-29 to D-35 in the docs; schema additions (S0.2); several boss bars (S1.2); every body type (S2.1); hover, crawl and per-arm clips (S2.2); arm-group drivers and executors (S2.3); lock points, climb zones and breakable parts (S2.6); tier-scaled reactions (S2.7); telegraph strength (S2.8); serpent spine (S2.9); surface crawling (S2.10); body selector and crawl alcove in the sandbox (S2.11) | `test_schemas`, `test_mannequin`, `test_procedural_clips`, `test_animation_driver`, `test_uncanny`, `test_giant_rig`, `test_parts_and_arms`, `test_surface_crawler`, `test_combat_hud_group`, `test_sandbox_bodies` |

Test runs in the Claude workspace on Godot 4.7.2 (headless, 4 Dec 2026): version 0.4 passes 246 of 246 tests; version 0.5 passes 290 of 290 with no script errors, and the sandbox runs cleanly through every body type and the crawl. Milestones M0, M1 and M2 still wait for you to run the tests on your machine and play the sandbox.

After stage 8, content work (P8 vertical slice, P9 release preparation) continues elsewhere from the handover plan.

## How the work is split

| Model | Takes | Why |
| --- | --- | --- |
| Opus | Architecture, systems with tricky maths or timing, anything other systems depend on, QA reviews, plan revisions | Mistakes here spread into every later step |
| Sonnet | Systems with a clear spec: data, logic and nodes whose behaviour this plan pins down | Reliable on well-specified code |
| Haiku | Small, mechanical, fully specified tasks: helpers, wiring, data, tests from a list, doc updates | Cheap; the card leaves nothing to decide |

Rules for every step:

1. Each step is one task card below. When a Sonnet or Haiku step starts, Opus expands its card into an agent brief (template at the end) with the exact current signatures, then reviews the result.
2. A step is finished when `python3 tools/dev/static_check.py` reports 0 errors, its tests exist, this file and the technical design status lines are updated, and Opus has reviewed it.
3. Godot 4.7.2 runs headless in the Claude workspace (the official Linux build from the GitHub release page downloads there; earlier sessions assumed it could not). Whoever builds a step runs `GODOT=<binary> tools/run_tests.sh` before handing it back. At the milestones you play (M3, M5, M7; M0-M2 are passed) you also run the tests on your machine and play the build, since headless runs cannot show everything; what you report becomes fix cards that go before new steps (milestones do not stop building, rule 6).
4. Steps in a stage can run in parallel unless "Needs" says otherwise.
5. **Look it up first (added 4 Dec 2026).** Before planning or building a step that leans on engine behaviour (skeleton modifiers, physics, rendering, audio, import, export, platform rules), spend a few searches on what Godot developers already know: the official docs for 4.7/4.8, godotengine GitHub issues and pull requests, the Godot forum and proposals, and well-kept add-ons. Check every finding against the version (much online material is for 3.x or 4.0-4.2) and confirm it with the static check and a test run before relying on it. Copy code only under a compatible licence (MIT and similar), with the source in a comment. Put what matters into the step's card or `AGENTS.md` with its link. This is for engineering questions; design research stays in `docs/plan/research_plan.md`.
6. **Scheduled builds (5 Dec 2026).** Scheduled builder (Sonnet), reviewer (Opus) and Godot-watch runs follow `docs/automation/runbook.md`. The reviewer labels good pull requests `ready-to-merge` and you merge them when free (Claude is not allowed to merge); the builder waits while 8 step pull requests are unmerged. Builder and reviewer run every hour (since 5 Dec 2026). Fix cards (`S<stage>.F<n>`) from your reports or the reviewer's findings go before new steps.
7. **(v2)** Done in 0.5: D-29 to D-34 (and D-35) are in `docs/decisions.md`, this file is in sync with the Project copy, and the TD lists the new schema fields.

## Does anything wait for Wave 2 research?

No step is blocked. Research that has not arrived only changes tuning numbers and content, which stay in data. Defaults are used until then:

| Research | Affects | Default until it arrives |
| --- | --- | --- |
| A5 audio | S4.2-S4.4 | Native Godot audio behind the audio director; Wwise can replace the backend later |
| A6 dread and distortion | S4.1, S4.6, S4.7 | Tension model and comfort limits in TD §10; flashes capped at 3 per second |
| A7 narrative at scale | S5.3, S5.4 | Template bridges from shared tags; bespoke bridges where written |
| A8 presentation | S5.5-S5.8 | In-house sequencer, panels and path scenes as in TD §11 |
| A9 progression | S1.1, S6.x | Provisional curves below |
| B3 production pipeline | Handover plan only | Code-built placeholders |

## Decisions changed by your answers (4 Dec 2026)

- **D-24 (revised)**: 13, 17, 23 and 29 are run lengths the player picks at the start of a run, like a difficulty setting. The roster still needs at least 30 bosses; 32 or more keeps a real choice at the last bosses of a 29-boss run.
- **D-10 (revised)**: difficulty depends on the boss's position in the run (N = bosses already beaten), not on the run length. The 17th boss is harder than the 13th in any run. The player's hidden power ("level") also rises with N and carries most of the balance. Provisional curves until A9:

| N (bosses beaten) | 0 | 4 | 8 | 12 | 16 | 22 | 28 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Boss HP x (1 + 0.06N) | 1.00 | 1.24 | 1.48 | 1.72 | 1.96 | 2.32 | 2.68 |
| Boss damage x (1 + 0.035N) | 1.00 | 1.14 | 1.28 | 1.42 | 1.56 | 1.77 | 1.98 |
| Boss posture x (1 + 0.03N) | 1.00 | 1.12 | 1.24 | 1.36 | 1.48 | 1.66 | 1.84 |
| Moveset tier (thresholds 4, 9, 17) | 0 | 1 | 1 | 2 | 2 | 3 | 3 |
| Player damage x (1 + 0.045N) | 1.00 | 1.18 | 1.36 | 1.54 | 1.72 | 1.99 | 2.26 |
| Player max HP x (1 + 0.03N) | 1.00 | 1.12 | 1.24 | 1.36 | 1.48 | 1.66 | 1.84 |

A 13-boss run tops out at tier 2; longer runs reach tier 3 and stay there longer.

## Decisions from the boss references (4 Dec 2026, v2)

- **D-29 Scale tiers.** Every boss has `scale_tier` in its data, measured in player heights (player 1.8 m): **S** duelist 1.3-1.5x, **M** Souls 2-4x, **L** giant 5-12x, **XL** colossal 15x and up (Dragon God, God of War titans, Phalanx). The tier picks defaults for camera framing, lock-on, arena size, shadow and fog distance, and hit-stop feel. 1.3x is the smallest boss.
- **D-30 Climbable colossi.** XL bosses can be climbed by default; a boss can opt out (`climbable = false`) and be fought from the ground when its parts come within reach. Colossus motion is mostly pre-recorded (as with Cronos in God of War III): a colossus can run on scripted motion tracks with set windows, rather than the full boss brain. Climbing works on moving bodies.
- **D-31 Arena devices.** Arenas and bosses can own interactive objects: switches, objects to pull or break (a sword in stone, chains), hidden ones to discover, parts to combine, and mounted weapons (ballista, cannon, or invented ones). Devices have states, can trigger phases, and a boss can contest them (for example, a demon lord trying to stop the hero pulling the sword out). The boss may or may not know about a hidden device.
- **D-32 Several enemies per fight.** An encounter can hold several boss actors (a trio, a summoner and its creature, a captive above a crowd). End conditions and phase changes can depend on which actors are down; a token limit caps how many attack at once.
- **D-33 Telegraph readability.** Wind-ups do not have to be obvious every time, and glow is optional per move (`TelegraphCue.glow`, off by default). Fairness stays with the timing rules (D-14 and the A6 telegraph rule), not with visibility on every attack.
- **D-34 Body types.** Placeholders and rigs cover: humanoid biped, long-limbed crawler (walls and ceilings included), giant, floating robed (no legs), many-armed (arms as separate parts), and colossus.
- **D-35 Arms and parts (0.5).** Extra arm pairs are arm groups with their own executor and animation; arm actions cost no stamina or meter and stop with the body. Breakable parts have their own HP; main HP takes `main_damage_share` until the part breaks. XL bosses react only to part breaks and device hits. Details in `docs/decisions.md`.

## Milestones

Since 5 Dec 2026 milestones do not block building, and you play only M3, M5 and M7; the scheduled reviewer checks M4 and M6 from tests, screenshots and bot fights (`docs/automation/runbook.md`).

| Milestone | After stage | Checked by: what |
| --- | --- | --- |
| M0 | 0 | You (passed 4 Dec): test suite passes on your machine |
| M1 | 1 | You (passed 4 Dec): sandbox shows the HUD; run length can be chosen in code |
| M2 | 2 | You (passed 4 Dec): fighters are animated mannequins of every body type (F2 in the sandbox); cancels have no pops; a crawler walks on the ceiling (F3) |
| M3 | 3 | You: placeholder bosses fight with phases, specials and cinematics: a duelist, a giant, a trio, and a climbable colossus with a ballista and a contested device |
| M4 | 4 | Reviewer (screenshots, clips, audio levels): dread sound and distortion respond to the fight; comfort sliders work |
| M5 | 5 | You: a full 13-boss placeholder run with story transitions and choices |
| M6 | 6 | Reviewer (bot runs across saves): achievements, collectibles and the pause screen work across runs |
| M7 | 7 | You: tools run; QA pass done; handover plan written |

M0, M1 and M2 can be checked together on version 0.5: run the tests, then play the sandbox.

---

## Stage 0: Verify what exists

**S0.1 Fix test failures** · Opus · Needs: your test run · Done in the Claude workspace (0.4 and 0.5 pass headless; docs synced in 0.5); your local run confirms M0
You run `tools/run_tests.sh` and paste the output. Opus fixes every failure and script error, then adds a rule to `AGENTS.md` for each kind of mistake found, so agents avoid it later. **(v2)** Also adds D-29 to D-34 to `docs/decisions.md`, syncs this plan into `docs/plan/build_plan.md`, and adds the new schema fields (S0.2) to the TD. (Done in 0.5.)

**S0.2 Schema additions** · Sonnet · **(v2)** · Done (0.5, built by Opus)
- `BossDefinition`: `scale_tier` (S, M, L, XL), `climbable: bool` (default true; only XL bosses are climbable, see `is_climbable()`), lock points.
- `EncounterDefinition`: `actors: Array[EncounterActorDef]` (boss id, role: main, partner, summon, captive, add), `end_condition` (all_down, actor_down with id, device_state, survive_seconds), `attack_tokens: int` (default 1).
- `ArenaDeviceDef` (see S3.15) and `ArenaDefinition.devices`.
- Telegraph glow and readability per move.
- `MotionTrackDef` for scripted colossus motion (see S3.13).
- Content validator: new fields resolve; XL bosses have at least 2 lock points; encounters with more than one actor have an end condition.
- Tests: `test_schemas` extended.
- As built: there is no `MoveDefinition`; glow and readability live on the move's `TelegraphCue` as `glow` and `strength`. Lock points are the existing `LockOnSocket` list (`BossDefinition.lock_on_sockets`), extended with `priority`, `enabled_phases`, `part_id` and `disable_when_broken`; "tier visibility" became `enabled_phases`. Also added because later steps need them: `height` (checked against the tier), `body_type`, `parts` (`BodyPartDef`), `climb_zones` (`ClimbZoneDef`), `arm_groups` (`ArmGroupDef`), `MotionWindowDef`, `DeviceEffectDef`, `MountedWeaponDef`, `HurtCapsuleDef.part_id`. Single-actor encounters may use the MAIN_DOWN end condition; group fights must pick another. The validator also checks requirement chains between devices for unknown ids, unknown states and cycles, and that every encounter's boss ids have definitions.

## Stage 1: Run length and HUD

**S1.1 Difficulty by boss position** · Sonnet · Done (0.3)
- `RunConfig`: replace the playthrough policy with `lengths: PackedInt32Array = [13, 17, 23, 29]`, `default_length: int = 13`, `is_valid_length(n) -> bool`, `minimum_roster() = max(lengths) + 1`. Keep `validate()`.
- `ScalingConfig`: per-boss slopes (`boss_hp_per_boss` 0.06, `boss_damage_per_boss` 0.035, `boss_posture_per_boss` 0.03, `player_damage_per_boss` 0.045, `player_hp_per_boss` 0.03), `tier_thresholds: PackedInt32Array = [4, 9, 17]`, `max_index` 28.
- `RunScaling`: `boss_multipliers(cfg, boss_index) -> Dictionary`, `tier_for_index(cfg, boss_index) -> int`, `player_multipliers(cfg, rank) -> Dictionary`, `apply_to_boss(combatant, boss, cfg, boss_index) -> int`. Remove `progress()`.
- Tests: rewrite `test_scaling.gd` against the table above; update the run-config test in `test_schemas.gd`.
- Docs: D-10 and D-24 in `docs/decisions.md`, TD §6.4, §11.1, §12.1, the data authoring guide.

**S1.2 Combat HUD** · Sonnet · Done (0.3; v2 additions in 0.5)
- `src/ui/hud/combat_hud.gd` (CanvasLayer). **(v2)** Several boss bars stacked (up to 3), or one shared bar when the encounter marks actors as `shared_bar`. As built: `bind(world, player_id, boss_id, name_key)` for one boss and `bind_bosses(world, player_id, boss_ids, name_keys, shared_bars)` for several; a shared row sums HP and shows the posture of the member closest to breaking.
- Player: HP bar with a lighter regain segment, stamina bar (also drained by climbing grip), heal charges, meter bar with 4 history pips coloured by staleness tier (fresh, stale, spent).
- Boss: name (translation key), HP bar and posture bar. Honour `gameplay/boss_vitals`: `bar` shows both, `diegetic` and `hidden` show posture only.
- Prompt widget: `show_prompt(action: StringName, seconds: float, caption_key := "")`, `hide_prompt()`; shows the bound button for the action. Also used for device interaction prompts (the caption names the interaction).
- Reads state in `_process`; never changes gameplay. Added to the sandbox.
- Tests: `test_combat_hud` (one boss, in the sandbox) and `test_combat_hud_group` (three bosses, then one shared bar).

**S1.3 Gate M1** · Opus review done; waiting for your M1 test.

## Stage 2: Animation

**S2.1 Mannequin rigs** · Sonnet · Done (0.4; v2 additions in 0.5)
- `src/placeholder/mannequin_factory.gd`: `humanoid(height := 1.8)`, `long_limbed(height := 2.6)`, `giant(height := 9.0)`, `colossus(height := 30.0, segments := 0)` (segments > 0 builds a serpent-like spine chain instead of legs), `floating_robed(height := 2.4)` (no legs; a skirt of hanging box strips on the raised pelvis, which is the hover bone), `many_armed(height := 3.0, arm_pairs := 3)`, and `for_body(body_type, height)`. Each returns a root with a `Skeleton3D` and box meshes attached with `BoneAttachment3D` (no skinning).
- Bone names in `MannequinRig.BONES` (constant list): pelvis, spine, chest, neck, head, shoulder/upper_arm/forearm/hand left and right, thigh/shin/foot left and right, plus `weapon_base` and `weapon_tip` under the right hand. Extra arms follow `arm_<n>_<side>_<part>`; colossus spine segments `seg_<n>` ending in `seg_tip`; robed skirt strips `skirt_<n>`.
- Colossus mannequins mark climb zones (S3.13) on chosen bones in metadata (`climb_zone_defs()`); many-armed ones list their arm groups (`arm_group_defs()`).
- Test: bone count, parents, rest positions above the floor (floating: above the hover height), sockets resolvable by name, for every body type.

**S2.2 Procedural clips** · Sonnet · Done (0.4; v2 additions in 0.5)
- `src/placeholder/procedural_clips.gd`: `build_library(actions, bones, floating, crawler)` and `build_library_for(skeleton, actions, exclude, crawler)`, which drops tracks for bones the skeleton lacks or another player animates.
- One clip per action id, length = `total_duration`, rotation tracks only. Wind-up before the first active frame, the swing follows the sweep's angles during the active window, recovery after.
- Generic clips: idle, walk, run, hit_light, hit_heavy, stagger, fall, guard, deflect, dodge, heal. **(v2)** Plus hover_idle and glide for floating bodies, crawl_idle and crawl for crawlers, and per-arm swings for many-armed bodies (`build_arm_library(actions, arm_bones, side)`: one arm can swing while others idle; left arms are mirrored).
- Test: a clip for every placeholder action with matching length; no tracks for missing bones; arm clips touch only their arm.

**S2.3 Animation driver** · Sonnet · Done (0.4; v2 additions in 0.5)
- `src/animation/animation_driver.gd` node: listens to the fighter's executor (`started`, `ended`, `cue_fired`) and hit results.
- On action start: `DeadBlendModifier.capture()` then `AnimationPlayer.play(clip, 0.0)` (hard cut). Playback speed follows the fighter's clock (0 during hit-stop).
- Idle and locomotion clips by speed; reaction clips by reaction tier.
- Cosmetic cues only fire if the action that sent them is still running (D-12).
- **(v2)** Many-armed bodies: one driver per arm group, so arms can run separate actions. As built: each arm group has its own `ActionExecutor` on the combatant (`Combatant.arm_executors`, `start_arm_action()`), ticked on the same clock, stopped with the body, and resolved by the same hit detection (`HitResult.arm_group`). Boss data lists arm groups in `BossDefinition.arm_groups`; the boss brain (S3.5) decides when an arm swings.

**S2.4 Dead blending** · Opus · Done (0.4)
`DeadBlendModifier` (SkeletonModifier3D, first under the skeleton) per TD §8.3: capture on cut, decaying extrapolation, per-bone half-lives clamped, continuity tests.

**S2.5 Motion warping and root motion** · Opus · Done (0.4: `MotionWarp`, applied in `CombatSimulation`; root motion from clips is not used: placeholder clips are in-place)
Pure `MotionWarp` maths plus integration into the combat step's movement for `WarpWindow` and root-motion actions; limits by max distance and switch-off angle; tests.

**S2.6 Skeleton sockets and bone hurt capsules** · Sonnet · Done (0.4; v2 additions in 0.5)
- `src/animation/skeleton_sockets.gd`: caches previous and current world positions of named bones after each modification pass; provides `socket_lookup(name, alpha)` for SOCKETS sweeps and world capsules for `HurtCapsuleDef.bone`.
- `CombatActor` uses it when its `skeleton_path` is set; the root-only path stays for skeleton-less actors.
- **(v2)** Also provides world transforms for lock points (S3.14) and climb zones (S3.13, `zone_transform`), and per-part hurt pools so an arm or a chain can be broken separately (`part_id` on `HurtCapsuleDef`, part HP in data, `part_broken` event). As built: `PartPools` on the combatant, damage routing in `DamageResolver`, broken capsules removed from the hurt target, `CombatActor.lock_points()` filtered by phase and broken part, `CombatActor.climb_zone_world()`.
- Test: sockets follow a moved bone; interpolation by alpha; a part breaks at its HP; a climb zone rides its bone.

**S2.7 Reaction layer** · Sonnet · Done (0.4; v2 additions in 0.5)
Additive flinch (spine and head turn away from the hit over 0.3 s) for light hits; heavy and critical hits hand over to clips. Starts on the first frame after hit-stop. **(v2)** L and XL bosses use a smaller flinch scaled down by tier (S 1.0, M 0.8, L 0.45, XL 0.25; `AnimationDriver.scale_tier`); XL plays reactions only from data-marked hits (part breaks, device hits: `HitResult.is_data_marked()`).

**S2.8 Uncanny modifiers and telegraph guard** · Opus · Done (0.4; v2 addition in 0.5)
Step-hold, tremor, breath drift and snap modifiers plus the guard that fades them out before every telegraphed attack (D-14). **(v2)** The guard reads the telegraph's `strength`: below 1.0 it fades less (to a floor of 1 − strength: a deliberately hard-to-read move), but never changes the timing.

**S2.9 Giant rig setup** · Sonnet · Done (0.4; v2 addition in 0.5; spine helper not yet wired into a modifier)
`src/animation/giant_rig_builder.gd`: adds two-bone leg IK on floor ray-casts, a spline spine, angular-velocity limits; hurt capsules follow the adjusted bones. **(v2)** Works for L and XL; serpent colossi get a follow-the-leader spine chain instead of leg IK (`SerpentChain`, `SerpentChainModifier`). `MannequinSetup` adds this stack to giant and colossus mannequins.

**S2.10 Surface crawling** · Opus · **(v2, new)** · Done (0.5)
`src/animation/surface_crawler.gd` for long-limbed bosses that walk on walls and ceilings: body aligned to the surface normal from ray-casts, smooth transitions over edges (floor to wall to ceiling), limb IK to the surface, a drop-attack hook. Movement uses surface paths authored in the arena (curves on walls and ceiling), not the navigation mesh. Tests: alignment and edge transitions with a box room. As built: `SurfaceCrawler` (pure, injected ray-cast; `begin_drop()`, `can_drop_onto()`), `SurfaceCrawlerDriver` (runs a body along a `Path3D`, takes over the actor with `CombatActor.external_motion`), `SurfaceLimbIKModifier`, and crawl clips.

**S2.11 Sandbox upgrade and gate M2** · Sonnet, then Opus review · Done (0.4; v2 additions in 0.5; M2 passed 4 Dec 2026)
Sandbox uses mannequins, the driver and sockets; a selector spawns each body type (F2); the dummy becomes a long-limbed mannequin that can crawl to the ceiling (F3: across the floor, up the alcove wall, along its ceiling, then a drop). A many-armed dummy swings its extra arms on its own.

## Stage 3: Bosses, encounters, specials

**S3.F1 Repeated warping moves warp again** · Opus · Fix (found while building S3.2) · Done (5 Dec 2026, reviewed)
A warping move started again straight away (a boss repeating a lunge, or a move cancelled into itself) did not warp the second time: `CombatSimulation._warp` reset the warped distance only when the action resource changed. Key it by the run instead.
- As built: `ActionExecutor.run_serial` counts `start()` calls; `SimFighter.warp_run` (replacing `warp_action`) records the run that `warp_travelled` belongs to. Tests in `test_motion_warp`: a thrust repeated after it ends, and a thrust restarted mid-run, each close to the 1.2 m stop distance; both fail with the old check.

**S3.1 Move scorer** · Sonnet · Done (4 Dec 2026, reviewed)
`src/ai/move_scorer.gd`, pure: `score(entry, context) -> float` and `pick(pool, context, rng) -> BossMoveEntry` with the TD §6.2 formula: weight x distance fit (1 inside the band, linear to 0 within 1.5 m outside) x angle fit x ready (cooldown) x recency (0.25 after an immediate repeat, 0 at max consecutive) x tier gate x context boosts (gap-closers at range, punishes in vulnerability). Weighted-random among the top three. Tests for every factor. **(v2)** Context also carries "player is climbing me", "player is overhead", and "player is using a device" for moves meant for those situations.
- As built: `MoveScorer` (static) reads a `MoveContext` (`src/ai/move_context.gd`) that S3.5 fills in: distance, angle, tier, `cooldowns` (action id to seconds left), `last_action_id` and `repeat_count`, `vulnerability_tag` (from S3.4, already filtered by fairness), the three situation flags and `long_range` (3.5 m). Context boosts come from `BossMoveEntry.tags`: `gap_closer` x1.5 beyond `long_range`, `punish` x2 while exposed. `vs_climbing`, `vs_overhead` and `vs_device` moves are never picked outside their situation and get x2.5 in it (the card did not say whether these gate or only boost). Distance and angle fit still apply to them. The boost numbers are provisional. Ties at third place keep pool order; `pick` returns null, without using the generator, when nothing scores. Cooldowns and recency are keyed by action id.

**S3.2 Goal stack** · Sonnet · Done (5 Dec 2026; merged by the owner before review, reviewed after merge on 5 Dec: no changes needed)
`src/ai/goal_stack.gd` and goals Approach, Strafe, Attack, Recover, Wait, Reposition; **(v2)** plus ContestDevice (move to or attack a device the player is using, or the player at it), ShakeOff (when climbed), and Hover (keep a height band for floating bosses). Each returns RUNNING, SUCCESS or FAIL and has a timeout; failure unwinds to neutral. Tests per goal with a fake fighter.
- As built: `GoalStack` (`src/ai/goal_stack.gd`), `Goal` and `GoalContext`, and the nine goals in `src/ai/goals/`. S3.5 builds a `GoalContext` in each `think()` (never stored: a RefCounted cycle) and calls `stack.tick(context)`; only the top goal runs, a success hands over in the same step, and a failure, timeout, stagger, death or cinematic clears the whole stack. Goal time is the fighter's own scaled time while the goal is on top. Attack starts from the current facing (no snap turn), does not walk into range, and counts chained follow-ups until the body is free. ContestDevice turns to its point first, aims at the player or the device, and performs one move. ShakeOff succeeds when the player is off, fails after `max_attempts`, and never turns. The card did not say how a boss rises, so `SimFighter` gained `hovering` and `vertical_velocity`: a hovering fighter ignores gravity (in `CombatSimulation` and `CombatActor`) and HoverGoal switches it on. TD §6.2's `ComboBranch` goal is not in this card and is left to S3.5. Speeds, bands and durations are arguments or context values for S3.5 to fill from data.

**S3.3 Branch evaluator** · Haiku · Done (5 Dec 2026, reviewed)
`src/ai/branch_evaluator.gd`, pure: `matches(rule, context) -> bool` for every `BranchRule.Condition`; `choose(rules, marker_index, context, rng)`. One test per condition. **(v2)** New conditions: device_state, part_broken, actor_down, player_climbing.
- As built (by Sonnet): `BranchEvaluator` (`src/ai/branch_evaluator.gd`, static) reads a `BranchContext` (`src/ai/branch_context.gd`) that S3.5 fills with fresh values at each marker (`ActionExecutor.branch_marker_reached`). `choose` returns the `BranchRule` (or null), not the action. Rules are tried in written order; each one for the marker whose condition holds gets one roll of its probability and the first success wins, and only a probability between 0 and 1 draws from the generator. `BranchRule` gained the four conditions (appended, so saved numbers keep their meaning) and the fields `device_id` + `device_state`, `part_id` and `actor_key`; `BossDefinition.validate()` rejects a branch on a part the boss does not have. Device ids and actor keys are not cross-checked yet (S7.1: they need the encounter). Points the card left open: dodge directions are the player's own while facing the boss, so the player's LEFT is the boss's right (`BranchContext.dodge_from` names a world direction; BACK and FORWARD are within 45° of straight away and toward); PLAYER_BEHIND is 120° or more off the boss's forward (provisional); ANGLE_OVER holds from `min_value` to `max_value` degrees off forward, either side; PLAYER_HEALING reads `vulnerability_tag == heal`, so S3.4's punish delay applies to it. S3.5 decides how long a dodge stays in `player_dodge`. `signed_angle_to` measures the full 3D angle, so vectors are flattened first ([godot#83650](https://github.com/godotengine/godot/issues/83650)).

**S3.4 Fairness gates** · Sonnet · Done (5 Dec 2026; merged by the owner before review, reviewed after merge on 5 Dec: no changes needed)
`src/ai/fairness.gd`: vision cone (140°), line of sight, punish delay (0.25 s after the player's vulnerability starts), punish chance from 30% rising 25% per repeat. `PlayerBrain` publishes `vulnerability_tag` (heal, cast, **device**, **climb_rest**) on its combatant. **(v2)** Hidden devices: the boss ignores a device it does not know about (`known_to_boss = false`) until it is revealed. Tests.
- As built: `Fairness` (`src/ai/fairness.gd`), one per boss and per attempt. S3.5 sets `config` (the phase's `reaction_policy`), `arena` and `eye_height`, calls `update(boss, player, sim.los_check, rng)` in every `think()`, and puts the returned tag into `MoveContext.vulnerability_tag` and `BranchContext.vulnerability_tag`; `perceived_device(player)` gives the device for `player_using_device` and `GoalContext.device_id`; S3.15 calls `reveal(device_id)`. `PlayerBrain` publishes the tag as soon as the pose starts, with `Combatant.set_vulnerability()`; the 0.25 s delay is applied once, in `Fairness`, on the player's own clock. Heal and cast come from the running action's tags (`heal`, `cast`; no placeholder move is a cast yet), device from `PlayerBrain.using_device_id` (S3.15 sets it) and climb_rest from `PlayerBrain.climb_resting` (S3.13b sets it; it should not flicker, since each new exposure gets a new roll). Points the card left open: the chance is rolled once per exposure, the first time the boss can see it after the delay, and only that counts as a repeat; "rises 25%" is added (30, 55, 80, 100%), counted per tag; sight is checked on every call, so stepping behind the boss or cover ends the punish; the cone is measured in the boss's own frame (so it works for a crawler on a ceiling or wall); line of sight is one ray from the boss's eyes to the player's chest; a device the arena does not list counts as unknown. All four tags need sight, so a climber resting behind the boss is never punished (shake-offs do not use these gates). "Wind-ups never cancel into instant punishes" is left to S3.5, which decides when to act on the tag.

**S3.5 Boss brain** · Opus · Needs: S3.1-S3.4 · Done (5 Dec 2026, reviewed)
`BossBrain` (FighterBrain): phase state machine, goal stack, scorer, branches at markers, enrage, fairness, phase changes that wait for cinematics. **(v2)** Can hand control to a motion track (S3.13) for scripted stretches and take it back at the track's end or at a window. Sets `CombatActor.phase_index` (lock points follow it) and starts arm-group actions (`Combatant.start_arm_action`) for many-armed bosses.
- As built: `BossBrain` (`src/ai/boss_brain.gd`), built from a `BossDefinition`, the encounter's `DeterministicRng` and the run's moveset tier. States `INTRO`, `NEUTRAL`, `ACTING`, `STAGGERED`, `POSTURE_BROKEN`, `CINEMATIC`, `PHASE_TRANSITION`, `TRACK`, `DEAD`, decided again at the top of each `think()` (the TD's Cinematic {Attacker, Victim} split is left to S3.7, which drives both through the sequencer). Phases: the last phase whose `entry_hp_pct` is reached, skipping phases with `min_run_tier` above the run's tier, only forward; a change waits until the body is free and never starts during a cinematic, applies `posture_max_mult`, `posture_regen_mult` and the phase's `reaction_policy` (to `Fairness`), makes posture immune while `transition_poise_immune`, emits `phase_transition_started(index, sequence)` and holds until the encounter calls `finish_transition()` (20 s at most, anti-stuck); without a sequence it goes on at once. Neutral: `MoveScorer.pick` over the phase pool with a `MoveContext` filled through `Fairness`; the plan is Approach (when outside the band) → Attack → Recover (the phase's idle gap); `vs_climbing` moves become ShakeOff and `vs_device` moves ContestDevice; with nothing to pick it walks to the nearest band of a ready move, or strafes 0.6–1.4 s. When something new appears (a climber, a known device in use, a new exposure) the plan is dropped, but only while the body is free; a fact going away lets the plan run on. Branches: markers are queued from `ActionExecutor.branch_marker_reached` and judged on the next `think()` (markers fire inside the combat step, after `think()`), so a chain starts one step after its marker; the rules come from the running move's pool entry. During a wind-up (`STARTUP`) the branch context carries no vulnerability, so a wind-up never cancels into an instant punish; the player's dodge stays in the context for 0.6 s. Cooldowns and repeats are counted from `ActionExecutor.started`, so a chained follow-up counts too. Enrage: at the phase's HP threshold, after its timer (phase time), or on `enrage_now()` (the encounter, when summons die; kept across phases); cooldowns run `cadence_mult` faster and idle gaps take `idle_gap_mult`; frame data never changes. Tracks: `play_track(id, return_on, start)` hands the body to a `MotionTrackPlayer` on the boss's clock; ATTACK windows start their action, every window is emitted as `track_window(window, entered)` (S3.13b turns SHAKE_OFF into `ClimbState.shake`), and control returns at the end of a track that does not loop, at a window of kind `return_on`, or on `release_track()`; a root path places the sim body (an `external_motion` body is placed by S3.13b). Arm groups: each arm swings a random move of its group on its own timer (1.6–3 s) when the player is within 4 m and 90°, at most `max_arms_active` (1) at once. `CombatActor.before_step()` copies `phase_index` from a `BossBrain`. Floating bosses: `hover_min`/`hover_max` push a Hover goal first. Speeds, hover band, arm settings and `player_climbing`, `device_states`, `device_positions`, `downed_actors` are fields for S3.8, S3.10 and S3.13b to set. Tests: `test_boss_brain` (26). Reviewer fixes (5 Dec 2026, 04:42 run): a cinematic that starts during a phase transition (the transition sequence may lock the boss) no longer ends the transition early or leaves posture immune for the rest of the phase; the transition ends only after both the cinematic and `finish_transition()`. A stagger, posture break, cinematic or death during a track now stops it and emits `track_ended` (before, the track was dropped silently, so the owner of an `external_motion` body would never hear it end). Reviewer fixes (5 Dec 2026, 05:42 run): a phase transition is now kept in its own flag, not only in the state, so a track played during it (a motion-track step of the transition sequence, such as the S3.10 colossus rising into phase 2) hands the body back to the transition, which still waits for `finish_transition()`; a stagger or cinematic on that track does the same. Before, the track's end went straight to NEUTRAL and left posture immune for the whole phase. A new phase cannot start while a transition runs. `play_track` over a running track now reports the old one's end, and does nothing once the boss is dead. For S3.7: a cinematic lock on the boss ends any running track, so a sequence that locks the boss and plays a motion track on it needs the stage to drive that track itself, or S3.7 changes this rule. Nothing visible yet (the sandbox still uses `ScriptedBrain`; S3.16 captures bot fights), so no capture scenario. Looked up: nothing engine-specific beyond what S3.1–S3.4 already rely on (signals to bound methods of a `RefCounted`, per AGENTS.md). Review notes for S3.7, S3.8 and S3.13b (06:42 run): a looping track keeps the body, and posture immunity during a transition, until `release_track()` or a `return_on` window, even after `finish_transition()`, so a sequence step that plays a looping track must release it; `play_track` does not cancel a move already running, which plays out on the track until an ATTACK window's action replaces it.

**S3.6 Sequencer** · Opus · Done (5 Dec 2026, reviewed)
Await-based `Sequencer` and the combat step library (wait, camera shot, play animation, move actor, damage, prompt, time scale, parallel, label/jump), skip and idempotent abort. **(v2)** Plus steps: set device state, play motion track, attach/detach climbing player.
- As built: `Sequencer` (`src/cinematic/sequencer.gd`, RefCounted) runs a `CinematicSequence` on a `SequenceStage` (`src/cinematic/sequence_stage.gd`; the base does nothing, S3.7 writes the combat stage). Steps are resources in `src/data/cinematic/steps/`: `WaitStep`, `CameraShotStep`, `PlayAnimationStep`, `MoveActorStep`, `DamageStep`, `PromptStep`, `TimeScaleStep`, `ParallelStep`, `LabelStep`, `JumpStep`, `DeviceStateStep`, `MotionTrackStep`, `ClimbStep`. The owner calls `tick(dt)` (60 Hz in combat); steps are coroutines awaiting the `ticked` signal, with a time cursor per chain so lengths never drift. Prompts store a result (`press(action)` answers them); `DamageStep` reads a brace result (damage x (1 − reduction)) and, when its hit kills, jumps to `lethal_label` or ends the sequence (the `lethal` result is set). `JumpStep` can depend on a result; `end` ends the sequence. Steps with `wait_for_completion = false` run beside the chain and hold the end. Skip: skippable steps end at once but apply their end state; prompts are unskippable by default. `abort(reason)`: idempotent, releases time-scale requests and the prompt, calls `finish()` and emits `finished` once, and wakes every waiting step (a dropped sequencer with steps still waiting would otherwise keep itself alive through its own signal). `CinematicSequence.validate()` also checks jump and lethal labels. Assumptions for review: one prompt open at a time; a press counts on the next tick; damage amounts are passed to the stage as HP plus a share of max HP, and the stage decides the lethality rules of D-09 (the sequencer only branches on the answer). Tests: `test_sequencer` (21). Nothing visible yet, so no capture scenario.

**S3.7 Cinematic lock and special runner** · Opus · Needs: S3.6, S2.9 (pairing in S3.7) · Done (5 Dec 2026; the simulation core only, the scene side moved to S3.7b; merged by the owner before the 07:42 review fixes were re-reviewed, reviewed after merge on 5 Dec: no changes needed)
Confirm, clash, alignment, full/snap/finisher choice, damage split with lethality checks, brace and resonance prompts, bypass for giants, exit; includes the pair coordinator (S2 item "pair coordinator"). **(v2)** Specials can target a lock point (a colossus's head or arm) and can start while climbing.
- As built (by the reviewer, Opus): `CinematicLock` (`src/cinematic/cinematic_lock.gd`), `SpecialRunner` (`src/cinematic/special_runner.gd`) and `SpecialStage` (`src/cinematic/special_stage.gd`, the combat `SequenceStage`). They live in `src/cinematic` (story layer) because they drive the `Sequencer`; they only read and change simulation objects. One runner per fight: the owner calls `step(results, dt)` after every `CombatSimulation.step()` with that step's hits, at 60 Hz, and the sequencer is ticked with that unscaled `dt`. Openers are ordinary actions: `register_special(fighter_id, special)`, and the runner notices a fighter's executor running the opener, so `PlayerBrain` and `BossBrain` need no change. Confirm: a HIT or POSTURE_BROKEN by the opener (main executor). Bypass (`bypass_for` against giant mass class, `airborne`, `wall_pinned_check`): an in-arena burst of `burst_share` of max HP, no lock. Lock not free (another lock, or either fighter already `in_cinematic`): the hit stays ordinary. Alignment: `clearance_check(spot, clearance_radius)` at `pair_offset` from the attacker; on failure a 0.8 s stagger and no cinematic. Lock: both stop, `in_cinematic` and `cinematic_invulnerable`; the victim is placed at the pair offset facing the attacker; every other fighter's clock runs at `bystander_time_scale` (`CombatClock.lock_scale`, back to 1 at the exit). Damage: `share_for(attacker HP)` of the victim's max HP; `confirm_split` of it at the confirm, the rest through the sequence's `DamageStep`s, whose `max_hp_share` the stage reads as their part of the climax (a sequence's damage steps adding up to 1.0 deal the whole climax, and the same sequence follows the low-HP share). Choice: `sequence_for(first use of this special in the phase, lethal, phase)`, where lethal means the special's total would kill and the phase comes from `phase_provider` (the encounter sets it); lethal on the confirm with no finisher ends the lock at once. Prompts: `press(action)` answers the sequence's `PromptStep`s (brace through `DamageStep.brace_result`); a PromptStep whose result is `resonance` that came out true for a player attacker adds the special's RESONANCE window `effect` of the victim's max posture at the end. Clash: two opposing openers whose armour starts within `clash_window` lock both for `clash_duration`; `press_clash(id)` wins, otherwise the higher meter, then the earlier armour; the loser is pushed back 2 m and refunded `clash_refund` of the opener's meter cost. Assumption for review: the winner's special then confirms on the loser. Exit: one `_exit()` for every path; both stay invulnerable `invuln_after` (0.3 s, 18 frames) more; `abort()` is idempotent; signals `lock_started`, `lock_ended` (the encounter pauses the fight timer on them), `confirmed`, `burst_landed`, `alignment_failed`, `clash_started`, `clash_ended`. `SpecialStage` reports camera shots, clips, prompts and time-scale requests as signals, and clip lengths come from an optional `clip_length` callable (0 without one). Tests: `test_special_runner` (20 after the review). Not wired into a scene yet, so nothing is visible and there is no capture scenario. Looked up: nothing engine-specific (signals to bound methods; the test's lambdas capture the test, so it drops the runner in `after_each()`, as the leak check showed).
- Review fixes (reviewer run, 5 Dec 2026, 07:42 UTC): bystanders are slowed through a new `CombatClock.lock_scale` (multiplied with `base_scale`, set to 1 at the exit) instead of saving and restoring `base_scale`, so a `base_scale` change made during a lock (the S3.10 trio speeding up when one member falls to a special) survives the exit. A listener that aborts from `confirmed` or `lock_started` no longer leaves a sequence playing on a freed lock. 3 new tests, all fail on the old code.
- Notes for later steps: (1) `lethal` is decided before brace prompts, so a player who braces can survive a boss's finisher: a boss finisher must put its kill beat behind `DamageStep.lethal_label` (S3.10). (2) A clash needs no distance: with several bosses (S3.8, D-32), a far boss's opener can clash with the player's opener aimed at another boss; S3.7b decides a clash range. (3) TD §5 also slows projectiles and hazards to 0.05 during a lock; none exist yet (S3.7b and S3.15 should use `lock_scale`).

**S3.7b Specials in the scene** · Opus · **(new, split from S3.7)** · Needs: S3.7, S3.8 · Done (5 Dec 2026, reviewed; the scene owner, clash input and range; the camera, clips, prompt UI and pair coordinator moved to S3.7c and S3.7d)
The scene side of S3.7. A `SpecialRunner` owned by the fight (`CombatWorld` or the encounter), stepped after the simulation, with `clearance_check` from a physics shape query and `phase_provider` from the boss brain. `SpecialStage` signals wired to the camera (shots, the 0.25 s blend back at the exit), the animation driver (clips and their lengths), the prompt UI and `TimeService` (time-scale requests). The pair coordinator (TD §8.5): contacts through `BoneConstraint3D` and IK toward sockets, reset on abort, both fighters snapped to valid floor and cut into recovery clips. Physics interpolation reset after the victim is placed. The clash input for the player (`press_clash`) and a timed boss answer. A clash range for fights with several bosses (S3.7 note 2), and projectiles and hazards slowed with the bystanders (TD §5). **(v2)** Specials that target a lock point (a colossus's head or arm) and specials started while climbing (S3.13b). Capture scenarios for a lock, a clash and a burst.
- As built (by the reviewer, Opus): `SpecialDirector` (`src/cinematic/special_director.gd`, a Node in the story layer) owns the fight's `SpecialRunner`. `bind(world, encounter)` makes the runner on the world's simulation; the director collects `CombatWorld.hit_resolved` during the tick and steps the runner at physics priority 50, after the world (0) and before `EncounterNode` (100). `clearance_check` is a sphere shape query on the world layer, lifted off the floor by its radius; `phase_provider` is `Encounter.main_phase`; a lock or clash sets `Encounter.timer_paused` and the exit clears it, so `Encounter` never calls up into `src/cinematic`. `CombatActor.before_step()` copies the body into the fighter, so the director puts the locked pair's simulation transforms back on their bodies after every runner step and resets physics interpolation on the confirm and on any jump over 0.3 m (otherwise the next step pulled the victim back to where its body stood). Stage time-scale requests go to `TimeService` at cinematic priority and are all released at the exit; camera shots, clips (with actor ids, not `attacker`/`victim`), prompts and the lock's start and end are re-emitted as the director's own signals, and `clip_length` takes the animation driver's lengths. Input: during a clash the special button calls `press_clash` for the player, and the open prompt's own input action answers it (`read_input = false` for tests and bots, which call `press_clash()` and `press()`). New data on `SpecialDefinition`: `clash_range` (6 m; two openers clash only within the smaller range of the two, S3.7 note 2) and `clash_answer_time` (0.55 s; a boss presses then, so the player must press first; negative = never, the meter decides), both validated. Tests: 3 new runner tests (boss answer, player press first, out of range) and `test_special_director` (4: lock in the scene, wall at the pair spot, clash press, a sequence move carries the body; the last fails without the body sync). Capture scenario `specials` (lock, clash, burst). Projectiles and hazards do not exist yet; whoever adds them (S3.15d, S3.10) slows them with `CombatClock.lock_scale` like the bystanders. Looked up: [PhysicsDirectSpaceState3D](https://docs.godotengine.org/en/4.2/classes/class_physicsdirectspacestate3d.html) and [PhysicsShapeQueryParameters3D](https://docs.godotengine.org/en/4.2/classes/class_physicsshapequeryparameters3d.html) for the clearance query (names and arguments confirmed by the static check against 4.7.2); [a forum report](https://forum.godotengine.org/t/input-is-action-just-pressed-report-true-for-two-frames/84942) that `is_action_just_pressed` can read true on two frames, which is harmless here (the first clash press wins; a second prompt press after the prompt closed does nothing).

**S3.7c Pair coordinator and lock-point specials** · Opus · **(new, split from S3.7b)** · Needs: S3.7b
The pair coordinator (TD §8.5): contacts through `BoneConstraint3D` and IK toward sockets during a special, reset on abort, both fighters snapped to valid floor at the exit and cut into recovery clips. Specials that target a lock point (a colossus's head or arm; the pair offset and contacts taken from the lock point instead of the root) and specials started while climbing (S3.13b: the climber's opener from the climb, the lock ends with the climber back on its zone or dropped). Capture scenario for a lock-point special.

**S3.7d Special presentation** · Sonnet · **(new, split from S3.7b)** · Needs: S3.7b
Wire `SpecialDirector`'s signals in the sandbox and the encounter presenter: `camera_shot_requested` to the camera rig (shots on the combat anchor, the 0.25 s blend back at `lock_ended`), `animation_requested` to each actor's animation driver with `clip_length` from it, and `prompt_shown`/`prompt_hidden` to a prompt widget in the HUD (translation keys, a timer bar; a clash shows the special button). The sandbox player gets the placeholder special, and the training dummy one with a clash answer. Add shots to the `specials` capture scenario showing the camera shot and the prompt. Review note (S3.7b review, 5 Dec 2026): the clash press is the special button, which `PlayerBrain` also pushes into the input buffer as `SPECIAL` (lifetime 0.167 s). A press in the last 0.167 s of a clash the player loses can start a second opener right after it; flush the player's buffer at `clash_ended`, or have `PlayerBrain` skip the special press while `SpecialDirector` reports a clash.

**S3.8 Encounter flow** · Sonnet · Needs: S3.5 · **(v2 revised)** · Done (5 Dec 2026, reviewed)
`src/run/encounter.gd`: intro, fight, phase changes, victory or defeat; several boss actors per encounter (D-32): spawn by role, end conditions from S0.2, phase triggers on actor down, an attack-token director (`request_token(actor) -> bool`, released at recovery) so only N actors attack at once. `EncounterSnapshot` for phase checkpoints and retries (seed + attempt) includes every actor, part pool and device state. Binds the HUD with `bind_bosses` and the encounter's shared-bar groups. While the encounter loads, every boss body and arena mesh is drawn once behind the loading screen, so the graphics driver compiles its pipelines then and the fight does not hitch when a body first appears. Tests: snapshot round trips; trio with one token; summoner fight ending on the summoner's death.
- As built (by Sonnet): `Encounter` (`src/run/encounter.gd`, RefCounted) with `EncounterNode` (steps it after `CombatWorld`, puts its news on `EventBus`), `EncounterSnapshot` (JSON-safe), `AttackTokens` (`src/ai/attack_tokens.gd`), `PipelinePrewarm` (`src/render`) and `EncounterPresenter` (`src/presentation`: loading screen, prewarm, placeholder mannequin bodies, `bind_bosses` with shared bars). New data: `EncounterTrigger` and `EncounterDefinition.triggers` (a downed actor gives others a phase or an enrage); the content validator checks the phases exist. Tests in `tests/unit/test_encounter.gd` and `tests/integration/test_encounter_scene.gd`; capture scenario `encounter`.
- Tokens: an attack, a device contest or an arm swing needs one; it is taken when the boss commits to the move (so held while it closes in) and returned at recovery or when the plan drops. A boss without one closes to just outside its band or strafes. Shake-off moves need none, and scripted motion-track attacks claim one but are never refused.
- Seeds use `[run_seed, encounter_id, attempt]` and then the actor key, not `boss_id` (a trio repeats boss ids).
- The snapshot keeps HP, stamina, posture, meter (with staleness and history), heals, position, facing, part pools, boss phase and forced enrage, devices and fight time. It does not keep the running action, hit-stop, stun, status timers, cooldowns, goals, special use counts, RNG state or maxima: a restored fight starts from neutral. Checkpoints are taken on each new phase of a MAIN actor (`ArenaSwapSpec.checkpoint = false` opts out).
- The player's death beats a victory in the same step. At the end everyone stops and stays `cinematic_invulnerable`; `Encounter.start()` frees a reused player, and whoever keeps the player after a fight without starting another must clear it (S5 run flow).
- Intro and transition sequences are not played yet (the story layer sits above presentation): the presenter waits each sequence's nominal duration (`auto_finish_sequences`).
- Not done here: summons arrive only through `Encounter.spawn_actor()` (no move data summons yet); specials are not wired (S3.7b has `timer_paused` and `main_phase()` to use); no arena scene, arena swap or restore of one (S3.9; the presenter takes the arena root from its caller); `BossDefinition.actor_scene`, boss speeds and hover are not applied (S3.10); device positions are not filled (S3.15); the player's run scaling stays with the run.
- For the owner: a retry from a checkpoint restores the player's HP, meter and heals as they were at the checkpoint, without a refill. Say if retries should refill.

**S3.9 Arena swap** · Sonnet · Needs: S3.8 · Done (5 Dec 2026)
In-place group toggles and streamed swaps (threaded preload at the HP threshold, cutscene or traversal transit). Tests with a dummy scene. **(v2)** Arena settings by scale tier: shadow distance, fog depth and far plane default from the boss's tier, overridable per arena (`ArenaDefinition` fields, -1 = tier default).
- As built (by Sonnet): `ArenaPlan` (`src/run`, pure: streamed scene and swap groups at a phase), arena signals and the transit hold on `Encounter`, `BossBrain.held` and `is_awaiting_transition()`, `ArenaStage`, `ArenaSwitch` and `ArenaStreamer` (`src/presentation`), `ArenaRenderSettings` (`src/render`), wired in `EncounterPresenter` (which now also instances `ArenaDefinition.scene` when the caller gives no arena). `ClimbCoordinator.drop()` lets a climber go before a streamed swap. Tests: `test_arena` (17), `test_arena_swap_scene` (4, dummy scenes in `tests/fixtures/arena/`), one in `test_climb_coordinator`; capture scenario `arena`.
- Rules the card left open: the first MAIN actor's phases drive the arena. Swaps add up, including phases a big hit jumped over; phase 0 and phases above the run's tier change nothing. Swap groups are Godot node groups of the scene in force, and a group starts in the opposite state to the first swap that touches it. A streamed swap's own groups apply to its new scene. An in-place change happens at once (during the phase's transition sequence); a streamed one starts when that sequence ends. During a streamed swap nobody can be hurt, bosses stand still, no fight time is counted, and the phase checkpoint is taken on arrival. CUTSCENE holds the player too and waits the sequence's `nominal_duration` (or `finish_arena_sequence()` with `auto_finish_sequences` off); TRAVERSAL puts the player in the traversal scene with the bosses put away, and arrives within 2 m of its `Exit` marker. Markers: `PlayerSpawn`, `BossAnchor`, `Exit`. A scene that fails to load, or is still loading after 30 s, leaves the fight in the old arena (no soft lock). An `Encounter` without `performs_arena_swaps` (headless fights, the S3.11 simulator) never holds.
- Render distances (provisional, S / M / L / XL, metres): shadows 40 / 60 / 120 / 250, fog depth 80 / 120 / 250 / 600, far plane 200 / 300 / 500 / 1200, taken from the largest boss of the encounter. Fog depth applies only to environments that already have fog on. Streamed scenes get the same values as the fight's arena.
- Not done here: the transit sequence is not played (story layer, as for intros; `arena_transit_started` hands it over); no collectible slots in traversals (S6); `GridMap` and CSG collision are not switched off by a group (use `StaticBody3D`); `BossDefinition.arena_scene` is still unused; real arena scenes come with S3.10.
- Looked up, then checked with a script on 4.7.2: a hidden `StaticBody3D` still blocks rays, while `PROCESS_MODE_DISABLED` on a parent removes it at once; `WorldEnvironment` has no `visible`, and with two in the tree the other applies once one's `environment` is null; `load_threaded_request()` returns OK for a missing file and the status then reads FAILED, so check `ResourceLoader.exists()` first; a path requested twice must be collected twice. One threaded load runs at a time because of [godot#111202](https://github.com/godotengine/godot/issues/111202) (crashes and freezes with several complex scenes); loads can also stall ([forum](https://forum.godotengine.org/t/background-loading-stalls-stuck/104045)), hence the 30 s limit. Docs: [background loading](https://docs.godotengine.org/en/4.7/tutorials/io/background_loading.html).

**S3.10 Placeholder bosses** · Sonnet · Needs: S3.5, S3.7, S3.13-S3.15, S3.15b, S3.15d · **(v2 revised)**
Code-built bosses with export to `.tres`; the content validator passes:
1. Humanoid duelist, tier S (2 phases, 10 moves, branches, 1 special).
2. Giant, tier L (2 phases, streamed second arena, 8 moves, lower-limb lock-on).
3. Floating robed trio, tier S (shared bar, one attack token, the last two speed up when one falls).
4. Colossus, tier XL, climbable: scripted motion track with 3 attack windows, 3 lock points, 2 breakable parts, a ballista in the arena, and a sword-in-stone device the colossus contests; pulling it starts phase 2. Climb zones from `MannequinFactory.climb_zone_defs()`.
5. Ceiling crawler, tier M (crawls walls and ceiling with `SurfaceCrawler`, drop attacks).

Notes from the S3.9 review: (1) nothing checks that `ArenaSwapSpec.target_scene`, `traversal_scene` and `ArenaDefinition.scene` exist; add that check to `tools/headless/validate_content.gd` with the real arenas (not to `validate()`, whose tests use made-up paths). A streamed scene that fails to load live leaves the fight in the old arena, but the phase checkpoint taken there points at the missing scene, so a retry from it stops with `load_failed`. (2) Arena scene roots must be `Node3D`: `ArenaSwitch.set_active()` hides a whole arena through its root's `visible`. (3) During a traversal the boss bar stays on screen and lock-on is not dropped although the bosses are put away; check this when the giant's streamed second arena is built.

Note from the S3.7 review: a boss special's finisher must put its kill beat behind `DamageStep.lethal_label`, because a player who braces can survive a special that was lethal at the confirm.

**S3.11 Balance simulator** · Sonnet · Needs: S3.10
`tools/headless/balance_sim.gd`: headless fights with a scripted player bot (Opus writes its behaviour list in the brief), reports time to kill, specials landed per side, meter cadence and damage taken, by boss and boss index. The bot skips climbing and devices; XL results are flagged as partial.

**S3.16 Bot playtests with captured frames** · Sonnet · Needs: S3.10, S3.11 · **(added 5 Dec 2026)**
So fights can be judged without you playing each one:
- A capture scenario per placeholder boss in `tools/ci/capture.gd` (`fight_<boss_id>`): the S3.11 player bot fights the boss in its arena for up to 60 s of game time while a frame is saved every 0.5 s of game time (`Engine.time_scale` stays 1; run these scenarios with Godot's `--fixed-fps 60` command-line option, which advances exactly one 60 Hz step per rendered frame, so slow software rendering does not skip game time), plus frames at key events (telegraph start, special confirm, phase change, part broken, death).
- Each fight also writes `tests/output/fights/<boss_id>.json`: time to kill, damage taken, specials landed per side, phase times, hits by move, and any rule breaks seen (telegraph shorter than its rule, a hit with no visible wind-up frame, an actor stuck for over 3 s).
- `tools/ci/contact_sheet.py` already turns the frames into one sheet per fight. The reviewer reads the sheets and the JSON at every review and at gates.
- Tests: the scenario list includes every placeholder boss; the JSON schema is checked by a unit test on a short fight.

**S3.13 Climbing and scripted colossus motion** · Opus · **(v2, new)** · Needs: S2.6 · Done (5 Dec 2026; the core only, the fight wiring moved to S3.13b; merged by the owner before review, reviewed after merge on 5 Dec: no changes needed)
- `ClimbZone` behaviour on `ClimbZoneDef` (data built in 0.5): surface shape, grip points or a grip area, `grip_cost`, `shake_resistance`, and which zones connect. World transforms come from `CombatActor.climb_zone_world()`.
- Player climb state in the combat step: attach to a zone, move in the zone's local space so the player rides the animated body, jump between zones, grip stamina drain and regain on rest spots, fall-off when stamina runs out or a shake-off beats the grip, attacks while gripping (stab into weak points as hurt capsules on the zone).
- `MotionTrackPlayer` for `MotionTrackDef` (data built in 0.5): pre-recorded colossus motion (an animation plus root path), with marked windows (vulnerable, shake-off, attack, device-reachable). A colossus can run only tracks, only the brain, or switch between them (S3.5). The body is driven with `CombatActor.external_motion`, as the crawler does.
- Tests (pure maths): local-space riding stays attached under rotation and translation; grip stamina; shake-off resolution; window lookup by time.
- As built: the pure core. `ClimbState` (`src/combat/climb_state.gd`): attach at the nearest point of a zone's +Z face, move in the zone's local x and y (clamped to the box) so the climber rides the body (`world_transform(zone_world)`), grip drain at `grip_cost` per second (x1.5 while moving) and regain on rest spots (25 per second, still), fall-off at 0 grip, shake-off costing strength / `shake_resistance` x 30 grip (thrown when it costs at least what is left), jumps only between linked zones (either side may list the other) for 10 grip, and `weak_point_region()` for stabs. `MotionTrackPlayer` (`src/combat/motion_track_player.gd`): plays a `MotionTrackDef` on `tick(dt)`, emits `window_entered` and `window_exited` (a looping track closes and reopens its windows at the wrap, `stop()` closes them), `finished` at the end of a track that does not loop, and `root_transform()` from the root path under an `origin`. All numbers are provisional fields on `ClimbState` (S3.10 and S3.11 tune them). Tests: `test_climb_state` (10) and `test_motion_track_player` (7). Nothing visible yet, so no capture scenario. Looked up: moving-wall climbing on the Godot forum ([climb on moving walls](https://forum.godotengine.org/t/climb-on-moving-walls/62432), [stick to moving walls](https://forum.godotengine.org/t/stick-to-moving-walls/86586)): platform velocity does not keep a body on a moving wall, so the climber's position is kept in the surface's local space and recomputed each step, as built.

**S3.13b Climbing in the fight** · Opus · **(split from S3.13, 5 Dec 2026)** · Needs: S3.13 · Done (5 Dec 2026; built by the reviewer, fixes reviewed in the 12:42 run)
- Player climb state in the combat step: a climb input attaches to the nearest climb zone in reach; while climbing, the player's body is placed by `ClimbState.world_transform(CombatActor.climb_zone_world(zone))` each physics step (after the boss's skeleton update; `reset_physics_interpolation()` on attach and detach), the move stick drives `ClimbState.step`, jump moves between linked zones, a fall drops the player under gravity, and `PlayerBrain` publishes `climb_rest` on rest spots.
- Attacks while gripping: a stab action that hits the zone's weak-point hurt capsules.
- `CameraRig.set_climb_frame()` gets the climbed zone's up vector while climbing.
- A colossus body driven by `MotionTrackPlayer` through `CombatActor.external_motion`, with SHAKE_OFF windows calling `ClimbState.shake(window.shake_strength)` and ATTACK windows starting `window.action`.
- `MoveContext` and `BranchContext` get `player_climbing` from it.
- Tests: an integration test that climbs a moving colossus placeholder, falls when grip runs out, and is thrown by a shake window; a capture scenario `climb`.
- As built (by the reviewer, Opus): `ClimbCoordinator` (`src/combat/climb_coordinator.gd`, RefCounted, one per fight; `CombatWorld.climbing`) steps every climber after `CombatSimulation.step()`: a grab request attaches to the nearest zone face within `reach` (1.5 m) of any registered body; the stick moves the climber with `ClimbState.step` on the climber's own clock (hit-stop and slow motion apply; stunned, stabbing or in a cinematic it holds still while grip drains); a jump with the stick toward a linked zone jumps there (the linked zone whose face lies most in the stick's direction, in the current zone's plane); a jump with the stick released lets go; the climber is then placed from the zone's current world transform. Falls: grip gone, shaken off, let go, or the body dead (`DetachReason`); a kinematic body drops to `floor_height` under `fall_gravity`, a scene body under its own gravity. SHAKE_OFF windows of a registered `BossBrain` shake every climber on that body (`shake_body()` for other sources, such as S3.10's shake-off moves); `BossBrain.player_climbing` is kept true while anyone climbs it, which feeds `MoveContext` and `BranchContext`. `ClimbIntent` is the data the brain and the coordinator share: `PlayerBrain` writes grab (interact), jump and the stick, reads back climbing and resting, and publishes `climb_rest` from it (a value set by hand, as `test_fairness` does, is kept while the player never climbs). While climbing, `PlayerBrain` starts no ground move; an attack starts `MovesetDefinition.climb_stab` (new field; placeholder `PlaceholderMoves.player_climb_stab()`, a thrust at chest height into the surface), which hits the body's hurt capsules, the weak point first by its priority. `SimFighter.climbing` keeps climbers out of push-apart. Scene: `CombatWorld.add_climbable(actor)` and `add_climber(actor, intent)`; after each step the world places climbing bodies (`CombatActor.place_climber()`; `_move_body` neither slides nor applies gravity while climbing), resets physics interpolation on attach and detach, and keeps a collision exception between climber and body from the grab until the climber lands (checked from the second step after letting go, since `is_on_floor()` only updates in `move_and_slide()`). `CombatActor.climb_zone_world()` with a skeleton now re-applies the body's motion since the sockets were sampled, so a climber does not lag a step behind a moving colossus (bone animation still lags one step). An `external_motion` boss on a motion track with a root path is placed from the brain's transform (`_on_root_track()`); otherwise `external_motion` bodies are read back as before (surface crawler). Camera: the owner connects `ClimbCoordinator.attached`/`detached` to `CameraRig.set_climb_frame`/`clear_climb_frame` with `climbed_zone_world(id).basis.y` (`ClimbDemo` shows it; S3.10 does it for real bosses). `ClimbDemo` (`src/debug/climb_demo.gd`): a box colossus walking a looping track with a shake window at 5 s, a climbable back with a weak point, a rest spot on the head. Tests: `test_climb_coordinator` (9, kinematic) and the integration test `test_climb_fight` (2: climbs a walking colossus and is thrown by the shake window; falls when grip runs out; lands, stands upright, collides with the body again). Capture scenario `climb` (approach, grab, climbing, stab on the weak point, thrown, landed). Looked up: `is_on_floor()` reports the last `move_and_slide()` ([CharacterBody3D docs](https://docs.godotengine.org/en/4.6/classes/class_characterbody3d.html)), hence the landing check; moving a body by setting its transform does not move it through physics ([forum](https://forum.godotengine.org/t/move-and-slide-fails-after-setting-transform-directly/105835)), hence the collision exception while placed on the body.
- Assumptions for review: interact grabs (S3.15 devices also use interact; the coordinator only grabs within reach of a zone, so a device should win when one is in reach, S3.15 decides); a jump with no stick lets go; a hit on a climber does not knock it off (only shakes, grip and death do); no fall damage.
- Review fixes (5 Dec 2026, reviewer run from 11:42 UTC): grip never came back off the body, so after one fall (grip gone, or a shake that beat it) the player could never climb again in that fight; and a scene climber stopped counting as falling at once, so it could grab again in mid-air beside the face. Now a climber keeps falling until it lands (kinematic: at `floor_height`; scene: `CombatWorld` calls `ClimbCoordinator.landed()` once the body is on the floor, from the second step), cannot grab while falling, and regains grip on the ground at `ground_regain` (40 per second, provisional; `ClimbState.regain()`); grip is still kept in the air and between zones. The integration test's landing checks read a stale `is_on_floor()` (true at 1.9 m) and now wait for the reported landing. New unit test `test_grip_comes_back_on_the_ground_not_in_the_air`; new checks in both integration tests. All fail on the old code.
- Found for S3.10: every hit that is not armoured gives a boss hitstun, and hitstun ends a motion track (S3.5), so a stab stops a colossus mid-walk. `ClimbDemo` resumes the walk where it stopped; the real colossus needs armour or a poise rule on its tracks (or the track resumes the same way).


**S3.14 Camera for scale** · Opus · **(v2, new)** · Needs: S2.6 · Done (5 Dec 2026; merged by the owner before review, reviewed after merge on 5 Dec: no changes needed)
Extends the existing camera rig:
- Lock points: several targets per boss from `lock_on_sockets` (`CombatActor.lock_points()` already returns only the enabled ones, with priority and part); switch between parts with the lock-on switch input; points enable and disable by phase.
- Framing by tier: S and M keep the current lock-on; L pulls back and raises; XL frames the player and the targeted part together, with a wide pull-back and a limit on how far the target can sit off-screen.
- Overhead targets: when the target is above the player (ceiling crawler, hovering boss, colossus head), the pitch limit widens, the camera lowers and looks up, and the lock breaks only when the target leaves a cone above the player rather than at the normal pitch clamp.
- Climb camera: follows the player in the zone's frame, smoothed against the body's motion so the boss can move hard without throwing the view.
- Device camera: aims from the mounted weapon.
- Tests: target selection among parts, overhead pitch handling, framing keeps both in view for set sizes.
- As built: `ScaleFraming` (`src/camera/scale_framing.gd`, pure) searches pitch and arm length for the lock-on view that keeps the player's head and waist and the locked point in frame, with the camera above the floor and the feet in frame when that costs little; per-tier profiles set the pull-back (L 0.8–3.5 m, XL 2.5–10 m), anchor raise, FOV bonus (L +10°, XL +14°) and how far an XL point may sit off-screen (10°). `CameraRig` re-solves at 20 Hz and smooths the result; `CombatActor.scale_tier` carries the tier (the old `giant` flag falls back to L). Overhead targets widen the pitch range from −15° to −60° between 30° and 60° of target elevation, and the arm may shorten (to 45%, at least 1.6 m) so the camera can look up without going through the floor. The "cone above the player" became: elevation never ends a lock; a lock ends past `PlayerInputDriver.lock_break_distance` (40 m, measured in 3D so height counts). Lock points: `LockOnSelector.pick` takes the best-scoring actor, then that actor's highest-priority point; `retarget()` moves a lock whose point was disabled (phase or broken part) to the same boss's next point. Climb camera: `CameraRig.set_climb_frame(provider)` takes the climbed zone's up vector (S3.13 will pass `climb_zone_world(zone).basis.y`); `ClimbFrame` tilts the rig toward it with a 0.25 s half-life and at most 120°/s, keeping the camera's own heading so a turning colossus does not spin the view. Device camera: `set_device_view(provider)` blends to a weapon's eye transform over 0.25 s (S3.15 aims it). Tests: `test_scale_framing` (set sizes S to XL at three distances each, overhead, break distance), `test_climb_frame`, new cases in `test_lock_on_selector`, and integration tests `test_camera_scale` and `test_lock_points`. Capture scenario `scale`. Left for later: a camera that keeps a giant's raised arms in frame during a wind-up (the TD's telegraph-centre bias) needs the real boss data (S3.10).

**S3.15 Arena devices** · Opus (spec and core), Sonnet (device kinds: S3.15b-S3.15d) · **(v2, new)** · Needs: S3.8 · Core Done (5 Dec 2026); device kinds in S3.15b-d
- `ArenaDevice` node for `ArenaDeviceDef` (data built in 0.5): id, kind, states, current state, `hidden` (revealed by an action, a hit, a story flag or a found item), `known_to_boss`, interaction (hold time, interruptible, prompt), `requires` (other devices or items: combined devices), and effects on state change (start a phase, damage a part, open a path, change lighting, sequencer step).
- Kinds: switch, pull or hold (sword in stone), breakable (chains, pillars), cover (blocks lines of sight and attacks), combine slot (put a found part in), and mounted weapon (aim, fire, ammo, reload time, damage to lock points or parts; ballista, cannon or invented). Device hits set `HitResult.from_device`, so XL bosses react to them.
- Contest: the boss sees devices it knows about; ContestDevice goals and moves can interrupt the player's interaction; a device can also belong to the boss's own body or environment.
- Saves into the encounter snapshot.
- Tests: state machine, reveal rules, combine requirements, an interrupted hold, weapon hit on a lock point.
- Status: core Done (5 Dec 2026; built by the reviewer, Opus, reviewed in the next reviewer run). The device kinds are split into the Sonnet cards S3.15b-S3.15d below.
- As built (core): `ArenaDevices` (`src/combat/arena_devices.gd`, RefCounted, one per fight; `Encounter.devices`, built from the arena) and `DeviceIntent` (`src/combat/device_intent.gd`, shared between a brain and the devices, like `ClimbIntent`). The encounter's `device_states` dictionary is the one `ArenaDevices` fills, so brains, the DEVICE_STATE end condition and the snapshot see every change. State: `set_state()` fires the new state's effects once; a completed use moves to the next state in `states` (a SWITCH wraps round, every other kind stops at its last state and is then spent). Reveal: hidden devices cannot be used or offered until revealed by `notify_action(key)` (an ACTION device with no key answers any action), `notify_hit(id)`, `set_flag(key)`, `add_item(key)`, a REVEAL_DEVICE effect or `reveal()`; the encounter then calls `Fairness.reveal()` on every brain, including brains spawned later or after a restore. Requirements: `requires_devices` ("id:state", a bare id meaning its last state) and `requires_items` (collected with `add_item`, not used up); `missing_requirements()` lists what is missing. Use: a user registered with `Encounter.add_device_user(id, intent)` presses interact within reach (default 1.5 m, `set_position(id, at, reach)`; a device without a position cannot be reached) and the use starts; `hold_time` 0 completes at once, otherwise progress fills on the user's own scaled clock while interact is held. One user per device. A use ends when the user lets go, moves 0.5 m past reach, dies, is stunned or enters a cinematic; an interruptible device then loses its progress, one that is not pauses during a stun or cinematic and keeps its progress. This is the contest: the boss's ContestDevice move hits the user. BREAKABLE takes `damage()` (only once revealed) and goes to its last state at 0 HP; COVER is never used; MOUNTED_WEAPON is mounted (progress 1, no state change) until the user lets go. Effects: REVEAL_DEVICE and SET_FLAG are applied in `ArenaDevices`; the encounter applies START_PHASE (`BossBrain.request_phase` on the actor named by `target`, else the device owner's actors, else the main actors) and DAMAGE_PART (the part on the owner boss's actors, or on every boss with that part for an arena device), then emits `Encounter.device_effect` for every effect (OPEN_PATH, LIGHTING and SEQUENCE are for the presentation and story layers). `BossBrain.device_positions` is the devices' `positions` dictionary. Player: `PlayerBrain.device` writes interact presses and holds and reads back the device in reach and in use; a device in reach wins over a climb grab; while a device is in use the player stands still and starts no move, and `using_device_id` (so the `device` vulnerability tag) follows it. Snapshot: `EncounterSnapshot.device_extra` (reveals, breakable HP, kept progress, ammo, items, flags; older snapshots load without it); uses in progress end on restore, at the end of the fight and when a streamed arena swap starts. Tests: `test_arena_devices` (13: state machine, effects, reveal rules, combined requirements, a completed hold, interrupted holds both ways, reach and one user per device, breakable, mounted weapon, save and load through JSON, the encounter's effects, reveals and restore, the player brain at a device). Nothing visible yet (no scene node), so no capture scenario. The weapon hit on a lock point moves to S3.15d. Looked up: nothing engine-specific (RefCounted signals to bound methods, per AGENTS.md).
- Assumptions for review: items are not used up by a combine slot; letting go of interact ends a use (no toggle mode); a non-interruptible device keeps its progress when let go, an interruptible one loses it; bosses do not work devices themselves yet (a boss-owned device is worked by the player or by a sequence's `DeviceStateStep`, which S3.7b's stage turns into `Encounter.set_device_state()`).
- Review fix (5 Dec 2026, reviewer): a use ended outside `step()` (an arena swap, the end of the fight, a restore) left the user's `DeviceIntent.using` set, and while the encounter is in transit nothing steps the devices, so a player mounted on a weapon (or holding a device) when a traversal swap started stood frozen in the passage and could never reach the exit. `ArenaDevices` now clears the user's intent whenever a use ends, and `end_all_uses()` also clears `in_reach`. Test: `test_arena.test_a_traversal_lets_go_of_a_player_at_a_device` (fails on the code before the fix).

**S3.15b Devices in the scene** · Sonnet · **(new, split from S3.15)** · Needs: S3.15
- `ArenaDevice` node (`src/presentation/arena_device.gd`, `Node3D`) with an exported `device_id`, `reach` (1.5 m) and an optional prompt anchor. The presenter (or `EncounterNode`) finds every `ArenaDevice` in the arena scene after it loads (and again after a streamed swap) and calls `Encounter.devices.set_position(id, global_position, reach)`; it registers the player with `Encounter.add_device_user(player_id, player_brain.device)`.
- Look: placeholder meshes per kind (a lever, a sword in a stone, chains, a slot, a box for cover, a ballista frame), shown or hidden with the device's reveal, and a state change shown on the mesh (lever thrown, sword raised, chains gone). Listens to `Encounter.device_state_changed`, `device_revealed` and `device_effect` (OPEN_PATH hides or shows the node group named by `target`; LIGHTING toggles the light group named by `target`; SEQUENCE is passed on through `EventBus` for the story layer).
- HUD: `CombatHud`'s timed button prompt with the device's `display_name_key` caption while a device is in reach (`DeviceIntent.in_reach`), and the hold progress while one is in use (`DeviceIntent.progress`). New translation keys get English lines in `locale/en.po`.
- Hits on devices: hurt capsules on BREAKABLE devices and on devices revealed by HIT; a player hit that lands on one calls `ArenaDevices.notify_hit(id, damage)`.
- Tests: an integration test that loads a small arena with a lever and a sword, walks the player to the sword, holds interact until it moves, and checks the HUD prompt; a capture scenario `devices` (prompt in reach, hold half done, sword pulled, chains broken).
- Review notes (5 Dec 2026, from the S3.15 core review; none blocking): (1) `ArenaDevices.set_position()` only adds, so after a streamed swap the old arena's devices keep their positions and could still be offered in reach in the new arena: when the new arena's `ArenaDevice` nodes are registered, drop the positions of devices that are not in it (a small `clear_position(id)` or `clear_positions()` in `ArenaDevices`, with a test). (2) `test_arena.gd::test_streamer_loads_one_at_a_time_and_refuses_a_missing_scene` waits at most about 1 s of wall time (500 polls of 2 ms) for two threaded loads and failed once in this review run, right after a reimport; it passed in every other run. Give it a longer limit (say 5 s) when this step touches the streamer.

**S3.15c Cover** · Sonnet · **(new, split from S3.15)** · Needs: S3.15b
- COVER devices block lines of sight and attacks: a `StaticBody3D` on the collision layer the line-of-sight ray uses (so `Fairness` stops punishing behind it with no change), and hurt capsules that stop sweeps through them. A breakable cover (a pillar) is a COVER with `max_hp` that takes hits and, at 0 HP, goes to its last state and stops blocking (`ArenaDevices.damage` needs a small change: today only BREAKABLE takes damage).
- Tests: the boss cannot see the player behind cover; a sweep through cover does not hit the player; a breakable pillar stops blocking once broken.

**S3.15d Mounted weapons** · Sonnet · **(new, split from S3.15)** · Needs: S3.15b
- While the player is mounted (`DeviceIntent.using` on a MOUNTED_WEAPON): the stick aims within `max_yaw_deg` and `max_pitch_deg` from the weapon's rest facing, attack fires, interact lets go. Firing uses one of `ArenaDevices.ammo()` (`set_ammo`); after the last shot the weapon reloads for `reload_time` on the player's clock and refills. The camera uses `CameraRig.set_device_view()` with the weapon's eye transform while mounted.
- A shot is a projectile at `projectile_speed` (simulation side: a sweep along its path each step, slowed with `CombatClock.lock_scale` during a cinematic lock, S3.7 note 3). On a boss's hurt capsule it deals `part_damage` to that capsule's part (when it has one) and `hp_damage` to the boss, with `HitResult.from_device` set so XL bosses react. A lock point aimed at is the aim assist: within 3° the shot goes to it.
- Tests: aim limits, ammo and reload, a shot that hits a lock point's part (`from_device` set, part damaged), a shot slowed during a lock; a capture scenario `ballista`.

**S3.12 Gate M3** · Opus review, you test.

## Stage 4: Feel

**S4.1 Dread Director** · Opus
Tension model, profiles, channels, telegraph fairness mask and comfort scaling (TD §10.1). Reads each move's telegraph `strength` (D-33).

**S4.2 Audio director** · Sonnet
`AudioDirector` autoload with `post`, `set_param`, `set_param_on`, `set_state`, `stop`; `AudioEventDefinition` resource; native backend with pooled players, instance limits and cooldowns; `default_bus_layout.tres` (Master, Music, SFX, Voice, Dread, Ambience, UI). Tests for lookup, limits and parameter curves.

**S4.3 Synthesised placeholders** · Sonnet
Heartbeat, drone with random-walk pitch, Shepard-Risset riser, filtered-noise wind, whisper bursts, all through `AudioStreamGenerator`, parameters driven by the Dread Director.

**S4.4 Music layers** · Sonnet
Vertical layers with `AudioStreamSynchronized` and phase sections, with the fallback stem player noted in TD §10.2.

**S4.5 Retro look** · Sonnet
`psx_material.gdshader` (vertex snapping, affine textures, dithering, colour quantisation, distance fade) and render setup from settings. **(v2)** Optional emissive term on the boss material driven by moves whose telegraph has `glow` and by eyes and cores; off unless the move or boss asks for it.

**S4.6 Distortion stack and telegraph overlay** · Sonnet, Opus review
Full-screen canvas shader (chromatic aberration, warp, vignette pulse, desaturation, grain) fed by Dread Director channels; telegraph highlights drawn above it. **(v2)** Highlights only for moves with `glow`; the 20% distortion drop during wind-ups still applies to every move.

**S4.7 Flash limiter** · Sonnet
Caps flash rate and large luminance changes; photosensitivity mode lowers them further. Pure logic with tests.

**S4.8 Haptics** · Haiku
Rumble patterns per hit tier and the low-HP heartbeat; obeys `comfort/haptics`. **(v2)** Plus a grip rumble while climbing and a colossus footstep pattern by distance.

**S4.9 Captions** · Haiku
Caption queue for speech and non-speech sounds (direction and source), honouring the caption settings.

**S4.10 Settings menu** · Sonnet
Menus for audio, display, comfort, gameplay, captions and controls (remapping), built on `SettingsService`.

**S4.11 Gate M4** · Opus review, you test.

## Stage 5: Story framework

**S5.1 Run service** · Sonnet · Needs: S1.1
`RunService` autoload: start a run with a chosen length and seed, track defeated bosses and outcomes, save and resume (`run.json`), end the run.

**S5.2 World state and predicates** · Sonnet
`WorldState` (run, profile and derived facts) and `Predicate` with every kind listed in TD §11.2. Tests per kind. **(v2)** Includes devices found and used, so story scenes can hand the player a hidden part for a later fight.

**S5.3 Storylets and selection** · Opus
Salience, priority, repeat rules and effects.

**S5.4 Transition director** · Opus · Needs: S5.2, S5.3
Resolution + bridge + intro; template bridges from shared tags; next-boss candidates offered as choices.

**S5.5 Story steps** · Sonnet · Needs: S3.6
Sequencer steps: panel, line, choice, branch, set flag, presentation mode, music.

**S5.6 Comic presenter** · Sonnet · Needs: S5.5
Panel pages with reveal transitions, parallax, line-boil shader, live 3D panels, balloons with auto-fit, collectible hotspots.

**S5.7 First-person path scenes** · Sonnet · Needs: S5.5
`Path3D` camera with limited look, gaze dwell interactions and choices, hotspots.

**S5.8 Presentation modes** · Haiku
Flashback, dream, hallucination and delusion presets as resources applied by a step.

**S5.9 Codex** · Haiku
Persistent record of storylets, pairs, choices and endings in the profile save.

**S5.10 Placeholder run** · Sonnet · Needs: S5.1-S5.9, S3.10
30 placeholder boss stubs (the five bodies from S3.10 with different tags, colours, tiers and stats), template bridges, and a playable run of each length.

**S5.11 Gate M5** · Opus review, you test.

## Stage 6: Progression and menus

**S6.1 Hidden power** · Haiku · Needs: S1.1
Rank = bosses beaten; applies player multipliers at encounter start.

**S6.2 Achievement engine** · Sonnet (Opus writes the full criteria spec in the brief)
Definitions, criteria kinds (event count, threshold, sequence, no-event, pair seen, choice, collected, boss order, custom), scopes and the rule that k criteria unlock from playthrough k. **(v2)** Events include part broken (already posted as game event `part_broken`), device used, hidden device found, and colossus climbed.

**S6.3 Collectibles and sets** · Sonnet
Definitions, sets by tag query, set bonuses, placement slots used by arenas, panels and path scenes. **(v2)** A collectible can also be a device part (S3.15 combine slot).

**S6.4 Rewards** · Haiku
Points, stat modifiers, unlocks and healing upgrades.

**S6.5 Menus** · Sonnet
Title, run-length choice (13/17/23/29), pause screen with the power readout, game over and victory screens.

**S6.6 Platform achievements** · Haiku
Interface with a null backend and a mapping table for a future Steam backend.

**S6.7 Gate M6** · Opus review, you test.

## Stage 7: Tools and QA

**S7.1 Content validator cross-references** · Haiku
Every id reference resolves; roster at least 30; every boss pair reaches some bridge. **(v2)** Every device `requires` chain can be completed (unknown ids, states and cycles are already checked per arena); every climbable boss has connected climb zones reaching at least one weak point. Encounter boss ids already resolve (0.5).

**S7.2 Crossover matrix import** · Sonnet
CSV of boss pairs to bridge data, with a coverage report.

**S7.3 Playthrough planner** · Sonnet
Routes that cover unseen pairs; minimum runs per length.

**S7.4 Translation keys** · Haiku
Extract keys to a CSV ready for Godot's translation import.

## Stage 8: QA and handover

**S8.1 Full QA review** · Opus
Read every module against the design, run the static check, review test coverage, list known issues.

**S8.2 Handover plan** · Opus
Revise this plan into the handover pack for content work elsewhere: per-boss content cards (with scale tier, body type, devices and climb zones), story writing format, art and audio replacement steps, and which model takes each. The boss reference images (45, sent 4 Dec 2026) are re-shared at handover for per-boss design.

---

## Agent brief template (for Sonnet and Haiku steps)

```
You are building step <ID> of a Godot 4.7.2 GDScript project at <path>.
Read first: AGENTS.md, docs/plan/build_plan.md (your card), TD sections <list>, and these files: <list>.
Before writing code that relies on engine behaviour you are unsure of, search the Godot docs, godotengine GitHub issues and the Godot forum; check the answer is for Godot 4.7/4.8; cite the link in your report.
Write: <files>. Use exactly these signatures: <list>.
Behaviour: <rules from the card, expanded>.
Tests: <file> with test_* methods covering <list>.
Before finishing, run python3 tools/dev/static_check.py until it reports 0 errors, then GODOT=<path to Godot 4.7.2> tools/run_tests.sh until every test passes with no script errors.
Do not change files outside your list without saying why.
Report: files changed, any assumption you made, anything you could not do.
```
