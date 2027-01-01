#!/usr/bin/env bash
# Builds the installer for people into installer/out: a .dmg for Apple and Intel Macs, an .exe for
# Windows. Runs on a Mac with the .NET 10 SDK. Any of: ./build.sh [osx-arm64] [osx-x64] [win-x64]
# Publishing: never replace a file of a release under the same name. GitHub's link can lead to the
# deleted one (404) for several minutes. Make a new release, or give the file another name.
set -euo pipefail
cd "$(dirname "$0")"
DOTNET="${DOTNET:-dotnet}"
export DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
./get-engine.sh
VERSION=$(sed -n 's:.*<Version>\(.*\)</Version>.*:\1:p' KinoletInstaller.csproj)
[ $# -gt 0 ] || set -- osx-arm64 osx-x64 win-x64
mkdir -p out

for rid in "$@"; do
  work=$(mktemp -d)
  "$DOTNET" publish KinoletInstaller.csproj -c Release -r "$rid" --self-contained -o "$work/app" -v quiet \
    -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -p:EnableCompressionInSingleFile=true
  case $rid in
    win-*) cp "$work/app/KinoletInstaller.exe" out/Kinolet-windows.exe ;;
    osx-*)
      name=$([ "$rid" = osx-arm64 ] && echo apple || echo intel)
      app="$work/dmg/Kinolet Installer.app"
      mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$work/i.iconset"
      cp "$work/app/KinoletInstaller" "$app/Contents/MacOS/"
      for s in 16 32 128 256 512; do
        sips -z $s $s ../brand/kinolet-icon.png --out "$work/i.iconset/icon_${s}x$s.png" >/dev/null
        sips -z $((s * 2)) $((s * 2)) ../brand/kinolet-icon.png --out "$work/i.iconset/icon_${s}x$s@2x.png" >/dev/null
      done
      iconutil -c icns "$work/i.iconset" -o "$app/Contents/Resources/icon.icns"
      sed "s/VERSION/$VERSION/g" Info.plist > "$app/Contents/Info.plist"
      python3 own-uuid.py "$app/Contents/MacOS/KinoletInstaller" "com.rustampy.vzor-tizen.installer.$rid"
      # Without Apple's paid certificate: macOS asks once before the first start (see README).
      codesign --force --deep --sign - "$app"
      ln -s /Applications "$work/dmg/Applications"
      hdiutil create -quiet -ov -volname "Kinolet Installer" -srcfolder "$work/dmg" -format UDZO "out/Kinolet-mac-$name.dmg"
      ;;
  esac
  rm -rf "$work"
done
ls -lh out
