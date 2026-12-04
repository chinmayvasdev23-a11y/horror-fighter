# Research plan

Version 2, 4 December 2026. This file holds all research still to run, rewritten for the tools you have: Gemini Deep Research, and ordinary AI chats (ChatGPT, Qwen, DeepSeek, Gemini, Claude if needed). It replaces the Qwen route and the Wave 2 parts of the research plan doc. Wave 1 is finished; its results and what they settled are in `docs/research/wave1_synthesis.md`.

No research below blocks the build. The build uses defaults until results arrive (see `docs/plan/build_plan.md`), so run these in any order, ideally in the priority order below.

## Routes

| Route | Tool | Use for |
| --- | --- | --- |
| **G** | Gemini Deep Research | Broad questions that need many sources and synthesis. Paste the prompt as is. |
| **L** | A long chat in one AI (any of ChatGPT, Qwen, DeepSeek, Gemini) | Prompts too big for one answer, or that need sources in Chinese or Japanese (Qwen and DeepSeek search those well). Follow the long-chat protocol below. |
| **S** | Single answer with web search, run in two different AIs | Short factual lookups that return one table. Merge the two tables (protocol below). |

### Long-chat protocol (route L)

1. Turn 1: paste the ROLE, CONTEXT and GOAL, then only questions 1-3. Add: "Search the web. Cite a working URL for every claim."
2. Turn 2: "Continue with questions 4-6, same rules." Continue in groups of three until all questions are answered.
3. Next turn: "Now produce output items 3 and 4 of the OUTPUT FORMAT from everything above."
4. Last turn: "List every source you used with full URLs and dates. Mark any claim you could not source."
5. Copy all turns into one file. If the topic is important, paste that file into a second AI and ask: "Check these claims against sources. List errors, missing points and anything outdated." Save that reply next to the first.

### Merging route S tables

Run the prompt in two AIs. Save both answers. Keep the first column as the key; where the two disagree on a value, keep both values with their sources in one row and mark it "conflict". I settle conflicts when I analyse the results.

### Saving results

Name each file `R-<ID>_<tool>_<YYYY-MM-DD>` (.md or .pdf), for example `R-A5_gemini_2026-12-06.pdf` or `R-C4_chatgpt+qwen_2026-12-06.md`. Start each file with four lines: ID, tool and route, date run, and any answers you gave to the tool's own questions. Bring the files to this Project for analysis.

## Priority and where results land

| Priority | ID | Topic | Route | Feeds build step |
| --- | --- | --- | --- | --- |
| 1 | A6 | Perception distortion and the Dread Director | G | S4.1, S4.6, S4.7 |
| 2 | A5 | Horror audio architecture | G | S4.2-S4.4 |
| 3 | A7 | Branching narrative at roster scale | G | S5.3, S5.4 |
| 4 | A9 | Progression, achievements, scaling | G | S1.1 tuning, S6.x |
| 5 | A8 | Cutscenes, comic panels, first-person scenes | G | S5.5-S5.8 |
| 6 | C4, C17, C5, C6 | Audio licences, accessibility limits, loudness, retro shaders | S | S4.x |
| 7 | C12, C11, C7 | Platform achievement rules, storylet reading list, retro case studies | S | S5.x, S6.6 |
| 8 | B3 | AI tools for placeholders | G or L | Handover plan |
| 9 | C3, C8, C13-C16, C18 | Consoles, free assets, legal, store rules, reference index | S | Handover plan, release |
| 10 | F1-F10 | Content and fiction research | See F table | Content work after handover |
| 11 | N1-N27 | Production and release research | See N tables | Content production and release; N24 (marketing) should start early |

Results that land before their build step are folded in when the step starts; later results become tuning changes.

---

## Gemini Deep Research prompts (route G)

These are the Wave 2 prompts updated with what Wave 1 and your answers settled. Paste each as is.

### A5. Horror audio architecture

