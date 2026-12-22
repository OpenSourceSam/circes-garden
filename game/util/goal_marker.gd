extends Node2D
## A bouncing gold arrow over the next goal, so nobody has to read the goal box to find it. When the
## goal is above or below the screen, the arrow waits at that edge and points the way. It hides while
## Circe is beside the goal (the prompt says the rest) and while a dialogue or the lesson is open.

const EDGE := Color(0.13, 0.08, 0.05)
const GOLD := Color(0.98, 0.8, 0.36)
const LIGHT := Color(1.0, 0.95, 0.72)
const NEAR := 46.0
## Everything below this line on the map is Scylla's side.
const COVE_TOP := 1800.0
## Screen-edge limits in screen pixels: under the goal box, above the bottom, between the touch controls.
const TOP := 300.0
const BOTTOM := 70.0
const SIDE := 390.0

var _time := 0.0

func _ready() -> void:
	name = "GoalMarker"
	z_index = 45
	hide()

func _process(delta: float) -> void:
	_time += delta
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null or not player.is_physics_processing():
		hide()
		return
	var goal := _goal(player.global_position)
	if goal == Vector2.INF or player.global_position.distance_to(goal) < NEAR:
		hide()
		return
	show()
	var to_screen := get_viewport().get_canvas_transform()
	var screen := get_viewport().get_visible_rect().size
	var bounce := roundf(absf(sin(_time * 4.0)) * 6.0)
	var at := to_screen * (goal + Vector2(0, -44))
	rotation = 0.0
	if at.y < TOP and (to_screen * goal).y < TOP:
		at = Vector2(clampf(at.x, SIDE, screen.x - SIDE), TOP)
		rotation = PI
		bounce = -bounce
	elif at.y > screen.y - BOTTOM:
		at = Vector2(clampf(at.x, SIDE, screen.x - SIDE), screen.y - BOTTOM)
	global_position = (to_screen.affine_inverse() * at).round() + Vector2(0, -bounce)

## Where the current quest needs Circe to go, or INF when there is nowhere special.
func _goal(from: Vector2) -> Vector2:
	var at_cove := from.y > COVE_TOP
	if GameState.get_flag("quest_5_active"):
		return _place("BoatScylla", Vector2(0, -20)) if at_cove else _place("Hermes")
	if GameState.get_flag("quest_4_active"):
		return _place("Scylla", Vector2(0, 80)) if at_cove else _place("BoatAiaia", Vector2(0, -20))
	if GameState.get_flag("quest_3_active"):
		return _place("CraftingTable")
	if GameState.get_flag("quest_2_active"):
		var step: String = GameState.farm_step()[0]
		return _place("SleepSpot") if step == "sleep" else _nearest_plot(from, step == "harvest")
	if GameState.get_flag("quest_1_active"):
		return _place("Hermes")
	return Vector2.INF

func _place(node_name: String, offset: Vector2 = Vector2.ZERO) -> Vector2:
	var node := get_parent().get_node_or_null(node_name) as Node2D
	return node.global_position + offset if node else Vector2.INF

## The nearest bare plot, or the nearest one in flower.
func _nearest_plot(from: Vector2, ready_to_pick: bool) -> Vector2:
	var best := Vector2.INF
	for node_name in ["FarmPlot1", "FarmPlot2", "FarmPlot3"]:
		var plot := get_parent().get_node_or_null(node_name)
		if plot == null:
			continue
		var data = GameState.farm_plots.get(plot.plot_id)
		var wanted: bool = data != null and data.get("ready", false) if ready_to_pick else data == null
		if wanted and (best == Vector2.INF or from.distance_to(plot.global_position) < from.distance_to(best)):
			best = plot.global_position
	return best

func _draw() -> void:
	# Tip at the origin; stacked rows of whole pixels, to match the art.
	for row in range(-1, 13):
		var half := mini(row + 1, 11)
		draw_rect(Rect2(-half - 1, -row - 1, half * 2 + 2, 1), EDGE)
	draw_rect(Rect2(-5, -22, 10, 10), EDGE)
	for row in range(1, 11):
		draw_rect(Rect2(-row + 1, -row - 1, row * 2 - 2, 1), GOLD)
	draw_rect(Rect2(-4, -21, 8, 10), GOLD)
	draw_rect(Rect2(-4, -21, 2, 10), LIGHT)
	draw_rect(Rect2(-8, -11, 5, 1), LIGHT)
