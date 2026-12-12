# Technical design

Version 2, 4 December 2026 (adds scale tiers, climbable colossi, arena devices, several enemies per fight and new body types from the boss references, D-29 to D-35). This document describes every system in the game's core, including the parts not built yet. Each section ends with a status line: **Built** (code and tests exist), **Partial** (some code exists), or **Planned** (designed here, not yet coded). The build order and progress live in `docs/plan/build_plan.md`; the reasons behind each choice live in `docs/decisions.md` (D-xx references below).

## 1. What the core provides

The codebase is a playable framework. Content plugs into data slots:

- **Bosses** are data: a `BossDefinition` lists phases, move pools, specials, lock-on sockets, arena and dread profile. Placeholder bosses built from code-generated rigs let every system run before art exists (D-25).
- **Moves** are data: every attack, dodge, deflect, heal and special is an `ActionDefinition` whose windows (active, cancel, armour, invulnerable, defence, rotation, warp) drive the simulation (D-12).
- **Stories** are data: storylets, transition parts, choices and sequences assemble each boss-to-boss transition at runtime.
- **Progression** is data: achievements, collectibles, sets and rewards are definitions read by a rules engine.

The code is layered. Lower layers never call upper layers; upper layers listen to events.

1. **Foundation**: services (events, time, logging, settings, saves), data schemas, deterministic randomness, test runner.
2. **Simulation**: combat logic, boss AI, encounters, runs. Pure logic, fixed 60 Hz, testable headless (D-03).
3. **Presentation**: animation, camera, audio, rendering, haptics. Reads simulation state and events; never decides gameplay.
4. **Story**: run structure, narrative selection, sequencer, comic panels, first-person scenes.
5. **Meta**: hidden power, achievements, collectibles, platform mapping.

## 2. Conventions

- **Engine**: Godot 4.7.2 API, forward-compatible with 4.8 (D-01). GDScript, statically typed (D-02).
- **Folders**: `src/<system>/` for code, `src/data/<area>/` for Resource schemas, `content/` for `.tres` data, `scenes/` for scenes, `tests/unit/` for tests, `tools/` for headless tools, `docs/` for documentation.
- **Naming**: files `snake_case.gd`; classes `PascalCase` via `class_name`; autoload scripts have no `class_name` (a class name would clash with the autoload). Signals in past tense (`hit_resolved`). Constants `UPPER_SNAKE`.
- **Logic vs nodes**: simulation logic lives in `RefCounted` classes that take their dependencies as arguments, so tests can build them without a scene tree. Thin `Node` wrappers connect them to the scene.
- **Time**: everything authored in seconds; the simulation tick is 1/60 s.
- **Data**: Resources with `@export` fields; every schema has `validate() -> PackedStringArray` returning human-readable errors.
- **Text**: player-facing strings are translation keys (`tr()`), never literals in code.
- **Files written outside the editor**: no `uid=` headers; no bare-string comments; explicit types on anything read from a Dictionary (`inference_on_variant` is an error by default).

## 3. Foundation

### 3.1 Services (autoloads)

| Autoload | Responsibility | Status |
| --- | --- | --- |
| `GameLog` | Levelled logging with channels; mirrors warnings and errors to `push_warning` / `push_error` | Built |
| `EventBus` | Typed signals for cross-system events plus a generic `game_event(name, data)` used by the achievement engine and telemetry | Built |
| `TimeService` | Global time-scale requests with priorities (pause, slow motion, cinematic dilation) so systems never fight over `Engine.time_scale` | Built |
| `InputSetup` | Registers input actions and default bindings at startup (keyboard, mouse, gamepad) and applies saved remaps | Built |
| `SettingsService` | Loads, saves and exposes settings, including comfort and accessibility values | Built |
| `SaveService` | Profile and run saves: JSON, versioned, migrated, written atomically | Built |
| `RunService` | Owns the current run: playthrough index, run length, defeated bosses, seed (a thin wrapper over `RunSession`) | Built (S5.1) |
| `AudioDirector` | Audio events, parameters and states over a swappable backend | Built (S4.2); synthesised placeholders built (S4.3, in review) |
| `DreadDirector` | Tension model that drives sound, image, camera, UI and animation distortion | Planned (P4) |
| `ProgressionService` | Hidden power, achievements, collectibles, rewards | Planned (P6) |

### 3.2 Time model

- The fixed tick is `_physics_process` at 60 Hz (`physics/common/physics_ticks_per_second = 60`).
- Each combat actor owns a `CombatClock`. `advance(real_dt)` returns the scaled delta after applying, in order: freeze (hit-stop), slow (perfect-dodge slow motion) and base scale (cinematic dilation for bystanders). A freeze shorter than a tick consumes only part of it, so hit-stop lengths are exact regardless of frame rate.
- `TimeService` handles global slow motion and dilation: each request has an id, priority, scale and optional duration (real time); the highest priority wins, ties go to the latest. Menus pause with `SceneTree.paused`, not through time scale.
- Hit-stop never touches `Engine.time_scale`; the world, particles and camera keep moving (B2).

Status: **Built** (`CombatClock`, `TimeService`).

### 3.3 Event catalogue

Signals on `EventBus`, grouped by layer. Payloads are typed objects (`HitResult`) or small Dictionaries with documented keys.

- Combat: `action_started(actor_id, action_id)`, `action_ended(actor_id, action_id, reason)`, `hit_resolved(result: HitResult)`, `posture_broken(actor_id)`, `special_confirmed(attacker_id, special_id)`, `special_finished(attacker_id, special_id, reason)`, `actor_died(actor_id)`, `telegraph_started(actor_id, cue: Dictionary)`, `part_broken(actor_id, part_id)` (version 2).
- Encounter: `encounter_started(boss_id)`, `boss_phase_changed(boss_id, phase_index)`, `encounter_ended(boss_id, outcome)`.
- Run: `run_started(playthrough, length)`, `boss_defeated(boss_id, order_index)`, `run_ended(outcome)`.
- Story: `transition_started(from_id, to_id)`, `storylet_played(storylet_id)`, `choice_made(choice_id, option_id)`.
- Meta: `achievement_unlocked(id)`, `collectible_found(id)`, `power_changed(rank)`.
- Feel: `dread_changed(params: Dictionary)`.
- Generic: `game_event(name: StringName, data: Dictionary)`. Every system also posts a `game_event` for anything an achievement might count.

Status: **Built** (signals declared; emitters arrive with each system).

### 3.4 Deterministic randomness

`DeterministicRng` wraps `RandomNumberGenerator` with an explicit seed. The run seed derives encounter seeds from `[run_seed, encounter_id, attempt]` (`Encounter.derive_seed`; each actor then derives its own from its `actor_key`, since a trio repeats boss ids), so a replayed attempt makes the same AI choices given the same inputs, which keeps bugs reproducible. Presentation-only randomness (particles, sound variation) uses a separate stream so it never shifts gameplay rolls.

Status: **Built**.

### 3.5 Saves and settings

- Files: `user://settings.json`, `user://profile.json` (persistent: codex, achievements, collectibles, playthrough count), `user://run.json` (resume state).
- Every file stores `schema_version`. `SaveMigrations` holds one function per version step; loading runs every step from the file's version up to the current one.
- Writes go to `<file>.tmp` and are renamed over the target, so a crash mid-write never corrupts a save.
- The logic lives in `SaveStore` (path injected, testable); `SaveService` wraps it.

Status: **Built** (store, migrations, service). The run-resume contents are built (S5.1): `RunPlan.to_dict()` in the `run` slot. A read reports `missing` only when neither the file nor its backup exists, and neither `RunSession` nor `Codex` writes over a profile that cannot be read (D-52, S5.F1).

## 4. Combat simulation

### 4.1 Actions

