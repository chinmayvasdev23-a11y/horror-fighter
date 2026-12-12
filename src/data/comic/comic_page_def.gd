class_name ComicPageDef
extends Resource
# One page of comic panels (S5.6, technical design §11.4). PanelStep names a
# page and a panel; ComicPresenter lays them out. Panels are listed in reading
# order and each keeps its place as fractions of the page, so a page fits any
# screen shape.

@export var page_id: StringName = &""
# The gutter colour behind the panels.
@export var paper: Color = Color(0.04, 0.035, 0.04)
@export var frame_color: Color = Color(0.84, 0.81, 0.74)
@export var panels: Array[ComicPanelDef] = []


func panel(panel_id: StringName) -> ComicPanelDef:
	for def: ComicPanelDef in panels:
		if def != null and def.panel_id == panel_id:
			return def
	return null


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, page_id != &"", "page_id is empty")
	DataValidation.check(errors, not panels.is_empty(), "a page needs a panel")
	var ids: Dictionary = {}
	var collectibles: Dictionary = {}
	for i: int in panels.size():
		var def: ComicPanelDef = panels[i]
		if def == null:
			errors.append("panel %d is empty" % i)
			continue
		DataValidation.merge(errors, "panel %s" % def.panel_id, def.validate())
		DataValidation.check(errors, not ids.has(def.panel_id), "duplicate panel_id %s" % def.panel_id)
		ids[def.panel_id] = true
		for spot: ComicHotspotDef in def.hotspots:
			if spot == null:
				continue
			DataValidation.check(errors, not collectibles.has(spot.collectible_id), "collectible %s is hidden twice" % spot.collectible_id)
			collectibles[spot.collectible_id] = true
	return errors
