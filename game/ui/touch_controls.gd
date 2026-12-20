extends CanvasLayer
## On-screen controls for phones and tablets. SceneManager adds one to the root at start-up, so it
## lives across scene changes. It feeds the same input actions as the keyboard and the controller,
## so the rest of the game does not know whether a press came from a key, a button or a finger.
##
## Three modes, chosen every frame:
## - FULL: Circe can walk. A d-pad (bottom left) and an A button (bottom right) are shown.
## - TAP: a dialogue, the prologue or the credits has the controls. Nothing is drawn and a tap
##   anywhere means "continue". A Skip pill shows while a node in group "touch_skippable" exists.
## - HIDDEN: no touch seen yet, a key or controller button was the last input, or a node in group
##   "touch_controls_off" exists (the title screen and the herb lesson, which are tapped directly).

enum Mode { HIDDEN, TAP, FULL }

const GROUP := "touch_controls"
const OFF_GROUP := "touch_controls_off"
const SKIP_GROUP := "touch_skippable"
const DPAD_RADIUS := 150.0
const DPAD_DEAD_ZONE := 28.0
## A finger may land a little outside the drawn circle and still count.
const HIT_SLACK := 1.3
const A_RADIUS := 88.0
const SKIP_SIZE := Vector2(150.0, 64.0)
const MARGIN := 40.0
const FILL := Color(0.11, 0.08, 0.06, 0.42)
const EDGE := Color(0.85, 0.72, 0.45, 0.7)
const LIT := Color(0.95, 0.82, 0.5, 0.75)
const GLYPH := Color(1.0, 0.95, 0.85, 0.9)

## True once a finger touched the screen (or at start on a phone); false after a key or a
## controller button, so the Retroid's d-pad hides the overlay as soon as it is used.
var touch_active: bool = false
var mode: Mode = Mode.HIDDEN

var _canvas: Node2D
var _dpad_finger: int = -1
var _a_finger: int = -1
var _held_dirs: Array = []
var _a_held: bool = false

func _ready() -> void:
	layer = 80
	add_to_group(GROUP)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_canvas = Node2D.new()
	_canvas.name = "Canvas"
	add_child(_canvas)
	_canvas.draw.connect(_on_draw)
	var on_phone := OS.has_feature("web_android") or OS.has_feature("web_ios") \
		or OS.has_feature("android") or OS.has_feature("ios")
	_set_touch_active(on_phone and DisplayServer.is_touchscreen_available())

## For prompts: "A" instead of "E", "Tap" instead of "Enter".
static func is_active(tree: SceneTree) -> bool:
	if tree == null:
		return false
	var node := tree.get_first_node_in_group(GROUP)
	return node != null and node.touch_active

# ---------------------------------------------------------------- layout (pure, tested headless)

static func layout(screen: Vector2) -> Dictionary:
	return {
		"dpad": Vector2(MARGIN + DPAD_RADIUS, screen.y - MARGIN - DPAD_RADIUS),
		"a": Vector2(screen.x - MARGIN - A_RADIUS - 20.0, screen.y - MARGIN - DPAD_RADIUS),
		"skip": Rect2(Vector2(screen.x - MARGIN - SKIP_SIZE.x, MARGIN), SKIP_SIZE),
	}

## The actions a finger at `offset` from the d-pad centre holds down: none inside the dead zone,
## otherwise one of eight directions (a diagonal holds two actions, as two keys would).
static func dpad_actions(offset: Vector2, dead_zone: float = DPAD_DEAD_ZONE) -> Array:
	if offset.length() < dead_zone:
		return []
	var sector := wrapi(int(roundf(offset.angle() / (PI / 4.0))), 0, 8)
	match sector:
		0: return ["ui_right"]
		1: return ["ui_right", "ui_down"]
		2: return ["ui_down"]
		3: return ["ui_left", "ui_down"]
		4: return ["ui_left"]
		5: return ["ui_left", "ui_up"]
		6: return ["ui_up"]
		_: return ["ui_right", "ui_up"]

static func mode_for(active: bool, controls_off: bool, player_can_move: bool) -> Mode:
	if not active or controls_off:
		return Mode.HIDDEN
	return Mode.FULL if player_can_move else Mode.TAP

# ---------------------------------------------------------------- mode

func _process(_delta: float) -> void:
	var tree := get_tree()
	var player := tree.get_first_node_in_group("player")
	var can_move: bool = player != null and player.is_physics_processing()
	var new_mode := mode_for(touch_active, tree.get_nodes_in_group(OFF_GROUP).size() > 0, can_move)
	if new_mode != mode:
		_release_all()
		mode = new_mode
		print("[Touch] mode %s" % Mode.keys()[mode].to_lower())
	_canvas.queue_redraw()

func _set_touch_active(active: bool) -> void:
	if active == touch_active:
		return
	touch_active = active
	if not active:
		_release_all()
	print("[Touch] %s" % ("on" if active else "off"))

