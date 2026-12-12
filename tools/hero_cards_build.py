# -*- coding: utf-8 -*-
"""M31 生成 25 人专属三选一卡池 hero_cards.json

设计骨架（参考《向僵尸开炮》《梦境护卫队》）：
- 每人固定 6 张专属词条：普攻 2 / 被动 2 / 技能 2，全部按该英雄自身特性写，不跨人复用。
- 同一条线按 tier 递进：tier2 必须已拿 tier1 才会进池（向僵尸开炮的同类叠加质变）。
- 技能线只在「等级 >= 5 且技能未解锁」时进池；技能卡一次性解锁（梦境护卫队的技能槽机制）。
- 所有 effect 通道都在 battle.gd 有实际结算分支，禁止出现只改文案的字段。

运行：python tools/hero_cards_build.py
"""
import json, os

# (line, tier, name, rarity, desc, effect)
H = {
    "bastet": ("巴斯泰特", [
        ("normal", 1, "猫爪·双锋", 1, "普攻段数 +1（第二段 85% 伤害）", {"hits": 1}),
        ("normal", 2, "猫爪·碎影", 2, "普攻目标 +1，命中附加 8% 易伤", {"targets": 1, "vuln_on_hit": 0.08}),
        ("passive", 1, "猫步·轻影", 1, "闪避率 +10%（受击时侧身闪开）", {"dodge": 0.10}),
        ("passive", 2, "九命·回爪", 3, "闪避成功后立刻反爪一击（80% 伤害）", {"dodge_counter": 0.8}),
        ("skill", 1, "猫影·猎心", 2, "技能暴击伤害 +40%", {"skill_mult": 0.4}),
        ("skill", 2, "猫影·三连扑", 3, "技能改为连续 3 次突袭", {"skill_extra": 2}),
    ]),
    "hermes": ("赫尔墨斯", [
        ("normal", 1, "羽刃·疾风", 1, "攻速 +12%（羽刃出手更快）", {"atk_speed": 0.12}),
        ("normal", 2, "羽刃·回旋", 2, "普攻穿透 +1，可扫到身后一排", {"pierce": 1}),
        ("passive", 1, "神行·踏影", 1, "每 4 次普攻额外命中 1 个目标", {"passive_multi": 1}),
        ("passive", 2, "千羽齐发", 3, "该额外羽刃改为命中 2 个目标", {"passive_multi_extra": 1}),
        ("skill", 1, "传令·疾行", 2, "全队攻速加成 +8%", {"team_speed_add": 0.08}),
        ("skill", 2, "全军疾驰", 3, "技能期间全队攻速再 +50%", {"skill_extra": 1}),
    ]),
    "zhurong": ("祝融", [
        ("normal", 1, "火舌·舔舐", 1, "灼烧每秒伤害 +0.15%", {"burn_dps": 0.15}),
        ("normal", 2, "火舌·连焰", 2, "灼烧持续 +1.2 秒", {"burn_duration": 1.2}),
        ("passive", 1, "燎原·余烬", 1, "灼烧伤害 +10%，蔓延不熄", {"burn_dps": 0.10}),
        ("passive", 2, "燎原·火海", 3, "灼烧目标死亡时向 2 个敌人蔓延", {"passive_multi_extra": 1}),
        ("skill", 1, "祝融·炽烈", 2, "技能灼烧强度 +30%", {"skill_mult": 0.3}),
        ("skill", 2, "祝融燎原·焚天", 3, "技能范围 +40%，持续 +2 秒", {"skill_radius": 0.4, "skill_extra": 1}),
    ]),
    "loki": ("洛基", [
        ("normal", 1, "幻刃·双刺", 1, "普攻目标 +1（幻影分刺两人）", {"targets": 1}),
        ("normal", 2, "幻刃·迷魂", 2, "迷惑概率 +15%", {"stun_chance": 0.15}),
        ("passive", 1, "欺诈·残影", 1, "受击反制概率 +12%（攻击者停顿）", {"counter_stun": 0.12}),
        ("passive", 2, "欺诈·万相", 3, "反制停顿时间 +0.6 秒", {"counter_stun_dur": 0.6}),
        ("skill", 1, "幻术·深缚", 2, "技能停顿时间 +0.6 秒", {"skill_extra": 1}),
        ("skill", 2, "幻术·镜花水月", 3, "技能范围 +60%（镜阵笼罩一片）", {"skill_radius": 0.6}),
    ]),
    "jiangziya": ("姜子牙", [
        ("normal", 1, "打神鞭·连击", 1, "普攻段数 +1", {"hits": 1}),
        ("normal", 2, "打神鞭·封脉", 2, "眩晕概率 +12%，眩晕时间 +0.3 秒", {"stun_chance": 0.12, "stun_duration": 0.3}),
        ("passive", 1, "封神榜·积功", 1, "每次眩晕为全队 +2% 攻击", {"team_atk_add": 0.02}),
        ("passive", 2, "封神榜·列位", 3, "封神榜上限再 +15%（全队攻击）", {"team_atk_add": 0.05}),
        ("skill", 1, "打神鞭·定魂", 2, "技能眩晕概率 +20%", {"skill_mult": 0.2}),
        ("skill", 2, "封神·敕令", 3, "技能回血量 +10%，眩晕更稳", {"skill_heal_mult": 0.10}),
    ]),
    "hercules": ("海格力斯", [
        ("normal", 1, "重拳·撼地", 1, "普攻伤害 +20%", {"atk_mult": 0.20}),
        ("normal", 2, "重拳·崩山", 2, "普攻附带 30 范围溅射（0.4 倍）", {"explode_radius": 30.0, "explode_mult": 0.4}),
        ("passive", 1, "铜皮·厚甲", 1, "受到的所有伤害 -8%", {"dmg_taken_down": 0.08}),
        ("passive", 2, "铜皮·不屈", 3, "受到的所有伤害再 -10%", {"dmg_taken_down": 0.10}),
        ("skill", 1, "裂地·巨力", 2, "技能伤害 +35%", {"skill_mult": 0.35}),
        ("skill", 2, "裂地·天崩", 3, "技能范围 +50%，震荡更远", {"skill_radius": 0.5}),
    ]),
    "horus": ("荷鲁斯", [
        ("normal", 1, "鹰眼·贯目", 1, "普攻穿透 +1", {"pierce": 1}),
        ("normal", 2, "鹰眼·猎首", 2, "对满血目标伤害 +20%", {"execute_bonus": 0.2}),
        ("passive", 1, "隼瞳·锁定", 1, "对同一目标命中 2 次即触发穿透", {"passive_multi": 1}),
        ("passive", 2, "隼瞳·贯穿", 3, "触发时额外穿透 1 个目标", {"passive_multi_extra": 1}),
        ("skill", 1, "隼瞳·狙击", 2, "技能伤害 +30%", {"skill_mult": 0.3}),
        ("skill", 2, "一箭穿云", 3, "技能贯穿目标 +1，不衰减", {"skill_extra": 1}),
    ]),
    "prometheus": ("普罗米修斯", [
        ("normal", 1, "火种·附骨", 1, "易伤效果 +6%（10%→16%）", {"vuln_on_hit": 0.06}),
        ("normal", 2, "火种·爆燃", 2, "普攻附带 0.2%/秒 灼烧", {"burn_dps": 0.2}),
        ("passive", 1, "盗火·续命", 1, "击杀灼烧目标回血 3%→6%", {"kill_heal": 0.03}),
        ("passive", 2, "盗火·薪传", 3, "击杀灼烧目标时全队回血 1.5%", {"team_heal_on_kill": 0.015}),
        ("skill", 1, "盗火·炽焰", 2, "技能灼烧强度 +40%", {"skill_mult": 0.4}),
        ("skill", 2, "盗火燎原·永燃", 3, "技能灼烧持续 +3 秒", {"skill_extra": 1}),
    ]),
    "change": ("嫦娥", [
        ("normal", 1, "月光·凝霜", 1, "减速幅度 +8%", {"slow_pct": 0.08}),
        ("normal", 2, "月光·月蚀", 2, "普攻目标 +1", {"targets": 1}),
        ("passive", 1, "清辉·映照", 1, "被减速敌人易伤 8%→14%", {"vuln_on_hit": 0.06}),
        ("passive", 2, "清辉·月华", 3, "被减速敌人额外承受 10% 暴击伤害", {"crit_dmg": 0.10}),
        ("skill", 1, "月华·广寒", 2, "技能范围 +40%", {"skill_radius": 0.4}),
        ("skill", 2, "月华清辉·霜天", 3, "技能附带冻结 1 秒", {"skill_extra": 1}),
    ]),
    "kaguya": ("辉夜姬", [
        ("normal", 1, "月矢·双弦", 1, "普攻目标 +1", {"targets": 1}),
        ("normal", 2, "月矢·月环", 2, "普攻穿透 +1", {"pierce": 1}),
        ("passive", 1, "月之守护·柔光", 1, "队友低血减伤 20%→30%", {"dmg_taken_down": 0.10}),
        ("passive", 2, "月之守护·月幕", 3, "每 8 秒为最低血队友附 40 点护盾", {"shield_max": 40.0}),
        ("skill", 1, "月结界·厚壁", 2, "技能护盾值 +40%", {"skill_heal_mult": 0.4}),
        ("skill", 2, "月结界·永夜", 3, "护盾持续 +4 秒，护盾期间减伤 10%", {"skill_extra": 1}),
    ]),
    "lijing": ("李靖", [
        ("normal", 1, "镇塔·固基", 1, "自身承伤 -10%（宝塔更稳）", {"dmg_taken_down": 0.10}),
        ("normal", 2, "镇塔·双塔", 2, "普攻目标 +1，塔火覆盖更宽", {"targets": 1}),
        ("passive", 1, "宝塔坚壁·加厚", 1, "生命上限 +25%", {"hp": 0.25}),
        ("passive", 2, "宝塔坚壁·自愈", 3, "每秒回复 1.5% 生命", {"hp_regen": 0.015}),
        ("skill", 1, "玲珑·镇压", 2, "嘲讽期间减伤 +20%", {"skill_mult": 0.2}),
        ("skill", 2, "玲珑·万钧", 3, "嘲讽半径 +60，持续 +2 秒", {"skill_radius": 0.5, "skill_extra": 1}),
    ]),
    "jingwei": ("精卫", [
        ("normal", 1, "衔石·锐石", 1, "石痕每层易伤 4%→7%", {"vuln_on_hit": 0.03}),
        ("normal", 2, "衔石·飞石", 2, "普攻目标 +1", {"targets": 1}),
        ("passive", 1, "不息·传承", 1, "石痕叠加上限 +2 层", {"stone_cap": 2}),
        ("passive", 2, "不息·石雨", 3, "目标死亡时石痕扩散给 2 个敌人", {"passive_multi_extra": 1}),
        ("skill", 1, "衔石不绝·连啄", 2, "技能段数 +2", {"skill_extra": 2}),
        ("skill", 2, "衔石不绝·填海", 3, "技能每段叠加 2 层石痕", {"skill_mult": 0.5}),
    ]),
    "apollo": ("阿波罗", [
        ("normal", 1, "日光·炫目", 1, "致盲概率 +10%", {"stun_chance": 0.10}),
        ("normal", 2, "日光·日珥", 2, "普攻附带 0.12%/秒 灼烧", {"burn_dps": 0.12}),
        ("passive", 1, "日轮·提速", 1, "每 4 次普攻触发直线穿透", {"passive_multi": 1}),
        ("passive", 2, "日轮·烈日", 3, "触发时额外穿透 1 个目标", {"passive_multi_extra": 1}),
        ("skill", 1, "日轮·炙烤", 2, "技能灼烧强度 +35%", {"skill_mult": 0.35}),
        ("skill", 2, "日轮炙烤·焦土", 3, "技能范围 +50%，持续 +2 秒", {"skill_radius": 0.5, "skill_extra": 1}),
    ]),
    "skadi": ("斯卡蒂", [
        ("normal", 1, "霜矢·凝霜", 1, "减速幅度 +8%", {"slow_pct": 0.08}),
        ("normal", 2, "霜矢·冰棱", 2, "普攻段数 +1", {"hits": 1}),
        ("passive", 1, "极寒·深冻", 1, "冻结概率 +12%", {"stun_chance": 0.12}),
        ("passive", 2, "极寒·永冻", 3, "冻结时间 +0.6 秒", {"stun_duration": 0.6}),
        ("skill", 1, "严冬·凛冽", 2, "技能范围 +35%", {"skill_radius": 0.35}),
        ("skill", 2, "严冬禁锢·冰狱", 3, "技能冻结概率 +25%", {"skill_extra": 1}),
    ]),
    "amaterasu": ("天照", [
        ("normal", 1, "光弹·暖阳", 1, "普攻伤害 +15%", {"atk_mult": 0.15}),
        ("normal", 2, "光弹·日冕", 2, "普攻目标 +1", {"targets": 1}),
        ("passive", 1, "普照·长明", 1, "全队每 5 秒回血 1%→1.8%", {"team_regen_add": 0.008}),
        ("passive", 2, "普照·大日", 3, "全队回血额外 +1.2%（每 5 秒）", {"team_regen_add": 0.012}),
        ("skill", 1, "天照·厚泽", 2, "技能治疗量 +40%", {"skill_heal_mult": 0.4}),
        ("skill", 2, "天照护佑·不灭", 3, "技能攻击加成 +10%，持续 +3 秒", {"skill_extra": 1, "skill_mult": 0.1}),
    ]),
    "sunwukong": ("孙悟空", [
        ("normal", 1, "如意·横扫", 1, "普攻目标 +1", {"targets": 1}),
        ("normal", 2, "如意·千钧", 2, "普攻伤害 +25%", {"atk_mult": 0.25}),
        ("passive", 1, "身外化身·双身", 1, "分身概率 30%→50%", {"clone_chance": 0.2}),
        ("passive", 2, "身外化身·万身", 3, "分身额外命中 2 个目标", {"clone_extra": 1}),
        ("skill", 1, "分身连击·疾", 2, "技能攻速加成 +30%", {"skill_mult": 0.3}),
        ("skill", 2, "分身连击·齐天", 3, "技能期间分身概率 +30%", {"skill_extra": 1}),
    ]),
    "houyi": ("后羿", [
        ("normal", 1, "落日·满弓", 1, "蓄力重箭伤害 +30%", {"atk_mult": 0.3}),
        ("normal", 2, "落日·贯日", 2, "普攻穿透 +1", {"pierce": 1}),
        ("passive", 1, "射日·猎首", 1, "对高血目标伤害 25%→40%", {"execute_bonus": 0.15}),
        ("passive", 2, "射日·落日", 3, "对血量低于 30% 的目标必定暴击", {"crit_rate": 0.15}),
        ("skill", 1, "落日神箭·破空", 2, "技能伤害 +35%", {"skill_mult": 0.35}),
        ("skill", 2, "落日神箭·九日", 3, "技能额外贯穿 2 个目标", {"skill_extra": 2}),
    ]),
    "shiva": ("湿婆", [
        ("normal", 1, "毁灭·涟漪", 1, "溅射范围 +10，触发更频繁", {"explode_radius": 10.0}),
        ("normal", 2, "毁灭·灭世", 2, "溅射伤害 0.3→0.5 倍", {"explode_mult": 0.2}),
        ("passive", 1, "轮回·转生", 1, "每 3 次击杀触发技能冷却 -2 秒", {"passive_multi": 1}),
        ("passive", 2, "轮回·业火", 3, "冷却缩减变为 -3 秒", {"kill_cd_bonus": 1.0}),
        ("skill", 1, "毁灭律动·震荡", 2, "技能伤害 +30%", {"skill_mult": 0.3}),
        ("skill", 2, "毁灭律动·大千", 3, "技能范围 +50%", {"skill_radius": 0.5}),
    ]),
    "thor": ("托尔", [
        ("normal", 1, "雷锤·火花", 1, "麻痹概率 +10%", {"stun_chance": 0.10}),
        ("normal", 2, "雷锤·连锁", 2, "普攻连锁 +1 跳", {"chain": 1}),
        ("passive", 1, "万雷·频闪", 1, "每 5 次普攻触发连锁 2 跳", {"passive_multi": 1}),
        ("passive", 2, "万雷·雷海", 3, "触发时连锁改为 3 跳", {"passive_multi_extra": 1}),
        ("skill", 1, "雷神·狂雷", 2, "技能伤害 +30%", {"skill_mult": 0.3}),
        ("skill", 2, "雷神之锤·天罚", 3, "技能连锁 +2 跳", {"skill_extra": 2}),
    ]),
    "athena": ("雅典娜", [
        ("normal", 1, "神盾·坚壁", 1, "普攻护盾 5→9 点", {"shield_max": 4.0}),
        ("normal", 2, "神盾·反弹", 2, "普攻伤害 +20%", {"atk_mult": 0.2}),
        ("passive", 1, "战阵·疾策", 1, "全队技能冷却 -5%→-12%", {"skill_cd": 0.7}),
        ("passive", 2, "战阵·神谕", 3, "全队攻击 +6%", {"team_atk_add": 0.06}),
        ("skill", 1, "神盾战阵·昂扬", 2, "技能攻击加成 +6%", {"skill_mult": 0.06}),
        ("skill", 2, "神盾战阵·不破", 3, "技能减伤 15%→30%，持续 +2 秒", {"skill_extra": 1}),
    ]),
    "ares": ("阿瑞斯", [
        ("normal", 1, "战矛·连刺", 1, "连续命中递增上限 +15%", {"atk_mult": 0.15}),
        ("normal", 2, "战矛·贯穿", 2, "普攻穿透 +1", {"pierce": 1}),
        ("passive", 1, "嗜血·狂饮", 1, "击杀回血 5%→9%", {"kill_heal": 0.04}),
        ("passive", 2, "嗜血·血怒", 3, "击杀后攻速 +6%（可叠 3 层）", {"kill_haste": 0.06}),
        ("skill", 1, "战狂·暴烈", 2, "技能攻速加成 +20%", {"skill_mult": 0.2}),
        ("skill", 2, "战狂冲锋·无人可挡", 3, "技能期间减伤 20%", {"skill_extra": 1}),
    ]),
    "indra": ("因陀罗", [
        ("normal", 1, "雷杵·贯雷", 1, "普攻穿透 +1", {"pierce": 1}),
        ("normal", 2, "雷杵·雷牙", 2, "麻痹概率 +10%", {"stun_chance": 0.10}),
        ("passive", 1, "金刚·坚甲", 1, "护盾 15→25 点", {"shield_max": 10.0}),
        ("passive", 2, "金刚·不坏", 3, "护盾回复间隔 10 秒→6 秒", {"shield_regen": -4.0}),
        ("skill", 1, "金刚雷杵·裂阵", 2, "技能伤害 +30%", {"skill_mult": 0.3}),
        ("skill", 2, "金刚雷杵·万钧", 3, "技能贯穿 +2 个目标", {"skill_extra": 2}),
    ]),
    "zeus": ("宙斯", [
        ("normal", 1, "雷光·跳跃", 1, "雷光跳转 +1 跳", {"chain": 1}),
        ("normal", 2, "雷光·雷暴", 2, "普攻伤害 +20%", {"atk_mult": 0.2}),
        ("passive", 1, "雷霆·蓄能", 1, "每次连锁额外 +1 跳", {"chain": 1}),
        ("passive", 2, "雷霆·积威", 3, "连锁伤害 0.4→0.7 倍", {"chain_mult": 0.3}),
        ("skill", 1, "天罚·雷霆", 2, "技能伤害 +30%", {"skill_mult": 0.3}),
        ("skill", 2, "天罚·万雷", 3, "技能雷击段数 +3", {"skill_extra": 3}),
    ]),
    "xuanming": ("玄冥", [
        ("normal", 1, "寒气·侵骨", 1, "减速幅度 +6%", {"slow_pct": 0.06}),
        ("normal", 2, "寒气·冻髓", 2, "减速持续 +0.8 秒", {"slow_duration": 0.8}),
        ("passive", 1, "肃杀·寒域", 1, "寒气附加 0.6%/秒 蚀伤", {"burn_dps": 0.06}),
        ("passive", 2, "肃杀·绝境", 3, "场域内敌人易伤 +12%", {"vuln_on_hit": 0.12}),
        ("skill", 1, "玄冥·凛冬", 2, "技能减速幅度 +15%", {"skill_mult": 0.15}),
        ("skill", 2, "玄冥肃杀·冰封", 3, "技能范围 +50%，附加冻结", {"skill_radius": 0.5, "skill_extra": 1}),
    ]),
    "odin": ("奥丁", [
        ("normal", 1, "冈格尼尔·必杀", 1, "普攻伤害 +20%", {"atk_mult": 0.2}),
        ("normal", 2, "冈格尼尔·贯穿", 2, "普攻穿透 +1", {"pierce": 1}),
        ("passive", 1, "先知·预见", 1, "受到的伤害 -14%", {"dmg_taken_down": 0.14}),
        ("passive", 2, "先知·命运", 3, "每 10 秒获得 30 点护盾", {"shield_max": 30.0}),
        ("skill", 1, "英灵殿·召唤", 2, "复活次数 2→3 次", {"skill_extra": 1}),
        ("skill", 2, "英灵殿·英灵", 3, "复活血量 50%→80%", {"skill_heal_mult": 0.3}),
    ]),
}

