class_name Garage
## Werkstatt: Mit Schrott aus gefahrenen Runden baut man jeden Wagen einzeln aus. Lackierungen und Anbauteile schaltet der
## insgesamt gesammelte Schrott frei, sie kosten nichts und sind rein optisch.

## need: gesammelter Schrott, ab dem es freigeschaltet ist. pattern siehe shaders/surface.gdshader
const PAINTS: Array[Dictionary] = [
	{"name": "Werkslack", "need": 0},
	{"name": "Salzkruste", "need": 0, "lack": "c9c0aa", "lack2": "5a4636"},
	{"name": "Nachtfahrt", "need": 0, "lack": "1d1f21", "lack2": "8a2a1c", "accent": "b5301c", "pattern": 1},
	{"name": "Tarnfleck", "need": 150, "lack": "857551", "lack2": "3e3f2e", "accent": "46482f", "pattern": 2},
	{"name": "Ochsenblut", "need": 300, "lack": "6a1713", "lack2": "c0ae84", "accent": "cbbb92", "pattern": 4},
	{"name": "Baustelle", "need": 500, "lack": "d9981c", "lack2": "26262a", "accent": "19191b", "pattern": 3},
	{"name": "Petrol", "need": 750, "lack": "1d5a5e", "lack2": "c9702a", "accent": "e08a2a", "pattern": 1},
	{"name": "Flammenritt", "need": 1050, "lack": "1a1a1d", "lack2": "8a2a1c", "accent": "e2561a", "pattern": 5},
	{"name": "Raubkatze", "need": 1400, "lack": "c46a26", "lack2": "1d1714", "accent": "17110e", "pattern": 6},
	{"name": "Blattgold", "need": 2000, "lack": "d9a437", "lack2": "2a211c", "pattern": 7},
	{"name": "Blutgeld", "need": 2500, "lack": "5f1116", "lack2": "171718", "accent": "e4ba65", "pattern": 1},
	{"name": "Wüstensturm", "need": 3000, "lack": "c09a65", "lack2": "382e27", "accent": "e4c990", "pattern": 2},
]
const EXTRAS: Array[Dictionary] = [
	{"name": "Ohne", "need": 0},
	{"name": "Hörner", "need": 80, "at": "front", "zone": 0, "level": 3},
	{"name": "Fahne", "need": 220, "at": "rear", "zone": 1, "level": 3},
	{"name": "Dornen", "need": 400, "at": "front", "zone": 0, "level": 3},
	{"name": "Suchlichter", "need": 620, "at": "front", "zone": 0, "level": 3},
	{"name": "Schlote", "need": 900, "at": "side", "zone": 1, "level": 3},
	{"name": "Lautsprecher", "need": 1250, "at": "roof", "zone": 1, "level": 3},
]
## Befestigungspunkte je Wagen
const MOUNTS: Array[Dictionary] = [
	{"front": Vector3(0, -0.08, -2.2), "roof": Vector3(0, 0.80, -0.1), "rear": Vector3(0.64, 0.18, 1.8), "side": Vector3(0, -0.1, 0.9)},
	{"front": Vector3(0, 0.02, -2.32), "roof": Vector3(0, 0.72, -0.2), "rear": Vector3(0.84, 0.22, 2.2), "side": Vector3(0, 0.05, 0.9)},
	{"front": Vector3(0, 0.22, -2.45), "roof": Vector3(0, 1.10, -0.75), "rear": Vector3(0.88, 0.42, 2.4), "side": Vector3(0, 0.14, 0.5)},
	{"front": Vector3(0, 0.12, -3.0), "roof": Vector3(0, 1.30, -1.3), "rear": Vector3(0.98, 0.62, 3.1), "side": Vector3(0, 0.35, 0.3)},
	{"front": Vector3(0, -0.22, -2.2), "roof": Vector3(0, 0.32, 0.25), "rear": Vector3(0.75, 0.45, 1.9), "side": Vector3(0, -0.3, 1.2)},
	{"front": Vector3(0, -0.1, -2.12), "roof": Vector3(0, 0.55, -0.1), "rear": Vector3(0.45, 0.1, 1.9), "side": Vector3(0, -0.2, 0.9)},
	{"front": Vector3(0, -0.28, -2.5), "roof": Vector3(0, 0.40, 0.3), "rear": Vector3(0.72, 0.05, 2.1), "side": Vector3(0, -0.2, 1.2)},
	{"front": Vector3(0, -0.15, -2.65), "roof": Vector3(0, 0.88, 0.2), "rear": Vector3(0.88, 0.24, 2.42), "side": Vector3(0, 0.1, 0.6)},
	{"front": Vector3(0, -0.1, -1.78), "roof": Vector3(0, 0.56, 0.28), "rear": Vector3(0.45, 0.14, 1.92), "side": Vector3(0, -0.18, 0.65)},
	{"front": Vector3(0, -0.1, -2.42), "roof": Vector3(0, 0.62, -0.1), "rear": Vector3(0.6, 0.15, 2.0), "side": Vector3(0, -0.15, 0.7)},
	{"front": Vector3(0, -0.1, -2.2), "roof": Vector3(0, 0.62, -0.1), "rear": Vector3(0.6, 0.15, 1.95), "side": Vector3(0, -0.15, 0.6)},
	{"front": Vector3(0, 0.5, -3.0), "roof": Vector3(0, 0.88, -1.9), "rear": Vector3(0.9, 0.3, 2.95), "side": Vector3(0, 0.1, -0.4)},
	{"front": Vector3(0, 0.1, -2.62), "roof": Vector3(0, 1.08, -0.1), "rear": Vector3(0.8, 0.3, 2.2), "side": Vector3(0, -0.1, 0.62)},
	{"front": Vector3(0, 0.42, -1.3), "roof": Vector3(0, 1.0, 0.4), "rear": Vector3(0.75, 0.3, 1.95), "side": Vector3(0, 0.15, 0.4)},
]
## Ausbau: je Wagen fünf Stufen. gain beschreibt eine Stufe, die Wirkung steht in vehicle.gd und game.gd.
enum { MOTOR, PANZER, FAHRWERK, DACH, ROHRE, RAMME, TURBO }
const UPGRADES: Array[Dictionary] = [
	{"name": "Motor", "icon": "motor", "gain": "+3 % Tempo, +6 % Antritt"},
	{"name": "Panzerung", "icon": "schild", "gain": "+7 % Panzerung"},
	{"name": "Fahrwerk", "icon": "reifen", "gain": "+4 % Lenkung, +5 % Halt, zähere Räder"},
	{"name": "Dachgeschütz", "icon": "mg", "gain": "+9 % Schaden mit MG und Drehkanone"},
	{"name": "Raketenrohre", "icon": "hagel", "gain": "+6 % Schaden aller schweren Waffen, +1 Startrakete"},
	{"name": "Ramme", "icon": "ramme", "gain": "+14 % Rammschaden, weniger eigene Beulen"},
	{"name": "Turbo", "icon": "nitro", "gain": "+9 % Laufzeit, lädt 12 % schneller"},
]
const COST: Array[int] = [40, 80, 140, 220, 320]
const AWARDS := [["Vollstrecker", 0, 1.0], ["Abrissbirne", 1, 60.0], ["Kettenreaktion", 4, 3.0], ["Kugelfang", 2, 80.0], ["Sammler", 3, 3.0], ["Kilometerfresser", 5, 400.0]]
## Meilensteine: schalten zusätzliche Aufkleber für den Lack-Editor frei
const MILESTONES: Array[Dictionary] = [
	{"id": "combo3", "name": "Kettenmeister", "text": "Eine 3-fach-Waffenkombo landen", "sticker": "wut"},
	{"id": "boss", "name": "Boss-Bezwinger", "text": "Einen Boss-Laster im Überfall erledigen", "sticker": "stachel"},
	{"id": "press", "name": "Schrottpresse", "text": "Einen Sieg auf dem Schrottplatz einfahren", "sticker": "welle"},
	{"id": "zone", "name": "Dünenkönig", "text": "Eine Runde König der Düne gewinnen", "sticker": "magnet"},
	{"id": "kanister", "name": "Sprit-Baron", "text": "Eine Runde Sprit-Raub gewinnen", "sticker": "haken"},
	{"id": "leiter", "name": "Waffenmeister", "text": "Die Waffenleiter abschließen", "sticker": "saege"},
	{"id": "kills50", "name": "Dauerbrenner", "text": "Insgesamt 50 Abschüsse erzielen", "sticker": "drohne"},
	{"id": "bounty", "name": "Kopfgeldjäger", "text": "Eine Kopfgeld-Runde gewinnen", "sticker": "ziel"},
	{"id": "revenge", "name": "Revanche", "text": "In einer Runde Revanche nehmen", "sticker": "revanche"},
	{"id": "challenger", "name": "Herausforderungs-Meister", "text": "Alle 12 Solo-Herausforderungen abschließen", "sticker": "schild"},
]

