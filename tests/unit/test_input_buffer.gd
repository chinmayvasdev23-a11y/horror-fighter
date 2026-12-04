extends TestCase

func test_attack_lifetime_is_200ms() -> void:
	var b: InputBuffer = InputBuffer.new()
	assert_true(b.push(InputBuffer.Command.LIGHT))
	b.tick(0.19)
	assert_eq(b.peek(), InputBuffer.Command.LIGHT)
	b.tick(0.02)
	assert_eq(b.peek(), InputBuffer.Command.NONE)


func test_default_lifetime_is_167ms() -> void:
	var b: InputBuffer = InputBuffer.new()
	b.push(InputBuffer.Command.DODGE)
	b.tick(0.16)
	assert_eq(b.peek(), InputBuffer.Command.DODGE)
	b.tick(0.01)
	assert_eq(b.peek(), InputBuffer.Command.NONE)


func test_deflect_lifetime_is_100ms() -> void:
	var b: InputBuffer = InputBuffer.new()
	b.push(InputBuffer.Command.DEFLECT)
	b.tick(0.09)
	assert_eq(b.peek(), InputBuffer.Command.DEFLECT)
	b.tick(0.02)
	assert_eq(b.peek(), InputBuffer.Command.NONE)


func test_priority_rules() -> void:
	var b: InputBuffer = InputBuffer.new()
	b.push(InputBuffer.Command.DODGE)
	assert_false(b.push(InputBuffer.Command.LIGHT), "lower priority cannot replace")
	assert_eq(b.peek(), InputBuffer.Command.DODGE)
	assert_true(b.push(InputBuffer.Command.JUMP), "equal priority replaces")
	assert_eq(b.peek(), InputBuffer.Command.JUMP)
	assert_true(b.push(InputBuffer.Command.DEFLECT), "higher priority replaces")
	assert_eq(b.peek(), InputBuffer.Command.DEFLECT)


func test_replacement_resets_age() -> void:
	var b: InputBuffer = InputBuffer.new()
	b.push(InputBuffer.Command.LIGHT)
	b.tick(0.15)
	b.push(InputBuffer.Command.HEAVY)
	b.tick(0.15)
	assert_eq(b.peek(), InputBuffer.Command.HEAVY)


func test_survives_hit_stop() -> void:
	var b: InputBuffer = InputBuffer.new()
	b.push(InputBuffer.Command.LIGHT)
	for i: int in 30:
		b.tick(0.0)
	assert_eq(b.peek(), InputBuffer.Command.LIGHT)


func test_stun_gate_accepts_only_last_150ms() -> void:
	var b: InputBuffer = InputBuffer.new()
	b.push(InputBuffer.Command.LIGHT)
	b.begin_stun(0.5)
	assert_eq(b.peek(), InputBuffer.Command.NONE, "stun flushes the buffer")
	assert_false(b.push(InputBuffer.Command.LIGHT))
	b.tick(0.34)
	assert_false(b.push(InputBuffer.Command.LIGHT), "0.16 s of stun left")
	b.tick(0.02)
	assert_true(b.push(InputBuffer.Command.LIGHT), "0.14 s of stun left")


func test_consume_clears() -> void:
	var b: InputBuffer = InputBuffer.new()
	b.push(InputBuffer.Command.HEAVY, {"direction": Vector2.UP})
	assert_eq(b.peek_data().get("direction"), Vector2.UP)
	assert_eq(b.consume(), InputBuffer.Command.HEAVY)
	assert_false(b.has_command())
