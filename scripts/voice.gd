extends Node
## Sprachchat: Das Mikrofon ist offen, solange man in einer Lobby ist und sich nicht stumm geschaltet hat. Verschickt wird nur, wenn jemand spricht.
## 16 kHz, vier Bit je Abtastwert (IMA ADPCM). Jedes Paket ist für sich lesbar, verlorene fallen deshalb kaum auf.

signal changed

const RATE := 16000
const FRAMES := 640  # 40 ms je Paket
const BYTES := FRAMES / 2 + 5
const STEPS: Array[int] = [7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767]
const NEXT: Array[int] = [-1, -1, -1, -1, 2, 4, 6, 8]
enum { OFF, ASKING, ON, DENIED }

var loading := {}  # Mitspieler, die gerade die Arena laden (gehört der Runde), bekommen so lange nichts
var muted := false  # eigener Schalter, bleibt gespeichert
var ptt := false  # Push-to-Talk statt Spracherkennung
var ptt_held := false
var gate_scale := 1.0  # Empfindlichkeit der Spracherkennung (kleiner = empfindlicher)
var testing := false  # Mikrofon-Pegeltest in den Einstellungen
var volume := 1.0
var state := OFF
var level := 0.0  # Pegel des eigenen Mikrofons, für die Anzeige
var talking := false
var silenced := {}  # Peer -> true: diesen Mitspieler nicht hören
var fake := false  # Tests: gerechnete Stimme statt Mikrofon
var heard := {}  # Peer -> Pakete, für Tests
var _voices := {}  # Peer -> {player, playback, till}
var _rate := {}  # Gastgeber: Peer -> [Beginn der Sekunde, Pakete]
var _in := PackedFloat32Array()  # auf 16 kHz gebracht, wartet auf ein volles Paket
var _phase := 0.0
var _sum := 0.0
var _count := 0
var _low := 0.0
var _last_gain := 1.0
var _floor := 0.004
var _couple := 0.0  # wie laut die eigenen Lautsprecher im Mikrofon ankommen
var _loud := 0.0
var _hang := 0
var _before := PackedByteArray()
var _seq := 0
var _asked := 0.0
var _fake_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, "Stimmen")
	var c := AudioEffectCompressor.new()
	c.threshold = -14.0
	c.ratio = 4.0
	c.gain = 4.0
	AudioServer.add_bus_effect(i, c)
	Net.left.connect(func(_r: String) -> void: _hang_up())
	Net.lobby_changed.connect(func() -> void:
		for id in _voices.keys():
			if not Net.players.has(id):
				_voices[id].player.queue_free()
				_voices.erase(id)
				silenced.erase(id))


## App im Hintergrund: Mikrofon zu.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and state != OFF:
		_stop()


func toggle() -> void:
	muted = not muted
	if not muted and state == DENIED:
		state = OFF
	changed.emit()


func silence(id: int) -> void:
	silenced[id] = not silenced.get(id, false)
	changed.emit()


## Spricht dieser Mitspieler gerade?
func speaks(id: int) -> bool:
	if id == Net.my_id():
		return talking
	return _voices.has(id) and Time.get_ticks_msec() < _voices[id].till


func anyone() -> bool:
	for id in _voices:
		if speaks(id):
			return true
	return false


func _wanted() -> bool:
	return testing or (Net.online and not muted and Net.players.has(Net.my_id()) and Net.players.size() > 1)


func _process(dt: float) -> void:
	for id in _voices:
		_voices[id].player.volume_db = linear_to_db(maxf(volume, 0.001)) + 3.0
	if not _wanted():
		if state in [ON, ASKING]:
			_stop()
		return
	match state:
		OFF:
			_start()
		ASKING:
			_asked += dt
			if "android.permission.RECORD_AUDIO" in OS.get_granted_permissions():
				_open()
			elif _asked > 30.0:
				state = DENIED
				changed.emit()
		ON:
			_listen(dt)


func _start() -> void:
	if fake:
		state = ON
		changed.emit()
	elif OS.get_name() == "Android" and not "android.permission.RECORD_AUDIO" in OS.get_granted_permissions():
		state = ASKING
		_asked = 0.0
		OS.request_permission("android.permission.RECORD_AUDIO")
		changed.emit()
	else:
		_open()


