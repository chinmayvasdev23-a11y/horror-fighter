# Data authoring guide

How to author moves, bosses and specials. Everything here is a Godot Resource you can create in the editor (right-click in the FileSystem dock, New Resource, pick the class) or build in code. Run the content validator after editing (`tools/run_tests.sh` runs it).

## Conventions

- **Time** is in seconds on the action's own clock, from 0 at the first frame. The simulation ticks at 60 Hz, so one frame is 0.0167 s; 3 frames = 0.05 s, 18 frames = 0.3 s.
- **Space** is metres, in the actor's local frame: forward is -Z, up is +Y, right is +X.
- **Angles** in sweeps are degrees around +Y with 0 = forward; positive turns toward the actor's left. A right-to-left swing goes from -70 to +70.
- **Ids** (`action_id`, `boss_id`, `special_id`, `sequence_id`) are lowercase with underscores and unique within their kind.
- **Text** shown to players is a translation key (`display_name_key`), never the text itself.

## A move: `ActionDefinition`

| Field | Meaning | Typical values |
| --- | --- | --- |
| `action_id` | Unique id; also the animation name unless `animation` is set | `wraith_sweep_1` |
| `category` | Meter category: LIGHT, HEAVY, DASH, THROW, TOOL; or SPECIAL, DEFENSIVE, UTILITY, MOVEMENT (no meter) | |
| `tags` | What the move is, for cancel rules: `light`, `heavy`, `dodge`, `deflect`, `special`, `heal` | |
| `total_duration` | Full length before recovery extensions | light 0.5-0.8, heavy 0.9-1.4 |
| `whiff_recovery_add` | Extra recovery when the move hits nothing | 0.05-0.2 |
| `block_recovery_add` | Extra recovery when blocked or deflected | special openers: 0.3 (= -18 frames) |
| `active_windows` | When the hit volumes of a hit group are live | light 0.05-0.12 long |
| `cancel_windows` | When the move can be cancelled, into which tags; `hit_confirm_only` for hit-confirm | |
| `armor_windows` | Hyper-armour (poise bonus, damage reduction) | special openers: from frame 8 (0.133 s), 25% |
| `invuln_windows` | FULL, LOWER_BODY, GRAB, PROJECTILE; `perfect_until` marks the perfect-evade part | dodge 0-0.22, perfect to 0.16 |
| `defense_windows` | DEFLECT or GUARD | deflect 0-0.18 |
| `rotation_tracks` | Turn-rate cap while tracking the target | 90-360 deg/s during wind-up, 0 when active |
| `warp_windows` | Motion warping toward the target | lunges: max 3-6 m, switch off at 120° |
| `fx_cues` | Cosmetic cues (sound, effects, camera, rumble) at a time | |
| `sweeps` | Hit volumes, one or more per hit group | see below |
| `payload` | Damage and properties | see below |
| `freeze` | Hit-stop and hitstun | `FreezeConfig.light/heavy/finisher` |
| `telegraph` | How the attack announces itself | see below |
| `stamina_cost`, `meter_cost` | Spent when the move starts | dodge 14, special 100 |
| `root_motion`, `move_speed`, `move_direction` | Movement during the move | |
| `branch_markers` | Times where a boss may chain into a follow-up | |

`validate()` rejects windows outside the duration, active windows without a sweep, hit-confirm cancels on moves that cannot hit or deflect, perfect windows that outlast their invulnerability, and telegraphs that break the readability rules.

## Hit volumes: `SweptVolume`

A capsule (two points and a radius) swept between ticks, so fast swings never pass through a target.

- **SOCKETS**: the capsule runs between two named sockets on the rig (`weapon_base`, `weapon_tip`). Use once real animation exists.
- **ARC**: a horizontal swing around the actor, from `start_angle_deg` to `end_angle_deg`, between `inner_radius` and `outer_radius`, at `height` (moving to `end_height` for diagonal swings).
- **THRUST**: a stab; the tip travels from `start_offset` to `end_offset` and the capsule trails it by `blade_length`.
- **SLAM**: an overhead strike pivoting at `height`, angles are elevation (90 = straight up, 0 = level).
- **SHOCKWAVE**: a ring along the floor growing from `inner_radius` to `outer_radius`; anything whose lowest point is above `height` (a jump) avoids it.

`max_hits` and `rehit_cooldown` control multi-hits (a spinning attack that hits three times: `max_hits` 3, cooldown 0.12-0.18). `ease_curve` shapes the swing's speed (above 1 starts slow).