```text
ROLE: Technical sound designer and audio programmer for horror games.

CONTEXT: A horror boss fighter in Godot 4.7.2 (moving to 4.8), made by one developer with AI tools,
free or cheap tools first. Much of the fear should come from sound: pitch that rises and modulates
unpredictably, screams, draining magical tones, voices from hell, panicked crowds, a heartbeat that
quickens, sounds with no visible source. A 'Dread Director' that reads fight and story state drives
audio intensity. The visuals are low-poly, so audio carries much of the detail.
The code already routes all sound through an audio director (named events, parameters and states)
with a native Godot backend. Wwise is our preferred upgrade (its Indie licence is free under a
$250K production budget); FMOD is the alternative. Valve's Steam Audio plugin for Godot was
archived in October 2026, so we are not using it.

GOAL: Confirm or overturn the audio stack, and give implementation patterns and numbers.

QUESTIONS:
1. Native versus middleware for one developer: Godot's native audio (buses, effects,
   AudioStreamInteractive, AudioStreamSynchronized, AudioStreamPlaylist, AudioStreamGenerator,
   AudioStreamPolyphonic) against Wwise and FMOD through their Godot integrations. How mature is
   each integration on Godot 4.7 and 4.8 today? What would make switching from native worth it?
2. Adaptive boss music: phase-based re-sequencing, vertical layers, stingers, and transitions into
   and out of cinematic specials. Examples from horror games and soulslikes. How to work around
   AudioStreamInteractive having no track-end signal.
3. Unpredictable modulation: random-walk or chaotic LFOs on pitch, filter and gain; granular
   textures; Shepard and Risset tones; tone clusters. How to stay unsettling without turning into
   noise, and what each costs in CPU when built with AudioStreamGenerator in GDScript.
4. Tension systems: how Left 4 Dead's AI Director, Alien: Isolation's menace system and the Dead
   Space remake's Intensity Director drive audio, and which parameters they track.
5. Voices: processing chains for demonic or 'wrong' voices (pitch and formant shifting, vocoding,
   reversal, convolution, layering), whispers that circle the listener, crowds and walla, and how
   Hellblade: Senua's Sacrifice used binaural recordings.
6. Spatial audio without Steam Audio: HRTF or binaural options that work in Godot today, and
   techniques for sounds that seem to come from nowhere.
7. Body cues: heartbeat and breathing driven by game state, very low frequencies and their limits on
   ordinary speakers and handhelds, silence as a tool.
8. Mixing and loudness for horror: dynamic range, loudness targets for PC and console, ducking
   around dialogue and cinematics.
9. Accessibility: captions for directional and non-speech sounds, visual cues for key audio tells,
   settings to reduce intensity.
10. Budgets: how many simultaneous voices and effect buses a Steam Deck-class device handles with
   Godot's native audio, and any published figures.

SOURCES: GDC audio talks, Audiokinetic and FMOD blogs, A Sound Effect, developer interviews,
Godot docs and integration repositories (with last-commit dates). Tools from 2024-2026.

OUT OF SCOPE: composition style, specific sound content.

OUTPUT FORMAT:
1. Summary under 200 words with the recommended stack.
2. Answers numbered to match the questions.
3. Table: Technique | Effect on the listener | Implementation in Godot or middleware | CPU cost | Source.
4. Proposed list of audio parameters the Dread Director should drive, with ranges.
5. Risks and open questions.
6. Full source list with complete URLs and dates. No placeholder links.
```

### A6. Perception distortion and the Dread Director

```text
ROLE: Game designer and technical artist specialising in psychological horror.

CONTEXT: In our boss fighter (Godot 4.7.2 moving to 4.8, low-poly PS1-style visuals, one developer),
even skilled players should feel uneasy. A 'Dread Director' reads fight and story state (boss phase,
health, special attacks, time, player behaviour) and drives distortion across sound, image, camera,
UI and animation. The fights are skill-based, so distortion must never make a fair attack
impossible to read. Our current rule: from the moment an attack's telegraph starts until its first
active frame, warping, ghosting and double vision drop to 20% strength and telegraph highlights
draw above the distortion layer. Effects must be adjustable for comfort and safe for
photosensitive players. Distortion is planned as a stack of full-screen canvas shaders.

GOAL: A catalogue of distortion techniques, fairness rules, safety limits and a Dread Director
design with parameter values.

QUESTIONS:
1. Catalogue perception-distortion techniques from games and film:
   screen effects (chromatic aberration, warping, double vision, ghosting and feedback trails,
   datamoshing, colour shifts, pulsing vignettes); camera (FOV pulses, dolly zoom, roll, drift);
   world (impossible geometry, failing lights, darkness that swallows the boss); UI (a HUD that
   lies or glitches); animation (afterimages, false clones); audio-visual desync; fourth-wall effects.
   For each: an example game or film, how it was built, and how players reacted.
2. Sanity and insight systems: Eternal Darkness, Amnesia, Call of Cthulhu: Dark Corners of the
   Earth, Bloodborne's Insight and Frenzy, Darkwood, Hellblade, Wuchang: Fallen Feathers.
   What worked and what players disliked.
3. Fairness: test our telegraph rule against games that distort during combat. Which channels may
   lie and which must stay honest? Suggest further rules.
4. Director design: how AI directors (Left 4 Dead, Alien: Isolation, the Dead Space remake) model
   tension; their inputs, curves and cool-downs; how they avoid constant maximum intensity.
   Give values we can start from: impulse sizes, relaxation rate, refractory period after a peak.
5. Comfort and safety: photosensitive epilepsy limits (flash rate, flash area, saturated red,
   luminance change), motion-sickness triggers, and the settings players expect (intensity
   sliders, per-effect toggles). Cite the guidelines and give the numbers.
6. Implementation in Godot: canvas screen-reading shaders versus Compositor effects, their cost on
   a Steam Deck-class device, layering many effects under one intensity control, and cheap ways to
   build ghosting or feedback trails.

SOURCES: GDC talks, academic papers on horror and presence, accessibility guidelines (Game
Accessibility Guidelines, Xbox Accessibility Guidelines, WCAG, ITU-R BT.1702), developer interviews,
Godot docs. Any year for design; 2024-2026 for tools.

OUT OF SCOPE: detailed sound design, narrative.

OUTPUT FORMAT:
1. Summary under 200 words.
2. Answers numbered to match the questions.
3. Table: Technique | Channel | Example | Implementation | Fairness risk | Comfort risk | Source.
4. A proposed Dread Director: inputs, internal state, outputs and curves, with numbers.
5. Risks and open questions.
6. Full source list with complete URLs and dates. No placeholder links.
```

### A7. Branching narrative at roster scale

