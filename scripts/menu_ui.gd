class_name MenuUi
extends Control
## The main menu. It only reads and writes Settings and says what was chosen.

signal start_match
signal resume
signal warm_up
signal recentre
signal height_changed
signal quit
signal update
signal hand_changed
signal picture_changed
signal music_changed
signal hovered
signal clicked

const BOLD := preload("res://assets/fonts/barlow-condensed-latin-700-normal.woff2")
const MEDIUM := preload("res://assets/fonts/barlow-condensed-latin-500-normal.woff2")
const BLURB := {
	"501": "Count down from 501 to exactly zero.",
	"301": "The short version. Good for quick games.",
	"Cricket": "Close 15 to 20 and the bull in as few darts as you can.",
	"Around the Clock": "Hit 1 to 20 in order, then the bull.",
	"High Score": "Eight rounds. Score as many points as you can.",
	"Practice": "Throw freely and watch your average.",
}

const INK := Color(0.95, 0.93, 0.88)
const DIM := Color(0.66, 0.65, 0.61)
const ACCENT := Color(1.0, 0.70, 0.30)

var _title: Label
var _blurb: Label
var _resume: Button
var _version: Label
var _update: Button
var _status: Label
var _start: Button
var _finish_row: Control
var _hand_row: Control
var _music_row: Control


func _ready() -> void:
	theme = _make_theme()
	var bg := Panel.new()
	bg.set_anchors_preset(PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 44)
	add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 22)
	margin.add_child(col)

	var top := HBoxContainer.new()
	col.add_child(top)
	_title = _label("Frame Darts", 64, INK, BOLD)
	_title.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(_title)
	top.add_theme_constant_override("separation", 20)
	_version = _label("", 32, DIM)
	top.add_child(_version)
	_update = _button("", func() -> void: update.emit())
	_update.visible = false
	_update.add_theme_stylebox_override("normal", _box(Color(0.30, 0.21, 0.10), ACCENT))
	_update.add_theme_stylebox_override("hover", _box(Color(0.40, 0.28, 0.13), ACCENT))
	top.add_child(_update)
	_resume = _button("Resume", func() -> void: resume.emit())
	top.add_child(_resume)

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 56)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	col.add_child(body)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.35
	left.add_theme_constant_override("separation", 12)
	body.add_child(left)
	left.add_child(_label("Game", 34, DIM))
	var modes := GridContainer.new()
	modes.columns = 3
	modes.add_theme_constant_override("h_separation", 12)
	modes.add_theme_constant_override("v_separation", 12)
	left.add_child(modes)
	_choices(modes, MatchRules.MODES, MatchRules.MODES.find(Settings.mode), func(i: int) -> void:
		Settings.mode = MatchRules.MODES[i]
		_sync(), 92)
	_blurb = _label("", 32, DIM)
	_blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_blurb.custom_minimum_size.y = 42
	left.add_child(_blurb)
	_finish_row = _row(left, "Finish on", ["A double", "Anything"], 0 if Settings.double_out else 1,
			func(i: int) -> void: Settings.double_out = i == 0)
	left.add_child(_label("Your darts", 34, DIM))
	_hand_row = _row(left, "Throw with", ["Left hand", "Right hand"], Settings.last_hand, func(i: int) -> void:
		Settings.last_hand = i
		hand_changed.emit())
	_row(left, "Next dart", ["From other hand", "Automatic"], 0 if Settings.pick_up else 1,
			func(i: int) -> void: Settings.pick_up = i == 0)
	_music_row = _row(left, "Radio", ["Off", "Low", "Mid", "Full"], 0, func(i: int) -> void:
		Settings.music_volume = [0.0, 0.3, 0.5, 0.8][i]
		Settings.apply_volume()
		music_changed.emit())
	_row(left, "Tavern", ["Off", "Low", "Mid", "Full"], 0 if Settings.hall_volume < 0.1 else (1 if Settings.hall_volume < 0.5 else (2 if Settings.hall_volume < 0.8 else 3)),
			func(i: int) -> void:
		Settings.hall_volume = [0.0, 0.4, 0.6, 1.0][i]
		Settings.apply_volume())
	var hint := _label("Point a controller at a button and pull the trigger.\nYour other hand shows how the dart sits.", 32, DIM)
	hint.size_flags_vertical = SIZE_EXPAND | SIZE_SHRINK_END
	left.add_child(hint)
	_status = _label("", 28, DIM)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.y = 76
	left.add_child(_status)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 12)
	body.add_child(right)
	right.add_child(_label("Your throw", 34, DIM))
	_row(right, "Aiming", ["Real", "Light", "Strong", "Fun"], Settings.aiming,
			func(i: int) -> void: Settings.aiming = i)
	_row(right, "Flight", ["Flat", "Medium", "High arc"], Settings.flight,
			func(i: int) -> void: Settings.flight = i)
	_stepper(right, "Dart up or down", "dart_up", 90)
	_stepper(right, "Dart in or out", "dart_out", 60)
	_wide(right, "Tune my throw (5 darts)", func() -> void: warm_up.emit())
	right.add_child(_label("Room", 34, DIM))
	_row(right, "Board", ["Auto", "1.73 m", "Eye level"], Settings.board_height, func(i: int) -> void:
		Settings.board_height = i
		height_changed.emit())
	_row(right, "Picture", ["Normal", "Sharp", "Sharpest"], Settings.picture, func(i: int) -> void:
		Settings.picture = i
		picture_changed.emit())
	_row(right, "Drawing", ["Safe", "Fast", "Foveated"], Settings.drawing, func(i: int) -> void:
		Settings.drawing = i
		picture_changed.emit())
	_row(right, "Volume", ["Off", "Low", "Mid", "Full"], _volume_step(), func(i: int) -> void:
		Settings.volume = [0.0, 0.25, 0.5, 0.8][i]
		Settings.apply_volume())

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 16)
	col.add_child(bottom)
	_start = _button("Start game", func() -> void: start_match.emit())
	_start.size_flags_horizontal = SIZE_EXPAND_FILL
	_start.custom_minimum_size.y = 100
	_start.add_theme_font_size_override("font_size", 50)
	for state: String in ["normal", "hover", "pressed"]:
		_start.add_theme_stylebox_override(state, _box({"normal": ACCENT, "hover": ACCENT.lightened(0.25),
			"pressed": ACCENT.darkened(0.15)}[state]))
	for c: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		_start.add_theme_color_override(c, Color(0.09, 0.06, 0.02))
	bottom.add_child(_start)
	bottom.add_child(_button("Stand me on the line", func() -> void: recentre.emit()))
	var leave := _button("Quit", func() -> void: quit.emit())
	leave.custom_minimum_size.x = 170
	bottom.add_child(leave)
	_sync()


