class_name InvulnWindow
extends TimedWindow
# Invulnerability. FULL ignores every hit; LOWER_BODY ignores LOW hits and
# lower hurt capsules; GRAB ignores grabs; PROJECTILE ignores projectiles.
# Contacts before perfect_until (action time) count as a perfect evade.

enum Kind { FULL, LOWER_BODY, GRAB, PROJECTILE }

@export var kind: Kind = Kind.FULL
@export var perfect_until: float = -1.0


func is_perfect_at(t: float) -> bool:
	return perfect_until > start and t < perfect_until
