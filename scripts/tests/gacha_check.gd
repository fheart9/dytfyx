extends Node
## 抽卡系统自检（无头）：
## A. 卡池等级门控 —— Lv1 不出橙及以上，Lv2 出橙，Lv6 出金。
## B. 结构口径 —— 英雄占约 50%、材料占约 50%。
## C. 卡牌口径 —— 蓝紫橙红出 1 张同名整卡；金出 1 片碎片，满 15 片自动合 1 张整卡。
## D. 养成口径 —— 升级按档位吃同名整卡：1-4 级 10 张、5-9 级 30、10-14 级 50、15-19 级 90、20-24 级 120，仙元同档；满 25 级拒绝。
## E. 存档口径 —— v3 旧碎片按 10 片/张折成整卡；金档碎片保留并兑整卡。
## F. UI 口径 —— 抽卡页可实例化，结果页与概率说明页能正常构建。
## H. 卡片进度口径 —— 萌仙页卡片显示等级徽章 + 整卡进度条（持有/所需），满级显示 MAX。
## G. 弹窗口径 —— 弹窗内无吞点击节点；触摸/鼠标/「关闭」按钮三路都能关；返回按钮在顶栏左侧。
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
	await _test_overlay_close()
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
	# 职业仙元清零：debug 预设会把 5 种职业仙元拉满 99999，会掩盖「先职业后通用」的扣费断言。
	for k in GameState.class_essence.keys():
		GameState.class_essence[k] = 0
	# 分档消耗表：1-4 级 10 张、5-9 级 30、10-14 级 50、15-19 级 90、20-24 级 120、25-29 级 150；仙元按同档同步。
	var tiers := { 1: 10, 4: 10, 5: 30, 9: 30, 10: 50, 14: 50, 15: 90, 19: 90, 20: 120, 24: 120, 25: 150, 29: 150 }
	for lv in tiers.keys():
		GameState.hero_levels["bastet"] = int(lv)
		var c: Dictionary = GameState.hero_upgrade_cost("bastet")
		_ok(int(c["card"]) == int(tiers[lv]) and int(c["essence"]) == int(tiers[lv]),
			"Lv.%d 按档位 %d 张整卡 / %d 仙元" % [int(lv), int(tiers[lv]), int(tiers[lv])],
			"card=%d essence=%d" % [int(c["card"]), int(c["essence"])])
	# 1 级升 2 级：扣 10 张整卡 + 10 仙元
	GameState.hero_levels["bastet"] = 1
	GameState.hero_cards["bastet"] = 10
	GameState.essence = 10
	var r1: Dictionary = GameState.try_upgrade_hero("bastet")
	_ok(bool(r1.get("ok", false)), "整卡+仙元可升级", str(r1.get("reason", "")))
	_ok(GameState.hero_level("bastet") == 2, "升到 2 级", "lv=%d" % GameState.hero_level("bastet"))
	_ok(GameState.hero_cards_of("bastet") == 0, "扣 10 张整卡", "cards=%d" % GameState.hero_cards_of("bastet"))
	_ok(GameState.essence == 0, "扣 10 仙元", "essence=%d" % GameState.essence)
	_ok(GameState.coin == 0, "金币未参与")
	var r2: Dictionary = GameState.try_upgrade_hero("bastet")
	_ok(not bool(r2.get("ok", false)), "整卡不足拒绝升级", str(r2.get("reason", "")))
	# 仙元不足时整卡要回滚
	GameState.hero_levels["bastet"] = 5
	GameState.hero_cards["bastet"] = 30
	GameState.essence = 5
	var r3: Dictionary = GameState.try_upgrade_hero("bastet")
	_ok(not bool(r3.get("ok", false)), "仙元不足拒绝升级", str(r3.get("reason", "")))
	_ok(GameState.hero_cards_of("bastet") == 30, "仙元不足回滚整卡", "cards=%d" % GameState.hero_cards_of("bastet"))
	# 职业仙元（v5）：优先扣本职业，不足用通用 1:1 补，合计不足则拒绝且不动整卡。
	GameState.hero_levels["bastet"] = 1
	GameState.hero_cards["bastet"] = 10
	GameState.class_essence["warrior"] = 10
	GameState.essence = 10
	var rj4: Dictionary = GameState.try_upgrade_hero("bastet")
	_ok(bool(rj4.get("ok", false)), "本职业仙元可独立升级", str(rj4.get("reason", "")))
	_ok(GameState.class_essence_of("warrior") == 0 and GameState.essence == 10,
		"优先扣本职业仙元，通用不动",
		"class=%d generic=%d" % [GameState.class_essence_of("warrior"), GameState.essence])

	GameState.hero_levels["bastet"] = 1
	GameState.hero_cards["bastet"] = 10
	GameState.class_essence["warrior"] = 3
	GameState.essence = 10
	var rj5: Dictionary = GameState.try_upgrade_hero("bastet")
	_ok(bool(rj5.get("ok", false)), "职业不足时通用补齐", str(rj5.get("reason", "")))
	_ok(GameState.class_essence_of("warrior") == 0 and GameState.essence == 3,
		"通用 1:1 补足差额",
		"class=%d generic=%d" % [GameState.class_essence_of("warrior"), GameState.essence])

	GameState.hero_levels["bastet"] = 1
	GameState.hero_cards["bastet"] = 10
	GameState.class_essence["warrior"] = 3
	GameState.essence = 3
	var rj6: Dictionary = GameState.try_upgrade_hero("bastet")
	_ok(not bool(rj6.get("ok", false)), "职业+通用合计不足拒绝升级", str(rj6.get("reason", "")))
	_ok(GameState.hero_cards_of("bastet") == 10, "拒绝时整卡不扣", "cards=%d" % GameState.hero_cards_of("bastet"))
	# 卡片进度条口径：持有 / 升下一级所需
	GameState.hero_levels["bastet"] = 1
	GameState.hero_cards["bastet"] = 7
	var p1: Dictionary = GameState.hero_card_progress("bastet")
	_ok(int(p1["have"]) == 7 and int(p1["need"]) == 10 and not bool(p1["capped"]), "Lv.1 进度 7/10",
		"have=%d need=%d" % [int(p1["have"]), int(p1["need"])])
	_ok(absf(float(p1["ratio"]) - 0.7) < 0.001, "进度条比例 0.7", "ratio=%.3f" % float(p1["ratio"]))
	GameState.hero_levels["bastet"] = 8
	var p2: Dictionary = GameState.hero_card_progress("bastet")
	_ok(int(p2["need"]) == 30 and absf(float(p2["ratio"]) - 7.0 / 30.0) < 0.001, "Lv.8 需求 30 张",
		"need=%d ratio=%.3f" % [int(p2["need"]), float(p2["ratio"])])
	GameState.hero_levels["bastet"] = GameState.hero_level_cap()
	var p3: Dictionary = GameState.hero_card_progress("bastet")
	_ok(bool(p3["capped"]) and float(p3["ratio"]) >= 1.0, "满级进度条封顶",
		"cap=%d ratio=%.2f" % [GameState.hero_level_cap(), float(p3["ratio"])])
	# 等级上限（30 级）
	GameState.hero_cards["bastet"] = 999
	GameState.essence = 999
	var r4: Dictionary = GameState.try_upgrade_hero("bastet")
	_ok(not bool(r4.get("ok", false)) and str(r4.get("reason", "")).contains("上限"), "30 级封顶",
		"cap=%d %s" % [GameState.hero_level_cap(), str(r4.get("reason", ""))])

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

	# v5→v6：普罗米修斯旧档迁移到河伯，持有/等级/整卡/碎片/编队都不丢。
	var d6: Dictionary = GameState.to_dict()
	d6["save_version"] = 5
	d6["owned_heroes"] = ["prometheus"]
	d6["team"] = ["prometheus"]
	d6["hero_levels"] = {"prometheus": 7}
	d6["hero_cards"] = {"prometheus": 9}
	d6["hero_shards"] = {"prometheus": 3}
	d6["lineup_slots"] = [["prometheus"], [], [], []]
	GameState.from_dict(d6)
	_ok(GameState.owned_heroes.has("hebo") and not GameState.owned_heroes.has("prometheus"),
		"v5 旧档普罗米修斯转河伯", str(GameState.owned_heroes))
	_ok(GameState.team.has("hebo") and not GameState.team.has("prometheus"),
		"旧队伍同步转河伯", str(GameState.team))
	_ok(GameState.hero_level("hebo") == 7, "旧等级保留", "lv=%d" % GameState.hero_level("hebo"))
	_ok(GameState.hero_cards_of("hebo") == 9, "旧整卡保留", "cards=%d" % GameState.hero_cards_of("hebo"))
	_ok(GameState.hero_shards_of("hebo") == 3, "旧碎片保留", "shards=%d" % GameState.hero_shards_of("hebo"))
	_ok(GameState.lineup_slots[0].has("hebo") and not GameState.lineup_slots[0].has("prometheus"),
		"旧编队槽同步转河伯", str(GameState.lineup_slots[0]))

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

