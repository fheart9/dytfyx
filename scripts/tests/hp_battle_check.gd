extends Node
## 5 人血量制自检（无头）：
## A. 建队口径 —— 5 名上阵英雄各有一份独立血量，聚合视图 wall_max = 各人 hp_max 之和。
## B. 承伤口径 —— 怪物压到炮台前停住、持续打最近的存活英雄，不再越界消失扣塔血。
## C. 阵亡口径 —— 单人血量归零即停火并标阵亡；治疗可回血；复活可拉起；5 人全灭判负。
## D. HUD 口径 —— 聚合血量随伤亡同步，血条节点齐全。
## 运行：Godot --headless --path <proj> res://scenes/tests/hp_battle_check.tscn

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"
const DT: float = 1.0 / 60.0
const TEAM: Array[String] = ["bastet", "hermes", "zhurong", "loki", "jiangziya"]

var _fails: int = 0

func _ready() -> void:
	await get_tree().process_frame
	await _test_setup()
	await _test_enemy_stop_line()
	await _test_death_heal_revive()
	await _test_wipe()
	print("[hpb] fails=", _fails)
	get_tree().quit(0)

func _ok(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		print("[hpb] PASS ", label, " ", detail)
	else:
		_fails += 1
		print("[hpb] FAIL ", label, " ", detail)

func _make_battle() -> Node:
	GameState.debug_reset_to_default()
	GameState.team = TEAM.duplicate()
	GameState.stage_progress = 1
	var battle: Node = load(BATTLE_SCENE).instantiate()
	add_child(battle)
	battle.set_process(false)
	battle.perf_silent = true
	battle.auto_replay = true
	battle.show_floats = false
	return battle

## 把敌方进度冻结：清空刷新队列并移除现有怪，方便逐条验证承伤逻辑。
func _freeze_waves(battle: Node) -> void:
	battle.spawn_queue.clear()
	for e in battle.enemies:
		if is_instance_valid(e["node"]):
			e["node"].queue_free()
		if is_instance_valid(e.get("hp_bar")):
			e["hp_bar"].queue_free()
	battle.enemies.clear()

# ---------- A. 建队 ----------

func _test_setup() -> void:
	var battle := _make_battle()
	await get_tree().process_frame
	_ok(int(battle.turrets.size()) == 5, "5 人上阵建成 5 座炮台", "size=%d" % int(battle.turrets.size()))
	var sum_max := 0
	var ids: Array[String] = []
	var each_ok := true
	for t in battle.turrets:
		ids.append(String(t["id"]))
		var expect: int = GameState.hero_hp_at(String(t["id"]), GameState.hero_level(String(t["id"])))
		if int(t["hp_max"]) != expect or int(t["hp"]) != expect:
			each_ok = false
		sum_max += int(t["hp_max"])
	_ok(each_ok, "每人血量 = 英雄生命 × 等级成长", "ids=%s" % str(ids))
	_ok(int(battle.wall_max) == sum_max, "聚合上限 = 5 人上限之和",
		"wall_max=%d sum=%d" % [int(battle.wall_max), sum_max])
	_ok(int(battle.wall_hp) == sum_max and battle._alive_count() == 5, "开局满血满员",
		"wall_hp=%d alive=%d" % [int(battle.wall_hp), battle._alive_count()])
	var bar_ok := true
	for t in battle.turrets:
		if not is_instance_valid(t.get("hp_fill")) or not is_instance_valid(t.get("hp_label")):
			bar_ok = false
	_ok(bar_ok, "每人都有血条与数值标签")
	# 战士血量应高于法师（220 vs 130 基准）；阵型重排后按职业取，不能假设固定下标。
	var war := 0
	var mage := 0
	for t in battle.turrets:
		match String(t["data"].get("class", "")):
			"warrior":
				war = int(t["hp_max"])
			"mage":
				mage = int(t["hp_max"])
	_ok(war > mage, "职业血量分层：战士 > 法师", "warrior=%d mage=%d" % [war, mage])
	battle.queue_free()
	await get_tree().process_frame

# ---------- B. 怪物停线与持续攻击 ----------

func _test_enemy_stop_line() -> void:
	var battle := _make_battle()
	await get_tree().process_frame
	_freeze_waves(battle)
	battle._spawn_enemy("nian_shou", 1.0)
	var e: Dictionary = battle.enemies[0]
	e["hp"] = 1.0e9
	e["max_hp"] = 1.0e9
	e["atk"] = 8.0
	var stop_y: float = float(battle.ENEMY_STOP_Y)
	var hp_before: int = int(battle.wall_hp)
	# 直接把它放到停止线上方一点点，避免等它慢慢走（走速因怪物类型而异，等满会拖长自检）。
	e["node"].position.y = stop_y - 12.0
	for i in 240:
		battle._running = true
		battle._process(DT)
		if bool(e["dead"]):
			break
	_ok(not bool(e["dead"]), "怪物到线后不消失（不再越界扣塔血）",
		"dead=%s hp=%.0f" % [str(e["dead"]), float(e.get("hp", 0))])
	_ok(absf(float(e["node"].position.y) - stop_y) <= 30.0, "怪物停在炮台前的停止线附近",
		"y=%.1f stop=%.1f" % [float(e["node"].position.y), stop_y])
	_ok(int(battle.wall_hp) < hp_before, "持续攻击已扣到英雄血量",
		"wall_hp=%d → %d" % [hp_before, int(battle.wall_hp)])
	var hurt := 0
	var front_hurt := 0
	var back_hurt := 0
	for t in battle.turrets:
		if int(t["hp"]) < int(t["hp_max"]):
			hurt += 1
			if String(t.get("row", "back")) == "front":
				front_hurt += 1
			else:
				back_hurt += 1
	_ok(hurt >= 1, "有英雄实际掉血", "hurt=%d/5" % hurt)
	_ok(front_hurt >= 1 and back_hurt == 0, "实际承伤只落在前排",
		"front=%d back=%d" % [front_hurt, back_hurt])
	# 停止线之后不应再有怪绕过：把这只打死，应只标记 dead、不再参与攻击
	battle._kill_enemy(e, true)
	_ok(bool(e["dead"]) and battle._alive_count() == 5, "击杀后标记死亡、队伍仍在",
		"dead=%s alive=%d" % [str(e["dead"]), battle._alive_count()])
	battle.queue_free()
	await get_tree().process_frame

# ---------- C. 单人阵亡 / 治疗 / 复活 ----------

func _test_death_heal_revive() -> void:
	var battle := _make_battle()
	await get_tree().process_frame
	_freeze_waves(battle)
	var t0: Dictionary = battle.turrets[0]
	var t1: Dictionary = battle.turrets[1]
	var max0: int = int(t0["hp_max"])
	var wall_full: int = int(battle.wall_hp)
	# 打到残血再治疗
	battle._damage_turret(t0, max0 - 10)
	_ok(int(t0["hp"]) == 10 and not bool(t0["dead"]), "承伤后血量正确", "hp=%d" % int(t0["hp"]))
	battle._heal_turret(t0, 40)
	_ok(int(t0["hp"]) == 50, "治疗按点数回血且不超上限", "hp=%d" % int(t0["hp"]))
	battle._heal_turret(t0, 99999)
	_ok(int(t0["hp"]) == max0, "治疗封顶在血量上限", "hp=%d max=%d" % [int(t0["hp"]), max0])
	# 打死一名
	battle._damage_turret(t1, int(t1["hp_max"]) + 50)
	_ok(bool(t1["dead"]) and int(t1["hp"]) == 0, "血量归零判定阵亡", "hp=%d dead=%s" % [int(t1["hp"]), str(t1["dead"])])
	_ok(battle._alive_count() == 4 and int(battle.wall_hp) == wall_full - int(t1["hp_max"]),
		"阵亡后聚合血量同步", "alive=%d wall_hp=%d" % [battle._alive_count(), int(battle.wall_hp)])
	_ok(str(t1["hp_label"].text) == "阵亡", "血条标签显示阵亡", str(t1["hp_label"].text))
	# 阵亡后不吃普攻：只跑开火逻辑，避免完整 _process 因场上无怪直接判胜造成假通过。
	var fire_before := float(t1["fire_timer"])
	for i in 120:
		battle._process_fire(DT)
	_ok(absf(float(t1["fire_timer"]) - fire_before) < 0.001, "阵亡英雄停火（fire_timer 不再推进）",
		"before=%.3f after=%.3f" % [fire_before, float(t1["fire_timer"])])
	# 复活
	var revived: bool = battle._revive_one(0.5)
	_ok(revived and not bool(t1["dead"]), "复活拉起阵亡英雄", "dead=%s" % str(t1["dead"]))
	_ok(int(t1["hp"]) == int(round(float(t1["hp_max"]) * 0.5)), "复活回 50% 生命",
		"hp=%d max=%d" % [int(t1["hp"]), int(t1["hp_max"])])
	_ok(battle._alive_count() == 5, "复活后满员", "alive=%d" % battle._alive_count())
	var no_more: bool = battle._revive_one(0.5)
	_ok(not no_more, "无人阵亡时复活不生效")
	battle.queue_free()
	await get_tree().process_frame

# ---------- D. 全灭判负 ----------

func _test_wipe() -> void:
	var battle := _make_battle()
	await get_tree().process_frame
	_freeze_waves(battle)
	var finished := { "done": false, "victory": true }
	battle.battle_finished.connect(func(v: bool, _r: Dictionary):
		finished["done"] = true
		finished["victory"] = v
	)
	for i in battle.turrets.size() - 1:
		battle._kill_turret(battle.turrets[i])
	_ok(not bool(finished["done"]), "还有人活着时不判负", "alive=%d" % battle._alive_count())
	battle._kill_turret(battle.turrets[battle.turrets.size() - 1])
	_ok(bool(finished["done"]) and not bool(finished["victory"]), "5 人全灭即判负",
		"alive=%d victory=%s" % [battle._alive_count(), str(finished["victory"])])
	_ok(int(battle.wall_hp) == 0, "全灭后聚合血量为 0", "wall_hp=%d" % int(battle.wall_hp))
	_ok(battle._all_turrets_dead(), "全灭判定函数一致")
	battle.queue_free()
	await get_tree().process_frame
