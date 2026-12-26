class_name Online
extends Node
## Spielen übers Internet ohne Server: Der Router des Gastgebers bekommt auf Wunsch eine Portfreigabe (UPnP),
## der Einladungscode enthält Adresse, Port und ein Kennwort für diese Lobby.

signal changed

enum { OFF, ASKING, OPEN, BY_HAND, FAILED }

const LETTERS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"  # ohne I, O, 0 und 1
const LEASE := 14400  # Sekunden, danach räumt der Router die Freigabe von selbst weg

const NO_ADDRESS := "Dein Anschluss hat keine eigene öffentliche IPv4-Adresse, von außen kommt niemand herein. Lass jemand anderen die Lobby eröffnen."

## Nur für Tests: diese Adresse statt der vom Router gemeldeten verwenden, dann braucht auch das eigene Netz das Kennwort,
## und nur über diese Netzkarten nach dem Router fragen
static var pretend := ""
static var ways: Array[String] = []

var state := OFF
var code := ""
var note := ""
var key := 0
var _thread: Thread
var _router: UPNP
var _port := 0
var _ticket := 0  # veraltete Antworten nach dem Schließen verwerfen


func open() -> void:
	if state == ASKING or state == OPEN:
		return
	_join_thread()
	state = ASKING
	code = ""
	note = ""
	key = randi() % (1 << 20)
	_ticket += 1
	_thread = Thread.new()
	_thread.start(_ask.bind(_ticket, Net.addresses()))
	changed.emit()


## Freigabe zurücknehmen. Beim Beenden wird kurz gewartet, sonst bliebe der Port bis zum Ablauf offen.
func close(wait := false) -> void:
	_ticket += 1
	state = OFF
	code = ""
	note = ""
	_join_thread()
	if _router and _port > 0:
		_thread = Thread.new()
		_thread.start(_unmap.bind(_router, _port))
		if wait:
			_join_thread()
	_router = null
	_port = 0


func _exit_tree() -> void:
	close(true)


func _join_thread() -> void:
	if _thread and _thread.is_started():
		_thread.wait_to_finish()
	_thread = null


static func _unmap(router: UPNP, port: int) -> void:
	router.delete_port_mapping(port, "UDP")


## Läuft im Hintergrund, die Suche nach dem Router dauert ein paar Sekunden.
func _ask(ticket: int, own: Array[String]) -> void:
	var out := {"state": FAILED, "ip": "", "port": 0, "router": null, "note": ""}
	var router := UPNP.new()
	var found := false
	var seen := false
	# Rechner mit virtuellen Netzkarten: jedes eigene Netz einzeln fragen
	for a: String in ([""] + own.slice(0, 3)) if ways.is_empty() else ways:
		router.discover_multicast_if = a
		if router.discover(2000, 2, "InternetGatewayDevice") != UPNP.UPNP_RESULT_SUCCESS:
			continue
		for i in router.get_device_count():
			var status := router.get_device(i).igd_status
			found = found or status == UPNPDevice.IGD_STATUS_OK
			# So meldet sich auch ein Router, der selbst nur eine private Adresse bekommen hat
			seen = seen or status == UPNPDevice.IGD_STATUS_DISCONNECTED
		if found:
			break
	if not found:
		out.note = NO_ADDRESS if seen else "Kein Router mit automatischer Portfreigabe gefunden. Erlaube im Router UPnP oder „selbstständige Portfreigaben“, oder lass jemand anderen die Lobby eröffnen."
		_done.call_deferred(ticket, out)
		return
	out.ip = router.query_external_address() if router.get_gateway() else ""
	if out.ip.count(".") != 3 or not out.ip.is_valid_ip_address() or private(out.ip):
		out.note = NO_ADDRESS
		_done.call_deferred(ticket, out)
		return
	for port: int in [Net.PORT, Net.PORT + 10, Net.PORT + 20]:
		for lease in [LEASE, 0]:
			# Manche Router kennen nur dauerhafte Freigaben, deshalb der zweite Versuch
			if router.add_port_mapping(port, Net.PORT, "Salzgrund", "UDP", lease) == UPNP.UPNP_RESULT_SUCCESS:
				out.state = OPEN
				out.port = port
				out.router = router
				_done.call_deferred(ticket, out)
				return
	out.state = BY_HAND
	out.port = Net.PORT
	out.note = "Der Router lehnt die automatische Freigabe ab. Gib dort UDP-Port %d für dieses Gerät frei, dann gilt der Code." % Net.PORT
	_done.call_deferred(ticket, out)


func _done(ticket: int, out: Dictionary) -> void:
	if ticket != _ticket:
		# Lobby inzwischen geschlossen: Freigabe gleich wieder weg
		if out.router:
			_join_thread()
			_thread = Thread.new()
			_thread.start(_unmap.bind(out.router, out.port))
		return
	_join_thread()
	state = out.state
	note = out.note
	_router = out.router
	_port = out.port if out.router else 0
	if state != FAILED:
		if pretend != "":
			out.ip = pretend
		code = encode(out.ip, out.port, key)
	changed.emit()


## Adressen, die nur im Heimnetz oder hinter dem Verteiler des Anbieters gelten.
static func private(ip: String) -> bool:
	ip = ip.trim_prefix("::ffff:").to_lower()
	if ip.contains(":"):
		return ip == "::1" or ip.begins_with("fe80") or ip.begins_with("fc") or ip.begins_with("fd")
	var b := ip.split(".")
	if b.size() != 4:
		return true
	var x := int(b[0])
	var y := int(b[1])
	return x in [0, 10, 127] or (x == 172 and y >= 16 and y < 32) or (x == 192 and y == 168) or (x == 169 and y == 254) or (x == 100 and y >= 64 and y < 128)


# --- Einladungscode: 32 Bit Adresse, 16 Bit Port, 20 Bit Kennwort, 7 Bit Prüfsumme in 15 Zeichen ---

static func _check(bits: Array[int]) -> int:
	var sum := 41
	for i in bits.size():
		sum = (sum * 33 + bits[i] + i) % 8191
	return sum % 128


static func encode(ip: String, port: int, secret: int) -> String:
	var bits: Array[int] = []
	for part in ip.split("."):
		_push(bits, int(part), 8)
	_push(bits, port, 16)
	_push(bits, secret, 20)
	_push(bits, _check(bits), 7)
	var out := ""
	for i in 15:
		var n := 0
		for j in 5:
			n = n * 2 + bits[i * 5 + j]
		out += LETTERS[n]
		if i == 4 or i == 9:
			out += "-"
	return out


static func _push(bits: Array[int], value: int, count: int) -> void:
	for i in range(count - 1, -1, -1):
		bits.append(value >> i & 1)


## Liefert {"address", "key"} oder ein leeres Dictionary, wenn es kein gültiger Code ist.
static func decode(text: String) -> Dictionary:
	var clean := ""
	for c in text.to_upper():
		if LETTERS.contains(c):
			clean += c
		elif not c in ["-", " ", "\n", "\t"]:
			return {}
	if clean.length() != 15:
		return {}
	var bits: Array[int] = []
	for c in clean:
		_push(bits, LETTERS.find(c), 5)
	var read := func(at: int, count: int) -> int:
		var n := 0
		for i in count:
			n = n * 2 + bits[at + i]
		return n
	if read.call(68, 7) != _check(bits.slice(0, 68)):
		return {}
	return {"address": "%d.%d.%d.%d:%d" % [read.call(0, 8), read.call(8, 8), read.call(16, 8), read.call(24, 8), read.call(32, 16)], "key": read.call(48, 20)}
