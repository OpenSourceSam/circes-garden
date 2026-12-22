extends CanvasLayer
## The panel in the top-left corner: the current day and the current quest goal, updated as flags change.

const UiStyle := preload("res://game/ui/ui_style.gd")
const StoryText := preload("res://game/data/story_text.gd")

var panel: PanelContainer
var day_label: Label
var quest_label: Label
var count_label: Label
## Everything below this line on the map is Scylla's side.
const COVE_TOP := 1800.0
var _at_cove := false

var _quest_texts: Dictionary = StoryText.QUEST_TITLES.duplicate(true)

func _ready() -> void:
	layer = 5
	add_to_group("hud")
	_build_ui()
	GameState.flag_changed.connect(_on_flag_changed)
	GameState.day_advanced.connect(_on_day_advanced)
	GameState.crop_harvested.connect(func(_p, _c): _refresh())
	GameState.crop_planted.connect(func(_p, _c): _refresh())
	_refresh()

func _build_ui() -> void:
	# Create panel container anchored to top-left
	panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(500, 0)

	# Position in top-left corner (CanvasLayer uses screen coords)
	panel.anchor_left = 0.0
	panel.anchor_right = 0.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	panel.offset_left = 10
	panel.offset_right = 510
	panel.offset_top = 10
	panel.offset_bottom = 10
	panel.grow_horizontal = Control.GROW_DIRECTION_END

	var style := UiStyle.panel(10, 8)
	panel.add_theme_stylebox_override("panel", style)

	add_child(panel)

	# Main VBox container
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	# Day label
	day_label = Label.new()
	day_label.text = _day_name(1)
	day_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	day_label.add_theme_font_override("font", UiStyle.TITLE_FONT)
	day_label.add_theme_font_size_override("font_size", 28)
	day_label.add_theme_color_override("font_color", UiStyle.GOLD_TEXT)
	vbox.add_child(day_label)

	# Separator
	var separator = HSeparator.new()
	separator.add_theme_constant_override("separation", 4)
	vbox.add_child(separator)

	# Quest objective label
	quest_label = Label.new()
	quest_label.text = "No active quest"
	quest_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	quest_label.add_theme_font_size_override("font_size", 34)
	quest_label.add_theme_color_override("font_color", UiStyle.TEXT)
	vbox.add_child(quest_label)

	# Progress under the goal, e.g. "1 of 3 planted".
	count_label = Label.new()
	count_label.add_theme_font_size_override("font_size", 32)
	count_label.add_theme_color_override("font_color", UiStyle.GOLD_TEXT)
	vbox.add_child(count_label)

## The goal also depends on which side of the water Circe is on.
func _process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var at_cove := player != null and player.global_position.y > COVE_TOP
	if at_cove != _at_cove:
		_at_cove = at_cove
		_refresh()

func _on_flag_changed(_flag: String, _value: bool) -> void:
	_refresh()

func _on_day_advanced(_new_day: int) -> void:
	_refresh()

func _refresh() -> void:
	# Update day counter
	day_label.text = _day_name(GameState.current_day)

	# Find active quest (check in reverse order - latest quest wins)
	var quest_text = "No active quest"
	var count_text := ""
	var quest_order = [
		"game_complete",
		"quest_5_active",
		"quest_4_active",
		"quest_3_active",
		"quest_2_active",
		"quest_1_active",
	]

	for quest_flag in quest_order:
		if GameState.get_flag(quest_flag):
			if quest_flag == "quest_2_active":
				var step := GameState.farm_step()
				quest_text = StoryText.FARM_STEPS[step[0]][0]
				count_text = StoryText.FARM_STEPS[step[0]][1] % step[1]
				if step[0] == "sleep" and step[1] == 1:
					count_text = "1 night to go"
			else:
				quest_text = _quest_texts.get(quest_flag, "Unknown quest")
				var here: Dictionary = StoryText.QUEST_AT_COVE if _at_cove else StoryText.QUEST_AT_HOME
				quest_text = here.get(quest_flag, quest_text)
			break

	var changed: bool = quest_label.text != quest_text
	quest_label.text = quest_text
	count_label.text = count_text
	count_label.visible = count_text != ""
	panel.reset_size.call_deferred()
	if changed:
		_glow()

## A new goal glows for a moment, so it is noticed.
func _glow() -> void:
	panel.modulate = Color(1.7, 1.5, 1.1)
	create_tween().tween_property(panel, "modulate", Color.WHITE, 1.2)

## "Day One": the heading's capitals font draws 1 like a Roman I, so days are spelled out.
func _day_name(day: int) -> String:
	const WORDS := ["Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten"]
	return "Day %s" % (WORDS[day] if day >= 0 and day < WORDS.size() else str(day))
