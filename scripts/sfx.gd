extends Node
## Klänge und Musik. Gemischt aus freien Aufnahmen (tools/klang.py, QUELLEN.md) und gerechneten Klängen (tools/audio.py).
## Gibt es NAME_2, NAME_3 ... dazu, wird bei jedem Abspielen eine Fassung ausgelost.

const LOOPS := ["flamme", "motor0", "motor1", "motor2", "motor3", "quietschen", "turbo", "sturm", "wind", "musik_menue"]
const SONGS := 6
const EFFECTS := -3.5
const MUSIC := -2.5
var bank := {}
var sets := {}  # Klang -> alle Fassungen
var volume := 0.8
var music := 0.6
var tension := 0.0
var engine: AudioStreamPlayer
var squeal: AudioStreamPlayer
var boost: AudioStreamPlayer
var storm: AudioStreamPlayer
var air: AudioStreamPlayer
var _pool: Array[AudioStreamPlayer3D] = []
var _ui: Array[AudioStreamPlayer] = []
var _next := 0
var _next_ui := 0
var _last := {}  # Klang -> Zeit, damit Dauerfeuer nicht zum Brei wird
var _track := ""
var _music: Array[AudioStreamPlayer] = []
var _level: Array[float] = [0.0, 0.0]
var _order: Array[int] = []  # Reihenfolge der Kampfstücke, erst alle einmal
var _rev := 0.0
var _duck := 1.0  # Musik tritt zurück, wenn jemand spricht


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for f in ResourceLoader.list_directory("res://assets/audio"):
		if f.ends_with(".ogg") or f.ends_with(".wav"):
			var s: AudioStream = load("res://assets/audio/" + f)
			var name := f.get_basename()
			if s is AudioStreamOggVorbis and name in LOOPS:
				s.loop = true
			elif s is AudioStreamWAV and name in LOOPS:
				s.loop_mode = AudioStreamWAV.LOOP_FORWARD
				s.loop_end = int(s.get_length() * s.mix_rate)
			bank[name] = s
			var cut := name.rfind("_")
			var root := name.substr(0, cut) if cut > 0 and name.substr(cut + 1).is_valid_int() else name
			if not sets.has(root):
				sets[root] = []
			sets[root].append(s)
	engine = _player("")
	squeal = _player("quietschen")
	boost = _player("turbo")
	storm = _player("sturm")
	air = _player("wind")
	for i in 5:
		_ui.append(_player(""))
	_music = [_player("musik_menue"), _player("")]
	_music[1].finished.connect(_song)
	for i in 28:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 13.0
		p.max_distance = 170.0
		p.attenuation_filter_cutoff_hz = 7000
		p.attenuation_filter_db = -18.0
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
		add_child(p)
		_pool.append(p)


func _player(sound: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = bank.get(sound)
	p.volume_db = -80.0
	add_child(p)
	return p


## Lautstärke der Geräusche. EFFECTS und MUSIC sind die Grundmischung, darauf wirken die Regler.
func gain() -> float:
	return linear_to_db(maxf(volume, 0.0001)) + EFFECTS


func at(sound: String, pos: Vector3, db := 0.0, pitch := 1.0) -> void:
	var now := Time.get_ticks_msec()
	if not bank.has(sound) or now - _last.get(sound, -1000) < 28:
		return
	_last[sound] = now
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = sets[sound].pick_random()
	p.global_position = pos
	p.volume_db = db + gain()
	p.pitch_scale = pitch * randf_range(0.93, 1.07)
	p.play()


func ui(sound: String, db := -4.0) -> void:
	if not bank.has(sound):
		return
	var p := _ui[_next_ui]
	_next_ui = (_next_ui + 1) % _ui.size()
	p.stream = sets[sound].pick_random()
	p.volume_db = db + gain()
	p.play()


## Eigener Motor mit angedeuteten Gängen, dazu Turbo und quietschende Reifen.
func drive(kind: int, speed: float, gas: float, turbo: bool, sliding: bool, damage: float = 0.0) -> void:
	var s: AudioStream = bank.get("motor%d" % Vehicle.MOTOR[kind])
	if engine.stream != s:
		engine.stream = s
	if s and not engine.playing:
		engine.play()
	var gear := minf(speed * 3.4, 3.99)
	var want := 0.72 + 0.16 * floorf(gear) + 0.62 * fposmod(gear, 1.0) if speed > 0.03 else 0.62 + gas * 0.25
	_rev = lerpf(_rev, want + (0.18 if turbo else 0.0), 0.16)
	engine.pitch_scale = maxf(0.3, _rev * (1.0 - clampf(damage, 0.0, 1.0) * 0.12) + sin(Time.get_ticks_msec() * 0.025) * maxf(0.0, damage - 0.4) * 0.08)
	engine.volume_db = -14.0 + gas * 3.5 + speed * 2.0 + gain()
	_fade(squeal, -13.0 if sliding else -80.0)
	_fade(boost, -9.0 if turbo else -80.0)


func engine_off() -> void:
	engine.stop()
	squeal.stop()
	boost.stop()


func _fade(p: AudioStreamPlayer, db: float) -> void:
	var goal := db + gain()
	if db <= -80.0:
		if p.playing:
			p.volume_db -= 2.5
			if p.volume_db < -45.0:
				p.stop()
		return
	if not p.playing and p.stream:
		p.volume_db = goal - 18.0
		p.play()
	p.volume_db = lerpf(p.volume_db, goal, 0.25)


func set_storm(v: float) -> void:
	if v <= 0.01:
		storm.stop()
		return
	if not storm.playing and storm.stream:
		storm.play()
	storm.volume_db = linear_to_db(v) - 5.0 + gain()


## Nächstes Kampfstück: gemischt, und erst wieder von vorn, wenn alle dran waren.
func _song() -> void:
	if _track != "kampf":
		return
	if _order.is_empty():
		_order.assign(range(1, SONGS + 1))
		_order.shuffle()
	_music[1].stream = bank["musik_kampf%d" % _order.pop_back()]
	_music[1].play()


## "menue" oder "kampf". Im Gefecht wird die Musik lauter, in ruhigen Momenten tritt sie zurück.
func play_music(track: String) -> void:
	if track == _track:
		return
	_track = track
	tension = 0.0
	if track == "kampf":
		_song()
		air.play()
	elif not _music[0].playing:
		_music[0].play()


func _process(dt: float) -> void:
	var fight := _track == "kampf"
	var want: Array[float] = [1.0 if _track == "menue" else 0.0, lerpf(0.55, 1.0, smoothstep(0.1, 0.6, tension)) if fight else 0.0]
	_duck = lerpf(_duck, 0.45 if Voice.anyone() else 1.0, 1.0 - exp(-5.0 * dt))
	for i in 2:
		_level[i] = move_toward(_level[i], want[i], dt * (0.9 if want[i] > _level[i] else 0.45))
		if _music[i].playing:
			_music[i].volume_db = linear_to_db(maxf(0.0001, _level[i] * music * _duck)) + MUSIC
			if _level[i] <= 0.0 and want[i] <= 0.0:
				_music[i].stop()
	if air.playing:
		air.volume_db = lerpf(air.volume_db, (-19.0 if fight else -80.0) + gain(), 1.0 - exp(-1.5 * dt))
		if not fight and air.volume_db < -60.0:
			air.stop()
