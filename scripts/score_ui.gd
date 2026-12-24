class_name ScoreUi
extends Control
## The scoreboard next to the board, drawn directly so it only costs anything when it changes.

const W := 760.0
const H := 920.0
const INK := MenuUi.INK
const DIM := MenuUi.DIM
const ACCENT := MenuUi.ACCENT

var rules: MatchRules
var message := ""


func update_board(p_rules: MatchRules, p_message := "") -> void:
	rules = p_rules
	message = p_message
	queue_redraw()


func _text(s: String, x: float, y: float, px: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT,
		width := -1.0, font: Font = MenuUi.BOLD) -> void:
	# Shrinks long text so it always fits the width it was given.
	if width > 0.0:
		while px > 20 and font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
			px -= 2
	draw_string(font, Vector2(x, y), s, align, width, px, color)


func _rect(r: Rect2, color: Color, border := Color.TRANSPARENT) -> void:
	draw_style_box(MenuUi._box(color, border), r)


func _draw() -> void:
	_rect(Rect2(0, 0, W, H), Color(0.055, 0.065, 0.07), Color(0.24, 0.17, 0.11))
	if rules == null or rules.s.is_empty():
		_text(message if message != "" else "Frame Darts", 40, 480, 84, INK, HORIZONTAL_ALIGNMENT_CENTER, W - 80)
		return
	var title := rules.mode
	var right := ""
	if rules.mode == "High Score":
		right = "Round %d of %d" % [mini(rules.s.round, MatchRules.HIGH_SCORE_ROUNDS), MatchRules.HIGH_SCORE_ROUNDS]
	elif rules.legs > 1:
		right = "Leg %d, best of %d" % [rules.s.leg, rules.legs]
	elif rules.is_x01():
		right = "Double out" if rules.double_out else "Any finish"
	_text(title, 40, 80, 60, INK, HORIZONTAL_ALIGNMENT_LEFT, 400)
	_text(right, 360, 76, 42, DIM, HORIZONTAL_ALIGNMENT_RIGHT, W - 400, MenuUi.MEDIUM)
	if rules.mode == "Cricket":
		_cricket()
	else:
		_rows()
	_visit()


func _rows() -> void:
	var n: int = rules.s.players.size()
	var h := minf(170.0, 520.0 / n)
	if n == 1:
		h = 480.0
	for i in n:
		var p: Dictionary = rules.s.players[i]
		var y := 110.0 + i * h
		var on: bool = i == rules.s.cur
		_rect(Rect2(30, y, W - 60, h - 12), Color(0.13, 0.145, 0.15) if on else Color(0.075, 0.085, 0.09),
				ACCENT if on else Color.TRANSPARENT)
		var name: String = p.name
		if rules.legs > 1:
			name += "   " + "● ".repeat(p.legs)
		var big := str(p.score)
		var small := "Average %.1f" % rules.average(p)
		if rules.mode == "Around the Clock":
			big = "Done" if rules.s.winner == i else ("Bull" if p.target == 25 else str(p.target))
			small = "%d darts" % p.darts
		if rules.mode == "Practice":
			big = "%.1f" % rules.average(p)
			small = "Average, %d darts, best %d" % [p.darts, p.best]
		var size_big := int(minf(h * 0.86, 260.0))
		_text(name, 60, y + h * 0.40, int(minf(h * 0.34, 60)), INK if on else DIM, HORIZONTAL_ALIGNMENT_LEFT, 360)
		_text(small, 60, y + (h * 0.76 if n > 1 else h * 0.56), int(minf(h * 0.27, 44)), DIM, HORIZONTAL_ALIGNMENT_LEFT, 360, MenuUi.MEDIUM)
		_text(big, 400, y + (h - 12) * 0.5 + size_big * 0.35, size_big, INK if on else DIM,
				HORIZONTAL_ALIGNMENT_RIGHT, W - 460)


func _cricket() -> void:
	var n: int = rules.s.players.size()
	var first := 170.0
	var w := (W - 60 - first) / n
	_rect(Rect2(30 + first + rules.s.cur * w, 106, w - 6, 546), Color(0.13, 0.145, 0.15), ACCENT)
	for i in n:
		var p: Dictionary = rules.s.players[i]
		var x := 30 + first + i * w
		var color := INK if i == rules.s.cur else DIM
		_text(p.name + (" ●".repeat(p.legs) if rules.legs > 1 else ""), x + 8, 152, 40, color, HORIZONTAL_ALIGNMENT_CENTER, w - 22)
		_text(str(p.points), x + 8, 218, 66, color, HORIZONTAL_ALIGNMENT_CENTER, w - 22)
		for r in MatchRules.CRICKET.size():
			var marks: int = p.marks[MatchRules.CRICKET[r]]
			var c := Vector2(x + w / 2 - 3, 262 + r * 58)
			var ink := ACCENT if marks >= 3 else INK
			if marks >= 1:
				draw_line(c + Vector2(-15, 15), c + Vector2(15, -15), ink, 6, true)
			if marks >= 2:
				draw_line(c + Vector2(-15, -15), c + Vector2(15, 15), ink, 6, true)
			if marks >= 3:
				draw_arc(c, 23, 0, TAU, 40, ink, 5, true)
	for r in MatchRules.CRICKET.size():
		var number := MatchRules.CRICKET[r]
		var dead := true
		for p: Dictionary in rules.s.players:
			dead = dead and p.marks[number] >= 3
		_text("Bull" if number == 25 else str(number), 40, 280 + r * 58, 52, DIM.darkened(0.45) if dead else INK,
				HORIZONTAL_ALIGNMENT_CENTER, first - 20)


func _visit() -> void:
	var y := 672.0
	var w := (W - 60) / 4.0
	for i in 3:
		var has: bool = i < rules.s.visit.size()
		_rect(Rect2(30 + i * w, y, w - 12, 96), Color(0.13, 0.145, 0.15) if has else Color(0.075, 0.085, 0.09))
		if has:
			_text(BoardMath.bed_name(rules.s.visit[i].bed), 30 + i * w, y + 66, 56, INK, HORIZONTAL_ALIGNMENT_CENTER, w - 12)
	var total := "Bust" if rules.s.bust else str(rules.visit_total())
	_text(total, 30 + 3 * w, y + 74, 76, ACCENT, HORIZONTAL_ALIGNMENT_CENTER, w)
	var line := message
	var color := INK
	if line == "":
		var hint := rules.checkout_hint()
		if not hint.is_empty():
			line = "Finish:  " + "  ".join(hint)
			color = ACCENT
		elif rules.mode == "Around the Clock" and not rules.over():
			line = "Aim for " + ("the bull" if rules.player().target == 25 else str(rules.player().target))
	_text(line, 40, 862, 64, color, HORIZONTAL_ALIGNMENT_CENTER, W - 80)
