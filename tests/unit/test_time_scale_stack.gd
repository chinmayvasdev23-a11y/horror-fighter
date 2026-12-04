extends TestCase


func test_default_is_one() -> void:
	var s: TimeScaleStack = TimeScaleStack.new()
	assert_almost(s.effective_scale(), 1.0)


func test_highest_priority_wins() -> void:
	var s: TimeScaleStack = TimeScaleStack.new()
	s.request(&"slow", 0.5, 10)
	s.request(&"cinematic", 0.2, 50)
	s.request(&"minor", 0.9, 5)
	assert_almost(s.effective_scale(), 0.2)
	s.release(&"cinematic")
	assert_almost(s.effective_scale(), 0.5)


func test_ties_go_to_latest() -> void:
	var s: TimeScaleStack = TimeScaleStack.new()
	s.request(&"a", 0.5, 10)
	s.request(&"b", 0.7, 10)
	assert_almost(s.effective_scale(), 0.7)


func test_durations_expire() -> void:
	var s: TimeScaleStack = TimeScaleStack.new()
	s.request(&"burst", 0.3, 10, 0.5)
	s.tick(0.3)
	assert_almost(s.effective_scale(), 0.3)
	s.tick(0.3)
	assert_almost(s.effective_scale(), 1.0)
	assert_false(s.has_request(&"burst"))


func test_rerequest_replaces() -> void:
	var s: TimeScaleStack = TimeScaleStack.new()
	s.request(&"x", 0.5, 10)
	s.request(&"x", 0.8, 10)
	s.release(&"x")
	assert_almost(s.effective_scale(), 1.0)