VALID_CHANNELS = {
    "targets", "hits", "atk_mult", "atk_speed", "crit_rate", "crit_dmg", "pierce", "chain", "chain_mult",
    "explode_radius", "explode_mult", "burn_dps", "burn_duration", "slow_pct", "slow_duration",
    "stun_chance", "stun_duration", "p_chance", "execute_bonus", "vuln_on_hit", "dodge",
    "dodge_counter", "dmg_taken_down", "shield_max", "shield_regen", "kill_heal", "kill_haste",
    "hp", "hp_regen", "clone_chance", "clone_extra", "team_heal_on_kill", "counter_stun",
    "counter_stun_dur", "team_regen_add", "stone_cap", "passive_multi", "passive_multi_extra",
    "kill_cd_bonus", "skill_mult", "skill_cd", "skill_radius", "skill_extra", "skill_heal_mult",
    "team_atk_add", "team_speed_add",
}

def build():
    out = {"version": 1, "note": "25 人专属三选一：每人普攻2/被动2/技能2，tier2 需先拿 tier1；技能线需等级>=5 且未解锁。", "heroes": {}}
    n = 0
    for hid, (name, cards) in H.items():
        rows = []
        lines = {}
        for idx, (line, tier, cname, rarity, desc, eff) in enumerate(cards):
            for k in eff:
                assert k in VALID_CHANNELS, "非法通道 %s in %s/%s" % (k, hid, cname)
            assert eff, "空效果 %s/%s" % (hid, cname)
            lines.setdefault(line, []).append(tier)
            rows.append({
                "id": "%s_%s%d" % (hid, line, tier),
                "line": line, "tier": tier, "name": cname,
                "rarity": rarity, "desc": desc, "effect": eff,
            })
            n += 1
        for line in ("normal", "passive", "skill"):
            assert lines.get(line) == [1, 2], "%s 的 %s 线不完整: %s" % (hid, line, lines.get(line))
        out["heroes"][hid] = {"name": name, "cards": rows}
    assert len(out["heroes"]) == 25, "英雄数量不是 25"
    path = os.path.join(os.path.dirname(__file__), "..", "scripts", "data", "hero_cards.json")
    with open(path, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=2)
    print("OK heroes=%d cards=%d -> %s" % (len(out["heroes"]), n, os.path.abspath(path)))

if __name__ == "__main__":
    build()
