<p align="center">
  <img src="assets/icon-1024.png" alt="WaoAo icon" width="160">
</p>

<h1 align="center">WaoAo</h1>

<p align="center">
  Hold a key, speak, let go. Your words are typed wherever your cursor is.<br>
  A small hold-to-talk dictation app for the macOS menu bar.
</p>

## What it does

* **Hold to talk.** Hold a talk key and speak. Text types live into the focused app, and stops when you release the key.
* **Apple speech, on device.** Uses Apple's own speech recognition (on-device where macOS supports the language). No third-party packages.
* **Thai and English.** Pick Thai or English for live typing, or Thai + English to type after you let go.
* **Talk keys:** **Fn / Globe** and **Right Option** by default. Right Command, Right Control and F13 to F15 are optional, from the menu.
* **A live waveform** shows while the mic is open.

Needs macOS 13 or newer.

## Build and run

You need Xcode or the Command Line Tools (`xcode-select --install`).

```bash
cd ~/go/src/github.com/anuchito/WaoAo
chmod +x build_app.sh
./build_app.sh
open build/WaoAo.app
```

To install it, copy it to Applications and always open that copy:

```bash
cp -R build/WaoAo.app /Applications/
```

## First-run permissions

macOS asks for these. You can also open each one from the menu-bar icon > Permissions.

| Permission | Why |
| --- | --- |
| Microphone | to hear you |
| Speech Recognition | to turn speech into text |
| Input Monitoring | to notice the talk key being held |
| Accessibility | to type the text into other apps |

Without Accessibility the text is copied to the clipboard instead (paste with Cmd+V). The menu shows whether Accessibility is allowed. After you switch it on, the app restarts itself.

Rebuilds are signed with a fixed identity (an Apple Development certificate if you have one, otherwise an ad-hoc signature tied to the bundle id), so macOS should keep your permissions across builds. If a permission looks granted but doesn't work, remove WaoAo from that list, add it again, and relaunch.

## Stop the built-in Globe behaviour clashing

The app only listens. It cannot stop macOS reacting to the Globe key.

* System Settings > Keyboard > "Press 🌐 key to" > **Do Nothing**.
* System Settings > Keyboard > Dictation: turn Dictation off, or move its shortcut off "Press 🌐 Twice".

## External keyboards (for example Kinesis Advantage360 Pro)

An external keyboard usually can't send Fn/Globe, but **Right Option** works on any keyboard with no setup. If you would rather use a dedicated key, assign **F13** to it (on the Kinesis, in Clique: Basic Actions > Function > F13) and tick "Hold F13" under Talk keys in the menu.

## Try it without a hotkey

Open the menu and choose **Test: listen for 5 seconds**, or **Start dictating** and then **Stop and type**.

## Your words and corrections

Two plain text files in `~/Library/Application Support/WaoAo/` (open them from the menu under **My words**):

* `my-words.txt`: words and phrases you say often, one per line. They nudge the recogniser toward your vocabulary.
* `corrections.txt`: fixes for repeat mistakes, one per line, written as `what it heard => what you meant`, for example `kid hub => GitHub`. Matching ignores capitals and only matches whole words.

Edits are picked up the next time you talk. The menu also has **Use Apple servers**, which can be more accurate for English but sends your audio to Apple.

### Pick your own talk key

Menu > Talk keys > **Add my own key…**, then press the key you want (modifier keys, F-keys, any key). Hold it to talk. Click a custom key in the list to remove it. WaoAo only listens, it never blocks a key, so a normal key (like a letter) still types its character: pick a modifier or F-key for the cleanest result.

### It learns by itself

You don't have to maintain anything. WaoAo:

- reads app names and project folders on this Mac and uses them as recognition hints (stays on this Mac; menu toggle to turn off)
- counts the words you dictate and gives the ones you use most priority
- fixes sound-alike mistakes automatically, for example "kid hub" becomes "GitHub" (menu toggle to turn off)
- keeps a practice list of words it was unsure about: menu > "Words I'm unsure about"

Everything is stored in `~/Library/Application Support/WaoAo/`.

## Notes and limits

* One language per recogniser, so a sentence that mixes Thai and English is best-effort. In Thai + English mode the app keeps whichever transcript scores higher, and types it after you let go.
* If a language has no on-device model, Apple's servers are used for that language.
* Taps under 0.3 s are ignored, so an accidental key press does nothing.
* Press and hold is the only mode (no toggle).

## Icon

A voice waveform in light-to-dark green: seven chunky bars with soft depth for large sizes, and a simplified five-bar version for 16 and 32 px so it stays crisp in menus and lists.
Source: `assets/icon.svg` (large) and `assets/icon-small.svg` (small). `assets/make_icon.py` regenerates both.
