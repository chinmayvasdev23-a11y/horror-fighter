class_name WarpWindow
extends TimedWindow
# Motion warping (D-13): inside the window the remaining root motion is
# skewed so the action ends stop_distance from the target, limited by
# max_distance and abandoned when the target is more than
# switch_off_angle_deg off the actor's forward direction.

@export var max_distance: float = 3.0
@export var stop_distance: float = 1.2
@export var switch_off_angle_deg: float = 120.0
@export var project_to_floor: bool = true
@export var align_rotation: bool = true
