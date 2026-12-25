extends SceneTree
## Rules, geometry and throw tests. Run: godot --headless --xr-mode off --path . -s tests/test_rules.gd

var failed := 0
var passed := 0


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", what)


func b(n: int, m := 1) -> Vector2i:
	return Vector2i(n, m)


func people(n: int) -> Array:
	var list := []
	for i in n:
		list.append("P%d" % (i + 1))
	return list


func game(mode: String, n := 1, dbl := true, legs := 1) -> MatchRules:
	var g := MatchRules.new()
	g.setup(mode, people(n), dbl, legs)
	return g


func throw_all(g: MatchRules, beds: Array) -> String:
	var last := ""
	for bed: Vector2i in beds:
		last = g.add_dart(bed).event
		if g.s.visit_done and not g.over():
			g.end_visit()
	return last


func _initialize() -> void:
	_geometry()
	_x01()
	_checkouts()
	_cricket()
	_others()
	_throws()
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _geometry() -> void:
	for n in BoardMath.ORDER:
		for m in [1, 2, 3]:
			check(BoardMath.score_at(BoardMath.target_point(b(n, m))) == b(n, m), "bed %d x%d" % [n, m])
	check(BoardMath.score_at(Vector2.ZERO) == b(25, 2), "bull")
	check(BoardMath.score_at(Vector2(0, 0.012)) == b(25, 1), "outer bull")
	check(BoardMath.score_at(Vector2(0, 0.171)) == Vector2i.ZERO, "outside double")
	check(BoardMath.score_at(Vector2(0.13, 0)) == b(6), "6 is at three o'clock")
	check(BoardMath.score_at(Vector2(-0.13, 0)) == b(11), "11 is at nine o'clock")
	check(BoardMath.score_at(Vector2(0, -0.13)) == b(3), "3 is at the bottom")


func _x01() -> void:
	var g := game("501", 2)
	throw_all(g, [b(20, 3), b(20, 3), b(20, 3)])
	check(g.s.players[0].score == 321 and g.s.cur == 1, "180 leaves 321, next player")
	check(is_equal_approx(g.average(g.s.players[0]), 180.0), "average 180")
	# Nine-dart finish.
	g = game("501")
	var last := throw_all(g, [b(20, 3), b(20, 3), b(20, 3), b(20, 3), b(20, 3), b(20, 3), b(20, 3), b(19, 3), b(12, 2)])
	check(last == "match" and g.s.winner == 0 and g.s.players[0].darts == 9, "nine-dart 501")
	# Busts: below zero, leaving 1, and finishing on a single.
	for beds: Array in [[b(20, 3)], [b(13, 3)], [b(20), b(20)]]:
		g = game("301")
		g.s.players[0].score = 40
		g.s.visit_start = 40
		check(throw_all(g, beds) == "bust" and g.s.players[0].score == 40, "bust %s" % [beds])
		check(g.s.players[0].scored == 0, "bust scores nothing in the average")
	g = game("301", 1, false)
	g.s.players[0].score = 20
	g.s.visit_start = 20
	check(throw_all(g, [b(20)]) == "match", "straight out")
	# Legs: best of three, starter alternates.
	g = game("301", 2, true, 3)
	g.s.players[0].score = 40
	g.s.visit_start = 40
	check(throw_all(g, [b(20, 2)]) == "leg" and g.s.cur == 1 and g.s.leg == 2, "leg won, other starts")
	check(g.s.players[0].score == 301 and g.s.players[1].score == 301, "scores reset for new leg")
	g.end_visit()
	g.s.players[0].score = 40
	g.s.visit_start = 40
	check(throw_all(g, [b(20, 2)]) == "match" and g.s.winner == 0, "match after two legs")
	# Undo inside a visit and across visits.
	g = game("501", 2)
	throw_all(g, [b(20, 3), b(20, 3), b(5)])
	check(g.undo() and g.s.cur == 0 and g.s.players[0].score == 381 and g.s.visit.size() == 2, "undo across a visit")
	g.add_dart(b(20, 3))
	check(g.s.players[0].score == 321, "rethrow after undo")
	check(g.undo() and g.undo() and g.undo() and not g.undo(), "undo to the start")
	check(g.s.players[0].score == 501 and g.s.players[0].darts == 0, "back at the start")


