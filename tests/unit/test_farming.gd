extends RefCounted
## Unit tests for GameState farming: planting, growth over days and harvesting.

var gs: Node
var _observed_day_signal: int = -1

func run(game_state: Node) -> bool:
	gs = game_state
	var all_passed := true

	all_passed = _test_plant_crop() and all_passed
	all_passed = _test_crop_growth() and all_passed
	all_passed = _test_harvest_crop() and all_passed
	all_passed = _test_day_advanced_signal() and all_passed
	all_passed = _test_farm_step() and all_passed

	return all_passed

func _test_plant_crop() -> bool:
	gs.farm_plots.clear()
	gs.current_day = 1

	var plot_pos := Vector2i(0, 0)
	gs.plant_crop(plot_pos, "moly")

	if not gs.farm_plots.has(plot_pos):
		push_error("plant_crop: Plot should exist")
		return false

	var plot = gs.farm_plots[plot_pos]
	if plot["crop_id"] != "moly":
		push_error("plant_crop: Wrong crop_id")
		return false

	if plot["planted_day"] != 1:
		push_error("plant_crop: Wrong planted_day")
		return false

	if plot["stage"] != 0:
		push_error("plant_crop: Should start at stage 0")
		return false

	if plot["ready"] != false:
		push_error("plant_crop: Should not be ready immediately")
		return false

	return true

func _test_crop_growth() -> bool:
	gs.farm_plots.clear()
	gs.current_day = 1
	gs.inventory.clear()

	var plot_pos := Vector2i(1, 1)
	gs.plant_crop(plot_pos, "moly")

	# Day 2
	gs.advance_day()
	var plot = gs.farm_plots[plot_pos]
	if plot["stage"] != 1:
		push_error("crop_growth: Day 2 should be stage 1, got %d" % plot["stage"])
		return false

	# Day 3
	gs.advance_day()
	plot = gs.farm_plots[plot_pos]
	if plot["stage"] != 2:
		push_error("crop_growth: Day 3 should be stage 2, got %d" % plot["stage"])
		return false

	# Day 4 (moly takes 3 days)
	gs.advance_day()
	plot = gs.farm_plots[plot_pos]
	if plot["stage"] != 3:
		push_error("crop_growth: Day 4 should be stage 3, got %d" % plot["stage"])
		return false

	if not plot["ready"]:
		push_error("crop_growth: Should be ready after 3 days")
		return false

	return true

func _test_harvest_crop() -> bool:
	gs.farm_plots.clear()
	gs.inventory.clear()
	gs.current_day = 1

	var plot_pos := Vector2i(2, 2)
	gs.plant_crop(plot_pos, "moly")

	# Try harvest before ready - should do nothing
	gs.harvest_crop(plot_pos)
	if not gs.farm_plots.has(plot_pos):
		push_error("harvest_crop: Should not harvest unready crop")
		return false

	# Advance to ready
	gs.advance_day()  # day 2
	gs.advance_day()  # day 3
	gs.advance_day()  # day 4 - ready

	# Now harvest
	gs.harvest_crop(plot_pos)

	if gs.farm_plots.has(plot_pos):
		push_error("harvest_crop: Plot should be removed after harvest")
		return false

	if gs.get_item_count("moly") != 1:
		push_error("harvest_crop: Should have 1 moly in inventory")
		return false

	return true

func _test_day_advanced_signal() -> bool:
	gs.current_day = 1
	_observed_day_signal = -1
	gs.day_advanced.connect(_on_day_advanced, CONNECT_ONE_SHOT)

	gs.advance_day()

	if _observed_day_signal != 2:
		push_error("day_advanced: Expected emitted day 2, got %d" % _observed_day_signal)
		return false

	return true

func _on_day_advanced(new_day: int) -> void:
	_observed_day_signal = new_day

## The goal box follows quest 2 step by step: plant, sleep, harvest, each with its count.
func _test_farm_step() -> bool:
	gs.new_game()
	gs.complete_herb_lesson()
	var got: Array = [gs.farm_step()]
	for i in 3:
		gs.plant_seed(Vector2i(i, 0))
		got.append(gs.farm_step())
	for i in 3:
		gs.advance_day()
		got.append(gs.farm_step())
	gs.harvest_crop(Vector2i(0, 0))
	got.append(gs.farm_step())
	var want := [["plant", 0], ["plant", 1], ["plant", 2], ["sleep", 3], ["sleep", 2], ["sleep", 1], ["harvest", 0], ["harvest", 1]]
	if got != want:
		push_error("farm_step gave %s, expected %s" % [got, want])
		return false
	if gs.nights_left(Vector2i(0, 0)) != -1 or gs.nights_left(Vector2i(1, 0)) != 0:
		push_error("nights_left should be -1 for a bare plot and 0 for a ready one")
		return false
	print("  └─ Goal steps: plant, sleep, harvest with counts")
	return true
