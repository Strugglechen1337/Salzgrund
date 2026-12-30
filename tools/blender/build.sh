#!/bin/bash
# Baut alle Modelle, auf mehrere Blender-Prozesse verteilt: ./build.sh [Name ...]
B="${BLENDER:-/d/DevCache/blender/blender-5.2.3-windows-x64/blender.exe}"
D="$(cygpath -m "$(cd "$(dirname "$0")/../.." && pwd)")"
run() { "$B" -b --factory-startup -P "$D/tools/blender/models.py" -- "$D/assets/models" "$@" 2>&1 | grep -E 'MODELL|Error|line [0-9]+'; }
if [ $# -gt 0 ]; then run "$@"; exit; fi
run rad rad2 fahrzeug0 fahrzeug1 fahrzeug6 & run fahrzeug2 fahrzeug3 & run fahrzeug4 fahrzeug5 fahrzeug9 fahrzeug10 rad_kojote kiste container & run fahrzeug11 fahrzeug12 & run fahrzeug13 drohne rad_kette kettenglied &
run fahrbahn fahrbahn_bruch pfeiler bruecke tank gras faesser feuertonne & run kolonne rohrbruecke mast rampe windpumpe windrotor laterne barrikade &
run schrottstapel schrottstapel2 schrottstapel_fern tanklaster reifenstapel huette wachturm & run wrack0 wrack1 wrack2 wrack3 & run wrack4 wrack5 wrack_fern0 wrack_fern1 & run fels0 fels1 fels2 nadel0 nadel1 baum0 baum1 &
run kugeltank halle flutlicht mauer schornstein ofen & run presse pressplatte kran magnet foerderband wuerfel bus zaun &
run haus0 haus1 & run haus2 kirche & run fabrik tankstelle strommast truemmer & run extra1 extra2 extra3 extra4 extra5 extra6 &
run ausbau_dach1 ausbau_dach2 ausbau_dach3 ausbau_rohre1 ausbau_rohre2 ausbau_rohre3 ausbau_ramme1 ausbau_ramme2 ausbau_ramme3 ausbau_motor1 ausbau_motor2 ausbau_turbo1 ausbau_turbo2 ausbau_dorn werkstatt &
run tafel0 tafel0_k tafel1 tafel1_k kaktus0 kaktus1 busch & run schiff_bug & run schiff_heck & run tafel2 tafel2_k bogen0 bogen0_k bogen1 bogen1_k & wait
