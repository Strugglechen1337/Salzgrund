#!/bin/bash
# Baut Windows-ZIP und Android-APK gleichzeitig: tools/build.sh 0.1.0 [windows|android]
# Der App-Schlüssel liegt außerhalb des Repos (SCHLUESSEL). Er darf nie wechseln, sonst installiert Android keine Updates mehr.
set -eu
version=${1:?Version fehlt}; only=${2:-}
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Version als 1.2.3 angeben"; exit 1; }
root=$(cd "$(dirname "$0")/.." && pwd)
godot=${GODOT:-/d/DevCache/godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe}
keys=${SCHLUESSEL:-/d/DevCache/godot/salzgrund}
# Dort liegen Exportvorlagen und Editor-Einstellungen (Pfade zu JDK und Android-SDK)
export APPDATA=${GODOT_DATEN:-$(cygpath -w /d/DevCache/godot/portable)}
IFS=. read -r a b c <<< "$version"
code=$((a * 1000000 + b * 1000 + c + 1))
sed -i "s/^config\/version=.*/config\/version=\"$version\"/" "$root/project.godot"
sed -i "s/^version\/name=.*/version\/name=\"$version\"/; s/^version\/code=.*/version\/code=$code/" "$root/export_presets.cfg"
out=$root/build; mkdir -p "$out"; touch "$out/.gdignore"
"$godot" --headless --path "$(cygpath -m "$root")" --import > "$out/import.log" 2>&1
# Ohne --headless, denn fertig übersetzte Shader (kürzere Ladezeit beim ersten Start) gibt es nur mit echter Grafikausgabe
one() { # Jede Plattform baut in einer eigenen Kopie, damit sich die Zwischenspeicher nicht stören
	local dir=$out/kopie-$1; rm -rf "$dir"; mkdir -p "$dir"
	(cd "$root" && tar cf - --exclude=./build --exclude=./.git .) | tar xf - -C "$dir"
	if [ "$1" = windows ]; then
		rm -rf "$out/windows"; mkdir -p "$out/windows"
		"$godot" --rendering-method forward_plus --path "$(cygpath -m "$dir")" --export-release Windows "$(cygpath -m "$out/windows/Salzgrund.exe")" > "$out/windows.log" 2>&1
		rm -f "$out/Salzgrund-$version-windows-x86_64.zip"
		(cd "$out/windows" && python -c "import sys,zipfile
z=zipfile.ZipFile(sys.argv[1],'w',zipfile.ZIP_DEFLATED,compresslevel=9)
[z.write(f) for f in ('Salzgrund.exe','Salzgrund.pck')]
z.write('../../QUELLEN.md','QUELLEN.md')" "../Salzgrund-$version-windows-x86_64.zip")
	else
		GODOT_ANDROID_KEYSTORE_RELEASE_PATH=$(cygpath -m "$keys/salzgrund.keystore") GODOT_ANDROID_KEYSTORE_RELEASE_USER=salzgrund GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=$(cat "$keys/passwort.txt") \
			"$godot" --rendering-method mobile --path "$(cygpath -m "$dir")" --export-release Android "$(cygpath -m "$out/Salzgrund-$version-android.apk")" > "$out/android.log" 2>&1
	fi
	rm -rf "$dir"
}
[ "$only" = android ] || one windows & w=$!
[ "$only" = windows ] || one android & m=$!
wait $w; wait $m
grep -hE "ERROR|WARNING: .*export" "$out"/{windows,android}.log | sort | uniq -c || true
grep -c "Shader backen\|baking_shaders" "$out"/{windows,android}.log
(cd "$out" && ls -la *.zip *.apk && sha256sum *.zip *.apk)
