extends CharacterBody2D
## Circe. Walks with the arrow keys, WASD or a d-pad and interacts with whatever is in reach.

const TextureLoaderUtil := preload("res://game/util/texture_loader.gd")
const SpriteSheet := preload("res://game/util/sprite_sheet.gd")
const WorldLabel := preload("res://game/util/world_label.gd")
const GroundShadow := preload("res://game/util/ground_shadow.gd")
const TouchControls := preload("res://game/ui/touch_controls.gd")
const CIRCE_IDLE_PATH := "res://assets/image_pipeline/generated/raw/sprites/characters/circe/circe_idle.png"
const CIRCE_WALK_PATH := "res://assets/image_pipeline/generated/raw/sprites/characters/circe/circe_walk.png"
const CIRCE_PET_PATH := "res://assets/image_pipeline/generated/raw/sprites/characters/circe/circe_pet.png"
const CIRCE_TOSS_PATH := "res://assets/image_pipeline/generated/raw/sprites/characters/circe/circe_toss.png"
const DUST_TEXTURE_PATH := "res://assets/image_pipeline/generated/raw/sprites/ui/particle_soft.png"
## The playable strip is 540 px wide and the map 3500 px tall; keep a margin for the sprite.
const WALK_BOUNDS := Rect2(16.0, 24.0, 508.0, 3456.0)
const POSITION_REPORT_INTERVAL := 0.1
## The camera shows the full width of the strip.
const SCREEN_WIDTH := 540.0
const PROMPT_FONT_SIZE := 36

@export var speed: float = 100.0

@onready var interaction_label: Label = $InteractionPrompt
@onready var sprite: AnimatedSprite2D = $Sprite

var _nearby_interactable: Node = null
var _facing: String = "down"
var _position_report_timer: float = 0.0
var _was_moving: bool = false
var _dust: CPUParticles2D

func _ready() -> void:
	add_to_group("player")
	WorldLabel.setup(interaction_label, -30.0, true, PROMPT_FONT_SIZE)
	# The world font leaves specks over some letters at this size, so the prompt uses the interface
	# font at double size, halved: one font pixel is one screen pixel under the 2x camera.
	interaction_label.label_settings.font = preload("res://assets/fonts/text.tres")
	interaction_label.label_settings.outline_size = 0
	interaction_label.scale = Vector2(0.5, 0.5)
	interaction_label.hide()
	_setup_key_cap()
	GroundShadow.attach(self, Vector2(0, 18), Vector2(13, 5))
	_setup_animations()
	_setup_dust()

func _setup_dust() -> void:
	_dust = CPUParticles2D.new()
	_dust.name = "Dust"
	_dust.texture = TextureLoaderUtil.load_texture(DUST_TEXTURE_PATH)
	_dust.amount = 10
	_dust.lifetime = 0.45
	_dust.emitting = false
	_dust.position = Vector2(0, 14)
	_dust.direction = Vector2(0, -1)
	_dust.spread = 70.0
	_dust.gravity = Vector2(0, 0)
	_dust.initial_velocity_min = 8.0
	_dust.initial_velocity_max = 22.0
	_dust.scale_amount_min = 0.25
	_dust.scale_amount_max = 0.45
	_dust.color = Color(0.78, 0.68, 0.48, 0.55)
	_dust.z_index = -1
	add_child(_dust)

func _physics_process(delta: float) -> void:
	var input_dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	velocity = input_dir * speed
	move_and_slide()
	global_position = global_position.clamp(WALK_BOUNDS.position, WALK_BOUNDS.end)
	var moving := input_dir.length() > 0.01
	if moving and interaction_label.visible:
		_place_prompt()
	_update_animation(input_dir, moving)
	_dust.emitting = moving
	if moving:
		_retarget()
	_report_position(delta, moving)

func _report_position(delta: float, moving: bool) -> void:
	# Console breadcrumbs for the automated playtest (tools/pixelart/playtest.py).
	_position_report_timer += delta
	if (moving and _position_report_timer >= POSITION_REPORT_INTERVAL) or (_was_moving and not moving):
		_position_report_timer = 0.0
		print("[Player] at %d,%d" % [int(global_position.x), int(global_position.y)])
		_retarget()      # with two things in reach, walking from one to the other changes the target
	_was_moving = moving

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and _nearby_interactable:
		# Consume the press so the dialogue it may open does not also read it as "continue".
		get_viewport().set_input_as_handled()
		_nearby_interactable.interact()
		call_deferred("refresh_prompt")

## Dialogue and the herb lesson pause Circe; the prompt hides with her controls.
func set_controls_enabled(enabled: bool) -> void:
	set_physics_process(enabled)
	set_process_unhandled_input(enabled)
	interaction_label.visible = enabled and _nearby_interactable != null and is_instance_valid(_nearby_interactable)
	if enabled:
		refresh_prompt()

func _on_interaction_zone_body_entered(_body: Node) -> void:
	call_deferred("_retarget")

func _on_interaction_zone_body_exited(_body: Node) -> void:
	call_deferred("_retarget")

func _on_interaction_zone_area_entered(_area: Area2D) -> void:
	call_deferred("_retarget")

func _on_interaction_zone_area_exited(_area: Area2D) -> void:
	call_deferred("_retarget")

## The target is always the nearest thing in reach. (Taking the one entered last picked the far
## garden plot when two plots were both in reach.)
func _retarget() -> void:
	var zone: Area2D = $InteractionZone
	var best: Node = null
	var best_distance := INF
	var candidates: Array = zone.get_overlapping_areas() + zone.get_overlapping_bodies()
	for node in candidates:
		if node == self or not node.has_method("interact"):
			continue
		var distance := global_position.distance_squared_to(node.global_position)
		if distance < best_distance:
			best = node
			best_distance = distance
	if best != _nearby_interactable:
		_set_target(best)

