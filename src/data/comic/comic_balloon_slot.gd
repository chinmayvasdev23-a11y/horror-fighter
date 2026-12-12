class_name ComicBalloonSlot
extends Resource
# Where one speaker's balloon goes in a panel (S5.6). The balloon is sized to
# its text, centred on `rect`, and never larger than it unless even the
# smallest text does not fit.

enum BalloonStyle { SPEECH, THOUGHT, SHOUT, NARRATION }

# The LineStep speaker_key this slot belongs to; empty serves anybody else.
@export var speaker_key: String = ""
# In fractions of the panel; it may reach past the panel's edge (0 to 1 is the
# panel itself).
@export var rect: Rect2 = Rect2(0.1, 0.05, 0.6, 0.3)
# What the tail points at (the speaker's mouth), in fractions of the panel.
@export var tail: Vector2 = Vector2(0.5, 0.7)
@export var style: BalloonStyle = BalloonStyle.SPEECH


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, rect.size.x > 0.0 and rect.size.y > 0.0, "rect must have a size")
	return errors
