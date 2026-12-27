class_name Challenges
## Kurze, feste Solo-Herausforderungen mit Bonus-Schrott als Belohnung.

const LIST: Array[Dictionary] = [
	{"id": "rost", "name": "Rost-Taufe", "text": "Gewinne ein klassisches Gefecht in der Salzschlucht mit der Natter – ohne Ausbau.", "arena": 0, "mode": "gefecht", "kind": 4, "bots": 3, "diff": 1, "tod": 0, "back": 0, "tuning": false, "reward": 150},
	{"id": "sturm", "name": "Sturmreiter", "text": "Erobere die Versandete Stadt im Abendrot mit dem Skorpion (König der Düne).", "arena": 3, "mode": "zone", "kind": 8, "bots": 4, "diff": 1, "tod": 2, "back": 3, "tuning": true, "reward": 200},
	{"id": "anker", "name": "Fels in der Brandung", "text": "Hole den Sprit im Schiffsfriedhof mit dem Bison gegen vier Gegner.", "arena": 5, "mode": "kanister", "kind": 7, "bots": 4, "diff": 1, "tod": 0, "back": 3, "tuning": true, "reward": 220},
	{"id": "klinge", "name": "Klingenmeister", "text": "Meistere die Waffenleiter im Roten Canyon bei Nacht mit dem Keiler.", "arena": 4, "mode": "leiter", "kind": 6, "bots": 4, "diff": 1, "tod": 3, "back": 10, "tuning": false, "reward": 250},
	{"id": "konvoi", "name": "Konvoi-Knacker", "text": "Stoppe den schwer gepanzerten Konvoi-Tanklaster in der Salzschlucht mit dem Glutofen.", "arena": 0, "mode": "konvoi", "kind": 2, "bots": 4, "diff": 1, "tod": 2, "back": 3, "tuning": true, "reward": 280},
	{"id": "boss", "name": "Kessel-Albtraum", "text": "Überstehe die Raffinerie bei Nacht mit dem Amboss und bezwinge den Boss-Laster.", "arena": 1, "mode": "wellen", "kind": 3, "bots": 2, "diff": 1, "tod": 0, "back": 0, "tuning": true, "reward": 350},
]

static var done := {}  # id -> true
static var active_id := ""


static func by_id(id: String) -> Dictionary:
	for c in LIST:
		if c.id == id:
			return c
	return {}


static func complete(id: String, won: bool, boss_killed: bool) -> int:
	var c := by_id(id)
	if c.is_empty():
		return 0
	var ok := boss_killed if id == "boss" else won
	if not ok or done.get(id, false):
		return 0
	done[id] = true
	var bonus := int(c.reward)
	var all_done := true
	for item: Dictionary in LIST:
		if not done.get(item.id, false):
			all_done = false
			break
	if all_done and not Garage.unlocked.get("challenger", false):
		Garage.unlocked["challenger"] = true
		bonus += 500
	Garage.scrap += bonus
	return bonus
