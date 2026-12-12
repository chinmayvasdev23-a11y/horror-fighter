class_name PlaceholderStory
extends RefCounted
# The placeholder story of a run (S5.10), built in code (D-25): the storylets
# and bridge templates the transition director picks from, and the comic page
# they play on. Text is translation keys; {from_name}, {to_name} and {shared}
# are filled in when a line is shown (D-53).
#
#   opening          the placeholder comic (S5.6), with its door choice
#   after a victory  one of three resolutions
#   between bosses   a template for the motif the two share, else the fallback
#   before a fight   an introduction for the boss's body
#   halfway          the placeholder first-person path scene (S5.7)
#   at the end       an ending, another from the second playthrough on

const PAGE: StringName = &"run_transition"
const PANEL_AFTER: StringName = &"after"
const PANEL_BETWEEN: StringName = &"between"
const PANEL_BEFORE: StringName = &"before"
const OPENING: StringName = &"run_opening"
const MIDPOINT: StringName = &"run_midpoint"
const ENDING_FIRST: StringName = &"ending_first"
const ENDING_AGAIN: StringName = &"ending_again"
const RESOLUTIONS: int = 3
# Seconds a panel takes to reveal before its line follows by itself.
const PANEL_HOLD: float = 0.45
# F8's relation types, given to the motif templates in turn.
const RELATIONS := ["shared_victim", "shared_object", "cause_and_effect", "mirror", "predator_and_prey", "contamination"]


static func storylets() -> Array:
	var out: Array = []
	var opening: Storylet = _storylet(OPENING, Storylet.Kind.INTERSTITIAL, PlaceholderComic.sequence())
	# Any progress at all rules it out, so it opens a run and nothing else.
	opening.requirements = [Predicate.negate(Predicate.progress_at_least(0.001))] as Array[Predicate]
	out.append(opening)
	var midpoint: Storylet = _storylet(MIDPOINT, Storylet.Kind.INTERSTITIAL, rail_scene().sequence)
	midpoint.requirements = [Predicate.progress_at_least(0.5)] as Array[Predicate]
	out.append(midpoint)
	for n: int in RESOLUTIONS:
		var id: StringName = StringName("resolution_%d" % (n + 1))
		var resolution: Storylet = _storylet(id, Storylet.Kind.RESOLUTION, _slot(id, PANEL_AFTER, ComicReveal.FADE, ["RUN_AFTER_%d" % (n + 1)]))
		resolution.requirements = [Predicate.boss_outcome(&"", Encounter.OUTCOME_VICTORY)] as Array[Predicate]
		resolution.repeat = Storylet.Repeat.ALWAYS
		out.append(resolution)
	for body: int in PlaceholderRoster.BODY_COUNT:
		var body_name: String = PlaceholderRoster.BODY_NAMES[body]
		var id: StringName = StringName("intro_%s" % body_name)
		var intro: Storylet = _storylet(id, Storylet.Kind.INTRO, _slot(id, PANEL_BEFORE, ComicReveal.SLIDE, ["RUN_INTRO_%s" % body_name.to_upper()]))
		intro.boss_ids = PlaceholderRoster.ids_of_body(body)
		intro.repeat = Storylet.Repeat.ALWAYS
		out.append(intro)
	var first: Storylet = _storylet(ENDING_FIRST, Storylet.Kind.ENDING, _slot(ENDING_FIRST, PANEL_BEFORE, ComicReveal.FADE, ["RUN_ENDING_FIRST_1", "RUN_ENDING_FIRST_2"]))
	first.repeat = Storylet.Repeat.ALWAYS
	out.append(first)
	var again: Storylet = _storylet(ENDING_AGAIN, Storylet.Kind.ENDING, _slot(ENDING_AGAIN, PANEL_BEFORE, ComicReveal.FADE, ["RUN_ENDING_AGAIN_1", "RUN_ENDING_AGAIN_2"]))
	again.requirements = [Predicate.playthrough_at_least(2)] as Array[Predicate]
	again.repeat = Storylet.Repeat.ALWAYS
	out.append(again)
	return out


# One template per motif, and a fallback that fits any pair.
static func templates() -> Array:
	var out: Array = []
	for n: int in PlaceholderRoster.MOTIFS.size():
		var motif: String = PlaceholderRoster.MOTIFS[n]
		var template: BridgeTemplate = BridgeTemplate.new()
		template.id = StringName("motif_%s" % motif)
		template.relation = StringName(str(RELATIONS[n % RELATIONS.size()]))
		template.required_tags = PackedStringArray([motif])
		template.sequence = _slot(template.id, PANEL_BETWEEN, ComicReveal.SLIDE, ["RUN_BRIDGE_%s" % motif.to_upper()])
		out.append(template)
	var fallback: BridgeTemplate = BridgeTemplate.new()
	fallback.id = &"motif_none"
	fallback.strength = 0.0
	fallback.sequence = _slot(fallback.id, PANEL_BETWEEN, ComicReveal.SLIDE, ["RUN_BRIDGE_ANY"])
	out.append(fallback)
	return out


