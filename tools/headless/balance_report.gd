class_name BalanceReport
extends RefCounted
# Turns the reports of many BalanceFight runs into one row per boss and boss
# index (S3.11): win rate, time to kill, damage taken, specials per side and
# the player's meter cadence, averaged over the seeds. Pure data in, data out,
# so a test can feed it hand-made reports.


# `runs` are BalanceFight reports. Rows come back ordered by encounter, then
# boss index, in the order they first appear.
static func aggregate(runs: Array) -> Array[Dictionary]:
	var order: Array[String] = []
	var groups: Dictionary = {}
	for entry: Variant in runs:
		var run: Dictionary = entry
		var key: String = "%s|%d" % [run["encounter"], int(run["boss_index"])]
		if not groups.has(key):
			groups[key] = []
			order.append(key)
		var list: Array = groups[key]
		list.append(run)
	var rows: Array[Dictionary] = []
	for key: String in order:
		var list: Array = groups[key]
		rows.append(_row(list))
	return rows


static func _row(list: Array) -> Dictionary:
	var first: Dictionary = list[0]
	var wins: int = 0
	var losses: int = 0
	var timeouts: int = 0
	var kill_times: Array[float] = []
	var taken: Array[float] = []
	var player_specials: Array[float] = []
	var boss_specials: Array[float] = []
	var cadence: Array[float] = []
	var per_minute: Array[float] = []
	var left: Array[float] = []
	var seconds: Array[float] = []
	var partial: bool = false
	var reasons: Array[String] = []
	for entry: Variant in list:
		var run: Dictionary = entry
		match str(run["outcome"]):
			"victory":
				wins += 1
				var ttk: float = run["time_to_kill"]
				kill_times.append(ttk)
			"defeat":
				losses += 1
			_:
				timeouts += 1
		var d: float = run["damage_taken_ratio"]
		taken.append(d)
		var s: Dictionary = run["specials"]
		player_specials.append(float(int(s["player_landed"])))
		boss_specials.append(float(int(s["boss_landed"])))
		var m: Dictionary = run["meter"]
		var gap: float = m["seconds_per_special"]
		if gap >= 0.0:
			cadence.append(gap)
		var pm: float = m["gained_per_minute"]
		per_minute.append(pm)
		var remaining: float = run["boss_hp_left_ratio"]
		left.append(remaining)
		var t: float = run["seconds"]
		seconds.append(t)
		if bool(run["partial"]):
			partial = true
			for reason: Variant in run["partial_reasons"]:
				if not reasons.has(str(reason)):
					reasons.append(str(reason))
	var count: int = list.size()
	return {
		"encounter": first["encounter"],
		"boss_index": int(first["boss_index"]),
		"fights": count,
		"wins": wins,
		"losses": losses,
		"timeouts": timeouts,
		"win_rate": snappedf(float(wins) / float(count), 0.001),
		"time_to_kill_mean": mean(kill_times, -1.0),
		"time_to_kill_min": minimum(kill_times, -1.0),
		"time_to_kill_max": maximum(kill_times, -1.0),
		"seconds_mean": mean(seconds, 0.0),
		"damage_taken_ratio_mean": mean(taken, 0.0),
		"boss_hp_left_ratio_mean": mean(left, 0.0),
		"player_specials_mean": mean(player_specials, 0.0),
		"boss_specials_mean": mean(boss_specials, 0.0),
		"seconds_per_special_mean": mean(cadence, -1.0),
		"meter_per_minute_mean": mean(per_minute, 0.0),
		"partial": partial,
		"partial_reasons": reasons,
	}


static func mean(values: Array[float], empty: float) -> float:
	if values.is_empty():
		return empty
	var total: float = 0.0
	for v: float in values:
		total += v
	return snappedf(total / float(values.size()), 0.001)


static func minimum(values: Array[float], empty: float) -> float:
	if values.is_empty():
		return empty
	var best: float = values[0]
	for v: float in values:
		best = minf(best, v)
	return best


static func maximum(values: Array[float], empty: float) -> float:
	if values.is_empty():
		return empty
	var best: float = values[0]
	for v: float in values:
		best = maxf(best, v)
	return best


# A fixed-width text table of the rows, one line each; `*` marks a partial row.
static func table(rows: Array[Dictionary]) -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("%-28s %5s %6s %6s %8s %7s %6s %6s %9s" % ["encounter", "index", "wins", "win%", "ttk(s)", "hurt%", "spec+", "spec-", "s/special"])
	for row: Dictionary in rows:
		var mark: String = "*" if bool(row["partial"]) else " "
		var ttk: float = row["time_to_kill_mean"]
		var cadence: float = row["seconds_per_special_mean"]
		lines.append("%-28s %5d %3d/%-2d %5.0f%% %8s %6.0f%% %6.1f %6.1f %9s%s" % [
			row["encounter"],
			int(row["boss_index"]),
			int(row["wins"]),
			int(row["fights"]),
			float(row["win_rate"]) * 100.0,
			"%.1f" % ttk if ttk >= 0.0 else "-",
			float(row["damage_taken_ratio_mean"]) * 100.0,
			float(row["player_specials_mean"]),
			float(row["boss_specials_mean"]),
			"%.1f" % cadence if cadence >= 0.0 else "-",
			mark,
		])
	var any_partial: bool = false
	for row: Dictionary in rows:
		if bool(row["partial"]):
			any_partial = true
	if any_partial:
		lines.append("* partial: the bot does not climb or use devices, so this fight is not played as designed")
	return "\n".join(lines)