func _open() -> void:
	state = ON if AudioServer.set_input_device_active(true) == OK else DENIED
	_in.clear()
	changed.emit()


func _stop() -> void:
	if state == ON and not fake:
		AudioServer.set_input_device_active(false)
	state = OFF
	talking = false
	level = 0.0
	_in.clear()
	_before.clear()
	changed.emit()


func _hang_up() -> void:
	if state != OFF:
		_stop()
	for v in _voices.values():
		v.player.queue_free()
	_voices.clear()
	silenced.clear()
	_rate.clear()


# --- Aufnehmen ---------------------------------------------------------------

func _listen(dt: float) -> void:
	# Was die Lautsprecher gerade spielen, kann im Mikrofon landen: kurz nachwirken lassen
	var out := db_to_linear(maxf(AudioServer.get_bus_peak_volume_left_db(0, 0), AudioServer.get_bus_peak_volume_right_db(0, 0)))
	_loud = maxf(out, _loud * exp(-dt * 5.0))
	if fake:
		_pretend(dt)
	else:
		var n := AudioServer.get_input_frames_available()
		if n > 0:
			_shrink(AudioServer.get_input_frames(n), AudioServer.get_input_mix_rate())
	# Nach einem langen Ruckler nicht die alte Aufnahme nachreichen
	if _in.size() > FRAMES * 8:
		_in = _in.slice(_in.size() - FRAMES * 2)
	while _in.size() >= FRAMES:
		_packet(_in.slice(0, FRAMES))
		_in = _in.slice(FRAMES)


## Auf 16 kHz mitteln und tiefes Rumpeln entfernen.
func _shrink(frames: PackedVector2Array, rate: float) -> void:
	var step := RATE / maxf(rate, 8000.0)
	for f in frames:
		_sum += f.x + f.y
		_count += 1
		_phase += step
		while _phase >= 1.0:
			_phase -= 1.0
			var x := _sum * 0.5 / maxi(1, _count)
			_low += (x - _low) * 0.045
			_in.append(x - _low)
			if _phase < 1.0:
				_sum = 0.0
				_count = 0


func _packet(x: PackedFloat32Array) -> void:
	var e := 0.0
	var top := 0.001
	for v in x:
		e += v * v
		top = maxf(top, absf(v))
	var rms := sqrt(e / FRAMES)
	level = maxf(rms, level * 0.7)
	# Grundrauschen: sinkt schnell, steigt langsam
	_floor = clampf(rms if rms < _floor else _floor * 1.012, 0.0008, 0.03)
	# Eigene Lautsprecher: Der kleinste Anteil der letzten Sekunden ist das, was ohne Sprechen übrig bleibt. Mit Kopfhörern fast nichts.
	if _loud > 0.05:
		var share := rms / _loud
		_couple = share if share < _couple else minf(_couple * 1.02 + 0.0002, 0.6)
	var gate := maxf(maxf(0.006, _floor * 3.0), _couple * _loud * 2.4) * clampf(gate_scale, 0.3, 2.5)
	if ptt:
		_hang = 5 if ptt_held else 0
	elif rms > gate:
		_hang = 11
	else:
		_hang -= 1
	# Leise Mikrofone anheben
	var want := clampf(0.5 / top, 1.0, 7.0)
	_last_gain += (want - _last_gain) * (0.5 if want < _last_gain else 0.06)
	var gain := minf(_last_gain, 0.95 / top)
	var data := encode(x, gain)
	var was := talking
	talking = _hang > 0
	if testing:
		_before = data
		return
	if talking:
		if not was and not _before.is_empty():
			_send(_before)  # der Anlaut liegt oft noch unter der Schwelle
		_send(data)
	_before = data


func _send(data: PackedByteArray) -> void:
	_seq = (_seq + 1) & 0xffff
	data.encode_u16(0, _seq)
	if multiplayer.is_server():
		for id in Net.players:
			if id != 1 and not loading.has(id) and id in multiplayer.get_peers():
				_voice.rpc_id(id, 1, data)
	elif multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_talk.rpc_id(1, data)


