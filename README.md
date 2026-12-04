# Horror Boss Fighter: core and frameworks

A horror boss-rush fighter in Godot: soulslike boss combat (deflects, dodges, posture) with fighting-game specials that play as short cinematics, low-poly 3D in the style of the N64/PS1 era, and a story told between bosses through playable cutscenes, comic panels and first-person scenes.

This repository holds the game's core systems and frameworks. Content (bosses, story, art, sound) plugs into data slots described in `docs/guides/`.

## Status

Version 0.2, 4 December 2026. Built: foundation (project settings, services, data schemas, saves, settings, test runner, static checks), the combat logic (input buffer, actions, hit detection, damage, defence, posture, special meter, hit feel, run scaling) and the combat scene layer (fixed-order combat step, player brain and input, lock-on camera, scripted training dummy, sandbox, debug views). Version 0.3 adds the run-length choice, difficulty by boss position and the combat HUD. Version 0.4 adds animation (stage 2): placeholder mannequins and clips, dead blending, motion warping, bone sockets, hit flinches, uncanny motion layers with the telegraph guard, giant rig pieces and the animation driver. Version 0.5 brings stages 0-2 up to build plan version 2 (the boss references): scale tiers, encounters with several bosses, arena devices and climb zones in the data; every body type (floating robed, many-armed with arms that act on their own, giant, colossus with legs or a serpent spine); breakable parts; wall and ceiling crawling with a drop attack; several boss bars on the HUD; and a sandbox body selector (F2) and crawl demo (F3). Next: bosses, encounters and specials (stage 3). See `docs/plan/build_plan.md`.

## Requirements

- Godot 4.7.2 (stable) editor. 4.8 should also work once it is stable; report anything that breaks.
- Python 3.9+ with gdtoolkit for the static check (development only): `pip install "gdtoolkit==4.*"`.

## Quick start

1. Open the folder in Godot (Import, select `project.godot`). The first import takes a moment.
2. Press Play. The sandbox opens: a training dummy walks up and cycles through six attacks (sweep, slam, thrust, delayed swing, shockwave, grab). It glows yellow (red for attacks you cannot deflect) while an attack winds up and flashes white while it is live. Click to capture the mouse; the controls are on screen. F1 toggles the debug readout, F2 slow motion, F3 hit volumes, F5 resets both fighters.
3. Run the tests:
   - macOS/Linux: `tools/run_tests.sh`
   - Windows: `powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1`
   - If `godot` is not on your PATH, set `GODOT` to the editor executable first, for example `GODOT=~/Godot_v4.7.2-stable_linux.x86_64 tools/run_tests.sh`.
4. Run the static check: `python3 tools/dev/static_check.py`.

The test script imports the project, runs every test headless, fails if any script error appears in the log, and validates the content folder. Exit code 0 means everything passed.

## Layout

| Folder | Contents |
| --- | --- |
| `src/core` | Services (logging, events, time, input), boot |
| `src/data` | Resource schemas: actions, windows, sweeps, payloads, bosses, specials, runs |
| `src/combat` | Combat logic: buffer, executor, hit detection, damage, defence, posture, meter |
| `src/run` | Run structure and scaling |
| `src/save`, `src/settings` | Save files and settings |
| `src/render` | Rendering setup (more in P4) |
| `src/actors` | Combat actor node, player brain, input |
| `src/ai` | Brain interface, scripted dummy, boss move scorer (the rest of the boss AI in P3) |
| `src/camera` | Camera rig, lock-on, shake |
| `src/debug` | Sandbox, debug overlay, hit-volume wireframes |
| `src/placeholder` | Code-built moves and stats used until real content exists |
| `src/animation`, `src/audio`, `src/dread`, `src/narrative`, `src/cinematic`, `src/presentation`, `src/progression`, `src/ui` | Created for the phases ahead (empty for now) |
| `content` | Game data (`.tres`) |
| `scenes` | Scenes |
| `tests` | Test runner and tests |
| `tools` | Test scripts, headless tools, static check |
| `docs` | Design, decisions, build plan, research synthesis, guides |

## Documents

- `docs/technical_design.md`: every system, built or planned.
- `docs/plan/build_plan.md`: every remaining build step, with the model assigned to each, milestones and what is done.
- `docs/decisions.md`: decision log with evidence.
- `docs/research/wave1_synthesis.md`: what the first research wave settled, conflicts and gaps.
- `docs/plan/research_plan.md`: all research still to run, with prompts and the tool route for each.
- `docs/guides/data_authoring.md`: how to author moves, bosses and specials.
- `docs/guides/content_handoff.md`: what content is needed and where it plugs in.
- `AGENTS.md`: rules for editing the code.