static var scrap := 0  # insgesamt gesammelt
static var spent := 0  # davon in Ausbauten gesteckt
static var ups: Array = Data.VEHICLES.map(func(_v: Dictionary) -> Array: return none())
static var tunes: Array = Data.VEHICLES.map(func(_v: Dictionary) -> int: return 0)  # gewählte Abstimmung je Wagen (Data.TUNES)
static var rounds := 0
static var rival := {}  # KI-Fahrer mit offener Rechnung: name, kind, paint
static var wins := 0
static var kills := 0
static var best_wave := 0
static var total_damage := 0
static var best_combo := 1
static var bosses_slain := 0
static var arena_wins := {}  # arena_id -> Siege
static var car_rounds := {}  # Wagenname -> gefahrene Runden
static var unlocked := {}  # Meilenstein-id -> true


static func none() -> Array:
	var out := []
	out.resize(UPGRADES.size())
	out.fill(0)
	return out


## Fremde Angaben auf sieben gültige Stufen bringen.
static func tidy_ups(from: Variant) -> Array:
	var out := none()
	if from is Array:
		for i in mini(out.size(), from.size()):
			out[i] = clampi(int(from[i]), 0, COST.size()) if typeof(from[i]) in [TYPE_INT, TYPE_FLOAT] else 0
	return out


