# Gates

The owner edits this file (or tells Claude in chat). Scheduled runs set owner milestones only to `waiting`, and reviewer milestones to `passed (reviewer, <date>)`.

paused: no

| Milestone | After stage | Checked by | State |
| --- | --- | --- | --- |
| M0-M2 | 0-2 | owner | passed (owner played 0.5 on 4 Dec 2026; fixes merged) |
| M3 | 3 | owner | open |
| M4 | 4 | reviewer | open |
| M5 | 5 | owner | open |
| M6 | 6 | reviewer | open |
| M7 | 7 | owner | open |

States: `open` (stage in progress), `waiting` (stage done; the owner should play the milestone batch), `passed`.

Gates do not stop building: the next stage starts when the current one is merged into `next`. To report problems after playing, write them under "Owner notes" below or comment on issue #1; the reviewer turns them into fix steps.

To stop all scheduled work, set `paused: yes`.

## Owner notes

(none yet)
