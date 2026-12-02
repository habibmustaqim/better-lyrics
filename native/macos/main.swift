import AppKit

import WebKit
import SwiftUI

func diagnostic(_ message: String) {
    let data = Data(("\(Date()) \(message)\n").utf8)
    FileHandle.standardError.write(data)
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("lyrico-diagnostics.log")
    if !FileManager.default.fileExists(atPath: url.path) { FileManager.default.createFile(atPath: url.path, contents: nil) }
    if let file = try? FileHandle(forWritingTo: url) {
        defer { try? file.close() }
        _ = try? file.seekToEnd()
        try? file.write(contentsOf: data)
    }
}

final class BundleScheme: NSObject, WKURLSchemeHandler {
    let root = Bundle.main.resourceURL!.appendingPathComponent("web").standardizedFileURL
    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url else { return }
        let file = root.appendingPathComponent(url.path).standardizedFileURL
        guard url.host == "app", file.path.hasPrefix(root.path + "/") else {
            task.didFailWithError(NSError(domain: "Lyrico", code: 403)); return
        }
        do {
            let data = try Data(contentsOf: file)
            let mime = ["html": "text/html", "js": "application/javascript", "css": "text/css", "wasm": "application/wasm", "woff2": "font/woff2"][file.pathExtension] ?? "application/octet-stream"
            task.didReceive(URLResponse(url: url, mimeType: mime, expectedContentLength: data.count, textEncodingName: "utf-8"))
            task.didReceive(data)
            task.didFinish()
        } catch { task.didFailWithError(error) }
    }
    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}

final class OverlayPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

func constrainedLyricOrigin(_ origin: NSPoint, content: NSRect, visible: NSRect) -> NSPoint {
    func axis(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
        low <= high ? min(max(value, low), high) : (low + high) / 2
    }
    return NSPoint(x: axis(origin.x, visible.minX - content.minX, visible.maxX - content.maxX),
                   y: axis(origin.y, visible.minY - content.minY, visible.maxY - content.maxY))
}

func presetLyricOrigin(_ position: LyricPosition, content: NSRect, visible: NSRect) -> NSPoint {
    let area = visible.insetBy(dx: 24, dy: 24)
    let x = [area.minX - content.minX, area.midX - content.midX, area.maxX - content.maxX][position.column]
    let y = [area.maxY - content.maxY, area.midY - content.midY, area.minY - content.minY][position.row]
    return constrainedLyricOrigin(NSPoint(x: x.rounded(), y: y.rounded()), content: content, visible: visible)
}

final class DragSurface: NSView {
    var onStart: (() -> Void)?
    var onMove: ((NSPoint) -> Void)?
    var onEnd: (() -> Void)?
    private var start: NSPoint?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
    override func mouseDown(with event: NSEvent) {
        start = NSEvent.mouseLocation
        NSCursor.closedHand.set()
        onStart?()
    }
    override func mouseDragged(with event: NSEvent) {
        guard let start else { return }
        let mouse = NSEvent.mouseLocation
        onMove?(NSPoint(x: mouse.x - start.x, y: mouse.y - start.y))
    }
    override func mouseUp(with event: NSEvent) {
        start = nil
        NSCursor.openHand.set()
        onEnd?()
    }
    override func draw(_ dirtyRect: NSRect) {
        let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 10, yRadius: 10)
        NSColor.black.withAlphaComponent(0.08).setFill()
        outline.fill()
        NSColor.white.withAlphaComponent(0.25).setStroke()
        outline.lineWidth = 1
        outline.stroke()
    }
}

