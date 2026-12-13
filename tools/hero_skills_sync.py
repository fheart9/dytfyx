# -*- coding: utf-8 -*-
"""按《人物技能》定稿同步 heroes.json 的展示文案与档位。

只改「普攻 / 被动 / 技能」的名称、标签、说明、冷却，以及河伯替换、湿婆/阿波罗档位；
战斗 effect / params 原样保留（技能实际结算仍是现有通用模板，避免本轮顺手改平衡）。
"""
import json
import os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
HEROES = os.path.join(ROOT, "scripts", "data", "heroes.json")

# (name, tag, desc)；passive=None 表示 R1 不设被动，直接移除该字段。
SKILLS = {
    # ---------- R1 ----------
    "bastet": {
        "normal": ("猫爪连挠", "连击", "双爪连环撕抓，对单体造成两段伤害（0.6×2）。"),
        "passive": None,
        "skill": ("猫影守护", "守护", "自身减伤 40%，持续 3 秒，并嘲讽最近的 3 只敌人。", 8.0),
    },
    "hermes": {
        "normal": ("羽翼飞刃", "高速", "掷出羽刃，对单体造成 1.0 倍伤害。"),
        "passive": None,
        "skill": ("神行传令", "攻速光环", "全队攻速 +12%。", 10.0),
    },
    "zhurong": {
        "normal": ("火舌", "灼烧", "喷吐火舌，对 1 个敌人造成 1.0 倍伤害。"),
        "passive": None,
        "skill": ("祝融燎原", "灼烧", "半径 80，造成 1.5 倍伤害，并附加每秒 3 点灼烧，持续 2 秒。", 9.0),
    },
    "loki": {
        "normal": ("幻刃", "迷惑", "幻影短刃，对单体造成 0.9 倍伤害。"),
        "passive": None,
        "skill": ("幻术欺诈", "控制", "28% 概率眩晕目标 1.2 秒。", 9.0),
    },
    "jiangziya": {
        "normal": ("打神鞭", "眩晕", "鞭击单体，造成 0.9 倍伤害。"),
        "passive": None,
        "skill": ("打神鞭·定", "回能", "30% 概率眩晕目标 1.2 秒，并为能量最低的队友回复 40 能量。", 9.0),
    },
    # ---------- R2 ----------
    "hercules": {
        "normal": ("重拳", "击退", "重拳轰击单体，造成 1.2 倍伤害，20% 概率击退。"),
        "passive": ("铜皮铁骨", "减伤", "受到的所有伤害 -15%。"),
        "skill": ("裂地重击", "范围", "范围 0.8 倍伤害，附带击退，并回复自身 15% 生命。", 9.0),
    },
    "horus": {
        "normal": ("鹰眼射击", "精准", "对单体造成 1.1 倍伤害。"),
        "passive": ("隼瞳锁定", "穿透", "发射 3 次后，第 4 次攻击穿透。"),
        "skill": ("隼瞳狙击", "穿透", "穿透 1 列，造成 1.15 倍伤害。", 8.0),
    },
    "hebo": {
        "normal": ("水刃", "击退", "挥出水刃，对 2 个敌人各造成 1.0 倍伤害。"),
        "passive": ("顺流", "溅射", "水刃有 30% 概率溅射到 40 范围内随机 1 个敌人。"),
        "skill": ("怒涛", "击退", "向敌人最密集处推出水浪（宽 120、长 300），造成 1.2 倍伤害并击退 60。", 10.0),
    },
    "change": {
        "normal": ("月光", "减速", "月光箭矢，对单体造成 0.9 倍伤害。"),
        "passive": ("清辉", "易伤", "被减速的目标受到伤害 +8%。"),
        "skill": ("月华清辉", "减速", "范围减速 30%，持续 2 秒。", 9.0),
    },
    "kaguya": {
        "normal": ("月矢", "单体", "射出一支月光箭矢，造成 0.9 倍伤害。"),
        "passive": ("月之守护", "护佑", "队友血量低于 40% 时，其受到的伤害 -20%。"),
        "skill": ("月结界", "护盾", "全队获得 60 点护盾，持续 6 秒；护盾期间全队充能速度 +15%。", 10.0),
    },
    # ---------- R3 ----------
    "lijing": {
        "normal": ("玲珑宝塔", "召唤", "在前方召唤宝塔承伤。"),
        "passive": ("天王威仪", "强化", "宝塔血量 +30%。"),
        "skill": ("宝塔镇压", "眩晕", "镇压 130 范围内的怪物，眩晕 3 秒。", 12.0),
    },
    "jingwei": {
        "normal": ("衔石投掷", "单体", "投石攻击单体，造成 1.0 倍伤害。"),
        "passive": ("不息", "回复", "体力恢复速度 +50%。"),
        "skill": ("衔石不绝", "持续", "连续啄击，快速攻击 8 秒。", 0.0),
    },
    "shiva": {
        "normal": ("毁灭之触", "毒", "毁灭之触，对 1 个敌人造成 1.0 倍伤害。"),
        "passive": ("轮回", "冷却", "每击杀 6 只怪，当前技能冷却 -1.5 秒。"),
        "skill": ("毁灭律动", "剧毒", "半径 110，造成 0.8 倍伤害，并附加每秒 5 点剧毒，持续 3 秒，可叠 2 层；每层毒伤 +10%。", 9.0),
    },
    "skadi": {
        "normal": ("霜矢", "减速", "冰霜箭矢，对单体造成 0.9 倍伤害。"),
        "passive": ("极寒", "冻结", "对已被减速的目标，20% 概率冻结 0.8 秒。"),
        "skill": ("严冬禁锢", "冻结", "减速 28%，并有 28% 概率冻结 1.1 秒。", 9.0),
    },
    "amaterasu": {
        "normal": ("日轮光弹", "单体", "凝聚日光射出光弹，造成 0.9 倍伤害。"),
        "passive": ("普照", "回复", "每 5 秒为全队回复 1% 生命。"),
        "skill": ("天照护佑", "治疗", "全队回复 20% 生命，并提升 10% 攻击，持续 5 秒。", 10.0),
    },
    # ---------- R4 ----------
    "sunwukong": {
        "normal": ("如意棍击", "重击", "金箍棒单点重击，造成 1.4 倍伤害。"),
        "passive": ("身外化身", "分身", "30% 概率分身同击，额外命中 1 个目标；受击时 20% 概率闪避。"),
        "skill": ("一棒定乾坤", "范围", "范围 1.8，攻击 3 个目标，自身获得 2 秒无敌。", 8.0),
    },
    "houyi": {
        "normal": ("落日箭", "狙击", "蓄力射出落日箭，对单体造成 2.0 倍伤害。"),
        "passive": ("射日", "斩杀", "对血量低于 70% 的敌人伤害 +25%。"),
        "skill": ("落日神箭", "穿透", "同时射出 3–5 支随机神箭，瞄准血量最高的敌人，频率随攻速。", 8.0),
    },
    "apollo": {
        "normal": ("日光箭", "贯穿", "日光箭直线攻击 2 个敌人，各造成 1.0 倍伤害。"),
        "passive": ("日轮", "贯穿", "每 6 次普攻，第 7 发变为贯穿直线（宽 40，穿透全部）。"),
        "skill": ("日轮炙烤", "光柱", "宽 70 光柱贯穿全屏，造成 1.6 倍伤害；对血量高于 70% 的目标额外 +35%。", 9.0),
    },
    "thor": {
        "normal": ("雷锤砸击", "麻痹", "雷锤砸击单体，造成 0.9 倍伤害。"),
        "passive": ("万雷", "连锁", "每 8 次普攻，下一发连锁 2 跳。"),
        "skill": ("雷神之锤", "连锁", "连锁 3 跳，30% 概率眩晕 1.2 秒。", 9.0),
    },
    "athena": {
        "normal": ("神盾投掷", "护盾", "投掷神盾，造成 1.0 倍伤害。"),
        "passive": ("战阵", "冷却", "全队技能冷却 -5%。"),
        "skill": ("神盾战阵", "减伤", "全队减伤 15%，充能速度 +25%，持续 5 秒；不再加攻。", 10.0),
    },
    # ---------- R5 ----------
    "ares": {
        "normal": ("战矛突刺", "突刺", "战矛突刺单体，造成 1.2 倍伤害。"),
        "passive": ("嗜血", "成长", "击杀回复 5% 生命，并增加 1% 防御，上限 40%。"),
        "skill": ("战狂冲锋", "爆发", "4 秒内攻击 +30%、攻速 +20%，受到伤害 -25%；充能时重置。", 12.0),
    },
    "indra": {
        "normal": ("怒雷杵掷击", "雷击", "每次普攻消耗 1% 生命，攻速提升 5%，上限 60%；充能时重置。"),
        "passive": ("喜金刚", "回复", "血量低于 30% 时，攻击恢复自身攻击力 1% 的生命。"),
        "skill": ("金刚雷杵", "雷杵", "8 秒内，普攻有概率附加 1–5 颗随机怒雷，伴随攻击同一目标。", 8.0),
    },
    "zeus": {
        "normal": ("雷光", "连锁", "雷光弹攻击单体，造成 1.0 倍伤害。"),
        "passive": ("雷霆积累", "连锁", "每次技能连锁 +1 跳，本局上限 +2（3→5 跳）。"),
        "skill": ("雷霆天罚", "连锁", "连锁 3 跳，半径 120，每跳 1.0 倍伤害；30% 概率追加 0.6 倍落雷。", 11.0),
    },
    "xuanming": {
        "normal": ("寒气", "减速", "寒气场域（30 范围）造成 0.9 倍伤害，并减速 5%，持续 1.5 秒。"),
        "passive": ("肃杀", "场域", "场域内敌人每秒 -1% 最大生命（BOSS 为攻击最大 %300）。"),
        "skill": ("玄冥肃杀", "场域", "展开冰霜场域，持续减速范围内敌人。", 0.0),
    },
    "odin": {
        "normal": ("冈格尼尔", "必中", "神枪投掷，造成 1.1 倍伤害。"),
        "passive": ("先知", "预判", "每 10 秒，下次受伤 -30%。"),
        "skill": ("英灵殿", "复活", "复活一名队友并回复 50% 生命，每局 2 次。", 25.0),
    },
}


