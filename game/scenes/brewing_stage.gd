extends Node2D
## What the brewing scene looks like: table, pot, whirling brew, flowers, spoon, glow and sparks, then
## the finale. brewing.gd decides what happens; this only draws it. Art is at half size, shown at 2x.

const TextureLoaderUtil := preload("res://game/util/texture_loader.gd")
const UI := "res://assets/image_pipeline/generated/raw/sprites/ui/"
const RAISE := "res://assets/image_pipeline/generated/raw/sprites/characters/circe/circe_raise.png"
const POT := Vector2(540, 560)              # the middle of the brew, in screen pixels
const HOMES: Array[Vector2] = [Vector2(210, 250), Vector2(540, 200), Vector2(870, 250)]
const LIQUID := Vector2(264, 70)
const RIM := Vector2(250, 62)               # how far the spoon's tip circles
const COLD := Color(0.47, 0.58, 0.32)
const WARM := Color(0.25, 0.7, 0.72)
const BRIGHT := Color(0.62, 0.95, 1.0)
const GOLD := Color(1.0, 0.89, 0.56)
const HERO := Vector2(540, 690)

var vigor := 0.0

var _tex := {}
var _flowers: Array = []                    # {pos, home, state, t}
var _spoon := false
var _angle := -PI / 2.0
var _target := -PI / 2.0
var _whirl := 0.0
var _time := 0.0
var _splash := 0.0
var _sparks: Array = []
var _spawn := 0.0
var _finale := -1.0
var _light: Node2D                          # additive layer for everything that glows
var _glow: Texture2D
var _hero: Node2D                           # Circe and the potion, in front of the light

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for key in ["brew_table", "brew_pot", "brew_liquid", "brew_spoon", "herb_moly", "icon_calming_draught"]:
		_tex[key] = TextureLoaderUtil.load_texture(UI + key + ".png")
	_tex["raise"] = TextureLoaderUtil.load_texture(RAISE)
	for home in HOMES:
		_flowers.append({"pos": home, "home": home, "state": "waiting", "t": 0.0})
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.38), Color(1, 1, 1, 0)])
	var glow := GradientTexture2D.new()
	glow.gradient = gradient
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(1.0, 0.5)
	glow.width = 256
	glow.height = 256
	_glow = glow
	_light = Node2D.new()
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_light.material = additive
	_light.draw.connect(_draw_light)
	add_child(_light)
	_hero = Node2D.new()
	_hero.draw.connect(_draw_hero)
	add_child(_hero)

# ---------------------------------------------------------------- what brewing.gd asks for

func pot_centre() -> Vector2:
	return POT

func over_pot(at: Vector2) -> bool:
	return absf(at.x - POT.x) < 310.0 and at.y > POT.y - 130.0 and at.y < POT.y + 330.0

func flower_at(at: Vector2) -> int:
	for i in _flowers.size():
		if _flowers[i].state == "waiting" and at.distance_to(_flowers[i].pos) < 120.0:
			return i
	return -1

func next_flower() -> int:
	for i in _flowers.size():
		if _flowers[i].state == "waiting":
			return i
	return -1

func flower_moved(i: int) -> float:
	return _flowers[i].pos.distance_to(_flowers[i].home)

func drag_flower(i: int, at: Vector2) -> void:
	_flowers[i].pos = at

func return_flower(i: int) -> void:
	create_tween().tween_method(func(p: Vector2): _flowers[i].pos = p, _flowers[i].pos, _flowers[i].home, 0.25)

func drop_flower(i: int) -> void:
	_flowers[i].state = "falling"
	_flowers[i]["from"] = _flowers[i].pos
	_flowers[i].t = 0.0

func show_spoon() -> void:
	_spoon = true

func point_spoon(angle: float) -> void:
	_whirl += absf(wrapf(angle - _angle, -PI, PI))
	_angle = angle
	_target = angle

func push_spoon(angle: float) -> void:
	_target = angle

func play_finale() -> void:
	_finale = 0.0
	_sparks.clear()

# ---------------------------------------------------------------- motion

