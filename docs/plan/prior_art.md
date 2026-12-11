# Prior art: learning from open repositories

Added 11 Dec 2026. Nothing here is a decision. It is a rule for how builders and reviewers use other people's open-source Godot projects, plus a first list of candidates found by a quick web search (search snippets only: last-commit dates, licences and Godot versions below were **not** checked in the repositories themselves; check them before relying on any line).

## Rule (also summarised in build plan rule 5)

Before planning or building a step that has a well-known open implementation (a PS1 look, lock-on camera, behaviour trees, an audio manager), spend a few searches on open repositories and templates, in addition to docs, issues and the forum.

1. **Read for ideas by default.** Our combat runs on a fixed 60 Hz simulation with per-fighter clocks (D-03, D-27); most public templates are built on `AnimationTree` and signals, so code rarely drops in. The value is edge cases and pitfalls: what they handle that we do not.
2. **Copy only under a compatible licence.** MIT, Unlicense and CC0 may be copied, with the source URL and licence in a comment. CC-BY needs attribution in the credits. GPL, no licence, or an unclear licence: read, do not copy.
3. **Check version and age.** Note the Godot version it targets and the last commit date. Much of what exists is for 4.0 to 4.3.
4. **Prove it here.** Anything taken goes through the static check and a test run like our own code.
5. **Record it.** One line in the step's card or `AGENTS.md`: repo, licence, what was taken or learned, what was rejected and why.
6. **No new runtime dependency without a decision.** A C++ GDExtension or a plugin that our headless test setup cannot load needs a decision-log entry (D-number) first.

## Candidates by step (first scan, 11 Dec 2026)

| Step | Repository | Licence seen | Use | Notes |
| --- | --- | --- | --- | --- |
| S4.5 Retro look (#39) | MenacingMecha/godot-psx-style-demo | MIT | Compare | Godot 4 version (v2.x); snapping, affine, dithering, fog |
| S4.5 | scolastico/psx_visuals_gd4 | MIT | Compare | Global shader uniforms; fog, dithering autoload |
| S4.5 | AnalogFeelings/godot-psx | MIT | Compare | Dithering and lit shaders based on CC0 work; its README says Gouraud shading was broken on 4.x |
| S4.5 | Ultimate Retro Shader Collection (asset 2989) | MIT | Compare | Adds N64 3-point filtering and per-vertex LOD and fog |
| S4.5 | snotbane/psx_visuals | Unlicense | Compare | |
| S4.5 | Calin P's PS1 shader (80.lv write-up) | MIT | Read | Hardware-accurate snapping, lighting, flat-triangle depth, per-model dithering; find the repository from the article |
| S4.5 | PSX Look Free (asset 5493) | CC-BY-4.0 | Read only unless attribution is accepted | |
| S3.14 camera, fix cards for lock-on | catprisbrey Cats-Godot4-Modular-Souls-like-Template | Unlicense | Read | Lock-on, dodge, block; AnimationTree based |
| S3.14, fix cards | prashanna135 Souls-Like-Controller (asset 5485) | MIT | Read | States that it was tested on 4.7 |
| S3.14 | Snaiel/Godot4ThirdPersonCombatPrototype | not seen | Read | Lock-on camera; targets 4.1.3 |
| S3.14 | gdquest-demos/godot-4-3d-third-person-controller | MIT | Read | Camera and controller basics |
| S3.2 Goal stack | limbonaut/limboai | MIT | Read docs only | C++ GDExtension: not adopted (rule 6); we have a tested goal stack and scorer |
| D-11 check | GuilhermeGSousa/godot-motion-matching | MIT | None | Agrees with D-11 (no motion matching); from PR #42 |
| S4.2 Audio director | fmod-gdextension (utopia-rise) | check | Check only | Confirm support for 4.7.2 before FMOD is preferred over Wwise (C4); from PR #42 |

Not found: an open implementation of a Dread Director or audio tension system. A5 and A6 research has to cover that.

## Not scanned yet

S5.3 and S5.4 storylets (Ink, Yarn Spinner, Dialogic; A7 covers the tools), S5.6 comic presenter, S5.7 first-person path scenes, S6.2 achievement engine, S7 tools. Run the scan when the step is about to start.

## How a scan is reported

A builder or reviewer adds a short "Prior art" paragraph to the step's pull request: repositories looked at (URL, licence, Godot version, last commit), what was used or learned, what was rejected. The Godot watch may also revisit this file monthly for new or abandoned entries.
