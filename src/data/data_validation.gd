class_name DataValidation
extends RefCounted
# Helpers shared by every schema's validate() method. Messages are written
# for content authors: they name the resource and the field.


static func check(errors: PackedStringArray, condition: bool, message: String) -> void:
	if not condition:
		errors.append(message)


static func merge(errors: PackedStringArray, label: String, more: PackedStringArray) -> void:
	for m: String in more:
		errors.append("%s: %s" % [label, m])


static func label_of(resource: Resource, fallback: String) -> String:
	if resource == null:
		return fallback
	if not resource.resource_path.is_empty():
		return resource.resource_path.get_file()
	return fallback


static func in_range(errors: PackedStringArray, value: float, lo: float, hi: float, field_name: String) -> void:
	if value < lo or value > hi:
		errors.append("%s is %s; expected %s to %s" % [field_name, str(value), str(lo), str(hi)])