func _checkouts() -> void:
	var none := [159, 162, 163, 165, 166, 168, 169]
	for score in range(2, 181):
		var path := MatchRules.checkout(score, 3, true)
		var should: bool = score <= 170 and not score in none
		check(path.is_empty() != should, "checkout %d exists=%s" % [score, should])
		var total := 0
		for bed: Vector2i in path:
			total += bed.x * bed.y
		if should:
			check(total == score and path[-1].y == 2, "checkout %d adds up" % score)
	check(str(MatchRules.checkout(170, 3, true)) == str([b(20, 3), b(20, 3), b(25, 2)]), "170")
	check(str(MatchRules.checkout(100, 3, true)) == str([b(20, 3), b(20, 2)]), "100")
	check(MatchRules.checkout(100, 1, true).is_empty(), "no one-dart 100")


func _cricket() -> void:
	var g := game("Cricket", 2)
	throw_all(g, [b(20, 3), b(20, 3), b(5)])
	check(g.s.players[0].marks[20] == 3 and g.s.players[0].points == 60, "close 20 then score 60")
	throw_all(g, [b(20, 3), b(20, 3), b(19, 2)])
	check(g.s.players[1].points == 0 and g.s.players[1].marks[19] == 2, "closed number scores nothing")
	throw_all(g, [b(20, 3), b(1), b(1)])
	check(g.s.players[0].points == 60, "number closed by both is dead")
	g = game("Cricket", 2)
	for n: int in [20, 19, 18, 17, 16, 15]:
		g.s.players[0].marks[n] = 3
	g.s.players[0].marks[25] = 1
	g.s.players[1].points = 20
	g.s.players[1].marks[20] = 3
	check(g.add_dart(b(25, 2)).event == "", "closed out but behind on points")
	check(g.add_dart(b(19, 3)).event == "match", "wins on points")
	g = game("Cricket", 1)
	for n: int in MatchRules.CRICKET:
		g.s.players[0].marks[n] = 3
	g.s.players[0].marks[15] = 0
	check(g.add_dart(b(15, 3)).event == "match", "solo cricket ends when all are closed")


func _others() -> void:
	var g := game("Around the Clock")
	for n in range(1, 21):
		throw_all(g, [b(n, 1 + n % 3)])
	check(g.s.players[0].target == 25, "clock reaches the bull")
	throw_all(g, [b(3)])
	check(throw_all(g, [b(25, 1)]) == "match", "clock ends on the bull")
	g = game("High Score", 2)
	var last := ""
	for r in 8:
		last = throw_all(g, [b(20, 3), b(20), b(20), b(1), b(1), b(1)])
	check(last == "match" and g.s.winner == 0 and g.s.players[0].score == 800, "high score")
	g = game("High Score", 2)
	for r in 16:
		throw_all(g, [b(1), b(1), b(1)])
	check(g.s.winner == -2, "high score draw")
	# Random darts must never break a game, and undo must always lead back to the start.
	seed(7)
	for mode: String in MatchRules.MODES:
		g = game(mode)
		var fresh := str(g.s)
		var n := 0
		while not g.over() and n < 20000:
			n += 1
			g.add_dart(BoardMath.score_at(Vector2(randfn(0, 0.07), randfn(0, 0.07))))
			if g.s.visit_done:
				g.end_visit()
		check(g.over() or mode == "Practice", "random darts finish " + mode)
		while g.undo():
			pass
		check(str(g.s) == fresh, "undo returns %s to the start" % mode)


## A simulated arm: hinged at the elbow, sped up then slowed, sampled with jitter, released late.
func arm(rate: float, late: float, power: float, aim: float, noise: float) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var elbow := Vector3(0.12, 1.42, 2.25)
	var t := 0.0
	var phase := randf() / rate
	var angle := 2.05
	var peak_t := 0.12
	while t < peak_t + late:
		var omega := power * exp(-pow((t - peak_t) / 0.055, 2.0))
		angle -= omega / rate
		var p := elbow + Vector3(0.0, sin(angle + aim), -cos(angle + aim)) * 0.36
		p += Vector3(randfn(0, noise), randfn(0, noise), randfn(0, noise))
		out.append(Vector4(p.x, p.y, p.z, t + phase))
		t += 1.0 / rate
	return out


