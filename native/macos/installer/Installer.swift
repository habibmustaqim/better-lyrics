import AppKit
import SwiftUI

final class SetupModel: ObservableObject {
    @Published var installed = false
    @Published var busy = false
    @Published var error: String?
    let installation = Installation(home: FileManager.default.homeDirectoryForCurrentUser,
                                    payload: Bundle.main.resourceURL!.appendingPathComponent("Payload"))

    func install() {
        guard NSRunningApplication.runningApplications(withBundleIdentifier: "org.lyrico.overlay").isEmpty else {
            error = "Quit Lyrico from its music-note menu bar panel, then try again."
            return
        }
        error = nil
        busy = true
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try self.installation.install()
                DispatchQueue.main.async { self.installed = true; self.busy = false }
            } catch {
                DispatchQueue.main.async { self.error = error.localizedDescription; self.busy = false }
            }
        }
    }

    func openChrome(_ address: String) {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome"), let url = URL(string: address) else {
            error = "Install Google Chrome, then open \(address)."
            return
        }
        NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            if let error { DispatchQueue.main.async { self.error = error.localizedDescription } }
        }
    }

    func copyPath() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(installation.extensionDirectory.path, forType: .string)
    }
}

struct SetupView: View {
    @StateObject private var model = SetupModel()
    private let accent = Color(red: 1, green: 0.48, blue: 0.40)

    private func step(_ number: Int, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text("\(number)").font(.system(size: 13, weight: .semibold)).foregroundStyle(accent)
                .frame(width: 28, height: 28).background(accent.opacity(0.13), in: Circle())
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(text).font(.system(size: 12)).foregroundStyle(.white.opacity(0.65)).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 14) {
                Image(systemName: "music.note.list").font(.system(size: 30)).foregroundStyle(accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Lyrico").font(.system(size: 30, weight: .bold))
                    Text(model.installed ? "Installed. Let's connect Chrome." : "Your music, a little closer.")
                        .font(.system(size: 13)).foregroundStyle(.white.opacity(0.65))
                }
            }
            if model.installed {
                step(1, "Load the Chrome extension", "Open Extensions, enable Developer mode and disable older Lyrico or Better Lyrics extensions. Click Load unpacked.")
                HStack {
                    Button("Open Extensions") { model.openChrome("chrome://extensions") }
                    Button("Copy folder path") { model.copyPath() }
                    Button("Show folder") { NSWorkspace.shared.open(model.installation.extensionDirectory) }
                }.controlSize(.large)
                Text("In the folder picker, press ⌘⇧G, paste the copied path, then choose Open.")
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                step(2, "Set your shortcut", "Assign Option + Shift + Y to Lyrico → Toggle Lyrico desktop lyrics.")
                Button("Open Shortcuts") { model.openChrome("chrome://extensions/shortcuts") }.controlSize(.large)
                step(3, "Play a song", "Open or refresh YouTube Music, play a song with synced lyrics, then press your shortcut while Chrome is focused.")
                Button("Open YouTube Music") { model.openChrome("https://music.youtube.com") }.controlSize(.large)
            } else {
                Text("Transparent desktop lyrics for YouTube Music, with word animations and a native menu bar player.")
                    .font(.system(size: 15)).fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 18) {
                    step(1, "Install for your account", "Adds Lyrico to your Applications folder and prepares its Chrome extension. No Node.js, Xcode or administrator password needed.")
                    step(2, "Connect Chrome once", "After installing, you'll load the included extension in Chrome and assign a shortcut.")
                    step(3, "Make it yours", "Choose your font, glow and shadow. Drag the lyrics wherever you like.")
                }
                Text("Beta build · macOS 13 or later · Google Chrome")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
            }
            if let error = model.error {
                Text(error).font(.system(size: 12)).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            Divider().overlay(.white.opacity(0.1))
            HStack {
                Text(model.installed ? "You can eject the disk image after setup." : "Existing appearance settings are kept.")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
                Spacer()
                if model.busy { ProgressView().controlSize(.small) }
                Button(model.installed ? "Done" : "Install Lyrico") {
                    if model.installed { NSApp.terminate(nil) } else { model.install() }
                }.buttonStyle(.borderedProminent).tint(accent).controlSize(.large).disabled(model.busy)
            }
        }.padding(30).frame(width: 560)
            .background(LinearGradient(colors: [Color(red: 0.23, green: 0.105, blue: 0.13), Color(red: 0.075, green: 0.075, blue: 0.09)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .preferredColorScheme(.dark)
    }
}

@main struct LyricoSetup: App {
    var body: some Scene {
        Window("Install Lyrico", id: "setup") { SetupView() }
            .windowResizability(.contentSize)
    }
}
