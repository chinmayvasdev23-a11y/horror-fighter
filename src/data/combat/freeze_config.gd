class_name FreezeConfig
extends Resource
# Hit-stop and stun for one action (D-16). Defaults are a light hit:
# 50 ms hit-stop on both fighters, 67 ms block-stop on deflect or guard.
# Heavy hits use 0.1 s, finishers 0.183 s, multi-hit ticks 0.017 s.

@export var hitstop: float = 0.05
@export var blockstop: float = 0.067
@export var hitstun: float = 0.35
@export_range(0.0, 1.0, 0.01) var multihit_decay: float = 0.6
@export var min_hitstop: float = 0.017


static func light() -> FreezeConfig:
	return FreezeConfig.new()


static func heavy() -> FreezeConfig:
	var f: FreezeConfig = FreezeConfig.new()
	f.hitstop = 0.1
	f.blockstop = 0.083
	f.hitstun = 0.55
	return f


static func finisher() -> FreezeConfig:
	var f: FreezeConfig = FreezeConfig.new()
	f.hitstop = 0.183
	f.blockstop = 0.083
	f.hitstun = 0.9
	return f
