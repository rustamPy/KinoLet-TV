<p align="center">
  <img src="brand/vzor-icon.png" width="112" alt="Vzor">
</p>

<h1 align="center">Vzor Tizen</h1>

<p align="center">
  Фильмы, сериалы, мультфильмы и аниме на телевизорах Samsung.<br>
  Бесплатно, без рекламы, с открытым кодом. Управляется обычным пультом.
</p>

<p align="center">
  <img src="docs/tv-home.jpg" width="49%" alt="Главная">
  <img src="docs/tv-shelf.jpg" width="49%" alt="Полки с фильмами">
</p>
<p align="center">
  <img src="docs/tv-title.jpg" width="49%" alt="Страница сериала">
  <img src="docs/tv-menu.jpg" width="49%" alt="Меню">
</p>

# Установка

Нужны телевизор Samsung **2021 года или новее** (Tizen 6.0+), компьютер в той же сети и бесплатная учётная запись Samsung.

# Mac

Открой «Терминал», вставь команду и нажми Enter:

```sh
curl -fsSL https://raw.githubusercontent.com/rustamPy/Vzor-Samsung-TV/main/install.sh | sh
```

Перетащи **Vzor Tizen Installer** в папку Applications и запусти его оттуда.

# Windows

Открой PowerShell, вставь команду и нажми Enter:

```powershell
irm https://raw.githubusercontent.com/rustamPy/Vzor-Samsung-TV/main/install.ps1 | iex
```

Установщик скачается и откроется сам.

# Дальше в установщике

1. Он найдёт телевизор и покажет, как включить на нём режим разработчика.
2. Нажми «Установить Vzor Tizen» и войди в Samsung на открывшейся странице. Остальное программа сделает сама.

