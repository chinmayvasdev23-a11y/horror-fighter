class_name RailScene
extends Node3D
# Plays one first-person path scene (S5.7, technical design 11.5): a RailView,
# the RailStage that connects it and the Sequencer that runs the scene's steps.
# Add it to a 3D world built around the scene's path, then call play().

signal finished(reason: StringName)

var view: RailView = null
var stage: RailStage = null
var sequencer: Sequencer = Sequencer.new()
# func(view: RailView, driver: Sequencer) -> RailStage, for a stage of the
# owner's own (the story's, S5.10); a plain RailStage otherwise.
var stage_factory: Callable = Callable()


func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	view = RailView.new()
	view.name = "View"
	add_child(view)
	sequencer.finished.connect(_on_finished)


# `found` lists the collectibles already in the save.
func play(scene: RailSceneDef, found: Array = []) -> void:
	sequencer.abort(Sequencer.ABORT_REPLACED)
	view.close()
	view.load_scene(scene)
	view.set_found(found)
	view.open()
	if stage_factory.is_valid():
		stage = stage_factory.call(view, sequencer) as RailStage
	else:
		stage = RailStage.new(view, sequencer)
	sequencer.play(scene.sequence, stage)


# One frame: the walk and the look, then the sequence.
func step(delta: float) -> void:
	view.advance(delta)
	sequencer.tick(delta)


func _process(delta: float) -> void:
	step(delta)


func _exit_tree() -> void:
	sequencer.abort(&"left")


func _on_finished(reason: StringName) -> void:
	finished.emit(reason)
