extends Node
## 25 人专属战斗三选一自检（v2，250 张）：
## A. 数据口径 —— 25 人 × 10 张（普攻增伤3/普攻形态3/流派专精3/主技能解锁1），tier=0，效果非空、通道合法。
## B. 选池口径 —— 只从上阵英雄出牌；每张唯一；1 级不出技能解锁牌；5 级未解锁出；解锁后不再出。
## C. 结算口径 —— 逐人把 10 张卡全部施加，card_stats 有累积、无报错；重复施加同一张不叠第二次。
## D. 关卡口径 —— 10 关逐一建战斗，候选牌的 hero_id 必须属于本关上阵队伍，旧 150 张卡不再出现。
## 运行：Godot --headless --path <proj> res://scenes/tests/hero_cards_check.tscn

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"

const LEGAL := [
	"targets", "hits", "atk_mult", "atk_speed", "crit_rate", "crit_dmg", "pierce", "chain",
	"chain_mult", "chain_radius", "explode_radius", "explode_mult", "burn_dps", "burn_duration",
	"slow_pct", "slow_pct_set", "slow_duration", "stun_chance", "stun_chance_set", "stun_duration",
	"p_chance", "execute_bonus", "vuln_on_hit", "dodge", "dodge_counter", "dmg_taken_down",
	"shield_max", "shield_regen", "kill_heal", "kill_haste", "hp", "hp_regen", "clone_chance",
	"clone_chance_set", "clone_extra", "clone_damage", "team_heal_on_kill", "counter_stun",
	"counter_stun_dur", "team_regen_add", "stone_cap", "passive_multi", "passive_multi_extra",
	"passive_multi_delta", "kill_cd_bonus", "skill_mult", "skill_cd", "skill_radius",
	"skill_extra", "skill_heal_mult", "team_atk_add", "team_speed_add", "energy_on_hit",
	"energy_on_kill", "energy_regen", "lifesteal", "team_dmg_reduce", "low_hp_reduce",
	"skill_duration", "taunt_extra", "taunt_reduce", "knockback", "knockback_mult",
	"knock_chance", "shield_on_knockback", "stun_on_knockback", "enemy_atk_down",
	"boss_vuln_mult", "dot_max_stacks", "shield_charge", "revive_hp_add", "cond_bonus",
	"self_damage_down",
]

const LINE_COUNTS := {
	"normal_damage": 3, "normal_form": 3, "passive": 3, "skill": 1,
}

var _fails: int = 0

func _ready() -> void:
	await get_tree().process_frame
	_test_data()
	await _test_pool()
	await _test_apply_all()
	await _test_chain_runtime()
	await _test_combat_smoke()
	await _test_levels()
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
	var ids: Dictionary = {}
	var dup_id := ""
	for h in heroes:
		var hid := String(h.get("id", ""))
		var cards: Array = DataRegistry.hero_cards(hid)
		total += cards.size()
		if cards.size() != 10:
			struct_ok = false
			bad = "%s 卡数=%d" % [hid, cards.size()]
			continue
		var by_line := {}
		var names := {}
		for c in cards:
			var cid := String(c.get("id", ""))
			if cid == "" or ids.has(cid):
				dup_id = cid
			ids[cid] = true
			var line := String(c.get("line", ""))
			by_line[line] = int(by_line.get(line, 0)) + 1
			if int(c.get("tier", -1)) != 0:
				struct_ok = false
				bad = "%s/%s tier 不为 0" % [hid, cid]
			var nm := String(c.get("name", ""))
			var desc := String(c.get("desc", ""))
			if nm == "" or desc == "":
				struct_ok = false
				bad = "%s/%s 缺文案" % [hid, cid]
			if names.has(nm):
				struct_ok = false
				bad = "%s 卡名重复 %s" % [hid, nm]
			names[nm] = true
			var eff: Dictionary = c.get("effect", {})
			if line != "skill" and eff.is_empty():
				struct_ok = false
				bad = "%s/%s 无效果" % [hid, cid]
			for k in eff:
				if not LEGAL.has(k):
					struct_ok = false
					bad = "%s/%s 非法通道 %s" % [hid, cid, k]
				if k != "cond_bonus" and not (eff[k] is float or eff[k] is int):
					struct_ok = false
					bad = "%s/%s 通道 %s 非数值" % [hid, cid, k]
		for line in LINE_COUNTS:
			if int(by_line.get(line, 0)) != int(LINE_COUNTS[line]):
				struct_ok = false
				bad = "%s 的 %s 数量=%d" % [hid, line, int(by_line.get(line, 0))]
	_ok(total == 250, "专属卡共 250 张", "total=%d" % total)
	_ok(struct_ok, "每人 10 张、3/3/3/1、tier=0、效果与通道合法", bad)
	_ok(dup_id == "", "250 张卡 id 全局唯一", dup_id)

