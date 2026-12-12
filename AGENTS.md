# Working on this project

Rules for anyone editing the code, human or AI. Read this before changing anything; the reasons behind most rules are in `docs/decisions.md`.

## Facts

- Engine: Godot 4.7.2 (stable) API, kept forward-compatible with 4.8. Never use a 4.8-only class without a `ClassDB.class_exists()` check (D-01).
- Language: GDScript with static types everywhere (D-02).
- The Godot project root is the repository root.
- Layers, lowest first: foundation (`src/core`, `src/data`, `src/save`, `src/settings`), simulation (`src/combat`, `src/ai`, `src/run`), presentation (`src/animation`, `src/camera`, `src/audio`, `src/render`, `src/presentation`, `src/ui`), story (`src/narrative`, `src/cinematic`), meta (`src/progression`). Lower layers never call upper layers; upper layers listen to `EventBus` signals or to signals on the objects they own.
- Simulation logic lives in `RefCounted` classes that take their dependencies as arguments, so tests can build them without a scene tree. Nodes are thin wrappers.

## Before you hand back a change

1. `python3 tools/dev/static_check.py` must report 0 errors. It parses every script, checks engine API names and argument counts against the 4.7.2 class reference (`tools/dev/api_index.json.gz`), and checks the project rules below. Install its parser once with `pip install "gdtoolkit==4.*"`.
2. `tools/run_tests.sh` (or `tools\run_tests.ps1` on Windows) must pass. In the Claude workspace, download the official Godot 4.7.2 Linux build from the godotengine/godot GitHub release page and run `GODOT=<binary> tools/run_tests.sh`. It imports the project, runs every test headless, fails on any script error in the log, and validates `content/`.
3. Update `docs/plan/build_plan.md` (task status), `docs/technical_design.md` (status line of the section) and, for a new decision, `docs/decisions.md`.

## Scheduled runs

Builder, reviewer and Godot-watch runs follow `docs/automation/runbook.md`. Only the reviewer (or the owner) merges pull requests, under the rules in the runbook's "Reviewer merges". `tools/ci/setup_workspace.sh` prepares a fresh workspace; `tools/ci/capture.sh` renders screenshots with software graphics (add a scenario in `tools/ci/capture.gd` for anything new that can be seen, and look at the sheets `tools/ci/contact_sheet.py` makes). `docs/automation/gates.md` holds the milestone gates and the pause switch.

## Looking things up

Godot developers discuss engine behaviour openly. Before relying on how the engine behaves (modifiers, physics, rendering, audio, import), search the official docs, godotengine GitHub issues and pull requests, and the Godot forum. Most posts target 3.x or early 4.x: check the version, then confirm with the static check and a test run. Copy code only under a compatible licence, with the source in a comment. Record lasting findings here or in the step's card, with the link.

## GDScript rules

- Type every variable, parameter and return value. Values read from a `Dictionary`, an `Array` or a `Variant` need an explicit type (`var x: float = d["x"]`); `:=` on a Variant is an error in this project's settings.
- Never write a bare string as a comment (`"""text"""` on its own line). Godot 4.8 rejects it. Use `#`.
- A method that overrides a typed method must return a value of that type on every path (4.7 change).
- Deep copies of resources use `duplicate_deep()` (4.5 change).
- Do not name methods after global functions (`randf`, `print`, `str`...). The static check warns.
- Do not name an enum after a global enum (`Side`, `Error`, `Key`...). `enum Side` in a class made 4.7.2 reject `StrafeGoal.Side` as "Side"; the static check does not catch it.
- Do not give a parameter, local or loop variable the name of a member of the class, a project base class or the engine base class (`fade_time` beside a `fade_time` property, `to_local` or `global_basis` in a `Node3D`). Godot prints a warning on every script reload; the static check reports it as an error.
- Cast ints to enums with `as` (`int(x) as Key`).
- In a `RefCounted` class, connect signals of objects it owns to bound methods, not to lambdas that use `self`: such a lambda keeps a strong reference and the cycle leaks.
- Constants holding arrays use `const NAME := [...]`; avoid typed or packed array constants.
- `Control.position` is in the parent's coordinates, not relative to the anchors. To pin UI to a screen edge, add the children first, then call `set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, margin)`.
- JSON stores every number as a float. Convert with `int()` when reading integers back from saves or settings.
- Player-facing text goes through translation keys (`tr()`); no literal UI strings in gameplay code. Every new key gets an English line in `locale/en.po`; a key without one shows on screen as the raw key.

