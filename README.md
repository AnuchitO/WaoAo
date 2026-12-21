# WaoAo

A tiny macOS menu-bar app: hold a key, speak, let go, and the text is typed into whatever app
you are using. Speech recognition is Apple's own (on-device when macOS supports the language).

* Talk keys: **Fn / Globe** on the MacBook, and **F13** (optional F14 / F15) for the Kinesis.
* Languages: Thai, English, or Thai + English (both run, the more confident result wins).
* No third-party packages. Needs macOS 13 or newer.

## Build and run

You need Xcode or the Command Line Tools (`xcode-select --install`).

```bash
cd ~/go/src/github.com/anuchito/WaoAo
chmod +x build_app.sh
./build_app.sh
open build/WaoAo.app
```

Optional: `cp -R build/WaoAo.app /Applications/` and run it from there.

## First-run permissions

macOS will ask for these. Each can also be opened from the app's menu-bar icon > Permissions.

| Permission | Why |
| --- | --- |
| Microphone | to hear you |
| Speech Recognition | to turn speech into text |
| Input Monitoring | to notice the talk key being held |
| Accessibility | to type the text into other apps |

Without Accessibility the text is copied to the clipboard instead (paste with Cmd+V).
After granting Input Monitoring, the app starts listening within a couple of seconds.

The app is signed ad-hoc, so macOS may ask again after you rebuild. If a permission looks
granted but doesn't work, remove "WaoAo" from that list, add it again, and relaunch.

## Stop the built-in Globe behaviour clashing

The app only listens; it cannot stop macOS reacting to the Globe key.

* System Settings > Keyboard > "Press 🌐 key to" > **Do Nothing**.
* System Settings > Keyboard > Dictation: turn Dictation off, or change its shortcut so
  "Press 🌐 Twice" is no longer used.

## Kinesis Advantage360 Pro

The Kinesis can't send the Globe/Fn key, so give it an ordinary key instead:

1. Unlock the keyboard in Clique (hold Mod and tap the key where Escape normally sits).
2. Select a key, then Basic Actions > Function > **F13**, Apply, then Save.
3. Hold that key and talk. F13 is enabled in the app by default.

## Notes and limits

* One language per recogniser: a single sentence mixing Thai and English is best-effort.
  In auto mode the app keeps whichever language's transcript scores higher.
* If a language has no on-device model, Apple's servers are used for that language.
* Taps under 0.3 s are ignored, so an accidental Fn press does nothing.
* Press and hold is the only mode (no toggle).

## Icon

A glowing LED equalizer: nine columns of pixels that read as a sound waveform, whose silhouette is a stepped mudmee (Isan ikat) diamond.
The colours run from gold at the centre to red at the edge on deep indigo, the colours of Isan cloth.
Source: `assets/icon.svg`. Regenerate it with `python3 assets/make_icon.py` (the PNG needs `rsvg-convert`, the `.icns` needs Pillow).
