class_name Data
## Alle Spielwerte an einer Stelle: Fahrzeuge, Waffen, Fundstücke.

const VEHICLES: Array[Dictionary] = [
	{"name": "Wespe", "crew": "Staubreiter", "speed": 9, "accel": 9, "armor": 3, "handling": 9, "mass": 900.0, "engine": 0,
		"size": Vector3(1.8, 0.9, 4.2), "special": "Wespenschwarm", "icon": "schwarm", "text": "Alter Rallyewagen, leicht und giftig. Der Schwarm jagt sechs kleine Raketen auf alles in Reichweite."},
	{"name": "Dromedar", "crew": "Staubreiter", "speed": 7, "accel": 6, "armor": 6, "handling": 6, "mass": 1500.0, "engine": 0,
		"size": Vector3(1.9, 1.2, 4.6), "special": "Stahlnetz", "icon": "netz", "text": "Geländewagen, der jede Düne schluckt. Das Stahlnetz bremst den Gegner fast bis zum Stillstand."},
	{"name": "Glutofen", "crew": "Kesselwacht", "speed": 6, "accel": 6, "armor": 7, "handling": 5, "mass": 1900.0, "engine": 0,
		"size": Vector3(1.95, 1.2, 5.1), "special": "Feuersturm", "icon": "flamme", "text": "Pick-up mit Brennstofftank und Dachlanze. Der Feuersturm röstet alles vor der Motorhaube."},
	{"name": "Amboss", "crew": "Kesselwacht", "speed": 4, "accel": 4, "armor": 10, "handling": 4, "mass": 3000.0, "engine": 0,
		"size": Vector3(2.1, 1.6, 6.4), "special": "Druckwelle", "icon": "welle", "text": "Sechsradlaster mit Räumschild. Die Druckwelle schleudert Gegner durch die Luft."},
	{"name": "Natter", "crew": "Staubreiter", "speed": 10, "accel": 8, "armor": 4, "handling": 7, "mass": 1200.0, "engine": 1,
		"size": Vector3(1.95, 0.76, 4.5), "special": "Rammstoß", "icon": "ramme", "text": "Flach, laut, schnell. Der Rammstoß macht aus dem Wagen ein Geschoss."},
	{"name": "Kojote", "crew": "Kesselwacht", "speed": 8, "accel": 8, "armor": 5, "handling": 8, "mass": 1100.0, "engine": 1,
		"size": Vector3(1.9, 1.0, 4.1), "special": "Enterhaken", "icon": "haken", "text": "Offener Buggy aus Rohren und Trotz. Der Enterhaken trifft hart und reißt das Ziel heran."},
	{"name": "Keiler", "crew": "Staubreiter", "speed": 9, "accel": 7, "armor": 6, "handling": 5, "mass": 1700.0, "engine": 0,
		"size": Vector3(1.9, 1.04, 4.75), "special": "Breitseite", "icon": "salve", "text": "Straßenkreuzer aus der guten alten Zeit, breit und bissig. Die Breitseite jagt fünf Kanonenschüsse hintereinander geradeaus."},
	{"name": "Bison", "crew": "Kesselwacht", "speed": 5, "accel": 5, "armor": 9, "handling": 6, "mass": 2800.0, "engine": 0,
		"size": Vector3(2.2, 1.38, 5.2), "special": "Schutzschild", "icon": "schild", "text": "Gepanzerter Halbketten-Umbau, dreht selbst im Stand eng ein. Der Schutzschild legt eine Kuppel um den Wagen und sprengt Angreifer weg."},
	{"name": "Skorpion", "crew": "Staubreiter", "speed": 10, "accel": 10, "armor": 3, "handling": 10, "mass": 780.0, "engine": 1,
		"size": Vector3(1.75, 0.96, 4.05), "special": "Brandspur", "icon": "flamme", "text": "Leichtes Endzeit-Dreirad mit spitzer Gabel und freiem Heckmotor. Die Brandspur zündet einen Schub und hinterlässt ein Meer aus Feuer."},
	{"name": "Schakal", "crew": "Staubreiter", "speed": 9, "accel": 8, "armor": 4, "handling": 9, "mass": 1050.0, "engine": 0,
		"size": Vector3(1.85, 0.96, 4.4), "special": "Seilwinde", "icon": "winde", "text": "Hochgelegte Jagdlimousine mit Reißzähnen. Die Seilwinde harpuniert den Gegner und schleift ihn am Seil hinterher, bis es reißt."},
	{"name": "Witwe", "crew": "Kesselwacht", "speed": 8, "accel": 9, "armor": 4, "handling": 8, "mass": 950.0, "engine": 0,
		"size": Vector3(1.8, 1.04, 4.0), "special": "Ölspur", "icon": "oel", "text": "Kleiner Hotrod mit offenem Motor und acht Spinnenbeinen. Auf der Ölspur rutscht jeder weg, der zweite Druck zündet sie an."},
	{"name": "Mammut", "crew": "Kesselwacht", "speed": 3, "accel": 3, "armor": 10, "handling": 3, "mass": 3600.0, "engine": 0,
		"size": Vector3(2.4, 1.5, 5.9), "special": "Räumschild", "icon": "schaufel", "text": "Muldenkipper aus dem Tagebau, schwerer als alles andere. Mit gesenktem Räumschild schiebt er jeden aus dem Weg, und von vorn prallt fast alles ab."},
	{"name": "Geier", "crew": "Staubreiter", "speed": 9, "accel": 7, "armor": 5, "handling": 7, "mass": 1450.0, "engine": 0,
		"size": Vector3(1.95, 1.1, 4.7), "special": "Angriffsdrohne", "icon": "jagddrohne", "text": "Hochgelegter alter Pickup mit Blechschwingen. Die Drohne startet von der Pritsche, kreist über dem Gegner, schießt und stürzt sich am Ende auf ihn."},
	{"name": "Maulwurf", "crew": "Kesselwacht", "speed": 4, "accel": 6, "armor": 9, "handling": 7, "mass": 2600.0, "engine": 0,
		"size": Vector3(2.2, 1.2, 4.3), "special": "Bodenstoß", "icon": "beben", "text": "Kompakter Kettenpanzer mit Grabkrallen, dreht auf der Stelle. Die Erdramme jagt drei Stoßwellen durch den Boden und wirft alles ringsum in die Luft."},
]