## One prompt at a time: while Circe is in reach of something, its own floating label is hidden
## and the prompt above her head says what E will do ("E  Talk to Hermes").
func _set_target(target: Node) -> void:
	if _nearby_interactable and is_instance_valid(_nearby_interactable) and _nearby_interactable.has_method("world_label"):
		var old_label: Label = _nearby_interactable.world_label()
		if old_label:
			old_label.show()
	_nearby_interactable = target
	if target == null:
		interaction_label.hide()
		return
	refresh_prompt()
	if target.has_method("world_label"):
		var label: Label = target.world_label()
		if label:
			label.hide()
	# No prompt while a dialogue or the herb lesson has the controls.
	interaction_label.visible = is_processing_unhandled_input()

## Re-reads the prompt from the target, e.g. after a plot was planted or harvested.
func refresh_prompt() -> void:
	if _nearby_interactable == null or not is_instance_valid(_nearby_interactable):
		return
	var action := "Interact"
	if _nearby_interactable.has_method("prompt_text"):
		action = _nearby_interactable.prompt_text()
	_key = "A" if TouchControls.is_active(get_tree()) else "E"
	interaction_label.text = "%s  %s" % [_key, action]
	_place_key_cap()

## The prompt sits on a dark label, so it reads over pale stone and over people, and its key letter
## on a key cap, so it reads as a button to press.
var _pill: Panel
var _key_cap: Panel
## "E" on a keyboard, "A" when the on-screen buttons are in use.
var _key: String = "E"
var _prompt_width: float = 0.0
var _prompt_below: bool = false

func _setup_key_cap() -> void:
	_pill = _prompt_panel(Color(0.11, 0.08, 0.06, 0.92), 10)
	_key_cap = _prompt_panel(Color(0.3, 0.21, 0.12), 6)

func _prompt_panel(color: Color, radius: int) -> Panel:
	var box := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = Color(0.85, 0.72, 0.45)
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	box.add_theme_stylebox_override("panel", style)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.show_behind_parent = true
	interaction_label.add_child(box)
	return box

func _place_key_cap() -> void:
	if _key_cap == null:
		return
	var font: Font = interaction_label.label_settings.font if interaction_label.label_settings.font else interaction_label.get_theme_font("font")
	var size: int = interaction_label.label_settings.font_size
	var text_w := font.get_string_size(interaction_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var key_w := font.get_string_size(_key, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var line_h := font.get_height(size)
	# The label is exactly as wide as its text, so nothing drifts when the text is long.
	interaction_label.size = Vector2(text_w, line_h)
	_pill.position = Vector2(-20.0, -6.0)
	_pill.size = Vector2(text_w + 40.0, line_h + 12.0)
	_key_cap.position = Vector2(-10.0, 0.0)
	_key_cap.size = Vector2(key_w + 20.0, line_h)
	_prompt_width = text_w / 2.0
	# Above Circe, or below her when the thing she faces is up there (it would cover Hermes' face).
	_prompt_below = _nearby_interactable is Node2D and (_nearby_interactable as Node2D).global_position.y < global_position.y - 12.0
	_place_prompt()

## Keeps the whole prompt on screen when Circe stands near the island's edge.
func _place_prompt() -> void:
	var half := _prompt_width / 2.0 + 14.0
	var x := clampf(global_position.x, half, SCREEN_WIDTH - half) - global_position.x
	var y := 30.0 if _prompt_below else -34.0 - interaction_label.size.y / 2.0
	interaction_label.position = Vector2(roundf(x - _prompt_width / 2.0), y)

# ---------------------------------------------------------------- acting (pig_pen.gd)

## Walks to a nearby mark by herself while her controls are off.
func walk_to(spot: Vector2) -> Signal:
	var way := spot - global_position
	_update_animation(way, way.length() > 2.0)
	var stroll := create_tween()
	stroll.tween_property(self, "global_position", spot, maxf(0.05, way.length() / speed))
	return stroll.finished

## Holds one frame of an action, e.g. the hand-down frame of a pat. She is drawn in front of the fence.
func act(action: String, facing: String, frame: int) -> void:
	_facing = facing
	z_index = 2
	sprite.play("%s_%s" % [action, facing])
	sprite.pause()
	sprite.frame = frame

func stop_acting() -> void:
	z_index = 0
	_update_animation(Vector2.ZERO, false)

func _setup_animations() -> void:
	var frames := SpriteFrames.new()
	SpriteSheet.add_animations(frames, "idle", TextureLoaderUtil.load_texture(CIRCE_IDLE_PATH), SpriteSheet.FOUR_WAY_ROWS, 4.0)
	SpriteSheet.add_animations(frames, "walk", TextureLoaderUtil.load_texture(CIRCE_WALK_PATH), SpriteSheet.FOUR_WAY_ROWS, 6.0)
	SpriteSheet.add_animations(frames, "pet", TextureLoaderUtil.load_texture(CIRCE_PET_PATH), SpriteSheet.SIDE_ROWS, 1.0)
	SpriteSheet.add_animations(frames, "toss", TextureLoaderUtil.load_texture(CIRCE_TOSS_PATH), SpriteSheet.SIDE_ROWS, 1.0)
	sprite.sprite_frames = frames
	_update_animation(Vector2.ZERO, false)

func _update_animation(input_dir: Vector2, moving: bool) -> void:
	if moving:
		_facing = SpriteSheet.facing_from(input_dir)
	var animation_name := "%s_%s" % ["walk" if moving else "idle", _facing]
	if sprite.sprite_frames.has_animation(animation_name) and sprite.animation != animation_name:
		sprite.play(animation_name)
