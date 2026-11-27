import AppKit

import WebKit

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
    private var lockItem: NSMenuItem!
    private var hidden = false
    private var locked = true
    private var fontSize: CGFloat = 32
    private var ready = false
    private var frame: [String: Any]?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let saved = UserDefaults.standard.double(forKey: "fontSize")
        if saved >= 16 && saved <= 64 { fontSize = saved }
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
        panel.setFrameAutosaveName("LyricoOverlay")
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        status.button?.title = "♫"
        status.button?.toolTip = "Lyrico"
        let menu = NSMenu()
        for (title, action) in [
            ("Hide / Show Lyrics", #selector(toggleHidden)),
            ("Unlock Position to Drag", #selector(toggleLocked)),
            ("Larger Text", #selector(larger)),
            ("Smaller Text", #selector(smaller)),
            ("Reset Position", #selector(resetPosition)),
            ("Quit Lyrico", #selector(quit))
        ] {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            if action == #selector(toggleLocked) { lockItem = item }
            item.target = self
            menu.addItem(item)
        }
        status.menu = menu
        panel.orderFrontRegardless()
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
            resizeText(0)
            render()
            FileHandle.standardError.write(Data("Lyrico renderer ready\n".utf8))
        }
        if let error = info["error"] as? String {
            FileHandle.standardError.write(Data("Lyrico renderer: \(error)\n".utf8))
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
        if hidden { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
    }
    @objc private func toggleLocked() {
        locked.toggle()
        panel.ignoresMouseEvents = locked
        lockItem.title = locked ? "Unlock Position to Drag" : "Lock Position (Click Through)"
        panel.backgroundColor = locked ? .clear : NSColor.black.withAlphaComponent(0.15)
        status.button?.toolTip = locked ? "Lyrico — click-through" : "Lyrico — drag to move"
    }
    @objc private func larger() { resizeText(2) }
    @objc private func smaller() { resizeText(-2) }
    private func resizeText(_ delta: CGFloat) {
        fontSize = min(64, max(16, fontSize + delta))
        UserDefaults.standard.set(Double(fontSize), forKey: "fontSize")
        if ready {
            web.callAsyncJavaScript("window.lyricoResize(size)", arguments: ["size": Double(fontSize)], in: nil, in: .page, completionHandler: nil)
        }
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
