# Midnight Raven

Midnight Raven is a Windows desktop pet: a small animated black raven that wanders over open application windows. Click it to open its compact companion panel.

## Desktop pet

- A compact, transparent, always-on-top window instead of a full-screen wallpaper.
- The raven wanders around the primary display and can be dragged by the mouse. Its custom-painted form includes layered plumage, separated wing feathers, a hooked beak, and a reflective eye.
- Click the raven to open or close its service panel.
- The panel includes Quran surah selection, Arabic text, and Alafasy recitation playback.
- A voice companion panel supports Arabic speech input and spoken replies when Windows speech services are available.
- The first desktop commands are intentionally limited to opening Notepad, Calculator, File Explorer, YouTube, and Google. It does not execute arbitrary shell commands or modify/delete files.
- Open-ended AI conversation requires connecting an AI service; the current companion uses simple built-in replies and command matching.
- Movement can be paused from the panel.

## Lightweight design

- No local large language model is bundled or loaded; advanced conversation can be connected to an online AI service later, keeping the Windows app small and suitable for low-spec PCs.
- Quran data is fetched only when the service panel is first opened, not at startup.
- Raven movement updates at a lower frequency, overlapping native movement updates are prevented, and wing/floating animations pause while the service panel is open.
- Voice recognition and speech synthesis are initialized only when the voice companion panel is opened. Microphone and speech services are not kept active in the background.
- The app does not run a background indexing service, local database server, or arbitrary command executor.

## Windows build

The GitHub Actions workflow builds a Windows release ZIP automatically when relevant files are pushed to `main`.

1. Open the repository's **Actions** tab.
2. Select the latest successful **Windows build** run.
3. Download the `Midnight-Raven-Windows` artifact and extract it.
4. Run `midnight_raven.exe`.

## Android build

The Android companion is a regular small-screen app. It does not place a floating bird over other apps or request notification access. Message synchronization is not enabled until a private phone-to-PC connection is configured.

The `Cross-platform build` workflow creates Windows and Android artifacts on the `codex/android-companion` branch. Download `Midnight-Raven-Android` to install on a phone or `Midnight-Raven-Windows` to run the desktop app.

## Build locally

Install Flutter stable and Visual Studio with the **Desktop development with C++** workload, then run:

```powershell
flutter create . --platforms=windows
flutter pub get
flutter run -d windows
```

## Notes

- There is no global keyboard shortcut or background hotkey registration; click the raven to open its panel.

- The pet stays above ordinary application windows. The current movement bounds use the primary display; multi-monitor roaming is a future improvement.
- Quran text and recitation are streamed from online services, so an internet connection is required.
- Speech recognition depends on Windows speech language availability and microphone privacy settings. Windows support in `speech_to_text` is still beta, so Arabic recognition needs real-device testing.
- Text-to-speech uses installed Windows voices; the Arabic voice may need to be installed in Windows settings.
- The raven does not start audio automatically; playback begins only when you press Play.

## Data sources

- Quran text and surah index: AlQuran Cloud API.
- Recitation: Islamic Network CDN.