func _process(delta: float) -> void:
	_time += delta
	if _finale >= 0.0:
		_finale += delta
	for f in _flowers:
		if f.state == "falling":
			f.t += delta * 2.2
			f.pos = f.from.lerp(POT, minf(f.t, 1.0)) + Vector2(0, -110.0 * sin(PI * minf(f.t, 1.0)))
			if f.t >= 1.0:
				f.state = "gone"
				_splash = 1.0
				for i in 14:
					_spark(POT + Vector2(randf_range(-90, 90), 0), Vector2(randf_range(-160, 160), randf_range(-420, -180)), Color(0.8, 0.95, 0.7))
	_splash = maxf(0.0, _splash - delta * 2.0)
	var step := wrapf(_target - _angle, -PI, PI) * minf(1.0, delta * 16.0)
	_angle += step
	_whirl += absf(step) + delta * (0.5 + 2.0 * vigor)
	# Sparks rise faster and thicker with vigor.
	_spawn += delta * (vigor * vigor * 70.0) if _finale < 0.0 else 0.0
	while _spawn > 1.0:
		_spawn -= 1.0
		var at := POT + Vector2(randf_range(-220, 220), randf_range(-40, 40))
		_spark(at, Vector2(randf_range(-40, 40), randf_range(-420, -140) * (0.5 + vigor)), BRIGHT if randf() < 0.7 else GOLD)
	for s in _sparks:
		s.pos += s.vel * delta
		s.vel *= 1.0 - delta * 0.9
		s.life -= delta
	_sparks = _sparks.filter(func(s): return s.life > 0.0)
	# The table trembles near the top.
	var tremble := maxf(0.0, vigor - 0.7) * 16.0 if _finale < 0.0 else 0.0
	position = Vector2(randf_range(-tremble, tremble), randf_range(-tremble, tremble)).round()
	queue_redraw()
	_light.queue_redraw()
	_hero.queue_redraw()

func _spark(at: Vector2, vel: Vector2, color: Color) -> void:
	_sparks.append({"pos": at, "vel": vel, "life": randf_range(0.5, 1.3), "color": color, "size": randi_range(1, 3) * 4})

# ---------------------------------------------------------------- drawing

func _tint() -> Color:
	return COLD.lerp(WARM, minf(1.0, vigor * 2.0)).lerp(BRIGHT, maxf(0.0, vigor * 2.0 - 1.0))

func _draw() -> void:
	var fade := 1.0 if _finale < 0.0 else 1.0 - clampf((_finale - 0.9) / 0.6, 0.0, 1.0)
	if _finale >= 0.0:
		# The garden shows again behind, in the dark.
		draw_rect(Rect2(-40, -40, 1160, 1320), Color(0.03, 0.02, 0.07, 0.78))
	if fade > 0.0:
		var c := Color(1, 1, 1, fade)
		draw_texture_rect(_tex["brew_table"], Rect2(-20, -20, 1120, 1286), false, c)
		_draw_pot(c)
		for i in _flowers.size():
			var f: Dictionary = _flowers[i]
			if f.state != "gone":
				var bob := sin(_time * 2.4 + i) * 6.0 if f.state == "waiting" else 0.0
				var size := Vector2(256, 256) * (1.0 if f.state == "waiting" else 1.0 - 0.5 * minf(f.t, 1.0))
				draw_texture_rect(_tex["herb_moly"], Rect2(f.pos - size / 2.0 + Vector2(0, bob), size), false, c)

func _draw_pot(c: Color) -> void:
	var frame := int(_whirl / TAU * 8.0) % 8
	var size := LIQUID * 2.0
	draw_texture_rect_region(_tex["brew_liquid"], Rect2(POT - size / 2.0, size), Rect2(0, frame * LIQUID.y, LIQUID.x, LIQUID.y), _tint() * c)
	if _splash > 0.0:
		draw_arc(POT, 40.0 + 160.0 * (1.0 - _splash), 0, TAU, 40, Color(1, 1, 1, _splash * 0.6), 5.0)
	if _spoon:
		var tip := POT + Vector2(cos(_angle), sin(_angle)) * RIM * 0.72
		draw_set_transform(tip, cos(_angle) * 0.42)
		draw_texture_rect(_tex["brew_spoon"], Rect2(-24, -276, 48, 300), false, c)
		draw_set_transform(Vector2.ZERO)
		# The brew closes over the bowl of the spoon.
		var ripple := _tint() * c
		draw_set_transform(tip + Vector2(0, 8), 0.0, Vector2(1.0, 0.36))
		draw_circle(Vector2.ZERO, 40.0, ripple.darkened(0.12))
		draw_arc(Vector2.ZERO, 40.0, 0, TAU, 32, ripple.lightened(0.4), 5.0)
		draw_set_transform(Vector2.ZERO)
	draw_texture_rect(_tex["brew_pot"], Rect2(POT - Vector2(300, 96), Vector2(600, 440)), false, c)

func _draw_hero() -> void:
	if _finale <= 1.3:
		return
	var t := _finale - 1.3
	var frame := clampi(int(t * 7.0), 0, 4)
	var alpha := clampf(t * 4.0, 0.0, 1.0)
	var size := Vector2(384, 384)
	_hero.draw_texture_rect_region(_tex["raise"], Rect2(HERO - size / 2.0, size), Rect2(frame * 64, 0, 64, 64), Color(1, 1, 1, alpha))
	var potion := Vector2(192, 192) * ease(clampf((t - 0.35) * 2.2, 0.0, 1.0), 0.3)
	if potion.x > 1.0:
		_hero.draw_texture_rect(_tex["icon_calming_draught"], Rect2(_potion_at() - potion / 2.0, potion), false)

