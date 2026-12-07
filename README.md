# Midnight Raven

A cinematic Flutter desktop companion featuring an animated black raven, moonlit castle scenery, mouse-responsive eye movement, and Quran listening with Arabic surah text.

## Features
- Animated midnight landscape and raven artwork drawn in Flutter.
- Raven gaze follows mouse movement.
- Quran surah selector, Arabic text panel, and streaming recitation.
- Adjustable ambient glow and hide/show Quran panel.
- Windows build automated with GitHub Actions.

## Build on Windows
Install Flutter stable and Visual Studio with the Desktop development with C++ workload, then run:

```powershell
flutter create . --platforms=windows
flutter pub get
flutter run -d windows
```

For a release build: `flutter build windows --release`.

GitHub Actions builds the Windows release and uploads the app folder as an artifact.

## Notes
- Quran text is loaded from AlQuran Cloud and recitation audio is streamed from Islamic Network. Internet access is required.
- The current release is a desktop application window, not yet embedded behind Windows desktop icons as a native live wallpaper.
- Full system-audio visualizer integration is not included in this first build.
