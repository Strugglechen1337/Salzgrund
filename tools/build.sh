#!/bin/bash
# Baut Windows-ZIP, Linux-ZIP und Android-APK gleichzeitig: tools/build.sh 0.1.0 [windows|linux|android]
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
pack() { # ZIP mit Unix-Rechten, damit das Programm unter Linux nach dem Entpacken startbar ist
	rm -f "$out/Salzgrund-$version-$1-x86_64.zip"
	(cd "$out/$1" && python -c "import sys,zipfile
z=zipfile.ZipFile(sys.argv[1],'w',zipfile.ZIP_DEFLATED,compresslevel=9)
for path,name,mode in ((sys.argv[2],sys.argv[2],0o755),('Salzgrund.pck','Salzgrund.pck',0o644),('../../QUELLEN.md','QUELLEN.md',0o644)):
    i=zipfile.ZipInfo.from_file(path,name); i.create_system=3; i.external_attr=(0o100000|mode)<<16; i.compress_type=zipfile.ZIP_DEFLATED
    z.writestr(i,open(path,'rb').read())" "../Salzgrund-$version-$1-x86_64.zip" "$2")
}
one() { # Jede Plattform baut in einer eigenen Kopie, damit sich die Zwischenspeicher nicht stören
	local dir=$out/kopie-$1; rm -rf "$dir"; mkdir -p "$dir"
	(cd "$root" && tar cf - --exclude=./build --exclude=./.git .) | tar xf - -C "$dir"
	if [ "$1" = windows ]; then
		rm -rf "$out/windows"; mkdir -p "$out/windows"
		"$godot" --rendering-method forward_plus --path "$(cygpath -m "$dir")" --export-release Windows "$(cygpath -m "$out/windows/Salzgrund.exe")" > "$out/windows.log" 2>&1
		pack windows Salzgrund.exe
	elif [ "$1" = linux ]; then
		rm -rf "$out/linux"; mkdir -p "$out/linux"
		"$godot" --rendering-method forward_plus --path "$(cygpath -m "$dir")" --export-release Linux "$(cygpath -m "$out/linux/Salzgrund.x86_64")" > "$out/linux.log" 2>&1
		pack linux Salzgrund.x86_64
	else
		GODOT_ANDROID_KEYSTORE_RELEASE_PATH=$(cygpath -m "$keys/salzgrund.keystore") GODOT_ANDROID_KEYSTORE_RELEASE_USER=salzgrund GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=$(cat "$keys/passwort.txt") \
			"$godot" --rendering-method mobile --path "$(cygpath -m "$dir")" --export-release Android "$(cygpath -m "$out/Salzgrund-$version-android.apk")" > "$out/android.log" 2>&1
	fi
	rm -rf "$dir"
}
jobs=()
for p in windows linux android; do
	[ -n "$only" ] && [ "$only" != $p ] && continue
	one $p & jobs+=($!)
done
for j in "${jobs[@]}"; do wait $j; done
grep -hE "ERROR|WARNING: .*export" "$out"/{windows,linux,android}.log | sort | uniq -c || true
grep -c "Shader backen\|baking_shaders" "$out"/{windows,linux,android}.log || true
(cd "$out" && ls -la *.zip *.apk && sha256sum *.zip *.apk)