Every move is an `ActionDefinition` (A3's `AttackDefinition`, generalised to dodges, deflects, heals and specials).

| Field | Type | Meaning |
| --- | --- | --- |
| `action_id` | StringName | Unique id; also the animation clip name unless `animation` is set |
| `animation` | StringName | Clip to play (optional) |
| `category` | enum | Meter category: LIGHT, HEAVY, DASH, THROW, TOOL, SPECIAL, DEFENSIVE, UTILITY |
| `tags` | PackedStringArray | What this action is, for cancel rules (`light`, `heavy`, `dodge`, `deflect`, `special`, `heal`) |
| `total_duration` | float s | Full length before recovery extensions |
| `whiff_recovery_add` | float s | Extra recovery when the action had active windows but hit nothing |
| `block_recovery_add` | float s | Extra recovery when the action was blocked (A4: openers end at −18 frames on block) |
| `active_windows` | `ActiveWindow[]` | When hit volumes are live; each has a `hit_group` |
| `cancel_windows` | `CancelWindow[]` | When the action may be cancelled into actions with given tags; `hit_confirm_only` |
| `armor_windows` | `ArmorWindow[]` | Hyper-armour or guard points with poise bonus and damage reduction |
| `invuln_windows` | `InvulnWindow[]` | Full, lower-body or grab invulnerability; `perfect_until` marks a perfect sub-window |
| `defense_windows` | `DefenseWindow[]` | Deflect or guard windows (lengths can be scaled at runtime, see 4.7) |
| `rotation_tracks` | `RotationTrack[]` | Turn-rate caps in degrees per second |
| `warp_windows` | `WarpWindow[]` | Motion-warping windows with max distance and switch-off angle |
| `fx_cues` | `FxCue[]` | Cosmetic cues (sound, VFX) fired when the clock crosses their time |
| `sweeps` | `SweptVolume[]` | Hit volumes, by hit group |
| `payload` | `HitPayload` | Damage, posture, guard cost, height, deflectable, guardable, chip ratio, hit tier, knockback |
| `freeze` | `FreezeConfig` | Hit-stop, block-stop, hitstun, multi-hit decay |
| `telegraph` | `TelegraphCue` | Danger tier, lead time, distortion bypass, audio tell |
| `stamina_cost`, `meter_cost` | float | Resource costs on start |
| `root_motion` | bool | Use the clip's root motion for displacement |
| `branch_markers` | PackedFloat32Array | Times where boss OnIf branches are evaluated |
| `special_id` | StringName | Set on special openers |

`validate()` checks ordering (windows inside the duration, no negative lengths), that every active window has a matching sweep, and that hit-confirm cancels only exist on actions with active windows.

Status: **Built**.

### 4.2 Action executor

`ActionExecutor` plays one `ActionDefinition` on the owner's scaled clock:

1. `start(def)` resets the clock, the hit flags and the per-instance `HitHistory`, then emits `started`.
2. `tick(dt)` advances time, fires `FxCue`s whose time was crossed, and recomputes the live state from the windows: open hit groups, armour, invulnerability layers, defence windows, rotation cap, warp window and phase (STARTUP, ACTIVE, RECOVERY). Nothing persists between ticks, so every flag clears the moment its window ends (D-12).
3. The action ends at `total_duration` plus `whiff_recovery_add` (if it had active windows and never hit) or `block_recovery_add` (if blocked).
4. `can_cancel_into(tags, hit_confirmed)` answers whether any open cancel window accepts one of the given tags.
5. `stop(reason)` ends the action immediately (cancelled, interrupted, hit, cinematic); `ended` reports the reason.

Status: **Built**.

### 4.3 Hit volumes and sockets

A `SweptVolume` is a capsule between two points with a radius, a hit group, `max_hits`, `rehit_cooldown` and `check_line_of_sight`. Its points come from one of two sources:

- **Sockets mode**: two named sockets resolved by a `SocketProvider` (bone attachments or marker nodes on the rig). Used once real animations exist.
- **Procedural mode**: a parametric path in the actor's local space over the active window, used by placeholder bosses and tests:
  - `ARC` horizontal swing: angle from `start_angle` to `end_angle` around the actor at `radius_from_root`, at `height`; the capsule spans `inner_radius` to `radius_from_root`.
  - `THRUST` linear stab from `start_offset` to `end_offset`.
  - `SLAM` vertical arc in front of the actor ending at the floor.
  - `SHOCKWAVE` a ring whose radius grows from `inner_radius` to `radius_from_root`; tested as a sphere-shell overlap.

Sweeps are evaluated with progress u = (t − window.start) / (window.end − window.start), eased by `ease_curve`.

Status: **Built** (procedural evaluator, socket interface and the `SkeletonSockets` provider that `CombatActor` wires when `skeleton_path` is set). Since 0.5 `SkeletonSockets` copies the final pose in `skeleton_updated`, because Godot restores the unmodified pose after modifiers run; sockets and capsules therefore follow IK, the serpent chain and the reaction layer.

### 4.4 Hurtboxes

A `HurtCapsule` has a region id (head, torso, arm_l, tail…), local endpoints relative to a bone or the root, a radius, multipliers for damage, posture and hit-stop (Monster Hunter-style hit zones, A3), and a height class (UPPER or LOWER) for lower-body invulnerability. Players have two capsules (upper and lower) so hops clear sweeps. Giant bosses use 4–10 capsules so swings under an elevated torso still land on limbs.

Breakable parts (D-34, D-35): a capsule with `part_id` belongs to a `BodyPartDef` (an arm, a chain, a plate) with its own HP in the combatant's `PartPools`. `DamageResolver` fills the part's pool with the clean hit and passes `main_damage_share` of it to main HP until the part breaks, then all of it. A break is reported once (`HitResult.part_broken`, `EventBus.part_broken`, game event `part_broken`); `disable_capsules_on_break` removes the part's capsules from the hurt target.

Status: **Built** (data, maths, bone-attached capsules through `SimFighter.hurt_provider` and `SkeletonSockets.world_capsules`, and part pools).

### 4.5 Hit detection

For each open hit group, every tick:

1. Get the attack capsule at the previous and current tick.
2. Sub-step count n = clamp(ceil(max endpoint displacement ÷ (radius × 0.5)), 1, 8) (A3 used 2–4; the cap of 8 covers the fastest lunges).
3. For k = 1…n interpolate both endpoints to k/n and test against every hurt capsule of every target: overlap when the segment-to-segment distance ≤ r_attack + r_hurt.
4. The first overlapping region per target wins (regions sorted by priority).
5. `HitHistory` rejects the contact if the group already hit that target `max_hits` times, or within `rehit_cooldown`.
6. If `check_line_of_sight`, a physics raycast from the attacker's root to the contact point must not hit world geometry (injected as a callable so tests can stub it).

Status: **Built** (steps 1–5 and the LOS hook).

### 4.6 Damage resolution

`DamageResolver.resolve(attacker, defender, payload, contact, context) -> HitResult` checks in this order:

| Order | Check | Outcome | Effects |
| --- | --- | --- | --- |
| 1 | Defender invulnerable to this height or grab | EVADED or PERFECT_EVADE (within the perfect sub-window) | Perfect evade: meter bonus, slow motion, buffer flush |
| 2 | Defender has an open deflect window and the payload is deflectable | DEFLECTED | No HP damage. Attacker posture += posture × 1.5. Defender posture += posture × 0.25 (never breaks). Defender meter: just-parry +14 and cleanse. Block-stop on both |
| 3 | Defender is guarding and the payload is guardable | GUARDED or GUARD_BROKEN | Stamina −= guard cost. Chip = HP damage × chip ratio, stored as recoverable "regain". Posture += posture × 0.5. Stamina ≤ 0 → guard break (stagger). Attacker meter at block rate |
| 4 | Defender has an open armour window | ARMORED_HIT | Damage × (1 − reduction), no hitstun if poise bonus ≥ the payload's poise |
| 5 | Otherwise | HIT, POSTURE_BROKEN or KILLED | HP damage × region × attacker scale × defender intake. Posture damage. Reaction tier. Hit-stop. Attacker meter (hit rate); defender +3 |

Damage numbers: `hp = payload.hp_damage × region.damage_mult × attacker.damage_scale × defender.damage_taken_scale × context.mitigation`. Specials pass their own share of the target's max HP through `context` (section 5).

Status: **Built**.

### 4.7 Defence

- **Deflect** (D-05): base window 180 ms. A press within 400 ms of an unsuccessful previous press raises a mash level (max 3); the window is 0.18 − 0.08 × (mash ÷ 3) s, so 180 → 153 → 127 → 100 ms. A successful deflect resets the level. When the window closes while the button is held, the player drops into guard.
- **Dodge**: 0–220 ms invulnerable, the first 160 ms perfect. Attacks and deflects are allowed from 370 ms, another dodge from 453 ms, total 500 ms. Stamina cost on start. A perfect dodge pays meter and triggers a short slow motion (0.5× for 0.25 s) and a buffer flush.
- **Guard**: held. Stamina drain per blocked hit, plus chip stored as regain HP that the player wins back by hitting the attacker within 4 s (Lies of P pattern, A3).
- **Heal**: limited charges with potency; charges and potency grow through progression (section 12). Bosses punish heals only through the fairness gates in section 6.2.

Status: **Built** (logic and defaults; tunables in `DefenseConfig`).

### 4.8 Posture

- Value 0…max. Adding posture records the time; at max the owner breaks.
- After `regen_delay` (6 s for bosses, 1 s for the player) posture decays at `regen_rate × hp_factor` per second, where `hp_factor` = 1 above 50% HP and falls linearly to 0.35 at 0% HP (slower decay while weakened, Sekiro pattern).
- Boss break: a stagger of `break_duration` (default 3 s) that opens a riposte; afterwards posture resets to 0.
- Player posture never breaks from deflects; it can break from guarding (guard break).

Status: **Built**.

### 4.9 Health, stamina, regain

`ResourcePool` covers health and stamina: value, max, regen delay and regen rate, clamped. Health adds the regain pool (chip damage recoverable for 4 s by dealing damage, at 60% of damage dealt up to the pool). Stamina regenerates after 0.6 s without spending, slower while guarding.

Status: **Built**.

### 4.10 Special meter

A4's staleness model (D-08), per actor:

- Freshness of category m: F_m = max(f_min, r^S_m) with r = 0.65, f_min = 0.10.
- Gain on a landed action: ΔM = G_base(m) × F_m × M_state, where M_state is 1.0 on hit, 0.35 on block and 0 on whiff. Freshness is taken before staleness updates.
- Staleness update when M_state > 0: S_m ← min(S_max, S_m + Δ_use) with Δ_use 1.0 on hit and 0.5 on block; every other category k: S_k ← max(0, S_k − 0.5).
- Just parry: M += 14; every S_k ← max(0, S_k − 1.5).
- Hurt: M += 3 if the hit was not blocked.
- Passive decay: if more than 2 s have passed since m last landed, S_m decreases by 0.15 per second.
- Cap: M ≤ 100 for spending; overcharge up to 130, and the part above 100 decays at 2 per second.
- Bosses use the same class with a boss config (time-based gain, no staleness) so their specials come on a readable cadence.
- Feedback: each gain emits the category, freshness tier (fresh < 1.0 ≤ stale < 3.0 ≤ spent) and the last four categories for the HUD pips.

The A4 worked examples are unit tests: 12 light hits reach 18.88; the light/heavy loop reaches 48.66 after 12 hits; a three-move rotation stays fully fresh (76 in 12 hits, 100 at hit 16); the variety-plus-parry sequence reaches 85.0.

Status: **Built**.

### 4.11 Hit-stop and reactions

- Hit-stop from `FreezeConfig`: light 50 ms, heavy 100 ms, finisher 183 ms, deflect block-stop 67 ms, player-hit 100 ms, multi-hit tick 17 ms (D-16). Both attacker and victim clocks freeze; the multi-hit decay shortens repeated freezes inside one action.
- Reaction tiers: LIGHT (upper-body lean ~15°), HEAVY (stagger), CRITICAL (fall and long recovery), chosen from the payload's hit tier and the victim's poise.
- Hard-stun decay: each hit within 500 ms of the previous one shortens hitstun by 30% (multiplicative), except criticals (B2).
- Knockback: payload knockback × size factor (target mass class: small 1.0, human 0.6, large 0.25, giant 0.08) (B2).

Status: **Built** (numbers and tier selection); the animation side arrives in P2.

### 4.12 Input and buffering

- `InputBuffer` holds one command with its age (D-06). Lifetimes: default 167 ms, attacks 200 ms, deflect 100 ms. A push replaces the slot only if its priority is ≥ the stored one. The buffer ages on the actor's scaled clock, so inputs survive hit-stop.
- Flushes: hitstun start, guard break, stagger, perfect-dodge slow motion. While stunned, pushes are ignored except in the final 150 ms.
- Dodge triggers on press; sprint is a separate hold.
- The player controller reads intents (move vector, camera vector, buttons) from `InputSetup` actions, so remapping never touches gameplay code.

Status: **Built** (buffer, `PlayerIntent`, `PlayerBrain`).

### 4.13 Combat step

`CombatSimulation` (RefCounted) runs one fixed-order step for every fighter, shared by the scene layer and headless tests (D-27):

1. Every `FighterBrain` thinks, in registration order: the player brain turns intents into buffered commands and actions, scripted and boss brains choose moves.
2. Every fighter's `Combatant` advances on its own clock; the fighter turns toward its desired facing (limited by the running action's rotation tracks; no turning during an action without one) and moves: locomotion velocity when idle, the action's `move_speed` along the direction chosen at its start inside its move window, plus decaying knockback.
3. Fighters without a physics body are pushed apart by their radii.
4. Every attacking fighter's live hit groups are tested against the others' hurt capsules, and each contact is resolved. A fighter frozen this step (hit-stop) is skipped, so a contact is never resolved twice.

