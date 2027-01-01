extends Node
## Netzwerk-Lobby. Ein Gerät ist Gastgeber und rechnet das Spiel, die anderen schicken ihre Eingaben.

signal lobby_changed
signal left(reason: String)
signal found(host: Dictionary)
signal begin(cfg: Dictionary)
signal chatted(who: String, text: String, id: int)

const PORT := 47810
const FIND_PORT := 47811
const MAX_PLAYERS := 8
const MAGIC := "SALZGRUND18"  # hochzählen, sobald sich das Protokoll ändert
const GANGS: Array[String] = ["Staubreiter", "Kesselwacht"]
const QUICK: Array[String] = ["Los geht's!", "Bereit!", "Moment noch", "Hilfe!", "Schöner Treffer!", "Noch eine Runde?"]

var players := {}  # Peer -> {name, kind, ready, sys, team, shop, tune}
var me := {"name": "Spieler", "kind": 1, "paint": 0, "extra": 0, "ready": false, "sys": "pc", "team": 0, "shop": false}
var chat_log: Array[Dictionary] = []
var _spoke := {}  # Peer -> Zeitpunkte der letzten Nachrichten
var settings := {"mode": "gefecht", "bots": 3, "diff": 1, "arena": -1, "tuning": true, "back": 5, "tod": 0, "mutator": 0}  # Arena -1: Zufall, tod: Tageszeit 0..3, mutator: 0..5
var _last_arena := -1
var online := false
var in_match := false
var last_cfg := {}  # laufende Runde, für Nachzügler (Drop-in-Zuschauen)
var cup_active := false
var cup_round := 0  # 1..3
var cup_points := {}  # Fahrzeugnummer -> Pokalpunkte
var cup_names := {}
var cup_roster: Array[Dictionary] = []
var ping_ms := 0  # eigener Ping zum Gastgeber
var pings := {}  # Peer -> ms (Gastgeber)
var _ping_t := 0.0
var _answer: PacketPeerUDP
var _probe: PacketPeerUDP
var _sweep := 0
## Erkennungsnummer des Gastgebers: Ein Rechner mit mehreren Netzen antwortet unter mehreren Adressen
var _my_id := randi() % 1000000000 + 1
## Weitere Adressen desselben Gastgebers, falls die erste nicht antwortet
var _others: Array = []
var _join_t := 0.0
var internet: Online
var _key := 0  # Kennwort aus dem Einladungscode, für die Anmeldung
var _wrong := {}  # Adresse -> falsche Kennwörter
var _patient := 1
var arts := {}  # Gastgeber: gemalte Bilder der Mitspieler
var _art_sent := 0
var _probe_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	internet = Online.new()
	add_child(internet)
	me.sys = "handy" if OS.has_feature("mobile") else "pc"
	multiplayer.peer_connected.connect(_knock)
	multiplayer.peer_disconnected.connect(_gone)
	multiplayer.connected_to_server.connect(func() -> void: 
		_hello.rpc_id(1, mine().merged({"key": _key}), MAGIC)
		_art_sent = 0
		_send_art())
	multiplayer.connection_failed.connect(_join_next)
	multiplayer.server_disconnected.connect(func() -> void: leave("Der Gastgeber hat das Spiel beendet."))


## Eigene Angaben samt Ausbau des gewählten Wagens.
func mine() -> Dictionary:
	return me.merged({"ups": Garage.ups[me.kind].duplicate(), "tune": Garage.tunes[me.kind], "skin": Livery.skins[me.kind].duplicate(true)}, true)


## Das gemalte Bild reist nur, wenn es sich geändert hat; der Gastgeber legt es dem Spielstart bei.
func _send_art() -> void:
	var data: PackedByteArray = Livery.arts[me.kind] if Livery.skins[me.kind].on else PackedByteArray()
	if hash(data) != _art_sent:
		_art_sent = hash(data)
		# In einer Liste, denn ein einzelnes leeres Bytefeld kommt auf der anderen Seite als Aufruf ohne Angaben an
		_art.rpc_id(1, [data])


