# Midnight Raven

Midnight Raven is a small black-and-white Windows desktop companion. The raven stays perched at the screen edge, blinks, breathes, and slowly turns its head. Click it to open its compact companion panel.

## Desktop pet

- A compact, transparent, always-on-top window instead of a full-screen wallpaper.
- The raven stays perched and can be dragged by the mouse. Its custom-painted form includes layered plumage, folded wing feathers, a hooked beak, and a reflective eye. Its idle animation moves the head and eye while keeping the wings folded.
- Click the raven to open or close its service panel.
- The panel includes Quran surah selection, Arabic text, and Alafasy recitation playback.
- A voice companion panel supports Arabic speech input and spoken replies when Windows speech services are available.
- The first desktop commands are intentionally limited to opening Notepad, Calculator, File Explorer, YouTube, and Google. It does not execute arbitrary shell commands or modify/delete files.
- Open-ended AI conversation requires connecting an AI service; the current companion uses simple built-in replies and command matching.
- The app remains visible in the Windows taskbar while its small desktop window is open. Opening the companion panel pauses the raven's idle animation.

## Lightweight design

- No local large language model is bundled or loaded; advanced conversation can be connected to an online AI service later, keeping the Windows app small and suitable for low-spec PCs.
- Quran data is fetched only when the service panel is first opened, not at startup.
- Raven movement updates at a lower frequency, overlapping native movement updates are prevented, and wing/floating animations pause while the service panel is open.
- Voice recognition and speech synthesis are initialized only when the voice companion panel is opened. Microphone and speech services are not kept active in the background.
- The app does not run a background indexing service, local database server, or arbitrary command executor.

## Optional local AI chat

- When Ollama is running on the same PC with `qwen3.5:4b` installed, Nemo uses its local chat API for open-ended Egyptian Arabic conversation. Install Ollama separately, then run `ollama pull qwen3.5:4b` once.
- The app sends prompts to `127.0.0.1` only. Chat context stays in memory for the current Nemo session; it is not uploaded, persisted, or used to execute model-generated computer commands.
- The local model improves open-ended replies but is not equivalent to ChatGPT Pro. Its speed and answer quality depend on the PC. If Ollama is unavailable, Nemo keeps its built-in replies and desktop commands.

## Windows build

The `Cross-platform build` workflow builds Windows and Android artifacts when relevant files are pushed to `codex/android-companion`. The separate `Windows build` workflow runs on `main` and version tags.

1. Open the repository's **Actions** tab.
2. Select the latest successful **Cross-platform build** run for the companion branch.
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

- The pet stays above ordinary application windows. It does not roam or fly; drag it to choose another perch.
- Quran text and recitation are streamed from online services, so an internet connection is required.
- Speech recognition depends on Windows speech language availability and microphone privacy settings. Windows support in `speech_to_text` is still beta, so Arabic recognition needs real-device testing.
- Text-to-speech uses installed Windows voices; the Arabic voice may need to be installed in Windows settings.
- The raven does not start audio automatically; playback begins only when you press Play.

## Data sources

- Quran text and surah index: AlQuran Cloud API.
- Recitation: Islamic Network CDN.

