class_name GlowDriver
extends RefCounted
# The emissive term of the retro material (S4.5, D-33). A move whose
# TelegraphCue has glow set lights its user while the telegraph is open: the
# glow rises from 0 to 1 over lead_time ending at the first active frame and
# fades out over FADE_OUT afterwards. Moves without glow add nothing. Eyes and
# cores (a boss that "asks for it") pass a constant base glow. The comfort
# option comfort/flash_reduction caps the result at REDUCED_CAP.
# Glow is cosmetic: it reads the action and never changes its timing (D-12).

const FADE_OUT: float = 0.2
const REDUCED_CAP: float = 0.5


# `time` is the seconds since the action started (ActionExecutor.time).
static func telegraph_glow(action: ActionDefinition, time: float) -> float:
	if action == null or action.telegraph == null or not action.telegraph.glow:
		return 0.0
	var first: float = action.first_active_time()
	if first < 0.0:
		return 0.0
	var lead: float = maxf(action.telegraph.lead_time, 0.01)
	var opens: float = first - lead
	if time < opens:
		return 0.0
	if time < first:
		return clampf((time - opens) / lead, 0.0, 1.0)
	return clampf(1.0 - (time - first) / FADE_OUT, 0.0, 1.0)


# The glow a fighter shows now: the stronger of its constant base glow and the
# running move's telegraph glow.
static func value(executor: ActionExecutor, base: float = 0.0, reduced: bool = false) -> float:
	var amount: float = clampf(base, 0.0, 1.0)
	if executor != null and executor.is_running():
		amount = maxf(amount, telegraph_glow(executor.action, executor.time))
	if reduced:
		amount = minf(amount, REDUCED_CAP)
	return amount
