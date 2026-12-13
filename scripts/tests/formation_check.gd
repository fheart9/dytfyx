extends Node
## 前 2 后 3 阵型自检（无头）：
## A. 五人满编：1 战士 / 2 控场进前排，3 辅助 / 4 射手 / 5 法师进后排；
##    前排 y=1090、后排 y=1210，横向按 1/2/3 人铺开。
## B. 不足 5 人：行内居中，不把后排职业硬塞进前排。
## C. 前排优先级：怪物只在前排存活时只打前排；前排全倒后才转后排。
## 运行：Godot --headless --path <proj> res://scenes/tests/formation_check.tscn

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"

var _fails: int = 0

func _ready() -> void:
	await get_tree().process_frame
	await _test_five()
	await _test_three()
	await _test_one()
	await _test_front_priority()
	print("[form] fails=", _fails)
	get_tree().quit(0)

func _ok(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		print("[form] PASS ", label, " ", detail)
	else:
		_fails += 1
		print("[form] FAIL ", label, " ", detail)

func _make_battle(team: Array[String]) -> Node:
	GameState.debug_reset_to_default()
	GameState.team = team.duplicate()
	GameState.stage_progress = 1
	var battle: Node = load(BATTLE_SCENE).instantiate()
	add_child(battle)
	battle.set_process(false)
	battle.perf_silent = true
	battle.auto_replay = true
	battle.show_floats = false
	return battle

func _find(battle: Node, hero_id: String) -> Dictionary:
	for t in battle.turrets:
		if String(t["id"]) == hero_id:
			return t
	return {}

func _near(a: Vector2, b: Vector2, eps: float = 0.6) -> bool:
	return absf(a.x - b.x) <= eps and absf(a.y - b.y) <= eps

func _test_five() -> void:
	var team: Array[String] = ["zhurong", "hermes", "jiangziya", "loki", "bastet"]
	var battle := _make_battle(team)
	await get_tree().process_frame
	_ok(int(battle.turrets.size()) == 5, "五人满编建成五座炮台",
		"size=%d" % int(battle.turrets.size()))
	var want: Array = [
		["bastet", "warrior", "front", 1, Vector2(240, 1090)],
		["loki", "control", "front", 2, Vector2(480, 1090)],
		["jiangziya", "support", "back", 3, Vector2(120, 1210)],
		["hermes", "ranger", "back", 4, Vector2(360, 1210)],
		["zhurong", "mage", "back", 5, Vector2(600, 1210)],
	]
	for i in want.size():
		var t: Dictionary = battle.turrets[i]
		var e: Array = want[i]
		_ok(String(t["id"]) == String(e[0]), "第 %d 位英雄=%s" % [i + 1, String(e[0])],
			"actual=%s" % String(t["id"]))
		_ok(String(t["data"].get("class", "")) == String(e[1]), "第 %d 位职业=%s" % [i + 1, String(e[1])],
			"actual=%s" % String(t["data"].get("class", "")))
		_ok(String(t["row"]) == String(e[2]) and int(t["slot"]) == int(e[3]),
			"第 %d 位行=%s 槽=%d" % [i + 1, String(e[2]), int(e[3])],
			"actual=%s/%d" % [String(t["row"]), int(t["slot"])])
		_ok(_near(t["pos"], e[4]), "第 %d 位坐标=%s" % [i + 1, str(e[4])],
			"actual=%s" % str(t["pos"]))
	_ok(is_equal_approx(float(battle.turrets[2]["pos"].y), 1210.0), "后排整体下沉到 1210", str(battle.turrets[2]["pos"]))
	battle.queue_free()
	await get_tree().process_frame

func _test_three() -> void:
	var team: Array[String] = ["zhurong", "hermes", "bastet"]
	var battle := _make_battle(team)
	await get_tree().process_frame
	_ok(int(battle.turrets.size()) == 3, "三人建成三座炮台", "size=%d" % int(battle.turrets.size()))
	var b := _find(battle, "bastet")
	var h := _find(battle, "hermes")
	var z := _find(battle, "zhurong")
	_ok(not b.is_empty() and String(b["row"]) == "front" and _near(b["pos"], Vector2(360, 1090)),
		"唯一前排居中", "pos=%s" % str(b.get("pos", Vector2.ZERO)))
	_ok(not h.is_empty() and String(h["row"]) == "back" and _near(h["pos"], Vector2(240, 1210)),
		"后排射手左位", "pos=%s" % str(h.get("pos", Vector2.ZERO)))
	_ok(not z.is_empty() and String(z["row"]) == "back" and _near(z["pos"], Vector2(480, 1210)),
		"后排法师右位", "pos=%s" % str(z.get("pos", Vector2.ZERO)))
	battle.queue_free()
	await get_tree().process_frame

func _test_one() -> void:
	var team: Array[String] = ["hermes"]
	var battle := _make_battle(team)
	await get_tree().process_frame
	_ok(int(battle.turrets.size()) == 1, "单人建成一座炮台", "size=%d" % int(battle.turrets.size()))
	var h: Dictionary = battle.turrets[0]
	_ok(String(h["row"]) == "back" and _near(h["pos"], Vector2(360, 1210)),
		"无前排职业时单人站后排居中", "row=%s pos=%s" % [String(h["row"]), str(h["pos"])])
	battle.queue_free()
	await get_tree().process_frame

func _test_front_priority() -> void:
	var team: Array[String] = ["bastet", "loki", "jiangziya", "hermes", "zhurong"]
	var battle := _make_battle(team)
	await get_tree().process_frame
	var probe := Vector2(120, 1150)
	var tgt = battle._nearest_alive_turret(probe)
	_ok(tgt != null and String(tgt["id"]) == "bastet", "前排存活时优先打前排最近者",
		"target=%s" % (String(tgt["id"]) if tgt != null else "null"))
	if tgt == null:
		battle.queue_free()
		await get_tree().process_frame
		return
	# 后排辅助离探针更近，但前排还在，不能越过前排。
	var back_near := _find(battle, "jiangziya")
	_ok(not back_near.is_empty() and float(back_near["pos"].distance_to(probe)) < float(tgt["pos"].distance_to(probe)),
		"探针确实离后排辅助更近（验证不是纯距离选目标）",
		"back=%.1f front=%.1f" % [float(back_near["pos"].distance_to(probe)), float(tgt["pos"].distance_to(probe))])
	battle._kill_turret(battle.turrets[0])
	var tgt2 = battle._nearest_alive_turret(probe)
	_ok(tgt2 != null and String(tgt2["id"]) == "loki", "前排剩一人时仍优先前排",
		"target=%s" % (String(tgt2["id"]) if tgt2 != null else "null"))
	battle._kill_turret(battle.turrets[1])
	var tgt3 = battle._nearest_alive_turret(probe)
	_ok(tgt3 != null and String(tgt3["id"]) == "jiangziya", "前排全倒后才转后排最近者",
		"target=%s" % (String(tgt3["id"]) if tgt3 != null else "null"))
	battle.queue_free()
	await get_tree().process_frame