# ---------- B. 选池 ----------

func _make_battle(ids: Array[String], levels: Dictionary = {}, stage: int = 1) -> Node:
	GameState.debug_reset_to_default()
	GameState.team = ids.duplicate()
	GameState.stage_progress = stage
	for k in levels:
		GameState.hero_levels[k] = int(levels[k])
	var battle: Node = load(BATTLE_SCENE).instantiate()
	add_child(battle)
	battle.set_process(false)
	battle.perf_silent = true
	battle.auto_replay = true
	battle.show_floats = false
	return battle

func _test_pool() -> void:
	var team: Array[String] = ["bastet", "hermes", "zhurong", "loki", "jiangziya"]
	var battle := _make_battle(team, {"bastet": 1, "hermes": 1, "zhurong": 1, "loki": 1, "jiangziya": 1})
	await get_tree().process_frame
	var seen_heroes := {}
	var seen_ids := {}
	var has_skill := false
	var has_foreign := false
	for i in 80:
		for c in battle._roll_card_options():
			var hid := String(c.get("hero_id", ""))
			seen_heroes[hid] = true
			seen_ids[String(c.get("card_id", ""))] = true
			if not team.has(hid):
				has_foreign = true
			if String(c.get("kind", "")) == "unlock":
				has_skill = true
	_ok(not has_foreign, "卡池只出上阵 5 人", str(seen_heroes.keys()))
	_ok(not has_skill, "1 级不出技能解锁牌（需 5 级）")
	var bastet_defs: Array = DataRegistry.hero_cards("bastet")
	var c0: Dictionary = battle._make_card(battle.turrets[0], bastet_defs[0])
	_ok(String(c0.get("card_name", "")) == "利爪强化", "首张普攻增伤卡名正确", String(c0.get("card_name", "")))
	_ok(String(c0.get("kind_label", "")).begins_with("普攻增伤"), "普攻增伤标签正确", String(c0.get("kind_label", "")))

	# 每张唯一：同一张卡第二次施加不应再加一次 atk_mult。
	var t: Dictionary = battle.turrets[0]
	battle._apply_card(c0)
	var atk_once := float(t["card_stats"].get("atk_mult", 0.0))
	battle._apply_card(c0)
	var atk_twice := float(t["card_stats"].get("atk_mult", 0.0))
	_ok(is_equal_approx(atk_once, atk_twice), "同一张卡重复施加不叠层", "%.3f -> %.3f" % [atk_once, atk_twice])

	# 5 级：技能解锁牌进池；解锁后不再出。
	GameState.hero_levels["bastet"] = 30
	var unlock_card: Dictionary = {}
	for i in 80:
		for c in battle._roll_card_options():
			if String(c.get("hero_id", "")) == "bastet" and String(c.get("kind", "")) == "unlock":
				unlock_card = c
	_ok(not unlock_card.is_empty(), "30 级未解锁时出技能解锁牌", String(unlock_card.get("card_name", "")))
	battle._apply_card(unlock_card)
	_ok(bool(t["skill_unlocked"]), "解锁牌点亮技能槽")
	var skill_after := false
	for i in 80:
		for c in battle._roll_card_options():
			if String(c.get("hero_id", "")) == "bastet" and String(c.get("kind", "")) == "unlock":
				skill_after = true
	_ok(not skill_after, "解锁后不再出技能解锁牌")

	# 拿完巴斯泰特 10 张后，池中不再出现她的任何卡。
	for def in bastet_defs:
		battle._apply_card(battle._make_card(t, def))
	_ok(int(t["taken_cards"].size()) == 10, "巴斯泰特 10 张全部记录", str(t["taken_cards"].size()))
	var bastet_after := false
	for i in 80:
		for c in battle._roll_card_options():
			if String(c.get("hero_id", "")) == "bastet":
				bastet_after = true
	_ok(not bastet_after, "拿完 10 张后不再出该英雄卡")

	battle.queue_free()
	await get_tree().process_frame

