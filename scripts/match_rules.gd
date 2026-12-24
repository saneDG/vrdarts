class_name MatchRules
extends RefCounted
## Rules and scoring for every mode, with no drawing. The whole state sits in one dictionary,
## so undo is a stack of copies.

const MODES := ["501", "301", "Cricket", "Around the Clock", "High Score", "Practice"]
const CRICKET: Array[int] = [20, 19, 18, 17, 16, 15, 25]
const HIGH_SCORE_ROUNDS := 8
const FINISH_ORDER: Array[int] = [40, 32, 16, 24, 36, 20, 8, 12, 4, 28, 2, 6, 10, 14, 18, 22, 26, 30, 34, 38, 50]

var mode := "501"
var double_out := true
var legs := 1
var s := {}
var _history: Array[Dictionary] = []
static var _cache := {}


## The game is solo for now, but the rules already handle several names taking turns.
func setup(p_mode: String, names: Array, p_double_out := true, p_legs := 1) -> void:
	mode = p_mode
	double_out = p_double_out
	legs = p_legs if is_x01() or mode == "Cricket" else 1
	_history.clear()
	s = {"players": [], "cur": 0, "starter": 0, "leg": 1, "round": 1, "visit": [],
		"visit_start": 0, "visit_done": false, "bust": false, "leg_winner": -1, "winner": -1}
	for id: String in names:
		s.players.append({"name": id, "legs": 0, "darts": 0, "scored": 0,
			"best": 0, "score": 0, "points": 0, "target": 1, "marks": {}})
	_start_leg()


func is_x01() -> bool:
	return mode == "501" or mode == "301"


func player() -> Dictionary:
	return s.players[s.cur]


func over() -> bool:
	return s.winner != -1


func darts_left() -> int:
	return 0 if s.visit_done else 3 - s.visit.size()


func visit_total() -> int:
	var total := 0
	for d: Dictionary in s.visit:
		total += d.value
	return total


## Records a dart. `pos` is where it stuck, kept so undo can put darts back.
## Returns {"value", "bed", "event"}; event is "", "bust", "leg" or "match".
func add_dart(bed: Vector2i, pos: Variant = null) -> Dictionary:
	if s.visit_done or over():
		return {}
	_history.append(s.duplicate(true))
	var p := player()
	var value := bed.x * bed.y
	var event := ""
	var used := value
	p.darts += 1
	if is_x01():
		var left: int = p.score - value
		if left < 0 or (double_out and (left == 1 or (left == 0 and bed.y != 2))):
			event = "bust"
			p.scored -= s.visit_start - p.score
			p.score = s.visit_start
			s.bust = true
		else:
			p.score = left
			p.scored += value
			if left == 0:
				event = "leg"
	elif mode == "Cricket":
		used = _cricket(p, bed)
		p.scored += used
		if _cricket_won():
			event = "leg"
	elif mode == "Around the Clock":
		used = 0
		if bed.x == p.target:
			used = 1
			if p.target == 25:
				event = "leg"
			else:
				p.target = 25 if p.target == 20 else p.target + 1
			p.scored += 1
	else:
		p.score += value
		p.scored += value
	s.visit.append({"bed": bed, "value": value, "used": used, "pos": pos})
	if event == "" and s.visit.size() == 3:
		s.visit_done = true
		if mode == "High Score" and s.round == HIGH_SCORE_ROUNDS and _is_last_player():
			_finish_high_score()
			event = "match"
	if event == "bust":
		s.visit_done = true
	elif s.visit.size() > 0:
		p.best = maxi(p.best, visit_total())
	if event == "leg":
		s.visit_done = true
		s.leg_winner = s.cur
		p.legs += 1
		if p.legs > legs / 2:
			s.winner = s.cur
			event = "match"
	return {"value": value, "bed": bed, "event": event}


## Moves to the next player, or to the next leg.
func end_visit() -> void:
	if over():
		return
	if s.leg_winner != -1:
		s.leg += 1
		s.starter = (s.starter + 1) % s.players.size()
		_start_leg()
		return
	s.cur = (s.cur + 1) % s.players.size()
	if s.cur == s.starter:
		s.round += 1
	_start_visit()


## Takes back the last dart, across visits too.
func undo() -> bool:
	if _history.is_empty():
		return false
	s = _history.pop_back()
	return true


func can_undo() -> bool:
	return not _history.is_empty()


## Three-dart average for scoring modes.
func average(p: Dictionary) -> float:
	return 0.0 if p.darts == 0 else p.scored * 3.0 / p.darts


