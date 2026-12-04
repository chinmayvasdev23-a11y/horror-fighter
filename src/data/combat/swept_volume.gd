class_name SweptVolume
extends Resource
# One hit volume: a capsule between two points, swept between ticks (D-04).
# SOCKETS reads two named sockets from the rig. The procedural modes describe
# the path in the actor's local space (forward is -Z, up is +Y) so
# placeholder actors work without animation:
#   ARC        horizontal swing; angles in degrees around +Y, 0 = forward,
#              positive = toward the actor's left.
#   THRUST     the tip moves from start_offset to end_offset; the capsule
#              trails the tip by blade_length.
#   SLAM       vertical swing in front; angles are elevation in degrees
#              (90 = straight up, 0 = level, negative = into the floor),
#              pivoting at height.
#   SHOCKWAVE  a ring on the floor whose radius grows from inner_radius to
#              outer_radius; height is the ring's top (jump over it).
# Progress through the active window is eased with ease(u, ease_curve).

enum Mode { SOCKETS, ARC, THRUST, SLAM, SHOCKWAVE }

@export var hit_group: int = 0
@export var mode: Mode = Mode.ARC
@export var radius: float = 0.25
@export var max_hits: int = 1
@export var rehit_cooldown: float = 0.15
@export var check_line_of_sight: bool = false

@export_group("Sockets")
@export var socket_a: StringName = &""
@export var socket_b: StringName = &""

@export_group("Arc, slam and shockwave")
@export var start_angle_deg: float = -70.0
@export var end_angle_deg: float = 70.0
@export var inner_radius: float = 0.4
@export var outer_radius: float = 2.0
@export var height: float = 1.2
@export var end_height: float = 1.2

@export_group("Thrust")
@export var start_offset: Vector3 = Vector3(0.0, 1.2, -0.5)
@export var end_offset: Vector3 = Vector3(0.0, 1.2, -2.5)
@export var blade_length: float = 1.0

@export_group("Timing")
@export var ease_curve: float = 1.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, radius > 0.0, "radius must be above 0")
	DataValidation.check(errors, max_hits >= 1, "max_hits must be at least 1")
	DataValidation.check(errors, rehit_cooldown >= 0.0, "rehit_cooldown cannot be negative")
	match mode:
		Mode.SOCKETS:
			DataValidation.check(errors, socket_a != &"" and socket_b != &"", "SOCKETS mode needs socket_a and socket_b")
		Mode.ARC, Mode.SLAM:
			DataValidation.check(errors, outer_radius > inner_radius, "outer_radius must exceed inner_radius")
		Mode.THRUST:
			DataValidation.check(errors, blade_length > 0.0, "blade_length must be above 0")
		Mode.SHOCKWAVE:
			DataValidation.check(errors, outer_radius > inner_radius, "outer_radius must exceed inner_radius")
	return errors
