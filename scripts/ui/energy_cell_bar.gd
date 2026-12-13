extends Control
## 英雄脚下灵力格条：按格绘制，消耗/回满过程中逐格变化。
## 只负责显示；实际攻击门槛由 battle.gd 的 exhausted 控制。

var cells: int = 0
var max_cells: int = 1
var exhausted: bool = false
var _last_key: String = ""

func set_values(c: int, m: int, ex: bool) -> void:
	m = maxi(1, m)
	c = clampi(c, 0, m)
	var key := "%d/%d/%s" % [c, m, str(ex)]
	if key == _last_key:
		return
	_last_key = key
	cells = c
	max_cells = m
	exhausted = ex
	queue_redraw()

func _draw() -> void:
	var gap := 1.0 if max_cells <= 10 else 0.6
	var cw := (size.x - gap * float(max_cells - 1)) / float(max_cells)
	cw = maxf(1.0, cw)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.08, 0.12, 0.88), true)
	var filled := Color(0.30, 0.88, 1.0) if not exhausted else Color(1.0, 0.62, 0.25)
	var empty := Color(0.20, 0.26, 0.36, 0.95)
	for i in max_cells:
		var x := float(i) * (cw + gap)
		var r := Rect2(Vector2(x, 1.0), Vector2(cw, size.y - 2.0))
		draw_rect(r, filled if i < cells else empty, true)
	var border := Color(1.0, 0.62, 0.25, 0.85) if exhausted else Color(0.55, 0.78, 0.95, 0.45)
	draw_rect(Rect2(Vector2.ZERO, size), border, false, 1.0)
