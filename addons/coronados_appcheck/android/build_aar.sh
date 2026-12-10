#!/usr/bin/env bash
# Compila el plugin a bin/coronados-appcheck.aar con javac (sin Gradle).
# Necesita el SDK de Android (android.jar), la plantilla android/build de Godot
# (godot-lib) y, sólo para compilar, las clases de Play Integrity que baja de
# maven.google.com (al exportar, Gradle agrega la dependencia: export_plugin.gd).
set -euo pipefail
cd "$(dirname "$0")"
SDK="${ANDROID_HOME:-$HOME/Android/Sdk}"
ANDROID_JAR="$(ls -d "$SDK"/platforms/android-3*/android.jar | sort -V | tail -1)"
GODOT_AAR="../../../android/build/libs/release/godot-lib.template_release.aar"
M=https://dl.google.com/dl/android/maven2
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
unzip -q -o "$GODOT_AAR" classes.jar -d "$TMP/godot"
# En Windows (Git Bash) javac necesita rutas C:\... separadas por ';'.
winpath() { if command -v cygpath >/dev/null 2>&1; then cygpath -w "$1"; else echo "$1"; fi; }
SEP=":"; command -v cygpath >/dev/null 2>&1 && SEP=";"
CP="$(winpath "$TMP/godot/classes.jar")"
for dep in com/google/android/play/integrity/1.6.0/integrity-1.6.0 \
           com/google/android/gms/play-services-tasks/18.2.0/play-services-tasks-18.2.0 \
           com/google/android/gms/play-services-basement/18.9.0/play-services-basement-18.9.0; do
  n=$(basename "$dep")
  curl -sfL "$M/$dep.aar" -o "$TMP/$n.aar"
  mkdir -p "$TMP/$n"
  unzip -q -o "$TMP/$n.aar" classes.jar -d "$TMP/$n"
  CP="$CP$SEP$(winpath "$TMP/$n/classes.jar")"
done
mkdir -p "$TMP/classes" "$TMP/aar" ../bin
javac -source 8 -target 8 -Xlint:-options -nowarn -bootclasspath "$ANDROID_JAR" -cp "$CP" \
  -d "$TMP/classes" $(find src -name '*.java')
(cd "$TMP/classes" && jar cf "$TMP/aar/classes.jar" .)
cp AndroidManifest.xml "$TMP/aar/"
: > "$TMP/aar/R.txt"
rm -f ../bin/coronados-appcheck.aar
(cd "$TMP/aar" && jar cf "$OLDPWD/../bin/coronados-appcheck.aar" .)
echo "listo: addons/coronados_appcheck/bin/coronados-appcheck.aar"
