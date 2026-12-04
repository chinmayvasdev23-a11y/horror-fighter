class_name InputConfig
extends Resource
# Input buffer settings (D-06). One slot; a newer command replaces the stored
# one when its priority is equal or higher.

@export var default_lifetime: float = 0.167
@export var attack_lifetime: float = 0.2
@export var deflect_lifetime: float = 0.1
@export var stun_accept_window: float = 0.15

@export_group("Priorities")
@export var priority_deflect: int = 5
@export var priority_dodge: int = 4
@export var priority_jump: int = 4
@export var priority_special: int = 3
@export var priority_heavy: int = 2
@export var priority_heal: int = 2
@export var priority_light: int = 1