static func total(list: Array) -> int:
	var n := 0
	for x in list:
		n += int(x)
	return n


static func money() -> int:
	return maxi(0, scrap - spent)


## Preis der nächsten Stufe, -1 wenn voll ausgebaut.
static func price(kind: int, what: int) -> int:
	var at: int = ups[kind][what]
	return COST[at] if at < COST.size() else -1


static func buy(kind: int, what: int) -> bool:
	var p := price(kind, what)
	if p < 0 or p > money():
		return false
	spent += p
	ups[kind][what] += 1
	return true


## Alle Ausbauten eines Wagens zurückbauen und den investierten Schrott vollständig gutschreiben.
static func refund(kind: int) -> int:
	var back := 0
	for i in ups[kind].size():
		for lvl in int(ups[kind][i]):
			back += COST[lvl]
		ups[kind][i] = 0
	spent = maxi(0, spent - back)
	return back


static func tune_of(kind: int) -> Dictionary:
	return Data.TUNES[clampi(tunes[kind] if kind < tunes.size() else 0, 0, Data.TUNES.size() - 1)]


static func milestone_stickers() -> Array[String]:
	var out: Array[String] = []
	for m in MILESTONES:
		if unlocked.get(m.id, false) and not m.sticker in out:
			out.append(m.sticker)
	return out


## Ausbau für die KI: so viele Stufen, zufällig verteilt.
static func random_ups(points: int) -> Array:
	var out := none()
	for i in clampi(points, 0, out.size() * COST.size()):
		var free := range(out.size()).filter(func(k: int) -> bool: return out[k] < COST.size())
		out[free.pick_random()] += 1
	return out


const RANKS := [[0, "Serienwagen"], [1, "Plünderer"], [9, "Sturmwagen"], [18, "Panzerjäger"], [28, "Kriegsmaschine"]]


static func rank(list: Array) -> String:
	var n := total(list)
	var out := ""
	for r in RANKS:
		if n >= r[0]:
			out = r[1]
	return out


