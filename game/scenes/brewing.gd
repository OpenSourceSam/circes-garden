extends CanvasLayer
## Brewing the Calming Potion at the worktable. Three moly go into the pot, then the player grabs the
## spoon and stirs. The brew glows brighter the harder they stir (util/vigor.gd: turns in the last five
## seconds). At full vigor the light swirls up out of the pot and Circe raises the potion.
##
## Phone: tap or drag the flowers, then circle a finger. Laptop: click or drag the flowers, click the
## spoon once and circle the mouse or trackpad (no need to hold the button). Keys and controllers:
## E / A drops a flower, then the arrows or d-pad pressed round in a circle stir.

signal brewed()

const TextureLoaderUtil := preload("res://game/util/texture_loader.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const StoryText := preload("res://game/data/story_text.gd")
const TouchControls := preload("res://game/ui/touch_controls.gd")
const Vigor := preload("res://game/util/vigor.gd")
const Stage := preload("res://game/scenes/brewing_stage.gd")
const FLOWERS := 3
## A key press in a new direction counts as half a turn: keys are slower work than a finger.
const KEY_TURN := 0.5
const DIRS := {"ui_right": 0.0, "ui_down": PI / 2.0, "ui_left": PI, "ui_up": -PI / 2.0}
const FINALE_SECONDS := 3.2

var _state := "drop"        # drop, stir, finale, done
var _vigor := Vigor.new()
var _stage: Node2D
var _title: Label
var _hint: Label
var _bar: ProgressBar
var _bar_fill: StyleBoxFlat
var _bar_box: VBoxContainer
var _bar_word: Label
var _dragging := -1
var _dropped := 0
var _grabbed := false
var _last_angle := INF
var _last_dir := ""
var _shown := 0.0
var _swish := 0.0
var _finale_time := 0.0

func _ready() -> void:
	layer = 20
	add_to_group("touch_controls_off")
	get_tree().call_group("hud", "hide")
	_set_player_movement(false)
	_stage = Stage.new()
	add_child(_stage)
	_build_ui()
	_show_text("drop")
	Input.use_accumulated_input = false   # every finger position counts, not only one per frame
	print("[Brew] drop")

func _exit_tree() -> void:
	Input.use_accumulated_input = true
	get_tree().call_group("hud", "show")

func _build_ui() -> void:
	var screen := get_viewport().get_visible_rect().size
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.panel(24, 18, 3))
	panel.position = Vector2(30, screen.y - 250)
	panel.size = Vector2(screen.x - 60, 220)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	_title = _label(54, UiStyle.GOLD_TEXT, true)
	box.add_child(_title)
	_hint = _label(36, UiStyle.TEXT)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size = Vector2(screen.x - 120, 0)
	box.add_child(_hint)

	_bar_box = VBoxContainer.new()
	_bar_box.position = Vector2(90, 40)
	_bar_box.size = Vector2(screen.x - 180, 0)
	_bar_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar_box)
	_bar_word = _label(46, UiStyle.GOLD_TEXT, true)
	_bar_word.add_theme_constant_override("outline_size", 12)
	_bar_word.add_theme_color_override("font_outline_color", Color(0.11, 0.08, 0.06))
	_bar_box.add_child(_bar_word)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.step = 0.0
	_bar.custom_minimum_size = Vector2(0, 40)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.13, 0.09, 0.06)
	bg.border_color = UiStyle.BORDER
	bg.set_border_width_all(4)
	bg.set_corner_radius_all(20)
	_bar_fill = StyleBoxFlat.new()
	_bar_fill.set_corner_radius_all(16)
	_bar_fill.set_expand_margin_all(-5)
	_bar.add_theme_stylebox_override("background", bg)
	_bar.add_theme_stylebox_override("fill", _bar_fill)
	_bar_box.add_child(_bar)
	_bar_box.hide()

func _label(font_size: int, color: Color, title: bool = false) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if title:
		label.add_theme_font_override("font", UiStyle.TITLE_FONT)
	return label

func _show_text(step: String) -> void:
	var text: Dictionary = StoryText.BREW_TEXT[step]
	_title.text = text["title"]
	_hint.text = text["touch"] if TouchControls.is_active(get_tree()) else text["keys"]

