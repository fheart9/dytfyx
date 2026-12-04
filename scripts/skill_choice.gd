extends Control
## 局内技能三选一弹窗（Roguelike 构筑）。
## 暂停战斗树后弹出，选择一项技能并回调战斗场景继续。

var _on_picked: Callable = Callable()
var _options: Array = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func setup(options: Array, on_picked: Callable) -> void:
	_options = options
	_on_picked = on_picked
	_build_ui()

func _build_ui() -> void:
	var mask := ColorRect.new()
	mask.color = Color(0.05, 0.05, 0.15, 0.65)
	mask.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(mask)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(560, 0)
	box.add_theme_constant_override("separation", 16)
	center.add_child(box)

	var title := Label.new()
	title.text = "✨ 习得神通（三选一）"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	box.add_child(title)

	for opt in _options:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(560, 92)
		btn.text = "%s  %s　·　%s\n%s" % [
			String(opt.get("emoji", "✦")),
			String(opt.get("name", "")),
			String(opt.get("tag", "")),
			String(opt.get("desc", ""))
		]
		btn.add_theme_font_size_override("font_size", 18)
		btn.pressed.connect(_on_choose.bind(String(opt.get("id", ""))))
		box.add_child(btn)

func _on_choose(skill_id: String) -> void:
	if _on_picked.is_valid():
		_on_picked.call(skill_id)
	queue_free()
