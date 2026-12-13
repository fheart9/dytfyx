extends Node
## 普攻灵力格自检（无头）：
## A. 25 个英雄都按职业写入 cells / cost=1 / cooldown=6；
## B. 战斗炮台按各自属性建灵力条，互不共享；
## C. 一次普攻扣 1 格，打空后停火，6 秒回满才恢复；
## D. energy_regen 卡按百分比缩短回满时间；回灵卡按最大格数百分比折算；
## E. 顶部“悟道”与英雄“灵力”文案分开。
## 运行：Godot --headless --path <proj> res://scenes/tests/energy_cells_check.tscn

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"
const CELLS_BY_CLASS := {
	"warrior": 2, "support": 4, "control": 6, "mage": 10, "ranger": 20,
}

var _fails: int = 0

func _ready() -> void:
	await get_tree().process_frame
	_test_data()
	await _test_battle()
	print("[ec] fails=", _fails)
	get_tree().quit(0)

func _ok(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		print("[ec] PASS ", label, " ", detail)
	else:
		_fails += 1
		print("[ec] FAIL ", label, " ", detail)

func _test_data() -> void:
	var seen := 0
	for h in DataRegistry.all_heroes():
		var cls := String(h.get("class", ""))
		var e: Dictionary = h.get("energy", {})
		_ok(CELLS_BY_CLASS.has(cls), "英雄 %s 职业可识别" % String(h.get("id", "")), cls)
		if not CELLS_BY_CLASS.has(cls):
			continue
		_ok(int(e.get("cells", -1)) == int(CELLS_BY_CLASS[cls]),
			"英雄 %s 灵力格=%d" % [String(h.get("id", "")), int(CELLS_BY_CLASS[cls])],
			"actual=%s" % str(e.get("cells", null)))
		_ok(int(e.get("cost", -1)) == 1, "英雄 %s 每击耗 1 格" % String(h.get("id", "")),
			"actual=%s" % str(e.get("cost", null)))
		_ok(is_equal_approx(float(e.get("cooldown", 0.0)), 6.0),
			"英雄 %s 回满 6 秒" % String(h.get("id", "")),
			"actual=%s" % str(e.get("cooldown", null)))
		seen += 1
	_ok(seen == 25, "25 个英雄全部纳入", "seen=%d" % seen)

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

func _test_battle() -> void:
	var team: Array[String] = ["zhurong", "hermes", "jiangziya", "loki", "bastet"]
	var battle := _make_battle(team)
	await get_tree().process_frame
	var want := {
		"bastet": 2, "loki": 6, "jiangziya": 4, "hermes": 20, "zhurong": 10,
	}
	for hid in want:
		var t := _find(battle, hid)
		_ok(not t.is_empty(), "找到英雄 %s" % String(hid))
		if t.is_empty():
			continue
		_ok(int(t.get("energy_max_cells", -1)) == int(want[hid]),
			"%s 上限=%d 格" % [String(hid), int(want[hid])],
			"actual=%d" % int(t.get("energy_max_cells", -1)))
		_ok(int(t.get("energy_cost", -1)) == 1, "%s 单次耗 1 格" % String(hid),
			"actual=%d" % int(t.get("energy_cost", -1)))
		_ok(is_equal_approx(float(t.get("energy_cooldown", 0.0)), 6.0),
			"%s 回满=6 秒" % String(hid),
			"actual=%.2f" % float(t.get("energy_cooldown", 0.0)))
		_ok(int(t.get("energy_cells", -1)) == int(want[hid]),
			"%s 开局满格" % String(hid),
			"cells=%d" % int(t.get("energy_cells", -1)))
	_ok("悟道" in String(battle._energy_label.text), "顶部升级条已改名悟道",
		String(battle._energy_label.text))

	var t := _find(battle, "bastet")
	_ok(is_instance_valid(t.get("energy_bar")), "战士脚下有灵力格条")
	_ok(int(t["energy_bar"].max_cells) == 2, "灵力格条上限=2",
		"actual=%d" % int(t["energy_bar"].max_cells))
	_ok(battle._consume_attack_energy(t), "战士第 1 次扣格成功")
	_ok(int(t["energy_cells"]) == 1 and not bool(t["exhausted"]),
		"战士第 1 击后剩 1 格、未停火", "cells=%d exhausted=%s" % [int(t["energy_cells"]), str(t["exhausted"])])
	battle._update_turret_energy_bars()
	_ok(int(t["energy_bar"].cells) == 1, "格条同步消耗到 1 格", "cells=%d" % int(t["energy_bar"].cells))
	_ok(battle._consume_attack_energy(t), "战士第 2 次扣格成功")
	_ok(int(t["energy_cells"]) == 0 and bool(t["exhausted"]),
		"战士打空后停火", "cells=%d exhausted=%s" % [int(t["energy_cells"]), str(t["exhausted"])])
	battle._update_turret_energy_bars()
	_ok(int(t["energy_bar"].cells) == 0, "格条同步打空", "cells=%d" % int(t["energy_bar"].cells))
	battle._tick_turret_energy(t, 3.1)
	_ok(int(t["energy_cells"]) == 1 and bool(t["exhausted"]),
		"3.1 秒恢复到 1 格但仍在停火", "cells=%d exhausted=%s" % [int(t["energy_cells"]), str(t["exhausted"])])
	battle._tick_turret_energy(t, 2.8)
	_ok(int(t["energy_cells"]) == 1 and bool(t["exhausted"]), "5.9 秒仍未回满且停火",
		"cells=%d exhausted=%s" % [int(t["energy_cells"]), str(t["exhausted"])])
	battle._tick_turret_energy(t, 0.11)
	_ok(int(t["energy_cells"]) == 2 and not bool(t["exhausted"]),
		"6.0 秒回满并恢复攻击", "cells=%d exhausted=%s" % [int(t["energy_cells"]), str(t["exhausted"])])

	var c := _find(battle, "loki")
	c["card_stats"] = {"energy_regen": 0.3}
	battle._consume_attack_energy(c)
	for i in 5:
		battle._consume_attack_energy(c)
	_ok(bool(c["exhausted"]), "控场 6 格打空")
	battle._tick_turret_energy(c, 4.6)
	_ok(int(c["energy_cells"]) < 6 and bool(c["exhausted"]),
		"回灵 +30% 时 4.6 秒仍在恢复且停火", "cells=%d" % int(c["energy_cells"]))
	battle._tick_turret_energy(c, 0.2)
	_ok(int(c["energy_cells"]) == 6 and not bool(c["exhausted"]),
		"回灵 +30% 时 4.8 秒回满并恢复", "cells=%d" % int(c["energy_cells"]))

	var z := _find(battle, "zhurong")
	z["energy_cells"] = 0
	z["exhausted"] = true
	z["energy_reload_t"] = 0.0
	battle._gain_energy(z, 5.0)
	_ok(int(z["energy_cells"]) == 1 and bool(z["exhausted"]),
		"回灵 5% 给法师 +1 格且仍停火", "cells=%d" % int(z["energy_cells"]))
	z["energy_cells"] = 9
	z["exhausted"] = false
	battle._gain_energy(z, 5.0)
	_ok(int(z["energy_cells"]) == 10 and not bool(z["exhausted"]),
		"回灵补满后解除停火", "cells=%d" % int(z["energy_cells"]))

	battle.queue_free()
	await get_tree().process_frame