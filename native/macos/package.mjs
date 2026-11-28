import { execFileSync } from 'node:child_process';
import { cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

if (process.platform !== 'darwin') throw new Error('Build the macOS installer on a Mac with Xcode Command Line Tools.');
const source = dirname(fileURLToPath(import.meta.url));
const root = resolve(source, '../..');
const chrome = join(root, 'dist/chrome');
if (!existsSync(join(chrome, 'manifest.json'))) throw new Error('Run npm ci and npm run build first.');
const version = JSON.parse(readFileSync(join(root, 'package.json'), 'utf8')).version;
if (!/^\d+\.\d+\.\d+\.\d+$/.test(version)) throw new Error('Expected the repository four-part version.');
const key = readFileSync(join(source, 'installer/extension-public-key.txt'), 'utf8').trim();
const digest = createHash('sha256').update(Buffer.from(key, 'base64')).digest('hex').slice(0, 32);
const extensionId = [...digest].map(char => 'abcdefghijklmnop'[Number.parseInt(char, 16)]).join('');
const work = mkdtempSync(join(tmpdir(), 'lyrico-package-'));
const output = join(root, 'dist/macos');
mkdirSync(output, { recursive: true });
const run = (command, args) => execFileSync(command, args, { stdio: 'inherit' });
function bundle(path, executable, identifier, accessory) {
  mkdirSync(join(path, 'Contents/MacOS'), { recursive: true });
  mkdirSync(join(path, 'Contents/Resources'), { recursive: true });
  writeFileSync(join(path, 'Contents/Info.plist'), `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>${executable}</string>
<key>CFBundleIdentifier</key><string>${identifier}</string>
<key>CFBundleName</key><string>${accessory ? 'Lyrico' : 'Install Lyrico'}</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>${version.split('.').at(-1)}</string>
<key>CFBundleShortVersionString</key><string>${version.split('.').slice(0, 3).join('.')}</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><${accessory ? 'true' : 'false'}/>
<key>LSMultipleInstancesProhibited</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
`);
}
function compile(files, path, name, library = false) {
  const slices = [];
  for (const arch of ['arm64', 'x86_64']) {
    const slice = join(work, `${name}-${arch}`);
    run('xcrun', ['swiftc', '-swift-version', '5', '-O', '-target', `${arch}-apple-macosx13.0`,
      ...(library ? ['-parse-as-library'] : []), '-framework', 'AppKit', '-framework', 'WebKit',
      '-framework', 'SwiftUI', '-framework', 'CoreText', ...files, '-o', slice]);
    slices.push(slice);
  }
  run('xcrun', ['lipo', '-create', ...slices, '-output', join(path, 'Contents/MacOS', name)]);
}
try {
  await import('./prepare.mjs');
  const imageRoot = join(work, 'image');
  const setup = join(imageRoot, 'Install Lyrico.app');
  bundle(setup, 'LyricoSetup', 'org.lyrico.installer', false);
  const payload = join(setup, 'Contents/Resources/Payload');
  const app = join(payload, 'Lyrico.app');
  bundle(app, 'Lyrico', 'org.lyrico.overlay', true);
  compile([join(source, 'Controls.swift'), join(source, 'main.swift')], app, 'Lyrico');
  cpSync(join(source, 'web'), join(app, 'Contents/Resources/web'), { recursive: true });
  cpSync(join(root, 'LICENSE'), join(app, 'Contents/Resources/LICENSE'));
  run('codesign', ['--force', '--sign', '-', app]);
  cpSync(chrome, join(payload, 'chrome'), { recursive: true });
  const manifestPath = join(payload, 'chrome/manifest.json');
  const manifest = JSON.parse(readFileSync(manifestPath, 'utf8'));
  manifest.key = key;
  manifest.homepage_url = 'https://github.com/habibmustaqim/better-lyrics/tree/feat/macos-overlay';
  writeFileSync(manifestPath, `${JSON.stringify(manifest, null, 2)}\n`);
  compile([join(source, 'installer/Installation.swift'), join(source, 'installer/Installer.swift')], setup, 'LyricoSetup', true);
  run('codesign', ['--force', '--sign', '-', setup]);
  run('codesign', ['--verify', '--deep', '--strict', setup]);
  cpSync(join(root, 'LICENSE'), join(imageRoot, 'LICENSE.txt'));
  cpSync(join(source, 'installer/START-HERE.txt'), join(imageRoot, 'START HERE.txt'));
  const check = join(work, 'check-installation');
  run('xcrun', ['swiftc', '-swift-version', '5', '-Onone', '-parse-as-library', join(source, 'installer/Installation.swift'), join(source, 'installer/InstallationChecks.swift'), '-o', check]);
  run(check, [payload, extensionId]);
  const dmg = join(output, `Lyrico-${version}-beta-universal.dmg`);
  run('hdiutil', ['create', '-volname', 'Lyrico Setup', '-srcfolder', imageRoot, '-format', 'UDZO', '-ov', dmg]);
  const checksum = createHash('sha256').update(readFileSync(dmg)).digest('hex');
  writeFileSync(`${dmg}.sha256`, `${checksum}  ${dmg.split('/').at(-1)}\n`);
  writeFileSync(join(output, 'build-info.json'), `${JSON.stringify({ version, extensionId, minimumMacOS: '13.0', architectures: ['arm64', 'x86_64'], signing: 'ad-hoc', notarized: false }, null, 2)}\n`);
  console.log(`Built ${dmg}\nPackaged extension ID: ${extensionId}\nThis beta is locally signed, not notarized.`);
} finally {
  rmSync(work, { recursive: true, force: true });
}
