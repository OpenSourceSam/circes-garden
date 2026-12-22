extends RefCounted
## The stirring rule: only a brisk, steady pace fills the pot; slow stirring never does at first;
## stopping loses it; and the goal eases for anyone who has been at it a while.

const Vigor := preload("res://game/util/vigor.gd")

func run(_game_state: Node) -> bool:
	var fast := _stir(2.4, 5.0)
	if fast.level() < 1.0:
		push_error("2.4 turns a second for 5 s should finish the brew, got %.2f" % fast.level())
		return false
	var slow := _stir(1.0, 10.0)
	if slow.level() > 0.65:
		push_error("1 turn a second should stay well short, got %.2f" % slow.level())
		return false
	for i in 60:
		fast.tick(0.1)
	if fast.level() != 0.0:
		push_error("Six seconds without stirring should empty the meter, got %.2f" % fast.level())
		return false
	if _stir(1.0, 45.0).level() < 1.0:
		push_error("The goal should ease until a gentle stir is enough")
		return false
	print("  └─ Vigor: fast fills, slow falls short, stopping drains, goal eases")
	return true

func _stir(turns_per_second: float, seconds: float) -> RefCounted:
	var v := Vigor.new()
	for i in int(seconds * 20.0):
		v.tick(0.05)
		v.add(turns_per_second * 0.05)
	return v
