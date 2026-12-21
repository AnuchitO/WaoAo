import Cocoa
import AVFoundation
import Speech

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let hotKey = HotKeyMonitor()
    private let hud = HUD()
    private var session: SpeechSession?
    private var pressedAt: Date?
    private var retryTimer: Timer?
    private var statusText = "Starting…"
    private var debugLine = "no dictation yet"
    private var launchedWithAccessibility = false
    private var permissionTimer: Timer?
    private var typedSoFar: [Unicode.Scalar] = []
    private var liveTyping: Bool { mode != .auto && TextInserter.isAllowed }

    /// Make the text already typed into the focused app match `text`
    /// by backspacing only the part that changed, then typing the rest.
    private func applyLive(_ text: String) {
        let target = Array(text.unicodeScalars)
        var common = 0
        while common < min(typedSoFar.count, target.count), typedSoFar[common] == target[common] { common += 1 }
        TextInserter.backspace(typedSoFar.count - common)
        var tail = String.UnicodeScalarView()
        tail.append(contentsOf: target[common...])
        if !tail.isEmpty { TextInserter.type(String(tail)) }
        typedSoFar = target
    }

    private let defaults = UserDefaults.standard

    private var mode: LanguageMode {
        get { LanguageMode(rawValue: defaults.string(forKey: "mode") ?? "") ?? .english }
        set { defaults.set(newValue.rawValue, forKey: "mode") }
    }

    private var enabledKeys: Set<TalkKey> {
        get {
            guard let raw = defaults.array(forKey: "keys2") as? [String] else { return [.fn, .rightOption] }
            return Set(raw.compactMap(TalkKey.init(rawValue:)))
        }
        set { defaults.set(newValue.map(\.rawValue), forKey: "keys2") }
    }

    private var customCodes: [Int64] {
        get { (defaults.array(forKey: "customKeys") as? [Int] ?? []).map(Int64.init) }
        set { defaults.set(newValue.map { Int($0) }, forKey: "customKeys") }
    }
    private var recordingKey = false

    // MARK: Launch

    func applicationDidFinishLaunching(_ notification: Notification) {
        hotKey.enabledKeys = enabledKeys
        hotKey.customCodes = Set(customCodes)
        hotKey.onPress = { [weak self] in self?.beginDictation() }
        hotKey.onRelease = { [weak self] in self?.endDictation() }

        launchedWithAccessibility = AXIsProcessTrusted()
        requestPermissions()
        AutoLearn.shared.refreshHarvest()
        startHotKeyWhenPossible()
        // macOS only applies a newly granted Accessibility permission to a fresh launch,
        // so restart ourselves as soon as it is switched on.
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            guard let self, !self.launchedWithAccessibility, AXIsProcessTrusted(), self.session == nil else { return }
            self.permissionTimer?.invalidate()
            self.relaunch()
        }
        updateUI()
    }

    private func requestPermissions() {
        SFSpeechRecognizer.requestAuthorization { _ in }
        AVCaptureDevice.requestAccess(for: .audio) { _ in }
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if !CGPreflightListenEventAccess() { _ = CGRequestListenEventAccess() }
    }

    /// The key listener only starts once "Input Monitoring" is granted, so keep retrying.
    private func startHotKeyWhenPossible() {
        if hotKey.start() {
            retryTimer?.invalidate()
            retryTimer = nil
            updateUI()
            return
        }
        retryTimer?.invalidate()
        retryTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.hotKey.start() {
                self.retryTimer?.invalidate()
                self.retryTimer = nil
                self.updateUI()
            }
        }
    }

    // MARK: Dictation

    private func beginDictation() {
        guard session == nil else { return }

        guard SFSpeechRecognizer.authorizationStatus() == .authorized,
              AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            NSSound.beep()
            hud.show("Allow Microphone + Speech in menu")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.hud.hide() }
            return
        }

        Vocabulary.shared.reload()   // pick up edits to your word lists
        let newSession = SpeechSession()
        do {
            try newSession.start(mode: mode)
        } catch {
            NSSound.beep()
            hud.show("Couldn't start listening")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.hud.hide() }
            return
        }

        typedSoFar = []
        newSession.onDebug = { [weak self] line in DispatchQueue.main.async { self?.debugLine = line } }
        newSession.onConfidence = { AutoLearn.shared.recordConfidence($0) }
        newSession.onLevel = { [weak self] level in self?.hud.setLevel(level) }
        if liveTyping {
            newSession.onPartial = { [weak self] text in self?.applyLive(text) }
        }

        session = newSession
        pressedAt = Date()
        if mode != .auto && !TextInserter.isAllowed {
            hud.show("⚠︎ Accessibility is off, so nothing will be typed")
        } else {
            hud.showListening()
        }
        NSSound(named: "Tink")?.play()
        updateUI(recording: true)
    }

    private func endDictation() {
        guard let current = session else { return }
        session = nil
        updateUI(recording: false)

        let held = Date().timeIntervalSince(pressedAt ?? Date())
        if held < 0.3 {          // an accidental tap, not a dictation
            current.cancel()
            hud.hide()
            return
        }

        if mode == .auto { hud.show("Transcribing…") } else { hud.hide() }
        // Safety net: never leave the pill on screen.
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            guard let self, self.session == nil else { return }
            self.hud.hide()
        }
        current.finish { [weak self] text in
            guard let self else { return }
            self.hud.hide()
            guard let text, !text.isEmpty else {
                self.hud.show("Heard nothing — open the menu for details")
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                    if self?.session == nil { self?.hud.hide() }
                }
                return
            }
            NSSound(named: "Pop")?.play()
            AutoLearn.shared.recordUsage(of: text)
            if TextInserter.isAllowed {
                if self.mode != .auto { self.applyLive(text) } else { TextInserter.type(text) }
                self.typedSoFar = []
            } else {
                TextInserter.copyToClipboard(text)
                self.hud.show("Copied — allow Accessibility to auto-type")
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in self?.hud.hide() }
            }
        }
    }

    // MARK: Menu bar

    private func updateUI(recording: Bool = false) {
        if let button = statusItem.button {
            let name = recording ? "mic.fill" : "mic"
            button.image = NSImage(systemSymbolName: name, accessibilityDescription: "WaoAo")
            button.contentTintColor = recording ? .systemRed : nil
        }
        statusText = hotKey.isRunning
            ? "Ready — hold your talk key and speak"
            : "Waiting for Input Monitoring permission…"
        let menu = buildMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    func menuWillOpen(_ menu: NSMenu) {
        // Refresh the status lines every time the menu is opened.
        let fresh = buildMenu()
        menu.removeAllItems()
        for item in fresh.items {
            fresh.removeItem(item)
            menu.addItem(item)
        }
    }

    // MARK: Menu-triggered dictation (works without any hotkey)

    @objc private func toggleFromMenu() {
        if session == nil {
            pressedAt = Date().addingTimeInterval(-1)   // menu use is never a "tap"
            beginDictation()
        } else {
            endDictation()
        }
    }

    @objc private func testFiveSeconds() {
        guard session == nil else { return }
        pressedAt = Date().addingTimeInterval(-1)
        beginDictation()
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            if self?.session != nil { self?.endDictation() }
        }
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()

        let header = NSMenuItem(title: statusText, action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        // The keys that are picked right now, shown plainly at the top.
        var picked = TalkKey.allCases.filter { enabledKeys.contains($0) }.map { KeyNames.name(for: $0.keyCode) }
        picked += customCodes.map { KeyNames.name(for: $0) }
        let pickedItem = NSMenuItem(
            title: picked.isEmpty ? "Talk key: none picked (see Talk keys)" : "Hold to talk:  " + picked.joined(separator: "  •  "),
            action: nil, keyEquivalent: "")
        pickedItem.isEnabled = false
        menu.addItem(pickedItem)

        // Only shout about Accessibility when something is wrong.
        if !TextInserter.isAllowed {
            let axItem = NSMenuItem(title: "⚠︎ Accessibility is off, click to fix", action: #selector(fixAccessibility), keyEquivalent: "")
            axItem.target = self
            menu.addItem(axItem)
        }

        // Technical details live in their own submenu so the main menu stays clean.
        let diagItem = NSMenuItem(title: "Diagnostics", action: nil, keyEquivalent: "")
        let diagMenu = NSMenu()
        for line in [
            "Key events seen: \(hotKey.eventCount) (last key code \(hotKey.lastKeyCode))",
            TextInserter.isAllowed ? "Accessibility: allowed ✓" : "Accessibility: NOT allowed",
            "Last run: \(debugLine)"
        ] {
            let item = NSMenuItem(title: line, action: nil, keyEquivalent: "")
            item.isEnabled = false
            diagMenu.addItem(item)
        }
        diagItem.submenu = diagMenu
        menu.addItem(diagItem)
        menu.addItem(.separator())

        let toggleTitle = session == nil ? "▶︎ Start dictating (click again to stop)" : "■ Stop and type"
        let toggle = NSMenuItem(title: toggleTitle, action: #selector(toggleFromMenu), keyEquivalent: "")
        toggle.target = self
        menu.addItem(toggle)

        let test = NSMenuItem(title: "Test: listen for 5 seconds", action: #selector(testFiveSeconds), keyEquivalent: "")
        test.target = self
        menu.addItem(test)
        menu.addItem(.separator())

        let languageHeader = NSMenuItem(title: "Language", action: nil, keyEquivalent: "")
        languageHeader.isEnabled = false
        menu.addItem(languageHeader)
        for option in LanguageMode.allCases {
            let item = NSMenuItem(title: option.title, action: #selector(selectLanguage(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = option.rawValue
            item.state = (option == mode) ? .on : .off
            item.indentationLevel = 1
            menu.addItem(item)
        }
        menu.addItem(.separator())

        let keysItem = NSMenuItem(title: "Change talk keys…", action: nil, keyEquivalent: "")
        let keysMenu = NSMenu()
        for key in TalkKey.allCases {
            let item = NSMenuItem(title: key.title, action: #selector(toggleKey(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = key.rawValue
            item.state = enabledKeys.contains(key) ? .on : .off
            keysMenu.addItem(item)
        }
        keysMenu.addItem(.separator())
        for code in customCodes {
            let item = NSMenuItem(title: "Hold " + KeyNames.name(for: code) + "  (click to remove)", action: #selector(removeCustomKey(_:)), keyEquivalent: "")
            item.target = self
            item.tag = Int(code)
            item.state = .on
            keysMenu.addItem(item)
        }
        let addItem = NSMenuItem(title: recordingKey ? "Press the key you want now…" : "Add my own key… (then press it)", action: #selector(recordCustomKey), keyEquivalent: "")
        addItem.target = self
        addItem.isEnabled = !recordingKey
        keysMenu.addItem(addItem)
        keysItem.submenu = keysMenu
        menu.addItem(keysItem)

        menu.addItem(.separator())

        let wordsHeader = NSMenuItem(title: "My words", action: nil, keyEquivalent: "")
        wordsHeader.isEnabled = false
        menu.addItem(wordsHeader)
        let editWords = NSMenuItem(title: "Edit my words…", action: #selector(openWords), keyEquivalent: "")
        editWords.target = self
        editWords.indentationLevel = 1
        menu.addItem(editWords)
        let editFixes = NSMenuItem(title: "Edit corrections (heard => meant)…", action: #selector(openCorrections), keyEquivalent: "")
        editFixes.target = self
        editFixes.indentationLevel = 1
        menu.addItem(editFixes)
        let serverItem = NSMenuItem(title: "Use Apple servers (more accurate, audio leaves this Mac)", action: #selector(toggleServer), keyEquivalent: "")
        serverItem.target = self
        serverItem.state = defaults.bool(forKey: "useServer") ? .on : .off
        serverItem.indentationLevel = 1
        menu.addItem(serverItem)
        let phoneticItem = NSMenuItem(title: "Auto-fix sound-alike words (kid hub → GitHub)", action: #selector(togglePhonetic), keyEquivalent: "")
        phoneticItem.target = self
        phoneticItem.state = Vocabulary.shared.phoneticEnabled ? .on : .off
        phoneticItem.indentationLevel = 1
        menu.addItem(phoneticItem)
        let learnItem = NSMenuItem(title: "Learn names from this Mac (apps, project folders)", action: #selector(toggleLearn), keyEquivalent: "")
        learnItem.target = self
        learnItem.state = AutoLearn.shared.learnFromMacEnabled ? .on : .off
        learnItem.indentationLevel = 1
        menu.addItem(learnItem)
        let struggleItem = NSMenuItem(title: "Words I'm unsure about (practice list)…", action: #selector(openStruggle), keyEquivalent: "")
        struggleItem.target = self
        struggleItem.indentationLevel = 1
        menu.addItem(struggleItem)
        let learned = NSMenuItem(title: AutoLearn.shared.summary, action: nil, keyEquivalent: "")
        learned.isEnabled = false
        learned.indentationLevel = 1
        menu.addItem(learned)
        menu.addItem(.separator())

        let permissionsItem = NSMenuItem(title: "Permissions", action: nil, keyEquivalent: "")
        let permissionsMenu = NSMenu()
        for (title, anchor) in [
            ("Microphone…", "Privacy_Microphone"),
            ("Speech Recognition…", "Privacy_SpeechRecognition"),
            ("Input Monitoring…", "Privacy_ListenEvent"),
            ("Accessibility…", "Privacy_Accessibility")
        ] {
            let item = NSMenuItem(title: title, action: #selector(openPrivacyPane(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = anchor
            permissionsMenu.addItem(item)
        }
        permissionsItem.submenu = permissionsMenu
        menu.addItem(permissionsItem)

        menu.addItem(.separator())
        let restart = NSMenuItem(title: "Restart WaoAo", action: #selector(relaunch), keyEquivalent: "")
        restart.target = self
        menu.addItem(restart)
        let quit = NSMenuItem(title: "Quit WaoAo", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
        return menu
    }

    @objc private func selectLanguage(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let option = LanguageMode(rawValue: raw) else { return }
        mode = option
        updateUI()
    }

    @objc private func recordCustomKey() {
        guard hotKey.isRunning else {
            hud.show("Allow Input Monitoring first, then try again")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in self?.hud.hide() }
            return
        }
        recordingKey = true
        hud.show("Press the key you want to hold for talking…")
        hotKey.recorder = { [weak self] code in
            guard let self else { return }
            self.recordingKey = false
            var codes = self.customCodes
            if !codes.contains(code) { codes.append(code) }
            self.customCodes = codes
            self.hotKey.customCodes = Set(codes)
            self.hud.show("Added: " + KeyNames.name(for: code))
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.hud.hide() }
            self.updateUI()
        }
        // give up after 10 seconds if nothing is pressed
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
            guard let self, self.recordingKey else { return }
            self.recordingKey = false
            self.hotKey.recorder = nil
            self.hud.hide()
        }
    }

    @objc private func removeCustomKey(_ sender: NSMenuItem) {
        let code = Int64(sender.tag)
        let codes = customCodes.filter { $0 != code }
        customCodes = codes
        hotKey.customCodes = Set(codes)
        updateUI()
    }

    @objc private func toggleKey(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let key = TalkKey(rawValue: raw) else { return }
        var keys = enabledKeys
        if keys.contains(key) { keys.remove(key) } else { keys.insert(key) }
        enabledKeys = keys
        hotKey.enabledKeys = keys
        updateUI()
    }

    @objc private func openWords() { NSWorkspace.shared.open(Vocabulary.shared.wordsURL) }
    @objc private func openCorrections() { NSWorkspace.shared.open(Vocabulary.shared.correctionsURL) }
    @objc private func openStruggle() {
        AutoLearn.shared.ensureStruggleReport()
        NSWorkspace.shared.open(AutoLearn.shared.struggleReportURL)
    }
    @objc private func togglePhonetic() {
        defaults.set(!Vocabulary.shared.phoneticEnabled, forKey: "phonetic")
        updateUI()
    }
    @objc private func toggleLearn() {
        defaults.set(!AutoLearn.shared.learnFromMacEnabled, forKey: "learnFromMac")
        AutoLearn.shared.refreshHarvest()
        updateUI()
    }
    @objc private func toggleServer() {
        defaults.set(!defaults.bool(forKey: "useServer"), forKey: "useServer")
        updateUI()
    }

    @objc private func relaunch() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        task.arguments = ["-n", Bundle.main.bundleURL.path]
        try? task.run()
        NSApp.terminate(nil)
    }

    @objc private func fixAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func openPrivacyPane(_ sender: NSMenuItem) {
        guard let anchor = sender.representedObject as? String,
              let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)") else { return }
        NSWorkspace.shared.open(url)
    }
}
