# Übergabe für Salzgrund 1.3.0

Stand der Arbeit auf Basis von `db124c38`. Dieser Branch ist ein Zwischenstand und noch kein fertiges Release.

## Bereits vorbereitet

- Der 3er-Pokal behält das Teilnehmerfeld zwischen den Runden. Punkte werden anhand der Fahrzeugnummer statt des Namens getrennt und mit dem Rundenende übertragen. Abwesende Teilnehmer werden durch KI ersetzt.
- Das Ereignis für das Rundenende überträgt den Status des besiegten Bosses an Mitspieler. Die Netzwerkprotokollkennung wurde auf SALZGRUND17 erhöht. Alle Geräte benötigen dieselbe Version.
- Der neue Modus Kopfgeld vergibt Punkte und Schrott für Abschüsse und Kopfgelder. Das Ziel wird auf dem Radar markiert, die KI bevorzugt es und Überleben bringt eine Prämie.
- Revanchebonus, Schadensbericht nach Waffe, drei Favoritenplätze, zwei Lacke und zwei Meilensteine, beschädigungsabhängiger Motorklang und ein anziehender Magnetkran sind angelegt.
- Die Abschusskamera war bereits im Ausgangsstand vorhanden.

## Prüfung und verbleibende Arbeit

- `tests/feature_regression.tscn` prüft ein gleichbleibendes Pokalteilnehmerfeld, gleiche Spielernamen und die Kopfgeldübergabe. Der Test lief mit Godot 4.7.2 erfolgreich.
- Ein automatischer Solo-Lauf im Kopfgeldmodus erreichte 20 Spielsekunden ohne protokollierten Skriptfehler. Der Prozess meldete beim Beenden einen Fehlercode. Ursache untersuchen und vollständige Runden einschließlich Ergebnisbildschirm testen.
- Der Controller-Test meldete erreichbare Hauptmenüeinträge, wurde aber noch nicht vollständig abgeschlossen. Favoriten, Spieloberfläche und Übersetzungen grafisch sowie mit Touch und Controller prüfen.
- Zwei Geräte müssen Pokalrunden, Nachzügler, Trennung, Bossfortschritt und Kopfgeld samt Auswertung und Speicherstand gemeinsam testen. Bestehende Spielstände und die Android-Updateinstallation prüfen.
- Aus dem ursprünglichen Auftrag fehlen insbesondere die fünf zusätzlichen Fahrzeuge mit ihren Spezialfähigkeiten, die vorgeschlagenen Arenaereignisse außer dem Magnetkran, der Karrieremodus mit Gebietskarte und Bossen, persönliche KI-Rivalen, sichtbare Einschüsse an der Windschutzscheibe und lokaler Splitscreen. Die vorhandenen Ergänzungen benötigen noch Spieltests und Feinschliff.
- Die Probeexports für Windows, Linux und Android wurden vor den letzten Änderungen erstellt. Nach Abschluss der Arbeit alle drei erneut bauen, auf den jeweiligen Plattformen testen und erst dann als Release veröffentlichen.

## Android-Signatur und Builds

Der bestehende Android-Signierschlüssel liegt außerhalb des Repositories. Der Zertifikat-Fingerabdruck stimmt mit der veröffentlichten APK 1.2.0 überein. Das bestehende `tools/build.sh` beschreibt den Build und den Schlüsselpfad. Schlüssel und Passwort dürfen nicht eingecheckt oder veröffentlicht werden.

Vor einem Release Version und Changelog abschließen, Tests ausführen, anschließend die Artefakte mit dem vorhandenen Build-Skript erzeugen und Signatur, Installation und Update prüfen. Aktuell wurde kein Release erstellt.
