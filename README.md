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
- [ ] 阶段2：Godot 内核心玩法开发（主界面 → 战斗循环 → 养成系统 → 本地存档）
- [ ] 阶段3：抖音小游戏适配（官方 SDK 导出、登录/存档/分享/排行/广告）
- [ ] 阶段4：提审上线与数据迭代

## 抖音平台约束（开发时需避开）

GDScript 可用；不支持 C#、GDExtension、多线程、TCP/UDP；渲染用 Compatibility；纹理用 ASTC/ETC2。具体版本兼容以抖音开放平台最新官方文档为准。

## 本地环境状态

- [x] Node.js 24.22.3（`dymg` CLI 要求 24.x）
- [x] 抖音开发者工具 4.5.7
- [ ] Godot 编辑器 **4.5.2 标准版（非 .NET/Mono）**：抖音官方目前仅支持特定版本，推荐 4.5；本机现有 4.7.2 不可用于抖音导出，需并存安装 4.5.2。下载受网络限制，待获取后解压到独立目录。

> 注意：不要用 4.7.2 编辑器打开本工程，版本不一致会触发工程升级转换。
