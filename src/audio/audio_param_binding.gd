class_name AudioParamBinding
extends Resource
# Ties one audio parameter (an RTPC in Wwise terms, D-21) to one property of a
# playing event through a curve (technical design §10.2).
#
# The parameter value is mapped from [in_min, in_max] to 0..1, shaped by the
# curve (null = straight line) and then mapped onto [out_min, out_max]:
#   VOLUME_DB   an offset in dB added to the event's volume
#   PITCH       a multiplier on the pitch scale (1.0 = unchanged)
#   LOWPASS_HZ  a cutoff in Hz for the low-pass filter of the event's bus;
#               interpolated on a log scale, so equal steps sound equal. The
#               bus is shared, so the lowest cutoff asked for by any playing
#               event on it wins.

enum Target { VOLUME_DB, PITCH, LOWPASS_HZ }

@export var param: StringName = &""
@export var target: Target = Target.VOLUME_DB
@export var in_min: float = 0.0
@export var in_max: float = 1.0
@export var out_min: float = 0.0
@export var out_max: float = 0.0
# Shapes 0..1 into 0..1. Null = linear.
@export var curve: Curve = null
# Used while the parameter has never been set.
@export var default_value: float = 0.0


func evaluate(value: float) -> float:
	var t: float = 0.0
	if not is_equal_approx(in_max, in_min):
		t = clampf((value - in_min) / (in_max - in_min), 0.0, 1.0)
	if curve != null and curve.point_count > 0:
		t = clampf(curve.sample_baked(t), 0.0, 1.0)
	if target == Target.LOWPASS_HZ and out_min > 0.0 and out_max > 0.0:
		return exp(lerpf(log(out_min), log(out_max), t))
	return lerpf(out_min, out_max, t)


# The output when the binding has no effect: 0 dB, pitch 1, no filtering.
func neutral() -> float:
	match target:
		Target.PITCH:
			return 1.0
		Target.LOWPASS_HZ:
			return AudioBusSetup.LOWPASS_OPEN_HZ
	return 0.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if param == &"":
		errors.append("binding has no param name")
	if is_equal_approx(in_min, in_max):
		errors.append("binding %s: in_min and in_max are equal" % param)
	match target:
		Target.PITCH:
			if out_min <= 0.0 or out_max <= 0.0:
				errors.append("binding %s: pitch multipliers must be above 0" % param)
		Target.LOWPASS_HZ:
			if out_min < 20.0 or out_max < 20.0 or out_min > AudioBusSetup.LOWPASS_OPEN_HZ or out_max > AudioBusSetup.LOWPASS_OPEN_HZ:
				errors.append("binding %s: low-pass cutoffs must be within 20 to %d Hz" % [param, int(AudioBusSetup.LOWPASS_OPEN_HZ)])
	return errors
