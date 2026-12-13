extends Node
## 职业普攻间隔自检（无头）：
## A. balance.combat.class_attack_interval 五职业齐全：战/射/辅/控 1.5s，法师 3.0s。
## B. 25 名英雄逐人套职业表，实际炮台 interval_base 与职业值一致。
## C. 局内 atk_speed 加成仍能缩短实际间隔（base / (1 + speed)）。
## 运行：Godot --headless --path <proj> res://scenes/tests/attack_speed_check.tscn

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"
const TEAM: Array[String] = ["bastet", "hermes", "jiangziya", "loki", "zhurong"]
const WANT := {
	"warrior": 1.5, "ranger": 1.5, "support": 1.5,
	"control": 1.5, "mage": 3.0,
}

var _fails: int = 0

func _ready() -> void:
	await get_tree().process_frame
	GameState.debug_reset_to_default()
	GameState.debug_unlock_all()
	GameState.set_team(TEAM)
	GameState.stage_progress = 1
	GameState.pending_stage = 0
	GameState.test_count_mult = 1
	GameState.test_hp_mult = 1.0
	var battle: Node = load(BATTLE_SCENE).instantiate()
	add_child(battle)
	battle.set_process(false)
	battle.perf_silent = true
	battle.auto_replay = true
	battle.show_floats = false
	await get_tree().process_frame

	var table: Dictionary = DataRegistry.balance_at("combat.class_attack_interval", {})
	_ok(table.size() == 5, "职业攻速表 5 项", "size=%d" % table.size())
	for cls in WANT:
		_ok(absf(float(table.get(cls, -1.0)) - float(WANT[cls])) < 0.001,
			"%s 基础间隔=%.1fs" % [cls, float(WANT[cls])],
			"actual=%.3f" % float(table.get(cls, -1.0)))

	var bad: Array[String] = []
	var seen := {}
	for hd in DataRegistry.all_heroes():
		var cls := String(hd.get("class", ""))
		seen[cls] = true
		var got := float(battle._base_attack_interval(hd))
		if not WANT.has(cls) or absf(got - float(WANT[cls])) > 0.001:
			bad.append("%s/%s=%.3f" % [String(hd.get("id", "")), cls, got])
	_ok(bad.is_empty() and seen.size() == 5, "25 人全部按职业表取间隔",
		"classes=%d bad=%s" % [seen.size(), str(bad)])

	for t in battle.turrets:
		var cls := String(t["data"].get("class", ""))
		var want := float(WANT.get(cls, -1.0))
		_ok(absf(float(t["interval_base"]) - want) < 0.001,
			"炮台 %s(%s) 间隔=%.1fs" % [String(t["id"]), cls, want],
			"actual=%.3f" % float(t["interval_base"]))
		_ok(absf(float(battle._interval_of(t)) - want) < 0.001,
			"炮台 %s 无加成时实际间隔=%.1fs" % [String(t["id"]), want],
			"actual=%.3f" % float(battle._interval_of(t)))
		t["card_stats"]["atk_speed"] = 0.2
		var sped := float(battle._interval_of(t))
		_ok(absf(sped - want / 1.2) < 0.001,
			"炮台 %s 攻速+20%% 后间隔=%.3fs" % [String(t["id"]), want / 1.2],
			"actual=%.3f" % sped)
		t["card_stats"].erase("atk_speed")

	print("[attack_speed] fails=", _fails)
	battle.queue_free()
	await get_tree().process_frame
	get_tree().quit(0)

func _ok(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		print("[attack_speed] PASS ", label, " ", detail)
	else:
		_fails += 1
		print("[attack_speed] FAIL ", label, " ", detail)
