class_name BossCandidate
extends RefCounted
# One next-boss choice offered by the transition director (D-53). The score
# parts are kept so tests and tuning can see why a boss was offered.
# `clue_tag` is what the choice shows instead of the boss's name (the tag the
# two bosses share most visibly, or the boss's first tag): which choice leads
# where stays hidden but can be learnt across playthroughs.

var boss_id: StringName = &""
var score: float = 0.0
var relation: float = 0.0
var unseen_bonus: float = 0.0
var pacing: float = 0.0
var noise: float = 0.0
var clue_tag: String = ""
var forced: bool = false