func _potion_at() -> Vector2:
	var t := clampf((_finale - 1.65) * 1.4, 0.0, 1.0)
	return HERO + Vector2(0, -190.0 - 90.0 * ease(t, 0.4) + sin(_time * 2.2) * 7.0)

func _blob(at: Vector2, radius: float, color: Color) -> void:
	_light.draw_texture_rect(_glow, Rect2(at - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, color)

func _draw_light() -> void:
	for s in _sparks:
		var c: Color = s.color
		c.a = clampf(s.life * 2.0, 0.0, 1.0)
		var p: Vector2 = s.pos.snapped(Vector2(4, 4))
		_light.draw_rect(Rect2(p - Vector2(s.size, s.size) / 2.0, Vector2(s.size, s.size)), c)
	if _finale < 0.0:
		# Glow grows from nothing to a blaze: this is the meter you feel without reading the bar.
		var pulse := 1.0 + 0.06 * sin(_time * (4.0 + 10.0 * vigor))
		var g := _tint()
		_blob(POT, (240.0 + 420.0 * vigor) * pulse, Color(g.r, g.g, g.b, 0.05 + 0.75 * vigor * vigor))
		_blob(POT + Vector2(0, -20), (120.0 + 200.0 * vigor) * pulse, Color(1, 1, 0.9, 0.7 * vigor * vigor * vigor))
		return
	var t := _finale
	if t < 1.6:
		# Three arms of light wind up out of the pot into one point.
		var grow := clampf(t / 0.5, 0.0, 1.0)
		var close := clampf((t - 0.7) / 0.8, 0.0, 1.0)
		var centre := POT.lerp(HERO + Vector2(0, -250), ease(clampf(t / 1.4, 0.0, 1.0), 2.0))
		for arm in 3:
			var color: Color = [GOLD, BRIGHT, Color(0.84, 0.66, 1.0)][arm]
			for i in 34:
				var k := i / 34.0
				var a := arm * TAU / 3.0 + k * 4.6 + t * 6.5
				var r := 390.0 * k * grow * (1.0 - close)
				var p := (centre + Vector2(cos(a) * r, sin(a) * r * 0.62)).snapped(Vector2(4, 4))
				var size := 16.0 - 8.0 * k
				_light.draw_rect(Rect2(p - Vector2(size, size) / 2.0, Vector2(size, size)), Color(color, 0.95 - 0.7 * k))
		_blob(centre, 260.0 + 160.0 * close, Color(0.8, 0.95, 1.0, 0.55 + 0.4 * close))
	# One soft bloom, then turning rays behind the potion.
	var bloom := clampf(1.0 - absf(t - 1.6) / 0.5, 0.0, 1.0)
	if bloom > 0.0:
		_blob(HERO + Vector2(0, -250), 900.0, Color(1.0, 0.97, 0.88, 0.75 * bloom))
	if t > 1.5:
		var a := clampf((t - 1.5) * 1.5, 0.0, 1.0)
		var at := _potion_at()
		for i in 14:
			var angle := i * TAU / 14.0 + _time * 0.22
			var half := 0.1 if i % 2 == 0 else 0.055
			var far := 860.0 if i % 2 == 0 else 640.0
			var inner := Color(1.0, 0.9, 0.6, 0.34 * a) if i % 2 == 0 else Color(0.7, 0.93, 1.0, 0.34 * a)
			var clear := Color(inner, 0.0)
			_light.draw_polygon(PackedVector2Array([at, at + Vector2.from_angle(angle - half) * far, at + Vector2.from_angle(angle + half) * far]), PackedColorArray([inner, clear, clear]))
		_blob(at, 230.0 + 14.0 * sin(_time * 3.0), Color(0.7, 0.95, 1.0, 0.62 * a))
		for i in 16:
			var angle := i * 2.4
			var twinkle := maxf(0.0, sin(_time * 2.6 + i * 1.7))
			_star(at + Vector2.from_angle(angle) * (150.0 + (i * 53) % 260), 6.0 + 18.0 * twinkle, Color(1.0, 0.98, 0.86, twinkle * a))

func _star(at: Vector2, r: float, color: Color) -> void:
	at = at.snapped(Vector2(4, 4))
	_light.draw_rect(Rect2(at - Vector2(r, 2), Vector2(r * 2, 4)), color)
	_light.draw_rect(Rect2(at - Vector2(2, r), Vector2(4, r * 2)), color)
	_light.draw_rect(Rect2(at - Vector2(5, 5), Vector2(10, 10)), color)
