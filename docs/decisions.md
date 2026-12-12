# Decision log

Each decision records what was decided, the evidence, the consequences and when to revisit it. IDs are stable; superseded decisions stay in the log with a note. "Provisional" means the decision was made without the matching Wave 2 research and should be checked when that research arrives.

Evidence codes: A1–A9, B1–B3 and C1–C18 are research results (see `docs/research/`); Q1–Q14 are your answers in the research plan.

## Engine and project

**D-01 Engine baseline.** Code targets the Godot 4.7.2 API and must also run on 4.8. No 4.8-only APIs (for example Trail3D and DrawableTexture) except behind `ClassDB.class_exists()` checks.
Evidence: A1 recommendation 1; 4.8 was at RC 1 (27 Nov 2026) on 4 Dec 2026. Consequence: tests run on 4.7.2 first. Revisit: when 4.8.0 or 4.8.1 is stable, run the suite on it and move the baseline.

**D-02 File rules for hand- and AI-written files.** Typed GDScript throughout. No bare string statements used as comments (a parser error in 4.8, C1). Typed overrides return explicit values (4.7 change, C1). Hand-written `.tscn` and `.tres` files carry no `uid=` header; the editor assigns UIDs on first open and the generated `.uid` sidecars are committed (A1). Deep copies use `Resource.duplicate_deep()` (4.5 change, C1). `inference_on_variant` is an error by default, so values read from Dictionaries or Variants get explicit types.

**D-03 Simulation model.** Combat logic runs at a fixed 60 Hz (`physics_ticks_per_second = 60`). All timelines are authored in seconds. Each actor has its own clock so hit-stop and slow motion freeze only the participants. Simulation emits events; animation, audio, camera and effects only listen.
Evidence: A3 §2 rule 1; A2 §3; B2 (keep the world running during hit-stop). Consequence: logic is testable headless and frame-rate independent.

## Combat

**D-04 Hit detection.** Attacks are analytic swept capsules between two sockets, tested against capsule hurtboxes attached to bones. Each tick is split into 2–8 sub-steps when the tip moves more than half the radius. Hit groups enforce max hits and a 0.12–0.18 s re-hit cooldown. Physics raycasts are used only for line-of-sight checks.
Evidence: A3 §2. Why analytic rather than physics queries: deterministic, cheap for one-on-one fights, testable without a physics scene.

**D-05 Defence set.** Deflect window 180 ms, decaying toward a 100 ms floor when tapped repeatedly within 400 ms without success. Dodge gives 220 ms of invulnerability, and the first 160 ms counts as a perfect dodge. After the invulnerability ends, attacks and deflects unlock 150 ms later and another dodge 233 ms later. Guard costs stamina, and chip damage is recoverable by hitting back. Boss posture is visible, pauses 6 s before decaying, and decays more slowly below 50% HP. Deflects never break the player's posture.
Evidence: A3 §4; B1 (a perfect dodge should pay out a resource).

**D-06 Input buffer.** One slot; a newer command overwrites the slot when its priority is equal or higher (Deflect 5 > Dodge/Jump 4 > Special 3 > Heavy/Heal 2 > Light 1). Lifetime 167 ms by default, 200 ms for attacks, 100 ms for deflect. Flushed on hitstun, guard break, stagger and perfect-dodge slow motion; while stunned, new inputs are accepted only in the final 150 ms. Dodge fires on press and is separate from sprint.
Evidence: A3 §3 and B2, reconciled (see the synthesis).

**D-07 Cancels.** The first 100 ms of a light attack's startup can be cancelled into deflect or dodge. Normal-to-special cancels require a hit or block.
Evidence: A3 §3.

**D-08 Special meter.** A4's staleness model. Cap 100 with an overcharge buffer to 130 that slowly decays. Base gain per category: light 5, heavy 8, dash 6, throw 7, tool 6.5. Freshness is max(0.10, 0.65^S). A hit adds 1.0 staleness, a block 0.5 and a whiff 0; every other category loses 0.5 at the same time. Staleness is capped at 4. After a 2 s grace it decays at 0.15/s. A just parry gives +14 and removes 1.5 staleness from every category. Taking an unblocked hit gives +3. Staleness ticks once per attack command, not per hitbox (resolves A4 risk 4). Feedback is spark colour by staleness tier plus 3–4 history pips.
Evidence: A4 §3–4; the A4 worked examples are unit tests.

