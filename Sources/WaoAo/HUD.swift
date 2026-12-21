import Cocoa

/// A row of rounded bars that bounce with the microphone level, like a voice waveform.
final class WaveformView: NSView {
    private let barCount = 13
    private var heights: [CGFloat]
    private var level: CGFloat = 0
    private var smoothed: CGFloat = 0
    private var timer: Timer?
    private var phase: CGFloat = 0

    override init(frame frameRect: NSRect) {
        heights = Array(repeating: 0, count: 13)
        super.init(frame: frameRect)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func setLevel(_ value: Float) {
        level = max(level, CGFloat(max(0, min(1, value))))
    }

    func startAnimating() {
        stopAnimating()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 40.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    func stopAnimating() {
        timer?.invalidate()
        timer = nil
        level = 0
        smoothed = 0
        heights = Array(repeating: 0, count: barCount)
    }

    private func tick() {
        // Voice rises quickly and fades gently.
        smoothed = max(level, smoothed * 0.86)
        level *= 0.55
        phase += 0.35

        let mid = CGFloat(barCount - 1) / 2
        for i in 0..<barCount {
            let distance = abs(CGFloat(i) - mid) / mid           // 0 at centre, 1 at edges
            let envelope = 1 - 0.65 * distance                    // taller in the middle
            let wobble = 0.5 + 0.5 * sin(phase - abs(CGFloat(i) - mid) * 0.9)   // ripples outward from the centre
            let target = max(smoothed, 0.14) * envelope * wobble                // never fully flat
            heights[i] += (target - heights[i]) * 0.55
        }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let barWidth: CGFloat = 4
        let gap: CGFloat = 4
        let total = CGFloat(barCount) * barWidth + CGFloat(barCount - 1) * gap
        let startX = (bounds.width - total) / 2
        let minHeight: CGFloat = 4
        let maxHeight = bounds.height - 14

        NSColor(white: 0.80, alpha: 1).setFill()
        for i in 0..<barCount {
            let h = minHeight + heights[i] * (maxHeight - minHeight)
            let rect = NSRect(
                x: startX + CGFloat(i) * (barWidth + gap),
                y: (bounds.height - h) / 2,
                width: barWidth,
                height: h
            )
            NSBezierPath(roundedRect: rect, xRadius: barWidth / 2, yRadius: barWidth / 2).fill()
        }
    }
}

/// Floating indicator at the bottom of the screen: a dark pill with a live waveform
/// while listening, or the same pill with a short message ("Transcribing…", warnings).
final class HUD {
    private let panel: NSPanel
    private let background = NSView()
    private let wave = WaveformView(frame: .zero)
    private let label = NSTextField(labelWithString: "")

    private let waveSize = NSSize(width: 150, height: 44)
    private let messageSize = NSSize(width: 360, height: 44)

    init() {
        panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: NSSize(width: 150, height: 44)),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        background.wantsLayer = true
        background.layer?.backgroundColor = NSColor(white: 0.22, alpha: 0.90).cgColor
        background.layer?.cornerRadius = 22
        background.layer?.masksToBounds = true

        label.font = .systemFont(ofSize: 14, weight: .medium)
        label.textColor = .white
        label.alignment = .center
        label.lineBreakMode = .byTruncatingHead

        background.addSubview(wave)
        background.addSubview(label)
        panel.contentView = background
    }

    /// Waveform while the mic is open.
    func showListening() {
        label.isHidden = true
        wave.isHidden = false
        layout(size: waveSize)
        wave.startAnimating()
        panel.orderFrontRegardless()
    }

    /// Feed the current microphone level (0...1).
    func setLevel(_ value: Float) {
        wave.setLevel(value)
    }

    /// A short text message in the same pill.
    func show(_ text: String) {
        wave.stopAnimating()
        wave.isHidden = true
        label.isHidden = false
        label.stringValue = text
        layout(size: messageSize)
        panel.orderFrontRegardless()
    }

    func hide() {
        wave.stopAnimating()
        panel.orderOut(nil)
    }

    private func layout(size: NSSize) {
        panel.setContentSize(size)
        background.frame = NSRect(origin: .zero, size: size)
        wave.frame = background.bounds
        label.frame = NSRect(x: 14, y: (size.height - 20) / 2, width: size.width - 28, height: 20)
        if let screen = NSScreen.main {
            let frame = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: frame.midX - size.width / 2, y: frame.minY + 60))
        }
    }
}