# ---------- G. 弹窗关闭（点空白 / 点关闭按钮 / 返回按钮位置） ----------

func _test_overlay_close() -> void:
	_reset_state()
	GameState.ticket = 100
	var dream := _dream()
	add_child(dream)
	await get_tree().process_frame
	await get_tree().process_frame

	var back_btn := _find_button(dream, "返回主城")
	_ok(back_btn != null, "G 有「返回主城」按钮")
	if back_btn != null:
		var back_x := back_btn.get_global_rect().position.x
		_ok(back_x < 200.0, "G 返回按钮在顶栏左侧", "x=%.0f" % back_x)

	var applied: Array = dream.call("_pull_slots", 10)
	dream.call("_show_result", applied, 10)
	await get_tree().process_frame
	var overlay: Control = dream.get("_overlay")
	_ok(is_instance_valid(overlay), "G 结果弹窗已挂载")

	var dim: ColorRect = overlay.get_child(0)
	_ok(dim.mouse_filter == Control.MOUSE_FILTER_STOP, "G 全屏遮罩接管点击")
	_ok(not dim.gui_input.get_connections().is_empty(), "G 遮罩已连关闭回调")
	var center: CenterContainer = overlay.get_child(1)
	var panel: PanelContainer = center.get_child(0)
	_ok(panel.mouse_filter == Control.MOUSE_FILTER_STOP, "G 弹窗本体接管点击")
	_ok(not panel.gui_input.get_connections().is_empty(), "G 弹窗本体已连关闭回调")
	var vbox: VBoxContainer = panel.get_child(0)
	_ok(vbox.mouse_filter == Control.MOUSE_FILTER_IGNORE, "G 弹窗容器不吞点击")
	_ok(_find_button(panel, "关闭") != null, "G 有「关闭」按钮")

	# 弹窗内除按钮外不得有节点吞点击，否则"点空白"必然没反应
	var blockers := _blockers(panel)
	_ok(blockers.is_empty(), "G 弹窗内无吞点击的节点", str(blockers))

	# 关闭回调（触摸事件）
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	dream.call("_on_dim_input", touch)
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(not is_instance_valid(overlay), "G 触摸事件可关闭弹窗")

	# 关闭回调（鼠标事件）
	dream.call("_show_result", applied, 10)
	await get_tree().process_frame
	overlay = dream.get("_overlay")
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = true
	dream.call("_on_dim_input", mb)
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(not is_instance_valid(overlay), "G 鼠标事件可关闭弹窗")

	# 「关闭」按钮
	dream.call("_show_result", applied, 10)
	await get_tree().process_frame
	overlay = dream.get("_overlay")
	var close_btn := _find_button(overlay, "关闭")
	_ok(close_btn != null, "G 关闭按钮可定位")
	if close_btn != null:
		close_btn.emit_signal("pressed")
		await get_tree().process_frame
		await get_tree().process_frame
		_ok(not is_instance_valid(overlay), "G 点「关闭」按钮可关闭")

	# 概率说明页同样可关
	dream.call("_open_probability")
	await get_tree().process_frame
	var prob: Control = dream.get("_overlay")
	var prob_panel: PanelContainer = prob.get_child(1).get_child(0)
	_ok(_blockers(prob_panel).is_empty(), "G 概率页无吞点击节点", str(_blockers(prob_panel)))
	dream.call("_on_dim_input", touch)
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(not is_instance_valid(prob), "G 概率页可关闭")

	dream.queue_free()
	await get_tree().process_frame

func _blockers(root: Node) -> Array:
	var out: Array = []
	for child in root.get_children():
		var c := child as Control
		if c == null:
			continue
		if not (c is Button) and c.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			out.append(String(c.name) + ":" + str(c.get_class()))
		out.append_array(_blockers(c))
	return out

func _find_button(node: Node, needle: String) -> Button:
	for child in node.get_children():
		if child is Button and (child as Button).text.contains(needle):
			return child
		var found: Button = _find_button(child, needle)
		if found != null:
			return found
	return null