enum { MG, ROHR, SPUER, MOERSER, MINE, SCHROT, SPEZIAL, FLAMME, SAEGE, BLITZ, DREH, HARPUNE, HAGEL, SCHIENE, TURM, KRAEHE, HAFT }

## cost: Munition je Alternativschuss, hold: Dauerfeuer bei gehaltener Taste
const WEAPONS: Array[Dictionary] = [
	{"name": "Bord-MG", "icon": "mg", "alt": "", "dmg": 3.0, "cd": 0.1, "ammo": 0, "max": 0, "speed": 0.0, "radius": 0.0, "color": Color("ffd27a")},
	{"name": "Rohrrakete", "icon": "rakete", "alt": "Fächer", "cost": 3, "dmg": 24.0, "cd": 0.5, "ammo": 6, "max": 18, "speed": 72.0, "radius": 3.5, "color": Color("ffb45a")},
	{"name": "Spürhund", "icon": "lenkrakete", "alt": "Rudel", "cost": 3, "dmg": 18.0, "cd": 0.8, "ammo": 5, "max": 15, "speed": 38.0, "radius": 3.0, "color": Color("ff5a4a")},
	{"name": "Fassmörser", "icon": "moerser", "alt": "Dreierwurf", "cost": 3, "dmg": 33.0, "cd": 1.1, "ammo": 4, "max": 12, "speed": 24.0, "radius": 6.5, "color": Color("d99a4a")},
	{"name": "Tretmine", "icon": "mine", "alt": "Streuwurf", "cost": 3, "dmg": 36.0, "cd": 0.7, "ammo": 4, "max": 12, "speed": 0.0, "radius": 5.5, "color": Color("c4cf6a")},
	{"name": "Schrotkanone", "icon": "schrot", "alt": "Rückstoß", "cost": 3, "dmg": 30.0, "cd": 0.85, "ammo": 6, "max": 18, "speed": 0.0, "radius": 0.0, "color": Color("ffe08a")},
	{"name": "Spezialwaffe", "icon": "spezial", "alt": "", "dmg": 35.0, "cd": 1.5, "ammo": 1, "max": 3, "speed": 48.0, "radius": 3.0, "color": Color("ff8a2a")},
	{"name": "Flammenwerfer", "icon": "flamme", "alt": "Brandkanister", "cost": 15, "dmg": 3.0, "cd": 0.08, "ammo": 60, "max": 120, "speed": 0.0, "radius": 0.0, "color": Color("ff7a1e"), "hold": true},
	{"name": "Sägewerfer", "icon": "saege", "alt": "Dreiersäge", "cost": 3, "dmg": 22.0, "cd": 0.6, "ammo": 5, "max": 15, "speed": 44.0, "radius": 1.6, "color": Color("d6dde0")},
	{"name": "Blitzwerfer", "icon": "blitz", "alt": "Entladung", "cost": 3, "dmg": 22.0, "cd": 0.75, "ammo": 6, "max": 15, "speed": 0.0, "radius": 0.0, "color": Color("7fd4ff")},
	{"name": "Drehkanone", "icon": "drehkanone", "alt": "", "dmg": 2.7, "cd": 0.05, "ammo": 90, "max": 180, "speed": 0.0, "radius": 0.0, "color": Color("ffc23d"), "hold": true},
	{"name": "Harpune", "icon": "harpune", "alt": "", "dmg": 20.0, "cd": 0.9, "ammo": 4, "max": 10, "speed": 78.0, "radius": 1.5, "color": Color("c9c2ae")},
	{"name": "Raketenhagel", "icon": "hagel", "alt": "", "dmg": 15.0, "cd": 2.2, "ammo": 2, "max": 5, "speed": 30.0, "radius": 4.2, "color": Color("ff9a3c")},
	{"name": "Schienenkanone", "icon": "schiene", "alt": "", "dmg": 52.0, "cd": 1.7, "ammo": 3, "max": 8, "speed": 0.0, "radius": 0.0, "color": Color("b79aff")},
	{"name": "Selbstschussanlage", "icon": "turm", "alt": "", "dmg": 3.4, "cd": 1.2, "ammo": 1, "max": 3, "speed": 0.0, "radius": 0.0, "color": Color("9ac46a")},
	{"name": "Krähenfüße", "icon": "kraehe", "alt": "", "dmg": 8.0, "cd": 0.9, "ammo": 3, "max": 8, "speed": 0.0, "radius": 3.6, "color": Color("a9b3b6")},
	{"name": "Haftladung", "icon": "haft", "alt": "Doppelwurf", "cost": 2, "dmg": 46.0, "cd": 0.9, "ammo": 3, "max": 9, "speed": 46.0, "radius": 5.0, "color": Color("e84a3a")},
]