## headline: shown at the top, such as who won. can_resume: a match is still running.
func open(headline: String, can_resume: bool, again: bool) -> void:
	_title.text = headline
	var loud := 0
	if Settings.music_on:
		loud = 1 if Settings.music_volume < 0.4 else (2 if Settings.music_volume < 0.65 else 3)
	(_music_row.find_children("*", "Button", true, false)[loud] as Button).button_pressed = true
	(_hand_row.find_children("*", "Button", true, false)[Settings.last_hand] as Button).button_pressed = true
	_resume.visible = can_resume
	_start.text = "Play again" if again else ("Start new game" if can_resume else "Start game")


func show_status(text: String) -> void:
	if _status.text != text:
		_status.text = text


func show_update(updater: Updater) -> void:
	_version.text = "Version " + Updater.installed()
	_update.visible = updater.state in [Updater.AVAILABLE, Updater.DOWNLOADING, Updater.READY, Updater.FAILED]
	_update.disabled = updater.state == Updater.DOWNLOADING
	match updater.state:
		Updater.CHECKING:
			_version.text += ", looking for updates"
		Updater.CURRENT:
			_version.text += ", couldn't check for updates" if updater.offline else ", up to date"
		Updater.AVAILABLE:
			_update.text = "Update to " + updater.version
		Updater.DOWNLOADING:
			_update.text = "Updating, %d%%" % int(updater.progress * 100)
		Updater.READY:
			_update.text = "Restart to finish"
		Updater.FAILED:
			_version.text = updater.error
			_update.text = "Try again"


