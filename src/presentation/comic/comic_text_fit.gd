class_name ComicTextFit
extends RefCounted
# Balloon auto-fit (S5.6): the largest font size at which a wrapped text fits
# an area. Measuring and drawing both go through Font's multiline string calls
# with the same width and break flags, so what was measured is what is drawn.

const BREAK_FLAGS: int = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE

var font_size: int = 0
# The wrapped text's size at font_size; x is its widest line.
var text_size: Vector2 = Vector2.ZERO
# The width it was wrapped to (draw with the same one).
var wrap_width: float = 0.0
# False when even the smallest font does not fit: the balloon then grows.
var fits: bool = false


static func fit(font: Font, text: String, max_size: Vector2, max_font: int, min_font: int) -> ComicTextFit:
	var out: ComicTextFit = ComicTextFit.new()
	out.wrap_width = maxf(floorf(max_size.x), 1.0)
	var size_px: int = maxi(max_font, min_font)
	while true:
		var measured: Vector2 = font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, out.wrap_width, size_px, -1, BREAK_FLAGS)
		out.font_size = size_px
		out.text_size = measured
		out.fits = measured.x <= out.wrap_width + 0.5 and measured.y <= max_size.y + 0.5
		if out.fits or size_px <= min_font:
			break
		size_px -= 1
	return out