## Werte für die Balken der Werkstatt, 0 bis 1.
static func stats(kind: int, u: Array, tune_idx := -1) -> Array:
	var t: Dictionary = Data.TUNES[clampi(tune_idx if tune_idx >= 0 else tunes[kind], 0, Data.TUNES.size() - 1)]
	return [
		["Tempo", Data.top_speed(kind) * (1.0 + 0.03 * u[MOTOR]) * t.speed / 29.4],
		["Antritt", Data.acceleration(kind) * (1.0 + 0.06 * u[MOTOR]) * t.speed / 10.6],
		["Panzerung", Data.max_armor(kind) * (1.0 + 0.07 * u[PANZER]) * t.armor / 513.0],
		["Lenkung", Data.turn_rate(kind) * (1.0 + 0.04 * u[FAHRWERK]) * t.turn / 2.36],
		["Feuerkraft", 0.5 * (1.0 + 0.09 * u[DACH] + 0.06 * u[ROHRE]) * t.dmg / 0.875],
		["Rammkraft", pow(Data.VEHICLES[kind].mass / 3000.0, 0.45) * (1.0 + 0.14 * u[RAMME]) * t.ram / 1.7],
		["Turbo", 0.6 * (1.0 + 0.105 * u[TURBO]) * t.turbo / 0.915],
	]


static func open(list: Array[Dictionary], i: int) -> bool:
	return scrap >= list[i].need


static func look(kind: int, paint: int) -> Dictionary:
	var out: Dictionary = Models.PAINT[kind].duplicate()
	for k in ["lack", "lack2", "accent", "pattern"]:
		if PAINTS[paint].has(k):
			out[k] = PAINTS[paint][k]
	return out


static func swatch(kind: int, paint: int) -> Array[Color]:
	var l := look(kind, paint)
	return [Color(l.lack), Color(l.get("accent", l.lack2))]


## row: Abschüsse, Schaden, Eingesteckt, Fundstücke, beste Kette, Strecke. Liefert [Schrott, neu Freigeschaltetes].
static func earn(row: Array, won: bool, wave: int, diff: int, mode := "", arena_id := "", car_kind := -1, killed_boss := false, bounty_points := 0, revenge := 0, rival_beaten := 0) -> Array:
	var got := roundi((20.0 + row[1] / 8.0 + row[0] * 25.0 + (50.0 if won else 0.0) + wave * 15.0 + bounty_points * 5.0) * [0.8, 1.0, 1.25][diff]) + revenge * 15 + rival_beaten * 25
	var fresh: Array[String] = []
	for list: Array[Dictionary] in [PAINTS, EXTRAS]:
		for e in list:
			if e.need > scrap and e.need <= scrap + got:
				fresh.append(Lang.t(e.name))
	scrap += got
	rounds += 1
	wins += int(won)
	kills += int(row[0])
	total_damage += int(row[1])
	best_combo = maxi(best_combo, int(row[4]))
	best_wave = maxi(best_wave, wave)
	if killed_boss:
		bosses_slain += 1
	if won and arena_id != "":
		arena_wins[arena_id] = int(arena_wins.get(arena_id, 0)) + 1
	if car_kind >= 0 and car_kind < Data.VEHICLES.size():
		var cname: String = Data.VEHICLES[car_kind].name
		car_rounds[cname] = int(car_rounds.get(cname, 0)) + 1
	# Meilensteine prüfen
	var checks := {
		"combo3": best_combo >= 3,
		"boss": bosses_slain > 0,
		"press": int(arena_wins.get("schrottplatz", 0)) > 0,
		"zone": won and mode == "zone",
		"kanister": won and mode == "kanister",
		"leiter": won and mode == "leiter",
		"kills50": kills >= 50,
		"bounty": won and mode == "kopfgeld",
		"revenge": revenge > 0,
	}
	for m in MILESTONES:
		if checks.get(m.id, false) and not unlocked.get(m.id, false):
			unlocked[m.id] = true
			fresh.append(("Milestone: " if Lang.code == "en" else "Meilenstein: ") + Lang.t(m.name))
	return [got, fresh]


## Das Nächste, worauf man spart, oder ein leeres Dictionary.
static func goal() -> Dictionary:
	var best := {}
	for list: Array[Dictionary] in [PAINTS, EXTRAS]:
		for e in list:
			if e.need > scrap and (best.is_empty() or e.need < best.need):
				best = e
	return best


## Je Fahrzeug höchstens eine Auszeichnung: vid -> Name
static func awards(table: Dictionary) -> Dictionary:
	var out := {}
	for a in AWARDS:
		var top := -1
		for vid in table:
			if table[vid][a[1]] >= a[2] and (top < 0 or table[vid][a[1]] > table[top][a[1]]):
				top = vid
		if top >= 0 and not out.has(top):
			out[top] = a[0]
	return out