Без команды: [Mac с чипом Apple](https://github.com/rustamPy/Vzor-Samsung-TV/releases/latest/download/Vzor-Tizen-mac-apple.dmg) · [Mac с Intel](https://github.com/rustamPy/Vzor-Samsung-TV/releases/latest/download/Vzor-Tizen-mac-intel.dmg) · [Windows 10 и 11](https://github.com/rustamPy/Vzor-Samsung-TV/releases/latest/download/Vzor-Tizen-windows.exe)

Чтобы обновить приложение, открой установщик ещё раз.

**Компьютер не открывает установщик?** У него нет платной подписи Apple и Microsoft.
- Mac: Системные настройки → «Конфиденциальность и безопасность» → «Всё равно открыть». Доступ к локальной сети разреши.
- Windows: «Подробнее» → «Выполнить в любом случае».

**Зачем вход в Samsung?** Телевизор принимает только приложения с сертификатом, который Samsung выдаёт для него. Пароль установщик не видит, сертификат остаётся на твоём компьютере.

## Что умеет

- Два каталога: Kinogo и HDRezka, переключаются в настройках.
- Выбор озвучки, качества и субтитров, следующая серия включается сама.
- Списки, оценки и история, вход с телефона по QR-коду, совместный просмотр.
- Фильмы HDRezka, где все озвучки по подписке Premium, отмечены звёздочкой, их можно скрыть.

## Технические детали

- **Приложение:** Flutter и [flutter-tizen](https://github.com/flutter-tizen/flutter-tizen), код в `app/`. Видео играет плеер самого телевизора.
- **Установщик:** C# и Avalonia, код в `installer/`, движок [Apps2Samsung](https://github.com/Apps2Samsung/Apps2Samsung).
- **Синхронизация:** [Supabase](supabase/README.md), хранит только списки и прогресс.

Посмотреть на Mac и собрать для телевизора:

```sh
cd app
flutter run -d macos
flutter-tizen build tpk --device-profile tv --release
```

Как прислать изменения: [CONTRIBUTING.md](CONTRIBUTING.md).

## Важно

Это неофициальный клиент, он не связан с Samsung, Kinogo и HDRezka. Своих видео и серверов с видео у него нет: всё загружается с сайтов прямо на телевизор, за содержимое отвечают их владельцы.

Основан на [nanomolydev/Vzor](https://github.com/nanomolydev/Vzor). Лицензия [GPL-3.0](LICENSE). Установщик использует код Apps2Samsung, © Patrick Stel и участники, GPL-3.0. Шрифт [Sofia Sans](app/assets/fonts/SofiaSans-OFL.txt), OFL.


# ENGLISH

<p align="center">
  <img src="brand/vzor-icon.png" width="112" alt="Vzor">
</p>

<h1 align="center">Vzor Tizen</h1>

<p align="center">
  Movies, TV shows, cartoons, and anime on Samsung Smart TVs.<br>
  Free, ad-free, and open-source. Controlled with your regular TV remote.
</p>

<p align="center">
  <img src="docs/tv-home.jpg" width="49%" alt="Home screen">
  <img src="docs/tv-shelf.jpg" width="49%" alt="Movie collections">
</p>
<p align="center">
  <img src="docs/tv-title.jpg" width="49%" alt="TV show details">
  <img src="docs/tv-menu.jpg" width="49%" alt="Menu">
</p>

# Installation

You need a Samsung TV from **2021 or later** (Tizen 6.0+), a computer connected to the same network, and a free Samsung account.

# Mac

Open Terminal, paste the following command, and press Enter:

```sh
curl -fsSL https://raw.githubusercontent.com/rustamPy/Vzor-Samsung-TV/main/install.sh | sh
```

Drag **Vzor Tizen Installer** into the Applications folder and launch it from there.

# Windows

Open PowerShell, paste the following command, and press Enter:

```powershell
irm https://raw.githubusercontent.com/rustamPy/Vzor-Samsung-TV/main/install.ps1 | iex
```

The installer will download and launch automatically.

# Using the installer

1. The installer will detect your TV and guide you through enabling Developer Mode.
2. Click "Install Vzor Tizen" and sign in to your Samsung account on the page that opens. The installer will take care of the rest.

Direct downloads: [Mac with Apple Silicon](https://github.com/rustamPy/Vzor-Samsung-TV/releases/latest/download/Vzor-Tizen-mac-apple.dmg) · [Intel Mac](https://github.com/rustamPy/Vzor-Samsung-TV/releases/latest/download/Vzor-Tizen-mac-intel.dmg) · [Windows 10 and 11](https://github.com/rustamPy/Vzor-Samsung-TV/releases/latest/download/Vzor-Tizen-windows.exe)

To update the application, simply launch the installer again.

**Can't open the installer on your computer?** The installer does not have paid Apple or Microsoft code-signing certificates.

- Mac: System Settings → Privacy & Security → Open Anyway. Allow local network access when prompted.
- Windows: More Info → Run Anyway.

**Why do I need to sign in to Samsung?** Samsung TVs only accept applications signed with a certificate issued by Samsung for the specific device. The installer never sees your password, and the certificate remains on your computer.

## Features

- Two content catalogs: Kinogo and HDRezka. Switch between them in Settings.
- Select audio tracks, video quality, and subtitles. Automatically play the next episode.
- Watchlists, ratings, viewing history, QR-code sign-in from your phone, and watch parties.
- HDRezka titles whose audio tracks are exclusively available through a Premium subscription are marked with a star and can be hidden.

## Technical Details

- **Application:** Flutter and [flutter-tizen](https://github.com/flutter-tizen/flutter-tizen). Source code is located in `app/`. Video playback uses the TV's native player.
- **Installer:** C# and Avalonia, powered by [Apps2Samsung](https://github.com/Apps2Samsung/Apps2Samsung). Source code is located in `installer/`.
- **Synchronization:** [Supabase](supabase/README.md), which stores only watchlists and viewing progress.

Run the application on Mac and build it for Samsung TVs:

```sh
cd app
flutter run -d macos
flutter-tizen build tpk --device-profile tv --release
```

To contribute, see [CONTRIBUTING.md](CONTRIBUTING.md).

## Disclaimer

This is an unofficial client and is not affiliated with Samsung, Kinogo, or HDRezka. It does not host any video content or operate video servers. All content is loaded directly from third-party websites onto the TV. The respective website owners are responsible for their content.

Based on [nanomolydev/Vzor](https://github.com/nanomolydev/Vzor). Licensed under [GPL-3.0](LICENSE).

The installer uses code from Apps2Samsung, © Patrick Stel and contributors, licensed under GPL-3.0.

The [Sofia Sans](app/assets/fonts/SofiaSans-OFL.txt) font is licensed under the SIL Open Font License (OFL).