# ---------- C. 逐人施加 ----------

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
			var defs: Array = DataRegistry.hero_cards(hid)
			for def in defs:
				battle._apply_card(battle._make_card(t, def))
				applied += 1
			if t["card_stats"].is_empty():
				bad = "%s card_stats 为空" % hid
			if not bool(t["skill_unlocked"]):
				bad = "%s 十卡后技能未解锁" % hid
			if int(t["taken_cards"].size()) != 10:
				bad = "%s taken_cards=%d" % [hid, int(t["taken_cards"].size())]
		# 差异化抽查：巴斯泰特多目标、孙悟空分身/目标、湿婆毒叠层、宙斯连锁。
		for t in battle.turrets:
			var hid := String(t["id"])
			if hid == "bastet":
				var tg := 1 + int(t["mstats"].get("targets", 0.0)) + int(t["card_stats"].get("targets", 0.0))
				if tg < 2:
					bad = "巴斯泰特目标数未生效 targets=%d" % tg
			if hid == "sunwukong":
				if float(t.get("base_clone_chance", 0.0)) <= 0.0 and float(t["card_stats"].get("clone_chance_set", 0.0)) <= 0.0:
					bad = "孙悟空分身概率未生效"
			if hid == "shiva":
				if int(t["card_stats"].get("dot_max_stacks", 0)) < 2:
					bad = "湿婆毒叠层未生效"
			if hid == "zeus":
				if int(t["card_stats"].get("chain", 0)) < 3:
					bad = "宙斯连锁上限未生效"
				var zmods: Dictionary = battle._mods_of(t)
				if float(zmods.get("chain_radius", 0.0)) < 135.0:
					bad = "宙斯连锁距离未生效"
			if hid == "hermes":
				# 流派专精三条只强化普攻：连刃 / 易伤 / 残血增伤，不得再挂技能时长或全队攻速。
				if int(t["card_stats"].get("passive_multi_delta", 0)) != -1:
					bad = "赫尔墨斯追风连刃阈值未生效"
				if int(t["card_stats"].get("passive_multi_extra", 0)) != 1:
					bad = "赫尔墨斯追风连刃目标数未生效"
				if absf(float(t["card_stats"].get("vuln_on_hit", 0.0)) - 0.04) > 0.001:
					bad = "赫尔墨斯裂风标记易伤未生效"
				var hermes_cb: Dictionary = t["card_stats"].get("cond_bonus", {})
				if absf(float(hermes_cb.get("low_hp", 0.0)) - 0.30) > 0.001:
					bad = "赫尔墨斯猎影收割残血增伤未生效"
				if t["card_stats"].has("team_speed_add") or t["card_stats"].has("skill_duration"):
					bad = "赫尔墨斯流派仍依赖技能"
		battle.queue_free()
		await get_tree().process_frame
	_ok(applied == 250, "250 张卡全部施加成功", "applied=%d" % applied)
	_ok(bad == "", "每人十卡后数值累积、技能点亮、差异化生效", bad)

# ---------- C2. 弹射实战：卡面 chain 必须真的跳到第二个敌人 ----------

