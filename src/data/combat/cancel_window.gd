class_name CancelWindow
extends TimedWindow
# Inside this window the action may be cancelled into any action carrying one
# of into_tags. hit_confirm_only windows open only after this action has hit
# or been blocked (normal-to-special cancels, D-07).

@export var into_tags: PackedStringArray = PackedStringArray()
@export var hit_confirm_only: bool = false


func accepts(tags: PackedStringArray, hit_confirmed: bool) -> bool:
	if hit_confirm_only and not hit_confirmed:
		return false
	for tag: String in tags:
		if into_tags.has(tag):
			return true
	return false