# 技能结算里能直接对齐的少量效果：嘲讽/三目标/眩晕时长。
EFFECT_OVERRIDES = {
    "bastet": {"type": "taunt", "radius": 120.0, "duration": 3.0, "tower_reduce": 0.40},
    "sunwukong": {"type": "multishot", "extra_projectiles": 2, "split_mult": 0.6},
    "jiangziya": {"type": "stun", "stun_chance": 0.30, "stun_duration": 1.2, "heal_lowest": 0.15},
}


def _merge_entry(hero, key, spec):
    if spec is None:
        hero.pop(key, None)
        return
    old = hero.get(key, {})
    name, tag, desc = spec[:3]
    new = {"name": name, "tag": tag, "desc": desc}
    if "params" in old:
        new["params"] = old["params"]
    if key == "skill":
        new["cooldown"] = float(spec[3])
        if "effect" in old:
            new["effect"] = old["effect"]
    hero[key] = new


def main():
    with open(HEROES, "r", encoding="utf-8") as f:
        data = json.load(f)
    heroes = data["heroes"]
    by_id = {h["id"]: h for h in heroes}

    missing = [hid for hid in SKILLS if hid not in by_id and hid != "hebo"]
    if missing:
        raise SystemExit(f"缺少英雄 {missing}")

    for hid, spec in SKILLS.items():
        if hid == "hebo":
            continue
        h = by_id[hid]
        _merge_entry(h, "normal", spec.get("normal"))
        _merge_entry(h, "passive", spec.get("passive"))
        _merge_entry(h, "skill", spec.get("skill"))
        if hid in EFFECT_OVERRIDES:
            h["skill"]["effect"] = EFFECT_OVERRIDES[hid]

    # 河伯替换普罗米修斯：保留 R2 法师位与基础数值档，换成水浪击退模板。
    p = by_id.get("prometheus", by_id.get("hebo"))
    if p is None:
        raise SystemExit("缺少 prometheus/hebo")
    is_old = str(p.get("id", "")) == "prometheus"
    p["id"] = "hebo"
    p["name"] = "河伯"
    p["title"] = "黄河水神"
    p["faction"] = "山海经"
    p["role"] = "水浪击退"
    p["class"] = "mage"
    p["rarity"] = 2
    p["emoji"] = "🌊"
    p["base_atk"] = 15
    p["attack_interval"] = 0.85
    p["style_tag"] = "slow"
    p["hp"] = 130
    p["unlock"] = "抽卡"
    p["desc"] = "黄河水神，御浪推涛，将群妖冲退。"
    p.pop("portrait", None)
    p["normal"] = {
        "name": "水刃", "tag": "击退", "desc": "挥出水刃，对 2 个敌人各造成 1.0 倍伤害。",
        "params": {"mult": 1.0, "targets": 2},
    }
    p["passive"] = {
        "name": "顺流", "tag": "溅射", "desc": "水刃有 30% 概率溅射到 40 范围内随机 1 个敌人。",
        "params": {"chance": 0.30, "radius": 40.0},
    }
    p["skill"] = {
        "name": "怒涛", "tag": "击退", "desc": "向敌人最密集处推出水浪（宽 120、长 300），造成 1.2 倍伤害并击退 60。",
        "cooldown": 10.0,
        "effect": {"type": "explode", "radius": 120.0, "damage_mult": 1.2},
    }
    # 只有从旧英雄转换时才清空里程碑；已转换的河伯保留现有 6 档。
    if is_old:
        p["milestones"] = []

    # 档位互换：湿婆回 R3，阿波罗上 R4。
    by_id["shiva"]["rarity"] = 3
    by_id["apollo"]["rarity"] = 4

    with open(HEROES, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print("ok heroes=%d, hebo in R2, shiva R3, apollo R4" % len(heroes))


if __name__ == "__main__":
    main()
