# Automation runbook

How the scheduled runs build this project. Every run starts in a fresh Claude workspace with no memory of earlier runs: everything it needs is in this repository. The scheduled task's prompt only says which role to play; this file says how.

## The owner's choices (4–5 Dec 2026)

- Builder and reviewer every 4 hours; models follow the build plan (builder Sonnet, reviewer Opus, Godot watch Sonnet).
- **Batch merges.** Claude's safety checks do not let an AI merge into `main`, the branch the owner controls. So work collects on a branch called `next`: builders open pull requests into `next`, the reviewer merges the ones it approves into `next`, and the owner merges `next` into `main` once per milestone (one pull request, one click).
- **The owner plays three milestones:** M3 (boss fights), M5 (a full run) and M7 (the final pass). M4 and M6 are checked by the reviewer from tests, screenshots, bot fights and their numbers.
- **Milestones do not block.** Building carries on into the next stage while a milestone waits for the owner. What the owner reports becomes fix steps that go before anything else.
- **Bot playtests.** A scripted player fights the placeholder bosses while frames are captured (step S3.16); the reviewer watches the sheets and checks the numbers.

## Roles

| Role | Model | Schedule (UTC) | Does |
| --- | --- | --- | --- |
| Builder | Sonnet | every 4 hours at :41 (00:41, 04:41, ...) | Builds one Sonnet or Haiku step, opens a pull request into `next` |
| Reviewer | Opus | every 4 hours at :41, two hours after the builder | Reviews pull requests and merges good ones into `next`; builds Opus steps; runs milestone checks; keeps the `next` → `main` pull request current |
| Godot watch | Sonnet | weekly, Sunday 15:43 UTC (21:13 India time) | Godot releases, bugs and practice relevant to this project |

## Every run starts like this

