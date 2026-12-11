extends Node
## 抽卡系统自检（无头）：
## A. 卡池等级门控 —— Lv1 不出橙及以上，Lv2 出橙，Lv6 出金。
## B. 结构口径 —— 英雄占约 50%、材料占约 50%。
## C. 卡牌口径 —— 蓝紫橙红出 1 张同名整卡；金出 1 片碎片，满 15 片自动合 1 张整卡。
## D. 养成口径 —— 升 1 级 = 1 张同名整卡 + 20 仙元，金币不参与；满 20 级拒绝。
## E. 存档口径 —— v3 旧碎片按 10 片/张折成整卡；金档碎片保留并兑整卡。
## F. UI 口径 —— 抽卡页可实例化，结果页与概率说明页能正常构建。
## 运行：Godot --headless --path <proj> res://scenes/tests/gacha_check.tscn

const DREAM_SCENE := "res://scenes/dreamspirit/dreamspirit.tscn"
const SAMPLE := 3000

var _fails: int = 0

func _ready() -> void:
	await get_tree().process_frame
	var snapshot: Dictionary = GameState.to_dict()
	_test_rates_table()
	await _test_level_gate()
	await _test_structure()
	await _test_cards_and_shards()
	_test_upgrade()
	_test_save_migration()
	await _test_ui()
	# 还原内存态，避免污染调用方
	GameState.from_dict(snapshot)
	print("[gacha] fails=", _fails)
	get_tree().quit(0)

