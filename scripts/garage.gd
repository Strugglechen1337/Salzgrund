class_name Garage
## Werkstatt: Lackierungen und Anbauteile, die man sich mit Schrott aus gefahrenen Runden freischaltet. Rein optisch.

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
	{"front": Vector3(0, -0.02, -1.82), "roof": Vector3(0, 0.80, -0.1), "rear": Vector3(0.6, 0.55, 1.5), "side": Vector3(0, -0.1, 0.95)},
	{"front": Vector3(0, 0.12, -2.1), "roof": Vector3(0, 1.29, -0.2), "rear": Vector3(0.7, 0.9, 1.8), "side": Vector3(0, 0.2, 1.0)},
	{"front": Vector3(0, 0.08, -2.42), "roof": Vector3(0, 0.95, -0.7), "rear": Vector3(0.8, 0.45, 2.1), "side": Vector3(0, 0.1, 0.5)},
	{"front": Vector3(0, 0.25, -2.95), "roof": Vector3(0, 1.70, -1.15), "rear": Vector3(0.95, 0.7, 2.6), "side": Vector3(0, 0.6, -0.1)},
	{"front": Vector3(0, -0.22, -2.2), "roof": Vector3(0, 0.32, 0.25), "rear": Vector3(0.75, 0.45, 1.9), "side": Vector3(0, -0.3, 1.2)},
	{"front": Vector3(0, 0.05, -1.9), "roof": Vector3(0, 0.92, -0.05), "rear": Vector3(0.6, 0.5, 1.55), "side": Vector3(0, -0.1, 1.15)},
]
const AWARDS := [["Vollstrecker", 0, 1.0], ["Abrissbirne", 1, 60.0], ["Kettenreaktion", 4, 3.0], ["Kugelfang", 2, 80.0], ["Sammler", 3, 3.0], ["Kilometerfresser", 5, 400.0]]

static var scrap := 0
static var rounds := 0
static var wins := 0
static var kills := 0
static var best_wave := 0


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
static func earn(row: Array, won: bool, wave: int, diff: int) -> Array:
	var got := roundi((20.0 + row[1] / 8.0 + row[0] * 25.0 + (50.0 if won else 0.0) + wave * 15.0) * [0.8, 1.0, 1.25][diff])
	var fresh: Array[String] = []
	for list: Array[Dictionary] in [PAINTS, EXTRAS]:
		for e in list:
			if e.need > scrap and e.need <= scrap + got:
				fresh.append(e.name)
	scrap += got
	rounds += 1
	wins += int(won)
	kills += int(row[0])
	best_wave = maxi(best_wave, wave)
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
