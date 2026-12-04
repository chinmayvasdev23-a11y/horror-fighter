class_name ReactionConfig
extends Resource
# How a boss reacts and punishes (D-17 fairness gates).

@export var flinch_poise: float = 60.0
@export var stagger_on_posture_break: bool = true
@export var punish_delay: float = 0.25
@export_range(0.0, 1.0, 0.01) var punish_base_chance: float = 0.3
@export_range(0.0, 1.0, 0.01) var punish_ramp: float = 0.25
@export var vision_cone_deg: float = 140.0
@export var requires_line_of_sight: bool = true