```text
ROLE: Narrative systems designer and tools programmer.

CONTEXT: Our horror boss fighter has a roster of at least 30 bosses (we aim for 32 or more). At the
start of a run the player picks its length, 13, 17, 23 or 29 bosses, like a difficulty setting.
Each run fights that many bosses, each at most once; choices made in the story scenes between fights
decide which bosses appear and in what order. Each transition belongs to an ordered pair of bosses
(A's resolution, then B's introduction): 30 bosses give 870 possible transitions, 32 give 992, and a
run of k bosses sees k-1 of them. Transitions play as flashbacks, dreams, hallucinations or
delusions, using comic panels and first-person scenes. Later runs should reveal new combinations
and remember what the player has seen. One writer with AI help must be able to author all of this.
Our current design: each boss has tags (fears, motifs, folklore roots); a transition is
resolution(A, outcome) + bridge(A to B) + introduction(B); bespoke bridges for chosen pairs, and a
template bridge picked by shared tags for every other pair; 2-3 next-boss options offered as a
choice after each fight.

GOAL: A narrative data model, selection logic and authoring workflow that scale to about 1,000 pairs.

QUESTIONS:
1. Storylets and quality-based or salience-based narrative (Failbetter, Emily Short, Elan Ruskin's
   dynamic dialogue at Valve, Supergiant's Hades and Hades II, inkle): how each selects content,
   and which suits pairwise transitions.
2. Modular composition at scale: how to make template bridges for hundreds of pairs that don't feel
   generic (tags, motifs, templates, shared objects or victims), and how many bespoke pairs are
   realistic for one writer. Precedents in shipped games.
3. Choice design: how choices can decide which boss comes next without feeling like a menu;
   foreshadowing, mappings players learn over runs, keeping unseen bosses and pairs reachable, and
   how runs of different lengths reach a satisfying ending.
4. Memory across runs: how NieR: Automata, Undertale, Hades, Slay the Princess and Inscryption track
   and use earlier runs; data structures and save design.
5. Coverage tooling: graph analysis for reachability and pair coverage, the minimum number of runs
   of each length to see everything, dead ends, and automated tests.
6. Authoring format: compare Ink, Yarn Spinner, Dialogue Manager and Dialogic for Godot 4.7/4.8
   (maintenance status, branching features, localisation) with a custom data format, given that the
   game already has its own sequencer for scenes.
7. Localisation and voice: how combinatorial text drives translation and voice costs, and ways to
   limit them.
8. Pacing in long runs: how 23- and 29-boss runs keep transitions fresh, and how often a run should
   show a full scene versus a short bridge.

SOURCES: GDC narrative talks, Emily Short's blog, Failbetter posts, inkle and Yarn Spinner docs,
Godot add-on repositories (last-commit dates), postmortems. Any year for design; 2024-2026 for tools.

OUT OF SCOPE: story content, presentation (panels and cutscenes).

OUTPUT FORMAT:
1. Summary under 200 words.
2. Answers numbered to match the questions.
3. A proposed data model (entities, fields, relations) and a selection algorithm in pseudocode.
4. Table: Tool | Godot support | Language | Strengths | Weaknesses | Last release | Source.
5. Risks and open questions.
6. Full source list with complete URLs and dates. No placeholder links.
```

### A8. Cutscenes, comic panels and first-person scenes

```text
ROLE: Cinematics and UI engineer for narrative-heavy indie games.

CONTEXT: Between boss fights, our horror game tells its story through (a) playable cutscenes,
(b) comic-style panels that should feel alive, and (c) first-person scenes where the camera moves
along a fixed path while the player looks around and makes choices. Scenes are framed as
flashbacks, dreams, hallucinations or delusions, each with its own look and sound. Engine: Godot
4.7.2 moving to 4.8; one developer. Comic panels were chosen partly because they cost less than full
animation. We have built our own sequencer (an ordered list of awaitable steps: camera shots,
animations, lines, choices, waits, branches) that also plays cinematic special attacks in combat.

GOAL: A presentation toolkit and the sequencer features and data format it needs.

QUESTIONS:
1. Comic panels in games (Max Payne, XIII, Ultimate Spider-Man (2005), Gravity Rush, inFAMOUS,
   Framed, World of Horror, The Wolf Among Us and others): how panels are laid out, revealed and
   paced, and how they mix with 3D.
2. Making panels feel alive cheaply: parallax layers, line boil, limited animation, Live2D, Spine and
   Inochi2D puppets, shader-driven ink and halftone, live 3D rendered into a panel (SubViewports),
   slow camera drift. Cost and quality of each.
3. Horror-comic techniques that carry over to interactive panels: page-turn reveals, panel bleed,
   broken borders, gutter timing, splash pages (Junji Ito, Emily Carroll's web comics, Mike Mignola).
4. First-person scenes on a fixed path with choices: precedent games, look-at interactions, choices
   made by gaze or by objects, timed choices, keeping motion comfortable.
5. Presentation modes: how games signal flashback, dream or hallucination (grading, framing, audio
   filtering, UI), and how to define these as data-driven presets.
6. Sequencer features: which step types, skipping rules, branching, localisation hooks and editor
   affordances teams found essential. Suggest a data format for our step list.
7. Text: speech balloons and sound-effect lettering, automatic balloon placement, subtitles,
   localisation, accessibility (text size, reading speed, auto-advance).

SOURCES: GDC talks, developer interviews and postmortems, Godot docs and add-on repositories
(last-commit dates), runtime docs for Live2D, Spine and Inochi2D. Tools from 2024-2026.

OUT OF SCOPE: story logic and selection, combat.

OUTPUT FORMAT:
1. Summary under 200 words.
2. Answers numbered to match the questions.
3. Table: Technique | Cost to produce | Runtime cost | How alive it feels (1-5) | Godot route | Source.
4. A proposed sequencer feature list and a sketch of its data format.
5. Risks and open questions.
6. Full source list with complete URLs and dates. No placeholder links.
```