## Suggested finish for the current player, e.g. ["T20", "D20"]. Empty when there is none.
func checkout_hint() -> Array[String]:
	var names: Array[String] = []
	if is_x01() and not s.visit_done:
		for bed: Vector2i in checkout(player().score, darts_left(), double_out):
			names.append(BoardMath.bed_name(bed))
	return names


## Shortest finish from `score` with at most `darts` darts, using well-liked doubles first.
static func checkout(score: int, darts: int, doubles: bool) -> Array:
	if darts <= 0 or score <= 0 or score > 180:
		return []
	var key := score * 10 + darts + (10000 if doubles else 0)
	if not _cache.has(key):
		_cache[key] = _find_checkout(score, darts, doubles)
	return _cache[key]


static func _find_checkout(score: int, darts: int, doubles: bool) -> Array:
	for n in range(1, darts + 1):
		var path := _path(score, n, doubles)
		if not path.is_empty():
			return path
	return []


static func _path(score: int, n: int, doubles: bool) -> Array:
	if n == 1:
		if doubles:
			if score == 50:
				return [Vector2i(25, 2)]
			return [Vector2i(score / 2, 2)] if score % 2 == 0 and score <= 40 else []
		var bed := _single_dart(score)
		return [] if bed.y == 0 else [bed]
	if n == 2:
		if not doubles:
			for first in _scoring_beds():
				var last := _single_dart(score - first.x * first.y)
				if last.y > 0:
					return [first, last]
			return []
		for finish in FINISH_ORDER:
			var bed := _single_dart(score - finish)
			if bed.y > 0:
				return [bed, Vector2i(25, 2) if finish == 50 else Vector2i(finish / 2, 2)]
		return []
	for first in _scoring_beds():
		var rest := _path(score - first.x * first.y, 2, doubles)
		if not rest.is_empty():
			return [first] + rest
	return []


static func _scoring_beds() -> Array[Vector2i]:
	var beds: Array[Vector2i] = []
	for n in range(20, 0, -1):
		beds.append(Vector2i(n, 3))
	for n in range(20, 0, -1):
		beds.append(Vector2i(n, 1))
	beds.append(Vector2i(25, 2))
	return beds


static func _single_dart(v: int) -> Vector2i:
	if v >= 1 and v <= 20:
		return Vector2i(v, 1)
	if v == 25:
		return Vector2i(25, 1)
	if v == 50:
		return Vector2i(25, 2)
	if v > 20 and v <= 60 and v % 3 == 0:
		return Vector2i(v / 3, 3)
	if v > 20 and v <= 40 and v % 2 == 0:
		return Vector2i(v / 2, 2)
	return Vector2i.ZERO


func _start_leg() -> void:
	s.cur = s.starter
	s.round = 1
	s.leg_winner = -1
	for p: Dictionary in s.players:
		p.score = int(mode) if is_x01() else 0
		p.points = 0
		p.target = 1
		p.marks = {}
		for n in CRICKET:
			p.marks[n] = 0
	_start_visit()


func _start_visit() -> void:
	s.visit = []
	s.visit_done = false
	s.bust = false
	s.visit_start = player().score


func _is_last_player() -> bool:
	return (s.cur + 1) % s.players.size() == s.starter


## Adds marks and points. Returns marks counted plus nothing else, for statistics.
func _cricket(p: Dictionary, bed: Vector2i) -> int:
	if not bed.x in CRICKET:
		return 0
	var used := 0
	for i in bed.y:
		if p.marks[bed.x] < 3:
			p.marks[bed.x] += 1
			used += 1
		elif s.players.size() > 1 and not _closed_by_all_others(s.cur, bed.x):
			p.points += bed.x
			used += 1
	return used


func _closed_by_all_others(me: int, n: int) -> bool:
	for i in s.players.size():
		if i != me and s.players[i].marks[n] < 3:
			return false
	return true


func _best_other_points(me: int) -> int:
	var best := 0
	for i in s.players.size():
		if i != me:
			best = maxi(best, s.players[i].points)
	return best


func _cricket_won() -> bool:
	for n in CRICKET:
		if player().marks[n] < 3:
			return false
	return player().points >= _best_other_points(s.cur)


## Winner index, or -2 for a draw.
func _finish_high_score() -> void:
	var best := -1
	var who := -1
	for i in s.players.size():
		var score: int = s.players[i].score
		if score > best:
			best = score
			who = i
		elif score == best:
			who = -2
	s.winner = who
