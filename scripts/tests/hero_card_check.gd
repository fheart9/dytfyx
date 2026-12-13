extends Node
## 萌仙页卡片自检（无头）：
## A. 卡片结构 —— 每张卡都有等级徽章 Label + 整卡进度条 ProgressBar + 条上数值 Label。
## B. 进度口径 —— 进度条文本 = 「持有同名整卡 / 升下一级所需」，满级显示 MAX。
## C. 版式回退 —— 25 名英雄全部走统一版式（不再有仅悟空的试点分支）。
## 运行：Godot --headless --path <proj> res://scenes/tests/hero_card_check.tscn

const HEROES_SCENE := "res://scenes/heroes/heroes.tscn"

var _fails: int = 0

func _ready() -> void:
	await get_tree().process_frame
	var snapshot: Dictionary = GameState.to_dict()
	await _test_cards()
	GameState.from_dict(snapshot)
	print("[hero_card] fails=", _fails)
	get_tree().quit(0)

func _ok(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		print("[hero_card] PASS ", label, " ", detail)
	else:
		_fails += 1
		print("[hero_card] FAIL ", label, " ", detail)

func _find_grid(node: Node) -> GridContainer:
	if node is GridContainer:
		return node as GridContainer
	for child in node.get_children():
		var hit := _find_grid(child)
		if hit != null:
			return hit
	return null

func _collect_bars(node: Node, out: Array) -> void:
	if node is ProgressBar:
		out.append(node)
	for child in node.get_children():
		_collect_bars(child, out)

## 收集仍会吃掉鼠标的装饰 Control（Button 本身要可点，跳过）。
func _collect_blockers(node: Node, out: Array) -> void:
	for child in node.get_children():
		if child is Button:
			continue
		if child is Control and (child as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
			out.append(child)
		_collect_blockers(child, out)

func _collect_labels(node: Node, out: Array) -> void:
	if node is Label:
		out.append(node)
	for child in node.get_children():
		_collect_labels(child, out)

func _test_cards() -> void:
	# 造一组可预期的持有量：1 级 7 张（需求 10）、8 级 7 张（需求 30）、满级 25 级。
	GameState.hero_levels["bastet"] = 1
	GameState.hero_cards["bastet"] = 7
	GameState.hero_levels["hermes"] = 8
	GameState.hero_cards["hermes"] = 7
	GameState.hero_levels["zhurong"] = GameState.hero_level_cap()
	GameState.hero_cards["zhurong"] = 0

	var packed: PackedScene = load(HEROES_SCENE)
	var page: Control = packed.instantiate()
	add_child(page)
	await get_tree().process_frame
	await get_tree().process_frame

	var grid := _find_grid(page)
	_ok(grid != null, "萌仙页有英雄网格")
	if grid == null:
		page.queue_free()
		return

	var cards := grid.get_children()
	_ok(cards.size() == 25, "卡片数量 25", "n=%d" % cards.size())

	var seen := {}
	var bad_structure := 0
	var bad_text := 0
	for node in cards:
		var card: Control = node
		var hid := str(card.get_meta("hero_id", ""))
		seen[hid] = true
		var bars: Array = []
		_collect_bars(card, bars)
		var labels: Array = []
		_collect_labels(card, labels)
		if bars.size() != 1:
			bad_structure += 1
			continue
		var bar: ProgressBar = bars[0]
		var prog := GameState.hero_card_progress(hid)
		var want := "MAX" if bool(prog["capped"]) else "%d/%d" % [int(prog["have"]), int(prog["need"])]
		var got := ""
		for lb in labels:
			var l: Label = lb
			if l.get_parent() == bar:
				got = l.text
				break
		if got != want:
			bad_text += 1
			print("[hero_card] 文本不符 ", hid, " got=", got, " want=", want)
		# 等级徽章：卡片里应有等于当前等级的纯数字 Label。
		var lv := GameState.hero_level(hid)
		var has_lv := false
		for lb in labels:
			var l2: Label = lb
			if l2.text == str(lv):
				has_lv = true
				break
		if not has_lv:
			bad_structure += 1
			print("[hero_card] 缺等级徽章 ", hid, " lv=", lv)

	_ok(bad_structure == 0, "每张卡都有等级徽章 + 1 条整卡进度条", "bad=%d" % bad_structure)
	_ok(bad_text == 0, "进度条文本 = 持有/所需（满级 MAX）", "bad=%d" % bad_text)
	_ok(seen.size() == 25, "25 名英雄都有卡片", "n=%d" % seen.size())

	# 点卡片任意装饰区都应落到卡片本体（否则详情页入口点不开）。
	var bad_filter := 0
	for node in cards:
		var blockers: Array = []
		_collect_blockers(node, blockers)
		if not blockers.is_empty():
			bad_filter += 1
			print("[hero_card] 卡片有拦截层 ", node.get_meta("hero_id", ""), " n=", blockers.size())
	_ok(bad_filter == 0, "卡片装饰层鼠标穿透，仅按钮可点", "bad=%d" % bad_filter)

	# 抽查三张卡的预期口径
	_ok(_card_bar_text(grid, "bastet") == "7/10", "巴斯泰特 Lv.1 显示 7/10", _card_bar_text(grid, "bastet"))
	_ok(_card_bar_text(grid, "hermes") == "7/30", "赫尔墨斯 Lv.8 显示 7/30", _card_bar_text(grid, "hermes"))
	_ok(_card_bar_text(grid, "zhurong") == "MAX", "祝融满级显示 MAX", _card_bar_text(grid, "zhurong"))

	page.queue_free()
	await get_tree().process_frame

func _card_bar_text(grid: GridContainer, hid: String) -> String:
	for node in grid.get_children():
		var card: Control = node
		if str(card.get_meta("hero_id", "")) != hid:
			continue
		var bars: Array = []
		_collect_bars(card, bars)
		if bars.is_empty():
			return "<no bar>"
		var bar: ProgressBar = bars[0]
		for lb in bar.get_children():
			if lb is Label:
				return (lb as Label).text
	return "<no card>"
