# 抖音小游戏接入说明（Godot 4.5.2 + ttsdk 1.0.3）

> 本文记录当前工程接入抖音小游戏的已核实事实、平台硬约束、导出流程与待办边界。
> 涉及英雄 / 技能 / 怪物 / 关卡数值均为占位虚构创作，后续在编辑器内调平衡。

## 1. 环境与版本

| 项 | 现状 | 备注 |
| --- | --- | --- |
| 引擎 | Godot 4.5.2-stable 标准版（非 .NET/Mono） | 官方仅支持 Godot 4.5；4.7.2 学习环境不可用于本工程导出 |
| 语言 | GDScript | 平台不支持 C# |
| SDK | ttsdk 1.0.3（2026/1/28） | 位于 `addons/ttsdk/`（运行时）、`addons/ttsdk.editor/`（导出平台） |
| 导出平台 | `tt-minigame`、`tt-minigame-subpackage` | 由编辑器插件注册，工程 `project.godot` 已启用两个插件 |
| 开发者工具 | 抖音开发者工具 4.5.7 | 导入导出产物后调试 / 上传 |
| 运行时桥接 | 全局 Autoload `tt`（由 ttsdk 插件启用时注入） | 业务代码经 `PlatformBridge` / `AdManager` / `PaymentManager` 间接调用，不直接耦合 |

## 2. 平台硬约束（导出前必须满足）

- 渲染：Compatibility 渲染器、WebGL2；纹理使用 ASTC / ETC2（工程已设 `texture/vram_compression/import_etc2_astc=true`）。
- 方向：竖屏 720×1280，`window/handheld/orientation=1`。
- 不支持：C#、业务侧 GDExtension 扩展、多线程、TCP/UDP、WebRTC。
- 打包产物：`.pck` 导出后按平台规则重命名（开 brotli 为 `.br`，否则 `.bin`）；代码内仍可用 `.pck` 路径加载。
- 导出 pack 须剔除编辑器插件目录 `addons/ttsdk.editor`。
- 不支持自定义导出模板；模板由 SDK 自带（`addons/ttsdk.editor/templates/web_debug.zip` / `web_release.zip`）。

## 3. 导出流程（编辑器内）

1. 打开工程：Godot 4.5.2 编辑器 → 导入 `D:\Projects\dytfyx`。
2. 菜单 **项目 → 导出**，新增预设选择 `tt-minigame`。
3. 在预设参数填写 **App ID**（`douyin/app_id`）；未填时校验报 `app_id is missing.`。
4. 选择导出目录执行 Export Project，生成小游戏项目（含 `project.config.json` 等）。
5. 用抖音开发者工具导入该目录，选择对应 AppID，在模拟器 / 真机调试后上传。

### 导出验证记录（2026-12-04）

- AppID 已接入：`ttd48ca2314aff854002`，写入 `export_presets.cfg` 的 `douyin/app_id`。
- 本地 `--export-debug` 与 `--export-release` 均退出码 0，产物落在 `export/`：`project.config.json`、`game.json`、`game.js`、`godot.config.js`、`godot.launcher.js`、`godot/godot.js`、`godot/godot.wasm.br`、`godot/main.bin`。
- `project.config.json` 已正确写入 appid、项目名、引擎版本 4.5.2；`game.json` 为竖屏 portrait、WebGL2 开启。
- **尚未验证**：用抖音开发者工具导入 `export/` 目录做模拟器/真机预览与上传（需登录开发者账号，GUI 操作）。

### 导出踩坑（已修正）

