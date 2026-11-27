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

final class DragSurface: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { bounds.contains(point) ? self : nil }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
}

final class Overlay: NSObject, NSApplicationDelegate, WKScriptMessageHandler {
    private var panel: NSPanel!
    private var status: NSStatusItem!
    private var web: WKWebView!
    private let model = ControlModel()
    private let popover = NSPopover()
    private var hidden = false
    private var locked = true
    private var ready = false
    private var frame: [String: Any]?
    private var lastReceived = Date.distantPast
    private var watchdog: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        diagnostic("Native host started")
        panel = NSPanel(contentRect: NSRect(x: 100, y: 100, width: 900, height: 280),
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
        clampPosition()
        NotificationCenter.default.addObserver(self, selector: #selector(clampPosition), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        panel.setFrameAutosaveName("LyricoOverlay")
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
        model.onResetPosition = { [weak self] in self?.resetPosition() }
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
    }
    @objc private func toggleLocked() {
        locked.toggle()
        panel.ignoresMouseEvents = locked
        model.locked = locked
        panel.backgroundColor = locked ? .clear : NSColor.black.withAlphaComponent(0.15)
        status.button?.toolTip = locked ? "Lyrico — click-through" : "Lyrico — drag to move"
    }
    @objc private func togglePopover() {
        if popover.isShown { popover.performClose(nil); return }
        guard let button = status.button else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }
    private func applyAppearance() {
        guard ready else { return }
        web.callAsyncJavaScript("window.lyricoStyle(style)", arguments: ["style": model.appearance.payload], in: nil, in: .page) { result in
            if case .failure(let error) = result {
                FileHandle.standardError.write(Data("Lyrico appearance: \(error)\n".utf8))
            }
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
    @objc private func clampPosition() {
        guard let screen = panel.screen ?? NSScreen.main else { return }
        let visible = screen.visibleFrame
        var frame = panel.frame
        frame.size.width = min(frame.width, visible.width)
        frame.size.height = min(frame.height, visible.height)
        frame.origin.x = min(max(frame.minX, visible.minX), visible.maxX - frame.width)
        frame.origin.y = min(max(frame.minY, visible.minY), visible.maxY - frame.height)
        panel.setFrame(frame, display: true)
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
