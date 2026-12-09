# Midnight Raven

Midnight Raven is a Windows desktop pet: a small animated black raven that wanders over open application windows. Click it to open its compact companion panel.

## Desktop pet

- A compact, transparent, always-on-top window instead of a full-screen wallpaper.
- The raven wanders around the primary display and can be dragged by the mouse.
- Click the raven to open or close its service panel.
- The panel includes Quran surah selection, Arabic text, and Alafasy recitation playback.
- Movement can be paused from the panel.

## Windows build

The GitHub Actions workflow builds a Windows release ZIP automatically when relevant files are pushed to `main`.

1. Open the repository's **Actions** tab.
2. Select the latest successful **Windows build** run.
3. Download the `Midnight-Raven-Windows` artifact and extract it.
4. Run `midnight_raven.exe`.

## Build locally

Install Flutter stable and Visual Studio with the **Desktop development with C++** workload, then run:

```powershell
flutter create . --platforms=windows
flutter pub get
flutter run -d windows
```

## Notes

- The pet stays above ordinary application windows. The current movement bounds use the primary display; multi-monitor roaming is a future improvement.
- Quran text and recitation are streamed from online services, so an internet connection is required.
- The raven does not start audio automatically; playback begins only when you press Play.

## Data sources

- Quran text and surah index: AlQuran Cloud API.
- Recitation: Islamic Network CDN.
