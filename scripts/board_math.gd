class_name BoardMath
## Regulation dartboard geometry in metres. Board-local x is right and y is up, seen from the oche.

const ORDER: Array[int] = [20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5]
const R_BULL := 0.00635
const R_OUTER_BULL := 0.0159
const R_TREBLE_IN := 0.099
const R_TREBLE_OUT := 0.107
const R_DOUBLE_IN := 0.162
const R_DOUBLE_OUT := 0.170
const R_BOARD := 0.2255
const R_SURROUND := 0.345
const BULL_HEIGHT := 1.73
const OCHE := 2.37


## Returns Vector2i(number, multiplier). A miss is (0, 0), the bull is (25, 2).
static func score_at(p: Vector2) -> Vector2i:
	var r := p.length()
	if r <= R_BULL:
		return Vector2i(25, 2)
	if r <= R_OUTER_BULL:
		return Vector2i(25, 1)
	if r > R_DOUBLE_OUT:
		return Vector2i.ZERO
	var angle := fposmod(rad_to_deg(atan2(p.x, p.y)) + 9.0, 360.0)
	var number := ORDER[int(angle / 18.0) % 20]
	if r >= R_DOUBLE_IN:
		return Vector2i(number, 2)
	if r >= R_TREBLE_IN and r <= R_TREBLE_OUT:
		return Vector2i(number, 3)
	return Vector2i(number, 1)


## Centre of a bed. Singles use the large outer single.
static func target_point(bed: Vector2i) -> Vector2:
	if bed.x == 25:
		return Vector2.ZERO if bed.y == 2 else Vector2(0.0, 0.011)
	var r := 0.134
	if bed.y == 3:
		r = 0.103
	elif bed.y == 2:
		r = 0.166
	var angle := deg_to_rad(ORDER.find(bed.x) * 18.0)
	return Vector2(sin(angle), cos(angle)) * r


static func bed_name(bed: Vector2i) -> String:
	if bed.y == 0:
		return "Miss"
	if bed.x == 25:
		return "Bull" if bed.y == 2 else "25"
	return ["", "", "D", "T"][bed.y] + str(bed.x)


## Pulls a landing point gently towards the nearest treble, double or bull.
static func magnet(p: Vector2, strength: float, radius: float) -> Vector2:
	var best := Vector2.ZERO
	var best_d := p.length()
	for number in ORDER:
		for mult: int in [2, 3]:
			var c := target_point(Vector2i(number, mult))
			var d := p.distance_to(c)
			if d < best_d:
				best_d = d
				best = c
	if best_d >= radius:
		return p
	return p.lerp(best, strength * (1.0 - 0.5 * best_d / radius))
