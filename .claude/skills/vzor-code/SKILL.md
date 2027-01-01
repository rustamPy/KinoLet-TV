---
name: vzor-code
description: "Rules for changing the Vzor Tizen app (Samsung TV, Flutter) and its installer. Use before writing or reviewing any code in app/ or installer/."
---

# Changing Vzor Tizen

A Flutter app for Samsung TVs (Tizen 6.0+) in `app/`, and a .NET installer for Mac and Windows in `installer/`.

| Where | What |
|---|---|
| `app/lib/core/providers/` | Catalogues: Kinogo, HDRezka |
| `app/lib/core/site.dart` | Loads pages of the catalogue |
| `app/lib/core/streams.dart`, `app/lib/ui/player.dart` | Video sources and the player |
| `app/lib/core/settings.dart`, `app/lib/ui/settings_screen.dart` | Settings |
| `app/lib/main.dart` | The start and the menu at the left |
| `app/test/kinolet_ui_test.dart` | Walks through the screens with a remote |

## The remote comes first

- Every control is reached with the arrows, shows its focus, works with OK. Back goes one step back.
- Use `InkWell`, buttons, `ListTile`. A bare `GestureDetector` cannot be reached with a remote: this broke the profile once.
- On a TV text is typed with `TvKeys` (`app/lib/ui/tv_keys.dart`) or a field that `tv_text_focus_test.dart` covers.
- `Orientation2.tv` is the TV layout, `Tizen.on` a real Samsung TV. There is no file picker there.
- One player at a time, and little memory: no second video, no large pictures kept.

## Sites

- Be gentle. HDRezka shuts out an address that asks a lot at once, so all its requests go through `RezkaGate`. No loops against a live site in tests.
- Never get around a paid limit, a sign-in or a bot check.

## Style

- Keep what works. Change only what was asked, name other problems in the answer.
- Lines up to 120 characters. Comments say why, not what. Interface texts are short and in Russian. No emojis.
- A new behaviour gets a test. One for a screen goes through it with the remote: `_walk` in `kinolet_ui_test.dart`.

## Check

```bash
tool/release.sh check
```

All tests and the analyzer. `parser_test` and `compat_test` fail without pages that are not in the repository; the script knows. Anything else is a real failure.

Never commit what builds rewrite by themselves: `app/analysis_options.yaml`, `GeneratedPluginRegistrant.*`, `app/ios/Flutter/ephemeral/`, `app/linux/flutter/generated_plugin*`. Add files by name, not with `git add -A`.

Say plainly what was not tried on a real TV.