## Fundstücke: Nummern unter 20 sind Waffen, danach Aufwertungen.
enum { P_SPEZIAL = 20, P_FLICK, P_VOLL, P_SCHILD, P_WUT, P_NEBEL, P_NITRO, P_STACHEL, P_STOER, P_MAGNET, P_LADER, P_LUFT, P_ZAPFER, P_DROHNE }
const POWERS := {
	P_SPEZIAL: ["Spezialladung", "spezial", Color("ff8a2a"), 16],
	P_FLICK: ["Reparatur", "reparatur", Color("8fdc5a"), 12],
	P_VOLL: ["Generalüberholung", "voll", Color("5cf08a"), 2],
	P_SCHILD: ["Stahlmantel", "schild", Color("6ab4ff"), 5],
	P_WUT: ["Doppelter Schaden", "wut", Color("ff4a3a"), 5],
	P_NEBEL: ["Tarnnebel", "nebel", Color("c9b8e8"), 4],
	P_NITRO: ["Nitrotank", "nitro", Color("4ae0ff"), 6],
	P_STACHEL: ["Stachelpanzer", "stachel", Color("d6dde0"), 4],
	P_STOER: ["Störimpuls", "stoer", Color("9a8aff"), 4],
	P_MAGNET: ["Schrottmagnet", "magnet", Color("ff6a9a"), 4],
	P_LADER: ["Schnelllader", "lader", Color("ffc23d"), 5],
	P_LUFT: ["Luftschlag", "luft", Color("ff7a4a"), 3],
	P_ZAPFER: ["Schrottzapfer", "zapfer", Color("c4545a"), 4],
	P_DROHNE: ["Flickdrohne", "drohne", Color("7ae0b0"), 4],
}
## Zeitlich begrenzte Aufwertungen: Feld im Fahrzeug und Dauer in Sekunden
const TIMED := {
	P_SCHILD: ["shield_t", 8.0], P_WUT: ["boost_t", 10.0], P_NEBEL: ["fog_t", 10.0], P_NITRO: ["nitro_t", 6.0], P_STACHEL: ["spike_t", 12.0],
	P_MAGNET: ["magnet_t", 14.0], P_LADER: ["rapid_t", 10.0], P_ZAPFER: ["leech_t", 12.0], P_DROHNE: ["drone_t", 12.0],
}
const WEAPON_DROPS: Array[int] = [ROHR, SPUER, MOERSER, MINE, SCHROT, FLAMME, SAEGE, BLITZ, DREH, HARPUNE, HAGEL, SCHIENE, TURM, KRAEHE, HAFT]

