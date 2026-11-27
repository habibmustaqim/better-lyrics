import AppKit

struct LyricFrame: Decodable {
    let current: String
    let next: String
}

final class DragSurface: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { bounds.contains(point) ? self : nil }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
}

final class Overlay: NSObject, NSApplicationDelegate {
    private var panel: NSPanel!
    private var status: NSStatusItem!
    private let current = NSTextField(wrappingLabelWithString: "")
    private let next = NSTextField(wrappingLabelWithString: "")
    private var locked = true
    private var hidden = false
    private var lastFrame = Date.distantPast
    private var fontSize: CGFloat = 30
    private var frame = LyricFrame(current: "", next: "")
    private var watchdog: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let saved = UserDefaults.standard.double(forKey: "fontSize")
        if saved >= 16 && saved <= 64 { fontSize = saved }
        panel = NSPanel(contentRect: NSRect(x: 100, y: 100, width: 780, height: 180),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.isMovableByWindowBackground = true
        let surface = DragSurface(frame: panel.contentView!.bounds)
        panel.contentView = surface
        for label in [current, next] {
            label.translatesAutoresizingMaskIntoConstraints = false
            label.alignment = .center
            label.maximumNumberOfLines = 2
            label.isSelectable = false
            label.drawsBackground = false
            surface.addSubview(label)
        }
        NSLayoutConstraint.activate([
            current.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: 20),
            current.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -20),
            current.centerYAnchor.constraint(equalTo: surface.centerYAnchor, constant: -25),
            next.leadingAnchor.constraint(equalTo: current.leadingAnchor),
            next.trailingAnchor.constraint(equalTo: current.trailingAnchor),
            next.topAnchor.constraint(equalTo: current.bottomAnchor, constant: 10)
        ])
        if !panel.setFrameUsingName("LyricoOverlay") { resetPosition() }
        panel.setFrameAutosaveName("LyricoOverlay")
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.title = "♫"
        status.button?.toolTip = "Lyrico"
        let menu = NSMenu()
        for (title, action) in [
            ("Hide / Show Lyrics", #selector(toggleHidden)),
            ("Unlock / Lock Position", #selector(toggleLocked)),
            ("Larger Text", #selector(larger)),
            ("Smaller Text", #selector(smaller)),
            ("Reset Position", #selector(resetPosition)),
            ("Quit Lyrico", #selector(quit))
        ] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
        status.menu = menu
        panel.orderFrontRegardless()
        watchdog = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self = self, Date().timeIntervalSince(self.lastFrame) > 8 else { return }
            self.frame = LyricFrame(current: "", next: "")
            self.render()
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in self?.readFrames() }
    }

    private func readExactly(_ count: Int) -> Data? {
        var data = Data()
        while data.count < count {
            let chunk = FileHandle.standardInput.readData(ofLength: count - data.count)
            if chunk.isEmpty { return nil }
            data.append(chunk)
        }
        return data
    }

    private func readFrames() {
        while let header = readExactly(4) {
            let length = header.enumerated().reduce(UInt32(0)) { $0 | UInt32($1.element) << ($1.offset * 8) }
            guard length > 0, length <= 65536, let body = readExactly(Int(length)) else { break }
            do {
                let received = try JSONDecoder().decode(LyricFrame.self, from: body)
                guard received.current.utf8.count <= 8000, received.next.utf8.count <= 8000 else { break }
                DispatchQueue.main.async { [weak self] in
                    self?.frame = received
                    self?.lastFrame = Date()
                    self?.render()
                }
            } catch {
                FileHandle.standardError.write(Data("Lyrico: invalid lyric frame: \(error)\n".utf8))
                break
            }
        }
        DispatchQueue.main.async { NSApp.terminate(nil) }
    }

    private func render() {
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.9)
        shadow.shadowBlurRadius = 4
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        for (label, text, size, alpha) in [
            (current, frame.current, fontSize, CGFloat(1)),
            (next, frame.next, fontSize * 0.7, CGFloat(0.65))
        ] {
            label.attributedStringValue = NSAttributedString(string: text, attributes: [
                .font: NSFont.systemFont(ofSize: size, weight: .semibold),
                .foregroundColor: NSColor.white.withAlphaComponent(alpha),
                .shadow: shadow, .paragraphStyle: paragraph
            ])
        }
    }
    @objc private func toggleHidden() {
        hidden.toggle()
        if hidden { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
    }
    @objc private func toggleLocked() {
        locked.toggle()
        panel.ignoresMouseEvents = locked
        panel.backgroundColor = locked ? .clear : NSColor.black.withAlphaComponent(0.15)
        status.button?.toolTip = locked ? "Lyrico — click-through" : "Lyrico — drag to move"
    }
    @objc private func larger() { resizeText(2) }
    @objc private func smaller() { resizeText(-2) }
    private func resizeText(_ delta: CGFloat) {
        fontSize = min(64, max(16, fontSize + delta))
        UserDefaults.standard.set(Double(fontSize), forKey: "fontSize")
        render()
    }
    @objc private func resetPosition() {
        guard let screen = NSScreen.main else { return }
        let visible = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: visible.midX - panel.frame.width / 2, y: visible.minY + 60))
    }
    @objc private func quit() { NSApp.terminate(nil) }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let overlay = Overlay()
app.delegate = overlay
app.run()