## Tests: jede zweite Sekunde ein Ton, der einer Stimme ähnelt.
func _pretend(dt: float) -> void:
	for i in int(dt * RATE):
		_fake_t += 1.0 / RATE
		var on := fmod(_fake_t, 2.0) < 1.0
		_in.append((sin(_fake_t * TAU * 180.0) * 0.12 + sin(_fake_t * TAU * 720.0) * 0.05) * (0.6 + 0.4 * sin(_fake_t * 25.0)) if on else randf_range(-0.0008, 0.0008))


# --- Übertragen: läuft über den Gastgeber ------------------------------------

@rpc("any_peer", "call_remote", "unreliable_ordered", 3)
func _talk(data: PackedByteArray) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or not Net.players.has(id) or data.size() != BYTES:
		return
	# Mehr als 25 Pakete je Sekunde schickt kein echtes Spiel, etwas Luft für Schübe
	var now := Time.get_ticks_msec()
	var r: Array = _rate.get(id, [now, 0])
	if now - r[0] > 1000:
		r = [now, 0]
	r[1] += 1
	_rate[id] = r
	if r[1] > 45:
		return
	for other in Net.players:
		if other != id and other != 1 and not loading.has(other) and other in multiplayer.get_peers():
			_voice.rpc_id(other, id, data)
	_play(id, data)


@rpc("authority", "call_remote", "unreliable_ordered", 3)
func _voice(id: int, data: PackedByteArray) -> void:
	if data.size() == BYTES and Net.players.has(id) and id != Net.my_id():
		_play(id, data)


func _play(id: int, data: PackedByteArray) -> void:
	heard[id] = heard.get(id, 0) + 1
	if silenced.get(id, false) or volume <= 0.0:
		return
	if not _voices.has(id):
		var p := AudioStreamPlayer.new()
		var g := AudioStreamGenerator.new()
		g.mix_rate = RATE
		g.buffer_length = 0.5
		p.stream = g
		p.bus = "Stimmen"
		add_child(p)
		p.play()
		_voices[id] = {"player": p, "playback": p.get_stream_playback(), "till": 0, "room": p.get_stream_playback().get_frames_available()}
	var v: Dictionary = _voices[id]
	var free: int = v.playback.get_frames_available()
	var waiting: int = v.room - free
	v.till = Time.get_ticks_msec() + 260
	if waiting > RATE * 0.32 or free < FRAMES:
		return  # hängt hinterher: lieber eine Silbe auslassen als immer später werden
	if waiting < 64:
		# Neuer Satz: 90 ms Vorsprung, damit ungleichmäßig eintreffende Pakete nicht stottern
		var quiet := PackedVector2Array()
		quiet.resize(int(RATE * 0.09))
		v.playback.push_buffer(quiet)
	v.playback.push_buffer(decode(data))


# --- IMA ADPCM ---------------------------------------------------------------

static func encode(x: PackedFloat32Array, gain: float) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(BYTES)
	var guess := clampi(int(x[0] * gain * 32000.0), -32768, 32767)
	# Schrittweite passend zum Anfang wählen, jedes Paket steht für sich
	var jump := 0.0
	for i in range(1, 24):
		jump = maxf(jump, absf(x[i] - x[i - 1]))
	var index := clampi(STEPS.bsearch(int(jump * gain * 20000.0)), 0, 88)
	out.encode_s16(2, guess)
	out[4] = index
	for i in x.size():
		var step := STEPS[index]
		var d := int(x[i] * gain * 32000.0) - guess
		var code := 0
		if d < 0:
			code = 8
			d = -d
		var q := mini(7, d * 4 / step)
		code |= q
		var move := (step * (2 * q + 1)) >> 3
		guess = clampi(guess - move if code & 8 else guess + move, -32768, 32767)
		index = clampi(index + NEXT[q], 0, 88)
		out[5 + (i >> 1)] |= code << (4 * (i & 1))
	return out


static func decode(data: PackedByteArray) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(FRAMES)
	var guess := data.decode_s16(2)
	var index := clampi(data[4], 0, 88)
	for i in FRAMES:
		var code := (data[5 + (i >> 1)] >> (4 * (i & 1))) & 15
		var q := code & 7
		var move := (STEPS[index] * (2 * q + 1)) >> 3
		guess = clampi(guess - move if code & 8 else guess + move, -32768, 32767)
		index = clampi(index + NEXT[q], 0, 88)
		var v := guess / 32768.0
		out[i] = Vector2(v, v)
	return out