func _throws() -> void:
	seed(42)
	var bull := Vector3(0, 1.73, 0)
	# Solver sanity.
	var from := Vector3(0.1, 1.6, 2.1)
	var v := ThrowModel.solve(from, bull, 0.35)
	check(ThrowModel.position_at(from, v, 0.35).is_equal_approx(bull), "solve hits the target")
	var a := ThrowModel.aim_angles(from, bull, 6.8)
	var d := ThrowModel.direction(a.x, a.y) * 6.8
	check(ThrowModel.position_at(from, d, (0.0 - from.z) / d.z).distance_to(bull) < 0.001, "aim angles hit the target")
	# Slow moves and backwards moves are not throws.
	var still: Array[Vector4] = []
	var back: Array[Vector4] = []
	for i in 20:
		still.append(Vector4(0, 1.6, 2.0 - 0.003 * i, i / 90.0))
		back.append(Vector4(0, 1.6, 2.0 + 0.04 * i, i / 90.0))
	check(ThrowModel.estimate(still).is_empty(), "lowering the hand is not a throw")
	check(ThrowModel.estimate(back).is_empty(), "pulling back is not a throw")
	# The estimate must hardly depend on how late the trigger is released.
	for rate: float in [30.0, 36.0, 45.0, 60.0, 72.0, 90.0, 120.0]:
		var pitches: Array[float] = []
		for i in 300:
			var e := ThrowModel.estimate(arm(rate, randf_range(0.0, 0.07), 12.0, 0.0, 0.0004))
			check(not e.is_empty(), "throw noticed at %d Hz" % rate)
			if not e.is_empty():
				pitches.append(ThrowModel.angles(e.velocity).y)
		var middle := ThrowModel.median(pitches)
		var sum := 0.0
		for q in pitches:
			sum += (q - middle) * (q - middle)
		var sd := rad_to_deg(sqrt(sum / pitches.size()))
		print("  %3.0f Hz: launch angle varies %.2f degrees when release is 0-70 ms late" % [rate, sd])
		check(sd < (1.3 if rate > 70.0 else 9.0), "release timing at %d Hz" % rate)
	for rate: float in [72.0, 90.0, 120.0]:
		# Warm up with five varied throws, then measure the grouping.
		var warm := []
		for i in 5:
			var e := ThrowModel.estimate(arm(rate, randf_range(0.0, 0.07), randf_range(11, 13), randfn(0, 0.01), 0.0004))
			warm.append({"raw": e.velocity, "from": e.position})
		var cal := ThrowModel.calibrate(warm, bull)
		for combo: Array in [[0, 0], [1, 0], [2, 0], [0, 1], [1, 1], [2, 1], [1, 2], [2, 2]]:
			var assist: int = combo[0]
			var flight: int = combo[1]
			var points: Array[Vector2] = []
			for i in 200:
				var e := ThrowModel.estimate(arm(rate, randf_range(0.0, 0.07), randfn(12, 0.25), randfn(0, 0.006), 0.0004))
				var lv := ThrowModel.launch(e.velocity, e.position, bull, cal.gain, cal.yaw, cal.pitch, assist, flight)
				var tip: Vector3 = e.position + lv.normalized() * ThrowModel.TIP
				var land := ThrowModel.position_at(tip, lv, -tip.z / lv.z)
				points.append(Vector2(land.x, land.y - 1.73))
			var mean := Vector2.ZERO
			for p in points:
				mean += p / points.size()
			var spread := 0.0
			for p in points:
				spread += p.distance_squared_to(mean) / points.size()
			spread = sqrt(spread)
			print("  %3.0f Hz assist %d flight %d: centre %3.0f mm off, spread %3.0f mm" % [rate, assist, flight, mean.length() * 1000, spread * 1000])
			check(mean.length() < (0.10 if assist == 0 else 0.06), "warm-up centres throws at %d Hz assist %d" % [rate, assist])
			check(spread < [0.12, 0.07, 0.06][assist], "spread at %d Hz assist %d" % [rate, assist])