# ---------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	# A finger also arrives as a mouse (Godot's emulation), so only the mouse events are read here.
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_on_press(event.position) if event.pressed else _on_release(event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		_on_move(event.position)
	elif event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		if _state == "drop":
			_drop(_stage.next_flower())
		elif _state == "finale":
			_finish()
	elif _state == "stir":
		for action in DIRS:
			if event.is_action_pressed(action):
				get_viewport().set_input_as_handled()
				if action != _last_dir:
					_last_dir = action
					_grabbed = true
					_stage.push_spoon(DIRS[action])
					_stirred(KEY_TURN)

func _on_press(at: Vector2) -> void:
	match _state:
		"drop":
			_dragging = _stage.flower_at(at)
		"stir":
			_grabbed = true
			_last_angle = INF
			_on_move(at)
		"finale":
			_finish()

func _on_release(at: Vector2) -> void:
	if _state == "drop" and _dragging >= 0:
		# Over the pot, or just a tap on the flower: both drop it in. Let go elsewhere and it goes back.
		if _stage.over_pot(at) or _stage.flower_moved(_dragging) < 30.0:
			_drop(_dragging)
		else:
			_stage.return_flower(_dragging)
	_dragging = -1
	if TouchControls.is_active(get_tree()):
		_last_angle = INF

func _on_move(at: Vector2) -> void:
	if _state == "drop" and _dragging >= 0:
		_stage.drag_flower(_dragging, at)
	elif _state == "stir" and _grabbed:
		var from_centre: Vector2 = at - _stage.pot_centre()
		if from_centre.length() < 24.0:
			_last_angle = INF
			return
		var angle := from_centre.angle()
		if _last_angle != INF:
			var turned := absf(wrapf(angle - _last_angle, -PI, PI))
			# Straight back and forth through the middle is a half-circle jump, and not stirring. Up to
			# there it counts, because a slow phone reports a fast finger only a few times per turn.
			if turned < 2.7:
				_stirred(turned / TAU)
		_last_angle = angle
		_stage.point_spoon(angle)

func _drop(flower: int) -> void:
	if flower < 0:
		return
	_stage.drop_flower(flower)
	_dropped += 1
	AudioController.play_sfx("brew_pop", 0.8 + 0.2 * _dropped)
	print("[Brew] flower %d" % _dropped)
	if _dropped >= FLOWERS:
		_state = "busy"
		await get_tree().create_timer(0.8).timeout
		_state = "stir"
		_stage.show_spoon()
		_bar_box.show()
		_show_text("stir")
		print("[Brew] stir")

func _stirred(turns: float) -> void:
	_vigor.add(turns)
	_swish += turns
	if _swish >= 0.5:
		_swish = 0.0
		AudioController.play_sfx("brew_swish", 0.8 + 0.7 * _shown)

# ---------------------------------------------------------------- each frame

func _process(delta: float) -> void:
	if _state == "stir":
		if _grabbed:
			_vigor.tick(delta)
		var level: float = _vigor.level()
		_shown = lerpf(_shown, level, 1.0 - exp(-delta * 7.0))
		_bar.value = _shown
		_bar_fill.bg_color = Color(0.5, 0.62, 0.32).lerp(Color(0.45, 0.88, 1.0), _shown)
		var words: Array = StoryText.BREW_WORDS
		_bar_word.text = words[mini(int(_shown * words.size()), words.size() - 1)] if _grabbed else ""
		_stage.vigor = _shown
		if level >= 1.0:
			_begin_finale()
	elif _state == "finale":
		_finale_time += delta

func _begin_finale() -> void:
	_state = "finale"
	_finale_time = 0.0
	GameState.brew_calming_draught()
	print("[Brew] ready")
	_bar_box.hide()
	_title.text = ""
	_hint.text = ""
	_title.get_parent().get_parent().hide()
	_stage.play_finale()
	_show_player(false)      # she stands large in the light instead
	AudioController.play_sfx("brew_pop", 0.7)
	await get_tree().create_timer(1.5).timeout
	AudioController.play_sfx("brew_fanfare")
	await get_tree().create_timer(0.7).timeout
	_title.get_parent().get_parent().show()
	_show_text("made")
	print("[Brew] shown")

func _finish() -> void:
	if _finale_time < FINALE_SECONDS:
		return
	_state = "done"
	_show_player(true)
	_set_player_movement(true)
	print("[Brew] complete")
	brewed.emit()
	queue_free()

func _show_player(shown: bool) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player:
		player.visible = shown

func _set_player_movement(enabled: bool) -> void:
	var player = get_tree().get_first_node_in_group("player")
	if player:
		player.set_controls_enabled(enabled)
