# -*- coding: utf-8 -*-
"""生成《萌仙镇妖塔》25 人专属战斗三选一卡池（v2，250 张）。

数据源：docs/heroes/skills_choice_v1.xml
- 25 名英雄 × 10 条 = 250 条：普攻增伤 3 / 普攻形态 3 / 流派专精 3 / 主技能解锁 1。
- 卡池只按当前上阵英雄出牌；每张唯一，拿过不再出现。
- 不保留旧 tier1→tier2 强制递进；主技能解锁牌仍是一次性、5 级后可出。
- 所有 effect 通道都在 battle.gd 有实际结算分支或明确的近似映射。

运行：python tools/hero_cards_build.py
"""
import json, os, re
import xml.etree.ElementTree as ET

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
XML_PATH = os.path.join(ROOT, "docs", "heroes", "skills_choice_v1.xml")
HEROES_PATH = os.path.join(ROOT, "scripts", "data", "heroes.json")
OUT_PATH = os.path.join(ROOT, "scripts", "data", "hero_cards.json")

CATEGORY_TO_LINE = {
    "普攻增伤": "normal_damage",
    "普攻形态": "normal_form",
    "流派专精": "passive",
    "主技能解锁": "skill",
}
LINE_PREFIX = {
    "normal_damage": "nd",
    "normal_form": "nf",
    "passive": "ps",
    "skill": "sk",
}
LINE_RARITY = {
    "normal_damage": 1,
    "normal_form": 2,
    "passive": 3,
    "skill": 4,
}

VALID_CHANNELS = {
    "targets", "hits", "atk_mult", "atk_speed", "crit_rate", "crit_dmg", "pierce", "chain",
    "chain_mult", "chain_radius", "explode_radius", "explode_mult", "burn_dps", "burn_duration",
    "slow_pct", "slow_pct_set", "slow_duration", "stun_chance", "stun_chance_set", "stun_duration", "p_chance", "execute_bonus",
    "vuln_on_hit", "dodge", "dodge_counter", "dmg_taken_down", "shield_max", "shield_regen",
    "kill_heal", "kill_haste", "hp", "hp_regen", "clone_chance", "clone_chance_set", "clone_extra",
    "clone_damage", "team_heal_on_kill", "counter_stun", "counter_stun_dur", "team_regen_add",
    "stone_cap", "passive_multi", "passive_multi_extra", "passive_multi_delta", "kill_cd_bonus",
    "skill_mult", "skill_cd", "skill_radius", "skill_extra", "skill_heal_mult", "team_atk_add",
    "team_speed_add", "energy_on_hit", "energy_on_kill", "energy_regen", "lifesteal",
    "team_dmg_reduce", "low_hp_reduce", "skill_duration", "taunt_extra", "taunt_reduce",
    "knockback", "knockback_mult", "knock_chance", "shield_on_knockback",
    "stun_on_knockback", "enemy_atk_down", "boss_vuln_mult", "dot_max_stacks",
    "shield_charge", "revive_hp_add", "cond_bonus", "self_damage_down",
}

HERO_NAME_TO_ID = {}
HERO_NAME_TO_ID["河伯"] = "hebo"


def load_hero_names():
    with open(HEROES_PATH, encoding="utf-8") as f:
        data = json.load(f)
    for h in data.get("heroes", []):
        HERO_NAME_TO_ID[String(h.get("name", ""))] = String(h.get("id", ""))


def String(v):
    return str(v) if v is not None else ""


def pct(s, pat, default=None):
    m = re.search(pat, s)
    if not m:
        return default
    return round(float(m.group(1)) / 100.0, 4)


def num(s, pat, default=None):
    m = re.search(pat, s)
    if not m:
        return default
    return float(m.group(1))


def add(out, key, value):
    if value is None:
        return
    out[key] = round(float(out.get(key, 0.0)) + float(value), 4)


def cond(out, key, value):
    if value is None:
        return
    cb = out.setdefault("cond_bonus", {})
    cb[key] = round(float(cb.get(key, 0.0)) + float(value), 4)


