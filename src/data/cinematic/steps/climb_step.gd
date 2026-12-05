class_name ClimbStep
extends SequenceStep
# Attaches a climbing actor to a zone on another actor's body, or detaches
# it (S3.6 v2, D-30): a colossus grabbing the player, a cinematic ending
# with the player thrown off.

@export var attach: bool = true
@export var actor: StringName = &"player"
@export var carrier: StringName = &""
@export var zone_id: StringName = &""


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, actor != &"", "actor is empty")
	if attach:
		DataValidation.check(errors, carrier != &"" and zone_id != &"", "attaching needs a carrier and a zone_id")
	return errors