func _test_chain_runtime() -> void:
	var battle := _make_battle(["hermes"], {"hermes": 30})
	await get_tree().process_frame
	var t: Dictionary = battle.turrets[0]
	var nf6 = null
	for def in DataRegistry.hero_cards("hermes"):
		if String(def.get("id", "")) == "hermes_nf6":
			nf6 = def
			break
	_ok(nf6 != null, "赫尔墨斯弹射飞刃卡存在")
	if nf6 != null:
		battle._apply_card(battle._make_card(t, nf6))
	var mods: Dictionary = battle._mods_of(t)
	_ok(int(mods.get("chain", 0)) == 1, "弹射飞刃写入 1 次弹射", "chain=%d" % int(mods.get("chain", 0)))
	_ok(float(mods.get("chain_radius", 0.0)) >= 90.0, "弹射半径默认 90", "radius=%.1f" % float(mods.get("chain_radius", 0.0)))
	_ok(float(mods.get("chain_mult", 0.0)) >= 0.5, "弹射衰减默认 55%", "mult=%.2f" % float(mods.get("chain_mult", 0.0)))
	battle._spawn_enemy("nian_shou")
	battle._spawn_enemy("nian_shou")
	var e1: Dictionary = battle.enemies[0]
	var e2: Dictionary = battle.enemies[1]
	e1["node"].position = Vector2(360, 400)
	e2["node"].position = Vector2(420, 400)
	e1["hp"] = 99999
	e1["max_hp"] = 99999
	e2["hp"] = 99999
	e2["max_hp"] = 99999
	t["card_stats"]["crit_rate"] = -1.0
	battle._shoot(t, e1, {}, 1.0, false)
	var p: Dictionary = battle.projectiles[-1]
	_ok(int(p.get("chain", 0)) == 1, "弹体携带弹射次数", "chain=%d" % int(p.get("chain", 0)))
	_ok(float(p.get("chain_radius", 0.0)) >= 90.0, "弹体携带弹射半径", "radius=%.1f" % float(p.get("chain_radius", 0.0)))
	var before := float(e2["hp"])
	battle._hit_projectile(p, e1)
	_ok(float(e2["hp"]) < before, "弹射命中第二个敌人", "hp %.0f -> %.0f" % [before, float(e2["hp"])])
	battle.queue_free()
	await get_tree().process_frame

# ---------- C3. 实战冒烟：十卡满级队伍打普通怪 + BOSS ----------

func _test_combat_smoke() -> void:
	var team: Array[String] = ["sunwukong", "shiva", "zeus", "hercules", "bastet"]
	var lv := {}
	for hid in team:
		lv[hid] = 30
	var battle := _make_battle(team, lv)
	await get_tree().process_frame
	for t in battle.turrets:
		for def in DataRegistry.hero_cards(String(t["id"])):
			battle._apply_card(battle._make_card(t, def))
	battle._spawn_enemy("nian_shou")
	battle._spawn_enemy("niu_mowang")
	for i in 900:
		battle._process(1.0 / 60.0)
	_ok(battle.turrets.size() == 5, "十卡实战队伍保持 5 座炮台", "n=%d" % battle.turrets.size())
	_ok(battle.enemies.size() >= 2, "十卡实战敌人已入场", "n=%d" % battle.enemies.size())
	battle.queue_free()
	await get_tree().process_frame

# ---------- D. 10 关 ----------

func _test_levels() -> void:
	var team: Array[String] = ["bastet", "hermes", "zhurong", "loki", "jiangziya"]
	var lv := {}
	for hid in team:
		lv[hid] = 30
	var bad := ""
	for stage in range(1, 11):
		var battle := _make_battle(team, lv, stage)
		await get_tree().process_frame
		for i in 30:
			for c in battle._roll_card_options():
				var hid := String(c.get("hero_id", ""))
				if not team.has(hid):
					bad = "第 %d 关出现非上阵英雄 %s" % [stage, hid]
				if String(c.get("card_id", "")) == "":
					bad = "第 %d 关出现无 card_id 的专属卡" % stage
		battle.queue_free()
		await get_tree().process_frame
	_ok(bad == "", "10 关都只从上阵英雄出卡", bad)
