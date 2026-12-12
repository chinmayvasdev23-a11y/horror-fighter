class_name PlaceholderComic
extends RefCounted
# A two-page placeholder comic (S5.6), built in code: a corridor with parallax,
# a live 3D figure, an eye that bleeds over the page, hidden collectibles, and a
# short sequence with lines and a choice. Tests and the capture use it; the
# placeholder run (S5.10) can too.

const LIVE_SCRIPT: Script = preload("res://src/placeholder/placeholder_comic_live.gd")
const PAGE_ONE: StringName = &"placeholder_one"
const PAGE_TWO: StringName = &"placeholder_two"
const SPEAKER: String = "COMIC_SPEAKER_KEEPER"
const CHOICE: StringName = &"placeholder_door"


static func pages() -> Array[ComicPageDef]:
	var out: Array[ComicPageDef] = [PlaceholderComic.page_one(), PlaceholderComic.page_two()]
	return out


static func page_one() -> ComicPageDef:
	var page: ComicPageDef = ComicPageDef.new()
	page.page_id = PAGE_ONE
	var panels: Array[ComicPanelDef] = [PlaceholderComic._corridor(), PlaceholderComic._keeper(), PlaceholderComic._eye()]
	page.panels = panels
	return page


static func page_two() -> ComicPageDef:
	var page: ComicPageDef = ComicPageDef.new()
	page.page_id = PAGE_TWO
	var splash: ComicPanelDef = PlaceholderComic._corridor()
	splash.panel_id = &"splash"
	splash.rect = Rect2(0.02, 0.03, 0.96, 0.94)
	splash.background = Color(0.2, 0.08, 0.09)
	splash.hotspots.clear()
	splash.lettering.clear()
	var panels: Array[ComicPanelDef] = [splash]
	page.panels = panels
	return page


# Panels, lines and a choice over both pages.
static func sequence() -> CinematicSequence:
	var out: CinematicSequence = CinematicSequence.new()
	out.sequence_id = &"placeholder_comic"
	var choice: ChoiceStep = ChoiceStep.new()
	choice.choice_id = CHOICE
	choice.prompt_key = "COMIC_DEMO_PROMPT"
	var options: Array[ChoiceOption] = [
		PlaceholderComic._option(&"open", "COMIC_DEMO_OPEN"),
		PlaceholderComic._option(&"leave", "COMIC_DEMO_LEAVE"),
	]
	choice.options = options
	var steps: Array[SequenceStep] = [
		PlaceholderComic._panel(PAGE_ONE, &"corridor", ComicReveal.FADE),
		PlaceholderComic._line("", "COMIC_DEMO_DOOR"),
		PlaceholderComic._panel(PAGE_ONE, &"keeper", ComicReveal.SLIDE),
		PlaceholderComic._line(SPEAKER, "COMIC_DEMO_WHO"),
		PlaceholderComic._panel(PAGE_ONE, &"eye", ComicReveal.BLEED),
		choice,
		PlaceholderComic._panel(PAGE_TWO, &"splash", ComicReveal.PAGE_TURN),
	]
	out.steps = steps
	return out


# A live 3D scene as a PackedScene, as content would save one.
static func live_scene() -> PackedScene:
	var root: Node3D = Node3D.new()
	root.name = "ComicLive"
	root.set_script(LIVE_SCRIPT)
	var scene: PackedScene = PackedScene.new()
	scene.pack(root)
	root.free()
	return scene


# A doorway at the end of a passage: far wall, door, side walls, a near post.
static func _corridor() -> ComicPanelDef:
	var panel: ComicPanelDef = ComicPanelDef.new()
	panel.panel_id = &"corridor"
	panel.rect = Rect2(0.02, 0.03, 0.55, 0.55)
	panel.background = Color(0.1, 0.11, 0.14)
	var layers: Array[ComicLayerDef] = [
		PlaceholderComic._shape(-0.8, Color(0.16, 0.17, 0.21), [Vector2(0.28, 0.12), Vector2(0.72, 0.12), Vector2(0.72, 0.82), Vector2(0.28, 0.82)]),
		PlaceholderComic._shape(-0.6, Color(0.32, 0.12, 0.1), [Vector2(0.42, 0.34), Vector2(0.58, 0.34), Vector2(0.58, 0.82), Vector2(0.42, 0.82)]),
		PlaceholderComic._shape(-0.2, Color(0.22, 0.2, 0.22), [Vector2(-0.1, -0.1), Vector2(0.28, 0.12), Vector2(0.28, 0.82), Vector2(-0.1, 1.1)]),
		PlaceholderComic._shape(-0.2, Color(0.24, 0.22, 0.24), [Vector2(1.1, -0.1), Vector2(0.72, 0.12), Vector2(0.72, 0.82), Vector2(1.1, 1.1)]),
		PlaceholderComic._shape(0.2, Color(0.17, 0.14, 0.12), [Vector2(0.28, 0.82), Vector2(0.72, 0.82), Vector2(1.1, 1.1), Vector2(-0.1, 1.1)]),
		PlaceholderComic._shape(1.0, Color(0.05, 0.04, 0.05), [Vector2(0.86, -0.1), Vector2(0.95, -0.1), Vector2(0.92, 1.1), Vector2(0.83, 1.1)]),
	]
	panel.layers = layers
	var creak: ComicLetteringDef = ComicLetteringDef.new()
	creak.text_key = "COMIC_SFX_CREAK"
	creak.position = Vector2(0.71, 0.3)
	creak.font_size = 46
	var lettering: Array[ComicLetteringDef] = [creak]
	panel.lettering = lettering
	var narration: ComicBalloonSlot = ComicBalloonSlot.new()
	narration.style = ComicBalloonSlot.BalloonStyle.NARRATION
	narration.rect = Rect2(0.03, 0.04, 0.52, 0.22)
	var balloons: Array[ComicBalloonSlot] = [narration]
	panel.balloons = balloons
	var key: ComicHotspotDef = ComicHotspotDef.new()
	key.collectible_id = &"placeholder_key"
	key.rect = Rect2(0.3, 0.84, 0.1, 0.12)
	var hotspots: Array[ComicHotspotDef] = [key]
	panel.hotspots = hotspots
	return panel