const BOT_NAMES: Array[String] = ["Rostfaust", "Dürre", "Habicht", "Natron", "Asche-Jo", "Keilriemen", "Grubenhund", "Mutter Kolben", "Schrottke", "Sirene", "Zunder", "Blechzahn", "Kanister", "Staublunge"]
## id ist der Name der Datei in scripts/arenas
const ARENAS: Array[Dictionary] = [
	{"id": "schlucht", "name": "Salzschlucht", "text": "Klippen, eine Schlucht mit Stahlbrücke und ein Highway, dem ein Stück fehlt."},
	{"id": "raffinerie", "name": "Raffinerie bei Nacht", "text": "Verlassen, aber noch unter Druck: Aus den Leitungen schießen Flammen."},
	{"id": "schrottplatz", "name": "Schrottplatz", "text": "Enge Gassen aus Altblech. Die Presse fragt nicht, wer noch drinsitzt."},
	{"id": "stadt", "name": "Versandete Stadt", "text": "Die Dünen haben die Häuser halb verschluckt, und der nächste Sturm kommt bald."},
	{"id": "canyon", "name": "Roter Canyon", "text": "Tafelberge, Felsbögen und Staubpisten. Wer oben auf dem Plateau steht, hat das Sagen."},
	{"id": "hafen", "name": "Schiffsfriedhof", "text": "Ein zerbrochener Rost-Frachter im trockenen Meeresboden: befahrbarer Rumpf, Container-Gassen und Hafenkräne."},
]
const MODES := {"gefecht": "Jeder gegen jeden", "kopfgeld": "Kopfgeld", "banden": "Bande gegen Bande", "leiter": "Waffenleiter", "zone": "König der Düne", "kanister": "Sprit-Raub", "konvoi": "Konvoi", "wellen": "Überfall (gemeinsam)"}
## Kurz erklärt im Menü: worum es geht und wann Schluss ist
const MODE_TEXT := {
	"gefecht": "Kein Team, kein Ziel außer Überleben. Wer als Letzter noch fährt, gewinnt.",
	"kopfgeld": "Auf einen Fahrer ist Geld ausgesetzt. Wer ihn erwischt, kassiert und wird selbst gejagt.",
	"banden": "Zwei Banden, eine Arena. Es gewinnt die Seite, die zuletzt noch einen Wagen hat.",
	"leiter": "Jeder Abschuss bringt die nächste Waffe. Wer mit der letzten trifft, hat gewonnen.",
	"zone": "Halte den markierten Kreis allein, das bringt Punkte. Alle 35 Sekunden wandert er weiter.",
	"kanister": "Schnapp dir den Kanister und behalte ihn. Der Träger sammelt Punkte und wird gejagt.",
	"konvoi": "Die Angreifer müssen den Panzerlaster stoppen, bevor die Zeit abläuft. Die Eskorte hält dagegen.",
	"wellen": "Gemeinsam gegen immer stärkere Wellen, mit dicken Brocken zwischendurch. Wie weit kommt ihr?",
}
const TIMES: Array[String] = ["Standard", "Mittag", "Abendrot", "Nacht"]
const MUTATORS: Array[Dictionary] = [
	{"name": "Aus", "text": "Klassische Salzgrund-Regeln."},
	{"name": "Niedrige Schwerkraft", "text": "Halbe Schwerkraft für riesige Sprünge."},
	{"name": "Dauer-Sandsturm", "text": "Ununterbrochener Sturm mit Blitzen und Staubteufel."},
	{"name": "Nur schwere Waffen", "text": "Nur Raketen, Mörser, Hagel, Schiene und Haftladungen."},
	{"name": "Turbo-Wahnsinn", "text": "Doppelte Turbo-Ladung und +35 % Turbo-Spitzentempo."},
	{"name": "Glaskanonen", "text": "Alle verursachen doppelten Schaden – kurze, explosive Duelle."},
]
const CUP_MODES: Array[String] = ["gefecht", "zone", "kanister"]
## Waffenleiter: Jeder Abschuss mit der aktuellen Waffe bringt die nächste, der Abschuss mit der letzten gewinnt.
const LADDER := [DREH, SPUER, SCHROT, SCHIENE, BLITZ, HAFT, FLAMME, SAEGE]
## Fahrzeug-Abstimmungen in der Werkstatt: spürbare Stärken mit echtem Gegengewicht
const TUNES: Array[Dictionary] = [
	{"name": "Ausgewogen", "text": "Serienbalance ohne Abstriche.", "speed": 1.0, "armor": 1.0, "dmg": 1.0, "ram": 1.0, "turn": 1.0, "turbo": 1.0},
	{"name": "Rammbock", "text": "+14 % Panzerung, +25 % Ramme, -8 % Tempo", "speed": 0.92, "armor": 1.14, "dmg": 1.0, "ram": 1.25, "turn": 0.95, "turbo": 1.0},
	{"name": "Leichtbau", "text": "+9 % Tempo, +12 % Lenkung, -12 % Panzerung", "speed": 1.09, "armor": 0.88, "dmg": 1.0, "ram": 0.88, "turn": 1.12, "turbo": 1.08},
	{"name": "Waffenträger", "text": "+12 % Waffenschaden, -15 % Turbolaufzeit", "speed": 0.98, "armor": 1.0, "dmg": 1.12, "ram": 1.0, "turn": 1.0, "turbo": 0.85},
]
## Kurze Beschreibungen der Power-ups für das Handbuch
const POWER_TEXT := {
	P_SPEZIAL: "Gibt eine zusätzliche Ladung der fahrzeugeigenen Spezialwaffe.",
	P_FLICK: "Repariert 40 % Panzerung, glättet Zonen und bringt ein verlorenes Rad zurück.",
	P_VOLL: "Stellt die gesamte Panzerung wieder her, löscht Feuer und flickt platte Reifen.",
	P_SCHILD: "Stahlmantel reduziert 8 Sekunden lang 88 % allen eingehenden Schadens.",
	P_WUT: "Verdoppelt 10 Sekunden lang den eigenen Schaden.",
	P_NEBEL: "Macht den Wagen 10 Sekunden lang für Gegner fast unsichtbar und löst Zielerfassung.",
	P_NITRO: "6 Sekunden kostenloser Dauer-Turbo ohne Verbrauch.",
	P_STACHEL: "Stachelpanzer: 2,6× eigener Rammschaden und wirft feindliche Rammstöße zurück.",
	P_STOER: "Störimpuls: legt Gegner im Umkreis lahm, löscht Schilde und vernichtet Lenkraketen.",
	P_MAGNET: "Zieht Fundstücke aus bis zu 14 Metern Entfernung direkt zum Wagen.",
	P_LADER: "Halbiert nahezu die Nachladezeiten aller Waffen für 10 Sekunden.",
	P_LUFT: "Ruft einen Luftschlag auf die bis zu drei nächsten Gegner.",
	P_ZAPFER: "Heilt 12 Sekunden lang 35 % des selbst ausgeteilten Schadens als Panzerung.",
	P_DROHNE: "Eine Reparaturdrohne begleitet den Wagen und flickt ihn 12 Sekunden lang.",
}
## Nach dem Totalschaden: 0 heißt zuschauen, sonst Minuten, in denen man immer wieder einsteigt
const COMEBACK := {0: "Zuschauen", 3: "Weiterfahren, 3 Minuten", 5: "Weiterfahren, 5 Minuten", 8: "Weiterfahren, 8 Minuten"}