## Damage: `HitPayload`

| Field | Meaning | Guidance |
| --- | --- | --- |
| `hp_damage` | Health damage before multipliers | |
| `posture_damage` | Posture damage on hit; deflecting it deals 1.5x to the attacker | |
| `poise_damage` | Compared with the target's armour poise | |
| `guard_stamina_cost` | Stamina the defender loses when guarding | |
| `chip_ratio` | Share of HP damage taken through a guard (recoverable) | 0.1-0.3 |
| `height` | HIGH, MID, LOW (LOW is avoided by hops) | |
| `tier` | LIGHT, HEAVY, CRITICAL reaction | |
| `deflectable`, `guardable`, `is_grab`, `is_projectile` | What can stop it; grabs cannot be guarded | |
| `knockback` | Metres, scaled by the target's mass | |

## Hit-stop: `FreezeConfig`

Light 0.05 s, heavy 0.1 s, finisher 0.183 s; block-stop 0.067 s. When the player is hit, their freeze is held between 0.083 and 0.117 s. Repeated hits in one action shrink hit-stop by `multihit_decay` each. Hitstun shrinks 30% per hit landing within 0.5 s of the previous one (criticals excepted).

## Telegraphs: `TelegraphCue`

Every boss attack needs one. `lead_time` is how long before the first active frame the attack is readable; `static_hold` (a frozen wind-up pose) may not exceed 0.9 s unless `escalating_charge` is set; `forward_swing` (visible motion just before impact) must be at least 0.12 s. `danger` (NORMAL, HEAVY, PERILOUS, SPECIAL) picks the visual and audio tell. While a telegraph is open the dread effects step back so the attack stays readable.

Typical wind-ups: normal attacks 0.3-0.6 s of anticipation; boss special openers 0.55-0.7 s.

Readability (D-33): `glow` (off by default) turns on the emissive highlight and the telegraph overlay for this move. `strength` (0-1, default 1) says how readable the wind-up is meant to be: at 0.5 the uncanny motion only fades to half before the hit instead of stopping. Use it for a few deliberately hard-to-read moves; the timing rules above still apply to every move.

## Bosses: `BossDefinition`

- `stats` (`CombatantStats`): HP, stamina, damage scales, mass class, heal charges, posture, meter and defence settings.
- `phases` (`BossPhaseDefinition`): the first starts at `entry_hp_pct` 1.0; each later phase starts at a lower threshold. A phase holds its move pool, idle gaps, enrage, reaction policy, distortion profile, music state, and optionally a transition sequence and an arena swap.
- `move_pool` entries (`BossMoveEntry`): the move, the distance band and angle where it fits, a weight, a cooldown, how many times in a row it may repeat, the minimum run tier, and follow-up branches (`BranchRule`) evaluated at the move's branch markers.
- `branches` (`BranchRule`): `marker_index` picks one of the move's `branch_markers`; when its `condition` holds there, the boss chains into `next_action` with `probability`. Rules are tried in the order written and the first success wins, so put the special cases above an ALWAYS rule. DISTANCE_BAND reads `min_value` to `max_value` in metres; ANGLE_OVER reads them as degrees off the boss's forward, 0-180, either side. PLAYER_BEHIND is 120° or more. PLAYER_DODGED_LEFT, RIGHT and BACK are the player's own directions while facing the boss: a player who dodges left goes to the boss's right. DEVICE_STATE needs `device_id` and `device_state`, PART_BROKEN a `part_id` of this boss, ACTOR_DOWN an `actor_key` of the encounter.
- `move_pool` tags the scorer reads (`BossMoveEntry.tags`): `gap_closer` (boosted when the player is far), `punish` (boosted while the player heals, casts or is otherwise exposed), and `vs_climbing`, `vs_overhead`, `vs_device` for moves made for one situation: they are never picked outside it. Distance and angle still apply, so give a shake-off move a wide band and `max_angle_deg` 180. A move scores less, down to 0, up to 1.5 m outside its distance band, and nothing outside its angle.
- `specials`, `lock_on_sockets` (several on giants, lower limbs flagged), `hurt_capsules` (with region multipliers such as a weak head), `actor_scene`, `arena_scene`, `dread_profile_id`, `vitals_display`, `override_fixed_tier` (pins a set-piece boss to one moveset tier), `intro_sequence`, `defeat_sequence`, and `tags` (fears, motifs and folklore roots used by the story system).
- `reaction_policy` (`ReactionConfig`), the fairness gates: `punish_delay` (seconds into a heal or cast before the boss can see it, 0.25), `punish_base_chance` (0.3), `punish_ramp` (added for each earlier time, 0.25), `vision_cone_deg` (full width, 140) and `requires_line_of_sight`. A player action tagged `heal` or `cast` leaves the player open to `punish` moves.

