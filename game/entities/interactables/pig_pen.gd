extends Area2D
## Two things to do at the pigs' fence: pet one, or toss them apples from the basket. world.gd places
## one of each (`kind`). Circe steps to her mark, the pigs come to her, and everyone has their hands,
## hooves and heads where they belong. Just for joy: nothing here touches a quest.

const TextureLoaderUtil := preload("res://game/util/texture_loader.gd")
const R := "res://assets/image_pipeline/generated/raw/sprites/"
## Where Circe stands, and where a pig's snout can reach the fence beside her.
const PET_SPOT := Vector2(349, 806)
const PET_PIG := Vector2(391, 813)          # its head comes under her hand, over the rail
const ROOM: Array[Vector2] = [Vector2(452, 788), Vector2(462, 822)]   # where the other two wait
const TOSS_SPOT := Vector2(348, 780)
## [where an apple lands, where its pig eats, which way that pig faces].
const APPLES := [
	[Vector2(425, 795), Vector2(398, 780), "right"],
	[Vector2(436, 799), Vector2(463, 783), "left"],
	[Vector2(410, 834), Vector2(437, 818), "left"],
]

var kind := "pet"
var _busy := false

func _ready() -> void:
	collision_mask = 0
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(26, 30)
	shape.shape = box
	add_child(shape)
	if kind == "feed":
		var sprite := Sprite2D.new()
		sprite.texture = TextureLoaderUtil.load_texture(R + "entities/apple_basket.png")
		sprite.offset = Vector2(0, -12)
		add_child(sprite)
		preload("res://game/util/ground_shadow.gd").attach(self, Vector2(0, 0), Vector2(14, 4))

func prompt_text() -> String:
	return "Pet a pig" if kind == "pet" else "Feed the pigs"

func interact() -> void:
	if _busy:
		return
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var pigs := get_tree().get_nodes_in_group("pigs")
	if player == null or pigs.size() < 3:
		return
	_busy = true
	player.set_controls_enabled(false)
	if kind == "pet":
		await _pet(player, pigs)
	else:
		await _feed(player, pigs)
	player.stop_acting()
	player.set_controls_enabled(true)
	_busy = false

func _pet(player: Node2D, pigs: Array) -> void:
	pigs.sort_custom(func(a, b): return a.global_position.distance_to(PET_PIG) < b.global_position.distance_to(PET_PIG))
	var pig: Node2D = pigs[0]
	pig.go_to(PET_PIG, "left")
	for i in 2:
		pigs[i + 1].go_to(ROOM[i], "left")
	await player.walk_to(PET_SPOT)
	player.act("pet", "right", 0)
	while not pig.arrived():
		await get_tree().process_frame
	pig.z_index = 1
	pig.enjoy(0)
	AudioController.play_sfx("ui_confirm", 0.8)
	print("[Pigs] petting")
	# Five slow pats; the pig leans up into each one.
	for pat in 5:
		player.act("pet", "right", 3)
		pig.enjoy(0)
		await _wait(0.2)
		player.act("pet", "right", 2)
		pig.enjoy(1)
		await _wait(0.24)
		if pat % 2 == 0:
			_heart(pig.global_position + Vector2(-16 + pat * 3, -26))
	player.act("pet", "right", 0)
	# It settles down on its belly, quite content.
	pig.enjoy(2)
	await _wait(0.16)
	pig.enjoy(3)
	AudioController.play_sfx("catch", 1.1)
	for i in 3:
		_heart(pig.global_position + Vector2(-18 + i * 13, -20))
		await _wait(0.25)
	await _wait(0.7)
	pig.z_index = 0
	pig.release(2.5)
	for i in 2:
		pigs[i + 1].release(0.5)

func _feed(player: Node2D, pigs: Array) -> void:
	await player.walk_to(TOSS_SPOT)
	print("[Pigs] feeding")
	# The nearest pig takes the nearest place, so nobody crosses over.
	pigs.sort_custom(func(a, b): return a.global_position.x < b.global_position.x)
	var order: Array = [pigs[0], pigs[2], pigs[1]]
	var apples: Array = []
	for i in 3:
		player.act("toss", "right", 0)
		await _wait(0.14)
		player.act("toss", "right", 1)
		await _wait(0.1)
		player.act("toss", "right", 2)
		apples.append(_throw(player.global_position + Vector2(22, -14), APPLES[i][0]))
		AudioController.play_sfx("brew_swish", 1.3)
		order[i].go_to(APPLES[i][1], APPLES[i][2], true)
		await _wait(0.12)
		player.act("toss", "right", 3)
		await _wait(0.16)
	player.stop_acting()
	for i in 3:
		while not order[i].arrived():
			await get_tree().process_frame
		order[i].munch()
	for bite in 5:
		AudioController.play_sfx("brew_pop", 0.7 + 0.1 * (bite % 3))
		for i in 3:
			_crumbs(APPLES[i][0])
			apples[i].scale = Vector2.ONE * (1.0 - 0.17 * (bite + 1))
		await _wait(0.3)
	for apple in apples:
		apple.queue_free()
	AudioController.play_sfx("catch")
	for i in 3:
		order[i].enjoy(0)
		order[i].hop()
		_heart(order[i].global_position + Vector2(-14 if APPLES[i][2] == "left" else 14, -26))
		await _wait(0.18)
	await _wait(0.8)
	for pig in order:
		pig.release(1.5)

func _throw(from: Vector2, to: Vector2) -> Sprite2D:
	var apple := Sprite2D.new()
	apple.texture = TextureLoaderUtil.load_texture(R + "ui/apple.png")
	apple.z_index = 3
	get_parent().add_child(apple)
	apple.global_position = from
	var flight := create_tween()
	flight.tween_method(func(t: float):
		apple.global_position = (from.lerp(to, t) + Vector2(0, -46.0 * sin(PI * t))).round()
		apple.rotation = t * TAU, 0.0, 1.0, 0.5)
	flight.tween_method(func(t: float): apple.global_position = to + Vector2(0, -7.0 * sin(PI * t)).round(), 0.0, 1.0, 0.2)
	return apple

func _heart(at: Vector2) -> void:
	var heart := Sprite2D.new()
	heart.texture = TextureLoaderUtil.load_texture(R + "ui/heart.png")
	heart.z_index = 8
	heart.scale = Vector2.ZERO
	get_parent().add_child(heart)
	heart.global_position = at
	var rise := heart.create_tween().set_parallel()
	rise.tween_property(heart, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	rise.tween_property(heart, "global_position", at + Vector2(randf_range(-5, 5), -26), 1.2).set_ease(Tween.EASE_OUT)
	rise.tween_property(heart, "modulate:a", 0.0, 0.4).set_delay(0.8)
	rise.chain().tween_callback(heart.queue_free)

func _crumbs(at: Vector2) -> void:
	var burst := CPUParticles2D.new()
	burst.one_shot = true
	burst.explosiveness = 1.0
	burst.amount = 5
	burst.lifetime = 0.35
	burst.direction = Vector2(0, -1)
	burst.spread = 60.0
	burst.gravity = Vector2(0, 220)
	burst.initial_velocity_min = 30.0
	burst.initial_velocity_max = 60.0
	burst.scale_amount_min = 1.0
	burst.scale_amount_max = 2.0
	burst.color = Color(1.0, 0.94, 0.78)
	burst.z_index = 4
	get_parent().add_child(burst)
	burst.global_position = at
	burst.emitting = true
	get_tree().create_timer(0.8).timeout.connect(burst.queue_free)

func _wait(seconds: float) -> Signal:
	return get_tree().create_timer(seconds).timeout
