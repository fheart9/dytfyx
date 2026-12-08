extends Node
## 8.7 拆件小人无头探针：验证孙悟空 rig 的素材、三层动画、事件帧与 FirePoint。
## 运行：Godot --headless --path <proj> res://scenes/tests/hero_rig_check.tscn
## 输出以 [rig-probe] 开头；任一项失败则退出码为 1。

const HeroRig = preload("res://scripts/ui/hero_rig.gd")

var _fails: int = 0

func _check(ok: bool, label: String, extra: String = "") -> void:
	print("[rig-probe] ", "PASS " if ok else "FAIL ", label, (" " + extra) if extra != "" else "")
	if not ok:
		_fails += 1

func _ready() -> void:
	await get_tree().process_frame
	var rig = HeroRig.new()
	add_child(rig)
	await get_tree().process_frame

	_check(rig.is_available(), "素材与节点装配可用")
	if not rig.is_available():
		_finish()
		return

	# 层级：Body → Head / Arm → Weapon → FirePoint
	_check(rig.body != null and rig.body.get_child_count() >= 2, "Body 下挂 Head/Arm")
	_check(rig.arm != null and rig.arm.get_parent() == rig.body, "Arm 父节点是 Body")
	_check(rig.weapon != null and rig.weapon.get_parent() == rig.arm, "Weapon 父节点是 Arm（武器随手臂动）")
	_check(rig.fire_point != null and rig.fire_point.get_parent() == rig.weapon, "FirePoint 挂在武器上")

	var list: PackedStringArray = rig.anim.get_animation_list()
	_check(list.has("idle") and list.has("attack") and list.has("skill_cast"), "三段动画齐备", str(list))
	_check(is_equal_approx(rig.anim.get_animation("idle").length, 2.0), "idle 时长 2.0s")
	_check(is_equal_approx(rig.anim.get_animation("attack").length, 0.3), "attack 时长 0.30s")
	_check(is_equal_approx(rig.anim.get_animation("skill_cast").length, 0.6), "skill 时长 0.60s")

	# FirePoint 应在角色右上方（棒尖），不是脚下原点
	var fp: Vector2 = rig.fire_point_global()
	_check(fp.distance_to(rig.global_position) > 10.0, "FirePoint 偏离脚下原点", str(fp))

	# 普攻：事件帧 + 收招回待机
	var got_attack := [false]
	rig.attack_frame.connect(func(): got_attack[0] = true)
	rig.play_attack()
	_check(rig.anim.current_animation == "attack", "播放 attack")
	await get_tree().create_timer(0.16).timeout
	_check(got_attack[0], "attack 方法轨道事件触发")
	await get_tree().create_timer(0.4).timeout
	_check(rig.anim.current_animation == "idle", "attack 结束自动回待机", rig.anim.current_animation)

	# 技能：释放帧事件 + 收招回待机
	var got_skill := [false]
	rig.skill_frame.connect(func(): got_skill[0] = true)
	rig.play_skill()
	_check(rig.anim.current_animation == "skill_cast", "播放 skill_cast")
	await get_tree().create_timer(0.4).timeout
	_check(got_skill[0], "skill 方法轨道事件触发")
	await get_tree().create_timer(0.4).timeout
	_check(rig.anim.current_animation == "idle", "技能结束自动回待机", rig.anim.current_animation)

	_finish()

func _finish() -> void:
	print("[rig-probe] fails=", _fails)
	get_tree().quit(0 if _fails == 0 else 1)