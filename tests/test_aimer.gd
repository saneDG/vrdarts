extends SceneTree
## The three parts of a throw, for the ring. Run: godot --headless --xr-mode off --path . -s tests/test_aimer.gd

const DT := 1.0 / 90.0

var failed := 0
var aimer: Aimer
var hand: Vector3
var point: Vector2 ## Where the controller points.


func check(ok: bool, what: String) -> void:
	print("ok    " if ok else "FAIL  ", what)
	if not ok:
		failed += 1


func mm(v: float) -> String:
	return "%.0f mm" % (v * 1000)


## Moves hand and pointing smoothly to new places.
func go(seconds: float, to: Vector3, at: Vector2, tremble := 0.004) -> void:
	var from := hand
	var was := point
	var n := int(seconds / DT)
	for i in n:
		var k := smoothstep(0.0, 1.0, (i + 1.0) / n)
		hand = from.lerp(to, k)
		point = was.lerp(at, k)
		var p := hand + Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * 0.0005
		var q := point + Vector2(randfn(0, 1), randfn(0, 1)) * tremble
		aimer.track(p, (Vector3(q.x, q.y, 0) - p).normalized(), DT)


func begin(at: Vector2) -> void:
	aimer.reset()
	hand = Vector3(0.15, -0.25, 1.95)
	point = at + Vector2(0.25, -0.2)
	go(0.4, hand, at)


func _initialize() -> void:
	seed(21)
	aimer = Aimer.new()
	root.add_child(aimer)
	_run.call_deferred()


func _run() -> void:
	var ready := Vector3(0.15, -0.25, 1.95)
	var back := ready + Vector3(0.02, 0.05, 0.22)
	var t20 := Vector2(0, 0.103)
	var t19 := BoardMath.target_point(Vector2i(19, 3))

	begin(t20)
	check(aimer.state == Aimer.AIMING, "sweeping over the board doesn't lock")
	go(0.5, ready, t20)
	check(aimer.state == Aimer.LOCKED and aimer.target.distance_to(t20) < 0.012, "holding still locks where the dart points")

	# Drawing back tips the controller, and the tip starts first.
	var worst := 0.0
	for tip: Vector2 in [Vector2(0, 0.9), Vector2(0.3, 1.8), Vector2(-0.1, -0.4), Vector2(0.05, 0.15)]:
		begin(t20)
		go(0.5, ready, t20)
		var was := aimer.target
		go(0.06, ready, t20 + tip * 0.15)
		go(0.35, back, t20 + tip)
		go(0.35, back, t20 + tip)
		worst = maxf(worst, aimer.target.distance_to(was))
		check(aimer.state == Aimer.DRAWN, "drawing back is noticed, tip %s" % tip)
		go(0.12, ready + Vector3(0, 0, -0.25), t20 + tip * 0.3)
		worst = maxf(worst, aimer.target.distance_to(was))
	print("      a draw and throw move the ring %s at most" % mm(worst))
	check(worst < 0.008, "drawing back and throwing leave the ring alone")

	# A throw without waiting for the lock uses the aim from before the hand went back.
	begin(t20)
	aimer.reset()
	hand = ready
	point = t20
	go(0.12, ready, t20)
	check(aimer.state == Aimer.AIMING, "not locked yet")
	go(0.30, back, t20 + Vector2(0, 1.2))
	check(aimer.state == Aimer.DRAWN and aimer.target.distance_to(t20) < 0.02, "a quick draw uses the aim from before it (%s off)" % mm(aimer.target.distance_to(t20)))

	# Knowingly correcting while drawn back.
	begin(t20)
	go(0.5, ready, t20)
	go(0.35, back, t20 + Vector2(0, 0.8))
	go(0.3, back, t20 + Vector2(0, 0.8))
	var held := aimer.target
	go(0.4, back, t20 + Vector2(0.25, 0.8))
	go(0.2, back, t20 + Vector2(0.25, 0.8))
	var moved := aimer.target - held
	print("      turning the drawn dart by 25 cm on the board moves the ring %s" % mm(moved.length()))
	check(moved.x > 0.012 and moved.length() < 0.046, "a drawn hand at rest can nudge the ring a little")
	go(0.5, back, t20 + Vector2(3.0, 0.8))
	check(aimer.target.distance_to(t20) < 0.055, "but only a little, however far it turns")

	# Aiming again.
	begin(t20)
	go(0.5, ready, t20)
	go(0.5, ready, t19)
	check(aimer.state == Aimer.AIMING or aimer.target.distance_to(t19) < 0.03, "turning the dart in place lets go of the ring")
	go(0.4, ready, t19)
	check(aimer.state == Aimer.LOCKED and aimer.target.distance_to(t19) < 0.012, "and holding still locks the new place")
	go(0.5, ready, t19 + Vector2(0.05, 0.02))
	go(0.4, ready, t19 + Vector2(0.05, 0.02))
	check(aimer.target.distance_to(t19 + Vector2(0.05, 0.02)) < 0.015, "a small change of aim works too")

	# Calling a throw off.
	begin(t20)
	go(0.5, ready, t20)
	go(0.35, back, t20 + Vector2(0, 0.8))
	go(0.2, back, t20 + Vector2(0, 0.8))
	go(0.5, ready, t20)
	go(0.5, ready, t20)
	check(aimer.state == Aimer.LOCKED, "bringing the hand back returns to aiming")
	go(0.4, ready, t19)
	go(0.5, ready, t19)
	check(aimer.target.distance_to(t19) < 0.012, "where another place can be chosen")
	print("%d failed" % failed)
	quit(1 if failed else 0)