**D-09 Specials.** Each side lands 2–3 per fight. Player openers take 18–22 frames to become active; boss openers wind up for 550–700 ms. Armour starts at frame 8 with 25% damage reduction, and a blocked opener leaves the attacker at −18 frames. On a clean hit a cinematic lock begins. Damage is 20–25% of the target's maximum HP, or 30% while the attacker is below 30% HP, split 20% at the confirm and 80% at the climax, with a lethality check on every hit. When the player is the victim, 1–2 timed brace prompts reduce damage by 25–30%; when the player is the attacker, one resonance prompt adds 10% posture damage. Both fighters are invulnerable from the confirm until 15–20 frames after the cinematic. If both openers enter armour within 4 frames of each other, a 1.0–1.2 s clash struggle starts and the loser gets 50% of the meter back. The first special per phase, or a lethal one, plays in full (2.5–4.0 s, up to 6 s for finishers); repeats in the same phase play a 1.8–2.5 s snap cut. Giant, airborne or wall-pinned targets skip the camera takeover and take an in-arena burst. Specials escalate visually by phase.
Evidence: A4 §1–7; answers Q7 (timed input).

**D-10 Scaling for any boss order (superseded 4 Dec 2026: difficulty now follows the boss's position N in the run, not run progress; see docs/plan/build_plan.md).** Progress is p = N ÷ (L − 1), where N is the number of bosses defeated this run and L the run length. Boss HP scales by 1 + 0.70p, damage by 1 + 0.42p and posture by 1 + 0.35p. Moveset tier is floor(4p), clamped to 0–3. `override_fixed_tier` pins set-piece bosses. This generalises A3's 8-boss formula, so the last boss of a 13-boss run and of a 29-boss run face the same multipliers.
Evidence: A3 §8 plus Q14. Revisit after A9.
Revised rule (in force): N is the number of bosses already beaten in this run. Boss HP × (1 + 0.06N), damage × (1 + 0.035N), posture × (1 + 0.03N); moveset tier rises at N = 4, 9 and 17. The player's hidden power rises with the same N: damage × (1 + 0.045N), max HP × (1 + 0.03N), and carries most of the balance. The 17th boss is harder than the 13th in any run; a 13-boss run tops out at tier 2. `override_fixed_tier` still pins set-piece bosses. Built as `ScalingConfig` and `RunScaling` (S1.1). Revisit after A9.

**D-16 Hit feel.** Hit-stop is 50 ms for light hits, 100 ms for heavy, 183 ms for finishers, 50–83 ms of block-stop on deflect, 83–117 ms when the player is hit and 0–17 ms on multi-hit ticks. Both attacker and victim freeze while the world keeps moving. Reaction tiers: light (lean), heavy (stagger), critical (fall). Hard-stun shrinks 30% per consecutive hit within 500 ms, except for criticals. Knockback scales with target size. Impact sounds vary pitch by ±5–10% with intensity, and rumble starts within 25–75 ms of the sound.
Evidence: A3 §2; B2.

## Animation

**D-11 Transitions.** Dead blending runs as a GDScript `SkeletonModifier3D`, the first child under `Skeleton3D`. Half-lives are per bone and clamped between a minimum and a maximum. Every combat transition is a 0 s hard cut; cross-fades are used only inside locomotion blend spaces; no motion matching.
Evidence: A2 §1–2. Deviation: GDScript rather than C++, because bone counts are small and a solo developer has no native toolchain. The node's interface allows a C++ replacement.

**D-12 Combat windows are data.** Active, invulnerable, armour, cancel and warp windows live in `ActionDefinition` data and are sampled on the move's own clock. Every flag is cleared on exit. Animation method tracks are used only for cosmetic cues, and each cue checks the current action id before firing.
Evidence: A2 §3 (end-notifies stop firing under dead blending).

**D-13 Movement.** Neutral movement is capsule-driven. Attacks, lunges and grabs use authored root motion. Motion warping is a GDScript controller with a maximum distance, a switch-off angle, floor-projected targets and collision-swept movement.
Evidence: A2 §4.

**D-14 Uncanny motion.** Deliberately wrong motion (step-hold, tremor, breath drift, pose snap) comes from custom `SkeletonModifier3D` layers after IK. Their influence drops to 0 before anticipation frames and is limited to non-weapon bones during wind-ups.
Evidence: A2 §7.

## Bosses and camera

**D-15 Camera and lock-on.** Lock-on targets are sockets (ankles, torso, head) scored 0.6 × distance + 0.4 × screen angle, with line of sight required. Pitch is clamped between −15° and +35°. Near giants the boom pulls back 0.8–2.5 m and the FOV widens by 8–14°. A 0.35 m whisker probe handles walls, and shake from boss attacks is capped at 25%. Shake uses the trauma model (max angles 3 / 3 / 2°, decay 0.9/s, exponent 2). Breaking lock is smoothed.
Evidence: A3 §5; B2.

**D-17 Boss AI.** A hierarchical state machine handles phases and states, a goal stack handles tactics and a utility scorer picks moves, using A3's move-pool fields (distance band, angle arc, weight, cooldown, max consecutive, tier gate). OnIf branches fire at combo-cancel markers. Static wind-up holds are capped at 900 ms unless the charge visibly escalates, with at least 120–180 ms of visible forward swing. Enrage at ≤ 25% HP or on timers adds 15–20% cadence. Fairness gates: line of sight, a 140° vision cone, a 220–300 ms delay before punishing heals or casts, and a punish probability that starts at 30% and rises 25% per repeat. Written in plain GDScript, with no LimboAI dependency (LimboAI 1.8.1 stays an option, C2).
Evidence: A3 §1, §6.

**D-18 Second phases in new places.** `ArenaSwapSpec` supports in-place swaps (architecture and sky change with no loading) and streamed swaps (preload at 65% HP, then a 4–6 s cutscene or a 10–15 s traversal with collectible slots). An `EncounterSnapshot` carries state across, and phase 2 is checkpointed by default.
Evidence: A3 §7.

**D-26 Boss vitals display.** Options are a bar, diegetic cues or hidden. The default is a bar for readability; posture is always shown.
Evidence: A3 (visible posture); B1 (hidden health bars build pressure).

## Bosses at every scale (boss references, 4 Dec 2026)

**D-29 Scale tiers.** Every boss has `scale_tier`, measured in player heights (player 1.8 m): S duelist 1.3–1.5×, M 2–4×, L giant 5–12×, XL colossal 15× and up (Dragon God, God of War titans, Phalanx). The tier picks defaults for camera framing, lock-on, arena size, shadow and fog distance, hit-stop feel and reaction strength. 1.3× is the smallest boss. Built: `BossDefinition.scale_tier`, `height` (validated against the band), `tier_for_height()`.
Evidence: the 45 boss reference images.

**D-30 Climbable colossi.** XL bosses can be climbed unless `climbable = false`; an opted-out colossus is fought from the ground when its parts come within reach. Colossus motion is mostly pre-recorded (as with Cronos in God of War III): scripted motion tracks with marked windows (vulnerable, shake-off, attack, device in reach) instead of the full boss brain, and a boss can switch between the two. Climbing works on moving bodies. Built: `ClimbZoneDef`, `MotionTrackDef`, `MotionWindowDef`; climb zones resolve on the animated bone (`SkeletonSockets.zone_transform`). Climbing itself is S3.13.

**D-31 Arena devices.** Arenas and bosses can own interactive objects: switches, things to pull or break (a sword in stone, chains), hidden things to discover, parts to combine, and mounted weapons (ballista, cannon, or invented ones). Devices are state machines, can trigger phases, and a boss can contest them (a demon lord trying to stop the hero pulling the sword). The boss may or may not know about a hidden device. Built: `ArenaDefinition`, `ArenaDeviceDef`, `DeviceEffectDef`, `MountedWeaponDef` with validation (requirement chains, cycles). Behaviour is S3.15.

**D-32 Several enemies per fight.** An encounter can hold several boss actors (a trio, a summoner and its creature, a captive above a crowd). End conditions and phase changes can depend on which actors are down; an attack-token limit caps how many attack at once. A group fight must state its end condition. Built: `EncounterDefinition`, `EncounterActorDef`; the HUD stacks up to three bars or shares one. Encounter flow (S3.8) is built: `Encounter`, `AttackTokens`, `EncounterTrigger`.

**D-33 Telegraph readability.** Wind-ups need not be obvious every time, and glow is optional per move (`TelegraphCue.glow`, off by default). `TelegraphCue.strength` (0–1) says how readable a wind-up is meant to be: below 1 the uncanny layers fade out less before the hit. Fairness stays with the timing rules (D-17 and the A6 telegraph rule), never with visibility on every attack.

**D-34 Body types.** Placeholders and rigs cover humanoid biped, long-limbed crawler (walls and ceilings included), giant, floating robed (no legs), many-armed (extra arms as separate parts) and colossus (with legs, or a serpent spine). Built: `MannequinFactory` for every type, crawling (`SurfaceCrawler`), the serpent chain, and arm groups.

**D-35 Arms and parts (implementation rules, 4 Dec 2026).** Each extra arm pair of a many-armed boss is two arm groups with their own `ActionExecutor`, animation player and driver; the standard pair carries the weapon and moves with the body. Arm actions cost no stamina or meter, stop with the body on stun, posture break and death, and land hits through the same detector and resolver (`HitResult.arm_group`). A breakable part (`BodyPartDef`) has its own HP; hits on its capsules fill its pool, main HP takes `main_damage_share` until it breaks and the whole hit afterwards; a break fires once (`part_broken` on `EventBus`) and may switch off the part's capsules and lock points. XL bosses react only to part breaks and device hits ("data-marked" hits); smaller tiers flinch less as they grow (S 1.0, M 0.8, L 0.45, XL 0.25).

**D-36 Leaving a mounted weapon (6 Dec 2026, builder; for review).** A mounted weapon is left by pressing interact again, not by releasing it; every other held use still ends on release. Reason: the player aims with the sticks (WASD) while mounted, and interact sits on D-pad up (E on keys), which cannot comfortably be held while aiming. Revisit: at M3.

**D-37 Placeholder content is committed (6 Dec 2026, builder; for review).** The code-built bosses and encounters of S3.10 are exported by `tools/headless/export_placeholders.gd` to `content/placeholder/` and committed, together with the arena scenes they name (`scenes/arenas/placeholder_*.tscn`), so the content validator checks real boss data and real scene paths on a clean checkout. The code in `src/placeholder/` stays the source: rerun the export after changing it. `test_placeholder_bosses` fails when a committed arena scene differs from `PlaceholderArenas`; the `.tres` files are not compared. Scene paths are checked by `ContentChecks` in the validator, not by `validate()`. Revisit: when real bosses and arenas replace these.

**D-38 Balance simulator: real fights, a scripted bot (6 Dec 2026, builder; for review).** The balance simulator plays whole fights in `CombatSimulation` with `Encounter` and `SpecialRunner`, not an abstract Monte Carlo model, so its numbers move with the real move data. The player is a `PlayerBot` driving the real `PlayerBrain` through `PlayerIntent`; its rolls use `DeterministicRng`, so a seed repeats a fight. The bot's behaviour list (prompts, target, defence, heal, special, attack; what it skips) is written in the header of `tools/headless/player_bot.gd`, because the brief did not have one; its numbers are provisional. The player's power follows the boss index (D-10) like the boss's. The bot never climbs or uses devices, so climbable bosses are reported `partial`. It runs as a scene (`tools/headless/balance_sim.tscn`, started by `tools/balance_sim.sh`), because a `-s` script compiles before the autoloads exist. Revisit: when Opus writes the real behaviour list, and when S3.F3 makes the bosses fight as designed.

**D-39 Idle tracks live in the boss brain, with track armour (6 Dec 2026, reviewer; for review).** A boss that walks a motion track between its moves (the colossus) names it in `BossDefinition.idle_track`, and `BossBrain` starts and resumes it (where it stopped) whenever the boss is free, rather than the scene doing it as `ClimbDemo` does, so headless fights, the balance simulator and the scene behave the same. A track's `armor_windows` (in track time) put armour on the body while it plays: hits still hurt, but a stab does not stagger a colossus off its walk (S3.13b found that any hitstun ends a track). Track armour must stay below the special opener's poise, because an ARMORED hit never confirms a special; it ends with the track. Root paths stay in arena space. Revisit: if a boss needs to mix its move pool with an idle walk (today the walk wins whenever the boss is free).

**D-40 A crawling boss clings in the simulation; the scene owns the crawl (6 Dec 2026, reviewer; for review).** A long-limbed boss with `BossDefinition.crawl_path` is crawled by a `SurfaceCrawlerDriver` that `EncounterPresenter` runs (the driver and the ray-casts are scene work). The simulation only sees `SimFighter.clinging`, which the presenter sets while the driver places the body: the simulation neither moves nor turns it, and `BossBrain` picks only `vs_overhead` moves, only from a ceiling, with no walking. The brain lets go through data: an action whose `effect_id` is `BossDefinition.EFFECT_LET_GO` (D-28), timed so the fall ends as the first active window starts; the presenter turns it into `request_drop()` and holds the crawler still while a move runs. Headless fights (the balance simulator) have no crawl, so their crawler fights on the floor. Revisit: when a crawler should climb back up during a fight, or crawl in an arena whose ceiling height differs from the one its `effect_time` was timed for.

**D-41 Bot playtests run the scene, with a log that only watches (7 Dec 2026, builder; for review).** The S3.16 bot fights through the game's own `EncounterPresenter`, `SpecialDirector` and HUD, not through a second copy of the fight, so what the sheets show is what a player would see. The bot (S3.11) is driven by `BotFightDriver` before the combat step; `FightLog` reads the simulation, the encounter and the special runner after it and never changes them, so the same log works in headless fights. Rule breaks (D-17) are counted from what played and reported in `tests/output/fights/<boss_id>.json`; they do not fail a run, because the reviewer judges them with the sheets. Fight scenarios run with `--fixed-fps 60` in their own launch and switch rendering off between frames, which keeps game time independent of render speed and a 60 s fight to about 15 s. Revisit: when the bot climbs and uses devices (the colossus is still only half played), and when a fight needs a different camera than the game camera and one wide camera.

**D-42 The retro material is opaque, and the look is a setting (11 Dec 2026, builder; for review).** `psx_material.gdshader` never writes `ALPHA`: a transparent material is sorted per object and writes no depth, which hides figures behind large floors. Affine mapping uses the varying identity (`uv * w` and `w`), not `POSITION / w`, so depth stays right. `display/retro_look` turns the whole look off (full resolution, no snapping, dither or quantisation) and `display/vertex_snap` scales the snapping alone, since the wobble can cause discomfort. Parameters are pushed by callers (`RenderSettings.psx_params()`), because the settings service is a lower layer and does not call presentation code. Glow is cosmetic (D-12), driven by `TelegraphCue.glow` and capped by `comfort/flash_reduction`.

**D-43 Music sections are stems that run side by side (11 Dec 2026, builder; for review).** Each section of a track is one `AudioStreamSynchronized` (its stems are the layers) on its own player; every section of a track is started in the same frame, has the same length and keeps playing, and a change of section is a crossfade on a bar line at the clock of `MusicConductor`, with no seeking. This is the "fallback stem player" of TD §10.2 used from the start, instead of `AudioStreamInteractive`, which has no signal at a clip's end (A1) and has ambiguous "any clip" transition priority in open reports. Cost: silent sections still decode, and all stems of all sections must be exactly `loop_bars` bars long (the track's `validate()` checks the length when the stream knows it). The bar clock is a real-time stopwatch because `AudioStreamPlayer.get_playback_position` can lag (forum report, web exports). Music is driven only through the `AudioDirector` (`music_intensity`, `music_section`), so the Dread Director and the encounter code never touch the players. Revisit at M4 if the clock and the loop drift apart on a real audio driver.