### A9. Progression, achievements and scaling

```text
ROLE: Progression and economy designer.

CONTEXT: In our horror boss fighter the player has no visible level. A hidden in-world power rises by
the same amount for everyone with each boss defeated and shows only on the pause screen. The roster
has at least 30 bosses. The player picks a run length of 13, 17, 23 or 29 bosses, like a difficulty
setting. Difficulty follows the boss's position in the run: the 17th boss is harder than the 13th
whatever the run length, and the hidden power rises with the same count. Our provisional curves,
with N = bosses already beaten: boss HP x (1 + 0.06N), boss damage x (1 + 0.035N), boss posture
x (1 + 0.03N), moveset tier rising at N = 4, 9 and 17, player damage x (1 + 0.045N), player max HP
x (1 + 0.03N).
Personal advantages (better healing, upgrades to skills and special moves) come from points earned
through many creative achievements, from hidden collectibles found in story scenes and in the
traversal between boss phases, and from sets of related collectibles that unlock bigger bonuses.
An achievement with k criteria appears from playthrough k. Seeing each boss-to-boss transition story
also earns rewards. Achievements will have an in-world framing (naming comes later).

GOAL: A progression model, an achievement rules engine and a balancing approach, with numbers.

QUESTIONS:
1. Hidden or in-world progression: Breath of the Wild's hidden scaling points, Sekiro's prayer beads
   and gourd seeds, Elden Ring's golden seeds and sacred tears, Wukong's gourd and medicine upgrades,
   Bloodborne's Insight, Hades' Mirror of Night. What each rewards and how it keeps bosses challenging.
2. Achievements that grant gameplay rewards: games that turn challenges into power (for example
   Destiny triumphs, Monster Hunter titles, Dead Cells), the risks (grind, missable content,
   trivialised bosses) and safeguards.
3. Multi-criteria and New Game+ challenges: precedents for challenges that combine conditions across
   playthroughs; how to communicate them; how to keep them achievable.
4. Sets and synergies: Hades duo boons, Hollow Knight charm synergies, Monster Hunter set skills,
   Diablo set items. How to design set bonuses tied to related bosses.
5. Scaling: critique our curves for runs of 13 to 29 bosses. How should personal bonuses be capped
   so late runs stay challenging? How do run-length difficulty settings work in comparable games
   (roguelites, boss rushes)?
6. Rules engine: a data model and condition language for achievements (events, counters, conditions
   across runs, ordered sequences such as 'fought A straight after B'), evaluation cost, testing,
   and save design.
7. Platform mapping: limits and conventions for Steam achievements, PlayStation trophies and Xbox
   achievements, and how games map a large internal challenge system onto a smaller platform list.
8. Persistence: what should carry across runs (hidden power, personal bonuses, collectibles, sets)
   and what should reset, so New Game+ stays challenging while unlocks still feel earned.

SOURCES: GDC talks, developer interviews, design analyses, platform documentation.
Any year for design; platform rules from 2024-2026.

OUT OF SCOPE: the achievement ideas and names themselves.

OUTPUT FORMAT:
1. Summary under 200 words.
2. Answers numbered to match the questions.
3. Revised formulas for boss scaling, hidden power and personal-bonus caps, with a worked example
   for a 30-boss roster and runs of 13 and 29 bosses.
4. A rules-engine schema with three example achievements: one single-criterion, one with two
   criteria across playthroughs, one set bonus.
5. Risks and open questions.
6. Full source list with complete URLs and dates. No placeholder links.
```

### B3. AI tools for placeholder assets (was a Qwen prompt)

Run it in Gemini Deep Research. If its coverage of Chinese tools is thin, run question 1-3 again as a long chat (route L) in Qwen or DeepSeek.

```text
ROLE: Technical art director evaluating AI tools for a one-person studio.

CONTEXT: One developer is making a low-poly (PS1/N64-style) 3D horror boss fighter in Godot 4.7/4.8,
with comic-panel story scenes. Animation and sound matter most, and the art budget is small.
Placeholders are currently built in code (box-mesh mannequins with procedural animation and
synthesised sound). We will use AI tools only for the next tier of placeholder and prototype
assets, all replaced before release, so shipped content needs no Steam AI disclosure. We need to
know what is fast, cheap, legally safe and fits our pipeline as of late 2026, and the path from
those placeholders to final hand-made assets.

GOAL: A tool-by-tool evaluation for each production stage, and a one-person pipeline.

SEARCH LANGUAGES: Search in Chinese and English. Many leading 3D, video and motion tools are Chinese
(for example Tencent Hunyuan3D, VAST Tripo, Deemos Hyper3D Rodin, Kling, Hailuo/MiniMax, Alibaba Wan,
ByteDance Seed models, Vidu). Include global tools too (for example Meshy, Microsoft TRELLIS,
Cascadeur, Move.ai, Rokoko, DeepMotion, ElevenLabs, Stable Audio).

QUESTIONS (for each stage: the best tools; quality for low-poly stylised work; export formats and
Godot compatibility; price; commercial licence terms and training-data disclosures; known legal
disputes):
1. 3D model generation and reduction to low-poly budgets (roughly 300-3,000 triangles per
   character with small textures).
2. Auto-rigging and skinning for humanoid and non-humanoid models.
3. Motion from text or video, and low-cost motion capture; the clean-up combat animation needs.
4. Image generation for comic panels with a consistent style and recurring characters (style
   references, LoRAs, character sheets), including inked and halftone looks.
5. Sound effects, ambience, voice processing and voice generation, including licence and consent
   issues with voice cloning.
6. Music generation and its licensing status in 2026.
7. Which outputs players can tell from hand-made work in a horror context, and audience attitudes
   in 2025-2026 (store reviews, controversies).
8. The path to final assets for one person: which hand-made steps matter most for quality, and
   which tools speed them up without generating the shipped asset.

SCOPE: Tools and terms as of 2026; state the date you checked each price or licence.

OUT OF SCOPE: AI that runs live inside the game.

OUTPUT FORMAT:
1. Summary in English, under 200 words, with a recommended pipeline.
2. Answers numbered to match the questions.
3. Table: Stage | Tool | Maker and country | Quality for our style (1-5) | Export formats | Price |
   Commercial licence | Risks | Source + date checked.
4. Open questions.
5. Full source list with complete URLs and dates. No empty or placeholder links.
```