static func _keeper() -> ComicPanelDef:
	var panel: ComicPanelDef = ComicPanelDef.new()
	panel.panel_id = &"keeper"
	panel.rect = Rect2(0.59, 0.03, 0.39, 0.55)
	panel.background = Color(0.07, 0.02, 0.03)
	panel.live_scene = PlaceholderComic.live_scene()
	var slot: ComicBalloonSlot = ComicBalloonSlot.new()
	slot.speaker_key = SPEAKER
	slot.rect = Rect2(-0.2, 0.03, 0.72, 0.34)
	slot.tail = Vector2(0.64, 0.24)
	var balloons: Array[ComicBalloonSlot] = [slot]
	panel.balloons = balloons
	return panel


static func _eye() -> ComicPanelDef:
	var panel: ComicPanelDef = ComicPanelDef.new()
	panel.panel_id = &"eye"
	panel.rect = Rect2(0.02, 0.61, 0.96, 0.36)
	panel.background = Color(0.06, 0.03, 0.04)
	panel.boil = 2.5
	var lids: Array = []
	var iris: Array = []
	var pupil: Array = []
	for i: int in 24:
		var angle: float = TAU * float(i) / 24.0
		lids.append(Vector2(0.5 + cos(angle) * 0.34, 0.5 + sin(angle) * 0.3 * absf(sin(angle))))
		iris.append(Vector2(0.5 + cos(angle) * 0.09, 0.5 + sin(angle) * 0.26))
		pupil.append(Vector2(0.5 + cos(angle) * 0.02, 0.5 + sin(angle) * 0.22))
	var layers: Array[ComicLayerDef] = [
		PlaceholderComic._shape(0.0, Color(0.8, 0.74, 0.66), lids),
		PlaceholderComic._shape(0.3, Color(0.62, 0.42, 0.06), iris),
		PlaceholderComic._shape(0.4, Color(0.02, 0.01, 0.01), pupil),
	]
	panel.layers = layers
	var thud: ComicLetteringDef = ComicLetteringDef.new()
	thud.text_key = "COMIC_SFX_THUD"
	thud.position = Vector2(0.14, 0.3)
	thud.font_size = 80
	thud.rotation_deg = 10.0
	thud.color = Color(0.8, 0.1, 0.08)
	thud.outline_color = Color(0.95, 0.9, 0.8)
	var lettering: Array[ComicLetteringDef] = [thud]
	panel.lettering = lettering
	var tooth: ComicHotspotDef = ComicHotspotDef.new()
	tooth.collectible_id = &"placeholder_tooth"
	tooth.rect = Rect2(0.86, 0.6, 0.08, 0.2)
	var hotspots: Array[ComicHotspotDef] = [tooth]
	panel.hotspots = hotspots
	return panel


static func _shape(depth: float, color: Color, points: Array) -> ComicLayerDef:
	var layer: ComicLayerDef = ComicLayerDef.new()
	layer.depth = depth
	layer.color = color
	layer.points = PackedVector2Array(points)
	return layer


static func _panel(page_id: StringName, panel_id: StringName, transition: StringName) -> PanelStep:
	var step: PanelStep = PanelStep.new()
	step.page_id = page_id
	step.panel_id = panel_id
	step.transition = transition
	return step


static func _line(speaker_key: String, text_key: String) -> LineStep:
	var step: LineStep = LineStep.new()
	step.speaker_key = speaker_key
	step.text_key = text_key
	return step


static func _option(option_id: StringName, text_key: String) -> ChoiceOption:
	var option: ChoiceOption = ChoiceOption.new()
	option.option_id = option_id
	option.text_key = text_key
	return option