# 精确覆盖：规则引擎难以安全推断的条目。
OVERRIDES = {
    ("bastet", "猎仇增伤"): {"cond_bonus": {"stunned": 0.25}},
    ("bastet", "嘲讽延展"): {"taunt_extra": 1},
    ("bastet", "挫志怒吼"): {"enemy_atk_down": 0.15},
    ("bastet", "铁壁猫影"): {"taunt_reduce": 0.15},
    ("hercules", "破势增伤"): {"cond_bonus": {"knocked": 0.25}},
    ("hercules", "冲力击退"): {"knockback_mult": 0.5},
    ("hercules", "震地眩晕"): {"stun_on_knockback": 0.5},
    ("hercules", "越战越勇"): {"shield_on_knockback": 0.03},
    ("lijing", "宝塔协战"): {"atk_mult": 0.30},
    ("lijing", "宝塔弹射"): {"chain": 1},
    ("lijing", "宝塔金身"): {"hp": 0.30},
    ("lijing", "天王威仪"): {"skill_radius": 0.50},
    ("lijing", "护体神光"): {"dmg_taken_down": 0.15},
    ("sunwukong", "分身协力"): {"clone_damage": 0.30},
    ("sunwukong", "分身概率"): {"clone_chance_set": 0.45},
    ("sunwukong", "分身扰敌"): {"slow_pct": 0.15},
    ("sunwukong", "猴群威势"): {"atk_mult": 0.12},
    ("sunwukong", "身法精进"): {"dodge": 0.12},
    ("ares", "残血收割"): {"cond_bonus": {"low_hp": 0.25}},
    ("ares", "嗜血狂攻"): {"kill_heal": 0.03},
    ("ares", "战意上限"): {"dmg_taken_down": 0.10},
    ("ares", "杀心骤起"): {"kill_haste": 0.20},
    ("ares", "越战越勇"): {"cond_bonus": {"self_low_hp": 0.20}},
    ("hermes", "疾风增伤"): {"cond_bonus": {"moving": 0.25}},
    ("hermes", "神行强化"): {"team_speed_add": 0.06},
    ("hermes", "持续传令"): {"skill_duration": 3.0},
    ("hermes", "疾风步"): {"team_speed_add": 0.03},
    ("horus", "穿透增伤"): {"atk_mult": 0.30},
    ("horus", "远距精准"): {"atk_mult": 0.20},
    ("horus", "穿甲弹"): {"passive_multi": 1, "passive_multi_delta": -1},
    ("horus", "双重穿透"): {"pierce": 2},
    ("horus", "破甲"): {"vuln_on_hit": 0.12},
    ("horus", "宽径弹道"): {"explode_radius": 20.0},
    ("horus", "致命穿透"): {"crit_rate": 0.20},
    ("jingwei", "连携增伤"): {"atk_mult": 0.15},
    ("jingwei", "碎石暴击"): {"cond_bonus": {"low_hp": 0.25}},
    ("jingwei", "不息精进"): {"energy_regen": 0.30},
    ("jingwei", "衔石延长"): {"skill_duration": 2.0},
    ("jingwei", "磐石护体"): {"dmg_taken_down": 0.12},
    ("houyi", "射日增幅"): {"cond_bonus": {"low_hp": 0.35}},
    ("houyi", "分裂箭"): {"p_chance": 0.50},
    ("houyi", "追猎"): {"kill_haste": 0.15},
    ("houyi", "标记"): {"vuln_on_hit": 0.12},
    ("houyi", "破甲箭"): {"boss_vuln_mult": 2.0},
    ("indra", "怒雷增伤"): {"atk_mult": 0.30},
    ("indra", "狂血增伤"): {"cond_bonus": {"self_low_hp": 0.25}},
    ("indra", "狂怒攻速"): {"atk_speed": 0.20},
    ("indra", "落雷附加"): {"chain": 1},
    ("indra", "喜金刚强化"): {"lifesteal": 0.02},
    ("indra", "怒意延续"): {"kill_haste": 0.10},
    ("indra", "血祭减负"): {"dmg_taken_down": 0.01},
    ("zhurong", "炽焰增伤"): {"cond_bonus": {"burning": 0.25}},
    ("zhurong", "灼烧加剧"): {"burn_dps": 0.15},
    ("zhurong", "火焰溅射"): {"explode_radius": 35.0, "explode_mult": 0.5},
    ("zhurong", "灼烧延长"): {"burn_duration": 1.0},
    ("zhurong", "烈焰叠层"): {"dot_max_stacks": 2},
    ("zhurong", "灼足"): {"slow_pct": 0.15},
    ("zhurong", "烈焰回弹"): {"energy_on_kill": 5.0},
    ("hebo", "溅射增伤"): {"explode_mult": 0.30},
    ("hebo", "激流增伤"): {"cond_bonus": {"knocked": 0.25}},
    ("hebo", "三刃齐发"): {"targets": 2},
    ("hebo", "溅射延展"): {"explode_radius": 0.50},
    ("hebo", "顺流强化"): {"p_chance": 0.20},
    ("hebo", "巨浪击退"): {"knockback_mult": 0.50},
    ("hebo", "水牢减速"): {"slow_pct": 0.15},
    ("shiva", "剧毒增伤"): {"cond_bonus": {"burning": 0.18}},
    ("shiva", "毒伤加剧"): {"burn_dps": 0.15},
    ("shiva", "双重叠毒"): {"dot_max_stacks": 2},
    ("shiva", "毒雾传染"): {"p_chance": 0.15},
    ("shiva", "轮回加速"): {"kill_cd_bonus": 0.5},
    ("shiva", "剧毒延长"): {"burn_duration": 2.0},
    ("shiva", "蚀骨"): {"enemy_atk_down": 0.15},
    ("apollo", "贯穿增伤"): {"atk_mult": 0.30},
    ("apollo", "耀斑增伤"): {"cond_bonus": {"high_hp": 0.50}},
    ("apollo", "光刃提前"): {"passive_multi": 1, "passive_multi_delta": -2},
    ("apollo", "光柱加宽"): {"explode_radius": 20.0},
    ("apollo", "光蚀"): {"vuln_on_hit": 0.15},
    ("apollo", "灼烧余威"): {"burn_dps": 0.10, "burn_duration": 1.5},
    ("apollo", "致命光芒"): {"crit_rate": 0.20},
    ("zeus", "连锁增伤"): {"chain_mult": 0.25},
    ("zeus", "雷暴增伤"): {"cond_bonus": {"stunned": 0.20}},
    ("zeus", "自带连锁"): {"chain": 1},
    ("zeus", "弹跳延长"): {"chain_radius": 0.50},
    ("zeus", "雷霆上限"): {"chain": 3},
    ("zeus", "麻痹"): {"stun_chance": 0.25, "stun_duration": 0.5},
    ("zeus", "雷链"): {"chain": 1},
    ("loki", "眩晕增伤"): {"cond_bonus": {"stunned": 0.30}},
    ("loki", "缓刃"): {"slow_pct": 0.10},
    ("loki", "眩晕概率提升"): {"stun_chance_set": 0.38},
    ("loki", "眩晕时长"): {"stun_duration": 0.5},
    ("loki", "眩晕易伤"): {"vuln_on_hit": 0.15},
    ("change", "减速增伤"): {"cond_bonus": {"slowed": 0.25}},
    ("change", "寒月减速"): {"slow_pct": 0.12},
    ("change", "减速效果提升"): {"slow_pct_set": 0.40},
    ("change", "减速持续"): {"slow_duration": 1.5},
    ("change", "寒霜易伤"): {"vuln_on_hit": 0.15},
    ("skadi", "破冰增伤"): {"cond_bonus": {"stunned": 0.35}},
    ("skadi", "寒霜减速"): {"slow_pct": 0.15},
    ("skadi", "冻结概率提升"): {"stun_chance_set": 0.35},
    ("skadi", "冻结时长"): {"stun_duration": 0.4},
    ("skadi", "破冰伤害"): {"cond_bonus": {"stunned": 0.20}},
    ("thor", "连锁增伤"): {"chain_mult": 0.25},
    ("thor", "麻痹增伤"): {"cond_bonus": {"stunned": 0.30}},
    ("thor", "连锁提前"): {"passive_multi": 1, "passive_multi_delta": -3},
    ("thor", "多跳一次"): {"chain": 1},
    ("thor", "眩晕概率提升"): {"stun_chance_set": 0.40},
    ("thor", "眩晕时长"): {"stun_duration": 0.4},
    ("thor", "雷链延展"): {"chain_radius": 0.50},
    ("xuanming", "场域增伤"): {"burn_dps": 0.15},
    ("xuanming", "冰结增伤"): {"cond_bonus": {"slowed": 0.25}},
    ("xuanming", "寒霜扩散"): {"skill_radius": 0.20},
    ("xuanming", "场域延展"): {"skill_radius": 0.30},
    ("xuanming", "寒伤加剧"): {"burn_dps": 0.01},
    ("xuanming", "极寒减速"): {"slow_pct_set": 0.35},
    ("jiangziya", "眩晕增伤"): {"cond_bonus": {"stunned": 0.25}},
    ("jiangziya", "回能打击"): {"energy_on_hit": 5.0},
    ("jiangziya", "回能提升"): {"skill_extra": 1},
    ("jiangziya", "眩晕概率提升"): {"stun_chance_set": 0.40},
    ("jiangziya", "眩晕时长"): {"stun_duration": 0.5},
    ("kaguya", "护佑增伤"): {"cond_bonus": {"self_shielded": 0.15}},
    ("kaguya", "光弹回血"): {"team_heal_on_kill": 0.01},
    ("kaguya", "月华减速"): {"slow_pct": 0.10},
    ("kaguya", "守护强化"): {"low_hp_reduce": 0.30},
    ("kaguya", "结界充能"): {"shield_charge": 0.07},
    ("kaguya", "护盾加厚"): {"skill_heal_mult": 0.30},
    ("amaterasu", "光环增伤"): {"team_atk_add": 0.10},
    ("amaterasu", "光愈"): {"team_heal_on_kill": 0.005},
    ("amaterasu", "光灼"): {"burn_dps": 0.10, "burn_duration": 1.5},
    ("amaterasu", "普照加速"): {"team_regen_add": 0.005},
    ("amaterasu", "攻光环强化"): {"skill_mult": 0.08},
    ("amaterasu", "光环延展"): {"skill_radius": 0.50},
    ("athena", "战阵增伤"): {"team_atk_add": 0.10},
    ("athena", "盾击"): {"knock_chance": 0.20, "knockback": 40.0},
    ("athena", "盾弹"): {"chain": 1},
    ("athena", "战阵冷却"): {"skill_cd": 0.08},
    ("athena", "充能加速"): {"skill_cd": 0.30},
    ("athena", "铁壁"): {"team_dmg_reduce": 0.20},
    ("odin", "先知增伤"): {"atk_mult": 0.20},
    ("odin", "英灵加持"): {"atk_mult": 0.30},
    ("odin", "先知频率"): {"dmg_taken_down": 0.10},
    ("odin", "减伤提升"): {"dmg_taken_down": 0.10},
    ("odin", "英灵复苏"): {"revive_hp_add": 0.15},
    ("odin", "贯穿神枪"): {"pierce": 1},
}