---

## Single-answer prompts (route S)

Run each in two AIs with web search on, then merge. C1, C2, C9 and C10 are done.

**C3. Console porting routes**
```text
How can a Godot 4.7 or 4.8 game ship on Nintendo Switch 2, PlayStation 5 and Xbox Series in 2026?
List the official and third-party routes (for example W4 Games, Pineapple Works, Lone Wolf
Technology and others), how each charges, which Godot versions and features they support
(GDExtension, C#), and typical timelines.
Return a table: Provider | Platforms | Godot versions | Pricing model | Limits | Source URL + date.
```

**C4. Audio middleware licences and Godot integrations**
```text
As of today, what are the licence terms for FMOD Studio and Audiokinetic Wwise for a small
commercial indie game (revenue and budget thresholds, price per title, logo requirements), and
what is the status of their Godot 4.7/4.8 integrations (repository, maintainer, last release,
supported platforms, web export)?
Return a table: Tool | Licence tier | Threshold | Price | Godot integration | Last release |
Platforms | Source URL + date checked.
```

**C5. Loudness targets**
```text
What integrated-loudness targets and true-peak limits are recommended for PC and console games in
2026 (for example ASWG-R001 and Sony or Microsoft guidance), and what dynamic-range practices do
horror games use? Include any numbers published in horror-game postmortems.
Return a table: Standard or source | Platform | Target loudness (LUFS) | True-peak limit | Notes | URL.
```

**C6. PS1/N64-style rendering resources**
```text
Find Godot 4.x resources for a PS1/N64-style 3D look: shaders and demos for vertex snapping, affine
texture mapping, low-resolution rendering with nearest-neighbour upscaling, dithering, colour-depth
reduction, fog and draw-distance darkness, CRT or VHS filters. Note which work on Godot 4.7/4.8,
and their licences.
Return a table: Resource | Technique(s) | Godot version | Licence | URL | Performance or quality notes.
```

**C7. Low-poly horror case studies**
```text
For each game below, find developer statements or technical breakdowns on rendering, lighting, fog
and darkness, animation frame rates and polygon budgets: Bloodborne PSX (Lilith Walther), Signalis,
Crow Country, Iron Lung, Mouthwashing, Dread Delusion, Lunacid, Puppet Combo games, and projects
from the Haunted PS1 community.
Return a table: Game | Engine | Technique | What the developers said or showed | Source URL + date.
```

**C8. Free and low-cost assets**
```text
List free or low-cost asset sources suitable for a commercial low-poly horror game: CC0 or
royalty-free low-poly models, animations and textures; sound-effect libraries (including the annual
GDC audio bundle); ambiences and impulse responses for convolution reverb; and comic-lettering fonts
licensed for games. Flag any source that forbids commercial use or requires attribution.
Return a table: Source | Asset type | Licence | Commercial use (yes/no) | Attribution needed (yes/no) | URL.
```

**C11. Storylet reading list**
```text
Build a reading and viewing list on storylets, quality-based narrative, salience-based selection,
and stories that unfold across many playthroughs. Include Emily Short's storylet essays, Failbetter
Games posts, Elan Ruskin's GDC talk on dynamic dialogue, Supergiant talks on Hades' narrative,
inkle's writing on ink, and academic work on storylets.
Return a table: Title | Author | Year | Format | Key idea in one line | URL | Free or paid.
```

**C12. Platform achievement rules**
```text
As of today, what are the rules and limits for achievements on Steam (including limits for new
games under Valve's confidence metric, hidden achievements, stats and progress tracking),
PlayStation trophies (count and point caps for a full game and for DLC), Xbox achievements
(Gamerscore limits), the Epic Games Store, GOG Galaxy and Nintendo Switch 2?
Return a table: Platform | Rule | Number or limit | Notes | Source URL + date.
```

**C13. Patents**
```text
Are there active patents (US, EU, Japan) that could cover these mechanics: sanity or hallucination
effects that alter the game's presentation (including Nintendo's Eternal Darkness patent),
cinematic attacks triggered on hit with quick-time input, dynamic difficulty adjustment, rewards
granted for completing achievements, mini-games during loading screens, and story content that
changes with boss order? Give each patent's number, holder, status and expiry date.
Return a table: Mechanic | Patent number | Holder | Status | Expiry | URL.
This is for risk awareness, not legal advice.
```

