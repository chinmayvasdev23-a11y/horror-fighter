class_name ArenaRenderSettings
extends RefCounted
# Render distances of an arena (S3.9, D-29): how far the sun casts shadows,
# where depth fog is complete and the camera's far plane. Each defaults from
# the boss's scale tier; ArenaDefinition overrides any of them (-1 keeps the
# default). The numbers are provisional until there is real art (S3.10,
# S3.11). Fog depth only applies to an environment that has fog on: whether an
# arena has fog stays the arena's choice.

const SHADOW_DISTANCE: StringName = &"shadow_distance"
const FOG_DEPTH: StringName = &"fog_depth"
const FAR_PLANE: StringName = &"far_plane"

# Per BossDefinition.ScaleTier (S, M, L, XL), in metres.
const TIER_SHADOW_DISTANCE := [40.0, 60.0, 120.0, 250.0]
const TIER_FOG_DEPTH := [80.0, 120.0, 250.0, 600.0]
const TIER_FAR_PLANE := [200.0, 300.0, 500.0, 1200.0]

# Node metadata holding what apply() replaced, for restore().
const META_SHADOW: StringName = &"arena_shadow_distance"
const META_ENVIRONMENT: StringName = &"arena_authored_environment"


# The tier a fight is framed for: the largest among its bosses.
static func largest_tier(encounter: EncounterDefinition, bosses: Dictionary) -> BossDefinition.ScaleTier:
	var largest: int = BossDefinition.ScaleTier.S
	if encounter != null:
		for id: String in encounter.boss_ids():
			var boss: BossDefinition = bosses.get(StringName(id), null)
			if boss != null:
				largest = maxi(largest, boss.scale_tier)
	return largest as BossDefinition.ScaleTier


# {SHADOW_DISTANCE, FOG_DEPTH, FAR_PLANE} -> metres.
static func resolve(arena: ArenaDefinition, tier: BossDefinition.ScaleTier) -> Dictionary:
	var out: Dictionary = {
		SHADOW_DISTANCE: TIER_SHADOW_DISTANCE[tier],
		FOG_DEPTH: TIER_FOG_DEPTH[tier],
		FAR_PLANE: TIER_FAR_PLANE[tier],
	}
	if arena != null:
		if arena.shadow_distance > 0.0:
			out[SHADOW_DISTANCE] = arena.shadow_distance
		if arena.fog_depth > 0.0:
			out[FOG_DEPTH] = arena.fog_depth
		if arena.far_plane > 0.0:
			out[FAR_PLANE] = arena.far_plane
	return out


# Applies the shadow distance and fog depth to the lights and environments
# under `root`. The camera is the caller's: set its `far` to FAR_PLANE.
static func apply(root: Node, values: Dictionary) -> void:
	if root == null:
		return
	if root is DirectionalLight3D:
		var sun: DirectionalLight3D = root
		if not sun.has_meta(META_SHADOW):
			sun.set_meta(META_SHADOW, sun.directional_shadow_max_distance)
		var shadows: float = values[SHADOW_DISTANCE]
		sun.directional_shadow_max_distance = shadows
	if root is WorldEnvironment:
		_apply_fog(root as WorldEnvironment, values)
	for child: Node in root.get_children():
		apply(child, values)


# Puts back what apply() replaced under `root`.
static func restore(root: Node) -> void:
	if root == null:
		return
	if root is DirectionalLight3D and root.has_meta(META_SHADOW):
		var shadows: float = root.get_meta(META_SHADOW)
		(root as DirectionalLight3D).directional_shadow_max_distance = shadows
		root.remove_meta(META_SHADOW)
	if root is WorldEnvironment and root.has_meta(META_ENVIRONMENT):
		var authored: Environment = root.get_meta(META_ENVIRONMENT)
		ArenaSwitch.set_environment(root as WorldEnvironment, authored)
		root.remove_meta(META_ENVIRONMENT)
	for child: Node in root.get_children():
		restore(child)


# The environment is copied first: a scene's resource is shared by every
# instance of it.
static func _apply_fog(node: WorldEnvironment, values: Dictionary) -> void:
	var current: Environment = ArenaSwitch.environment_of(node)
	if current == null or not current.fog_enabled:
		return
	if not node.has_meta(META_ENVIRONMENT):
		node.set_meta(META_ENVIRONMENT, current)
		current = current.duplicate() as Environment
		ArenaSwitch.set_environment(node, current)
	var depth: float = values[FOG_DEPTH]
	current.fog_mode = Environment.FOG_MODE_DEPTH
	current.fog_depth_end = depth
	current.fog_depth_begin = minf(current.fog_depth_begin, depth * 0.5)
