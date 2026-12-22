extends RefCounted
## How hard Circe is stirring: turns of the spoon in the last five seconds against a goal. Slowing
## down loses ground, because old turns drop out of the window. After a while the goal eases, so
## nobody is stuck. Pure sums, no scene: tested in tests/unit/test_vigor.gd.

const WINDOW := 5.0
const GOAL := 9.0
const EASY_GOAL := 4.5
const EASE_AFTER := 18.0
const EASE_PER_SECOND := 0.2

var _turns: Array = []     # [time, turns]
var _now := 0.0

func tick(delta: float) -> void:
	_now += delta
	while not _turns.is_empty() and _turns[0][0] < _now - WINDOW:
		_turns.pop_front()

func add(turns: float) -> void:
	_turns.append([_now, turns])

func turns_in_window() -> float:
	var total := 0.0
	for t in _turns:
		total += t[1]
	return total

func goal() -> float:
	return maxf(EASY_GOAL, GOAL - maxf(0.0, _now - EASE_AFTER) * EASE_PER_SECOND)

## 0 for a still pot, 1 when the brew is ready.
func level() -> float:
	return clampf(turns_in_window() / goal(), 0.0, 1.0)
