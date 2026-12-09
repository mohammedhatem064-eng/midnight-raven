# Midnight Raven

A cinematic Flutter desktop companion featuring an animated black raven, moonlit castle scenery, mouse-responsive effects, and Quran listening with Arabic surah text.

## Current features

- Animated midnight landscape with a raven, moon, stars, and castle silhouettes.
- Native Windows desktop-host integration: the app attaches to the desktop wallpaper layer and spans the virtual desktop.
- Raven gaze follows mouse movement.
- Arabic Quran surah selector with Arabic surah names, on-screen Arabic text, and streaming recitation.
- A gentle moon/raven visual pulse while Quran recitation is playing (playback-state animation, not system-wide audio analysis).
- Ambient glow control and hide/show Quran panel.
- Automated Windows release build through GitHub Actions.

## Download a Windows build

1. Open the repository's **Actions** tab.
2. Select the latest successful **Windows build** run.
3. Under **Artifacts**, download `Midnight-Raven-Windows`.
4. Extract the ZIP file, then run `midnight_raven.exe`.

A versioned public release can also be published by creating and pushing a tag such as `v1.0.0`. The workflow attaches the Windows ZIP to that GitHub Release automatically.

## Build on Windows

Install Flutter stable and Visual Studio with the **Desktop development with C++** workload, then run:

```powershell
flutter create . --platforms=windows
flutter pub get
flutter run -d windows
```

For a release build:

```powershell
flutter build windows --release
```

## Current limitations

- The native desktop-host integration is experimental and should be tested on the target Windows setup; multi-monitor and Windows shell variations may behave differently.
- It does not yet react to all system audio or music playback.
- Quran text and recitation are fetched online; an internet connection is required.
- The app displays the selected surah text, but does not yet highlight each verse in precise synchronization with the recitation.

## Data sources

- Quran text: AlQuran Cloud API.
- Recitation stream: Islamic Network CDN.

Midnight Raven is an independent project. Quran content and recitation are presented for listening and reading; verify source availability and attribution requirements before redistributing bundled media.