1. Attach the repository with push access (the `add_repo` tool: owner `chinmayvasdev23-a11y`, repo `horror-fighter`, access `push`) and clone it to `/home/claude/horror-fighter` as the tool says.
2. `git fetch origin next && git checkout -B next origin/next`. All work starts from `next`, not `main`.
3. `bash tools/ci/setup_workspace.sh` (Godot 4.7.2, the static check's parser, Pillow, software graphics). It prints `GODOT=<path>`; export it.
4. Read `AGENTS.md`, `docs/plan/build_plan.md`, `docs/automation/gates.md`, and the last 10 comments of the automation log, issue #1.
5. If `docs/automation/gates.md` says `paused: yes`, post "Paused, nothing done" on issue #1 and stop.

## GitHub from a Claude workspace

GraphQL is blocked; use the REST API through `gh api`:

- List open pull requests: `gh api 'repos/chinmayvasdev23-a11y/horror-fighter/pulls?state=open'`
- Open one into `next` (after pushing the branch): `gh api repos/chinmayvasdev23-a11y/horror-fighter/pulls -f title='S3.1 Move scorer' -f head='step/S3.1-move-scorer' -f base='next' -f body='...'`
- Comment: `gh api repos/chinmayvasdev23-a11y/horror-fighter/issues/<n>/comments -f body='...'`
- Merge into `next` (reviewer only): `gh api -X PUT repos/chinmayvasdev23-a11y/horror-fighter/pulls/<n>/merge -f merge_method=squash`. Check the pull request's base is `next` first. Never merge anything whose base is `main`.
- Push with `git -c push.negotiate=true push -u origin <branch>`.

Commits end with the attribution lines the session gives you.

## Builder

1. Count open pull requests into `next` from `step/` branches. If there are 3 or more, post "Waiting for review" on issue #1 and stop.
2. Pick the next step from `docs/plan/build_plan.md`, in this order:
   1. fix steps (`F` cards, from the owner's or reviewer's findings) that are not Done,
   2. otherwise the earliest stage that still has steps not Done or Built.
   The step must be assigned to Sonnet or Haiku (Opus steps belong to the reviewer), have everything in its "Needs" merged into `next`, and have no branch `step/<ID>-*` on the remote (`git ls-remote --heads origin 'step/*'`): an existing branch means someone took it. If nothing qualifies, post why on issue #1 and stop.
3. Create the branch `step/<ID>-<short-name>` from `next` and push it at once (this claims the step).
4. Look things up first (build plan rule 5): a few searches of the Godot docs, godotengine GitHub issues and the Godot forum on the engine behaviour the step relies on. Note the useful links.
5. Build the step exactly as its card says. Follow `AGENTS.md`. Keep to the step: no unrelated refactors.
6. Check: `python3 tools/dev/static_check.py` (0 errors), `tools/run_tests.sh` (all pass, no script errors). If the step adds anything visible, add a scenario to `tools/ci/capture.gd`, run `tools/ci/capture.sh --scenario=<name>`, and look at its sheet in `tests/output/sheets/` (the Read tool shows images). Describe what you saw.
7. Update the step's card in `docs/plan/build_plan.md` ("Built, waiting for review" plus an "As built" note on anything that differs from the card) and the technical design status line.
8. Open the pull request into `next`. Body: what was built; files; tests added; screenshots and what they showed; searches with links; assumptions and anything left undone.
9. Post a two-line summary with the pull request link on issue #1.

One step per run. If tests cannot be made to pass, still open the pull request, as a draft (`-F draft=true`), say exactly what fails, and post that on issue #1.

## Reviewer

1. For each open pull request into `next` (oldest first). A step, fix or watch pull request opened against `main` by mistake gets its base changed first: `gh api -X PATCH repos/chinmayvasdev23-a11y/horror-fighter/pulls/<n> -f base=next`.
   1. Check out its branch; merge `next` into it if it is behind.
   2. Run the static check, the full test suite, and `tools/ci/capture.sh` (all scenarios). Look at every sheet in `tests/output/sheets/`. Tiles are 480×270, too small to read the overlay text or see a small or dark figure: open the full shot in `tests/output/shots/` for any tile you cannot judge, and for every shot the pull request is about.
   3. Read the diff against the step's card, `AGENTS.md` and the technical design. Check what tests miss: gameplay timing kept in data, telegraph rules, layers not calling upward, no fairness problems, no leftover debug code.
   4. If it is right and this run did not change it (setting its card to Done does not count as a change): set the card to "Done (<date>)" on the branch, push, squash-merge it into `next`, and note it for the log.
   5. If it needs small fixes: make them on the branch and push. The next reviewer run reviews and merges it (a run never merges a pull request it changed).
   6. If the approach is wrong: comment with what to change, add "Needs rework: <reason>" to the card, and close it if a fresh start is better.
2. If no pull request is waiting and an Opus step (or Opus fix step) is available, build it the builder's way, into `next`. The next reviewer run reviews and merges it.
3. Owner feedback: if the owner has reported problems (comments by the owner on issue #1, or notes under "Owner notes" in `gates.md`), turn each into a fix card `S<stage>.F<n>` in `docs/plan/build_plan.md` with the model that should build it, on a branch into `next`.
4. Milestones: see Gates.
5. Keep one open pull request from `next` into `main`, titled "Milestone batch: <what it holds>". Update its description every run: the steps it holds, test and screenshot results, and what the owner should play if a milestone is waiting. The owner merges it with "Create a merge commit", not squash or rebase: otherwise `next` and `main` share no history and the following batch shows every earlier step again, with conflicts.
6. Keep `docs/plan/build_plan.md` and the project brief's status current. The Claude Project syncs this repository, so the repository is the copy that counts.
7. Post a summary on issue #1: merged into `next`, sent back, built, waiting for the owner, and what is next.

## Godot watch

1. Search for, since the last watch comment on issue #1:
   - Godot releases and release candidates (4.8 stable, 4.7.x and 4.8.x patches) and their breaking changes;
   - open or fixed godotengine issues touching what this project uses: SkeletonModifier3D, Skeleton3D poses, AnimationMixer, physics interpolation, CharacterBody3D, Vulkan pipeline compilation, AudioStreamGenerator, AudioStreamInteractive and AudioStreamSynchronized, CanvasItem shaders, translation, export;
   - how developers use AI tools with Godot (workflows, pitfalls, test practices) and well-kept add-ons for the next stages.
2. Check each finding's version. Keep only what changes how we build.
3. Write the findings to `docs/research/godot_watch.md` (newest first, each with date, link and what it means for us), on a branch `watch/<date>` from `next`, with any rule or card change it calls for, and open a pull request into `next`.
4. If Godot 4.8 stable is out, say so on issue #1: moving the baseline (D-01) is the reviewer's decision after the suite passes on it.
5. Post a short summary on issue #1.

## Gates

`docs/automation/gates.md` lists the milestones and who checks each.

When every step of a stage is merged into `next`, the reviewer runs the gate check:

1. Full tests, all capture scenarios (including bot fights once S3.16 exists), and the milestone's checks from the build plan, judged on the sheets and numbers.
2. Fix what fails (fix cards, pull requests as usual).
3. For a milestone the reviewer checks (M4, M6): when it passes, write `passed (reviewer, <date>)` in `gates.md`.
4. For a milestone the owner plays (M3, M5, M7): write `waiting` in `gates.md`, make sure the milestone batch pull request into `main` holds the stage, and post on issue #1 a short list of what to play (under 10 minutes) with what the sheets showed.

Gates never stop the builder: the next stage starts as soon as the current one is merged into `next`. Only the owner sets M3, M5 and M7 to `passed`, by editing `gates.md` or telling Claude in chat.

## Never

- Force-push, rewrite history, commit to `main`, or merge anything into `main` (the owner does that).
- Merge a pull request into `next` whose tests fail, or one this run changed.
- Set M3, M5 or M7 to `passed`, or change these roles and schedules.
- Delete branches.
- Put secrets, tokens or personal data in commits, comments or logs.
