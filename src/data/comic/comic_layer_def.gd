class_name ComicLayerDef
extends Resource
# One art layer of a comic panel (S5.6): a texture that fills the panel, or a
# flat inked shape. `depth` is how strongly it moves with parallax: 0 stays
# put, positive values are near the reader, negative values far behind.

@export var depth: float = 0.0
@export var texture: Texture2D = null
# The shape, in fractions of the panel; used when there is no texture. Points
# may lie outside 0 to 1, so a moving layer does not show its edge.
@export var points: PackedVector2Array = PackedVector2Array()
# The shape's fill, or a tint for the texture.
@export var color: Color = Color.WHITE
# Ink outline of the shape in pixels at a 720 pixel high page; 0 draws none.
@export var ink_width: float = 3.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.in_range(errors, depth, -1.0, 1.0, "depth")
	DataValidation.check(errors, texture != null or points.size() >= 3, "needs a texture or a shape of three points")
	DataValidation.check(errors, ink_width >= 0.0, "ink_width must not be negative")
	return errors
