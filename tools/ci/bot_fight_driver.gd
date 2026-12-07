class_name BotFightDriver
extends Node
# Plays the S3.11 player bot in a scene fight (S3.16) and keeps its FightLog.
# It runs at physics priority -10, before the CombatWorld (0), so the bot's
# presses are in the intent when the combat step reads them, and the log reads
# the tick the world, the special director (50) and the encounter (100) have
# just finished: each call first logs the previous tick, then lets the bot
# think for the next one. finish() logs the last tick.
#
# The bot starts when the encounter's fight begins (not during the intro) and
# stops when it ends.

const STEP_PRIORITY: int = -10
const BOT_SEED: int = 1

var bot: PlayerBot = null
var fight_log: FightLog = null
var world: CombatWorld = null
var encounter: Encounter = null
var director: SpecialDirector = null
var player: SimFighter = null


func _init() -> void:
	process_physics_priority = STEP_PRIORITY


# `run_seed` picks the bot's rolls (the same seed plays the same fight).
func bind(combat_world: CombatWorld, fight: Encounter, special_director: SpecialDirector, player_actor: CombatActor, boss_index: int = 0, run_seed: int = BOT_SEED) -> void:
	world = combat_world
	encounter = fight
	director = special_director
	player = player_actor.fighter
	var brain: PlayerBrain = player.brain as PlayerBrain
	var generator: DeterministicRng = DeterministicRng.new(DeterministicRng.derive(run_seed, ["bot", String(fight.definition.encounter_id), boss_index]))
	bot = PlayerBot.new(brain, generator)
	fight_log = FightLog.new(world.sim, encounter, director.runner, player.id, encounter.main_boss_id())


func _physics_process(delta: float) -> void:
	if bot == null or world == null or world.paused:
		return
	fight_log.step(delta)
	if encounter.state != Encounter.State.FIGHT:
		return
	bot.think(player, world.sim, director.runner, delta)


# Logs the tick before the last and puts the bot's hands down.
func finish() -> void:
	if fight_log != null:
		fight_log.step(1.0 / 60.0)
	if bot != null:
		bot.brain.intent.clear_all()