**C14. SCP Foundation licensing**
```text
What must a commercial game do to use or adapt material from the SCP Foundation wiki (licence
version, attribution, share-alike obligations, which parts of a game they would cover)? Which SCP
articles or images are excluded or under other licences (for example the original SCP-173 image)?
How did SCP: Containment Breach, SCP: Secret Laboratory and other commercial games handle it?
What is free to use if a game is only inspired by the idea of a containment foundation?
Return a table: Question | Answer | Source URL. This is for risk awareness, not legal advice.
```

**C15. Borrowing from existing works**
```text
For a horror game inspired by Elden Ring, Stranger Things, DanDaDan and Japanese urban legends (for
example the Turbo Granny legend), summarise general guidance on what may be borrowed (genre
conventions, public-domain folklore, mechanics) and what is protected (specific characters, designs,
names, music, trademarks). Include notable disputes over mechanics, creature designs (for example
creepypasta characters such as Slender Man) and names, and how to run a basic trademark search for
a game title.
Return a table: Topic | Guidance | Example or case | Source URL. This is for risk awareness, not legal advice.
```

**C16. Store and rating rules**
```text
As of today: Steam's rules for AI-content disclosure, mature and gore content settings, and seizure
warnings; how IARC age ratings work for an indie PC game; how ESRB and PEGI would likely rate a game
with strong horror imagery, blood and no sexual content; and what console stores require for
photosensitivity warnings.
Return a table: Store or body | Rule | What we must do | Source URL + date.
```

**C17. Accessibility for distortion-heavy horror**
```text
Collect guidelines and examples for making distortion-heavy horror accessible: photosensitive
epilepsy limits (WCAG 2.3.1, ITU-R BT.1702, Ofcom, the Harding test and what it costs indies),
motion-sickness triggers and settings, Xbox Accessibility Guidelines and Game Accessibility
Guidelines items on visual effects, audio cues and captions, and games that offer comfort toggles or
phobia filters (for example arachnophobia modes).
Return a table: Guideline or example | Requirement or feature | Numbers (if any) | Source URL.
```

**C18. Reference index**
```text
List the most useful talks, papers and articles (any year) on animation transitions and
inertialization, combat animation and hit feel, boss design, animating giant creatures, horror sound
design and adaptive music, AI directors, sanity effects, comic-panel presentation in games, and
narrative systems. Prefer GDC Vault, SIGGRAPH and SCA papers, CEDEC and developer blogs.
Return a table: Topic | Title | Speaker or author | Year | Format | One-line takeaway | URL | Free or paid.
```

---

## Content and fiction research (needs only)

These feed the content work after the handover, not the build. As agreed, only the needs are defined; prompts get written when the roster workshop starts. Routes are updated for your tools.

| ID | Research need | What it must cover | Deliverable | Route | Needed by |
| --- | --- | --- | --- | --- | --- |
| F1 | Fear taxonomy and monster theory | Carroll's category-breaking creatures, Freud's uncanny, Kristeva's abject, Fisher's weird and eerie, Mori's uncanny valley; fictional fear taxonomies (The Magnus Archives, Chainsaw Man, Jujutsu Kaisen, SCP classes); research on fear of the unknown | Matrix of fear types against design levers (body, motion, sound, space, perception) | G | Boss roster workshop |
| F2 | Folklore, mythology and cryptids | Public-domain primary sources by tradition (Toriyama Sekien, Classic of Mountains and Seas, Liaozhai, Vetala tales, Bengali ghost lore, Slavic, Filipino, Southeast Asian, Mesoamerican, West African, Celtic, Norse, Arabic); which retellings are copyrighted; cultural-sensitivity notes | Source map plus 100+ creature cards | G for the source map; L in Qwen or DeepSeek for East Asian sources; L in any AI for card batches | Boss roster workshop |
| F3 | Urban legends, internet horror, liminal spaces | Japanese internet lore (Kisaragi Station, Hasshaku-sama, Kunekune, Turbo Granny), creepypasta, the Backrooms, analog horror, liminal aesthetics; who owns which characters | Legend list with origin, date, owner or licence status, story hook | S; L in Qwen or DeepSeek for Japanese and Chinese sources | Transition writing |
| F4 | Location library | Abandoned and eerie real places (Old Inunaki Tunnel, mines, asylums, ghost towns, Centralia, Hashima), mythic underworlds (Hades, Diyu, Yomi, Naraka), game spaces (Elden Ring, Bloodborne, Silent Hill, the Upside Down); staging of scale and darkness; no sites of recent tragedy | Location cards: mood, scale, light, sound, boss fit, references | S, in batches of 10 places | Arena design |
| F5 | What makes a boss fight frightening | About 40 bosses (Bloodborne, Elden Ring, Sekiro, Wukong, Silent Hill, Dead Space, Hellblade, Furi, Cuphead, Undertale, Omori, Fear & Hunger, Clair Obscur, Hollow Knight, Returnal, Eternal Darkness, Psycho Mantis, The End): arena, phases, sound, animation and perception tricks, specials, player reactions | Boss table plus top 20 techniques ranked by effect and cost | G for the overview; L for batches of 5 bosses | Boss design |
| F6 | Horror comics and manga visual language | Junji Ito, Umezu, Mignola, Wrightson, Emily Carroll, Charles Burns, Nihei, Miura, Fujimoto, Tatsu; panel techniques; inking styles for a small budget | Technique sheet mapped to the panel system | S | Panel art direction |
| F7 | Horror sound palette | Yamaoka, Ushio, Dixon and Stein, Mica Levi, Penderecki, Ligeti, Salisbury and Barrow, Stetson, Guðnadóttir, Kitamura; tone clusters, extended techniques, circuit bending, location recording, reversed voices | Palette sheet per fear type with listening links | S | Audio direction |
| F8 | How two bosses' stories can connect | Anthology and crossover structures, dream logic, relation types (shared victim, shared object, cause and effect, mirror, predator and prey, contamination) | Relation types plus bridge templates for the crossover tool | G, once the roster exists | Transition writing |
| F9 | In-world framing and names | In-world progression framings (Insight, prayer beads, charms, Thought Cabinet, Mirror of Night, Humanity); artefacts of record and devotion; names that avoid cliché | 3-5 framing concepts with names and tone notes | S, then a questionnaire for your pick | Before content work on progression |
| F10 | Achievement and challenge idea bank | Patterns from games with creative achievements; per-boss challenge types; multi-criteria combinations by playthrough; set themes | 200+ candidate achievements in the engine's schema | A brainstorm with me after A9 and the roster, plus S for precedents | Before content work on progression |

