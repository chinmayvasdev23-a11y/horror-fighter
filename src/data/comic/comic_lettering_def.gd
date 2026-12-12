class_name ComicLetteringDef
extends Resource
# A sound-effect word drawn into a panel (S5.6): big tilted letters with a
# thick outline, translated like any other text.

@export var text_key: String = ""
# The centre of the word, in fractions of the panel.
@export var position: Vector2 = Vector2(0.5, 0.5)
# Letter height in pixels at a 720 pixel high page.
@export var font_size: int = 64
@export var rotation_deg: float = -8.0
@export var color: Color = Color(0.95, 0.9, 0.8)
@export var outline_color: Color = Color(0.02, 0.02, 0.02)


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, text_key != "", "text_key is empty")
	DataValidation.check(errors, font_size > 0, "font_size must be positive")
	return errors
