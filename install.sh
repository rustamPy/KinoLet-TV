#!/bin/sh
# Downloads Kinolet Installer for this Mac and opens it:
#   curl -fsSL https://raw.githubusercontent.com/rustamPy/Vzor-Samsung-TV/main/install.sh | sh
set -eu

main() {
  case "${LC_ALL:-${LANG:-}}" in ru* | uk* | be*) ru=1 ;; *) ru= ;; esac
  say() { if [ -n "$ru" ]; then echo "$1"; else echo "$2"; fi; }

  if [ "$(uname -s)" != Darwin ]; then
    say "Эта команда для Mac. Для Windows команда есть в README: https://github.com/rustamPy/Vzor-Samsung-TV" \
      "This command is for a Mac. The one for Windows is in the README: https://github.com/rustamPy/Vzor-Samsung-TV" >&2
    exit 1
  fi
  # A terminal running under Rosetta calls an Apple chip x86_64: ask the hardware.
  if [ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" = 1 ]; then chip=apple; else chip=intel; fi

  dmg="$HOME/Downloads/Kinolet-Installer.dmg"
  mkdir -p "$HOME/Downloads"
  say "Скачиваю Kinolet Installer..." "Downloading Kinolet Installer..."
  files=https://github.com/rustamPy/Vzor-Samsung-TV/releases/latest/download
  # Releases up to 1.0.7 have the file under the app's earlier name.
  name=Kinolet-mac-$chip.dmg
  curl -fsIL -o /dev/null "$files/$name" 2>/dev/null || name=Vzor-Tizen-mac-$chip.dmg
  curl -fL --retry 3 --progress-bar -o "$dmg.part" "$files/$name"
  hdiutil verify -quiet "$dmg.part"
  mv -f "$dmg.part" "$dmg"
  open "$dmg"
  say "Готово. Перетащи Kinolet Installer в папку Applications и запусти его оттуда." \
    "Done. Drag Kinolet Installer to the Applications folder and start it from there."
}

# At the end, so that a download cut halfway runs nothing.
main
