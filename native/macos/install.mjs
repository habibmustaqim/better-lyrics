import { execFileSync } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const extensionId = process.argv[2];
if (process.platform !== 'darwin' || !/^[a-p]{32}$/.test(extensionId ?? '')) {
  console.error('Run on macOS: node native/macos/install.mjs <extension-id-from-chrome://extensions>');
  process.exit(1);
}
const source = dirname(fileURLToPath(import.meta.url));
const contents = join(homedir(), 'Applications', 'Lyrico.app', 'Contents');
const executable = join(contents, 'MacOS', 'Lyrico');
mkdirSync(dirname(executable), { recursive: true });
execFileSync('xcrun', ['swiftc', '-swift-version', '5', '-O', '-framework', 'AppKit', join(source, 'main.swift'), '-o', executable], { stdio: 'inherit' });
writeFileSync(join(contents, 'Info.plist'), `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Lyrico</string>
<key>CFBundleIdentifier</key><string>org.lyrico.overlay</string>
<key>CFBundleName</key><string>Lyrico</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSUIElement</key><true/>
</dict></plist>
`);
execFileSync('codesign', ['--force', '--sign', '-', dirname(contents)], { stdio: 'inherit' });
const hosts = join(homedir(), 'Library', 'Application Support', 'Google', 'Chrome', 'NativeMessagingHosts');
mkdirSync(hosts, { recursive: true });
writeFileSync(join(hosts, 'org.lyrico.overlay.json'), JSON.stringify({
  name: 'org.lyrico.overlay', description: 'Lyrico native desktop lyrics',
  path: executable, type: 'stdio', allowed_origins: [`chrome-extension://${extensionId}/`],
}, null, 2));
console.log('Installed Lyrico. Open YouTube Music, then press Option + Shift + L in Chrome.');