# ---------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_set_touch_active(true)
		_on_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_on_drag(event as InputEventScreenDrag)
	elif (event is InputEventKey or event is InputEventJoypadButton) and event.is_pressed():
		_set_touch_active(false)

func _on_touch(event: InputEventScreenTouch) -> void:
	var spots := layout(get_viewport().get_visible_rect().size)
	if not event.pressed:
		if event.index == _dpad_finger:
			_dpad_finger = -1
			_hold_dirs([])
			get_viewport().set_input_as_handled()
		elif event.index == _a_finger:
			_a_finger = -1
			_hold_a(false)
			get_viewport().set_input_as_handled()
		return
	match mode:
		Mode.FULL:
			if event.position.distance_to(spots["dpad"]) <= DPAD_RADIUS * HIT_SLACK:
				_dpad_finger = event.index
				_hold_dirs(dpad_actions(event.position - spots["dpad"]))
				get_viewport().set_input_as_handled()
			elif event.position.distance_to(spots["a"]) <= A_RADIUS * HIT_SLACK:
				_a_finger = event.index
				_hold_a(true)
				get_viewport().set_input_as_handled()
		Mode.TAP:
			var skip_rect: Rect2 = spots["skip"]
			if _skip_shown() and skip_rect.grow(12.0).has_point(event.position):
				_tap("ui_cancel")
			else:
				_tap("ui_accept")
			get_viewport().set_input_as_handled()

func _on_drag(event: InputEventScreenDrag) -> void:
	if event.index != _dpad_finger:
		return
	var centre: Vector2 = layout(get_viewport().get_visible_rect().size)["dpad"]
	_hold_dirs(dpad_actions(event.position - centre))
	get_viewport().set_input_as_handled()

func _skip_shown() -> bool:
	return mode == Mode.TAP and get_tree().get_nodes_in_group(SKIP_GROUP).size() > 0

# ---------------------------------------------------------------- actions

func _send(action: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	ev.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(ev)

## A tap is a press and a release, like a key that was hit and let go.
func _tap(action: String) -> void:
	print("[Touch] tap %s" % action)
	_send(action, true)
	_send(action, false)

func _hold_dirs(actions: Array) -> void:
	for action in _held_dirs:
		if not actions.has(action):
			_send(action, false)
	for action in actions:
		if not _held_dirs.has(action):
			_send(action, true)
	_held_dirs = actions.duplicate()

## A means "interact" only. Sending ui_accept too would let the dialogue that interact opens read
## the same press as "continue" and skip its first line.
func _hold_a(pressed: bool) -> void:
	if pressed == _a_held:
		return
	_a_held = pressed
	if pressed:
		print("[Touch] press interact")
	_send("interact", pressed)

func _release_all() -> void:
	_hold_dirs([])
	_hold_a(false)
	_dpad_finger = -1
	_a_finger = -1

# ---------------------------------------------------------------- drawing

func _on_draw() -> void:
	if mode == Mode.HIDDEN:
		return
	var spots := layout(get_viewport().get_visible_rect().size)
	if mode == Mode.FULL:
		_draw_dpad(spots["dpad"])
		_draw_a(spots["a"])
	elif _skip_shown():
		_draw_skip(spots["skip"])

func _draw_dpad(c: Vector2) -> void:
	_canvas.draw_circle(c, DPAD_RADIUS, FILL)
	_canvas.draw_arc(c, DPAD_RADIUS, 0.0, TAU, 64, EDGE, 3.0, true)
	var arrows := {"ui_right": 0.0, "ui_down": PI / 2.0, "ui_left": PI, "ui_up": -PI / 2.0}
	for action in arrows:
		var angle: float = arrows[action]
		var dir := Vector2.from_angle(angle)
		var side := dir.orthogonal()
		var tip := c + dir * (DPAD_RADIUS - 22.0)
		var base := c + dir * (DPAD_RADIUS - 72.0)
		var colour := LIT if _held_dirs.has(action) else GLYPH
		_canvas.draw_colored_polygon(PackedVector2Array([tip, base + side * 30.0, base - side * 30.0]), colour)
	_canvas.draw_circle(c, 22.0, Color(EDGE, 0.35))

func _draw_a(c: Vector2) -> void:
	_canvas.draw_circle(c, A_RADIUS, Color(LIT, 0.55) if _a_held else FILL)
	_canvas.draw_arc(c, A_RADIUS, 0.0, TAU, 48, EDGE, 3.0, true)
	_draw_text(c, "A", 64)

func _draw_skip(r: Rect2) -> void:
	_canvas.draw_rect(r, FILL)
	_canvas.draw_rect(r, EDGE, false, 2.0)
	_draw_text(r.get_center(), "Skip", 30)

func _draw_text(centre: Vector2, text: String, font_size: int) -> void:
	var font: Font = ThemeDB.fallback_font
	if ThemeDB.get_project_theme() and ThemeDB.get_project_theme().default_font:
		font = ThemeDB.get_project_theme().default_font
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var baseline := centre + Vector2(-w / 2.0, (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0)
	_canvas.draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, GLYPH)
