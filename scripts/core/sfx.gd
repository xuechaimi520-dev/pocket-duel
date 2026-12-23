extends Node
## 全局音效（Autoload: Sfx）

const SFX_DIR := "res://audio/sfx/"
var _players: Array[AudioStreamPlayer] = []
var _cache := {}
var _bgm: AudioStreamPlayer
var _next := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_bgm = AudioStreamPlayer.new()
	_bgm.volume_db = -16.0
	add_child(_bgm)


func play(sfx_name: String, volume_db := -6.0) -> void:
	if AudioServer.get_driver_name() == "Dummy":
		return
	var stream: AudioStream = _cache.get(sfx_name)
	if stream == null:
		var path := SFX_DIR + sfx_name + ".wav"
		if not ResourceLoader.exists(path):
			return
		stream = load(path)
		_cache[sfx_name] = stream
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = stream
	p.volume_db = volume_db
	p.play()


func start_bgm() -> void:
	if AudioServer.get_driver_name() == "Dummy":
		return
	if _bgm.playing:
		return
	var path := "res://audio/bgm.wav"
	if not ResourceLoader.exists(path):
		return
	var stream: AudioStreamWAV = load(path)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = int(stream.get_length() * stream.mix_rate)
	_bgm.stream = stream
	_bgm.play()
