#!/bin/bash
# Baut alle Modelle, auf mehrere Blender-Prozesse verteilt: ./build.sh [Name ...]
B="${BLENDER:-/d/DevCache/blender/blender-5.2.3-windows-x64/blender.exe}"
D="$(cygpath -m "$(cd "$(dirname "$0")/../.." && pwd)")"
run() { "$B" -b --factory-startup -P "$D/tools/blender/models.py" -- "$D/assets/models" "$@" 2>&1 | grep -E 'MODELL|Error|line [0-9]+'; }
if [ $# -gt 0 ]; then run "$@"; exit; fi
run rad fahrzeug0 fahrzeug1 & run fahrzeug2 fahrzeug3 & run fahrzeug4 fahrzeug5 kiste container &
run fahrbahn fahrbahn_bruch pfeiler bruecke tank gras faesser feuertonne & run kolonne rohrbruecke mast rampe windpumpe windrotor laterne barrikade &
run schrottstapel wrack tanklaster reifenstapel huette wachturm & run fels0 fels1 fels2 nadel0 nadel1 baum0 baum1 &
run kugeltank halle flutlicht mauer schornstein ofen & run presse pressplatte kran magnet foerderband wuerfel bus zaun &
run haus0 haus1 haus2 tankstelle kirche strommast truemmer & run extra1 extra2 extra3 extra4 extra5 extra6 & wait