@rpc("any_peer", "call_remote", "reliable")
func _art(box: Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if box.size() != 1 or typeof(box[0]) != TYPE_PACKED_BYTE_ARRAY:
		return
	var data: PackedByteArray = box[0]
	if multiplayer.is_server() and players.has(id):
		arts[id] = data if Livery.decode(data) else PackedByteArray()


func is_host() -> bool:
	return not online or multiplayer.is_server()


func my_id() -> int:
	return multiplayer.get_unique_id() if online else 1


func host() -> String:
	var p := ENetMultiplayerPeer.new()
	var err := p.create_server(PORT, MAX_PLAYERS - 1)
	if err != OK:
		return "Port %d ist belegt. Läuft schon ein Spiel?" % PORT
	multiplayer.multiplayer_peer = p
	online = true
	me.ready = false
	chat_log.clear()
	players = {1: _clean(mine())}
	_wrong.clear()
	_answer = PacketPeerUDP.new()
	if _answer.bind(FIND_PORT) != OK:
		_answer = null
	lobby_changed.emit()
	return ""


func join(address: String, others := []) -> String:
	_key = 0
	var invite := Online.decode(address)
	if not invite.is_empty():
		address = invite.address
		_key = invite.key
	elif not address.contains(".") and not address.contains(":") and address.strip_edges().length() > 8:
		return "Der Einladungscode stimmt so nicht. Bitte noch einmal prüfen."
	# Erst jede Adresse kurz versuchen, dann alle noch einmal mit mehr Geduld
	var all := [address] + others.filter(func(a: String) -> bool: return a != address)
	_others = all.slice(1) + all
	_patient = all.size()
	return _connect_to(address)


func _connect_to(address: String) -> String:
	var p := ENetMultiplayerPeer.new()
	var bits := address.strip_edges().split(":")
	var port := PORT
	if bits.size() == 2:
		address = bits[0]
		port = clampi(int(bits[1]), 1, 65535)
	if p.create_client(address.strip_edges(), port) != OK:
		return "Ungültige Adresse."
	multiplayer.multiplayer_peer = p
	online = true
	_join_t = 2.5 if _others.size() >= _patient else 6.0
	me.ready = false
	chat_log.clear()
	players = {}
	stop_search()
	return ""


func _join_next() -> void:
	if not online or players.size() > 0:
		return
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	if _others.is_empty():
		leave("Keine Verbindung zum Gastgeber." if _key == 0 else "Unter diesem Code antwortet niemand. Ist die Lobby noch offen?")
	else:
		_connect_to(_others.pop_front())


## Beim Laden der Arena steht ein Handy schon mal lange still, ohne weg zu sein. So lange darf die Leitung schweigen,
## danach fällt ein verschwundener Fahrer wieder zügig auf. id 0 meint alle.
func patience(loading: bool, id := 0) -> void:
	if not loading:
		# Erst die liegen gebliebenen Bestätigungen eintreffen lassen, sonst gilt die alte Stille sofort als Abbruch
		await get_tree().create_timer(4.0).timeout
	if not online or not multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		return
	for p in multiplayer.get_peers():
		# Gäste sehen auch einander, eine Leitung haben sie nur zum Gastgeber
		if (id != 0 and p != id) or (not multiplayer.is_server() and p != 1):
			continue
		var line: ENetPacketPeer = multiplayer.multiplayer_peer.get_peer(p)
		if line:
			if loading:
				line.set_timeout(1000, 90000, 90000)
			else:
				line.set_timeout(32, 6000, 20000)


func leave(reason := "") -> void:
	if not online:
		return
	online = false
	in_match = false
	cup_active = false
	cup_round = 0
	cup_points.clear()
	players = {}
	pings.clear()
	ping_ms = 0
	me.shop = false
	internet.close()
	if _answer:
		_answer.close()
		_answer = null
	multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	left.emit(reason)


@rpc("any_peer", "call_remote", "reliable")
func _hello(info: Dictionary, magic: String) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if not _invited(id, int(info.get("key", 0)) if typeof(info.get("key", 0)) == TYPE_INT else -1):
		_deny.rpc_id(id, "Kein Zutritt ohne gültigen Einladungscode. Frag den Gastgeber nach einem neuen.")
		_kick_later(id, 1.0)
		return
	if magic != MAGIC or players.size() >= MAX_PLAYERS:
		_deny.rpc_id(id, "Die Lobby ist voll." if magic == MAGIC else "Andere Spielversion. Bitte auf beiden Geräten aktualisieren.")
		_kick_later(id, 1.0)
		return
	players[id] = _clean(info)
	_push()
	if in_match and not last_cfg.is_empty():
		# Drop-in: Nachzügler steigen direkt als Zuschauer in die laufende Partie ein und fahren nächste Runde mit
		_chat.rpc(0, "", "%s schaut zu und fährt ab der nächsten Runde mit." % players[id].name)
		var drop_cfg := last_cfg.duplicate(true)
		drop_cfg.late = true
		_begin.rpc_id(id, drop_cfg)
	else:
		_chat.rpc(0, "", "%s ist dabei." % players[id].name)


## Wer sich nicht anmeldet, belegt keinen Platz.
func _knock(id: int) -> void:
	if multiplayer.is_server():
		_kick_later(id, 6.0)


func _kick_later(id: int, wait: float) -> void:
	await get_tree().create_timer(wait).timeout
	if online and multiplayer.is_server() and not players.has(id) and id in multiplayer.get_peers():
		multiplayer.multiplayer_peer.disconnect_peer(id)


## Aus dem Heimnetz darf jeder herein, von außen nur mit dem Kennwort aus dem Einladungscode.
func _invited(id: int, key: int) -> bool:
	var peer: ENetPacketPeer = multiplayer.multiplayer_peer.get_peer(id)
	var from := peer.get_remote_address() if peer else ""
	if Online.private(from) and Online.pretend == "":
		return true
	if _wrong.get(from, 0) > 12:
		return false
	if internet.state in [Online.OPEN, Online.BY_HAND] and key == internet.key:
		return true
	_wrong[from] = _wrong.get(from, 0) + 1
	return false


@rpc("authority", "call_remote", "reliable")
func _deny(reason: String) -> void:
	leave.call_deferred(reason)


@rpc("any_peer", "call_remote", "reliable")
func _update_me(info: Dictionary) -> void:
	var id := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and players.has(id):
		players[id] = _clean(info)
		_push()


func kick(id: int) -> void:
	if not online or not multiplayer.is_server() or id == 1 or not players.has(id):
		return
	var who: String = players[id].name
	_deny.rpc_id(id, "Der Gastgeber hat dich aus der Lobby entfernt.")
	players.erase(id)
	arts.erase(id)
	pings.erase(id)
	_push()
	_chat.rpc(0, "", "%s wurde entfernt." % who)
	_kick_later(id, 0.4)


func _clean(info: Dictionary) -> Dictionary:
	return {"name": str(info.get("name", "?")).strip_escapes().strip_edges().substr(0, 16), "kind": clampi(int(info.get("kind", 0)), 0, Data.VEHICLES.size() - 1),
		"paint": clampi(int(info.get("paint", 0)), 0, Garage.PAINTS.size() - 1), "extra": clampi(int(info.get("extra", 0)), 0, Garage.EXTRAS.size() - 1),
		"ups": Garage.tidy_ups(info.get("ups")), "tune": clampi(int(info.get("tune", 0)), 0, Data.TUNES.size() - 1),
		"skin": Livery.tidy(info.get("skin"), clampi(int(info.get("kind", 0)), 0, Data.VEHICLES.size() - 1)), "ready": bool(info.get("ready", false)),
		"team": clampi(int(info.get("team", 0)), 0, 1), "shop": bool(info.get("shop", false)),
		"sys": "handy" if str(info.get("sys", "pc")) == "handy" else "pc"}


func changed_me() -> void:
	if not online:
		return
	if multiplayer.is_server():
		players[1] = _clean(mine())
		_push()
	elif multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_update_me.rpc_id(1, mine())
		_send_art()


func _push() -> void:
	_lobby.rpc(players, settings)
	lobby_changed.emit()


func push_settings() -> void:
	if online and multiplayer.is_server():
		_push()


@rpc("authority", "call_remote", "reliable")
func _lobby(p: Dictionary, s: Dictionary) -> void:
	players = p
	settings = s
	lobby_changed.emit()


func _gone(id: int) -> void:
	var was: Dictionary = players.get(id, {})
	players.erase(id)
	arts.erase(id)
	pings.erase(id)
	_spoke.erase(id)
	# Abgewiesene Fremde waren nie in der Lobby
	if online and multiplayer.is_server() and not was.is_empty():
		_push()
		_chat.rpc(0, "", "%s ist gegangen." % was.name)


# --- Chat: läuft über den Gastgeber, der Name und Länge selbst festlegt -------

func chat(text: String) -> void:
	text = _tidy(text)
	if not online or text.is_empty():
		return
	if multiplayer.is_server():
		_chat.rpc(1, players[1].name, text)
	elif multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_say.rpc_id(1, text)


static func _tidy(text: String) -> String:
	return text.strip_escapes().strip_edges().substr(0, 120)


@rpc("any_peer", "call_remote", "reliable")
func _say(text: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or not players.has(id):
		return
	# Höchstens vier Nachrichten in fünf Sekunden
	var now := Time.get_ticks_msec()
	var times: Array = _spoke.get(id, []).filter(func(t: int) -> bool: return now - t < 5000)
	if times.size() >= 4:
		return
	times.append(now)
	_spoke[id] = times
	text = _tidy(text)
	if not text.is_empty():
		_chat.rpc(id, players[id].name, text)


@rpc("authority", "call_local", "reliable")
func _chat(id: int, who: String, text: String) -> void:
	chat_log.append({"id": id, "who": who, "text": text})
	if chat_log.size() > 60:
		chat_log.pop_front()
	chatted.emit(who, text, id)


## Im Pokal behält jeder seine Fahrzeugnummer und damit seine Punkte. Wagen, Lack und Ausbau kommen frisch aus der Werkstatt.
## Wer gegangen ist, wird von der KI vertreten, wer neu dazukommt, übernimmt den Platz eines KI-Fahrers und fängt bei null an.
func _cup_line_up(fresh: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = cup_roster.duplicate(true)
	var humans := fresh.filter(func(e: Dictionary) -> bool: return e.peer != 0)
	var bots := fresh.filter(func(e: Dictionary) -> bool: return e.peer == 0)
	for e in out:
		var now: Array = humans.filter(func(h: Dictionary) -> bool: return h.peer == e.peer)
		if e.peer != 0 and not now.is_empty():
			var vid: int = e.vid
			e.assign(now[0])
			e.vid = vid
			humans.erase(now[0])
		elif not bots.is_empty():
			e.peer = 0
			e.ups = bots[0].ups
			e.tune = bots.pop_front().tune
		else:
			e.peer = 0
	for h: Dictionary in humans:
		var seat: Array = out.filter(func(e: Dictionary) -> bool: return e.peer == 0)
		if out.size() < MAX_PLAYERS:
			h.vid = out.size()
			out.append(h)
		elif not seat.is_empty():
			var e: Dictionary = seat[-1]
			h.vid = e.vid
			e.assign(h)
			cup_points.erase(h.vid)
			cup_names.erase(h.vid)
	return out


## Nur Gastgeber: Teilnehmerliste zusammenstellen und überall starten.
func start_match() -> void:
	Challenges.active_id = ""
	for id in players:
		players[id].ready = false
	var roster: Array[Dictionary] = []
	var names := Data.BOT_NAMES.duplicate()
	names.shuffle()
	var list := players if online else {1: _clean(mine())}
	var tuned: bool = settings.get("tuning", true) and settings.mode != "leiter"
	var level := 0.0
	var mode: String = settings.mode
	var team_mode := mode in ["banden", "konvoi"]
	var team_counts := [0, 0]
	for id in list:
		var chosen_team := 0
		if mode == "banden":
			chosen_team = int(list[id].get("team", roster.size() % 2))
		elif mode == "konvoi":
			chosen_team = int(list[id].get("team", 0)) if online else 0
		if team_mode:
			team_counts[chosen_team] += 1
		roster.append({"vid": roster.size(), "peer": id, "kind": list[id].kind, "paint": list[id].paint, "extra": list[id].extra, "name": list[id].name, "skin": list[id].skin,
			"art": (Livery.arts[list[id].kind] if id == 1 else arts.get(id, PackedByteArray())) if list[id].skin.on else PackedByteArray(),
			"ups": list[id].ups if tuned else Garage.none(), "tune": int(list[id].get("tune", 0)) if tuned else 0, "team": chosen_team})
		level += Garage.total(roster[-1].ups) / float(list.size())
	var max_bots := 7 if mode == "konvoi" else 8
	var bots: int = clampi(settings.bots, 0, max_bots - roster.size())
	if roster.size() + bots < 2 and mode != "wellen":
		bots = 1
	if mode == "konvoi" and roster.size() + bots < 3:
		bots = maxi(bots, 3 - roster.size())
	if mode == "wellen":
		# Allein gegen eine ganze Bande wäre witzlos: bis zu drei Wagen fahren zusammen
		bots = maxi(0, 3 - roster.size())
	# Der Rivale aus der letzten Runde ist wieder dabei
	var foe: Dictionary = Garage.rival if mode in ["gefecht", "kopfgeld", "zone", "kanister", "leiter"] else {}
	names.erase(foe.get("name", ""))
	for i in bots:
		var bteam := 0
		if team_mode:
			bteam = 0 if team_counts[0] <= team_counts[1] else 1
			team_counts[bteam] += 1
		var only: Array = settings.get("kinds", [])  # nur für Testläufe
		roster.append({"vid": roster.size(), "peer": 0, "kind": randi() % Data.VEHICLES.size() if only.is_empty() else only[i % only.size()], "paint": randi() % Garage.PAINTS.size() if randf() < 0.6 else 0, "extra": randi() % Garage.EXTRAS.size() if randf() < 0.5 else 0, "name": names[i], "team": bteam,
			"ups": Garage.random_ups(roundi(level * [0.6, 0.95, 1.2][settings.diff] * randf_range(0.8, 1.2))) if tuned else Garage.none(), "tune": randi() % Data.TUNES.size() if tuned and randf() < 0.4 else 0})
		if i == 0 and not foe.is_empty():
			roster[-1].merge({"name": foe.name, "kind": foe.kind, "paint": foe.paint, "rival": true}, true)
	if mode == "konvoi":
		roster.append({"vid": roster.size(), "peer": 0, "kind": 3, "paint": 5, "extra": 3, "name": "KONVOI-LASTER", "team": 1, "convoy": true,
			"ups": Garage.random_ups(mini(35, roundi(level * 0.9 + 12))) if tuned else Garage.random_ups(10), "tune": 1})
	if cup_active:
		roster = _cup_line_up(roster) if cup_round > 1 else roster
		cup_roster = roster.duplicate(true)
	for i in roster.size():
		if mode == "wellen":
			roster[i].team = 1
		elif not team_mode:
			roster[i].team = i
	in_match = true
	# Zufall: nie zweimal dieselbe hintereinander
	var where: int = settings.arena
	if where < 0:
		where = (_last_arena + 1 + randi() % (Data.ARENAS.size() - 1)) % Data.ARENAS.size() if _last_arena >= 0 else randi() % Data.ARENAS.size()
	_last_arena = where
	var back_min: int = {"wellen": 0, "leiter": 10}.get(mode, int(settings.get("back", 0)))
	if mode in ["zone", "kanister", "konvoi", "kopfgeld"] and back_min <= 0:
		back_min = 4 if mode == "konvoi" else 5
	var cup_info := {"active": cup_active, "round": cup_round, "points": cup_points.duplicate()} if cup_active else {}
	var mut: int = clampi(int(settings.get("mutator", 0)), 0, Data.MUTATORS.size() - 1)
	last_cfg = {"arena": where, "mode": mode, "diff": settings.diff, "back": back_min, "tod": int(settings.get("tod", 0)), "mutator": mut, "cup": cup_info, "seed": randi() % 100000, "level": level, "roster": roster}
	_begin.rpc(last_cfg)


## Feste Solo-Herausforderung mit vorgegebenem Auto, Arena und Regeln.
func start_challenge(c: Dictionary) -> void:
	cup_active = false
	Challenges.active_id = str(c.id)
	var k: int = clampi(int(c.kind), 0, Data.VEHICLES.size() - 1)
	var tuned: bool = bool(c.get("tuning", true))
	var mode: String = str(c.mode)
	var diff: int = clampi(int(c.get("diff", 1)), 0, 2)
	var my_ups: Array = Garage.ups[k].duplicate() if tuned else Garage.none()
	var my_tune: int = Garage.tunes[k] if tuned else 0
	var my_team := 1 if mode == "wellen" else 0
	var roster: Array[Dictionary] = [{
		"vid": 0, "peer": my_id(), "kind": k, "paint": me.paint, "extra": me.extra, "name": me.name,
		"skin": Livery.skins[k].duplicate(true), "art": Livery.arts[k] if Livery.skins[k].on else PackedByteArray(),
		"ups": my_ups, "tune": my_tune, "team": my_team,
	}]
	var level := float(Garage.total(my_ups))
	var names := Data.BOT_NAMES.duplicate()
	names.shuffle()
	var bots: int = clampi(int(c.get("bots", 3)), 1, 6)
	var team_counts := [1 if my_team == 0 else 0, 1 if my_team == 1 else 0]
	for i in bots:
		var bteam := i + 1
		if mode == "wellen":
			bteam = 1
		elif mode in ["konvoi", "banden"]:
			bteam = 0 if team_counts[0] <= team_counts[1] else 1
			team_counts[bteam] += 1
		roster.append({"vid": roster.size(), "peer": 0, "kind": randi() % Data.VEHICLES.size(),
			"paint": randi() % Garage.PAINTS.size() if randf() < 0.6 else 0, "extra": randi() % Garage.EXTRAS.size() if randf() < 0.5 else 0,
			"name": names[i], "team": bteam,
			"ups": Garage.random_ups(roundi(level * [0.6, 0.95, 1.2][diff] * randf_range(0.8, 1.15))) if tuned else Garage.none(),
			"tune": randi() % Data.TUNES.size() if tuned and randf() < 0.4 else 0})
	if mode == "konvoi":
		roster.append({"vid": roster.size(), "peer": 0, "kind": 3, "paint": 5, "extra": 3, "name": "KONVOI-LASTER", "team": 1, "convoy": true,
			"ups": Garage.random_ups(mini(35, roundi(level * 0.9 + 12))) if tuned else Garage.random_ups(10), "tune": 1})
	in_match = true
	last_cfg = {"arena": int(c.arena), "mode": mode, "diff": diff, "back": int(c.get("back", 0)), "tod": int(c.get("tod", 0)), "mutator": clampi(int(c.get("mutator", 0)), 0, Data.MUTATORS.size() - 1),
		"cup": {}, "challenge": str(c.id), "seed": randi() % 100000, "level": level, "roster": roster}
	_begin(last_cfg)


## 3-Runden-Pokal: drei wechselnde Spielarten und Arenen mit Gesamtwertung.
func start_cup() -> void:
	cup_active = true
	cup_round = 1
	cup_points.clear()
	cup_names.clear()
	cup_roster.clear()
	settings.mode = Data.CUP_MODES[0]
	settings.arena = -1
	if int(settings.get("back", 0)) <= 0:
		settings.back = 3
	start_match()


func next_cup_round() -> void:
	if not cup_active or cup_round >= Data.CUP_MODES.size():
		cup_active = false
		cup_round = 0
		return
	cup_round += 1
	settings.mode = Data.CUP_MODES[cup_round - 1]
	settings.arena = -1
	start_match()


func record_cup(ranked: Array) -> void:
	if not cup_active:
		return
	var pts := [10, 6, 4, 3, 2, 1, 0, 0]
	for i in mini(ranked.size(), pts.size()):
		var id: int = ranked[i].vid
		cup_names[id] = ranked[i].pname
		cup_points[id] = int(cup_points.get(id, 0)) + pts[i]


## Solo-Probefahrt direkt aus der Werkstatt: eigenes Auto samt aktuellem Ausbau gegen Ziel-Attrappen.
func start_probe() -> void:
	cup_active = false
	Challenges.active_id = ""
	var info := _clean(mine())
	var roster: Array[Dictionary] = [
		{"vid": 0, "peer": my_id(), "kind": info.kind, "paint": info.paint, "extra": info.extra, "name": info.name, "skin": info.skin,
			"art": Livery.arts[info.kind] if info.skin.on else PackedByteArray(), "ups": info.ups, "tune": info.tune, "team": 0},
		{"vid": 1, "peer": 0, "kind": 1, "paint": 0, "extra": 0, "name": "Zielwagen 1", "ups": Garage.none(), "tune": 0, "team": 1},
		{"vid": 2, "peer": 0, "kind": 3, "paint": 1, "extra": 0, "name": "Zielwagen 2", "ups": Garage.none(), "tune": 0, "team": 2},
	]
	var where: int = settings.arena if settings.arena >= 0 else 0
	_begin({"arena": where, "mode": "probe", "diff": 0, "back": 99, "tod": int(settings.get("tod", 0)), "seed": 42, "level": 0.0, "roster": roster})


@rpc("authority", "call_local", "reliable")
func _begin(cfg: Dictionary) -> void:
	in_match = true
	me.ready = false
	var cup: Dictionary = cfg.get("cup", {})
	cup_active = bool(cup.get("active", false))
	cup_round = int(cup.get("round", 0))
	if not is_host():
		cup_points = cup.get("points", {}).duplicate()
	begin.emit(cfg)


# --- Spiele im Heimnetz finden: Suchender ruft, Gastgeber antwortet direkt ---

func start_search() -> void:
	stop_search()
	_probe = PacketPeerUDP.new()
	_probe.set_broadcast_enabled(true)
	_probe.bind(0)
	_probe_t = 0.0


func stop_search() -> void:
	if _probe:
		_probe.close()
	_probe = null


@rpc("any_peer", "call_remote", "unreliable")
func _ping(sent_at: int) -> void:
	if multiplayer.is_server():
		_pong.rpc_id(multiplayer.get_remote_sender_id(), sent_at)


@rpc("authority", "call_remote", "unreliable")
func _pong(sent_at: int) -> void:
	ping_ms = clampi(Time.get_ticks_msec() - sent_at, 0, 999)
	_report_ping.rpc_id(1, ping_ms)


@rpc("any_peer", "call_remote", "unreliable")
func _report_ping(ms: int) -> void:
	if multiplayer.is_server():
		pings[multiplayer.get_remote_sender_id()] = clampi(ms, 0, 999)


func _process(dt: float) -> void:
	if online and not multiplayer.is_server() and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_ping_t -= dt
		if _ping_t <= 0.0:
			_ping_t = 2.0
			_ping.rpc_id(1, Time.get_ticks_msec())
	if online and _join_t > 0.0 and players.is_empty():
		_join_t -= dt
		if _join_t <= 0.0:
			_join_next()
	if _answer:
		while _answer.get_available_packet_count() > 0:
			var msg := _answer.get_packet().get_string_from_utf8()
			if msg == MAGIC + "?" and players.size() < MAX_PLAYERS:
				_answer.set_dest_address(_answer.get_packet_ip(), _answer.get_packet_port())
				_answer.put_packet((MAGIC + "!" + JSON.stringify({"name": me.name, "n": players.size(), "id": _my_id, "live": in_match})).to_utf8_buffer())
	if _probe:
		_probe_t -= dt
		if _probe_t <= 0.0:
			_probe_t = 1.0
			for a in ["255.255.255.255", "127.0.0.1"] + _subnets():
				_probe.set_dest_address(a, FIND_PORT)
				_probe.put_packet((MAGIC + "?").to_utf8_buffer())
			# Manche Handys verwerfen Rundrufe: deshalb das eigene Netz nach und nach auch direkt abfragen
			for a: String in addresses().slice(0, 2):
				for i in 64:
					_probe.set_dest_address(a.substr(0, a.rfind(".") + 1) + str((_sweep + i) % 254 + 1), FIND_PORT)
					_probe.put_packet((MAGIC + "?").to_utf8_buffer())
			_sweep += 64
		while _probe and _probe.get_available_packet_count() > 0:
			var msg := _probe.get_packet().get_string_from_utf8()
			if msg.begins_with(MAGIC + "!"):
				var d: Variant = JSON.parse_string(msg.substr(MAGIC.length() + 1))
				if d is Dictionary:
					var ip := _probe.get_packet_ip()
					# Rundruf- und Netzadressen taugen nicht zum Verbinden
					if not (ip.ends_with(".255") or ip.ends_with(".0")):
						found.emit({"ip": ip, "name": str(d.get("name", "?")).substr(0, 16), "n": int(d.get("n", 1)), "id": int(d.get("id", 0))})


static func addresses() -> Array[String]:
	var out: Array[String] = []
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and (a.begins_with("192.168.") or a.begins_with("10.") or (a.begins_with("172.") and int(a.split(".")[1]) in range(16, 32))):
			out.append(a)
	# Echte Heimnetze zuerst, virtuelle Adapter ans Ende
	out.sort_custom(func(a: String, b: String) -> bool: return a.begins_with("192.168.") and not b.begins_with("192.168."))
	return out


static func _subnets() -> Array[String]:
	var out: Array[String] = []
	for a in addresses():
		out.append(a.substr(0, a.rfind(".")) + ".255")
	return out