Version 2 fields (D-29 to D-35):

- `scale_tier` and `height` (metres): S 2.3-2.7 m, M 3.6-7.2 m, L 9-21.6 m, XL 27 m and up (1.3-1.5x, 2-4x, 5-12x and 15x the player's 1.8 m). The validator rejects a height outside its tier.
- `body_type`: HUMANOID, LONG_LIMBED (can crawl on walls and ceilings), GIANT, FLOATING_ROBED, MANY_ARMED or COLOSSUS. It picks the placeholder mannequin.
- `climbable` (XL only, default true): a climbable colossus needs `climb_zones`. Each `ClimbZoneDef` is a box on a bone (`offset`, `half_extents`), with `grip_cost` (stamina per second, about 8), `shake_resistance` (1 = normal), `rest_spot`, `connects` (zone ids) and an optional `weak_point_region` (a hurt-capsule region reachable from the zone). `MannequinFactory.climb_zone_defs()` gives a starting set for the placeholder colossus.
- Lock points (`lock_on_sockets`): XL bosses need at least two. A point can name a bone, be limited to some phases (`enabled_phases`), carry a `priority`, and belong to a part (`part_id`, with `disable_when_broken`). When the player locks on, the best-placed boss is chosen first, then its highest-`priority` point (leave every point at 0 to let distance and screen position decide). When a point is disabled mid-lock, the lock moves to the same boss's highest-priority remaining point, the nearest on ties. The camera frames the lock by the boss's `scale_tier`, so set the tier honestly: an XL boss gets the wide pull-back.
- `parts` (`BodyPartDef`): `part_id`, `max_hp`, `main_damage_share` (how much of a hit on the part still reaches the boss's HP, 0-1), `disable_capsules_on_break`, `break_effect_id`. Hurt capsules join a part with `part_id`.
- `arm_groups` (`ArmGroupDef`, many-armed bosses): `group_id`, `side` (l or r), the arm's four bones and its own `moves`. The weapon arms stay with the body.
- `motion_tracks` (`MotionTrackDef`, colossi): an animation, a length, an optional root path, and windows (`MotionWindowDef`): VULNERABLE, SHAKE_OFF (with a strength), ATTACK (with an action) and DEVICE_REACHABLE (with a device id).

## Encounters and arenas: `EncounterDefinition`, `ArenaDefinition`

- An encounter lists its actors (`EncounterActorDef`): a unique `actor_key`, the `boss_id`, a `role` (MAIN, PARTNER, SUMMON, CAPTIVE, ADD), a spawn offset, whether it spawns at the start, and an optional `shared_bar` group (same group = one HUD bar). At least one actor is MAIN.
- `end_condition`: MAIN_DOWN only for single-actor fights; group fights choose ALL_DOWN, ACTOR_DOWN (with `end_actor_key`), DEVICE_STATE (with a device and state) or SURVIVE_SECONDS. `attack_tokens` caps how many actors attack at once (default 1).
- `triggers` (`EncounterTrigger`): what a falling actor does to the others. `down_actor_key` (empty = any actor), `target_actor_key` (empty = every other one still standing), `phase_index` (move forward to that phase, -1 = none; the target boss must have it) and `enrage`.
- An arena lists devices (`ArenaDeviceDef`): `kind` (SWITCH, PULL_HOLD, BREAKABLE, COVER, COMBINE_SLOT, MOUNTED_WEAPON), `states` and `initial_state`, `hidden` with a `reveal` rule and `reveal_key`, `known_to_boss`, `contestable`, `hold_time` (PULL_HOLD needs one), `max_hp` (BREAKABLE; on a COVER, above 0 makes it breakable and needs a second state), `requires_devices` ("device_id:state") and `requires_items`, `effects` per state (`DeviceEffectDef`), and a `weapon` (`MountedWeaponDef`: ammo, reload time, HP and part damage, aim limits) for mounted weapons. The validator rejects requirements on unknown devices or states and requirement cycles.
- In the arena scene, put one `ArenaDevice` node (`src/presentation/arena_device.gd`) where each device stands, origin on the floor, with the same `device_id`. `reach` (1.5 m) is how near the player must be; `hit_point_a`, `hit_point_b` and `hit_radius` are the capsule an attack can hit (breakables and devices hidden until HIT only); `prompt_anchor` optionally names a child Node3D the prompt floats over (otherwise the lower third of the screen); turn `build_placeholder` off for real art. Devices do not move, are not solid by themselves (cover is), and a collider on the world layer around one stops sweeps that check line of sight. A COVER node is a block of `cover_size` (width, height, depth) standing on its origin: it builds its own collider, so give real art no collider of its own and do not scale the node (`hit_*` values are not used). It stops sight and attacks in every state but its last; a 1.25 m wall stops a duelist's chest-high sweep, but the boss can still see over it. `display_name_key` is the prompt's caption.
- OPEN_PATH and LIGHTING effects name a Godot node group of the arena scene as `target`. Each time the effect fires the group flips between as authored and the opposite (a group authored hidden appears), so a lever that opens and closes a door lists the effect on both states. Do not share these groups with phase swap groups.
- Arena swaps (a phase's `arena_transition`, `ArenaSwapSpec`): IN_PLACE lists `groups_on` and `groups_off`, which are Godot node groups on nodes of the arena scene. Do not set the starting state by hand: a group a swap turns on starts off, and one it turns off starts on. Use `StaticBody3D` for boundaries that come and go (not `GridMap` or CSG collision), and one `WorldEnvironment` per sky, each in its own group. STREAMED names a `target_scene` with `PlayerSpawn` and `BossAnchor` markers and a CUTSCENE `transit_sequence` (set its `nominal_duration`) or a TRAVERSAL `traversal_scene` with `PlayerSpawn` and `Exit` markers. `preload_hp_pct` should be above the phase's `entry_hp_pct`, so the scene is loaded before it is needed.
- Render distances (`shadow_distance`, `fog_depth`, `far_plane`) default from the boss's scale tier at -1. Fog depth only applies if the arena's environment has fog on.
- Mounted weapons (`MountedWeaponDef`): `ammo` (3), `reload_time` (4 s), `hp_damage` (80) and `part_damage` (120) per shot, `projectile_speed` (60 m/s), `projectile_radius` (0.12 m), `max_range` (80 m), `max_yaw_deg` (60) and `max_pitch_deg` (45) either side of rest, `aim_speed_deg` (60 per second at full stick) and `aim_assist_deg` (3; 0 turns it off). On the `ArenaDevice` node, -Z is the rest facing, `muzzle_offset` is where the weapon turns and shots leave, and `eye_offset` is the mounted camera, measured from the muzzle and turning with the aim; keep the muzzle clear of the weapon's own colliders and of world-layer geometry, or shots stop at once. Real art follows the `aim_shown` signal.

Run scaling multiplies HP (1 + 0.06N, up to 2.68x), damage (1 + 0.035N) and posture (1 + 0.03N), where N is the number of bosses already beaten, and unlocks move tiers 0-3 at N = 4, 9 and 17 (D-10 revised). Author base numbers for a boss met first.

## Specials: `SpecialDefinition`

- `opener`: an ordinary action. Player openers become active at 18-22 frames (0.3-0.37 s); boss openers wind up for 0.55-0.7 s. Armour from frame 8 at 25%, and `block_recovery_add` 0.3 so a blocked opener is punishable.
- `full_sequence` (first use in a phase or a lethal hit, 2.5-4 s), `snap_sequence` (repeats, 1.8-2.5 s), `finisher_sequence` (lethal, up to 6 s), `phase_sequences` (escalation by phase).
- `damage_share` 0.20-0.25 of the target's max HP (`low_hp_share` 0.30 while the attacker is below `low_hp_threshold`), split `confirm_split` at the first impact and the rest at the climax.
- `prompts`: BRACE windows for the player as victim (reduce damage by 25-30%), a RESONANCE window for the player as attacker (+10% posture damage).
- Clash, alignment and bypass settings: defaults follow research A4.

## Runs: `RunConfig` and `ScalingConfig`

`lengths` holds the run lengths the player can pick (13, 17, 23, 29). The roster must be larger than the longest run, so at least 30 bosses. `ScalingConfig` holds the per-boss slopes and tier thresholds above.