# The first-person path scene of the halfway storylet: the placeholder rail
# (S5.7), seen as a dream (S5.8).
static func rail_scene() -> RailSceneDef:
	var scene: RailSceneDef = PlaceholderRail.definition()
	var dream: PresentationStep = PresentationStep.new()
	dream.mode_id = &"dream"
	dream.enabled = true
	scene.sequence.steps.push_front(dream)
	return scene


# The comic page resolutions, bridges and introductions play on: what is over
# top left, the way on top right, what is ahead along the bottom.
static func page() -> ComicPageDef:
	var out: ComicPageDef = ComicPageDef.new()
	out.page_id = PAGE
	var after: ComicPanelDef = _panel(PANEL_AFTER, Rect2(0.02, 0.03, 0.47, 0.55), Color(0.16, 0.06, 0.07))
	after.layers = [
		_shape(-0.4, Color(0.08, 0.03, 0.04), [Vector2(-0.1, 0.7), Vector2(0.35, 0.52), Vector2(0.7, 0.66), Vector2(1.1, 0.55), Vector2(1.1, 1.1), Vector2(-0.1, 1.1)]),
		_shape(0.3, Color(0.3, 0.1, 0.1), [Vector2(0.44, 0.4), Vector2(0.56, 0.4), Vector2(0.62, 0.86), Vector2(0.38, 0.86)]),
	] as Array[ComicLayerDef]
	var between: ComicPanelDef = _panel(PANEL_BETWEEN, Rect2(0.51, 0.03, 0.47, 0.55), Color(0.1, 0.11, 0.14))
	between.layers = [
		_shape(-0.6, Color(0.2, 0.2, 0.24), [Vector2(0.45, 0.3), Vector2(0.55, 0.3), Vector2(0.95, 1.1), Vector2(0.05, 1.1)]),
		_shape(0.6, Color(0.05, 0.05, 0.07), [Vector2(0.1, -0.1), Vector2(0.2, -0.1), Vector2(0.14, 1.1), Vector2(0.04, 1.1)]),
	] as Array[ComicLayerDef]
	var before: ComicPanelDef = _panel(PANEL_BEFORE, Rect2(0.02, 0.61, 0.96, 0.36), Color(0.06, 0.03, 0.05))
	before.layers = [
		_shape(-0.3, Color(0.13, 0.09, 0.13), [Vector2(0.38, 1.1), Vector2(0.42, 0.2), Vector2(0.5, 0.06), Vector2(0.58, 0.2), Vector2(0.62, 1.1)]),
		_shape(0.2, Color(0.7, 0.55, 0.2), [Vector2(0.47, 0.22), Vector2(0.49, 0.2), Vector2(0.49, 0.26)]),
		_shape(0.2, Color(0.7, 0.55, 0.2), [Vector2(0.51, 0.2), Vector2(0.53, 0.22), Vector2(0.51, 0.26)]),
	] as Array[ComicLayerDef]
	out.panels = [after, between, before] as Array[ComicPanelDef]
	return out


static func _storylet(id: StringName, kind: Storylet.Kind, sequence: CinematicSequence) -> Storylet:
	var out: Storylet = Storylet.new()
	out.id = id
	out.kind = kind
	out.sequence = sequence
	return out


# One panel of the transition page, then its narration lines.
static func _slot(id: StringName, panel_id: StringName, transition: StringName, text_keys: Array) -> CinematicSequence:
	var out: CinematicSequence = CinematicSequence.new()
	out.sequence_id = id
	var panel: PanelStep = PanelStep.new()
	panel.page_id = PAGE
	panel.panel_id = panel_id
	panel.transition = transition
	panel.hold = PANEL_HOLD
	var steps: Array[SequenceStep] = [panel]
	for key: String in text_keys:
		var line: LineStep = LineStep.new()
		line.text_key = key
		steps.append(line)
	out.steps = steps
	return out


static func _panel(panel_id: StringName, rect: Rect2, background: Color) -> ComicPanelDef:
	var out: ComicPanelDef = ComicPanelDef.new()
	out.panel_id = panel_id
	out.rect = rect
	out.background = background
	var narration: ComicBalloonSlot = ComicBalloonSlot.new()
	narration.style = ComicBalloonSlot.BalloonStyle.NARRATION
	narration.rect = Rect2(0.04, 0.05, 0.62, 0.3) if rect.size.x < 0.9 else Rect2(0.02, 0.08, 0.34, 0.6)
	out.balloons = [narration] as Array[ComicBalloonSlot]
	return out


static func _shape(depth: float, color: Color, points: Array) -> ComicLayerDef:
	var layer: ComicLayerDef = ComicLayerDef.new()
	layer.depth = depth
	layer.color = color
	layer.points = PackedVector2Array(points)
	return layer