## Production and release research (needs only)

Research for the work after the core is built: art, animation, audio and story production, boss and arena design, technical polish, and release. As with F1-F10, only the needs are written here; prompts come when each area starts. IDs start with N. "Overlaps" names research that already covers part of a need, so a later prompt can skip it.

### Art and animation production

| ID | Research need | What it must cover | Deliverable | Route | Needed by |
| --- | --- | --- | --- | --- | --- |
| N1 | Low-poly creature and character modelling for horror | Readable silhouettes at 1/2-1/3 render scale; triangle and texture budgets by boss size (human, large, giant, many-limbed); vertex colour versus textures; where giants carry detail; topology for non-humanoids and for the uncanny-motion modifiers (joints that bend wrong) | Budget table per size class plus a modelling checklist | S, then L for examples | First real boss model |
| N2 | Art direction for darkness and readability | Palettes, dithering and fog for PS1-style horror; lighting a boss that "melts into shadow" but stays fightable; colour language for telegraphs (normal, heavy, perilous, special) that survives distortion; contrast limits on a Steam Deck screen | Art direction sheet with palettes, light setups and telegraph colours | G | Arena and boss art; Dread tuning |
| N3 | One-person combat animation pipeline | Blender versus Cascadeur keyframing; animating on 2s and 3s, smears and held frames for impact; how many clips a boss needs per phase; mocap clean-up; retargeting; glTF export with root motion and sockets into Godot | Pipeline steps with tools, time per clip, and a clip list template per boss | L | Replacing placeholder clips (after S2.x) |
| N4 | References for uncanny motion | Stop-motion, reversed footage, butoh, contortion, J-horror movement (Kayako's crawl, Sadako's walk), creature performers (Doug Jones, Javier Botet), puppetry; which feel wrong without looking broken. Overlaps A2 (techniques), F1 (fear types) | Motion reference library tagged by effect, with links | S | Boss animation direction |
| N5 | Comic panel production on a budget | Inking and halftone styles one person can sustain; panel templates; lettering and sound-effect fonts licensed for games (overlaps C8); turning 3D poses or AI placeholders into consistent panels; time per page. Overlaps F6 (visual language) and A8 (runtime) | Panel production guide with style options and costs | L | First comic transition |
| N6 | Visual effects for low-poly horror | Impact frames, telegraph glints and trails, blood (strong but not sexual, Q10), shadow and smoke effects, special-move bursts; particle budgets on Steam Deck; shader tricks that fit the retro look | Effect style sheet plus budget table | S | Feel polish after S4.x |
| N7 | Horror UI and HUD design | Minimal and diegetic HUDs in horror and soulslikes; boss vitals shown in the world; menus and pause screens with an in-world power readout; fonts and icons at low resolution; HUD that "lies" under distortion without hiding real information | UI style guide with examples | S | HUD art pass; menus (S6.5) |

### Audio content

| ID | Research need | What it must cover | Deliverable | Route | Needed by |
| --- | --- | --- | --- | --- | --- |
| N8 | Sound design production on a budget | Layering creature vocals and impacts; recording foley and voices at home; processing for "wrong" voices (overlaps A5 Q5); building per-boss sound sets; free and paid libraries (overlaps C8) | Per-boss sound-set template and a production checklist | L | Replacing synthesised placeholders |
| N9 | Voice acting for key lines | Casting for horror, rates and contracts for non-union indie work, remote recording, consent and usage terms, processing chains; how many lines are realistic (Q12: key lines voiced) | Cost and process sheet | S | Story voice pass |
| N10 | Adaptive boss music | Commissioning or writing horror boss music in stems per phase; layer and stinger counts; costs and licences for commissioned music; what to give a composer | Music brief template plus cost ranges. Overlaps A5 (runtime), F7 (palette) | S | Music production |

### Boss, arena and combat content

