extends CanvasLayer
## Hermes' memory test. A rules card waits for Start; then he shows herbs one at a time and Circe picks
## them back in the same order from five cards, two of them harmless look-alikes (wild carrot, bilberry).
## Three rounds: 3 herbs, then 4, then 5. A wrong herb or running out of time is a failure: Hermes drinks
## the brew, the colour drains, the screen flashes twice and shakes, and he falls over; then the panel
## shows his order above hers. After two failures in one round the next try is one herb shorter.
## The big title always says what to do now. No text is smaller than 32 px, so a phone can read it.
## Keyboard and controller: left/right move between the herbs, A / E / Enter pick. Mouse and touch: click
## or tap a card (the on-screen d-pad stays hidden here, and no herb is highlighted on touch).

signal minigame_completed()

const TextureLoaderUtil = preload("res://game/util/texture_loader.gd")
const UiStyle := preload("res://game/ui/ui_style.gd")
const StoryText := preload("res://game/data/story_text.gd")
const TouchControls := preload("res://game/ui/touch_controls.gd")
const MOLY_ICON := "res://assets/image_pipeline/generated/raw/sprites/ui/icon_moly.png"
const CARD_FLOWER := "res://assets/image_pipeline/generated/raw/sprites/ui/card_back_flower.png"
const HERB_PATH := "res://assets/image_pipeline/generated/raw/sprites/ui/herb_%s.png"
const RIGHT_COLOR := Color(0.62, 0.9, 0.52)
const WRONG_COLOR := Color(1.0, 0.58, 0.48)
const SPRIG_DARK := Color(0.42, 0.38, 0.34, 0.8)
const CARD_CREAM := Color(0.93, 0.87, 0.72)
const CARD_EDGE := Color(0.6, 0.45, 0.25)
const INK := Color(0.16, 0.11, 0.08)

const HERBS: Array[String] = ["moly", "nightshade", "hemlock", "wild_carrot", "bilberry"]
const REAL_HERBS: Array[String] = ["moly", "nightshade", "hemlock"]
const NAMES := {
	"moly": "Moly", "nightshade": "Nightshade", "hemlock": "Hemlock",
	"wild_carrot": "Wild carrot", "bilberry": "Bilberry",
}
const ROUNDS: Array[int] = [3, 4, 5]
const SHOW_SECONDS := 1.5
const ANSWER_SECONDS_PER_CARD := 3.0
const ROW_WIDTH := 920.0
const PANEL_SIZE := Vector2(1000, 1010)
const ORDINALS: Array[String] = ["1st", "2nd", "3rd", "4th", "5th"]

