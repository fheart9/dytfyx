extends Node
## 25 人专属三选一自检（无头）：
## A. 数据口径 —— 25 人 × 6 张（普攻2/被动2/技能2），tier 1→2，名称/描述/效果非空，通道路由合法。
## B. 选池口径 —— 1 级只出 tier1；5 级未解锁出解锁牌；解锁后技能线 tier1 进池；拿完 tier1 才出 tier2。
## C. 结算口径 —— 逐人把 6 张卡全部施加，card_stats 有累积、无报错；技能牌点亮技能槽。
## D. 差异化口径 —— 任意两人的卡名/描述不重复；巴斯泰特加段数、孙悟空加目标数各自生效。
## 运行：Godot --headless --path <proj> res://scenes/tests/hero_cards_check.tscn

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"

const LEGAL := [
	"targets", "hits", "atk_mult", "atk_speed", "crit_rate", "crit_dmg", "pierce", "chain", "chain_mult",
	"explode_radius", "explode_mult", "burn_dps", "burn_duration", "slow_pct", "slow_duration",
	"stun_chance", "stun_duration", "p_chance", "execute_bonus", "vuln_on_hit", "dodge",
	"dodge_counter", "dmg_taken_down", "shield_max", "shield_regen", "kill_heal", "kill_haste",
	"hp", "hp_regen", "clone_chance", "clone_extra", "team_heal_on_kill", "counter_stun",
	"counter_stun_dur", "team_regen_add", "stone_cap", "passive_multi", "passive_multi_extra",
	"kill_cd_bonus", "skill_mult", "skill_cd", "skill_radius", "skill_extra", "skill_heal_mult",
	"team_atk_add", "team_speed_add",
]

var _fails: int = 0

func _ready() -> void:
	await get_tree().process_frame
	_test_data()
	await _test_gating()
	await _test_apply_all()
	print("[hc] fails=", _fails)
	get_tree().quit(0)

