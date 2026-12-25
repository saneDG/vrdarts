class_name ThrowModel
## Turns a stream of hand positions into a dart launch.
##
## Letting go of a trigger is always a little late compared with opening your fingers, and by then
## the hand is already slowing and dropping. So the launch is read from just before the hand moved
## fastest towards the board, with a least-squares fit over a short window that removes tracking
## jitter. Everything here is static and free of scene access, so tests can drive it.

const GRAVITY := 9.81
## From the balance point, where the dart is held, to its tip. The tip is what hits the board.
const TIP := 0.066
## Tuning is stored for this speed. The flight setting then slows the dart down and lifts its aim by
## just as much as it needs, so changing the setting never calls for tuning again.
const TARGET_SPEED := 6.8
const FLIGHT_SPEED: Array[float] = [6.8, 5.6, 5.0]
const HISTORY := 0.45
const LOOKBACK := 0.17
const CLIMB := 0.7
const AFTER_CLIMB := 0.020
## Hand positions this far around a moment count towards it, in seconds. When frames come slowly the
## windows widen, because a speed needs several positions whatever the frame rate.
const HALF_WINDOW := 0.025
const CURVE_WINDOW := 0.045
const MIN_FORWARD := 0.9
const MIN_SPEED := 3.6
const MAX_SPEED := 12.0

const COMPRESS: Array[float] = [0.0, 0.55, 0.85]
const MAGNET: Array[float] = [0.0, 0.35, 0.65]
const MAGNET_RADIUS: Array[float] = [0.0, 0.030, 0.060]


## Samples are Vector4(x, y, z, time). Returns {} when the movement isn't a throw.
static func estimate(samples: Array[Vector4]) -> Dictionary:
	if samples.size() < 4:
		return {}
	var now := samples[-1].w
	var gap := _spacing(samples)
	var half := maxf(HALF_WINDOW, gap * 1.3)
	var times: Array[float] = []
	var speeds: Array[float] = []
	var peak := 0.0
	var peak_i := -1
	for s in samples:
		if now - s.w > LOOKBACK + gap:
			continue
		var fit := _fit(samples, s.w, half)
		if fit.is_empty():
			continue
		times.append(fit.time)
		speeds.append(-fit.velocity.z)
		if speeds[-1] > peak:
			peak = speeds[-1]
			peak_i = speeds.size() - 1
	if peak_i < 0 or peak < MIN_FORWARD:
		return {}
	# The hand turns quickly through a throw, so a few milliseconds of error in "when" is
	# centimetres on the board. The top of the speed curve is flat and hard to time, but the
	# climb towards it is steep. Timing the throw from that climb is several times steadier.
	var i := peak_i
	while i > 0 and speeds[i - 1] > peak * CLIMB:
		i -= 1
	var cross := times[i]
	if i > 0:
		cross = lerpf(times[i - 1], times[i],
				inverse_lerp(speeds[i - 1], speeds[i], peak * CLIMB))
	var moment := minf(cross + AFTER_CLIMB, times[peak_i])
	var best := _curve(samples, moment, half, maxf(CURVE_WINDOW, gap * 1.9))
	if best.is_empty():
		return {}
	# Reject waves and drops: a throw goes mostly towards the board.
	var v: Vector3 = best.velocity
	if -v.z < MIN_FORWARD or -v.z < v.length() * 0.5:
		return {}
	best["age"] = now - moment
	return best


## Position and velocity at `moment` from a quadratic fit over a wider window.
static func _curve(samples: Array[Vector4], moment: float, half: float, window: float) -> Dictionary:
	var basis := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	var rx := Vector3.ZERO
	var ry := Vector3.ZERO
	var rz := Vector3.ZERO
	var n := 0
	for s in samples:
		var x := (s.w - moment) / window
		if absf(x) > 1.0:
			continue
		var row := Vector3(1.0, x, x * x)
		basis.x += row * row.x
		basis.y += row * row.y
		basis.z += row * row.z
		rx += row * s.x
		ry += row * s.y
		rz += row * s.z
		n += 1
	if n < 4 or absf(basis.determinant()) < 1e-9:
		return _fit(samples, moment, half)
	var inv := basis.inverse()
	var cx := inv * rx
	var cy := inv * ry
	var cz := inv * rz
	return {"position": Vector3(cx.x, cy.x, cz.x), "time": moment,
		"velocity": Vector3(cx.y, cy.y, cz.y) / window}


## The usual time between two hand positions.
static func _spacing(samples: Array[Vector4]) -> float:
	var gaps: Array[float] = []
	for i in range(1, samples.size()):
		gaps.append(samples[i].w - samples[i - 1].w)
	return median(gaps)