static func drop_name(t: int) -> String:
	return POWERS[t][0] if t >= 20 else WEAPONS[t].name


static func drop_icon(t: int) -> String:
	return POWERS[t][1] if t >= 20 else WEAPONS[t].icon


static func drop_color(t: int) -> Color:
	return POWERS[t][2] if t >= 20 else WEAPONS[t].color


static var _icons := {}


## Bleibt geladen: Die Anzeige malt nur mit der Nummer der Textur und hält sie nicht selbst fest.
static func icon(name: String) -> Texture2D:
	if not _icons.has(name):
		_icons[name] = load("res://assets/icons/%s.svg" % name)
	return _icons[name]


## Tempo, bei dem Motorklang, Kamera und Lenkung „schnell“ meinen. Nur mit Turbo fährt man darüber.
const FAST := 24.0


## Meter je Sekunde ohne Turbo: 70 bis 92 km/h.
static func top_speed(k: int) -> float:
	return 15.5 + 1.0 * float(VEHICLES[k].speed)


static func acceleration(k: int) -> float:
	return 4.4 + 0.42 * float(VEHICLES[k].accel)


static func max_armor(k: int) -> float:
	return 140.0 + 24.0 * float(VEHICLES[k].armor)


static func turn_rate(k: int) -> float:
	return 1.2 + 0.085 * float(VEHICLES[k].handling)
