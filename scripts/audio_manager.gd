extends Node
## 音频管理（Autoload 占位）：二期接入音效与背景音乐。
## 当前为空实现，避免业务代码直接引用音频节点。

var _bgm_player: AudioStreamPlayer
var _sfx_player: AudioStreamPlayer

func _ready() -> void:
	_bgm_player = AudioStreamPlayer.new()
	_sfx_player = AudioStreamPlayer.new()
	add_child(_bgm_player)
	add_child(_sfx_player)

func play_bgm(_stream: AudioStream) -> void:
	# TODO(二期): 背景音乐循环播放
	pass

func play_sfx(_stream: AudioStream) -> void:
	# TODO(二期): 短音效播放
	pass