func _sync() -> void:
	_blurb.text = BLURB[Settings.mode]
	var x01: bool = Settings.mode in ["501", "301"]
	_dim(_finish_row, x01)


func _dim(row: Control, on: bool) -> void:
	row.modulate.a = 1.0 if on else 0.25
	for b in row.find_children("*", "Button", true, false):
		(b as Button).disabled = not on


func _volume_step() -> int:
	var best := 0
	for i in 4:
		if absf([0.0, 0.25, 0.5, 0.8][i] - Settings.volume) < absf([0.0, 0.25, 0.5, 0.8][best] - Settings.volume):
			best = i
	return best


func _label(text: String, px: int, color: Color, font: Font = MEDIUM) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 70)
	b.pressed.connect(func() -> void:
		clicked.emit()
		action.call())
	b.mouse_entered.connect(func() -> void:
		if not b.disabled:
			hovered.emit())
	return b


func _wide(parent: Control, text: String, action: Callable) -> void:
	var b := _button(text, action)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(b)


func _choices(parent: Control, names: Array, current: int, action: Callable, height := 70) -> void:
	var group := ButtonGroup.new()
	for i in names.size():
		var b := _button(names[i], action.bind(i))
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == current
		b.custom_minimum_size.y = height
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		parent.add_child(b)


func _row(parent: Control, text: String, names: Array, current: int, action: Callable) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.size_flags_horizontal = SIZE_EXPAND_FILL
	var l := _label(text, 34, INK)
	l.custom_minimum_size.x = 140
	row.add_child(l)
	_choices(row, names, current, action)
	parent.add_child(row)
	return row


## A value in degrees with buttons to lower and raise it. Pressing the value sets it back to 0.
func _stepper(parent: Control, text: String, key: String, limit: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var l := _label(text, 34, INK)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(l)
	var value := _button("%d°" % Settings.get(key), func() -> void: pass)
	value.pressed.connect(func() -> void: _step(key, 0, limit, value))
	var less := _button("−", func() -> void: _step(key, -5, limit, value))
	var more := _button("+", func() -> void: _step(key, 5, limit, value))
	for b: Button in [less, value, more]:
		b.custom_minimum_size.x = 90
		row.add_child(b)
	value.custom_minimum_size.x = 120
	parent.add_child(row)


func _step(key: String, by: int, limit: int, value: Button) -> void:
	Settings.set(key, clampi(Settings.get(key) + by, -limit, limit) if by != 0 else 0)
	value.text = "%d°" % Settings.get(key)


static func _box(color: Color, border := Color.TRANSPARENT) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(12)
	s.content_margin_left = 18
	s.content_margin_right = 18
	if border.a > 0.0:
		s.border_color = border
		s.set_border_width_all(3)
	return s


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = MEDIUM
	t.default_font_size = 36
	var panel := _box(Color(0.075, 0.085, 0.09), Color(0.25, 0.26, 0.26))
	panel.set_corner_radius_all(28)
	t.set_stylebox("panel", "Panel", panel)
	t.set_stylebox("normal", "Button", _box(Color(0.15, 0.165, 0.17)))
	t.set_stylebox("hover", "Button", _box(Color(0.25, 0.27, 0.275)))
	t.set_stylebox("pressed", "Button", _box(Color(0.30, 0.21, 0.10), ACCENT))
	t.set_stylebox("hover_pressed", "Button", _box(Color(0.40, 0.28, 0.13), ACCENT))
	t.set_stylebox("disabled", "Button", _box(Color(0.15, 0.165, 0.17)))
	t.set_color("font_color", "Button", INK)
	t.set_color("font_hover_color", "Button", INK)
	t.set_color("font_pressed_color", "Button", Color(1.0, 0.88, 0.68))
	t.set_color("font_hover_pressed_color", "Button", Color(1.0, 0.92, 0.78))
	return t