## Straight-line least-squares fit of the positions within `half` seconds of `centre`.
static func _fit(samples: Array[Vector4], centre: float, half: float) -> Dictionary:
	var n := 0
	var mean_t := 0.0
	var mean_p := Vector3.ZERO
	for s in samples:
		if absf(s.w - centre) <= half:
			n += 1
			mean_t += s.w
			mean_p += Vector3(s.x, s.y, s.z)
	if n < 3:
		return {}
	mean_t /= n
	mean_p /= n
	var stt := 0.0
	var stp := Vector3.ZERO
	for s in samples:
		if absf(s.w - centre) <= half:
			var dt := s.w - mean_t
			stt += dt * dt
			stp += (Vector3(s.x, s.y, s.z) - mean_p) * dt
	if stt <= 0.0:
		return {}
	return {"velocity": stp / stt, "position": mean_p, "time": mean_t}


static func shape_speed(raw_speed: float, gain: float, assist: int) -> float:
	return clampf(lerpf(raw_speed * gain, TARGET_SPEED, COMPRESS[assist]), MIN_SPEED, MAX_SPEED)


## Applies calibration and assist. `bull` is the centre of the board face in world space.
static func launch(raw: Vector3, from: Vector3, bull: Vector3, gain: float, yaw: float,
		pitch: float, assist: int, flight := 0) -> Vector3:
	var slow := FLIGHT_SPEED[flight] / TARGET_SPEED
	var speed := shape_speed(raw.length(), gain, assist) * slow
	var a := angles(raw)
	var lift := 0.0
	if flight > 0:
		lift = _tip_angles(from, bull, TARGET_SPEED * slow).y - _tip_angles(from, bull, TARGET_SPEED).y
	var v := direction(a.x + yaw, clampf(a.y + pitch + lift, -1.2, 1.2)) * speed
	var tip := from + v.normalized() * TIP
	if assist > 0 and v.z < -0.5 and tip.z > bull.z:
		var t := (bull.z - tip.z) / v.z
		var land := position_at(tip, v, t)
		var p := Vector2(land.x - bull.x, land.y - bull.y)
		var q := BoardMath.magnet(p, MAGNET[assist], MAGNET_RADIUS[assist])
		if q != p:
			v = solve(tip, Vector3(bull.x + q.x, bull.y + q.y, bull.z), t)
	return v


## Vector2(yaw, pitch) of a direction. Yaw 0 points at -Z and grows to the right.
static func angles(v: Vector3) -> Vector2:
	return Vector2(atan2(v.x, -v.z), atan2(v.y, Vector2(v.x, v.z).length()))


static func direction(yaw: float, pitch: float) -> Vector3:
	return Vector3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))


static func position_at(from: Vector3, v: Vector3, t: float) -> Vector3:
	return from + v * t + Vector3.DOWN * (0.5 * GRAVITY * t * t)


## Launch velocity that takes the dart from `from` to `to` in `t` seconds.
static func solve(from: Vector3, to: Vector3, t: float) -> Vector3:
	return (to - from) / t + Vector3.UP * (0.5 * GRAVITY * t)


## Direction (yaw, pitch) that hits `to` at a given speed, taking the flat arc.
static func aim_angles(from: Vector3, to: Vector3, speed: float) -> Vector2:
	var d := to - from
	var x := Vector2(d.x, d.z).length()
	var s2 := speed * speed
	var root := s2 * s2 - GRAVITY * (GRAVITY * x * x + 2.0 * d.y * s2)
	var pitch := atan2(s2 - sqrt(maxf(root, 0.0)), GRAVITY * x)
	return Vector2(atan2(d.x, -d.z), pitch)


## The same for a dart held at `from`, whose tip is a little ahead.
static func _tip_angles(from: Vector3, to: Vector3, speed: float) -> Vector2:
	var a := aim_angles(from, to, speed)
	return aim_angles(from + direction(a.x, a.y) * TIP, to, speed)


## Learns gain, yaw and pitch from warm-up throws at the bull.
## Each throw is {"raw": Vector3, "from": Vector3}. Medians keep one bad throw from mattering.
static func calibrate(throws: Array, bull: Vector3) -> Dictionary:
	var speeds: Array[float] = []
	for t: Dictionary in throws:
		speeds.append((t.raw as Vector3).length())
	var gain := clampf(TARGET_SPEED / maxf(median(speeds), 0.1), 0.7, 3.0)
	var yaws: Array[float] = []
	var pitches: Array[float] = []
	for t: Dictionary in throws:
		var speed := shape_speed((t.raw as Vector3).length(), gain, 1)
		var want := _tip_angles(t.from, bull, speed)
		var had := angles(t.raw)
		yaws.append(want.x - had.x)
		pitches.append(want.y - had.y)
	return {
		"gain": gain,
		"yaw": clampf(median(yaws), -0.21, 0.21),
		"pitch": clampf(median(pitches), -0.45, 0.45),
	}


static func median(values: Array[float]) -> float:
	var v := values.duplicate()
	v.sort()
	var n := v.size()
	if n == 0:
		return 0.0
	return v[n / 2] if n % 2 == 1 else (v[n / 2 - 1] + v[n / 2]) * 0.5
