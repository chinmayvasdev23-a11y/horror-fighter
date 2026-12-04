# Automation runbook

How the scheduled runs build this project. Every run starts in a fresh Claude workspace with no memory of earlier runs: everything it needs is in this repository. The scheduled task's prompt only says which role to play; this file says how.

Set up 4 Dec 2026 with the project owner's choices: builder and reviewer every 4 hours, models follow the build plan (builder Sonnet, reviewer Opus, Godot watch Sonnet). The owner chose "the reviewer merges when tests and screenshots pass", but Claude's safety checks do not let an AI merge changes into `main` itself (it counts as bypassing the owner's oversight). So the reviewer reviews, fixes and approves, labels the pull request `ready-to-merge`, and the owner presses Merge on GitHub.

## Roles

| Role | Model | Schedule (UTC) | Does |
| --- | --- | --- | --- |
| Builder | Sonnet | every 4 hours at :41 (00:41, 04:41, ...) | Builds one Sonnet or Haiku step, opens a pull request |
| Reviewer | Opus | every 4 hours at :41, two hours after the builder | Reviews pull requests and marks them ready to merge; builds Opus steps; runs milestone checks |
| Godot watch | Sonnet | weekly, Sunday 15:43 UTC (21:13 India time) | Godot releases, bugs and practice relevant to this project |

## Every run starts like this

1. Attach the repository with push access (the `add_repo` tool: owner `chinmayvasdev23-a11y`, repo `horror-fighter`, access `push`) and clone it to `/home/claude/horror-fighter` as the tool says.
2. `bash tools/ci/setup_workspace.sh` (Godot 4.7.2, the static check's parser, software graphics). It prints `GODOT=<path>`; export it.
3. Read `AGENTS.md`, `docs/plan/build_plan.md`, `docs/automation/gates.md`, and the last 10 comments of the automation log issue (`gh api repos/chinmayvasdev23-a11y/horror-fighter/issues?labels=automation-log` to find it).
4. If `docs/automation/gates.md` says `paused: yes`, post "Paused, nothing done" on the log issue and stop.

## GitHub from a Claude workspace

GraphQL is blocked; use the REST API through `gh api`:

- List open pull requests: `gh api repos/chinmayvasdev23-a11y/horror-fighter/pulls?state=open`
- Open one (after pushing the branch): `gh api repos/chinmayvasdev23-a11y/horror-fighter/pulls -f title='S3.1 Move scorer' -f head='step/S3.1-move-scorer' -f base='main' -f body='...'`
- Comment: `gh api repos/chinmayvasdev23-a11y/horror-fighter/issues/<n>/comments -f body='...'`
- Label: `gh api repos/chinmayvasdev23-a11y/horror-fighter/issues/<n>/labels -f "labels[]=ready-to-merge"`
- Merging is the owner's job: never call the merge endpoint.
- Push with `git -c push.negotiate=true push -u origin <branch>`.

Commits end with the attribution lines the session gives you.

## Builder

1. Count open pull requests whose branch starts with `step/`. If there are 3 or more, post "Waiting for review or merge" on the log issue and stop.
2. Pick the next step from `docs/plan/build_plan.md`:
   - in the earliest stage whose gate is not closed (see Gates),
   - not marked Done or Built, with everything in its "Needs" merged into `main`,
   - assigned to Sonnet or Haiku (Opus steps belong to the reviewer),
   - with no branch `step/<ID>-*` on the remote (`git ls-remote --heads origin 'step/*'`): an existing branch means someone took it.
   If nothing qualifies, post why on the log issue and stop.
3. Create the branch `step/<ID>-<short-name>` and push it at once (this claims the step).
4. Look things up first (build plan rule 5): a few searches of the Godot docs, godotengine GitHub issues and the Godot forum on the engine behaviour the step relies on. Note the useful links.
5. Build the step exactly as its card says. Follow `AGENTS.md`. Keep to the step: no unrelated refactors.
6. Check: `python3 tools/dev/static_check.py` (0 errors), `tools/run_tests.sh` (all pass, no script errors). If the step adds anything visible, add a scenario to `tools/ci/capture.gd`, run `tools/ci/capture.sh --scenario=<name>`, and look at every image it produced (the Read tool shows images). Describe what you saw.
7. Update the step's card in `docs/plan/build_plan.md` ("Built, waiting for review" plus an "As built" note on anything that differs from the card) and the technical design status line.
8. Open the pull request. Body: what was built; files; tests added; screenshots and what they showed; searches with links; assumptions and anything left undone.
9. Post a two-line summary with the pull request link on the log issue.

One step per run. If tests cannot be made to pass, still open the pull request, as a draft (`-F draft=true`), say exactly what fails, and post that on the log issue.

## Reviewer

1. For each open pull request (oldest first) not labelled `ready-to-merge`:
   1. Check out its branch; merge `main` into it if it is behind.
   2. Run the static check, the full test suite, and `tools/ci/capture.sh` (all scenarios). Look at every image.
   3. Read the diff against the step's card, `AGENTS.md` and the technical design. Check the things tests miss: gameplay timing kept in data, telegraph rules, layers not calling upward, no hidden fairness problems, no leftover debug code.
   4. If it is right: set the card to "Done (<date>, reviewed)" on the branch, push, comment "Reviewed: ready to merge" with what you checked, and add the `ready-to-merge` label.
   5. If it needs small fixes: make them on the branch, push, and leave the approval to the next reviewer run (a run never approves a pull request it changed).
   6. If it is wrong in approach: comment on the pull request with what to change, add "Needs rework: <reason>" to the card, and close it if a fresh start is better.
2. If no pull request is waiting and an Opus step is available (same rules as the builder's step 2, but for Opus steps), build it the builder's way. The next reviewer run reviews it.
3. Milestones: when every step of a stage is merged, run its gate check (Gates) instead of building.
4. If pull requests labelled `ready-to-merge` have waited more than a day, mention them first in the log summary so the owner sees them.
5. Keep `docs/plan/build_plan.md` and the project brief's status current. The Claude Project syncs this repository, so the repository is the copy that counts.
6. Post a summary on the log issue: approved, sent back, built, waiting for the owner to merge, and what is next.

## Godot watch

1. Search for, since the last watch comment on the log issue:
   - Godot releases and release candidates (4.8 stable, 4.7.x and 4.8.x patches) and their breaking changes;
   - open or fixed godotengine issues touching what this project uses: SkeletonModifier3D, Skeleton3D poses, AnimationMixer, physics interpolation, CharacterBody3D, Vulkan pipeline compilation, AudioStreamGenerator, AudioStreamInteractive and AudioStreamSynchronized, CanvasItem shaders, translation, export;
   - how developers use AI tools with Godot (workflows, pitfalls, test practices) and well-kept add-ons for the next stages.
2. Check each finding's version. Keep only what changes how we build.
3. Write the findings to `docs/research/godot_watch.md` (newest first, each with date, link and what it means for us), on a branch `watch/<date>`, with any rule or card change it calls for, and open a pull request for the reviewer.
4. If Godot 4.8 stable is out, say so on the log issue: moving the baseline (D-01) is the reviewer's decision after the suite passes on it.
5. Post a short summary on the log issue.

## Gates

`docs/automation/gates.md` lists each milestone. The reviewer runs the gate check when a stage is fully merged:

1. Full tests, all capture scenarios, and the milestone's checks from the build plan, judged on the screenshots as far as images allow.
2. Fix what fails (pull requests as usual).
3. Write `M<n>: waiting for the owner` in `gates.md` and post on the log issue a short list of what the owner should play (under 5 minutes), with the screenshots described.

Builders do not start the next stage while its gate says `waiting`. Only the owner sets a gate to `passed`, by editing `gates.md` or telling Claude in chat.

## Never

- Force-push, rewrite history, commit straight to `main`, or merge a pull request (the owner merges).
- Approve a pull request whose tests fail, or one this run changed.
- Change a gate to `passed`, or change these roles and schedules.
- Delete branches.
- Put secrets, tokens or personal data in commits, comments or logs.
