extends Node
## 英雄详情里程碑展示自检（无头）：
## 打开萌仙页 → 构建孙悟空详情 → 检查详情面板出现 6 档里程碑文本与解锁标记。
## 运行：Godot --headless --path <proj> res://scenes/tests/milestone_ui_check.tscn

const PAGE_SCENE := "res://scenes/dreamspirit/dreamspirit.tscn"

var _fails: int = 0

func _ready() -> void:
	await get_tree().process_frame
	GameState.debug_reset_to_default()
	GameState.hero_levels["sunwukong"] = 10
	var page: Node = load(PAGE_SCENE).instantiate()
	add_child(page)
	await get_tree().process_frame
	page._show_detail("sunwukong")
	await get_tree().process_frame

	var texts: Array = []
	for c in page._detail_box.get_children():
		if c is Label:
			texts.append(String(c.text))
	var joined := "\n".join(texts)

	_ok(joined.contains("里程碑"), "详情页出现里程碑标题")
	_ok(joined.contains("Lv.5") and joined.contains("Lv.30"), "6 档等级全部列出")
	_ok(joined.contains("一棒扫两人"), "Lv.10 普攻强化文案正确")
	_ok(joined.contains("金箍圈"), "Lv.20 挂件名正确")
	_ok(joined.contains("如意·千钧"), "Lv.30 档标题正确")

	# 等级 10：前两档已解锁（亮色），Lv.15 起灰显。
	var dim_count := 0
	for c in page._detail_box.get_children():
		if c is Label and String(c.text).begins_with("Lv."):
			if c.modulate.r < 0.7:
				dim_count += 1
	_ok(dim_count == 4, "Lv.10 时后 4 档灰显", "dim=%d" % dim_count)

	print("[msui] fails=", _fails)
	get_tree().quit(0)

func _ok(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		print("[msui] PASS ", label, " ", detail)
	else:
		_fails += 1
		print("[msui] FAIL ", label, " ", detail)
