extends Node
## 暂停面板「退出确认」弹窗点击自检（无头）。
## 目的：锁定三条口径 —— ①全屏层必须真正撑满视口（anchors 只设不设 offsets 会得到 0×0）；
## ②确认框不得被重复叠加；③确认框内「取消 / 确认退出」必须能接住点击。
## 运行：Godot --headless --path <proj> res://scenes/tests/pause_dlg_check.tscn

const BATTLE_SCENE := "res://scenes/battle/battle.tscn"
const TEAM: Array[String] = ["bastet", "hermes", "zhurong", "loki", "jiangziya"]

var _fails: int = 0
var _best: Control = null

func _ready() -> void:
	# 无头窗口默认尺寸与游戏视口不一致，会让人误判锚点尺寸；先对齐 720×1280。
	get_window().size = Vector2i(720, 1280)
	await get_tree().process_frame
	await get_tree().process_frame
	print("[pdc] viewport=", str(get_viewport().get_visible_rect().size))
	await _run()
	print("[pdc] fails=", _fails)
	get_tree().quit(0)

func _ok(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		print("[pdc] PASS ", label, " ", detail)
	else:
		_fails += 1
		print("[pdc] FAIL ", label, " ", detail)

func _make_battle() -> Node:
	GameState.debug_reset_to_default()
	GameState.team = TEAM.duplicate()
	GameState.stage_progress = 1
	var battle: Node = load(BATTLE_SCENE).instantiate()
	add_child(battle)
	battle.perf_silent = true
	battle.auto_replay = true
	battle.show_floats = false
	return battle

func _dump(node: Node, depth: int, lines: Array) -> void:
	if node is Control:
		var c := node as Control
		lines.append("%s%s(%s) rect=%s filter=%d vis=%s" % [
			"  ".repeat(depth), c.name, c.get_class(), str(c.get_global_rect()),
			int(c.mouse_filter), str(c.visible)])
	for ch in node.get_children():
		_dump(ch, depth + 1, lines)

func _find_button(root: Node, text: String) -> Button:
	if root is Button and (root as Button).text == text:
		return root as Button
	for ch in root.get_children():
		var r := _find_button(ch, text)
		if r != null:
			return r
	return null

func _collect_buttons(root: Node, text: String, out: Array) -> void:
	if root is Button and (root as Button).text == text:
		out.append(root)
	for ch in root.get_children():
		_collect_buttons(ch, text, out)

## 前序遍历记录最后一个命中点、且会接收鼠标事件的 Control（近似绘制最上层）。
func _scan(node: Node, pos: Vector2) -> void:
	if node is Control:
		var c := node as Control
		if c.visible and c.mouse_filter != Control.MOUSE_FILTER_IGNORE and c.get_global_rect().has_point(pos):
			_best = c
	for ch in node.get_children():
		_scan(ch, pos)

func _click_at(pos: Vector2) -> void:
	var vp := get_viewport()
	var move := InputEventMouseMotion.new()
	move.position = pos
	move.global_position = pos
	vp.push_input(move)
	await get_tree().process_frame
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.button_mask = MOUSE_BUTTON_MASK_LEFT
	down.pressed = true
	down.position = pos
	down.global_position = pos
	vp.push_input(down)
	await get_tree().process_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = pos
	up.global_position = pos
	vp.push_input(up)
	await get_tree().process_frame
	await get_tree().process_frame

## 把按钮原有槽全部断开，换成计数回调，避免真的切场景/释放弹窗干扰断言。
func _count_press(btn: Button) -> Dictionary:
	var fired := { "n": 0 }
	for c in btn.pressed.get_connections():
		btn.pressed.disconnect(c["callable"])
	btn.pressed.connect(func(): fired["n"] += 1)
	return fired

func _run() -> void:
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var battle := _make_battle()
	await get_tree().process_frame
	await get_tree().process_frame

	# 1. 暂停面板
	battle.call("_open_pause")
	await get_tree().process_frame
	await get_tree().process_frame
	var panel: Control = battle.get("_pause_panel")
	_ok(panel != null and is_instance_valid(panel), "暂停面板已创建")
	if panel == null:
		return
	_ok(panel.size == vp_size, "暂停面板撑满视口", "size=%s vp=%s" % [str(panel.size), str(vp_size)])

	var exit_btn := _find_button(panel, "退出")
	_ok(exit_btn != null, "找到「退出」按钮")
	if exit_btn == null:
		return

	# 2. 点「退出」应弹出确认框
	await _click_at(exit_btn.get_global_rect().get_center())
	await get_tree().process_frame
	var dlg: Control = battle.get("_exit_dlg")
	_ok(dlg != null and is_instance_valid(dlg), "点击「退出」后弹出确认框")
	if dlg == null:
		return
	_ok(dlg.size == vp_size, "确认框层撑满视口", "size=%s" % str(dlg.size))

	var ok_btns: Array = []
	_collect_buttons(panel, "确认退出", ok_btns)
	_ok(ok_btns.size() == 1, "确认框只有一层", "n=%d" % ok_btns.size())

	# 3. 重复调用不得叠第二层
	battle.call("_confirm_exit_dialog")
	await get_tree().process_frame
	ok_btns.clear()
	_collect_buttons(panel, "确认退出", ok_btns)
	_ok(ok_btns.size() == 1, "重复调用仍只有一层", "n=%d" % ok_btns.size())

	# 4. 「确认退出」点击
	var ok_btn := ok_btns[0] as Button
	var ok_c := ok_btn.get_global_rect().get_center()
	_best = null
	_scan(battle, ok_c)
	_ok(_best == ok_btn, "「确认退出」是该点最上层控件",
		"top=%s" % (_best.name if _best != null else "null"))
	var fired_ok := _count_press(ok_btn)
	await _click_at(ok_c)
	_ok(int(fired_ok["n"]) >= 1, "点击「确认退出」触发 pressed", "fired=%d" % int(fired_ok["n"]))

	# 5. 「取消」点击
	var cancel_btn := _find_button(panel, "取消")
	_ok(cancel_btn != null, "找到「取消」按钮")
	if cancel_btn == null:
		return
	var cancel_c := cancel_btn.get_global_rect().get_center()
	_best = null
	_scan(battle, cancel_c)
	_ok(_best == cancel_btn, "「取消」是该点最上层控件",
		"top=%s" % (_best.name if _best != null else "null"))
	var fired_cancel := _count_press(cancel_btn)
	await _click_at(cancel_c)
	_ok(int(fired_cancel["n"]) >= 1, "点击「取消」触发 pressed", "fired=%d" % int(fired_cancel["n"]))

	# 6. 面板层级 dump（排障用）
	var lines: Array = []
	_dump(panel, 0, lines)
	print("[pdc] --- 暂停面板结构 ---")
	for l in lines:
		print("[pdc] ", l)
