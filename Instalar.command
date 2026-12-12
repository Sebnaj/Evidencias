#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
LOGDIR="$HOME/Library/Logs/Evidencias"
mkdir -p "$LOGDIR"
LOG="$LOGDIR/Instalacion-M1-$(date +%Y%m%d-%H%M%S)-$$.log"
exec > >(tee -a "$LOG") 2>&1
BUILD=""
STAGE=""
BACKUP=""
DEST="$HOME/Applications/Evidencias.app"
finish() {
  local status=$?
  trap - EXIT
  if [[ $status -ne 0 ]]; then
    echo ""
    echo "ERROR: la instalación no terminó correctamente (código $status)."
    if [[ -n "$BACKUP" && -e "$BACKUP" && ! -e "$DEST" ]]; then
      mv "$BACKUP" "$DEST" || echo "No se pudo restaurar la copia anterior: $BACKUP"
    fi
    echo "Envíame este registro para diagnosticarlo: $LOG"
  fi
  [[ -z "$BUILD" ]] || rm -rf "$BUILD"
  [[ -z "$STAGE" ]] || rm -rf "$STAGE"
  echo "Registro: $LOG"
  if [[ -t 0 ]]; then read -r -p 'Pulsa Return para cerrar esta ventana. ' _ || true; fi
  exit "$status"
}
trap finish EXIT
trap 'echo "Falló el comando en la línea $LINENO: $BASH_COMMAND"' ERR
fail() { echo "$*"; exit 1; }
echo '=== Evidencias académicas 1.2 — Apple Silicon ==='
[[ "$(uname -s)" == Darwin ]] || fail 'Este instalador requiere macOS.'
/usr/bin/sw_vers
[[ "$(/usr/sbin/sysctl -n hw.optional.arm64 2>/dev/null || true)" == 1 ]] || fail 'Esta versión es para Apple Silicon (M1 y posteriores).'
major="$(/usr/bin/sw_vers -productVersion | cut -d. -f1)"
[[ "$major" -ge 12 ]] || fail 'Se requiere macOS 12 Monterey o posterior.'
if ! /usr/bin/xcode-select -p >/dev/null 2>&1 || ! /usr/bin/xcrun --find swiftc >/dev/null 2>&1; then
  fail 'Faltan las herramientas de desarrollo de Apple. Ejecuta xcode-select --install en Terminal; cuando termine, vuelve a ejecutar este instalador.'
fi
if /usr/bin/pgrep -x Evidencias >/dev/null 2>&1; then
  fail 'Cierra Evidencias (Cmd+Q) antes de volver a ejecutar este instalador.'
fi
SDK="$(/usr/bin/xcrun --sdk macosx --show-sdk-path)"
/usr/bin/xcrun swiftc --version
BUILD="$(mktemp -d)"
APP="$BUILD/Evidencias.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/Info.plist"
cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
/usr/bin/plutil -lint "$APP/Contents/Info.plist"
echo 'Compilando exclusivamente para arm64 (M1/M2/M3 y posteriores)…'
/usr/bin/xcrun --sdk macosx swiftc -swift-version 5 -parse-as-library -sdk "$SDK" -target arm64-apple-macos12.0 Evidencias.swift -o "$APP/Contents/MacOS/Evidencias" -framework SwiftUI -framework AppKit -framework PDFKit -framework UniformTypeIdentifiers
chmod +x "$APP/Contents/MacOS/Evidencias"
/usr/bin/xcrun lipo -verify_arch arm64 "$APP/Contents/MacOS/Evidencias"
/usr/bin/file "$APP/Contents/MacOS/Evidencias"
echo 'Firmando y verificando la aplicación…'
/usr/bin/codesign --force --sign - "$APP"
/usr/bin/codesign --verify --strict "$APP"
mkdir -p "$HOME/Applications"
STAGE="$(mktemp -d "$HOME/Applications/.evidencias-stage.XXXXXX")"
/usr/bin/ditto "$APP" "$STAGE/Evidencias.app"
/usr/bin/codesign --verify --strict "$STAGE/Evidencias.app"
if [[ -e "$DEST" ]]; then
  backupdir="$(mktemp -d "$HOME/Applications/Evidencias-respaldo.XXXXXX")"
  BACKUP="$backupdir/Evidencias.app"
  mv "$DEST" "$BACKUP"
  echo "Versión anterior respaldada en: $BACKUP"
fi
mv "$STAGE/Evidencias.app" "$DEST"
echo "Aplicación instalada en: $DEST"
PORTABLE="$HOME/Desktop/Evidencias-1.2-AppleSilicon-$(date +%Y%m%d-%H%M%S).zip"
if /usr/bin/ditto -c -k --sequesterRsrc --keepParent "$DEST" "$PORTABLE"; then
  echo "Copia portátil creada: $PORTABLE"
else
  echo 'Aviso: no se pudo crear el ZIP portátil en el Escritorio. La aplicación sí está instalada.'
fi
echo 'Abriendo Evidencias…'
/usr/bin/open -n "$DEST"
for i in 1 2 3 4 5; do
  sleep 1
  if /usr/bin/pgrep -x Evidencias >/dev/null 2>&1; then
    echo 'Evidencias está en ejecución. Comprueba que aparezca su ventana.'
    echo 'INSTALACIÓN COMPLETADA.'
    exit 0
  fi
done
fail "La aplicación se instaló, pero no se detectó su proceso. Prueba abrirla desde Finder o ejecuta: \"$DEST/Contents/MacOS/Evidencias\""