`SimFighter` holds the logic, the transform and two optional callbacks: `mover` (a scene body moves itself, for example `CharacterBody3D.move_and_slide()` with gravity) and `socket_lookup` (world positions of rig sockets). Without a mover the fighter moves kinematically, which is what tests use. Results are identical across runs given the same inputs.

Status: **Built**.

### 4.14 Climbing and scripted motion

Climbing (S3.13, D-30): `ClimbState` (pure) holds a climber on a `ClimbZoneDef`. The climbing surface is the zone box's +Z face; the climber keeps a position in the zone's local x and y, clamped to the box, and their world transform is recomputed from the zone's world transform (`CombatActor.climb_zone_world()`) every step, so they ride the animated body under any rotation or translation. Grip stamina drains at the zone's `grip_cost` per second (1.5 times as much while moving) and refills on a rest spot; at 0 the climber falls. A shake-off costs strength / `shake_resistance` × 30 grip, and throws the climber when it costs at least what is left. Jumps go only between linked zones (either zone may list the other), cost grip and land at the nearest point of the new face. The zone's `weak_point_region` names the hurt capsules a stab reaches. Scripted motion: `MotionTrackPlayer` (pure) plays a `MotionTrackDef` on the combat clock, reports windows on entry and exit (a looping track reopens them), places the body on the root path (`Curve3D.sample_baked_with_rotation`, under `origin`) and emits `finished` at the end of a track that does not loop.

In the fight (S3.13b): `ClimbCoordinator` (one per fight, `CombatWorld.climbing`) runs after each combat step. It attaches a climber who asks to grab (interact) to the nearest zone face within reach, moves it with the stick on its own clock, jumps between linked zones in the stick's direction (a jump with the stick released lets go), places it from the zone's current world transform, and drops it when grip runs out, a SHAKE_OFF window of the boss's track beats its grip, it lets go, or the body dies. A falling climber cannot grab; grip is kept in the air and comes back on the ground (`ground_regain`, 40 per second), so a fall does not end climbing for the fight. `PlayerBrain` and the coordinator share a `ClimbIntent`; while climbing the player starts no ground move and an attack is the moveset's `climb_stab`. The boss brain's `player_climbing` follows the coordinator. In a scene, `CombatWorld` places climbing bodies after the step, resets their physics interpolation on attach and detach, and keeps a collision exception with the climbed body until the climber lands; it reports the landing to the coordinator (`landed()`), checked from the second step after letting go because `is_on_floor()` only updates in `move_and_slide()`. A boss with `external_motion` on a motion track with a root path is placed from the track.

Status: **Built** (S3.13 core, S3.13b in the fight; `ClimbDemo` and the `climb` capture show it). Boss data that uses it (the S3.10 colossus) is S3.10. In a real fight (S3.F3), `EncounterPresenter` registers each climbable boss (after the encounter gives it its brain) and the player's `ClimbIntent`, and turns the `CameraRig`'s climb frame on and off; the placeholder colossus's zones are fitted to its limbs' boxes (`bosses_live` capture). The player's mannequin has its own colour (`MannequinFactory.PLAYER_COLOR`, S3.F3d), so a climber reads against the bone-white limb they hold.

## 5. Specials

A special is a `SpecialDefinition`:

| Field | Meaning |
| --- | --- |
| `special_id`, `owner_kind` | Player or boss |
| `opener` | `ActionDefinition` with startup 18–22 frames (player) or a 550–700 ms wind-up (boss), armour from frame 8 at 25% reduction, `block_recovery_add` so a blocked opener is −18 frames |
| `full_sequence`, `snap_sequence`, `finisher_sequence` | `CinematicSequence`s for first use per phase, repeats and lethal uses |
| `phase_variants` | Optional per-phase overrides for escalation |
| `damage_share`, `low_hp_share`, `low_hp_threshold` | 0.20–0.25 of target max HP; 0.30 while the attacker is below 30% HP |
| `split` | [0.2, 0.8]: damage at the confirm impact and at the climax |
| `brace_windows` | For player victims: 1–2 timed windows, each reducing damage by 25–30% |
| `resonance_window` | For player attackers: one window adding 10% posture damage |
| `pair_offset`, `clearance_radius` | Where the victim must stand relative to the attacker; the clearance check before locking |
| `bypass_for` | Target states (giant, airborne, wall-pinned) that skip the camera takeover and take an in-arena burst |

Runtime (`SpecialRunner`, P3):

1. The opener runs like any action. On a clean hit, `CinematicLock.acquire(special)` either succeeds or fails (another cinematic is running, or a clash).
2. **Clash**: if both openers are in armour within 4 frames of each other, a 1.0–1.2 s struggle starts. A timed input wins, or the higher meter. The loser is pushed back and refunded 50% meter.
3. **Lock**: both fighters enter CINEMATIC (attacker or victim). Both are invulnerable to everything outside the sequence from the confirm until 15–20 frames after it ends. Bystanders, projectiles and hazards run at 0.05 time scale. The fight timer pauses.
4. **Alignment**: a clearance check at the pair offset; on failure the confirm becomes a heavy stagger without a cinematic. On success both fighters are warped to the combat anchor.
5. **Sequence**: chooses full, snap or finisher (first use per phase or lethal → full; repeats → snap; lethal on the confirm → finisher). Damage is applied by `Damage` steps at the impact beats, with a lethality check per step. Brace and resonance prompts are `Prompt` steps.
6. **Exit**: the camera mode pops with a 0.25 s blend, both fighters snap to valid floor, collision is restored and the AI re-plans from recovery. Every exit path goes through an idempotent `abort(reason)`.