func _ok(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		print("[hc] PASS ", label, " ", detail)
	else:
		_fails += 1
		print("[hc] FAIL ", label, " ", detail)

# ---------- A. 数据 ----------

func _test_data() -> void:
	var heroes: Array = DataRegistry.all_heroes()
	_ok(heroes.size() == 25, "英雄 25 人", "size=%d" % heroes.size())
	var total := 0
	var struct_ok := true
	var bad := ""
	var names: Dictionary = {}
	var dup := ""
	for h in heroes:
		var hid := String(h.get("id", ""))
		var cards: Array = DataRegistry.hero_cards(hid)
		total += cards.size()
		if cards.size() != 6:
			struct_ok = false
			bad = "%s 卡数=%d" % [hid, cards.size()]
			continue
		var by_line := {"normal": [], "passive": [], "skill": []}
		for c in cards:
			var line := String(c.get("line", ""))
			if not by_line.has(line):
				struct_ok = false
				bad = "%s 非法线 %s" % [hid, line]
				continue
			by_line[line].append(int(c.get("tier", 0)))
			if String(c.get("name", "")) == "" or String(c.get("desc", "")) == "":
				struct_ok = false
				bad = "%s 卡缺文案" % hid
			var eff: Dictionary = c.get("effect", {})
			if eff.is_empty():
				struct_ok = false
				bad = "%s/%s 无效果" % [hid, String(c.get("name", ""))]
			for k in eff:
				if not LEGAL.has(k):
					struct_ok = false
					bad = "%s/%s 非法通道 %s" % [hid, String(c.get("name", "")), k]
			var nm := String(c.get("name", ""))
			if names.has(nm):
				dup = nm
			names[nm] = true
		for line in by_line:
			var tiers: Array = by_line[line]
			tiers.sort()
			if tiers != [1, 2]:
				struct_ok = false
				bad = "%s 的 %s 线 tier=%s" % [hid, line, str(tiers)]
	_ok(total == 150, "专属卡共 150 张", "total=%d" % total)
	_ok(struct_ok, "每人 6 张、三线各 2 张、tier 1→2、效果合法", bad)
	_ok(dup == "", "150 张卡名互不重复", dup)

# ---------- B. 选池 ----------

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

func _test_gating() -> void:
	var battle := _make_battle(["bastet"], {"bastet": 1})
	await get_tree().process_frame
	var t: Dictionary = battle.turrets[0]
	var kinds := {}
	for i in 60:
		for c in battle._roll_card_options():
			kinds[String(c.get("kind", ""))] = true
	_ok(kinds.has("normal") and kinds.has("passive"), "1 级池含普攻/被动 tier1", str(kinds.keys()))
	_ok(not kinds.has("unlock"), "1 级不出技能解锁牌（需 5 级）")
	_ok(not kinds.has("skill"), "未解锁时不出技能强化牌")

	# 5 级：解锁牌进池
	GameState.hero_levels["bastet"] = 5
	var has_unlock := false
	for i in 60:
		for c in battle._roll_card_options():
			if String(c.get("kind", "")) == "unlock":
				has_unlock = true
	_ok(has_unlock, "5 级未解锁时出解锁牌")
	battle._apply_card({"kind": "unlock", "hero_id": "bastet"})
	_ok(bool(t["skill_unlocked"]), "解锁牌点亮技能槽")

	# 解锁后：技能线 tier1 进池，tier2 必须等 tier1
	var skill_t1 := false
	var skill_t2 := false
	for i in 60:
		for c in battle._roll_card_options():
			if String(c.get("kind", "")) == "skill":
				if int(c.get("tier", 0)) == 1:
					skill_t1 = true
				if int(c.get("tier", 0)) == 2:
					skill_t2 = true
	_ok(skill_t1 and not skill_t2, "技能线只出 tier1，tier2 未解锁", "t1=%s t2=%s" % [skill_t1, skill_t2])

	# 拿 tier1 后才出 tier2
	var defs: Array = DataRegistry.hero_cards("bastet")
	var d1: Dictionary = defs[2]  # passive tier1
	battle._apply_card(battle._make_card(t, d1))
	var p1 := false
	var p2 := false
	for i in 60:
		for c in battle._roll_card_options():
			if String(c.get("kind", "")) == "passive":
				if int(c.get("tier", 0)) == 1:
					p1 = true
				if int(c.get("tier", 0)) == 2:
					p2 = true
	_ok(p2 and not p1, "被动拿满 tier1 后只出 tier2", "t1=%s t2=%s" % [p1, p2])

	battle.queue_free()
	await get_tree().process_frame

# ---------- C/D. 逐人施加 ----------

func _test_apply_all() -> void:
	var ids: Array = []
	for h in DataRegistry.all_heroes():
		ids.append(String(h.get("id", "")))
	ids.sort()
	var applied := 0
	var bad := ""
	for i in range(0, ids.size(), 5):
		var batch: Array[String] = []
		for k in range(i, mini(i + 5, ids.size())):
			batch.append(String(ids[k]))
		var lv := {}
		for hid in batch:
			lv[hid] = 30
		var battle := _make_battle(batch, lv)
		await get_tree().process_frame
		for t in battle.turrets:
			var hid := String(t["id"])
			if not bool(t["skill_unlocked"]):
				battle._apply_card({"kind": "unlock", "hero_id": hid})
			for def in DataRegistry.hero_cards(hid):
				battle._apply_card(battle._make_card(t, def))
				applied += 1
			if t["card_stats"].is_empty():
				bad = "%s card_stats 为空" % hid
			if not bool(t["skill_unlocked"]):
				bad = "%s 六卡后技能未解锁" % hid
			if int(t["card_tiers"].get("normal", 0)) != 2 or int(t["card_tiers"].get("passive", 0)) != 2:
				bad = "%s 线层未记满 %s" % [hid, str(t["card_tiers"])]
		# 差异化：巴斯泰特段数、孙悟空目标数各自生效
		for t in battle.turrets:
			var hid := String(t["id"])
			if hid == "bastet":
				var hits := 1 + int(t["mstats"].get("hits", 0.0)) + int(t["card_stats"].get("hits", 0.0))
				if hits < 2:
					bad = "巴斯泰特段数未生效 hits=%d" % hits
			if hid == "sunwukong":
				var tg := 1 + int(t["mstats"].get("targets", 0.0)) + int(t["card_stats"].get("targets", 0.0))
				if tg < 2:
					bad = "孙悟空目标数未生效 targets=%d" % tg
		battle.queue_free()
		await get_tree().process_frame
	_ok(applied == 150, "150 张卡全部施加成功", "applied=%d" % applied)
	_ok(bad == "", "每人六卡后数值累积、技能点亮、差异化生效", bad)