## Game rules the code depends on

- Combat runs at a fixed 60 Hz. Author every time in seconds (D-03).
- Hit-stop and slow motion use the fighter's `CombatClock`. Never write `Engine.time_scale` directly; ask `TimeService` (D-03).
- Combat windows (active, cancel, armour, invulnerable, defence, rotation, warp) are data in `ActionDefinition`. Animation method tracks may only fire cosmetic cues, and every cue must check the current action id (D-12).
- Gameplay randomness goes through `DeterministicRng` seeded from the run; presentation randomness uses a separate generator (§3.4 of the technical design).
- Every boss attack needs a readable telegraph: no static wind-up hold over 0.9 s without an escalating charge, at least 0.12 s of visible forward swing (D-17). `ActionDefinition.validate()` enforces it.
- Distortion effects must never hide a telegraph (D-22).
- A spatial shader that moves vertices on a screen grid (vertex snapping) must skip it in the shadow map (`!IN_SHADOW_PASS`): snapping there is as coarse as the whole shadow distance and tears the shadows (found in S4.F2). Test a new material in a scene whose light casts shadows.

## Files written outside the editor

- `.tscn` and `.tres` files written by hand or by a tool carry no `uid=` in their header and no `load_steps`. The editor assigns UIDs on first open; commit the `.uid` sidecar files it creates.
- Never copy a `uid=` header from another file. The static check reports duplicate UIDs.
- Prefer building placeholder content in code (`src/placeholder/`) and exporting it with `tools/headless/export_placeholders.gd` over writing large `.tres` files by hand.
- Never pass an array literal straight to a parameter typed `Array[T]`; build a typed local first (`var list: Array[T] = [...]`) or type the parameter as `Array`.
- A class must not hold a typed array of its own class (`Array[Predicate]` inside `Predicate`): the script then references itself and 4.7.2 reports "1 resources still in use at exit" for it on every run (found in S5.2 review). Type the member with the base class (`Array[Resource]`), cast each element with `as`, and fill it with `assign()`.
- To replace an actor at runtime, `remove_child()` its body before `queue_free()`, so its `CombatActor` unregisters before the new one registers under the same id.
- Script constants are not properties: `node.get("CONST")` returns null. Use `get_script().get_script_constant_map()`.
- Skeleton modifier order on a mannequin: `DeadBlendModifier`, `ReactionLayerModifier`, surface or leg IK (or the serpent chain), `AngularLimitModifier`, then the uncanny layers. `MannequinSetup.attach()` builds it; follow it when adding modifiers.
- Modifier output (IK, serpent chain, flinch, uncanny layers) exists only while the skeleton updates; Godot restores the unmodified pose after `skeleton_updated`. Read final bone poses through `SkeletonSockets` (it copies them in that signal) or inside the signal, never with `get_bone_global_pose()` at some other time.
- A clip library for a body that lacks some bones goes through `ProceduralClips.build_library_for(skeleton, ...)`, which drops tracks for missing bones; an unresolved track is an error in the log.

## Physics interpolation

`physics/common/physics_interpolation` is on. Move bodies in `_physics_process`. Cameras follow in `_process` using `get_global_transform_interpolated()` on their target and set their own `physics_interpolation_mode` to off. After teleporting a node, call `reset_physics_interpolation()`.

## Tests

- Tests live in `tests/unit/test_*.gd` (logic, no scene tree needed) and `tests/integration/test_*.gd` (scenes, may `await`). Each file `extends TestCase` and defines `test_*` methods; `before_each()` and `after_each()` are optional.
- A test that makes no assertion fails.
- An integration test that adds a scene removes it with `get_parent().remove_child(node)` before `queue_free()`. A scene left in the tree until the frame ends keeps its `CombatWorld` in the group, and the next test's actors can register with it.
- Run one area with `tools/run_tests.sh --filter=meter`.

## Content

- Data lives in `content/` as `.tres` resources. Every schema has `validate()`; `tools/headless/validate_content.gd` runs them all (it also runs as part of the test script).
- See `docs/guides/data_authoring.md` for units, conventions and typical numbers.