**D-44 Dread Director channels split by owner (11 Dec 2026, reviewer building S4.1).** The director's tension T (0–1) feeds every channel through the boss's `DreadProfile` (gain and optional curve per channel). Comfort scales and the telegraph mask are applied once, by whoever draws the channel: image channels go out raw and `DistortionMixer` applies `comfort/*` and the 20 % warp and ghosting drop; the director itself applies comfort to camera (`fov_effects`, roll drift by `camera_shake`), animation (`uncanny_motion`) and UI glitch (`distortion`), and masks whispers to silence, UI glitch to 20 % and uncanny motion toward 20 % by the telegraph's `strength` (D-33) while a telegraph is open. Audio channels have no comfort scale; the `audio/dread` bus volume is the player's control. The director runs on real seconds and is a node a fight scene adds, not an autoload.

## Presentation, feel and story

**D-19 One sequencer.** One await-based `Sequencer` runs cutscenes and specials. A `CinematicLock` arbitrates between them, specials use transforms relative to a combat anchor, and aborts are idempotent.
Evidence: A1 recommendation 4; A4 §6.

**D-21 Audio (provisional).** A backend-agnostic `AudioDirector` (events, parameters, states) with a native Godot backend now. Wwise is the preferred upgrade when per-sound DSP, occlusion or HRTF is needed (A1); the Indie tier is free under a $250K production budget with unlimited assets once registered. FMOD is the alternative. Revisit after A5 and C4.

