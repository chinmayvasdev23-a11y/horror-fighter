class_name ActionState
extends RefCounted
# Live state of the running action, rebuilt from its windows on every tick
# by ActionExecutor. Nothing here persists between ticks, so every flag clears
# the moment its window ends (D-12).

enum Phase { NONE, STARTUP, ACTIVE, RECOVERY }

var phase: Phase = Phase.NONE
var open_hit_groups: PackedInt32Array = PackedInt32Array()
var open_cancels: Array[CancelWindow] = []
var open_invulns: Array[InvulnWindow] = []
var armor: ArmorWindow = null
var deflect_open: bool = false
var guard_open: bool = false
var max_turn_rate_deg: float = -1.0
var warp: WarpWindow = null


func reset() -> void:
	phase = Phase.NONE
	open_hit_groups = PackedInt32Array()
	open_cancels.clear()
	open_invulns.clear()
	armor = null
	deflect_open = false
	guard_open = false
	max_turn_rate_deg = -1.0
	warp = null
