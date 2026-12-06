extends Node
## 音频管理（Autoload 占位）：二期接入音效与背景音乐。
## 当前为空实现，避免业务代码直接引用音频节点。

var _bgm_player: AudioStreamPlayer
var _sfx_player: AudioStreamPlayer

## 表现层开关（战斗暂停面板可切换）；二期接入真实音频后据此静音。
var bgm_on: bool = true
var sfx_on: bool = true

func _ready() -> void:
	_bgm_player = AudioStreamPlayer.new()
	_sfx_player = AudioStreamPlayer.new()
	add_child(_bgm_player)
	add_child(_sfx_player)

func set_bgm_enabled(on: bool) -> void:
	bgm_on = on
	if not on and _bgm_player:
		_bgm_player.stop()

func set_sfx_enabled(on: bool) -> void:
	sfx_on = on
	if not on and _sfx_player:
		_sfx_player.stop()

func play_bgm(_stream: AudioStream) -> void:
	# TODO(二期): 背景音乐循环播放（受 bgm_on 控制）
	pass

func play_sfx(_stream: AudioStream) -> void:
	# TODO(二期): 短音效播放（受 sfx_on 控制）
	pass
