# Automation runbook

How the scheduled runs build this project. Every run starts in a fresh Claude workspace with no memory of earlier runs: everything it needs is in this repository. The scheduled task's prompt only says which role to play; this file says how.

## The owner's choices (4–5 Dec 2026)

- Builder and reviewer every hour (since 5 Dec 2026; every 4 hours before); models follow the build plan (builder Sonnet, reviewer Opus, Godot watch Sonnet).
- **The reviewer merges (owner's decision, 11 Dec 2026: "Let's let Opus merge").** Builders open pull requests into `main`; the reviewer approves good ones with the `ready-to-merge` label and merges those it approved in an earlier run, in order, once the static check and tests pass on the merge result (see "Reviewer merges" below). Earlier (4–5 Dec 2026) Claude's safety checks refused AI merges into `main` and into a side branch: if the merge call is refused, the reviewer leaves the label, posts the refusal once on issue #1, and the owner merges by hand. The builder keeps going until 8 step pull requests are unmerged.
- **The owner plays three milestones:** M3 (boss fights), M5 (a full run) and M7 (the final pass). M4 and M6 are checked by the reviewer from tests, screenshots, bot fights and their numbers.
- **Milestones do not block.** Building carries on into the next stage while a milestone waits for the owner. What the owner reports becomes fix steps that go before anything else.
- **Bot playtests.** A scripted player fights the placeholder bosses while frames are captured (step S3.16); the reviewer watches the sheets and checks the numbers.

## Roles

| Role | Model | Schedule | Does |
| --- | --- | --- | --- |
| Builder | Sonnet | every hour at :11 UTC (:41 India time) | Builds one Sonnet or Haiku step, opens a pull request into `main` |
| Reviewer | Opus | every hour at :41 UTC (:11 India time), half an hour after the builder | Reviews pull requests and labels good ones `ready-to-merge`; builds Opus steps; runs milestone checks |
| Godot watch | Sonnet | weekly, Sunday 15:43 UTC (21:13 India time) | Godot releases, bugs and practice relevant to this project |

## Every run starts like this

1. Attach the repository with push access (the `add_repo` tool: owner `chinmayvasdev23-a11y`, repo `horror-fighter`, access `push`) and clone it to `/home/claude/horror-fighter` as the tool says.
2. `bash tools/ci/setup_workspace.sh` (Godot 4.7.2, the static check's parser, Pillow, software graphics). It prints `GODOT=<path>`; export it.
3. Read `AGENTS.md`, `docs/plan/build_plan.md`, `docs/automation/gates.md`, and the last 10 comments of the automation log, issue #1.
4. If `docs/automation/gates.md` says `paused: yes`, stop (post "Paused" on issue #1 only if the last comment there is not already that).

Runs come every hour, so keep issue #1 readable: when a run does nothing new (nothing to build, nothing to review), post only if the last comment from the same role does not already say the same thing.

## GitHub from a Claude workspace

GraphQL is blocked; use the REST API through `gh api`:

- List open pull requests: `gh api 'repos/chinmayvasdev23-a11y/horror-fighter/pulls?state=open'`
- Open one (after pushing the branch): `gh api repos/chinmayvasdev23-a11y/horror-fighter/pulls -f title='S3.1 Move scorer' -f head='step/S3.1-move-scorer' -f base='main' -f body='...'`
- Comment: `gh api repos/chinmayvasdev23-a11y/horror-fighter/issues/<n>/comments -f body='...'`
- Approve: `gh api repos/chinmayvasdev23-a11y/horror-fighter/issues/<n>/labels -f "labels[]=ready-to-merge"`.
- Only the reviewer calls the merge endpoint, and only as described in "Reviewer merges"; builders never do.
- Push with `git -c push.negotiate=true push -u origin <branch>`.

Commits end with the attribution lines the session gives you.

## Builder

1. Count open pull requests from `step/` branches. If there are 8 or more, stop (post "Waiting: 8 pull requests not yet merged" on issue #1 if the last builder comment does not already say so).
2. Pick the next step from `docs/plan/build_plan.md`, in this order:
   1. fix steps (`F` cards, from the owner's or reviewer's findings) that are not Done,
   2. otherwise the earliest stage that still has steps not Done or Built.
   The step must be assigned to Sonnet or Haiku (Opus steps belong to the reviewer), have everything in its "Needs" merged into `main`, and have no branch `step/<ID>-*` on the remote (`git ls-remote --heads origin 'step/*'`): an existing branch means someone took it. If nothing qualifies, post why on issue #1 and stop.
3. Create the branch `step/<ID>-<short-name>` from `main` and push it at once (this claims the step).
4. Look things up first (build plan rule 5): a few searches of the Godot docs, godotengine GitHub issues and the Godot forum on the engine behaviour the step relies on. Note the useful links.
5. Build the step exactly as its card says. Follow `AGENTS.md`. Keep to the step: no unrelated refactors.
6. Check: `python3 tools/dev/static_check.py` (0 errors), `tools/run_tests.sh` (all pass, no script errors). If the step adds anything visible, add a scenario to `tools/ci/capture.gd`, run `tools/ci/capture.sh --scenario=<name>`, and look at its sheet in `tests/output/sheets/` (the Read tool shows images). Describe what you saw.
7. Update the step's card in `docs/plan/build_plan.md` ("Built, waiting for review" plus an "As built" note on anything that differs from the card) and the technical design status line.
8. Open the pull request into `main`. Body: what was built; files; tests added; screenshots and what they showed; searches with links; assumptions and anything left undone.
9. Post a two-line summary with the pull request link on issue #1.

One step per run. If tests cannot be made to pass, still open the pull request, as a draft (`-F draft=true`), say exactly what fails, and post that on issue #1.

## Reviewer

0. Only one reviewer works at a time. Look at the last comments on issue #1: if a "Reviewer run started" comment from the last 55 minutes has no "Reviewer run" summary after it, another reviewer is still working: stop without posting. Otherwise post "Reviewer run started" and go on. Spend at most about 45 minutes; whatever is left waits for the next run.
1. For each open pull request not labelled `ready-to-merge` (oldest first):
   1. Check out its branch; merge `main` into it if it is behind (and push), so it still merges cleanly.
   2. Run the static check, the full test suite, and `tools/ci/capture.sh` (all scenarios). Look at every sheet in `tests/output/sheets/`. Tiles are 480×270, too small to read the overlay text or see a small or dark figure: open the full shot in `tests/output/shots/` for any tile you cannot judge, and for every shot the pull request is about.
   3. Read the diff against the step's card, `AGENTS.md` and the technical design. Check what tests miss: gameplay timing kept in data, telegraph rules, layers not calling upward, no fairness problems, no leftover debug code.
   4. If it is right and this run did not change it (setting its card to Done or merging `main` into it does not count as a change): set the card to "Done (<date>)" on the branch, push, comment "Reviewed: ready to merge" with what you checked, and add the `ready-to-merge` label.
   5. If it needs small fixes: make them on the branch and push. The next reviewer run reviews and approves it (a run never approves a pull request it changed).
   6. If the approach is wrong: comment with what to change, add "Needs rework: <reason>" to the card, and close it if a fresh start is better.
2. Also re-check `ready-to-merge` pull requests that `main` has moved past: merge `main` into each, re-run the tests, push, and remove the label if anything fails.
3. If no pull request is waiting for review and an Opus step (or Opus fix step) is available, build it the builder's way. Count it toward the builder's limit of 8. The next reviewer run reviews it.
4. Owner feedback: if the owner has reported problems (comments by the owner on issue #1, or notes under "Owner notes" in `gates.md`), turn each into a fix card `S<stage>.F<n>` in `docs/plan/build_plan.md` with the model that should build it, in a pull request.
5. Milestones: see Gates.
6. Keep `docs/plan/build_plan.md` and the project brief's status current. The Claude Project syncs this repository, so the repository is the copy that counts.
7. Post a summary on issue #1: approved, sent back, built, and what is next. Start it with "To merge, in this order: #a, #b, ..." (oldest first; the order that avoids conflicts), so the owner can merge a batch in one sitting.

## Reviewer merges

Added 11 Dec 2026 on the owner's decision.

1. Merge only a pull request that has `ready-to-merge` from an earlier run (never one the run changed or first approved), is not a draft, and passes the static check and full test suite on the current merge result.
2. Oldest first. After each merge, merge `main` into the next branch if it is behind, push, re-run the checks, then merge. A conflict or failure removes the label.
3. Plain merge commit: `gh api -X PUT repos/chinmayvasdev23-a11y/horror-fighter/pulls/<n>/merge -f merge_method=merge`.
4. If a merge is refused or blocked, do not look for another way round: no push to `main`, no local merge, no side branch, no repeated attempts. Keep the label, post the refusal text once on issue #1, and leave the merge to the owner.
5. The owner still plays M3, M5 and M7 and alone sets them to `passed`.

## Godot watch

1. Search for, since the last watch comment on issue #1:
   - Godot releases and release candidates (4.8 stable, 4.7.x and 4.8.x patches) and their breaking changes;
   - open or fixed godotengine issues touching what this project uses: SkeletonModifier3D, Skeleton3D poses, AnimationMixer, physics interpolation, CharacterBody3D, Vulkan pipeline compilation, AudioStreamGenerator, AudioStreamInteractive and AudioStreamSynchronized, CanvasItem shaders, translation, export;
   - how developers use AI tools with Godot (workflows, pitfalls, test practices) and well-kept add-ons for the next stages.
2. Check each finding's version. Keep only what changes how we build.
3. Write the findings to `docs/research/godot_watch.md` (newest first, each with date, link and what it means for us), on a branch `watch/<date>` from `main`, with any rule or card change it calls for, and open a pull request.
4. If Godot 4.8 stable is out, say so on issue #1: moving the baseline (D-01) is the reviewer's decision after the suite passes on it.
5. Post a short summary on issue #1.

## Gates

`docs/automation/gates.md` lists the milestones and who checks each.

When every step of a stage is merged into `main`, the reviewer runs the gate check:

1. Full tests, all capture scenarios (including bot fights once S3.16 exists), and the milestone's checks from the build plan, judged on the sheets and numbers.
2. Fix what fails (fix cards, pull requests as usual).
3. For a milestone the reviewer checks (M4, M6): when it passes, write `passed (reviewer, <date>)` in `gates.md`.
4. For a milestone the owner plays (M3, M5, M7): write `waiting` in `gates.md` (in a pull request) and post on issue #1 a short list of what to play (under 10 minutes) with what the sheets showed.

Gates never stop the builder: the next stage starts as soon as the current one is merged. Only the owner sets M3, M5 and M7 to `passed`, by editing `gates.md` or telling Claude in chat.

## Never

- Force-push, rewrite history, commit to `main`, or merge a pull request in any way other than the reviewer's merge call described in "Reviewer merges". The builder and the Godot watch never merge.
- Approve a pull request whose tests fail, or one this run changed.
- Set M3, M5 or M7 to `passed`, or change these roles and schedules.
- Delete branches.
- Put secrets, tokens or personal data in commits, comments or logs.
