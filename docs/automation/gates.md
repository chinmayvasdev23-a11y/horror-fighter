# Gates

The owner edits this file (or tells Claude in chat). Scheduled runs set owner milestones only to `waiting`, and reviewer milestones to `passed (reviewer, <date>)`.

paused: no

| Milestone | After stage | Checked by | State |
| --- | --- | --- | --- |
| M0-M2 | 0-2 | owner | passed (owner played 0.5 on 4 Dec 2026; fixes merged) |
| M3 | 3 | owner | waiting (reviewer check passed 11 Dec 2026; play the five fights from F4 in the sandbox once S3.F4 is merged) |
| M4 | 4 | reviewer | open (check 2 on 12 Dec 2026: sound and distortion respond; some comfort sliders and haptics are not wired in fights yet, fix S4.F2) |
| M5 | 5 | owner | open |
| M6 | 6 | reviewer | open |
| M7 | 7 | owner | open |

States: `open` (stage in progress), `waiting` (stage done; the owner should play the milestone batch), `passed`.

Gates do not stop building: the next stage starts when the current one is merged. To report problems after playing, write them under "Owner notes" below or comment on issue #1; the reviewer turns them into fix steps.

To stop all scheduled work, set `paused: yes`.

## Owner notes

(none yet)