def effect_for(hid, category, name, desc):
    key = (hid, name)
    if key in OVERRIDES:
        return dict(OVERRIDES[key])
    out = {}
    if category == "主技能解锁":
        return {}

    if category == "普攻增伤":
        # 暴击类
        cr = pct(desc, r"暴击率\s*\+\s*([\d.]+)%")
        cd = pct(desc, r"暴击伤害\s*\+\s*([\d.]+)%")
        if cr is not None:
            add(out, "crit_rate", cr)
        if cd is not None:
            add(out, "crit_dmg", cd)
        if out:
            return out
        # 条件增伤
        m = re.search(r"对被嘲讽目标.*?([\d.]+)%", desc)
        if m:
            cond(out, "stunned", float(m.group(1)) / 100.0)
            return out
        m = re.search(r"对被击退敌人.*?([\d.]+)%", desc)
        if m:
            cond(out, "knocked", float(m.group(1)) / 100.0)
            return out
        m = re.search(r"对移动中敌人.*?([\d.]+)%", desc)
        if m:
            cond(out, "moving", float(m.group(1)) / 100.0)
            return out
        m = re.search(r"对已灼烧目标.*?([\d.]+)%", desc)
        if m:
            cond(out, "burning", float(m.group(1)) / 100.0)
            return out
        m = re.search(r"对(?:眩晕|麻痹)目标.*?([\d.]+)%", desc)
        if m:
            cond(out, "stunned", float(m.group(1)) / 100.0)
            return out
        m = re.search(r"对(?:减速|冻结)目标.*?([\d.]+)%", desc)
        if m:
            cond(out, "slowed", float(m.group(1)) / 100.0)
            return out
        m = re.search(r"对血量\s*<\s*[\d.]+%.*?([\d.]+)%", desc)
        if m:
            cond(out, "low_hp", float(m.group(1)) / 100.0)
            return out
        m = re.search(r"对(?:残血|血量低于\s*[\d.]+%).*?([\d.]+)%", desc)
        if m:
            cond(out, "low_hp", float(m.group(1)) / 100.0)
            return out
        m = re.search(r"对血量\s*>\s*[\d.]+%.*?([\d.]+)%", desc)
        if m:
            cond(out, "high_hp", float(m.group(1)) / 100.0)
            return out
        m = re.search(r"对\s*BOSS.*?([\d.]+)%", desc)
        if m:
            cond(out, "boss", float(m.group(1)) / 100.0)
            return out
        m = re.search(r"护盾存在时.*?([\d.]+)%", desc)
        if m:
            cond(out, "self_shielded", float(m.group(1)) / 100.0)
            return out
        m = re.search(r"血量越低.*?([\d.]+)%", desc)
        if m:
            cond(out, "self_low_hp", float(m.group(1)) / 100.0)
            return out
        m = re.search(r"光环内队友普攻伤害\s*\+\s*([\d.]+)%", desc)
        if m:
            add(out, "team_atk_add", float(m.group(1)) / 100.0)
            return out
        m = re.search(r"技能生效期间全队伤害\s*\+\s*([\d.]+)%", desc)
        if m:
            add(out, "team_atk_add", float(m.group(1)) / 100.0)
            return out
        m = re.search(r"分身攻击伤害\s*\+\s*([\d.]+)%", desc)
        if m:
            add(out, "clone_damage", float(m.group(1)) / 100.0)
            return out
        # 持续伤害 / 溅射 / 连锁
        if "灼烧持续伤害" in desc or "持续毒伤害" in desc or "场域内持续伤害" in desc:
            v = pct(desc, r"\+\s*([\d.]+)%", 0.15)
            add(out, "burn_dps", v)
            return out
        if "溅射伤害" in desc:
            v = pct(desc, r"\+\s*([\d.]+)%", 0.30)
            add(out, "explode_mult", v)
            return out
        if "连锁弹跳伤害" in desc or "连锁伤害" in desc:
            v = pct(desc, r"\+\s*([\d.]+)%", 0.25)
            add(out, "chain_mult", v)
            return out
        # 单纯百分比增伤
        m = re.search(r"(?:基础伤害|普攻伤害|伤害)\s*\+\s*([\d.]+)%", desc)
        if m:
            add(out, "atk_mult", float(m.group(1)) / 100.0)
            return out
        if "普攻命中回复自身" in desc:
            add(out, "energy_on_hit", num(desc, r"([\d.]+)\s*点能量", 5.0))
            return out
        # 默认：普攻增伤
        add(out, "atk_mult", 0.10)
        return out

    if category == "普攻形态":
        # 攻速
        m = re.search(r"攻速\s*\+\s*([\d.]+)%", desc)
        if m:
            add(out, "atk_speed", float(m.group(1)) / 100.0)
            # 同时带目标数的条目（如横扫拳）继续补
        # 目标数
        m = re.search(r"(?:同时攻击|攻击|命中)\s*(\d+)\s*个目标", desc)
        if m:
            add(out, "targets", int(m.group(1)) - 1)
        m2 = re.search(r"(?:一次射出|一次投掷|一次普攻攻击|一次攻击|同时锁定)\s*(\d+)\s*(?:枚|块|面|支|个)?", desc)
        if m2:
            add(out, "targets", int(m2.group(1)) - 1)
        # 溅射
        if "溅射" in desc:
            add(out, "explode_radius", 35.0)
            add(out, "explode_mult", 0.5)
        # 穿透
        if "穿透" in desc or "贯穿" in desc:
            if re.search(r"穿过\s*2\s*个", desc) or "双重穿透" in desc:
                add(out, "pierce", 2)
            else:
                add(out, "pierce", 1)
        # 弹射 / 连锁
        if "弹射" in desc or "弹跳" in desc or "连锁" in desc:
            add(out, "chain", 1)
        # 分身概率
        m = re.search(r"分身触发概率提升至\s*([\d.]+)%", desc)
        if m:
            add(out, "clone_chance_set", float(m.group(1)) / 100.0)
        # 阈值降低
        m = re.search(r"从\s*(\d+)\s*[次发].*?降至\s*(\d+)", desc)
        if m:
            add(out, "passive_multi", 1)
            add(out, "passive_multi_delta", int(m.group(2)) - int(m.group(1)))
        # 弹跳距离
        m = re.search(r"弹跳距离\s*\+\s*([\d.]+)%", desc)
        if m:
            add(out, "chain_radius", float(m.group(1)) / 100.0)
        # 击退距离
        m = re.search(r"击退距离\s*\+\s*([\d.]+)%", desc)
        if m:
            add(out, "knockback_mult", float(m.group(1)) / 100.0)
        # 减速
        m = re.search(r"附带\s*([\d.]+)%\s*减速", desc)
        if m:
            add(out, "slow_pct", float(m.group(1)) / 100.0)
        # 灼烧
        if "灼烧" in desc:
            add(out, "burn_dps", 0.10)
            add(out, "burn_duration", 1.5)
        # 落雷
        if "落雷" in desc:
            add(out, "chain", 1)
        # 光柱/弹道加宽
        if "加宽" in desc or "宽度" in desc:
            add(out, "explode_radius", 20.0)
        # 范围扩大但没有目标数
        if "范围扩大" in desc and "targets" not in out:
            add(out, "targets", 1)
        if out:
            return out
        add(out, "atk_speed", 0.10)
        return out

    # 流派专精
    # 明确数值型
    m = re.search(r"减伤.*?([\d.]+)%", desc)
    if m and "宝塔" not in desc:
        add(out, "dmg_taken_down", float(m.group(1)) / 100.0)
    m = re.search(r"生命上限\s*\+\s*([\d.]+)%", desc)
    if m:
        add(out, "hp", float(m.group(1)) / 100.0)
    m = re.search(r"每秒回复\s*([\d.]+)%", desc)
    if m:
        add(out, "hp_regen", float(m.group(1)) / 100.0)
    m = re.search(r"护盾.*?([\d.]+)\s*点", desc)
    if m:
        add(out, "shield_max", float(m.group(1)))
    m = re.search(r"全队攻速.*?([\d.]+)%", desc)
    if m:
        add(out, "team_speed_add", float(m.group(1)) / 100.0)
    m = re.search(r"全队攻击\s*\+\s*([\d.]+)%", desc)
    if m:
        add(out, "team_atk_add", float(m.group(1)) / 100.0)
    m = re.search(r"技能冷却.*?([\d.]+)%", desc)
    if m:
        add(out, "skill_cd", float(m.group(1)) / 100.0)
    m = re.search(r"技能范围.*?([\d.]+)%", desc)
    if m:
        add(out, "skill_radius", float(m.group(1)) / 100.0)
    m = re.search(r"技能伤害\s*\+\s*([\d.]+)%", desc)
    if m:
        add(out, "skill_mult", float(m.group(1)) / 100.0)
    m = re.search(r"技能治疗.*?([\d.]+)%", desc)
    if m:
        add(out, "skill_heal_mult", float(m.group(1)) / 100.0)
    m = re.search(r"(?:技能持续|大招持续).*?([\d.]+)\s*s", desc)
    if m:
        add(out, "skill_duration", float(m.group(1)))
    m = re.search(r"眩晕概率提升至\s*([\d.]+)%", desc)
    if m:
        add(out, "stun_chance_set", float(m.group(1)) / 100.0)
    m = re.search(r"眩晕时长\s*\+\s*([\d.]+)s", desc)
    if m:
        add(out, "stun_duration", float(m.group(1)))
    m = re.search(r"减速效果提升至\s*([\d.]+)%", desc)
    if m:
        add(out, "slow_pct_set", float(m.group(1)) / 100.0)
    m = re.search(r"减速持续.*?([\d.]+)s", desc)
    if m:
        add(out, "slow_duration", float(m.group(1)))
    m = re.search(r"冻结概率提升至\s*([\d.]+)%", desc)
    if m:
        add(out, "stun_chance_set", float(m.group(1)) / 100.0)
    m = re.search(r"冻结时长\s*\+\s*([\d.]+)s", desc)
    if m:
        add(out, "stun_duration", float(m.group(1)))
    if "灼烧效果可叠加" in desc:
        add(out, "dot_max_stacks", 2)
    m = re.search(r"灼烧目标移速降低\s*([\d.]+)%", desc)
    if m:
        add(out, "slow_pct", float(m.group(1)) / 100.0)
    if "灼烧击杀" in desc:
        add(out, "energy_on_kill", 5.0)
    m = re.search(r"毒持续时间\s*\+\s*([\d.]+)s", desc)
    if m:
        add(out, "burn_duration", float(m.group(1)))
    m = re.search(r"中毒敌人攻击力降低\s*([\d.]+)%", desc)
    if m:
        add(out, "enemy_atk_down", float(m.group(1)) / 100.0)
    if "击杀减 CD" in desc:
        add(out, "kill_cd_bonus", 0.5)
    m = re.search(r"护盾期间充能速度.*?([\d.]+)%", desc)
    if m:
        add(out, "shield_charge", float(m.group(1)) / 100.0)
    m = re.search(r"低血量队友减伤.*?([\d.]+)%", desc)
    if m:
        add(out, "low_hp_reduce", float(m.group(1)) / 100.0)
    m = re.search(r"护盾值提升\s*([\d.]+)%", desc)
    if m:
        add(out, "skill_heal_mult", float(m.group(1)) / 100.0)
    if "被动回血间隔" in desc:
        add(out, "team_regen_add", 0.005)
    m = re.search(r"大招攻击加成提升至\s*([\d.]+)%", desc)
    if m:
        add(out, "skill_mult", float(m.group(1)) / 100.0)
    m = re.search(r"战阵冷却.*?([\d.]+)%", desc)
    if m:
        add(out, "skill_cd", float(m.group(1)) / 100.0)
    m = re.search(r"全队减伤.*?([\d.]+)%", desc)
    if m:
        add(out, "team_dmg_reduce", float(m.group(1)) / 100.0)
    m = re.search(r"复活回血比例提升至\s*([\d.]+)%", desc)
    if m:
        add(out, "revive_hp_add", float(m.group(1)) / 100.0)
    m = re.search(r"击杀后获得\s*([\d.]+)%\s*攻速", desc)
    if m:
        add(out, "kill_haste", float(m.group(1)) / 100.0)
    m = re.search(r"血量越低.*?最高\s*\+\s*([\d.]+)%", desc)
    if m:
        cond(out, "self_low_hp", float(m.group(1)) / 100.0)
    m = re.search(r"每次击退敌人获得\s*([\d.]+)%\s*临时护盾", desc)
    if m:
        add(out, "shield_on_knockback", float(m.group(1)) / 100.0)
    m = re.search(r"落地后眩晕\s*([\d.]+)s", desc)
    if m:
        add(out, "stun_on_knockback", float(m.group(1)))
    m = re.search(r"穿透命中降低敌人\s*([\d.]+)%\s*防御", desc)
    if m:
        add(out, "vuln_on_hit", float(m.group(1)) / 100.0)
    m = re.search(r"穿透射击暴击率\s*\+\s*([\d.]+)%", desc)
    if m:
        add(out, "crit_rate", float(m.group(1)) / 100.0)
    m = re.search(r"受到伤害\s*\+\s*([\d.]+)%", desc)
    if m:
        add(out, "vuln_on_hit", float(m.group(1)) / 100.0)
    if "BOSS 目标标记" in desc or "BOSS目标标记" in desc:
        add(out, "boss_vuln_mult", 2.0)
    m = re.search(r"连锁命中有\s*([\d.]+)%\s*概率造成\s*([\d.]+)s\s*麻痹", desc)
    if m:
        add(out, "stun_chance", float(m.group(1)) / 100.0)
        add(out, "stun_duration", float(m.group(2)))
    if "雷霆上限" in desc:
        add(out, "chain", 3)
    if "场域范围" in desc:
        add(out, "skill_radius", 0.30)
    if "每秒最大生命伤害比例提升" in desc:
        add(out, "burn_dps", 0.01)
    if "极寒减速" in desc:
        add(out, "slow_pct_set", 0.35)
    if "嘲讽目标数量上限" in desc:
        add(out, "taunt_extra", 1)
    m = re.search(r"被嘲讽目标攻击力降低\s*([\d.]+)%", desc)
    if m:
        add(out, "enemy_atk_down", float(m.group(1)) / 100.0)
    m = re.search(r"嘲讽期间自身额外减伤\s*([\d.]+)%", desc)
    if m:
        add(out, "taunt_reduce", float(m.group(1)) / 100.0)
    if "铜墙铁壁" in desc:
        add(out, "dmg_taken_down", 0.07)
    if "战意上限" in desc:
        add(out, "dmg_taken_down", 0.10)
    m = re.search(r"攻击回血比例提升至\s*([\d.]+)%", desc)
    if m:
        add(out, "lifesteal", float(m.group(1)) / 100.0)
    if "怒意延续" in desc:
        add(out, "kill_haste", 0.10)
    m = re.search(r"普攻扣血量降低至\s*([\d.]+)%", desc)
    if m:
        add(out, "self_damage_down", float(m.group(1)) / 100.0)
    if "神行强化" in desc:
        add(out, "team_speed_add", 0.06)
    if "持续传令" in desc:
        add(out, "skill_duration", 3.0)
    if "疾风步" in desc:
        add(out, "team_speed_add", 0.03)
    if "不息精进" in desc:
        add(out, "energy_regen", 0.30)
    if "衔石延长" in desc:
        add(out, "skill_duration", 2.0)
    if "磐石护体" in desc:
        add(out, "dmg_taken_down", 0.12)
    if "追猎" in desc:
        add(out, "kill_haste", 0.15)
    if "破甲箭" in desc:
        add(out, "boss_vuln_mult", 2.0)
    if "光蚀" in desc:
        add(out, "vuln_on_hit", 0.15)
    if "灼烧余威" in desc:
        add(out, "burn_dps", 0.10)
        add(out, "burn_duration", 1.5)
    if "致命光芒" in desc:
        add(out, "crit_rate", 0.20)
    if "宝塔金身" in desc:
        add(out, "hp", 0.30)
    if "天王威仪" in desc:
        add(out, "skill_radius", 0.50)
    if "护体神光" in desc:
        add(out, "dmg_taken_down", 0.15)
    if "分身扰敌" in desc:
        add(out, "slow_pct", 0.15)
    if "猴群威势" in desc:
        add(out, "atk_mult", 0.12)
    if "身法精进" in desc:
        add(out, "dodge", 0.12)
    if "先知频率" in desc:
        add(out, "dmg_taken_down", 0.10)
    if "减伤提升" in desc:
        add(out, "dmg_taken_down", 0.10)
    if "英灵复苏" in desc:
        add(out, "revive_hp_add", 0.15)

    if out:
        return out
    # 兜底：所有卡都必须有实际效果，不允许空牌。
    add(out, "dmg_taken_down", 0.05)
    return out