**D-22 Post-processing (provisional).** Distortion is a canvas-item screen-shader stack: it is portable and works on the Compatibility renderer. CompositorEffect can come later if needed (A1 notes stencil friction). Telegraph cues are drawn above the distortion layer, and a flash limiter guards photosensitive players. Revisit after A6 and C17.

**D-20 Progression (provisional).** A hidden power rises uniformly per boss defeated, following run progress. Personal boosts come from achievements, collectibles and sets. Achievements with k criteria unlock on playthrough k. Everything is data-driven. Revisit after A9.

**D-24 Run structure (revised 4 Dec 2026).** Original rule, superseded: run length depended on the playthrough (13, 17, 23, then 29). Rule in force: 13, 17, 23 and 29 are run lengths the player picks at the start of a run, like a difficulty setting (`RunConfig.lengths`, default 13). Each boss appears at most once per run and story choices pick the next one. The roster needs at least 30 bosses (`RunConfig.minimum_roster()`); 32 or more keeps a real choice at the last bosses of a 29-boss run.

**D-27 One combat step for scenes and tests.** Combat runs in `CombatSimulation`, a plain object that steps fighters in registration order: brains think, clocks and actions advance, fighters turn and move, then hits resolve. Scene nodes are adapters (`CombatWorld` drives it from `_physics_process`; `CombatActor` moves its body through a callback). Player input, scripted dummies and boss AI share one `FighterBrain` interface.
Evidence: D-03 (deterministic fixed step); A3 §2 (hit detection after movement). Consequence: whole fights are testable headless and reproducible.

