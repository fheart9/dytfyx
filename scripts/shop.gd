extends Control
## 商店界面占位
## 阶段2 实现：钻石/金币商品、体力补给、礼包与充值入口（内购需平台资质）。

const MAIN_SCENE := "res://scenes/main/main.tscn"

func _ready() -> void:
	var title := Label.new()
	title.text = "商店（待开发）"
	title.position = Vector2(0, 200)
	title.size = Vector2(720, 48)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	add_child(title)

	var back := Button.new()
	back.text = "返回主城"
	back.position = Vector2(200, 320)
	back.size = Vector2(320, 70)
	back.add_theme_font_size_override("font_size", 22)
	back.pressed.connect(func(): get_tree().change_scene_to_file(MAIN_SCENE))
	add_child(back)