def parse_xml():
    raw = open(XML_PATH, encoding="utf-8").read()
    root = ET.fromstring("<root>" + raw + "</root>")
    children = list(root)
    heroes = []
    for i, node in enumerate(children):
        if node.tag != "h2":
            continue
        hero_label = "".join(node.itertext()).strip()
        hero_name = re.sub(r"\s*R\d+\s*$", "", hero_label).strip()
        table = None
        for nxt in children[i + 1:]:
            if nxt.tag == "table":
                table = nxt
                break
            if nxt.tag in ("h1", "h2"):
                break
        if table is None:
            continue
        rows = []
        for tr in table.findall(".//tr"):
            cells = ["".join(td.itertext()).strip() for td in tr.findall("td")]
            if len(cells) >= 3:
                rows.append(cells[:3])
        heroes.append((hero_name, rows))
    return heroes


def build():
    load_hero_names()
    heroes = parse_xml()
    assert len(heroes) == 25, "英雄数量不是 25：%d" % len(heroes)
    out = {
        "version": 2,
        "source": "docs/heroes/skills_choice_v1.xml",
        "note": "25 人专属战斗三选一 v2：每人 10 张（普攻增伤3/普攻形态3/流派专精3/主技能解锁1），共 250 张；卡池只按上阵英雄出，每张唯一，不设 tier 递进；技能解锁牌一次性、5 级后可出。",
        "heroes": {},
    }
    total = 0
    warn = []
    for hero_name, rows in heroes:
        hid = HERO_NAME_TO_ID.get(hero_name, "")
        assert hid, "未找到英雄 id：%s" % hero_name
        assert len(rows) == 10, "%s 不是 10 条：%d" % (hero_name, len(rows))
        counts = {}
        cards = []
        for idx, (category, name, desc) in enumerate(rows, 1):
            line = CATEGORY_TO_LINE.get(category)
            assert line, "%s 未知分类：%s" % (hero_name, category)
            counts[category] = counts.get(category, 0) + 1
            eff = effect_for(hid, category, name, desc)
            if not eff:
                assert line == "skill", "%s/%s 无效果" % (hero_name, name)
            for k, v in eff.items():
                assert k in VALID_CHANNELS, "%s/%s 非法通道 %s" % (hero_name, name, k)
                if k != "cond_bonus":
                    assert isinstance(v, (int, float)), "%s/%s 通道 %s 不是数值" % (hero_name, name, k)
            cards.append({
                "id": "%s_%s%d" % (hid, LINE_PREFIX[line], idx),
                "line": line,
                "tier": 0,
                "name": name,
                "rarity": LINE_RARITY[line],
                "desc": desc,
                "effect": eff,
            })
            total += 1
        assert counts == {"普攻增伤": 3, "普攻形态": 3, "流派专精": 3, "主技能解锁": 1}, "%s 分类不是 3/3/3/1：%s" % (hero_name, counts)
        out["heroes"][hid] = {"name": hero_name, "cards": cards}
    assert len(out["heroes"]) == 25, "英雄不是 25 人"
    assert total == 250, "卡数不是 250：%d" % total
    # 同一英雄内卡名不重复；跨英雄允许同名（如“越战越勇”“连锁增伤”），用 id 区分。
    for hid, entry in out["heroes"].items():
        hnames = [c["name"] for c in entry["cards"]]
        assert len(hnames) == len(set(hnames)), "%s 存在重名卡：%s" % (hid, [n for n in hnames if hnames.count(n) > 1])
    with open(OUT_PATH, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=2)
    print("OK heroes=%d cards=%d -> %s" % (len(out["heroes"]), total, OUT_PATH))
    if warn:
        print("WARN", warn)


if __name__ == "__main__":
    build()