func _ok(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		print("[gacha] PASS ", label, " ", detail)
	else:
		_fails += 1
		print("[gacha] FAIL ", label, " ", detail)

func _reset_state() -> void:
	GameState.ticket = 1000
	GameState.jade = 0
	GameState.essence = 0
	GameState.coin = 0
	GameState.hero_shards = {}
	GameState.hero_cards = {}
	GameState.pool_pulls = 0
	GameState.pity_counter = 0
	GameState.owned_heroes = ["bastet", "hermes", "zhurong"]
	GameState.hero_levels = { "bastet": 1, "hermes": 1, "zhurong": 1 }

func _dream() -> Control:
	var packed: PackedScene = load(DREAM_SCENE)
	return packed.instantiate()

func _first_of_rarity(rarity: int) -> Dictionary:
	for h in DataRegistry.all_heroes():
		if int(h.get("rarity", 1)) == rarity:
			return h
	return {}

# ---------- A. 概率表 ----------

func _test_rates_table() -> void:
	var levels: Array = DataRegistry.balance_at("gacha.levels", [])
	_ok(levels.size() == 6, "卡池共 6 级", "size=%d" % levels.size())
	for i in levels.size():
		var rates: Dictionary = levels[i].get("rarity", {})
		var hero_sum := 0.0
		for k in rates:
			hero_sum += float(rates[k])
		_ok(abs(hero_sum - 50.0) < 0.01, "Lv%d 英雄总概率 50%%" % (i + 1), "sum=%.2f" % hero_sum)
	var mats: Array = DataRegistry.balance_at("gacha.materials", [])
	var mat_sum := 0.0
	for m in mats:
		mat_sum += float(m.get("weight", 0.0))
	_ok(abs(mat_sum - 50.0) < 0.01, "材料总概率 50%", "sum=%.2f" % mat_sum)

# ---------- B. 等级门控 ----------

func _test_level_gate() -> void:
	_reset_state()
	var dream := _dream()
	add_child(dream)
	await get_tree().process_frame

	for level in [1, 2, 6]:
		GameState.pool_pulls = level - 1
		var seen := {}
		for i in SAMPLE:
			var slot: Dictionary = dream.call("_roll_slot")
			if str(slot.get("kind", "")) != "hero":
				seen["mat"] = int(seen.get("mat", 0)) + 1
				continue
			var rar := int((slot.get("hero", {}) as Dictionary).get("rarity", 1))
			seen[rar] = int(seen.get(rar, 0)) + 1
		if level == 1:
			var high := int(seen.get(3, 0)) + int(seen.get(4, 0)) + int(seen.get(5, 0))
			_ok(high == 0, "Lv1 不出橙及以上", "high=%d" % high)
			_ok(int(seen.get(1, 0)) > 0 and int(seen.get(2, 0)) > 0, "Lv1 出蓝紫")
		elif level == 2:
			_ok(int(seen.get(3, 0)) > 0, "Lv2 出橙", "橙=%d" % int(seen.get(3, 0)))
			_ok(int(seen.get(4, 0)) == 0, "Lv2 不出红")
		else:
			_ok(int(seen.get(5, 0)) > 0, "Lv6 出金", "金=%d" % int(seen.get(5, 0)))
		print("[gacha] Lv%d 分布 " % level, seen)
	dream.queue_free()
	await get_tree().process_frame

# ---------- C. 结构比例 ----------

func _test_structure() -> void:
	_reset_state()
	GameState.pool_pulls = 5  # Lv6
	var dream := _dream()
	add_child(dream)
	await get_tree().process_frame
	var hero := 0
	var mat := 0
	for i in SAMPLE:
		var slot: Dictionary = dream.call("_roll_slot")
		if str(slot.get("kind", "")) == "hero":
			hero += 1
		else:
			mat += 1
	var ratio := float(hero) / float(SAMPLE) * 100.0
	_ok(ratio > 45.0 and ratio < 55.0, "英雄占比约 50%", "%.1f%% (hero=%d mat=%d)" % [ratio, hero, mat])
	dream.queue_free()
	await get_tree().process_frame

# ---------- D. 整卡与金档碎片 ----------

func _test_cards_and_shards() -> void:
	_reset_state()
	var dream := _dream()
	add_child(dream)
	await get_tree().process_frame

	var blue: Dictionary = _first_of_rarity(1)
	var blue_id := str(blue.get("id", ""))
	var res_blue: Dictionary = dream.call("_apply_slot", { "kind": "hero", "hero": blue })
	_ok(GameState.hero_cards_of(blue_id) == 1, "蓝档出 1 张整卡", "cards=%d" % GameState.hero_cards_of(blue_id))
	_ok(int(res_blue.get("card", 0)) == 1 and int(res_blue.get("shard", 0)) == 0, "蓝档结果只记整卡")
	_ok(GameState.hero_shards_of(blue_id) == 0, "蓝档不产碎片")

	var gold: Dictionary = _first_of_rarity(5)
	var gold_id := str(gold.get("id", ""))
	var per := GameState.hero_shards_per_card()
	_ok(per == 15, "金档 15 片合 1 张", "per=%d" % per)
	for i in per - 1:
		dream.call("_apply_slot", { "kind": "hero", "hero": gold })
	_ok(GameState.hero_cards_of(gold_id) == 0, "金档未满 15 片不出整卡", "cards=%d" % GameState.hero_cards_of(gold_id))
	_ok(GameState.hero_shards_of(gold_id) == per - 1, "金档碎片累计 %d 片" % (per - 1), "shards=%d" % GameState.hero_shards_of(gold_id))
	var res_gold: Dictionary = dream.call("_apply_slot", { "kind": "hero", "hero": gold })
	_ok(GameState.hero_cards_of(gold_id) == 1, "第 15 片自动合 1 张整卡", "cards=%d" % GameState.hero_cards_of(gold_id))
	_ok(GameState.hero_shards_of(gold_id) == 0, "合成后碎片清零", "shards=%d" % GameState.hero_shards_of(gold_id))
	_ok(int(res_gold.get("made_card", 0)) == 1, "结果页标记合成整卡 ×1")
	_ok(int(res_gold.get("shard_need", 0)) == per, "结果页带 15 片进度口径")
	dream.queue_free()
	await get_tree().process_frame

func _test_upgrade() -> void:
	_reset_state()
	GameState.hero_cards["bastet"] = 1
	GameState.essence = 20
	var r1: Dictionary = GameState.try_upgrade_hero("bastet")
	_ok(bool(r1.get("ok", false)), "整卡+仙元可升级", str(r1.get("reason", "")))
	_ok(GameState.hero_level("bastet") == 2, "升到 2 级", "lv=%d" % GameState.hero_level("bastet"))
	_ok(GameState.hero_cards_of("bastet") == 0, "扣 1 张整卡")
	_ok(GameState.essence == 0, "扣 20 仙元")
	_ok(GameState.coin == 0, "金币未参与")
	var r2: Dictionary = GameState.try_upgrade_hero("bastet")
	_ok(not bool(r2.get("ok", false)), "整卡不足拒绝升级", str(r2.get("reason", "")))
	# 等级上限
	GameState.hero_levels["bastet"] = 20
	GameState.hero_cards["bastet"] = 999
	GameState.essence = 999
	var r3: Dictionary = GameState.try_upgrade_hero("bastet")
	_ok(not bool(r3.get("ok", false)) and str(r3.get("reason", "")).contains("上限"), "20 级封顶", str(r3.get("reason", "")))

# ---------- E. 存档迁移 ----------

func _test_save_migration() -> void:
	_reset_state()
	var gold: Dictionary = _first_of_rarity(5)
	var gold_id := str(gold.get("id", ""))
	var d: Dictionary = GameState.to_dict()
	d["save_version"] = 3
	d["hero_shards"] = { "bastet": 25, gold_id: 20 }
	d.erase("hero_cards")
	GameState.from_dict(d)
	_ok(GameState.hero_cards_of("bastet") == 2, "v3 旧碎片 25 片折 2 张整卡", "cards=%d" % GameState.hero_cards_of("bastet"))
	_ok(GameState.hero_shards_of("bastet") == 0, "非金档旧碎片不残留")
	_ok(GameState.hero_cards_of(gold_id) == 1, "金档 20 片兑 1 张整卡", "cards=%d" % GameState.hero_cards_of(gold_id))
	_ok(GameState.hero_shards_of(gold_id) == 5, "金档余 5 片保留", "shards=%d" % GameState.hero_shards_of(gold_id))

# ---------- F. UI ----------

func _test_ui() -> void:
	_reset_state()
	var dream := _dream()
	add_child(dream)
	await get_tree().process_frame
	var pool_label: Label = dream.get("_pool_label")
	_ok(is_instance_valid(pool_label) and pool_label.text.contains("卡池 Lv."), "抽卡页卡池等级显示", pool_label.text if is_instance_valid(pool_label) else "null")

	GameState.ticket = 100
	var applied: Array = dream.call("_pull_slots", 10)
	_ok(applied.size() == 10, "十连返回 10 条结果", "size=%d" % applied.size())
	var card_hits := 0
	var shard_hits := 0
	for r in applied:
		if str(r.get("kind", "")) != "hero":
			continue
		if int(r.get("card", 0)) > 0:
			card_hits += 1
		if int(r.get("shard", 0)) > 0:
			shard_hits += 1
	_ok(card_hits + shard_hits == _hero_count(applied), "每条英雄结果都带整卡或碎片", "card=%d shard=%d" % [card_hits, shard_hits])
	dream.call("_show_result", applied, 10)
	await get_tree().process_frame
	var overlay: Control = dream.get("_overlay")
	_ok(is_instance_valid(overlay) and overlay.get_child_count() > 0, "结果页可构建")
	dream.call("_clear_overlay")
	dream.call("_open_probability")
	await get_tree().process_frame
	overlay = dream.get("_overlay")
	_ok(is_instance_valid(overlay) and overlay.get_child_count() > 0, "概率说明页可构建")
	dream.call("_clear_overlay")
	_ok(GameState.pool_pulls == 10, "抽 10 次累计 10 抽", "pulls=%d" % GameState.pool_pulls)
	dream.queue_free()
	await get_tree().process_frame

func _hero_count(applied: Array) -> int:
	var n := 0
	for r in applied:
		if str(r.get("kind", "")) == "hero":
			n += 1
	return n
