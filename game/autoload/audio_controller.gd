extends Node
## Music (one looping track at a time, with fades) and sound effects (a small pool of players).

const SFX_POOL_SIZE := 4

var _music_player: AudioStreamPlayer = null
var _sfx_players: Array[AudioStreamPlayer] = []
var _current_music_id: String = ""

const MUSIC_TRACKS: Dictionary = {
	"menu": "res://assets/audio/music/main_menu_theme.mp3",
	"world": "res://assets/audio/music/world_exploration_bgm.mp3",
	"minigame": "res://assets/audio/music/minigame_bgm.mp3",
	"epilogue": "res://assets/audio/music/ending_epilogue_bgm.ogg"
}

## On the web the songs are not in the game's package, so the game starts sooner. They are fetched from
## the music/ folder beside the page (tools/build_web.sh puts them there), the wanted one first.
const WEB_TRACKS: Dictionary = {
	"menu": "music/main_menu_theme.ogg",
	"world": "music/world_exploration_bgm.mp3",
	"minigame": "music/minigame_bgm.ogg",
	"epilogue": "music/ending_epilogue_bgm.ogg"
}

const SFX_SOUNDS: Dictionary = {
	"ui_confirm": "res://assets/audio/sfx/ui_confirm.wav",
	"ui_move": "res://assets/audio/sfx/ui_move.wav",
	"ui_open": "res://assets/audio/sfx/ui_open.wav",
	"ui_close": "res://assets/audio/sfx/ui_close.wav",
	"correct": "res://assets/audio/sfx/correct_ding.wav",
	"wrong": "res://assets/audio/sfx/wrong_buzz.wav",
	"plant": "res://assets/audio/sfx/dig_thud.wav",
	"harvest": "res://assets/audio/sfx/success_fanfare.wav",
	"catch": "res://assets/audio/sfx/catch_chime.wav",
	"failure": "res://assets/audio/sfx/failure_sad.wav",
	"brew_swish": "res://assets/audio/sfx/brew_swish.wav",
	"brew_pop": "res://assets/audio/sfx/brew_pop.wav",
	"brew_fanfare": "res://assets/audio/sfx/brew_fanfare.wav",
	"urgency": "res://assets/audio/sfx/urgency_tick.wav"
}

func _ready() -> void:
	_setup_music_player()
	_setup_sfx_pool()
	if OS.has_feature("web"):
		_setup_web_music()
	print("[AudioController] Initialized")

func _setup_music_player() -> void:
	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	_music_player.bus = _bus_or_master("Music")
	add_child(_music_player)

func _setup_sfx_pool() -> void:
	for i in SFX_POOL_SIZE:
		var player := AudioStreamPlayer.new()
		player.name = "SFXPlayer%d" % i
		player.bus = _bus_or_master("SFX")
		add_child(player)
		_sfx_players.append(player)

# ============================================
# MUSIC
# ============================================

func play_music(music_id: String, fade_in: bool = true) -> void:
	if music_id == _current_music_id and _music_player.playing:
		return

	if not MUSIC_TRACKS.has(music_id):
		push_warning("Unknown music: %s" % music_id)
		return

	_current_music_id = music_id
	var stream := _music_stream(music_id)
	if stream == null:
		# Still on its way: _on_web_track starts it when it lands, if it is still the one wanted.
		_music_player.stop()
		return
	stream.set("loop", true)
	_music_player.stream = stream

	if fade_in:
		_music_player.volume_db = -40
		_music_player.play()
		var tween = create_tween()
		tween.tween_property(_music_player, "volume_db", 0.0, 1.0)
	else:
		_music_player.volume_db = 0
		_music_player.play()

func _music_stream(music_id: String) -> AudioStream:
	if not OS.has_feature("web"):
		return load(MUSIC_TRACKS[music_id])
	if not _web_streams.has(music_id):
		_web_queue.erase(music_id)
		_web_queue.push_front(music_id)
		_fetch_next()
	return _web_streams.get(music_id)

var _web_streams := {}
var _web_queue: Array = []
var _web_request: HTTPRequest = null
var _web_fetching := ""

func _setup_web_music() -> void:
	_web_request = HTTPRequest.new()
	_web_request.request_completed.connect(_on_web_track)
	add_child(_web_request)
	_web_queue = WEB_TRACKS.keys()

func _fetch_next() -> void:
	if _web_fetching != "" or _web_queue.is_empty():
		return
	var id: String = _web_queue.pop_front()
	if _web_streams.has(id):
		_fetch_next()
		return
	var url = JavaScriptBridge.eval("new URL('%s', window.location.href).href" % WEB_TRACKS[id])
	if _web_request.request(str(url)) == OK:
		_web_fetching = id

func _on_web_track(_result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var id := _web_fetching
	_web_fetching = ""
	if code == 200:
		if (WEB_TRACKS[id] as String).ends_with(".ogg"):
			_web_streams[id] = AudioStreamOggVorbis.load_from_buffer(body)
		else:
			var mp3 := AudioStreamMP3.new()
			mp3.data = body
			_web_streams[id] = mp3
		print("[AudioController] fetched %s" % id)
		if id == _current_music_id and not _music_player.playing:
			play_music(id)
	else:
		push_warning("Music %s did not arrive (%d); the game goes on without it" % [id, code])
	_fetch_next()

func stop_music(fade_out: bool = true) -> void:
	if not _music_player.playing:
		return

	if fade_out:
		var tween = create_tween()
		tween.tween_property(_music_player, "volume_db", -40.0, 1.0)
		tween.tween_callback(_music_player.stop)
	else:
		_music_player.stop()

	_current_music_id = ""

# ============================================
# SFX
# ============================================

## `pitch` above 1 plays it higher and shorter, e.g. for a stir that speeds up.
func play_sfx(sfx_id: String, pitch: float = 1.0) -> void:
	if not SFX_SOUNDS.has(sfx_id):
		push_warning("Unknown SFX: %s" % sfx_id)
		return

	var stream = load(SFX_SOUNDS[sfx_id])
	if not stream:
		push_error("Failed to load SFX: %s" % sfx_id)
		return

	for player in _sfx_players:
		if not player.playing:
			player.stream = stream
			player.pitch_scale = pitch
			player.play()
			return

	# Every player is busy: cut off the first one.
	_sfx_players[0].stream = stream
	_sfx_players[0].pitch_scale = pitch
	_sfx_players[0].play()

func _bus_or_master(bus_name: String) -> String:
	# A missing bus is a hard error on the web build, so fall back to Master.
	return bus_name if AudioServer.get_bus_index(bus_name) >= 0 else "Master"