**D-28 Gameplay effects at action times are data.** An action's `effect_time` and `effect_id` fire once (for example the heal in the heal action); `fx_cues` stay cosmetic (D-12).

**D-45 Telegraphs follow the action's own clock (11 Dec 2026, S4.F1).** The presentation layer finds telegraphs itself: `TelegraphTracker` reads each boss fighter's `ActionExecutor` (action time, `run_serial`) and the action's `TelegraphCue`, so per-actor hit-stop and slow motion stretch the telegraph exactly as they stretch the swing. `EventBus.telegraph_started` carries `tracked: true` and `EventBus.telegraph_ended(actor_id)` closes it at the first active frame or when the move ends early; listeners keep a long fallback timer (`DreadDirector.TRACKED_TELEGRAPH_MAX`, 5 s) only in case a close never comes. The overlay ring's progress is set from the same action time. The simulation does not emit these events: it stays free of presentation concerns, and the tracker sees every action whichever brain started it.
Evidence: S4.6 and S4.1 reviews (a slowed boss clock closed the ring and the mask before the hit). Consequence: whoever stages a fight adds a `FightFeel` (or its own tracker) for the fairness mask to work.

## Process

**D-23 Testing and validation.** An in-repo headless test runner with no add-on dependencies. Every change is checked by the GDScript parser (gdtoolkit) and by a script that compares every engine call with the 4.7.2 class reference. The suite runs with `tools/run_tests.sh` (or `.ps1`). Update 4 Dec 2026: the official Godot 4.7.2 Linux build runs headless in the Claude workspace, so builders run the suite before handing work back; the static check stays as the fast first pass.

**D-25 Placeholder-first content.** Code-generated mannequin rigs, procedural animations and synthesised sounds let every system run before any art or audio exists. Real assets replace them through the same data slots.
