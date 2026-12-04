# dytfyx · 梦境护卫队

> 以下游戏设定、角色与数值均为**虚构创作**，仅用于原型开发练习。

一款基于 Godot 4.x 开发、目标上线抖音小游戏的竖屏休闲闯关 + 队伍护卫 + 梦灵收集养成游戏。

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
│   ├── dreamspirit/...tscn     # 梦灵收集养成
│   └── shop/shop.tscn          # 商店
├── scripts/
│   ├── save_manager.gd         # 存档 Autoload（占位）
│   ├── main.gd / battle.gd / team.gd / dreamspirit.gd / shop.gd
└── assets/                     # 图片、音频等资源
```

## 开发阶段进度

- [x] 阶段1：本地工程与 GitHub 仓库骨架（本仓库）
- [x] 阶段2（MVP 内核）：数据配置表、全局 Autoload、战斗循环（波次出怪/自动索敌开火/暴击穿透爆炸减速灼烧）、局内三选一技能构筑、局外养成与本地存档、主界面与导航骨架；已用 Godot 4.5.2 无头模式逐场景验证无脚本报错
- [ ] 阶段2 续：队伍编队/梦灵收集/商店充值界面（当前为占位骨架）、正式美术资源替换占位 emoji
- [ ] 阶段3：抖音小游戏适配（官方 SDK `ttsdk` 导出、登录/存档/分享/排行/广告）
- [ ] 阶段4：提审上线与数据迭代

## 抖音平台约束（开发时需避开）

GDScript 可用；不支持 C#、GDExtension、多线程、TCP/UDP；渲染用 Compatibility；纹理用 ASTC/ETC2。具体版本兼容以抖音开放平台最新官方文档为准。

## 本地环境状态

- [x] Node.js 24.22.3（`dymg` CLI 要求 24.x）
- [x] 抖音开发者工具 4.5.7
- [x] Godot **4.5.2-stable 标准版（非 .NET/Mono）**，独立目录 `D:\GodotDev\editor45`，与学习用 4.7.2 并存、不可混用。

> 注意：不要用 4.7.2 编辑器打开本工程，版本不一致会触发工程升级转换。

## 验证记录

- 引擎：`Godot_v4.5.2-stable_win64_console.exe --version` → `4.5.2.stable.official`
- 无头模式逐场景运行主界面/战斗/队伍/梦灵/商店/三选一弹窗，均无 SCRIPT ERROR / Parse Error。
