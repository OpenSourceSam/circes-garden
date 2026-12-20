extends RefCounted
## The on-screen controls' pure parts: which actions a finger on the d-pad holds, where the buttons
## sit on the 1080x1240 screen, and which mode the overlay picks. The finger-to-action path itself is
## checked end to end in the browser playtest.

const TouchControls := preload("res://game/ui/touch_controls.gd")

func run(_game_state: Node) -> bool:
	return _dpad() and _layout() and _modes()

func _dpad() -> bool:
	var cases := [
		[Vector2(5, 5), []],
		[Vector2(100, 0), ["ui_right"]],
		[Vector2(100, -30), ["ui_right"]],
		[Vector2(-100, 0), ["ui_left"]],
		[Vector2(0, -100), ["ui_up"]],
		[Vector2(0, 100), ["ui_down"]],
		[Vector2(-80, -80), ["ui_left", "ui_up"]],
		[Vector2(80, 80), ["ui_right", "ui_down"]],
		[Vector2(80, -80), ["ui_right", "ui_up"]],
		[Vector2(-80, 80), ["ui_left", "ui_down"]],
	]
	for case in cases:
		var got: Array = TouchControls.dpad_actions(case[0])
		got.sort()
		var want: Array = case[1].duplicate()
		want.sort()
		if got != want:
			push_error("d-pad at %s gave %s, expected %s" % [case[0], got, want])
			return false
	print("  └─ D-pad: dead zone and eight directions")
	return true

func _layout() -> bool:
	var screen := Vector2(1080, 1240)
	var spots := TouchControls.layout(screen)
	var dpad: Vector2 = spots["dpad"]
	var a: Vector2 = spots["a"]
	var view := Rect2(Vector2.ZERO, screen)
	var dpad_box := Rect2(dpad - Vector2.ONE * TouchControls.DPAD_RADIUS, Vector2.ONE * TouchControls.DPAD_RADIUS * 2.0)
	var a_box := Rect2(a - Vector2.ONE * TouchControls.A_RADIUS, Vector2.ONE * TouchControls.A_RADIUS * 2.0)
	if not view.encloses(dpad_box) or not view.encloses(a_box) or not view.encloses(spots["skip"]):
		push_error("A control is off screen: %s" % spots)
		return false
	if dpad_box.intersects(a_box):
		push_error("D-pad and A button overlap")
		return false
	if dpad.x > screen.x / 2.0 or a.x < screen.x / 2.0:
		push_error("D-pad should be on the left, A on the right")
		return false
	print("  └─ Layout: d-pad left, A right, both on screen")
	return true

func _modes() -> bool:
	var M = TouchControls.Mode
	var cases := [
		[false, false, true, M.HIDDEN],   # no touch seen: nothing
		[true, true, true, M.HIDDEN],     # title screen / herb lesson
		[true, false, true, M.FULL],      # walking
		[true, false, false, M.TAP],      # dialogue, prologue, credits
	]
	for case in cases:
		var got = TouchControls.mode_for(case[0], case[1], case[2])
		if got != case[3]:
			push_error("mode_for%s gave %s, expected %s" % [case.slice(0, 3), got, case[3]])
			return false
	print("  └─ Modes: hidden, tap and full chosen correctly")
	return true