Status: **Partial**: the data schema and damage maths are **Built**, and so is the simulation side of the runtime (S3.7): `CinematicLock`, `SpecialRunner` (confirm, bypass burst, alignment, lock with invulnerability and slowed bystanders, sequence choice, the damage split with the climax in the sequence's damage steps, brace and resonance prompts, clash, exit with the invulnerability tail and idempotent abort) and `SpecialStage`, the combat stage for the sequencer. In the scene (S3.7b), `SpecialDirector` owns the runner: it steps it after the world, checks clearance with a physics query, pauses the fight timer during a lock, keeps the locked bodies on their simulation transforms, routes slow motion to `TimeService`, and takes the clash press (with `clash_range` and a timed boss answer). On screen (S3.7d), `SpecialPresentation` sends its camera shots to the `CameraRig`, its clips to the animation drivers and its prompts to the HUD, for the sandbox and for an `EncounterPresenter`; the sandbox has a player and a boss placeholder special. The pair coordinator, lock-point targets and specials while climbing are S3.7c.

Lock points and climbing (S3.7c, **Built**): a lock-point special on a giant locks the lock point nearest the hit and places the attacker facing it, not the victim; a climber locks the body it climbs without being moved, keeps its grip during the lock and stays on its zone at the exit unless the special has `release_climb`; a climbing victim counts as airborne. The pair coordinator (TD §8.5) is S3.7e (**Built**).

## 6. Bosses

### 6.1 Data

- `BossDefinition`: id, display-name key, tags (fears, motifs, folklore roots; used by the narrative), base stats (`CombatantStats`), phases, specials, lock points (`lock_on_sockets`), hurt capsules, arena scene, dread profile id, music state, vitals display mode (D-26), `override_fixed_tier`. Version 2: `scale_tier` (S, M, L, XL in player heights, D-29) with `height` validated against the band; `body_type` (D-34); `climbable` (XL only, D-30); `parts` (`BodyPartDef`); `climb_zones` (`ClimbZoneDef`: a box on a bone, grip cost, shake resistance, connections, weak point); `arm_groups` (`ArmGroupDef`); `motion_tracks` (`MotionTrackDef` with `MotionWindowDef` windows: vulnerable, shake-off, attack, device in reach). Validation: XL bosses need at least two lock points and, when climbable, climb zones; every part, zone, connection and weak point named anywhere must exist.
- `LockOnSocket` (a lock point): socket (a bone or an authored offset), weight, lower-limb flag, `priority`, `enabled_phases` (empty = all), `part_id` and `disable_when_broken`.
- `TelegraphCue` (on each action): version 2 adds `glow` (off by default) and `strength` 0–1 (D-33).
- `EncounterDefinition` (D-32): actors (`EncounterActorDef`: unique key, boss id, role MAIN, PARTNER, SUMMON, CAPTIVE or ADD, spawn offset, spawn at start, shared HUD bar group), end condition (MAIN_DOWN for single-actor fights only, ALL_DOWN, ACTOR_DOWN, DEVICE_STATE, SURVIVE_SECONDS), attack tokens, arena. The content validator checks that every boss id has a definition.
- `ArenaDefinition` and `ArenaDeviceDef` (D-31): devices of kind SWITCH, PULL_HOLD, BREAKABLE, COVER, COMBINE_SLOT or MOUNTED_WEAPON (`MountedWeaponDef`); states and initial state; hidden with a reveal rule (action, hit, story flag, item); `known_to_boss`; `contestable`; hold time; requirements on other devices ("id:state") and items, checked for unknown ids, unknown states and cycles; effects per state (`DeviceEffectDef`: start phase, damage part, open path, lighting, sequence, reveal device, set flag); owner boss. Render distances (shadow, fog, far plane) default from the boss's tier.
- `BossPhaseDefinition`: A3's schema: `phase_index`, `entry_hp_pct`, `min_run_tier`, posture settings, `enrage` (`EnrageConfig`), `transition_poise_immune`, `arena_transition` (`ArenaSwapSpec`), `distortion_profile_id`, `move_pool` (`BossMoveEntry[]`), `reaction_policy` (`ReactionConfig`).
- `BossMoveEntry`: action, distance band (min/max m), angle arc (degrees), base weight, cooldown, max consecutive, min tier, OnIf branch rules.
- `BranchRule`: the marker index it applies to, a condition (distance band, angle, player behind, player state, player dodge direction; version 2: device state, broken part, downed actor, player climbing), the next action and a probability.

Status: **Built** (schemas, including version 2; walk, strafe and hover speeds and the hover band in `BossDefinition` since S3.F3b). The five placeholder bosses (S3.10: duelist, giant, robed sisters, colossus, crawler), their encounters and arena scenes are Built in `src/placeholder` (`PlaceholderBosses`, `PlaceholderArenas`); a boss's collision radius comes from its height (`BossDefinition.body_radius_for`, used by the scene and by the bodiless simulation since S3.F3c), and the giant's moves carry swing armour at `PlaceholderBosses.SWING_POISE` (S3.F3c); a long-limbed boss with `crawl_path` crawls that arena path in the fight (S3.F3e: `EncounterPresenter` runs a `SurfaceCrawlerDriver`, sets `SimFighter.clinging`, and turns an action's `let_go` effect into the drop); `ContentChecks` makes the content validator check the scene paths a boss or encounter names.

### 6.2 Brain

Three layers (D-17):

- **Hierarchical state machine**: Root → Intro; Combat {Neutral, Acting, Staggered, PostureBroken}; Cinematic {Attacker, Victim}; PhaseTransition; Dead. Phase changes fire at `entry_hp_pct` thresholds and cannot interrupt a cinematic; with `transition_poise_immune`, posture cannot break mid-transition.
- **Goal stack** (Elden Ring-style pushdown automaton): goals `Approach(band)`, `Strafe(duration, side)`, `Attack(move)`, `ComboBranch`, `Recover(duration)`, `Wait(duration)`, `Reposition(distance)`, and (version 2) `ContestDevice(device, move)`, `ShakeOff(move)`, `Hover(height band)`. Each has a timeout (anti-stuck) and returns RUNNING, SUCCESS or FAIL; failures unwind to Neutral, as do stagger, death and cinematics. A goal's time is the fighter's own scaled time while it is on top. Hovering fighters (`SimFighter.hovering`) ignore gravity and move up or down with `vertical_velocity`.
- **Utility scorer**: for each move in the current phase pool,
  score = weight × fit_distance × fit_angle × ready × recency × tier_gate × context,
  where fit_distance is 1 inside the band and falls linearly to 0 within 1.5 m outside it, fit_angle is 1 inside the arc and 0 outside, ready is 0 during cooldown, recency is 0.25 for an immediate repeat and 0 at max consecutive, tier_gate is 0 below `min_tier`, and context boosts gap-closers at range and punishes during vulnerability. The pick is weighted-random among the top three, using the encounter RNG. Context boosts and situation moves are set with `BossMoveEntry.tags`: `gap_closer`, `punish`, and `vs_climbing`, `vs_overhead`, `vs_device` (only picked in that situation).
- **OnIf branches**: at each `branch_marker` of the running move the brain re-samples distance, angle and the player's dodge direction (a `BranchContext`), and may chain into the rule's next action. `BranchEvaluator.choose` tries the marker's rules in written order and takes the first whose condition holds and whose probability roll succeeds. Dodge directions are the player's own while facing the boss.
- **Telegraph rules**: static wind-up holds ≤ 900 ms unless the move has an escalating charge cue; at least 120–180 ms of visible forward swing before the first active frame (validated per move).
- **Enrage**: at ≤ 25% HP, when summoned parts die, or on a phase timer: cadence × 1.15–1.2, idle gaps shortened. Frame data does not change, so deflect timing stays learnable.
- **Fairness gates** (`Fairness`): punishes need line of sight and the player inside a 140° vision cone, measured in the boss's own frame. The player publishes a vulnerability tag (heal, cast, device, climb_rest) on their combatant as the pose starts, and the boss sees it `punish_delay` (250 ms) later on the player's clock. Wind-ups never cancel into instant punishes. Punish probability starts at 30% and rises by 25 points with each earlier exposure of the same tag, rolled once per exposure. A device the boss does not know (`known_to_boss` false) is ignored until revealed.

Status: **Built**: the utility scorer (`MoveScorer` with `MoveContext`, S3.1), the goal stack (`GoalStack`, `GoalContext`, S3.2), the branch evaluator (`BranchEvaluator`, `BranchContext`, S3.3), the fairness gates (`Fairness`, S3.4) and `BossBrain` (S3.5): the state machine with phase transitions that wait for the body and for the encounter's sequence, the neutral plan (Approach → Attack → Recover), branches chained one step after their marker (the TD's `ComboBranch` goal became this: a follow-up counts as part of its Attack goal), enrage, motion-track control and arm groups. An idle track (`BossDefinition.idle_track`, S3.F3) is walked whenever the boss is free and resumed where it stopped after a move, a stagger, a cinematic or a phase change; while a track plays, its `armor_windows` (track time) count as armour against hits, so a stab does not stagger a colossus off its walk. During a wind-up branches see no vulnerability, so a wind-up never cancels into an instant punish. Speeds and the hover band come from the definition (S3.F3b); a floating boss rises or sinks back into its band before each choice. A clinging boss (S3.F3e, on a wall or ceiling) picks only `vs_overhead` moves, and only from a ceiling, and neither walks nor circles.

### 6.3 Encounter

`Encounter` (`src/run`, `RefCounted`) runs one fight over a `CombatSimulation`; the owner calls `step(dt)` after every simulation step (`EncounterNode` does so in a scene and puts the news on `EventBus`).

- Flow: LOADING → INTRO → FIGHT → VICTORY or DEFEAT. During the intro bosses hold and nobody can be hurt; `finish_intro()` (or a 30 s safety timeout) starts the fight. A phase change asks for its sequence with `phase_transition_started` and waits for `finish_transition()`. The player's death beats a victory in the same step, and neither is declared while someone is in a cinematic. At the end everyone stops and `ended` hands the outcome on.
- Actors (D-32): spawned by role from the `EncounterDefinition`, scaled by `RunScaling`, each with its own `BossBrain` (captives have none). Late actors arrive through `spawn_actor()`. A `spawner` callable builds scene bodies; without one the actors are kinematic. The end condition of the definition decides victory.
- Triggers (`EncounterTrigger`): when an actor falls, others can move forward to a phase or enrage, including actors that arrive later.
- Attack tokens (`AttackTokens`): `request_token(actor)` before an attack, device contest or arm swing; returned at recovery or when the plan drops. Shake-offs need none; scripted track attacks are never refused.
- `EncounterSnapshot`: run seed, attempt, boss index, fight time, player and every actor (HP, stamina, posture, meter, heals, position, facing, part pools, phase, forced enrage) and device states; JSON-safe. Taken on each new phase of a main actor unless the phase's `ArenaSwapSpec.checkpoint` is false (D-18). Retries restore it with the next attempt number. Running actions, stun, cooldowns and other transient state are not kept.
- Loading (`EncounterPresenter`, `src/presentation`): behind a loading screen, `PipelinePrewarm` draws a copy of every boss body (arrived or not) and the arena meshes once, so pipelines compile before the fight ([pipeline compilations](https://docs.godotengine.org/en/4.7/tutorials/performance/pipeline_compilations.html)); then the encounter starts with mannequin bodies and the HUD is bound with `bind_bosses` and the shared-bar groups.
- Arena devices (D-31, `ArenaDevices` in `src/combat`, `Encounter.devices`): small state machines over the encounter's shared `device_states`; hidden devices revealed by an action, a hit, a story flag, an item or another device's effect (and then revealed to every boss's fairness gates); requirements on other devices' states and on collected items; uses started with interact within reach (`DeviceIntent`, shared with `PlayerBrain`), instant or held on the user's own clock, ended by letting go, leaving reach, death, stun or a cinematic (interruptible devices lose their progress, which is how a boss contests one); effects on entering a state (start a phase, damage a part, reveal, set a flag; open path, lighting and sequence are passed on). Reveals, breakable HP, kept progress, ammo, items, flags and the toggled path and light groups go into `EncounterSnapshot.device_extra`. In the scene (S3.15b), `DeviceStage` places the arena's `ArenaDevice` nodes (again after each swap), registers the player, drives the HUD prompt and applies OPEN_PATH and LIGHTING to node groups; a user's own sweeps against a device's hit capsule are resolved by `ArenaDevices` after the combat step (no meter, hit-stop or confirm). Cover (S3.15c): while a COVER stands (revealed, not in its last state) its `StaticBody3D` stops the line-of-sight ray and no attack reaches a hurt capsule through it (`CombatSimulation.cover_check`, from `ArenaDevices.cover_clear`); a cover with `max_hp` is broken by any fighter's attacks.
- `ArenaSwapSpec`: NONE; IN_PLACE (toggle architecture, swap sky, lighting and floor materials, swap boundary colliders, zero load); STREAMED (preload `target_scene` with `ResourceLoader.load_threaded_request` when HP drops below `preload_hp_pct`, default 65%; transition through a 4–6 s sequence or a 10–15 s traversal segment whose collectible slots are part of the arena scene).

Mounted weapons (S3.15d, D-36): `MountedWeapons` (`ArenaDevices.weapons`, simulation) keeps each weapon's aim within `max_yaw_deg` and `max_pitch_deg`, its reload (on the shooter's clock) and its shots. A shot is swept along its path each combat step at `projectile_speed`, slowed by `CombatSimulation.lock_scale` during a cinematic lock, stops at the first enemy, wall (`los_check`), standing cover (`cover_check`, S3.F2) or `max_range`, and is resolved by `DamageResolver.resolve_shot` (`from_device`; unguardable; no stun or meter); within `aim_assist_deg` of an enemy lock point it goes to that point. In the scene, `DeviceStage` supplies the muzzle, the camera's device view, the `WeaponSight` HUD and the drawn shots.

Arena swaps (S3.9): the first MAIN actor's phases drive the arena, and `ArenaPlan` (pure) says which streamed scene and which swap groups are in force at a phase, so live play, restores and retries agree. In place: `ArenaSwitch` hides and stops processing a group's nodes (which also removes their collision objects) and holds back the environments under them. Streamed: the encounter asks for a preload at `preload_hp_pct` (`ArenaStreamer`, one threaded load at a time), and after the phase's transition sequence holds the fight (`in_transit`) while `EncounterPresenter` waits out the cutscene or walks the player through the traversal scene, then arrives behind the loading screen with `finish_arena_swap()`; the phase checkpoint is taken there. A scene that will not load leaves the fight where it was. Arena scenes mark `PlayerSpawn`, `BossAnchor` and (traversals) `Exit`. `ArenaRenderSettings` sets shadow distance, fog depth and the camera's far plane from the largest boss tier or the `ArenaDefinition` overrides.

Status: **Partial**: flow, several actors, triggers, attack tokens, snapshots, loading and HUD binding (S3.8), arena swaps with tier render distances (S3.9) and the arena devices core (S3.15), the devices in the scene (S3.15b: `ArenaDevice` nodes, `DeviceStage`, prompts, hits, path and light toggles), cover (S3.15c) and mounted weapons (S3.15d) are Built. Planned: specials in the scene (S3.7b), intro, transition and arena transit sequences in the scene, and the hand-off to the run.

### 6.4 Scaling

`ScalingConfig` holds per-boss slopes and tier thresholds (D-10 revised). `RunScaling.boss_multipliers(cfg, N)` returns HP (1 + 0.06N), damage (1 + 0.035N) and posture (1 + 0.03N) multipliers and the moveset tier (thresholds at N = 4, 9, 17), where N is the number of bosses already beaten this run. It ignores run length: the 17th boss is harder than the 13th in any run. `override_fixed_tier` pins set-piece bosses. Player power (section 12.1) rises with the same N. Values are provisional until A9.

Status: **Built**.

## 7. Actors and scenes

- **Player scene** (`scenes/actors/player.tscn`, P1b): `CharacterBody3D` root with collision capsule; `CombatActor` node (owns `Combatant`, `ActionExecutor`, `InputBuffer`, `CombatClock`); `PlayerController` (state machine: LOCOMOTION, ACTION, DODGE, DEFLECT, GUARD, HEAL, HITSTUN, STAGGER, SPECIAL, CINEMATIC, DEAD); visual root with rig, `AnimationPlayer`, modifiers; `HurtboxRig` (capsules bound to bones); camera rig reference.
- **Boss scene** (P3): root body (or kinematic root for giants), `CombatActor`, `BossBrain`, rig, hurt capsules, lock-on sockets, special runner.
- **Arena scene**: floor, bounds, lighting and environment, spawn markers, combat anchor markers, swap groups, collectible slots.
- **Sandbox** (`scenes/sandbox/sandbox_arena.tscn`, P1b): player versus a training dummy with debug overlays; the first thing to run locally.

Status: **Partial**: `CombatActor` (body adapter), `CombatWorld` (steps the simulation each physics tick, broadcasts results, ray-cast line of sight), `PlayerInputDriver` (devices and lock-on) and the code-built sandbox are Built. The five placeholder fights can be played with the keyboard or a pad from `scenes/sandbox/fight_select.tscn` (`FightSelect`, S3.F4; F4 in the sandbox). Player and boss scenes with rigs arrive with P2-P3.

## 8. Animation

### 8.1 Layers

A2's eight layers mapped to nodes, in evaluation order:

1. Gameplay state and frame data: `ActionExecutor` (simulation).
2. Clip sampling: `AnimationPlayer` (hard cuts with `custom_blend = 0`) or `AnimationTree` for locomotion blend spaces.
3. Dead blending: `DeadBlendModifier`, first `SkeletonModifier3D` under `Skeleton3D`.
4. Root motion and warping: `MotionWarper` on the body (reads `AnimationMixer.get_root_motion_position()`).
5. Paired alignment and gaze: `BoneConstraint3D`, `LookAtModifier3D`, retargeting.
6. Procedural IK for giants: engine `TwoBoneIK3D`, `SplineIK3D`, `FABRIK3D`, `CCDIK3D`, `LimitAngularVelocityModifier3D`, `BoneTwistDisperser3D` (4.6+).
7. Secondary motion and uncanny layers: `SpringBoneSimulator3D`, then our `UncannyModifier` family.
8. Physics and readback: `PhysicalBoneSimulator3D` (partial ragdoll on isolated layers); hurt capsules and sockets read final transforms on `modification_processed`.

### 8.2 Animation driver

`AnimationDriver` (per actor) maps action ids to clips, plays them as hard cuts and calls `DeadBlendModifier.capture()` on every cut. Playback speed follows the actor clock (0 during hit-stop). Cosmetic method-track cues check the current action id before firing (D-12).

Version 2: floating bodies use `hover_idle` and `glide` for locomotion; a crawling body (set by `SurfaceCrawlerDriver`) uses `crawl` and switches its `SurfaceLimbIKModifier` on. A many-armed body has one extra driver per arm group (`arm_group` set): it follows that group's `ActionExecutor` on the combatant (`Combatant.arm_executors`, D-35) and plays the arm's own `AnimationPlayer`, whose library (`ProceduralClips.build_arm_library`) animates only that arm, mirrored for the left side. The body's library leaves those arms out. `scale_tier` sets the light-flinch strength (S 1.0, M 0.8, L 0.45, XL 0.25), and XL bosses react only to data-marked hits (a part broke, a device hit them).

### 8.3 Dead blending

On `capture()` the modifier stores each bone's last output position, rotation and scale, plus linear and angular velocities by finite difference against the previous frame's output (velocities clamped to `max_linear_velocity` and `max_angular_velocity`). For t seconds after the cut, with half-life h per bone (clamped between `min_half_life` and `max_half_life`) and λ = ln 2 ÷ h:

- Extrapolated position: p_ext = p₀ + v₀ × (1 − e^(−λt)) ÷ λ.
- Extrapolated rotation: q_ext = exp(ω₀ × (1 − e^(−λt)) ÷ (2λ)) ⊗ q₀ (angular velocity integrated with the same decay).
- Blend weight: α = smoothstep(0, 1, t ÷ blend_time).
- Output: lerp(p_ext, p_anim, α) and slerp(q_ext, q_anim, α).

Because the capture reads the previous output (which may itself be mid-blend), back-to-back cancels stay continuous. Defaults: blend time 0.18 s, half-life 0.08 s, min 0.04 s, max 0.20 s; per-bone overrides for heavy bones (pelvis, spine) to be steadier. Tuned in playtests (A2).

### 8.4 Root motion and warping

Neutral movement is capsule-driven (velocity smoothing toward input with a half-life). Actions with `root_motion` move the body by the clip's root delta. Inside a `WarpWindow` the remaining root translation and rotation are skewed so the action ends at the floor-projected target, limited by `max_distance` and abandoned beyond `switch_off_angle`. All movement goes through `move_and_slide()`.

### 8.5 Paired animations

`PairCoordinator` aligns attacker and victim on the combat anchor (pair offset from the special), drives contacts with `BoneConstraint3D` plus IK toward sockets, and on abort resets constraint and IK influence, restores collision and cuts both fighters into recovery clips (dead blending absorbs the jump).

Status: **Built** (S3.7e): the runner aligns the pair; `PairCoordinator` (`src/cinematic`) adds the contacts (`ContactArmIKModifier`, two-bone arm IK toward the victim's torso or lock-point socket, and `AimModifier3D` head turns, a `BoneConstraint3D`), blends them in and out, drops them at once on an abort, puts both fighters on valid floor at the exit (not a fixed colossus or a climber) and cuts them into recovery clips with `AnimationDriver.play_recovery()`. Collision is never disabled during a special, so there is nothing to restore.

### 8.6 Hit reactions

`ReactionLayer` plays tiered reactions: LIGHT is an additive flinch (a procedural modifier rotating spine and head away from the hit direction over 0.3 s); HEAVY and CRITICAL are hard cuts into stagger or fall clips. Reactions trigger on the first frame after hit-stop releases (A2).

### 8.7 Uncanny modifiers

All extend `UncannyModifier` (a `SkeletonModifier3D` with a bone list and an `intensity`), placed after IK:

- `StepHoldModifier`: holds the pose for N frames (animating on 2s or 3s), optionally on a bone subset.
- `TremorModifier`: bounded high-frequency noise on chosen bones (head, jaw, fingers).
- `BreathDriftModifier`: slow sinusoidal rotations with co-prime periods so the rhythm never repeats.
- `SnapModifier`: brief offsets that snap in at random intervals and ease out.

`TelegraphGuard` lowers every uncanny modifier's influence to 0 over 0.1 s before an action's first active window when that action's telegraph asks for clarity, and limits them to non-weapon bones during wind-ups (D-14). A telegraph with `strength` below 1 fades to a floor of 1 − strength instead of 0 (D-33); timing never changes. The Dread Director scales the overall intensity.

### 8.8 Giant and non-humanoid bosses

Rigs use the engine's IK nodes (two-bone legs on terrain raycasts, spline spines and tentacles, FABRIK or CCD for many-jointed limbs) followed by angular velocity limits and twist dispersion. Hurt capsules follow the IK-adjusted bones because they read the final pose.

Placeholders today: `GiantRigBuilder` (L and XL) adds `GiantLegIKModifier` (two-bone legs on floor ray-casts) and `AngularLimitModifier`; a serpent colossus gets `SerpentChainModifier` instead: a follow-the-leader chain (`SerpentChain.drag`) in which the front segment stays where the animation puts it and every later joint is dragged after the one in front at its segment length, so the tail follows the path the body took. `SkeletonSockets` resolves climb zones (`zone_transform`) and bone lock points on the animated body.

Surface crawling (S2.10, D-34): `SurfaceCrawler` (pure, with an injected ray-cast) moves a long-limbed boss along a path authored on the arena's floor, walls and ceiling. Each step it ray-casts along −path up for the real normal, probes `lookahead` ahead (a ray along the tangent for a wall in front, then down ahead, then back under a convex edge) and starts turning before an edge, turns its up vector toward the target at no more than `turn_rate_deg` per second, and keeps its origin (the feet) on the surface. `begin_drop()` lets go from a wall or ceiling: the body falls under gravity, flips upright, and lands on the first floor below (`can_drop_onto()` tells the brain when a target is under it). `SurfaceCrawlerDriver` runs it for a scene body along a `Path3D`, switches the `CombatActor` to `external_motion` (the actor reads the body's transform and neither moves it nor applies gravity) and the animation driver to its crawl clips; `SurfaceLimbIKModifier` plants hands and feet on whatever surface is under them.

### 8.9 Placeholder rigs and animation

`MannequinFactory` builds a `Skeleton3D` (humanoid of 21 bones including `weapon_base` and `weapon_tip`; long-limbed, giant (9 m), floating robed (no legs; `skirt_<n>` strips on a raised pelvis), many-armed (extra pairs `arm_<n>_<side>_<part>`) and colossus (30 m, with legs or a `seg_<n>` serpent spine ending in `seg_tip`)) with box meshes on `BoneAttachment3D` nodes (no skinning). Each rig carries metadata: body type, height, the sockets it has, arm groups and climb zones (`arm_group_defs()`, `climb_zone_defs()`). `ProceduralClips` keyframes idle, walk, light attacks, heavy, dodge, deflect, guard, hit reactions, stagger, special opener and climax, plus boss swings, slams, lunges and grabs. These exercise every animation system without art.

Status for section 8: **Partial** (P2): `MannequinRig`/`MannequinFactory`, `ProceduralClips` (rotation tracks, one clip per action plus generic clips), `DeadBlend` + `DeadBlendModifier`, `MotionWarp` (applied in `CombatSimulation` movement; the warped distance is kept per run of an action, keyed by `ActionExecutor.run_serial`, since S3.F1), `SkeletonSockets`, `HitFlinch` + `ReactionLayerModifier`, the `UncannyModifier` family with `TelegraphGuard`, and the giant pieces (`TwoBoneIK`, `GiantLegIKModifier`, `AngularLimitModifier`, `SplineSpine` helper, `GiantRigBuilder`) are Built. `AnimationDriver`, `MannequinSetup` and the mannequin sandbox are Built. Version 2 is Built: every body type, hover and crawl clips, arm groups with their own players and drivers, the tier-scaled reactions, the telegraph-strength floor, the serpent chain, `SurfaceCrawler`, `SurfaceCrawlerDriver` and `SurfaceLimbIKModifier`, and the sandbox body selector and crawl alcove. Paired animations (§8.5) are Built (S3.7e).

## 9. Camera

Modes on a stack with blend times: FREE (orbit), LOCK_ON, CINEMATIC (specials and cutscenes), RAIL (first-person path scenes).

- Lock-on targets are sockets with weights (D-15). Candidates score 0.6 × distance score + 0.4 × screen-angle score and must be in line of sight inside the arena. Within 6 m of a giant the nearest lower-limb socket is auto-selected; right-stick flicks cycle sockets.
- Framing: pitch clamped −15° to +35° and biased toward the boss's upper-body telegraph centre by proximity; boom pullback +0.8–2.5 m and FOV +8–14° as a giant closes in; lock breaks during vanishes, then slerps toward the landing point instead of snapping.
- Collision: 0.35 m whisker probes slide the camera along walls and ceilings; occluders between camera and player dither out.
- Shake: trauma model (trauma += event amount, shake = trauma²; max angles 3 / 3 / 2°; decay 0.9/s; smooth noise), with boss-attack shake capped at 25% and a comfort multiplier.
- Punches: FOV punch and zoom punch on heavy impacts after hit-stop (B2).

Camera for scale (S3.14, D-29): lock-on framing by scale tier (`ScaleFraming.solve`: per-tier pull-back, anchor raise and FOV bonus; S and M keep the ordinary lock-on, L pulls back and raises, XL frames the player and the locked part together and lets the part sit at most 10° off-screen when nothing better exists), overhead targets that widen the pitch range down to −60° instead of breaking the lock, lock points with priority and retargeting when a point is disabled, a climb frame (`ClimbFrame`) that tilts the rig with the climbed surface, smoothed, and a device view that blends to a mounted weapon's eye (aimed since S3.15d). Locks end only past a 3D break distance.

Status: **Partial**: orbit, lock-on scoring and cycling (`LockOnSelector`), sphere-cast spring arm, trauma shake (`CameraShake`) and the camera for scale (S3.14: `ScaleFraming`, `ClimbFrame`, tier framing, overhead pitch, climb and device views in `CameraRig`) are Built. While climbing with a face provider (S3.F3b), the rig turns behind the climber on the grab and again after the look input rests (`climb_recenter_delay`). The CINEMATIC mode is Built for specials (S3.7d: a shot laid over the orbit with blend in and back, shake kept, the eye pulled out of walls). Occluder dithering arrives with P3 and cutscene use with P5. The RAIL mode is `RailView`'s own camera (S5.7, §11.5), made current while a path scene is open, not a mode of `CameraRig`.

## 10. Feel: dread, audio, rendering, haptics

### 10.1 Dread Director

- **Inputs** (events): boss phase and HP, player HP, special wind-ups and confirms, heals, near misses, time since damage, presentation mode, the boss's dread profile.
- **Tension T** (0–1): impulses add to T (phase change +0.30, boss special wind-up +0.25, player drops below 30% HP +0.15, player hit +0.08, near miss +0.10). T relaxes toward a baseline B(phase, boss HP) at rate k_down. After a peak above 0.85 a refractory period (default 6 s) blocks new impulses so tension breathes rather than staying maxed (A6 to refine).
- **Outputs**: a `DreadParams` set of channels: audio (drone gain, modulation depth, heartbeat rate, whisper density, music intensity), image (chromatic aberration, warp, vignette pulse, desaturation, grain, ghosting), camera (FOV breathing, roll drift), animation (uncanny intensity), UI (glitch). Each channel = profile curve(T) × the player's comfort scale for that channel × the fairness mask.
- **Fairness mask**: during a telegraph (from `telegraph_started` until the first active frame) warp, ghosting and double vision drop to 20% and no fake telegraph audio plays; telegraph highlights draw above the distortion layer (A3, A4 two-stage readability).

Status: **Built** (S4.1, reviewed): `DreadProfile` (`src/data/dread/`, baselines per phase, impulses, refractory, channel gains and curves, `validate()`), `DreadDirectorCore` (tension model, channels, comfort and telegraph mask for non-image channels, D-44) and the `DreadDirector` node (`src/presentation/dread/`: listens to `EventBus`, polls bound health pools, sets the `SynthParams` and `MusicParams.INTENSITY` director parameters, feeds a `DistortionStack` and emits `EventBus.dread_changed`). In the fights (S4.F1, reviewed): `FightFeel` (`src/presentation/fight_feel.gd`) adds the director with a `DistortionStack`, the `TelegraphOverlay`, a `SynthBed` and a `MusicPlayer` beside the `EncounterPresenter` (the playable fights in `FightSelect` use it), binds the player's and main boss's health and starts the boss's profile. A `TelegraphTracker` reads every boss fighter's running action and emits `telegraph_started` (marked `tracked`) at `lead_time` before the first active frame and the new `telegraph_ended` at that frame or when the move ends first, on the action's own clock (D-45). Since S4.F2 (Built, waiting for review): the camera channels move the fight camera (`DreadCameraMotion` into `CameraRig.dread_fov_deg` and `dread_roll`), the `uncanny` channel sets the boss layers' `dread_scale`, the director is off during intros, phase transitions and specials, and the bot-fight captures run with the feel. Not yet: arm-group executors and a UI listener of `dread_changed`.

### 10.2 Audio

- **API**: `AudioDirector.post(event_id, emitter, params) -> handle`, `set_param(name, value)`, `set_param_on(handle, name, value)`, `set_state(group, state)`, `stop(handle, fade)`. The names map one-to-one onto Wwise events, RTPCs and states (D-21).
- **Event data**: `AudioEventDefinition` holds streams, bus, volume, pitch randomisation (±5–10% for impacts), spatial flag, max instances, cooldown and parameter bindings (parameter → volume, pitch or low-pass cutoff through a curve).
- **Native backend**: pooled `AudioStreamPlayer` and `AudioStreamPlayer3D`; buses Master → Music, SFX, Voice, Dread, Ambience, UI; effects for muffling, reverb, distortion and pitch on the Dread bus. Music uses `AudioStreamSynchronized` for vertical layers and `AudioStreamInteractive` for phase sections, with a fallback stem player because the native interactive stream has no track-end signal (A1).
- **Procedural placeholders** (also usable as final sounds): heartbeat synthesiser whose rate follows tension and player HP, drone with random-walk pitch modulation, Shepard–Risset riser, filtered noise wind, whisper bursts panned around the listener.
- **Captions** for non-speech sounds (direction and source) through the subtitle system.

Status: **Partial**: the `AudioDirector` API, `AudioEventDefinition` with parameter bindings, the native backend and `default_bus_layout.tres` are **Built** (S4.2; code in `src/audio/`, logic in `AudioDirectorCore`, backends behind `AudioBackend`). The synthesised placeholders (heartbeat, drone, Shepard–Risset riser, wind, whispers) are **Built** (S4.3, `src/audio/synth/`; `SynthBed` follows the `SynthParams` director parameters, which the Dread Director will set). Captions are **Built** (S4.9): `CaptionQueue` and `CaptionView` in `src/ui/captions` take speech and sound captions with a source and a direction (from the 3D camera), honour the `captions/*` settings live, merge repeats and keep speech from being dropped; no system posts captions yet (the audio director and story steps will). Music layers are **Built** (S4.4, reviewed; `src/audio/music/`): a `MusicTrackDefinition` of sections of stems, played by `MusicPlayer` as one `AudioStreamSynchronized` per section, all sections running side by side so a phase change is a crossfade on a bar line (the stem player, used from the start instead of `AudioStreamInteractive`); `MusicConductor` holds the logic; it follows the director parameter `music_intensity` and the state `music_section` (`MusicParams`), which the Dread Director will set. `PlaceholderMusic` builds a code-made track.

### 10.3 Rendering

- **Retro look**: the 3D scene renders at a reduced internal scale (`scaling_3d_mode = NEAREST`, scale 0.33–0.5) while the UI stays sharp. `PSXMaterial` shader: vertex snapping to a virtual resolution, optional affine texture mapping, ordered dithering, colour quantisation and distance fade to black ("melting into the dark").
- **Distortion stack** (D-22): a full-screen canvas shader reading the screen texture: chromatic aberration, barrel and wave warp, vignette pulse, desaturation, grain and scanlines, with ghosting via a feedback buffer later. Parameters come from `DreadParams`.
- **Telegraph overlay**: glints, trails and unblockable sigils render in a layer above the distortion stack.
- **Flash limiter**: no more than 3 flashes per second, a cap on large luminance changes and on saturated-red flashes; a photosensitivity mode lowers every flash further (A6 and C17 to refine). `FlashLimiter.request()` gates each requested flash (levels NORMAL, REDUCED, PHOTOSENSITIVE from the comfort settings); `FlashMonitor` measures drawn luminance against the W3C flash rule.

Status: **Partly built**: the retro look (S4.5: `psx_material.gdshader`, `PsxMaterial`, `RenderSettings`, `GlowDriver`) and the flash limiter and monitor (S4.7) are Done. The distortion stack and telegraph overlay are **Built** (S4.6, reviewed): `DistortionStack` with `distortion.gdshader` (layer 10), `DistortionMixer` (comfort scales and the 20% warp and ghosting mask while a telegraph is open), `DistortionParams`, and `TelegraphOverlay` (layer 15, glow moves only). Ghosting is carried but not drawn (needs the feedback buffer). The Dread Director fills the channels in the fights (S4.F1), and since S4.F2 (waiting for review) `RetroDresser` puts the retro material on the fight's meshes, following the display settings; the shader does not snap in the shadow pass. `PsxGlowBinding` and `FlashLimiter` are not used in fights yet.

### 10.4 Haptics

Patterns per event (light tap, heavy thump, critical double hit, deflect crisp click, guard crackle), intensity scaled by damage, heartbeat rumble at low HP, started within 25–75 ms of the matching sound (B2). Uses `Input.start_joy_vibration`. `HapticPatterns` holds the patterns (also a climbing grip rumble and a colossus footstep by distance), `HapticPlayer` plays them and returns motor levels (pure logic, comfort settings applied), `HapticsDirector` listens to `EventBus.hit_resolved` and drives the pads.

Status: **Built** (S4.8, reviewed); in the playable fights since S4.F2 (waiting for review). Climbing and colossus footsteps still have to call it.

## 11. Story

### 11.1 Run structure

- `RunConfig`: the run lengths the player can pick at the start of a run, [13, 17, 23, 29], like a difficulty setting, and the default (D-24 revised).
- `RunPlan` (pure): playthrough index, length, run seed, ordered list of defeated bosses, failed attempts per boss, the open fight, outcome (`complete` or `abandoned`), progress p. A defeat is another attempt, not the end of the run (D-46); each boss at most once per run.
- `RunSession` (`RefCounted`) starts, saves (after every change), resumes and ends a `RunPlan` through a `SaveStore` and signals `started`, `boss_defeated` and `ended`; the autoload `RunService` forwards them to `EventBus.run_started`, `boss_defeated` and `run_ended`. `begin_encounter`/`finish_encounter` are what the transition flow (S5.4, S5.10) calls; `encounter_seed` gives the fight's seed.
- Roster validation: the roster must exceed the longest run (≥ 30 bosses for the current lengths).
- Content scale for reference: 30 bosses give 870 one-way transitions; a 13-boss run shows 12 of them, a 29-boss run 28.

Status: **Built** (`RunConfig`; `RunPlan`, `RunSession` and `RunService` in S5.1; an unreadable profile is left as it is, S5.F1). The order of a run is `RunFlow` (`src/narrative`, S5.10, D-54), played with placeholder content by `RunDemo` (waiting for review).

### 11.2 Narrative model

- `WorldState`: run variables, profile variables (persistent), and derived facts (current boss, defeated set, last outcome, playthrough).
- `Predicate`: FLAG, VAR_COMPARE, BOSS_DEFEATED, BOSS_OUTCOME, CODEX_SEEN, TAGS_SHARED, PLAYTHROUGH_AT_LEAST, PROGRESS_AT_LEAST, CHOICE_MADE, plus ALL, ANY and NOT composites.
- `Storylet`: id, kind (RESOLUTION, BRIDGE, INTRO, INTERSTITIAL, ENDING), applies-to (boss ids or a pair), requirements, salience (defaults to the number of requirements), priority, repeat policy (ONCE_EVER, ONCE_PER_RUN, ALWAYS), sequence, effects, choices.
- **Transition composition** (`TransitionDirector`): resolution(A, outcome) + bridge(A → B) + intro(B, context). The bridge is bespoke if a matching storylet exists; otherwise a `BridgeTemplate` is chosen by the tags and motifs A and B share (F8 supplies relation types: shared victim, shared object, cause and effect, mirror, predator and prey, contamination) and filled with both bosses' names and motifs.
- **Next-boss candidates**: from the remaining roster, score = relation strength(A, B) + unseen-pair bonus + pacing constraints (tiers, set pieces at fixed positions) + seeded noise. The top 2–3 become the transition's choices; which choice leads where is hidden but learnable across playthroughs.
- **Codex** (persistent): storylets seen, pairs seen, choices made, endings reached, per-playthrough history.

Status: **Partial** (S5.2, S5.3, S5.9): `WorldState` and `Predicate` (all kinds above plus DEVICE_FOUND and DEVICE_USED, D-47) are Built in `src/narrative`. `Storylet`, `StoryletEffect` and `StoryletSelector` are Built (S5.3, D-50): priority, then salience, then specificity, then a seeded pick; a storylet's choices are steps of its sequence. The codex record is Built (S5.9, D-52): `Codex` keeps the keys above, the profile variables and a history per run in the `profile` save, and `CodexRecorder` writes it from `EventBus`. `TransitionDirector`, `TransitionPlan`, `BridgeTemplate` and `BossCandidate` are Built (S5.4, D-53): a bespoke bridge beats a general one inside a priority tier, templates fill pairs with no bridge, next-boss candidates are scored and seeded as above. The codex screens are Planned. A7 may still tune selection. The placeholder run (S5.10) uses all of it with code-built content (`PlaceholderStory`, `PlaceholderRoster`).

### 11.3 Sequencer

An await-based runner for `CinematicSequence` resources (D-19). Step types: Wait, WaitForInput, PlayAnimation, MoveActor, Face, CameraShot, CameraShake, Panel, Line, Choice, Branch, Label, Jump, Audio, Music, Presentation, SetFlag, Emit, Damage, Prompt, Parallel, TimeScale. Steps resolve actor and anchor references by name, so the same sequence works anywhere (specials use the combat anchor). Each step declares whether it can be skipped. Text uses translation keys.

Status: **Partial** (S3.6): `Sequencer` (`src/cinematic/sequencer.gd`) and `SequenceStage` are Built, with the combat steps Wait, CameraShot, PlayAnimation, MoveActor, Damage (brace reduction and a lethality check that jumps to a label or ends the sequence), Prompt, TimeScale, Parallel, Label and Jump (optionally on a prompt result), plus the v2 steps DeviceState, MotionTrack and Climb (attach or detach). The sequencer is driven by `tick(dt)`; each chain of steps keeps a time cursor, so a step that follows a wait starts on the same tick and lengths do not drift. A step with `wait_for_completion = false` runs beside the chain and the sequence ends when it does. Skip ends skippable steps at once but still applies their end state (moves land, damage is dealt); prompts are not skippable by default. `abort(reason)` is idempotent: it releases time-scale requests and the prompt, calls `SequenceStage.finish()` and emits `finished` once, and wakes every waiting step so nothing stays connected. The combat stage that carries steps out on fighters and the camera comes with S3.7; the story steps (WaitForInput, Face, CameraShake, Panel, Line, Choice, Branch, Audio, Music, Presentation, SetFlag, Emit) are Built in S5.5 (see below); comic pages show them through `ComicStage` (S5.6).

Story steps (S5.5, **Built**): `press(action)` advances a Line, Panel or WaitForInput (or `hold` and `timeout` seconds pass, or a skip); `choose(index)` answers a Choice, which stores the answer (`Sequencer.choice(id)`), sets the option's flag, calls `SequenceStage.record_choice` and jumps to the option's label. Branch reads a flag (the sequence's own SetFlag first, then `SequenceStage.get_flag`) or an earlier choice. Presentation modes the sequence left on are switched off when it ends. A choice has no skip unless it has a default.

### 11.4 Comic panels

`ComicPresenter`: a page of panel rectangles with reveal transitions (fade, slide, page-turn, bleed), parallax layers, a line-boil shader (UV jitter at 8–12 fps), live 3D panels through `SubViewport`, speech balloons with automatic fitting, sound-effect lettering, and hidden-collectible hotspots. Panels can carry choices.

- Data: `ComicPageDef` holds `ComicPanelDef`s (rect as page fractions) with layers (parallax depth), an optional live scene, balloon slots per speaker, lettering and hotspots.
- `ComicPresenter` draws one page: revealed panels stay, earlier ones dim, a new page turns or fades the old one away. It only reports (`action_pressed`, `skip_requested`, `choice_selected`, `hotspot_found`); `ComicStage` connects it to a `Sequencer`.
- Balloons fit their text: the font shrinks to a floor, then the balloon widens, then grows taller. Text and the floor follow `captions/size`; speaker names follow `captions/speaker_names`.
- Comfort: line boil scales with `comfort/distortion` × `comfort/warp`, parallax with `comfort/camera_shake` (D-49).

Status: **Built** (S5.6), with placeholder pages and no content pages; the placeholder run opens them through `StoryComicStage` (S5.10). Art direction pending A8 and F6.

### 11.5 First-person path scenes

`RailScene`: a `Path3D` with a `PathFollow3D` camera at a capped speed, limited look (yaw and pitch ranges, no roll), gaze interaction by raycast with a dwell time, choices made by looking at or selecting objects, and collectible hotspots found by looking.

Status: **Built** (S5.7, D-51): `RailSceneDef` data in `src/data/rail`; `RailView`, `RailMotion`, `RailLook`, `GazeTracker` and `RailHud` in `src/presentation/rail`; `RailStage` and `RailScene` in `src/cinematic`; the `TravelStep` sequence step. The gaze is a ray against each object's sphere (nearest wins) plus a world-layer ray-cast so walls hide things. Speed is capped at 2.5 m/s. The placeholder run opens one half way, through `StoryRailStage` (S5.10).

### 11.6 Presentation modes

`PresentationMode` presets (flashback, dream, hallucination, delusion) bundle post-processing values, audio filters, panel styling and UI style; sequences switch them on and off.

Status: **Built** (S5.8, D-48): `PresentationMode` resources in `content/presentation/`, `PresentationModeController` (fades and order-free blending), `PresentationModeDirector` (feeds `DistortionStack.overlay` and `AudioDirectorCore.set_muffle_floors()`). The sequence step (S5.5) reaches it through the story stages (S5.10); panels and UI do not read `PresentationLook` yet.

## 12. Meta

### 12.1 Hidden power

A rank that rises by one per boss defeated. Player multipliers follow the rank N (provisional: damage × (1 + 0.045N), max HP × (1 + 0.03N)) and carry most of the balance against boss scaling. Shown only on the pause screen under an in-world name (F9 decides the name).

### 12.2 Achievement engine

- `AchievementDefinition`: id, title and description keys, criteria, scope (FIGHT, RUN, PROFILE), hidden flag, rewards, tags.
- Arity rule (D-20): the number of criteria k sets `min_playthrough` = k, so 2-criteria achievements appear on the second playthrough, 3-criteria on the third, and so on.
- `Criterion` kinds: EVENT_COUNT (event, filters, count), STAT_THRESHOLD, SEQUENCE (events in order), NO_EVENT (for example no damage taken in a fight), PAIR_SEEN, CHOICE, COLLECTED (set or tag count), BOSS_ORDER (A before B in a run), CUSTOM (registered callable).
- Evaluation is incremental: trackers listen to `game_event`, and fight and run trackers reset on scope end. Progress persists in the profile.

### 12.3 Collectibles and sets

`CollectibleDefinition` (id, kind, tags such as boss ids and motifs, placement hint, reward). `CollectibleSet` (id, a query over tags, count, bonus). Placement slots live in arena traversal segments, comic panels and path scenes.

### 12.4 Rewards

`Reward` types: points (in-world currency), stat modifiers (add or multiply), unlocks (skills, special variants), healing upgrades (charges, potency).

### 12.5 Platform mapping

A `PlatformAchievements` interface with a null backend; a Steam backend through GodotSteam later. A mapping table picks a curated subset (Steam caps games below Valve's confidence metric at 100).

Status for section 12: **Planned** (P6). Pending A9, F9 and F10.

## 13. User interface

- HUD: player HP with regain segment, stamina, meter with staleness pips, heal charges; boss HP (bar, diegetic or hidden per D-26) and posture; brace and resonance prompts; captions.
- Pause screen with the hidden-power readout.
- Debug overlay: hitboxes and hurt capsules, action windows timeline, input buffer, meter staleness, boss brain state, dread channels.

Status: **Partial**: debug overlay and hit-volume wireframes are Built (`DebugOverlay`, `DebugDraw`); the combat HUD is Built (`CombatHud`: player HP with regain, stamina, meter with staleness pips, heal charges, boss HP and posture honouring `gameplay/boss_vitals`, timed button prompt, or a held one with a progress bar for arena devices (`hold_prompt`, S3.15b), both with an optional caption and by default in the lower third, below the player (S3.15c); up to three stacked boss rows, or one shared row whose HP is the group's sum and whose posture is the member closest to breaking, via `bind_bosses`); the rest arrives with P6.

## 14. Settings and accessibility

Settings groups: audio (bus volumes), display (resolution, retro scale), comfort (camera shake scale, distortion intensity per channel, flash reduction, photosensitivity mode, FOV), gameplay (boss vitals display, hold-or-toggle guard), captions (on, size, background), controls (remaps). Defaults favour comfort; the horror comes from content, not from punishing settings.

Status: **Built** (service, defaults and persistence; S4.10 the menus): `SettingsMenu` in `src/ui/menus/` with tabs for audio, display, comfort, gameplay, captions and controls (remapping with swap rules in `RebindModel`), built from the schema so every setting has a row. Only the sandbox opens it (F10); the pause screen and title screen come with S6.5.

## 15. Tools

- `tools/headless/validate_content.gd`: runs every schema's `validate()` over `content/`.
- Crossover matrix import (CSV to data) with coverage report: which pairs have bespoke bridges, which fall back to templates (P7).
- Playthrough planner: given the roster and run lengths, plans routes that cover unseen pairs and reports the minimum runs (P7).
- `tools/balance_sim.sh` (S3.11, D-38): headless fights of a scripted player bot (`PlayerBot`) against the placeholder bosses in the real `CombatSimulation`, by boss and boss index, to check time to kill, specials per side, meter cadence and damage taken. `BalanceFight` plays one fight and `BalanceReport` averages the seeds. Abstract Monte Carlo models (the first idea) are not needed: whole fights run headless.
- Bot playtests (S3.16): `capture.sh --scenario=fight_<boss>` (duelist, giant, sister, colossus, crawler) lets the same bot fight a boss in its arena through the real `EncounterPresenter`, `SpecialDirector` and HUD (`BotFightDriver`), saving a frame every 0.5 s of game time and at key moments, and `FightLog` writes `tests/output/fights/<boss_id>.json` with the numbers and the rule breaks seen (no telegraph, a first active frame under 0.12 s, a hit without wind-up, a fighter stuck for 3 s). Fight scenarios run with `--fixed-fps 60`.
- `tools/dev/static_check.py` (Python, development only): GDScript parse check, engine-API cross-check against the class reference, and project rule checks (D-02, D-23).
- `tools/headless/export_placeholders.gd`: saves the code-built placeholder moves and stats as editable `.tres` files under `content/placeholder/`.

Status: static check, placeholder exporter, balance simulator and bot playtests (S3.16) **Built**; content validator **Built** (initial); others **Planned**.

## 16. Testing

- `tests/test_runner.tscn` runs every `tests/unit/test_*.gd` and `tests/integration/test_*.gd` script. Each extends `TestCase` and defines `test_*` methods with assertions. The runner prints a summary and quits with exit code 1 on any failure.
- Run locally: `tools/run_tests.sh` (or `tools/run_tests.ps1`) imports the project, runs the suite headless and fails if the log contains script errors.
- Unit tests cover the logic classes; scene-level integration tests (player versus dummy for N seconds with scripted inputs, deterministic results) arrive with P1b.

Status: **Built** (runner and logic tests).

## 17. Performance targets (initial, to verify on hardware)

60 fps on a Steam Deck-class device: 3D internal resolution about 1/3 of output; at most 60 bones for the player and 120 per boss, one or two bosses on screen; at most two full-screen post passes; at most 48 simultaneous voices with the native backend; under 300 draw calls per frame. A1 found no published Deck numbers, so these are starting budgets for profiling.

## 18. Open questions and research hooks

| Topic | Waiting on | Default until then |
| --- | --- | --- |
| Audio middleware | A5, C4 | Native backend behind the AudioDirector API |
| Distortion fairness and safety limits | A6, C17 | Fairness mask and flash limiter as in section 10 |
| Transition selection at 870+ pairs | A7, F8 | Section 11.2 composition with template bridges |
| Panels and path scenes | A8, F6 | Section 11.3–11.5 |
| Progression curves and persistence | A9, F9, F10 | Section 12 with provisional curves |
| Run length policy | Your confirmation of Q14 | Lengths by playthrough: 13, 17, 23, 29 |
| Asset pipeline and AI placeholders | B3 | Code-generated placeholders |
