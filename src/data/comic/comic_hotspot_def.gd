class_name ComicHotspotDef
extends Resource
# A collectible hidden in a panel (S5.6): nothing is drawn until the player
# looks at the right spot. S6.3 defines what the collectible is.

@export var collectible_id: StringName = &""
# In fractions of the panel.
@export var rect: Rect2 = Rect2(0.45, 0.45, 0.1, 0.1)


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, collectible_id != &"", "collectible_id is empty")
	DataValidation.check(errors, ComicPanelDef.is_inside_unit(rect), "rect must have a size and lie inside the panel")
	return errors
