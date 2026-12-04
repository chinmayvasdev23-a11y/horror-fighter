# Wave 1 research synthesis

Date: 4 December 2026. Inputs: A1, A2, A3 and A4 (Gemini Deep Research), B1 and B2 (Qwen Deep Research), and the search-assisted results C1, C2, C9 and C10. The prompts are in the research plan doc (`R-` file names follow that plan).

Wave 1 is strong enough to build the combat, animation and boss frameworks. A3 and A4 supply most of the parameters, A2 the animation architecture and A1 the engine constraints. B2 and B1 add game-feel numbers and design principles. Wave 2 topics (audio, dread, narrative, presentation, progression) are built from baseline knowledge plus the checks listed below, and marked "provisional" in the decision log.

## Coverage against each prompt

| ID | Answered well | Thin or missing | How the gap was handled |
| --- | --- | --- | --- |
| A1 Godot audit | Capability table (Q1a–g), licensing (Q3), AI-safe file rules (Q4), CI practice | Q1a animation subsystems (cross-fade, root motion, method tracks, bone filters, retargeting) "unverified"; Q2 no shipped boss-rush postmortems; Q5 no Steam Deck numbers | Checked the 4.7.2 class reference directly: `SkeletonModifier3D._process_modification_with_delta`, Skeleton3D pose API, `AnimationMixer.get_root_motion_position()` and `advance()`, `AnimationPlayer.play(name, custom_blend, ...)`, `Viewport.SCALING_3D_MODE_NEAREST`, `PhysicsShapeQueryParameters3D.motion`, `AudioStreamGeneratorPlayback`. Confirmed the `--import` CLI flag in 4.7.2 `main.cpp`. Deck budgets stay a playtest task. |
| A2 Animation | All nine questions, an eight-layer runtime architecture, failure modes (end-notify leaks, physics self-collision, GH-111666) | No shipped half-life or blend-time tables | Half-lives exposed as tunable parameters with Holden-style defaults; tuned in playtests. |
| A3 Combat | All nine questions, parameter matrix, `AttackDefinition` and `BossPhaseDefinition` schemas | Wukong and Monster Hunter camera internals; studio telemetry; scaling assumes 8-boss runs | Scaling generalised to run progress for 13–29-boss runs (D-10). |
| A4 Specials | All seven questions, damage budget, meter model, implementation pattern, worked examples | The equations were images and did not survive text export | Formulas reconstructed from the parameter table and verified against Scenarios A–D; the scenarios are unit tests. |
| B1 Wukong and peers | Focus-point loop, stances, perfect dodge as resource source, production trade-offs, player perception of "oppressive" bosses | Almost no numbers; boss-realm question unanswered | Used for design principles only (intuitive feedback, layered playbooks, red-light cues, optional hidden health bar). |
| B2 Game feel | Hit-stop ranges, trauma shake model with defaults, reaction tiers, stun decay, telegraph durations, buffer and haptic timing | Little on cinematic shot lengths | A4 covers shot lengths and repeat handling. |
| C1 Version digest | Breaking changes 4.5–4.8 | — | Turned into coding rules (D-02). |
| C2 Add-on status | Versions and 4.7/4.8 support for 18 add-ons | Some "unknown" support flags | Only used where no dependency is taken; the framework has no add-on dependencies yet. |
| C9 Special numbers | Damage share and cinematic lengths across six fighters | Many values community-measured | Used as context; A4's budget adopted. |
| C10 Soulslike numbers | Boss HP, durations, BotW scaling | No source URLs in any row | Treated as low confidence; A3's sourced figures preferred. |

## Conflicts and resolutions

1. **Input buffer length.** A3 recommends a 200 ms single-slot priority buffer; B2 recommends "well under 150 ms (e.g. 120 ms)". Resolution: single slot with A3's priority and flush rules, 167 ms default, 200 ms for attacks (combo chaining), 100 ms for deflect so buffered deflects stay honest (D-06).
2. **Dead blending in C++ vs GDScript.** A2 recommends a C++ GDExtension to avoid allocation churn. Our rigs have 20–60 bones and a solo developer has no native toolchain, so the first implementation is GDScript with pre-allocated packed arrays behind an interface a C++ node can replace (D-11).
3. **Audio route.** A1 recommends Wwise plus Valve's Steam Audio plugin now; the original plan was native-first. Resolution: backend-agnostic `AudioDirector`, native backend now (no SDK, runs headless), Wwise as the preferred upgrade. Audiokinetic's pricing page lists the Indie tier as free under a $250K production budget with unlimited media assets once the project is registered (checked 4 Dec 2026) (D-21).
4. **Steam Audio for Godot.** C2 lists the community GDExtension as recently active; A1 reports it archived on 7 Oct 2026 with crash warnings. A1 is more specific, so the integration is treated as not viable.
5. **Test framework.** A1 recommends gdUnit4; C2 shows GUT and gdUnit4 both supporting 4.7/4.8. Resolution: a dependency-free test runner in the repo (fewer moving parts while the engine cannot run in the build workspace); tests are written so they port to gdUnit4 easily (D-23).
6. **Soulslike frame data.** C10 lists Elden Ring dodge i-frames as "12–15 frames" with no unit or source; A3 cites 13 frames at 30 Hz (433 ms). A3 wins.
7. **Hit-stop.** A3 (50 / 100 / 183 ms) and B2 (3–6 frames general, up to 12 for heavy specials) agree once units are aligned; A3's tiers adopted (D-16).
8. **Special damage.** C9 shows 45–55% for once-per-round supers and 30–60% in arena fighters; A4 recommends 20–25% because each side lands 2–3 specials per fight. A4 adopted (D-09).
9. **Wind-up timing.** A3 caps static wind-up holds at 900 ms and requires 120–180 ms of visible forward swing; A4 gives boss special wind-ups 550–700 ms; B2 recommends 0.3–0.6 s generally. All three hold at once: normal attacks 300–600 ms of anticipation, boss specials 550–700 ms, static holds ≤ 900 ms unless the charge visibly escalates (D-17).

## What changed from the original assumptions

- Godot 4.8 was still at RC 1 (27 Nov 2026) on 4 Dec 2026, so code targets the 4.7.2 API and stays forward-compatible (D-01).
- Runs fight a subset of bosses with lengths 13, 17, 23 and 29 (answer to Q14). Even the longest run must be a subset, so the roster needs at least 30 bosses (D-24). Scaling therefore follows run progress, not raw kill count (D-10).
- No maintained cutscene add-on fits, so the project gets its own await-based sequencer shared by cutscenes and specials (D-19).
- Running the engine in the build workspace is blocked by an automatic safety check, so code is validated statically (GDScript parser plus a cross-check of every engine call against the 4.7.2 class reference) and the test suite runs locally with one command (D-23).

## Gaps carried into later research

- Wave 2 prompts still to run elsewhere: A5 audio, A6 dread and distortion, A7 narrative at roster scale, A8 presentation, A9 progression, B3 production pipeline, C3–C8 and C11–C18. The updated prompts, rerouted for Gemini Deep Research and ordinary AI chats, are in `docs/plan/research_plan.md`.
- Tuning numbers that only playtests can settle: dead-blend half-lives, per-attack hit-stop, Steam Deck frame and voice budgets, swept sub-step counts on the fastest lunges, reaction delay (220 vs 300 ms).
