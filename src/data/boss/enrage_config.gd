class_name EnrageConfig
extends Resource
# Enrage (D-17): more cadence and shorter idle gaps, never different frame
# data, so deflect timing stays learnable.

@export var enabled: bool = true
@export_range(0.0, 1.0, 0.01) var hp_threshold: float = 0.25
@export var after_seconds: float = -1.0
@export var cadence_mult: float = 1.15
@export var idle_gap_mult: float = 0.7
