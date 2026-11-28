import Foundation

@main struct InstallationChecks {
    static func main() throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent("Lyrico installation check \(UUID().uuidString)")
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: root) }
        let installation = Installation(home: root, payload: URL(fileURLWithPath: CommandLine.arguments[1]))
        try installation.install()
        let app = root.appendingPathComponent("Applications/Lyrico.app")
        let hostDirectory = root.appendingPathComponent("Library/Application Support/Google/Chrome/NativeMessagingHosts")
        let host = try JSONSerialization.jsonObject(with: Data(contentsOf: hostDirectory.appendingPathComponent("org.lyrico.overlay.json"))) as! [String: Any]
        assert(host["path"] as? String == app.appendingPathComponent("Contents/MacOS/Lyrico").path)
        assert(host["allowed_origins"] as? [String] == ["chrome-extension://\(CommandLine.arguments[2])/"])
        assert(files.isExecutableFile(atPath: host["path"] as! String))
        try installation.install()
        let appMarker = app.appendingPathComponent("previous-version")
        let extensionMarker = installation.extensionDirectory.appendingPathComponent("previous-version")
        try Data("previous app".utf8).write(to: appMarker)
        try Data("previous extension".utf8).write(to: extensionMarker)
        try files.moveItem(at: hostDirectory, to: hostDirectory.appendingPathExtension("backup"))
        try Data("blocked".utf8).write(to: hostDirectory)
        do {
            try installation.install()
            fatalError("A blocked host registration should fail installation")
        } catch {
            let previousApp = try String(contentsOf: appMarker, encoding: .utf8)
            let previousExtension = try String(contentsOf: extensionMarker, encoding: .utf8)
            assert(previousApp == "previous app" && previousExtension == "previous extension")
        }
        print("Installer checks passed: fresh install, stable extension ID, update, rollback, paths containing spaces.")
    }
}
