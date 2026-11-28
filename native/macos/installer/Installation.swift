import Foundation
import CryptoKit

struct InstallationFailure: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

struct Installation {
    let home: URL
    let payload: URL
    private let files = FileManager.default

    var extensionDirectory: URL { home.appendingPathComponent("Applications/LyricoSupport/chrome") }

    func install() throws {
        let chrome = payload.appendingPathComponent("chrome")
        let sourceApp = payload.appendingPathComponent("Lyrico.app")
        let manifest = try JSONSerialization.jsonObject(with: Data(contentsOf: chrome.appendingPathComponent("manifest.json"))) as? [String: Any]
        guard let key = manifest?["key"] as? String, let data = Data(base64Encoded: key), !data.isEmpty,
              let app = Bundle(url: sourceApp), app.bundleIdentifier == "org.lyrico.overlay" else {
            throw InstallationFailure(message: "The installer is incomplete. Download a fresh copy of Lyrico.")
        }
        let digest = SHA256.hash(data: data).prefix(16)
        let alphabet = Array("abcdefghijklmnop")
        let extensionID = digest.map { String(alphabet[Int($0 >> 4)]) + String(alphabet[Int($0 & 15)]) }.joined()
        let applications = home.appendingPathComponent("Applications")
        let destination = applications.appendingPathComponent("Lyrico.app")
        let registration = home.appendingPathComponent("Library/Application Support/Google/Chrome/NativeMessagingHosts/org.lyrico.overlay.json")
        if files.fileExists(atPath: destination.path), Bundle(url: destination)?.bundleIdentifier != "org.lyrico.overlay" {
            throw InstallationFailure(message: "An unrelated app already exists at \(destination.path). Move it before installing.")
        }
        if files.fileExists(atPath: extensionDirectory.path) {
            let existing = try JSONSerialization.jsonObject(with: Data(contentsOf: extensionDirectory.appendingPathComponent("manifest.json"))) as? [String: Any]
            guard existing?["key"] as? String == key else {
                throw InstallationFailure(message: "The Chrome folder belongs to another build. Move \(extensionDirectory.path) before installing.")
            }
        }
        try files.createDirectory(at: applications, withIntermediateDirectories: true)
        let staging = applications.appendingPathComponent(".lyrico-install-\(UUID().uuidString)")
        try files.createDirectory(at: staging, withIntermediateDirectories: false)
        var preserveStaging = false
        defer { if !preserveStaging { try? files.removeItem(at: staging) } }
        let stagedApp = staging.appendingPathComponent("Lyrico.app")
        let stagedChrome = staging.appendingPathComponent("chrome")
        try files.copyItem(at: sourceApp, to: stagedApp)
        try files.copyItem(at: chrome, to: stagedChrome)
        let host: [String: Any] = ["name": "org.lyrico.overlay", "description": "Lyrico desktop lyrics", "type": "stdio",
                                  "path": destination.appendingPathComponent("Contents/MacOS/Lyrico").path,
                                  "allowed_origins": ["chrome-extension://\(extensionID)/"]]
        let stagedRegistration = staging.appendingPathComponent("host.json")
        try JSONSerialization.data(withJSONObject: host, options: [.prettyPrinted, .sortedKeys]).write(to: stagedRegistration)
        let replacements = [(stagedApp, destination), (stagedChrome, extensionDirectory), (stagedRegistration, registration)]
        var installed: [URL] = []
        var backups: [(URL, URL)] = []
        do {
            for (index, replacement) in replacements.enumerated() {
                let (source, target) = replacement
                try files.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                if files.fileExists(atPath: target.path) {
                    let backup = staging.appendingPathComponent("backup-\(index)")
                    try files.moveItem(at: target, to: backup)
                    backups.append((backup, target))
                }
                try files.moveItem(at: source, to: target)
                installed.append(target)
            }
        } catch {
            for target in installed.reversed() { try? files.removeItem(at: target) }
            var failedRestore = false
            for (backup, target) in backups.reversed() {
                do { try files.moveItem(at: backup, to: target) }
                catch { failedRestore = true }
            }
            if failedRestore {
                preserveStaging = true
                throw InstallationFailure(message: "Installation failed. Previous files are saved at \(staging.path).")
            }
            throw error
        }
    }
}
