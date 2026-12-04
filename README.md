# dytfyx · 萌仙镇妖塔

> 以下游戏设定、角色与数值均为**虚构创作**，仅用于原型开发练习。

一款基于 Godot 4.x 开发、目标上线抖音小游戏的竖屏休闲闯关 + 队伍护卫 + 仙灵抽卡收集养成游戏。

## 技术栈

- 引擎：Godot 4.x（GDScript，Compatibility 渲染器，WebGL2）
- 平台目标：抖音小游戏（阶段3 接入官方 Godot SDK 插件 `ttsdk` 导出）
- 版本管理：Git + GitHub

## 目录结构

```
dytfyx/
├── project.godot              # 工程配置（竖屏 720×1280、主场景、Autoload）
├── scenes/
│   ├── main/main.tscn          # 主界面
│   ├── battle/battle.tscn      # 战斗
│   ├── team/team.tscn         # 队伍编队
│   ├── dreamspirit/...tscn     # 仙灵抽卡收集养成
│   └── shop/shop.tscn          # 商店
├── scripts/
│   ├── save_manager.gd         # 存档 Autoload（占位）
│   ├── main.gd / battle.gd / team.gd / dreamspirit.gd / shop.gd
└── assets/                     # 图片、音频等资源
```

## 开发阶段进度

- [x] 阶段1：本地工程与 GitHub 仓库骨架（本仓库）
- [x] 阶段2（MVP 内核）：数据配置表、全局 Autoload、战斗循环（波次出怪/自动索敌开火/暴击穿透爆炸减速灼烧）、局内三选一技能构筑、局外养成与本地存档、主界面与导航骨架；已用 Godot 4.5.2 无头模式逐场景验证无脚本报错
- [x] 阶段2 续（队伍编队）：英雄列表、上阵/下阵、3 上阵位限制、解锁条件判定、攻击/生命汇总
- [x] 阶段2 续（局外养成）：英雄升级、城墙/武器强化界面，接金币/仙魄/陨铁消耗与派生数值，本地存档；仙灵抽卡、商店充值界面仍为占位骨架，待正式美术资源替换占位 emoji
- [x] 阶段3 准备：安装官方 `ttsdk` 1.0.3 导出插件（运行时 `ttsdk` + 编辑器 `ttsdk.editor`），无头编辑器加载通过；平台桥接/广告/内购 Mock 框架已按已核实 SDK 接口预留接入位（详见 `docs/douyin_integration.md`）
- [ ] 阶段3 续：提供小游戏 AppID 后完成首次 `tt-minigame` 真实打包，接通登录/分享/广告
- [ ] 阶段4：提审上线与数据迭代

## 抖音平台约束（开发时需避开）

GDScript 可用；不支持 C#、GDExtension、多线程、TCP/UDP、WebRTC；渲染用 Compatibility；纹理用 ASTC/ETC2；竖屏。具体版本兼容以抖音开放平台最新官方文档为准。接入细节与已核实接口对照见 `docs/douyin_integration.md`。

## 本地环境状态

- [x] Node.js 24.22.3（`dymg` CLI 要求 24.x）
- [x] 抖音开发者工具 4.5.7
- [x] Godot **4.5.2-stable 标准版（非 .NET/Mono）**，独立目录 `D:\GodotDev\editor45`，与学习用 4.7.2 并存、不可混用。

> 注意：不要用 4.7.2 编辑器打开本工程，版本不一致会触发工程升级转换。

## 验证记录

- 引擎：`Godot_v4.5.2-stable_win64_console.exe --version` → `4.5.2.stable.official`
- 无头模式逐场景运行主界面/战斗/队伍/仙灵/商店/三选一弹窗，均无 SCRIPT ERROR / Parse Error。
- ttsdk 1.0.3 插件启用后，48 个 SDK 全局类（TT、TTSDK、RewardedVideoAd、InterstitialAd、BannerAd 等）注册完成，GDExtension 校验通过，无脚本错误。
