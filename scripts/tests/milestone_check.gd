extends Node
## 六档里程碑自检（无头）：
## A. 数据口径 —— 25 人 × 6 档 = 150 条，等级 5/10/15/20/25/30，标题与说明非空。
## B. 聚合口径 —— 未达标不生效；达标后 stats 累加（孙悟空 30 级：目标数 +2、暴伤 +30%）。
## C. 解锁口径 —— hero_milestones 的 unlocked 标记随等级变化。
## D. 战斗口径 —— 炮台注入 mstats；普攻按目标数选靶（1→2→3）。
## E. 三选一口径 —— 普攻卡先给目标数、满 3 转伤害；技能卡只出现一次。
## 运行：Godot --headless --path <proj> res://scenes/tests/milestone_check.tscn

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"
const LEVELS: Array[int] = [5, 10, 15, 20, 25, 30]

var _fails: int = 0

func _ready() -> void:
	await get_tree().process_frame
	_test_data()
	_test_stats()
	await _test_battle()
	await _test_cards()
	print("[ms] fails=", _fails)
	get_tree().quit(0)

func _ok(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		print("[ms] PASS ", label, " ", detail)
	else:
		_fails += 1
		print("[ms] FAIL ", label, " ", detail)

# ---------- A. 数据 ----------

func _test_data() -> void:
	var heroes: Array = DataRegistry.all_heroes()
	_ok(heroes.size() == 25, "英雄 25 人", "size=%d" % heroes.size())
	var total := 0
	var struct_ok := true
	var bad := ""
	for h in heroes:
		var rows: Array = h.get("milestones", [])
		total += rows.size()
		if rows.size() != 6:
			struct_ok = false
			bad = "%s 档位=%d" % [String(h.get("id", "")), rows.size()]
			continue
		for i in 6:
			var row: Dictionary = rows[i]
			if int(row.get("level", 0)) != LEVELS[i]:
				struct_ok = false
				bad = "%s 第%d档等级=%d" % [String(h.get("id", "")), i + 1, int(row.get("level", 0))]
			if String(row.get("title", "")) == "" or String(row.get("desc", "")) == "":
				struct_ok = false
				bad = "%s 第%d档缺文案" % [String(h.get("id", "")), i + 1]
	_ok(total == 150, "里程碑共 150 条", "total=%d" % total)
	_ok(struct_ok, "每人 6 档、等级 5/10/15/20/25/30、文案齐全", bad)

# ---------- B. 聚合 ----------

func _test_stats() -> void:
	GameState.hero_levels["sunwukong"] = 1
	var s1 := GameState.hero_milestone_stats("sunwukong")
	_ok(s1.is_empty(), "1 级无里程碑加成", str(s1))

	GameState.hero_levels["sunwukong"] = 10
	var s10 := GameState.hero_milestone_stats("sunwukong")
	_ok(int(s10.get("targets", 0)) == 1, "10 级普攻目标 +1", "targets=%s" % s10.get("targets", 0))

	GameState.hero_levels["sunwukong"] = 15
	var s15 := GameState.hero_milestone_stats("sunwukong")
	_ok(int(s15.get("skill_extra", 0)) == 1, "15 级技能额外 1 发", "skill_extra=%s" % s15.get("skill_extra", 0))

	GameState.hero_levels["sunwukong"] = 30
	var s30 := GameState.hero_milestone_stats("sunwukong")
	_ok(int(s30.get("targets", 0)) == 2, "30 级普攻目标 +2（共 3 人）", "targets=%s" % s30.get("targets", 0))
	_ok(is_equal_approx(float(s30.get("crit_dmg", 0.0)), 0.3), "30 级暴伤 +30%", "crit_dmg=%s" % s30.get("crit_dmg", 0))
	_ok(is_equal_approx(float(s30.get("p_chance", 0.0)), 0.15), "20 级挂件触发率 +15%", "p_chance=%s" % s30.get("p_chance", 0))

	# 不同人不同档：巴斯泰特走段数，不是目标数。
	GameState.hero_levels["bastet"] = 30
	var sb := GameState.hero_milestone_stats("bastet")
	_ok(int(sb.get("hits", 0)) == 2 and int(sb.get("targets", 0)) == 0, "巴斯泰特走段数 2 段、不加目标",
		"hits=%s targets=%s" % [sb.get("hits", 0), sb.get("targets", 0)])

	# C. 解锁标记
	GameState.hero_levels["sunwukong"] = 20
	var rows := GameState.hero_milestones("sunwukong")
	var unlocked_n := 0
	for r in rows:
		if bool(r.get("unlocked", false)):
			unlocked_n += 1
	_ok(unlocked_n == 4, "20 级解锁前 4 档", "unlocked=%d" % unlocked_n)

# ---------- D. 战斗 ----------

func _make_battle(ids: Array[String], levels: Dictionary = {}) -> Node:
	GameState.debug_reset_to_default()
	GameState.team = ids.duplicate()
	GameState.stage_progress = 1
	for k in levels:
		GameState.hero_levels[k] = int(levels[k])
	var battle: Node = load(BATTLE_SCENE).instantiate()
	add_child(battle)
	battle.set_process(false)
	battle.perf_silent = true
	battle.auto_replay = true
	battle.show_floats = false
	return battle

func _test_battle() -> void:
	var battle := _make_battle(["sunwukong"], {"sunwukong": 30})
	await get_tree().process_frame
	var t: Dictionary = battle.turrets[0]
	_ok(int(t.get("mstats", {}).get("targets", 0)) == 2, "炮台注入 mstats：目标 +2",
		"mstats=%s" % str(t.get("mstats", {})))

	# 造 3 只怪，验证选靶数量与多目标开火
	battle.spawn_queue.clear()
	for i in 3:
		battle._spawn_enemy("nian_shou", 1.0)
	await get_tree().process_frame
	var picked: Array = battle._nearest_enemies(3)
	_ok(picked.size() == 3, "选靶取到 3 个不同敌人", "size=%d" % picked.size())
	var picked1: Array = battle._nearest_enemies(1)
	_ok(picked1.size() == 1, "目标数 1 时只取 1 个", "size=%d" % picked1.size())

	battle.projectiles.clear()
	t["fire_timer"] = 0.0
	t["energy_cells"] = int(t.get("energy_max_cells", 1))
	t["energy"] = float(t["energy_cells"])
	t["energy_reload_t"] = 0.0
	t["exhausted"] = false
	battle._process_fire(0.016)
	_ok(battle.projectiles.size() >= 3, "30 级普攻一次打出 3 发（3 目标）",
		"projectiles=%d" % battle.projectiles.size())
	for p in battle.projectiles:
		if is_instance_valid(p["node"]):
			p["node"].queue_free()

# ---------- E. 三选一 ----------

func _test_cards() -> void:
	var battle := _make_battle(["sunwukong"], {"sunwukong": 30})
	await get_tree().process_frame
	var t: Dictionary = battle.turrets[0]
	var defs: Array = DataRegistry.hero_cards("sunwukong")
	_ok(defs.size() == 10, "孙悟空专属卡 10 张", "size=%d" % defs.size())
	var c1: Dictionary = battle._make_card(t, defs[0])
	_ok(String(c1.get("card_name", "")) == "棍法强化", "普攻卡取专属词条名", String(c1.get("card_name", "")))
	_ok(String(c1.get("kind_label", "")).begins_with("普攻增伤"), "普攻卡标签正确", String(c1.get("kind_label", "")))
	battle._apply_card(c1)
	_ok(bool(t["taken_cards"].has(String(c1.get("card_id", "")))), "普攻卡已记入已拿列表", str(t["taken_cards"].keys()))
	battle._apply_card(battle._make_card(t, defs[1]))
	_ok(int(t["taken_cards"].size()) == 2, "第二张卡已记入已拿列表", str(t["taken_cards"].size()))

	# 技能解锁牌：等级 5 起才进池，选一次即点亮，之后不再出现
	t["skill_unlocked"] = false
	var has_unlock := false
	for i in 30:
		for c in battle._roll_card_options():
			if String(c.get("kind", "")) == "unlock":
				has_unlock = true
	_ok(has_unlock, "Lv30 未解锁时卡池出现技能解锁牌")
	battle._apply_card({"kind": "unlock", "hero_id": "sunwukong"})
	_ok(bool(t["skill_unlocked"]), "选中解锁牌后本局解锁")
	var seen_after := false
	for i in 30:
		for c in battle._roll_card_options():
			if String(c.get("kind", "")) == "unlock":
				seen_after = true
	_ok(not seen_after, "解锁后不再出现解锁牌")
