class_name TestCase
extends RefCounted
# Base class for tests run by tests/test_runner.gd.
# Write test_* methods; each runs on a fresh instance after before_each().
# Assertions record failures instead of stopping the test, so one run reports
# every broken expectation. A method may use await (integration tests).

var _failures: PackedStringArray = PackedStringArray()
var _assertions: int = 0


func before_each() -> void:
	pass


func after_each() -> void:
	pass


func failures() -> PackedStringArray:
	return _failures


func assertion_count() -> int:
	return _assertions


func fail(message: String) -> void:
	_assertions += 1
	_failures.append(message)


func assert_true(condition: bool, message: String = "") -> void:
	_assertions += 1
	if not condition:
		_failures.append(_msg("expected true", message))


func assert_false(condition: bool, message: String = "") -> void:
	_assertions += 1
	if condition:
		_failures.append(_msg("expected false", message))


func assert_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	_assertions += 1
	if typeof(actual) != typeof(expected) and not (_is_number(actual) and _is_number(expected)):
		_failures.append(_msg("expected %s (%s), got %s (%s)" % [str(expected), type_string(typeof(expected)), str(actual), type_string(typeof(actual))], message))
	elif actual != expected:
		_failures.append(_msg("expected %s, got %s" % [str(expected), str(actual)], message))


func assert_ne(actual: Variant, unexpected: Variant, message: String = "") -> void:
	_assertions += 1
	if typeof(actual) == typeof(unexpected) and actual == unexpected:
		_failures.append(_msg("did not expect %s" % str(actual), message))


func assert_almost(actual: float, expected: float, tolerance: float = 0.0001, message: String = "") -> void:
	_assertions += 1
	if absf(actual - expected) > tolerance:
		_failures.append(_msg("expected %.6f +/- %.6f, got %.6f" % [expected, tolerance, actual], message))


func assert_vec_almost(actual: Vector3, expected: Vector3, tolerance: float = 0.0001, message: String = "") -> void:
	_assertions += 1
	if actual.distance_to(expected) > tolerance:
		_failures.append(_msg("expected %s +/- %.6f, got %s" % [str(expected), tolerance, str(actual)], message))


func assert_between(actual: float, low: float, high: float, message: String = "") -> void:
	_assertions += 1
	if actual < low or actual > high:
		_failures.append(_msg("expected %.6f to be within [%.6f, %.6f]" % [actual, low, high], message))


func assert_gt(actual: float, bound: float, message: String = "") -> void:
	_assertions += 1
	if not actual > bound:
		_failures.append(_msg("expected %.6f > %.6f" % [actual, bound], message))


func assert_lt(actual: float, bound: float, message: String = "") -> void:
	_assertions += 1
	if not actual < bound:
		_failures.append(_msg("expected %.6f < %.6f" % [actual, bound], message))


func assert_null(value: Variant, message: String = "") -> void:
	_assertions += 1
	if value != null:
		_failures.append(_msg("expected null, got %s" % str(value), message))


func assert_not_null(value: Variant, message: String = "") -> void:
	_assertions += 1
	if value == null:
		_failures.append(_msg("expected a value, got null", message))


func assert_has(container: Variant, item: Variant, message: String = "") -> void:
	_assertions += 1
	var found: bool = false
	if container is Dictionary:
		found = (container as Dictionary).has(item)
	elif container is Array:
		found = (container as Array).has(item)
	elif container is PackedStringArray:
		found = (container as PackedStringArray).has(str(item))
	elif container is String:
		found = (container as String).contains(str(item))
	if not found:
		_failures.append(_msg("expected %s to contain %s" % [str(container), str(item)], message))


func assert_empty(container: Variant, message: String = "") -> void:
	_assertions += 1
	if _size_of(container) != 0:
		_failures.append(_msg("expected empty, got %s" % str(container), message))


func assert_not_empty(container: Variant, message: String = "") -> void:
	_assertions += 1
	if _size_of(container) == 0:
		_failures.append(_msg("expected a non-empty value", message))


func _size_of(container: Variant) -> int:
	if container is Dictionary:
		return (container as Dictionary).size()
	if container is Array:
		return (container as Array).size()
	if container is PackedStringArray:
		return (container as PackedStringArray).size()
	if container is String:
		return (container as String).length()
	return -1


func _is_number(v: Variant) -> bool:
	return typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT


func _msg(what: String, message: String) -> String:
	if message.is_empty():
		return what
	return "%s: %s" % [message, what]