## The colour drain and the negative flash, over everything on screen.
const FX_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float gray = 0.0;
uniform float negative = 0.0;
void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 g = mix(c, vec3(l), gray);
	COLOR = vec4(mix(g, vec3(1.0) - g, negative), 1.0);
}
"""

## Set by hermes.gd, so he can drink the brew and fall over.
var hermes: Node2D

var _round: int = 0
var _round_fails: int = 0
var _length_cut: int = 0
var _extra_show: float = 0.0
var _wrong_lines: int = 0
var _slow_lines: int = 0
var _sequence: Array[String] = []
var _picked: int = 0
var _picks: Array[String] = []   # what Circe picked this round, a wrong herb included
var _state: String = "start"     # start, rules, watch, repeat, busy, failed
var _time_left: float = 0.0
var _time_total: float = 0.0
var _last_tick: int = 99
var _run_id: int = 0
var _hermes_pose := {}
var _rng := RandomNumberGenerator.new()
var _textures := {}

var _dim: ColorRect
var _panel: PanelContainer
var _title: Label                 # what to do now
var _sub: Label                   # round and herb count, or what went wrong
var _progress_row: HBoxContainer
var _rules: VBoxContainer
var _play: VBoxContainer
var _timer_bar: ProgressBar
var _shown_label: Label
var _cards_row: HBoxContainer
var _cards: Array[PanelContainer] = []
var _clue: Label
var _choices_row: HBoxContainer
var _choices: Array[Button] = []
var _picks_box: VBoxContainer
var _picks_row: HBoxContainer
var _say_label: Label
var _button: Button
var _fx_rect: ColorRect
var _fx: ShaderMaterial
var _speech: PanelContainer
var _speech_label: Label

func _ready() -> void:
	layer = 20
	# The herb cards are tapped directly, so no on-screen d-pad here.
	add_to_group("touch_controls_off")
	_rng.randomize()
	for herb in HERBS:
		_textures[herb] = TextureLoaderUtil.load_texture(HERB_PATH % herb)
	_textures["back"] = TextureLoaderUtil.load_texture(CARD_FLOWER)
	_build_ui()
	get_tree().call_group("hud", "hide")   # the goal box would stick out behind the panel
	_set_player_movement(false)
	AudioController.play_music("minigame")
	_show_rules()

# ---------------------------------------------------------------- building the panel

func _build_ui() -> void:
	# The island dims behind the lesson.
	_dim = ColorRect.new()
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(0.04, 0.03, 0.02, 0.6)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiStyle.panel(34, 28, 3))
	var screen := get_viewport().get_visible_rect().size
	_panel.size = PANEL_SIZE
	_panel.position = (screen - PANEL_SIZE) / 2.0
	_panel.pivot_offset = PANEL_SIZE / 2.0
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	_panel.add_child(vbox)

	_title = _label("", 52, UiStyle.GOLD_TEXT)
	_title.add_theme_font_override("font", UiStyle.TITLE_FONT)
	vbox.add_child(_title)

	# Which round this is, in words, beside three moly sprigs that light up one per round won.
	var status := HBoxContainer.new()
	status.alignment = BoxContainer.ALIGNMENT_CENTER
	status.add_theme_constant_override("separation", 20)
	status.custom_minimum_size = Vector2(0, 50)
	vbox.add_child(status)
	_sub = _label("", 36, UiStyle.TEXT)
	status.add_child(_sub)
	_progress_row = HBoxContainer.new()
	_progress_row.add_theme_constant_override("separation", 4)
	status.add_child(_progress_row)
	var icon := TextureLoaderUtil.load_texture(MOLY_ICON)
	for i in ROUNDS.size():
		var sprig := TextureRect.new()
		sprig.texture = icon
		sprig.custom_minimum_size = Vector2(48, 48)
		sprig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sprig.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sprig.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprig.modulate = SPRIG_DARK
		_progress_row.add_child(sprig)

	_build_rules(vbox)
	_build_play(vbox)

	_say_label = _label("", 34, Color(0.93, 0.85, 0.66))
	_say_label.add_theme_font_override("font", UiStyle.ITALIC_FONT)
	_say_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_say_label.custom_minimum_size = Vector2(ROW_WIDTH, 92)
	_say_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vbox.add_child(_say_label)

	# One button: Start on the rules card, Try again after a failure.
	_button = Button.new()
	_style_button(_button)
	_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_button.pressed.connect(_on_button)
	vbox.add_child(_button)

	# Hermes' line after a failure, at the bottom of the screen while the panel is away.
	_speech = PanelContainer.new()
	_speech.add_theme_stylebox_override("panel", UiStyle.panel(26, 16, 3))
	_speech.size = Vector2(900, 0)
	_speech.position = Vector2((screen.x - 900) / 2.0, screen.y - 240)
	_speech.modulate.a = 0.0
	_speech.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_speech)
	var speech_box := VBoxContainer.new()
	speech_box.mouse_filter = Control.MOUSE_FILTER_IGNORE   # or it swallows taps on Try again
	_speech.add_child(speech_box)
	var who := _label("HERMES", 30, UiStyle.GOLD_TEXT)
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	who.add_theme_font_override("font", UiStyle.TITLE_FONT)
	speech_box.add_child(who)
	_speech_label = _label("", 36, UiStyle.TEXT)
	_speech_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_speech_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_speech_label.custom_minimum_size = Vector2(840, 0)
	speech_box.add_child(_speech_label)

	# The screen effect sits above everything, switched on only for a failure.
	var fx_layer := CanvasLayer.new()
	fx_layer.layer = 90
	add_child(fx_layer)
	_fx_rect = ColorRect.new()
	_fx_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fx_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = FX_SHADER
	_fx = ShaderMaterial.new()
	_fx.shader = shader
	_fx_rect.material = _fx
	_fx_rect.hide()
	fx_layer.add_child(_fx_rect)

	# The lesson opens with a small pop.
	_panel.scale = Vector2(0.92, 0.92)
	_panel.modulate.a = 0.0
	var pop := create_tween().set_parallel()
	pop.tween_property(_panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_property(_panel, "modulate:a", 1.0, 0.2)


## The rules, one step per line, on screen until the player presses Start.
func _build_rules(parent: VBoxContainer) -> void:
	_rules = VBoxContainer.new()
	_rules.add_theme_constant_override("separation", 34)
	parent.add_child(_rules)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	_rules.add_child(gap)
	var pick := "Tap" if TouchControls.is_active(get_tree()) else "Pick"
	var steps: Array = StoryText.FLASH_RULES
	for i in steps.size():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 26)
		_rules.add_child(row)
		var number := _label(str(i + 1), 44, UiStyle.GOLD_TEXT)
		number.add_theme_font_override("font", UiStyle.TITLE_FONT)
		number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		number.custom_minimum_size = Vector2(76, 76)
		number.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var ring := StyleBoxFlat.new()
		ring.bg_color = Color(0.23, 0.17, 0.11)
		ring.border_color = UiStyle.BORDER
		ring.set_border_width_all(3)
		ring.set_corner_radius_all(38)
		number.add_theme_stylebox_override("normal", ring)
		row.add_child(number)
		var words := VBoxContainer.new()
		words.add_theme_constant_override("separation", 0)
		row.add_child(words)
		var what := _label(steps[i][0], 44, UiStyle.GOLD_TEXT)
		what.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		words.add_child(what)
		var how := _label((steps[i][1] as String).replace("{pick}", pick), 38, UiStyle.TEXT)
		how.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		words.add_child(how)
	if not TouchControls.is_active(get_tree()):
		_rules.add_child(_label(StoryText.FLASH_TEXT["keys"], 32, Color(UiStyle.TEXT, 0.8)))

func _build_play(parent: VBoxContainer) -> void:
	_play = VBoxContainer.new()
	_play.add_theme_constant_override("separation", 14)
	parent.add_child(_play)

	_timer_bar = ProgressBar.new()
	_timer_bar.show_percentage = false
	_timer_bar.custom_minimum_size = Vector2(0, 22)
	_timer_bar.max_value = 1.0
	_timer_bar.step = 0.0
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.29, 0.21, 0.14)
	bar_bg.set_corner_radius_all(11)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = UiStyle.GOLD_TEXT
	bar_fill.set_corner_radius_all(11)
	_timer_bar.add_theme_stylebox_override("background", bar_bg)
	_timer_bar.add_theme_stylebox_override("fill", bar_fill)
	_play.add_child(_timer_bar)

	_shown_label = _label(StoryText.FLASH_TEXT["showed"], 34, UiStyle.GOLD_TEXT)
	_play.add_child(_shown_label)

	# The cards Hermes shows; in Circe's turn the same row holds her answers.
	_cards_row = HBoxContainer.new()
	_cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_row.add_theme_constant_override("separation", 12)
	_play.add_child(_cards_row)

	# While he shows a herb: how to know it at a glance.
	_clue = _label("", 40, UiStyle.TEXT)
	_clue.custom_minimum_size = Vector2(0, 120)
	_clue.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_play.add_child(_clue)

	# Five herbs to pick from, in a new order every round.
	_choices_row = HBoxContainer.new()
	_choices_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_choices_row.add_theme_constant_override("separation", 12)
	_choices_row.custom_minimum_size = Vector2(0, 270)   # a little air between her slots and the herbs
	_play.add_child(_choices_row)
	for herb in HERBS:
		var button := _make_choice(herb)
		_choices_row.add_child(button)
		_choices.append(button)

	# After a failure: her picks, under his cards.
	_picks_box = VBoxContainer.new()
	_picks_box.add_theme_constant_override("separation", 14)
	_play.add_child(_picks_box)
	_picks_box.add_child(_label(StoryText.FLASH_TEXT["picked"], 34, UiStyle.GOLD_TEXT))
	_picks_row = HBoxContainer.new()
	_picks_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_picks_row.add_theme_constant_override("separation", 12)
	_picks_box.add_child(_picks_row)

## Shows only the parts this moment needs. The bar keeps its place, so the cards never jump.
func _layout(view: String) -> void:
	_rules.visible = view == "rules"
	_play.visible = view != "rules"
	_timer_bar.visible = view != "failed"
	_timer_bar.modulate.a = 1.0 if view == "repeat" else 0.0
	_shown_label.visible = view == "failed"
	_clue.visible = view == "watch" or view == "won"
	_choices_row.visible = view == "repeat"
	_picks_box.visible = view == "failed"
	_button.visible = view == "rules" or view == "failed"
	_progress_row.visible = view != "failed"

func _show_rules() -> void:
	_state = "rules"
	_title.text = StoryText.FLASH_TEXT["title"]
	_sub.text = StoryText.FLASH_TEXT["rounds"]
	_say(StoryText.FLASH_TEXT["intro"])
	_button.text = "Start"
	_layout("rules")
	_progress_row.hide()
	_button.grab_focus()
	print("[Minigame] rules ready")

func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

func _card_style(kind: String) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(10)
	box.set_border_width_all(3)
	box.set_content_margin_all(8)
	match kind:
		"back":
			box.bg_color = Color(0.42, 0.29, 0.17)
			box.border_color = Color(0.56, 0.4, 0.25)
		"face":
			box.bg_color = CARD_CREAM
			box.border_color = CARD_EDGE
		"ok":
			box.bg_color = Color(0.86, 0.93, 0.76)
			box.border_color = Color(0.36, 0.68, 0.32)
			box.set_border_width_all(5)
		"bad":
			box.bg_color = Color(0.95, 0.79, 0.75)
			box.border_color = Color(0.87, 0.27, 0.2)
			box.set_border_width_all(5)
		"now":
			box.bg_color = Color(0.23, 0.17, 0.11)
			box.border_color = UiStyle.GOLD_TEXT
			box.set_border_width_all(6)
		_:
			box.bg_color = Color(0.23, 0.17, 0.11)
			box.border_color = Color(0.42, 0.3, 0.18)
	return box

func _build_cards(n: int, kind: String) -> void:
	for card in _cards:
		_cards_row.remove_child(card)
		card.queue_free()
	_cards.clear()
	for i in n:
		var card := _make_card(n)
		_cards_row.add_child(card)
		_cards.append(card)
		_dress_card(card, i, kind)

## A card: a picture with the herb's name under it, or a number, or a face-down flower.
func _make_card(n: int) -> PanelContainer:
	var card := PanelContainer.new()
	var w := minf(200.0, floorf((ROW_WIDTH - 12.0 * (n - 1)) / n))
	card.custom_minimum_size = Vector2(w, 230)
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var box := VBoxContainer.new()
	box.name = "Box"
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 0)
	card.add_child(box)
	var pic := TextureRect.new()
	pic.name = "Pic"
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	box.add_child(pic)
	var herb_name := _label("", 32, INK)
	herb_name.name = "HerbName"
	box.add_child(herb_name)
	var num := _label("", 64, Color(0.68, 0.53, 0.35))
	num.name = "Num"
	num.add_theme_font_override("font", UiStyle.TITLE_FONT)
	box.add_child(num)
	return card

func _set_card(i: int, kind: String, herb: String = "") -> void:
	_dress_card(_cards[i], i, kind, herb)

## kind: back (face down), face (showing herb), empty / now (Circe's answer slots), ok / bad (her answers).
func _dress_card(card: PanelContainer, i: int, kind: String, herb: String = "") -> void:
	card.add_theme_stylebox_override("panel", _card_style(kind))
	var pic: TextureRect = card.get_node("Box/Pic")
	var num: Label = card.get_node("Box/Num")
	var herb_name: Label = card.get_node("Box/HerbName")
	var has_herb := herb != ""
	pic.visible = has_herb or kind == "back"
	herb_name.visible = has_herb
	num.visible = not pic.visible
	if has_herb:
		pic.texture = _textures[herb]
		pic.custom_minimum_size = Vector2(128, 144)
		herb_name.text = NAMES[herb]
	elif kind == "back":
		pic.texture = _textures["back"]
		pic.custom_minimum_size = Vector2(66, 66)
	else:
		num.text = str(i + 1)
		num.add_theme_color_override("font_color", UiStyle.GOLD_TEXT if kind == "now" else Color(0.68, 0.53, 0.35))

## A face-down card turns over (or back) by squashing to nothing and opening again.
func _flip(i: int, kind: String, herb: String = "") -> void:
	var card := _cards[i]
	card.pivot_offset = card.size / 2.0
	var close := create_tween()
	close.tween_property(card, "scale:x", 0.04, 0.12).set_ease(Tween.EASE_IN)
	await close.finished
	_set_card(i, kind, herb)
	var open := create_tween()
	open.tween_property(card, "scale:x", 1.0, 0.12).set_ease(Tween.EASE_OUT)
	await open.finished

func _make_choice(herb: String) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(174, 230)
	button.size_flags_vertical = Control.SIZE_SHRINK_END
	button.focus_mode = Control.FOCUS_ALL
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_top = 6
	box.offset_bottom = -6
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(box)
	var pic := TextureRect.new()
	pic.texture = _textures[herb]
	pic.custom_minimum_size = Vector2(128, 144)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(pic)
	var name_label := _label(NAMES[herb], 32, INK)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(name_label)
	button.pressed.connect(_on_choice.bind(herb))
	button.set_meta("herb", herb)
	return button

## The gold frame shows where the keyboard or controller is. On a touch screen it would look like a
## hint, so there every herb looks the same until a finger is on it.
func _set_highlight(on: bool) -> void:
	var normal := _card_style("face")
	var focus := _card_style("face")
	focus.border_color = Color(0.85, 0.55, 0.1)
	focus.set_border_width_all(6)
	focus.bg_color = Color(0.98, 0.93, 0.8)
	for button in _choices:
		button.add_theme_stylebox_override("normal", normal)
		button.add_theme_stylebox_override("disabled", normal)
		button.add_theme_stylebox_override("pressed", focus)
		button.add_theme_stylebox_override("hover", focus if on else normal)
		button.add_theme_stylebox_override("focus", focus if on else normal)

func _style_button(button: Button) -> void:
	button.custom_minimum_size = Vector2(420, 96)
	button.add_theme_font_size_override("font_size", 42)
	button.add_theme_color_override("font_color", UiStyle.TEXT)
	button.add_theme_color_override("font_focus_color", UiStyle.GOLD_TEXT)
	button.add_theme_color_override("font_hover_color", UiStyle.GOLD_TEXT)
	var normal := UiStyle.panel(12, 8, 1)
	normal.bg_color = Color(0.2, 0.14, 0.09, 0.95)
	var focus := UiStyle.panel(12, 8, 3)
	focus.bg_color = Color(0.3, 0.21, 0.11, 1.0)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", focus)
	button.add_theme_stylebox_override("focus", focus)
	button.add_theme_stylebox_override("pressed", focus)

func _set_choices_enabled(enabled: bool) -> void:
	for button in _choices:
		button.disabled = not enabled
		button.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE

func _light_sprigs() -> void:
	for i in _progress_row.get_child_count():
		var sprig: TextureRect = _progress_row.get_child(i)
		var lit := i < _round
		var target := Color(1, 1, 1, 1) if lit else SPRIG_DARK
		if lit and sprig.modulate != target:
			sprig.pivot_offset = sprig.size / 2.0
			sprig.scale = Vector2(1.5, 1.5)
			create_tween().tween_property(sprig, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK)
		sprig.modulate = target

func _say(text: String) -> void:
	_say_label.text = "Hermes: “%s”" % text if text != "" else ""

func _round_text() -> String:
	return "Round %d of %d" % [mini(_round + 1, ROUNDS.size()), ROUNDS.size()]

# ---------------------------------------------------------------- the rounds

func _make_sequence(n: int) -> Array[String]:
	for _try in 200:
		var seq: Array[String] = []
		while seq.size() < n:
			var herb: String = HERBS[_rng.randi_range(0, HERBS.size() - 1)]
			if seq.size() > 0 and seq[-1] == herb:
				continue
			seq.append(herb)
		# From the second round on, at least one look-alike is in his cards.
		var has_lookalike := false
		for herb in seq:
			if not REAL_HERBS.has(herb):
				has_lookalike = true
		if _round == 0 or has_lookalike:
			return seq
	var fallback: Array[String] = []
	for i in n:
		fallback.append(HERBS[i % HERBS.size()])
	return fallback

func _start_round() -> void:
	_run_id += 1
	var my := _run_id
	var n := maxi(2, ROUNDS[_round] - _length_cut)
	_sequence = _make_sequence(n)
	_picked = 0
	_picks.clear()
	_state = "watch"
	_set_choices_enabled(false)
	_title.text = StoryText.FLASH_TEXT["watch"]
	_sub.text = _round_text()
	_clue.text = ""
	_say("")
	_build_cards(n, "back")
	_layout("watch")
	print("[Minigame] round %d, %d cards" % [_round + 1, n])
	await get_tree().create_timer(1.0).timeout
	for i in n:
		if my != _run_id:
			return
		_sub.text = "%s  ·  Herb %d of %d" % [_round_text(), i + 1, n]
		await _flip(i, "face", _sequence[i])
		_clue.text = StoryText.HERB_CLUES[_sequence[i]]
		await get_tree().create_timer(SHOW_SECONDS + _extra_show).timeout
		if my != _run_id:
			return
		_clue.text = ""
		await _flip(i, "back")
		await get_tree().create_timer(0.15).timeout
	if my == _run_id:
		_begin_repeat()

func _begin_repeat() -> void:
	var n := _sequence.size()
	_state = "repeat"
	_sub.text = _round_text()
	_ask_for_next()
	for i in n:
		_set_card(i, "now" if i == 0 else "empty")
	# The five herbs in a new order every round.
	var order := _choices.duplicate()
	order.shuffle()
	for i in order.size():
		_choices_row.move_child(order[i], i)
	var touch := TouchControls.is_active(get_tree())
	_set_highlight(not touch)
	_set_choices_enabled(true)
	_layout("repeat")
	var answer: Array[String] = []
	for herb in _sequence:
		for i in _choices_row.get_child_count():
			if _choices_row.get_child(i).get_meta("herb") == herb:
				answer.append(str(i))
	# The automated playthrough reads this line to pick the right herbs.
	print("[Minigame] answer %s" % ",".join(answer))
	if not touch:
		(_choices_row.get_child(0) as Button).grab_focus()
	_time_total = ANSWER_SECONDS_PER_CARD * n
	_time_left = _time_total
	_last_tick = 99
	_timer_bar.value = 1.0

## The title is the instruction: which herb to pick now.
func _ask_for_next() -> void:
	var pick := "Tap" if TouchControls.is_active(get_tree()) else "Pick"
	_title.text = "%s the %s herb" % [pick, ORDINALS[_picked]]

func _process(delta: float) -> void:
	if _state != "repeat":
		return
	_time_left -= delta
	_timer_bar.value = maxf(0.0, _time_left / _time_total)
	var fill: StyleBoxFlat = _timer_bar.get_theme_stylebox("fill")
	fill.bg_color = WRONG_COLOR if _time_left < 3.0 else UiStyle.GOLD_TEXT
	# A tick each second for the last three.
	var whole := ceili(_time_left)
	if _time_left < 3.0 and whole < _last_tick:
		_last_tick = whole
		AudioController.play_sfx("urgency")
	if _time_left <= 0.0:
		_fail("slow")

func _on_choice(herb: String) -> void:
	if _state != "repeat":
		return
	_picks.append(herb)
	if herb != _sequence[_picked]:
		_set_card(_picked, "bad", herb)
		_fail("wrong")
		return
	_set_card(_picked, "ok", herb)
	AudioController.play_sfx("correct")
	_picked_next()

func _picked_next() -> void:
	_picked += 1
	if _picked < _sequence.size():
		_set_card(_picked, "now")
		_ask_for_next()
		return
	_picked = 0
	_win_round()

func _win_round() -> void:
	_state = "busy"
	_set_choices_enabled(false)
	_layout("won")
	_round += 1
	_round_fails = 0
	_length_cut = 0
	_extra_show = 0.0
	_light_sprigs()
	if _round >= ROUNDS.size():
		_title.text = StoryText.FLASH_TEXT["passed"]
		_sub.text = "All three rounds"
		_clue.text = StoryText.FLASH_TEXT["win"]
		AudioController.play_sfx("harvest")
		await get_tree().create_timer(2.2).timeout
		_set_player_movement(true)
		print("[Minigame] complete")
		minigame_completed.emit()
		AudioController.play_music("world")
		queue_free()
		return
	var quips: Array = StoryText.MINIGAME_CORRECT_QUIPS
	_title.text = StoryText.FLASH_TEXT["round_won"]
	_sub.text = "Next: %d herbs" % ROUNDS[_round]
	_clue.text = quips[(_round - 1) % quips.size()]
	await get_tree().create_timer(2.0).timeout
	_start_round()

# ---------------------------------------------------------------- the failure moment

## He drinks it, the colour drains, two negative flashes (under the safe limit of three in any one
## second), he falls over, the screen shakes, the failure sound plays and he mocks you.
func _fail(kind: String) -> void:
	_state = "busy"
	_round_fails += 1
	_set_choices_enabled(false)
	_title.text = "Out of time" if kind == "slow" else "Herb %d was wrong" % (_picked + 1)
	print("[Minigame] failed: %s" % kind)
	AudioController.play_sfx("wrong")
	await get_tree().create_timer(0.8).timeout
	# The panel steps aside so the player sees Hermes.
	var away := create_tween().set_parallel()
	away.tween_property(_panel, "modulate:a", 0.0, 0.2)
	away.tween_property(_dim, "color:a", 0.0, 0.2)
	await away.finished
	_fx_rect.show()
	_fx.set_shader_parameter("negative", 0.0)
	_fx.set_shader_parameter("gray", 1.0)
	await get_tree().create_timer(0.15).timeout
	for i in 2:
		_fx.set_shader_parameter("negative", 1.0)
		await get_tree().create_timer(0.09).timeout
		_fx.set_shader_parameter("negative", 0.0)
		await get_tree().create_timer(0.11).timeout
	_topple_hermes(true)
	SceneManager.shake_camera(0.45, 8.0)
	_shake_node(_speech)
	AudioController.play_sfx("failure")
	if kind == "slow":
		_speech_label.text = StoryText.FLASH_FAIL_SLOW[_slow_lines % StoryText.FLASH_FAIL_SLOW.size()]
		_slow_lines += 1
	else:
		_speech_label.text = StoryText.FLASH_FAIL_WRONG[_wrong_lines % StoryText.FLASH_FAIL_WRONG.size()]
		_wrong_lines += 1
	_speech.modulate.a = 1.0
	_say(_speech_label.text)
	# The colour comes back slowly while he lies there.
	var recover := create_tween()
	recover.tween_method(func(v: float): _fx.set_shader_parameter("gray", v), 1.0, 0.0, 0.9)
	await get_tree().create_timer(2.4).timeout
	_fx_rect.hide()
	# Back to the panel: show the right order, and offer another try.
	if kind == "slow":
		_sub.text = "You picked %d of %d herbs" % [_picks.size(), _sequence.size()]
	else:
		_sub.text = "It was %s, not %s" % [NAMES[_sequence[_picked]].to_lower(), NAMES[_picks[-1]].to_lower()]
	_button.text = StoryText.FLASH_TEXT["again"]
	if _round_fails >= 2 and ROUNDS[_round] - _length_cut > 2:
		_length_cut += 1
		_round_fails = 0
		_extra_show = 0.3
		_button.text = StoryText.FLASH_TEXT["fewer"] % (ROUNDS[_round] - _length_cut)
	for i in _sequence.size():
		_set_card(i, "face", _sequence[i])
	_show_picks()
	_layout("failed")
	var back := create_tween().set_parallel()
	back.tween_property(_panel, "modulate:a", 1.0, 0.25)
	back.tween_property(_dim, "color:a", 0.6, 0.25)
	back.tween_property(_speech, "modulate:a", 0.0, 0.25)
	_button.grab_focus()
	_state = "failed"
	print("[Minigame] try again ready")

## Her picks under his cards: green where they match, red where she went wrong, numbers where she
## never got to.
func _show_picks() -> void:
	for card in _picks_row.get_children():
		_picks_row.remove_child(card)
		card.queue_free()
	for i in _sequence.size():
		var card := _make_card(_sequence.size())
		_picks_row.add_child(card)
		if i < _picks.size():
			_dress_card(card, i, "ok" if _picks[i] == _sequence[i] else "bad", _picks[i])
		else:
			_dress_card(card, i, "empty")

func _on_button() -> void:
	if _state == "failed":
		_topple_hermes(false)
	elif _state != "rules":
		return
	_start_round()

## Lays Hermes on his back, or stands him up again.
func _topple_hermes(down: bool) -> void:
	if hermes == null or not is_instance_valid(hermes):
		return
	var sprite := hermes.get_node_or_null("Sprite") as Node2D
	if sprite == null:
		return
	if down:
		_hermes_pose = {"rotation": sprite.rotation, "position": sprite.position}
		hermes.set_physics_process(false)
		var fall := create_tween().set_parallel()
		fall.tween_property(sprite, "rotation", -PI / 2.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		fall.tween_property(sprite, "position", Vector2(4, 6), 0.28)
	elif not _hermes_pose.is_empty():
		sprite.rotation = _hermes_pose["rotation"]
		sprite.position = _hermes_pose["position"]
		_hermes_pose = {}
		hermes.set_physics_process(true)

func _shake_node(node: Control) -> void:
	var base := node.position
	var tween := create_tween()
	for offset in [Vector2(-9, 4), Vector2(8, -5), Vector2(-6, 3), Vector2(4, -2), Vector2.ZERO]:
		tween.tween_property(node, "position", base + offset, 0.06)

# ---------------------------------------------------------------- input

## Keys are handled here, before the buttons see them, so left / right always step one herb along
## the row in its current order and E / Enter always picks the herb in focus.
func _input(event: InputEvent) -> void:
	var accept := event.is_action_pressed("interact") or event.is_action_pressed("ui_accept")
	var step := 0
	if event.is_action_pressed("ui_right"):
		step = 1
	elif event.is_action_pressed("ui_left"):
		step = -1
	if not accept and step == 0:
		return
	get_viewport().set_input_as_handled()
	if _state == "failed" or _state == "rules":
		if accept:
			_on_button()
		return
	if _state != "repeat":
		return
	var focused := get_viewport().gui_get_focus_owner()
	var index := -1
	if focused is Button and _choices.has(focused):
		index = (focused as Button).get_index()
	_set_highlight(true)   # a key or the controller is in use, so show where it is
	if step != 0:
		var target := clampi(index + step, 0, _choices_row.get_child_count() - 1) if index >= 0 else 0
		(_choices_row.get_child(target) as Button).grab_focus()
		AudioController.play_sfx("ui_move")
	elif index >= 0:
		_on_choice(_choices_row.get_child(index).get_meta("herb"))
	else:
		(_choices_row.get_child(0) as Button).grab_focus()

func _exit_tree() -> void:
	get_tree().call_group("hud", "show")
	_topple_hermes(false)

func _set_player_movement(enabled: bool) -> void:
	var player = get_tree().get_first_node_in_group("player")
	if player:
		player.set_controls_enabled(enabled)