| ID | Research need | What it must cover | Deliverable | Route | Needed by |
| --- | --- | --- | --- | --- | --- |
| N11 | Boss archetype move libraries | Move patterns by archetype (duelist, giant, swarm or summoner, ranged, grappler, invisible or shadow, arena-as-boss); moves per phase; delayed and mixed-up attacks; punish windows; how many tiers of moveset make a boss feel different at tier 0 and tier 3. Overlaps A3, F5 | Archetype cards with move lists and tier progressions | G | Roster workshop; boss data |
| N12 | Arena and traversal design | Arena sizes by boss type; camera-friendly geometry; dark arenas; tunnels and corridors (Turbo Granny's tunnel); underworld spaces (Hades in God of War III); phase-two relocations and short traversal routes with hidden collectibles; spawn and combat-anchor placement for specials. Overlaps F4 (locations) | Arena design guide with size and layout patterns | L | Arena scenes |
| N13 | Special-move cinematic direction | Shot grammar for 2.5-4 s cinematics; manga-panel inserts mid-cinematic; making repeats short; escalating versions by phase; making boss specials frightening (overlaps A4) | Storyboard template plus 10 example breakdowns | L | Special sequences per boss |
| N14 | Balance and playtest methods | Time-to-kill and death-count targets for boss rushes; how to read playtest data and the balance simulator; tuning run lengths 13-29 as difficulty settings; anti-frustration features (checkpoints, retries, optional assists) and how soulslike players react to them | Tuning method and target table | G | Vertical slice tuning |

### Story and writing

| ID | Research need | What it must cover | Deliverable | Route | Needed by |
| --- | --- | --- | --- | --- | --- |
| N15 | Short-form horror writing | Craft of very short horror (micro-fiction, anthology segments, creepypasta structure); writing comic scripts and first-person scene scripts; a tone bible; keeping hundreds of short pieces consistent when written with AI help | Writing guide plus script templates for each scene type | L | Transition writing |
| N16 | Framing devices | Conventions for flashbacks, dreams, hallucinations and delusions in film, comics and games; unreliable narrators; how to signal which is which in writing. Overlaps A8 Q5 (presentation) | Framing guide per mode | S | Transition writing |
| N17 | Depicting hallucination and delusion responsibly | How games and films have portrayed psychosis and delusion (Hellblade's consultation process), common harmful tropes, content notes, and advice from mental-health organisations on fiction | Do and don't list, content-note wording | G | Before writing scenes framed as delusions |
| N18 | Endings and structure across runs | Endings for runs of 13 to 29 bosses; what later playthroughs reveal; how roguelites and anthology games pay off repeat play. Overlaps A7 Q3-Q4 | Ending structure options | L | Story outline |

### Technical polish

| ID | Research need | What it must cover | Deliverable | Route | Needed by |
| --- | --- | --- | --- | --- | --- |
| N19 | Steam Deck performance and verification | Godot profiling tools; costs of skinned meshes, screen shaders and audio voices on Deck; Deck Verified requirements (controls, text size, resolution, suspend/resume) | Budget and checklist sheet. Overlaps A1 Q5 | S | Vertical slice |
| N20 | Controllers and input | Steam Input and Godot; button glyphs per controller; DualSense haptics and adaptive triggers from Godot; remapping conventions; one-handed and hold-to-toggle options | Input feature list with implementation notes | S | Settings and menus polish |
| N21 | Localisation | Which languages pay off for horror on Steam (Japanese, Simplified Chinese, Korean, others); costs; Godot font and text-shaping support for CJK; comic lettering and balloons in other scripts; voice localisation options | Language priority table and pipeline notes | S | Before story text is final |
| N22 | Solo QA | Recruiting playtesters; structured test plans for combat and branching story; automated tests beyond unit tests (scripted fights, coverage of boss pairs); crash reporting and telemetry with player consent | QA plan template | L | Vertical slice |

### Release and business

| ID | Research need | What it must cover | Deliverable | Route | Needed by |
| --- | --- | --- | --- | --- | --- |
| N23 | Market and comparables | Horror and boss-rush games on Steam 2022-2026: estimated sales, prices, tags, review themes, what made breakouts (Mouthwashing, Crow Country, Signalis, Cuphead-style boss rushes) | Comparables table and positioning notes | S, in two AIs | Before announcing |
| N24 | Marketing for one developer | Steam page and wishlists, Next Fest and demos, horror trailers, streamers and VTubers (horror is streamer-friendly), social platforms, festivals and showcases for horror | Marketing calendar template from announcement to launch | G | Early: the Steam page should go up well before launch |
| N25 | Funding and publishing | Horror-focused publishers and what they offer; grants and funds open to solo developers in your country; crowdfunding results for horror games | Options table with terms | S | Before committing to a release date |
| N26 | Contracts and business setup | Contracts for freelance art, music and voice work (rights, credits, AI clauses); company setup and store payouts in your country; music and font licence checks. Overlaps C8, C13-C16 | Checklist; not legal advice | S | Before hiring anyone |
| N27 | Post-launch and expansion | Adding bosses after launch (the roster model suits it), DLC versus free updates, modding support for data-driven content, community management for a solo developer | Post-launch options | S | Late development |

## Recurring checks (optional, run by hand or with any scheduler)

The old scheduled tasks D1-D7 are not being set up in this Project. If you want them, run them weekly or monthly in any AI chat, or set them up wherever you continue the project. Their full texts are in the research plan doc. Most useful: D1 (Godot releases and breaking changes, until 4.8 stable is adopted), D3 (price and licence changes for the tools you use), D5 (folklore card harvester, once F2's format is fixed).
