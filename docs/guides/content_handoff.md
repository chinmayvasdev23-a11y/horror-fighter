# Content handoff guide

What the finished game needs beyond this codebase, and where each piece plugs in. This guide grows with each build phase; sections for systems not yet built say so and point to the design.

## Bosses (combat built in P1-P3)

For each boss:

1. A `BossDefinition` resource in `content/bosses/<boss_id>/` (see `docs/guides/data_authoring.md`).
2. Its moves as `ActionDefinition` resources (one per attack), each with a telegraph.
3. A rig and animations. Until art exists, the mannequin factory and procedural clips (P2) stand in. Real rigs need sockets for weapon base and tip, the lock-on points and the hurt capsule bones, named as in the definition.
4. An arena scene (and a second one if a phase moves elsewhere), with spawn markers, a combat anchor for specials, and collectible slots on traversal routes.
5. Specials: an opener action plus full, snap and finisher sequences.
6. Tags describing the boss's fears, motifs and folklore roots; the story system uses them to connect bosses.
7. A dread profile id and music state per phase (P4).
8. Scale tier, height and body type (D-29, D-34); for colossi, climb zones, lock points and motion tracks (D-30); breakable parts; the arena's devices (D-31); and, for fights with several enemies, an `EncounterDefinition` (D-32).

The roster needs at least 30 bosses for runs of 13, 17, 23 and 29 (each run is a subset).

## Story (framework in P5)

Fiction is written as data: storylets (resolution of the boss just defeated, a bridge to the next, an introduction), choices, comic pages and first-person scenes, all as sequences of steps run by the sequencer. Bespoke bridges cover chosen boss pairs; every other pair falls back to templates filled from the two bosses' tags. Research A7 and F8 define the selection details. The format will be documented here when P5 lands.

## Audio (framework in P4)

Sounds are posted as named events with parameters, so the same names work with the built-in backend and, later, Wwise or FMOD. Each event lists its streams, bus, pitch variation and parameter bindings. Placeholder synthesised sounds (heartbeat, drone, riser, wind, whispers) cover the dread layer until real audio exists.

## Art

Low-poly 3D in the N64/PS1 style: the 3D scene renders at 1/2 or 1/3 resolution with nearest-neighbour upscaling (`display/retro_scale`), with a retro material (`src/render/psx_material.gdshader`: vertex snapping, optional affine textures, dithering, colour quantisation, distance fade, optional glow; see `PsxMaterial`) that art is drawn for from P4 on. Placeholder rigs are built in code, so art can arrive boss by boss.

## Progression (framework in P6)

Achievements, collectibles, sets and rewards are data. An achievement with k criteria appears from playthrough k. Names and in-world framing come from research F9 and F10.