- 渲染器磁盘键名须为 `renderer/rendering_method="gl_compatibility"`（含 mobile 同名项）；写成 `compatibility` 不被识别。
- 纹理压缩磁盘键名为 `textures/vram_compression/import_etc2_astc=true`（复数 `textures`，无 `rendering/` 前缀）；平台校验读取路径为 `rendering/textures/vram_compression/import_etc2_astc`。
- 平台脚本会把输出目录归一到所传路径的上级目录，debug/release 两次导出会互相覆盖；需分产物时在编辑器 GUI 分别选目录。
- 导出后 `godot/main.pck` 与 `main.bin` 并存属正常残留，开发者工具读取 `main.bin`。
- 导出 pack 已通过 `exclude_filter` 剔除编辑器插件目录 `addons/ttsdk.editor`。

## 4. 已核实的 SDK 接口（`addons/ttsdk/api/tt.gd`）

| 能力 | SDK 入口 | 说明 |
| --- | --- | --- |
| 登录 | `tt.login_async()` / `tt.login(...)` | 返回 `code` / `anonymous_code` / `is_login`，`success` / `fail` / `complete` 信号 |
| 授权 | `tt.authorize(...)` / `tt.authorize_async()` | 抖音开放授权 |
| 分享 | `tt.share_app_message(...)` | 属性 `title` / `desc` / `extra` / `query` / `template_id`；`success` / `fail` 信号 |
| 好友分享 | `tt.share_message_to_friend(...)` | |
| 激励视频 | `tt.create_rewarded_video_ad({ "adUnitId": id })` | `load()` / `show()` / `destroy()`；`on_close(arg.is_ended)` / `on_error` / `on_load` |
| 插屏 | `tt.create_interstitial_ad({ "adUnitId": id })` | `load()` / `show()` / `destroy()`；`on_close()` / `on_error` / `on_load` |
|  Banner | `tt.create_banner_ad({ "adUnitId": id })` | |
| 系统信息 | `tt.get_system_info()` / `tt.get_system_info_sync()` / `tt.get_env_info_sync()` | |
| 订阅 / 关注 | `tt.request_feed_subscribe(...)` / `tt.request_subscribe_message(...)` | |
| 分析上报 | `tt.report_analytics(event, data)` | |
| 分包 | `tt.load_subpackage(...)` | 对应 `tt-minigame-subpackage` 平台 |

## 5. 桥接层现状（本地 Mock → 阶段 D 接通）

- `scripts/platform_bridge.gd`：登录 / 分享 / 云存档占位；`_runtime` 切换 `mock` / `tt`。
- `scripts/ad_manager.gd`：激励 / 插屏 Mock；广告位 ID 字典 `_ad_units` 待后台建位后填入。
- `scripts/payment_manager.gd`：商品目录读取 + Mock 拒绝；真实支付链路预留。

### 尚未被 SDK 1.0.3 GDScript 封装覆盖的能力

- **内购 / 支付 / 下单**：`addons/ttsdk/api/` 内无 payment / order / purchase 相关类（已检索 0 命中）。真实内购需阶段 E 经服务端下单、平台支付、服务端回调验发链路接入，具体支付接口以后续 SDK 与平台文档为准。
- **云存储 / 云存档**：当前封装层未暴露；本地阶段沿用 `SaveManager` 本地 JSON 存档。

## 6. 变现前置条件（平台口径）

- 广告（激励视频 / 插屏）：游戏已上线且前一日 DAU > 50，方可在后台创建广告位。
- 内购：主体认证 + 游戏资质（含版号等）+ 收款商户 + 结算账户 + 游戏币汇率 + 服务端下单 / 回调 / 签名校验。

## 7. 待办与未决项

- [ ] 提供 / 创建小游戏 AppID，完成首次 `tt-minigame` 真实打包并在开发者工具跑通。
- [ ] 阶段 D：在 `PlatformBridge` 接通登录 / 分享；在 `AdManager` 接通激励 / 插屏（填广告位 ID）。
- [ ] 阶段 E：内购服务端链路与资质确认。
- [ ] 未决：开发者主体类型（个人 / 企业）、软著 / 版号情况、首发关卡数量、是否首发排行榜 / 云存档、美术资源路线、正式游戏名。
