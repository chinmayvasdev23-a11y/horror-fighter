class_name DefenseWindow
extends TimedWindow
# A deflect or guard window. Deflect windows can be shortened at runtime by
# the mash rule (D-05) without editing the data.

enum Kind { DEFLECT, GUARD }

@export var kind: Kind = Kind.DEFLECT