final class Overlay: NSObject, NSApplicationDelegate, WKScriptMessageHandler {
    private var panel: OverlayPanel!
    private var dragPanel: OverlayPanel!
    private var lyricBounds = NSRect(x: 250, y: 20, width: 400, height: 70)
    private var dragStart = NSPoint.zero
    private var dragging = false
    private var status: NSStatusItem!
    private var web: WKWebView!
    private let model = ControlModel()
    private let popover = NSPopover()
    private var hidden = false
    private var locked = true
    private var ready = false
    private var appearancePending = false
    private var appearanceInFlight = false
    private var frame: [String: Any]?
    private var lastReceived = Date.distantPast
    private var watchdog: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        diagnostic("Native host started")
        panel = OverlayPanel(contentRect: NSRect(x: 100, y: 100, width: 900, height: 280),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        let surface = NSView(frame: panel.contentView!.bounds)
        panel.contentView = surface
        let configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(BundleScheme(), forURLScheme: "lyrico")
        configuration.userContentController.add(self, name: "lyrico")
        web = WKWebView(frame: surface.bounds, configuration: configuration)
        web.autoresizingMask = [.width, .height]
        web.setValue(false, forKey: "drawsBackground")
        web.underPageBackgroundColor = .clear
        surface.addSubview(web)
        web.load(URLRequest(url: URL(string: "lyrico://app/index.html")!))
        if !panel.setFrameUsingName("LyricoOverlay") { resetPosition() }
        panel.setContentSize(NSSize(width: 900, height: 280))
        if NSScreen.screens.allSatisfy({ panel.frame.intersection($0.frame).isEmpty }) { clampPosition() }
        NotificationCenter.default.addObserver(self, selector: #selector(clampPosition), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        panel.setFrameAutosaveName("LyricoOverlay")
        dragPanel = OverlayPanel(contentRect: lyricBounds, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        dragPanel.isOpaque = false
        dragPanel.backgroundColor = .clear
        dragPanel.hasShadow = false
        dragPanel.level = .floating
        dragPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        dragPanel.hidesOnDeactivate = false
        let handle = DragSurface(frame: NSRect(origin: .zero, size: lyricBounds.size))
        dragPanel.contentView = handle
        handle.onStart = { [weak self] in
            guard let self else { return }
            self.model.position = nil
            self.dragging = true
            self.dragStart = self.panel.frame.origin
        }
        handle.onMove = { [weak self] delta in
            guard let self else { return }
            let proposed = NSPoint(x: self.dragStart.x + delta.x, y: self.dragStart.y + delta.y)
            let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? self.lyricScreen()
            guard let screen else { return }
            self.panel.setFrameOrigin(constrainedLyricOrigin(proposed, content: self.lyricBounds, visible: screen.visibleFrame))
            self.syncDragPanel()
        }
        handle.onEnd = { [weak self] in
            self?.dragging = false
            self?.clampPosition()
            self?.panel.saveFrame(usingName: "LyricoOverlay")
        }
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.image = NSImage(systemSymbolName: "music.note.list", accessibilityDescription: "Lyrico")
        status.button?.image?.isTemplate = true
        status.button?.toolTip = "Lyrico — lyrics & appearance"
        status.button?.target = self
        status.button?.action = #selector(togglePopover)
        let controller = NSHostingController(rootView: LyricoControls(model: model))
        controller.sizingOptions = [.preferredContentSize]
        popover.contentViewController = controller
        popover.behavior = .transient
        popover.animates = true
        model.onAppearance = { [weak self] in self?.applyAppearance() }
        model.onHidden = { [weak self] in self?.toggleHidden() }
        model.onLock = { [weak self] in self?.toggleLocked() }
        model.onPosition = { [weak self] position in
            guard let self else { return }
            self.model.position = position
            self.model.alignment = position.alignment
            self.applyAppearance()
            self.clampPosition()
            self.panel.saveFrame(usingName: "LyricoOverlay")
        }
        model.onTransport = { [weak self] command in self?.sendTransport(command) }
        model.onQuit = { NSApp.terminate(nil) }
        panel.orderFrontRegardless()
        watchdog = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self = self, Date().timeIntervalSince(self.lastReceived) > 8 else { return }
            self.model.connected = false
            self.model.playing = false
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
            guard length > 0, length <= 2_000_000, let body = readExactly(Int(length)) else { break }
            do {
                guard let received = try JSONSerialization.jsonObject(with: body) as? [String: Any] else { break }
                DispatchQueue.main.async { [weak self] in
                    self?.lastReceived = Date()
                    self?.model.update(received)
                    self?.frame = received
                    self?.render()
                }
            } catch {
                FileHandle.standardError.write(Data("Lyrico: invalid lyric frame: \(error)\n".utf8))
                break
            }
        }
        DispatchQueue.main.async { NSApp.terminate(nil) }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let info = message.body as? [String: Any] else { return }
        if info["ready"] as? Bool == true {
            ready = true
            web.callAsyncJavaScript("await window.lyricoProbeFonts(families)", arguments: ["families": model.fontCandidates], in: nil, in: .page) { result in
                if case .failure(let error) = result { diagnostic("Font probe: \(error)") }
            }
            applyAppearance()
            render()
            diagnostic("Renderer ready")
        }
        if let box = info["bounds"] as? [String: Double],
           let x = box["x"], let y = box["y"], let width = box["width"], let height = box["height"],
           [x, y, width, height].allSatisfy({ $0.isFinite }), width > 0, height > 0 {
            lyricBounds = NSRect(x: x - 8, y: panel.frame.height - y - height - 8, width: width + 16, height: height + 16).integral
            if !dragging { clampPosition() }
            syncDragPanel()
        }
        if let timing = info["timing"] as? String, ["richsync", "synced", "none"].contains(timing) {
            model.timing = timing
        }
        if let fonts = info["fonts"] as? [String] {
            model.acceptFonts(fonts)
            diagnostic("Verified \(model.families.count) fonts")
        }
        if let state = info["state"] as? String { diagnostic(state) }
        if let error = info["error"] as? String {
            diagnostic("Renderer: \(error)")
        }
    }
    private func render() {
        guard ready, let frame = frame else { return }
        web.callAsyncJavaScript("window.lyricoReceive(frame)", arguments: ["frame": frame], in: nil, in: .page) { result in
            if case .failure(let error) = result {
                FileHandle.standardError.write(Data("Lyrico bridge: \(error)\n".utf8))
            }
        }
    }
    @objc private func toggleHidden() {
        hidden.toggle()
        model.hidden = hidden
        if hidden { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
        syncDragPanel()
    }
    @objc private func toggleLocked() {
        locked.toggle()
        model.locked = locked
        syncDragPanel()
        status.button?.toolTip = locked ? "Lyrico — click-through" : "Lyrico — drag to move"
    }
    @objc private func togglePopover() {
        if popover.isShown { popover.performClose(nil); return }
        guard let button = status.button else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }
    private func applyAppearance() {
        appearancePending = true
        flushAppearance()
    }
    private func flushAppearance() {
        guard ready, appearancePending, !appearanceInFlight else { return }
        appearancePending = false
        appearanceInFlight = true
        var style = model.appearance.payload
        style["alignment"] = model.alignment
        web.callAsyncJavaScript("await window.lyricoStyle(style)", arguments: ["style": style], in: nil, in: .page) { [weak self] result in
            guard let self else { return }
            self.appearanceInFlight = false
            if case .failure(let error) = result {
                FileHandle.standardError.write(Data("Lyrico appearance: \(error)\n".utf8))
            }
            self.flushAppearance()
        }
    }
    private func sendTransport(_ command: String) {
        guard ["previous", "play-pause", "next"].contains(command),
              let data = try? JSONSerialization.data(withJSONObject: ["action": "transport", "command": command]) else { return }
        var size = UInt32(data.count).littleEndian
        var packet = withUnsafeBytes(of: &size) { Data($0) }
        packet.append(data)
        FileHandle.standardOutput.write(packet)
    }
    private func lyricScreen() -> NSScreen? {
        let centre = NSPoint(x: panel.frame.minX + lyricBounds.midX, y: panel.frame.minY + lyricBounds.midY)
        return NSScreen.screens.first { $0.frame.contains(centre) } ?? NSScreen.main
    }
    private func syncDragPanel() {
        guard let dragPanel else { return }
        guard !locked && !hidden else { dragPanel.orderOut(nil); return }
        dragPanel.setFrame(lyricBounds.offsetBy(dx: panel.frame.minX, dy: panel.frame.minY), display: true)
        dragPanel.order(.above, relativeTo: panel.windowNumber)
    }
    @objc private func clampPosition() {
        guard let screen = lyricScreen() else { return }
        let origin = model.position.map { presetLyricOrigin($0, content: lyricBounds, visible: screen.visibleFrame) }
            ?? constrainedLyricOrigin(panel.frame.origin, content: lyricBounds, visible: screen.visibleFrame)
        panel.setFrameOrigin(origin)
        syncDragPanel()
    }
    @objc private func resetPosition() {
        guard let screen = NSScreen.main else { return }
        let visible = screen.visibleFrame
        panel.setFrameOrigin(NSPoint(x: visible.midX - lyricBounds.midX, y: visible.minY + 60 - lyricBounds.minY))
        syncDragPanel()
    }
    @objc private func quit() { NSApp.terminate(nil) }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let overlay = Overlay()
app.delegate = overlay
app.run()
