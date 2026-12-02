import AppKit
import SwiftUI
import CoreText

enum LyricPosition: Int, CaseIterable {
    case topLeft, topCenter, topRight, middleLeft, middleCenter, middleRight, bottomLeft, bottomCenter, bottomRight
    var column: Int { rawValue % 3 }
    var row: Int { rawValue / 3 }
    var alignment: String { ["left", "center", "right"][column] }
    var label: String { ["Top", "Middle", "Bottom"][row] + " " + ["left", "center", "right"][column] }
}

enum LyricEffect: String, Codable {
    case none, outline, glow, shadow
}

struct Appearance: Codable, Equatable {
    var family = "Satoshi"
    var size = 32.0
    var weight = 700
    var color = "#FFFFFF"
    var opacity = 1.0
    var spacing = 0.0
    var karaoke = true
    var upcomingOpacity = 0.35
    var effect = LyricEffect.glow
    var outline: Bool {
        get { effect == .outline }
        set { if newValue { effect = .outline } else if outline { effect = .none } }
    }
    var outlineColor = "#000000"
    var outlineOpacity = 1.0
    var outlineWidth = 2.0
    var shadow: Bool {
        get { effect == .shadow }
        set { if newValue { effect = .shadow } else if shadow { effect = .none } }
    }
    var animated = true
    var glow: Bool {
        get { effect == .glow }
        set { if newValue { effect = .glow } else if glow { effect = .none } }
    }
    var glowColor = "#FFFFFF"
    var glowOpacity = 0.35
    var glowRadius = 12.8
    var glowDuration = 1.0
    var shadowColor = "#000000"
    var shadowOpacity = 0.8
    var shadowBlur = 5.0
    var shadowX = 0.0
    var shadowY = 2.0

    var payload: [String: Any] {
        ["family": family, "size": size, "weight": weight, "color": color,
         "opacity": opacity, "spacing": spacing, "effect": effect.rawValue, "animated": animated,
         "glowColor": glowColor, "glowOpacity": glowOpacity, "glowRadius": glowRadius,
         "glowDuration": glowDuration, "shadowColor": shadowColor, "shadowOpacity": shadowOpacity,
         "shadowBlur": shadowBlur, "shadowX": shadowX, "shadowY": shadowY,
         "karaoke": karaoke, "upcomingOpacity": upcomingOpacity,
         "outlineColor": outlineColor, "outlineOpacity": outlineOpacity, "outlineWidth": outlineWidth]
    }
    var swiftColor: Color { Self.parseColor(color) }
    static func parseColor(_ hex: String) -> Color {
        let value = UInt32(hex.dropFirst(), radix: 16) ?? 0xFFFFFF
        return Color(red: Double((value >> 16) & 255) / 255, green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255)
    }
}

final class ControlModel: ObservableObject {
    @Published var appearance: Appearance {
        didSet {
            if let data = try? JSONEncoder().encode(appearance) { UserDefaults.standard.set(data, forKey: "overlayAppearance") }
            onAppearance?()
        }
    }
    @Published var title = "YouTube Music"
    @Published var artist = "Waiting for a song…"
    @Published var playing = false
    @Published var elapsed = 0.0
    @Published var duration = 0.0
    @Published var connected = false
    @Published var timing = "none"
    @Published var hidden = false
    @Published var locked = true
    @Published var position: LyricPosition? = (UserDefaults.standard.object(forKey: "lyricPosition") as? Int).flatMap { LyricPosition(rawValue: $0) } {
        didSet {
            if let position { UserDefaults.standard.set(position.rawValue, forKey: "lyricPosition") }
            else { UserDefaults.standard.removeObject(forKey: "lyricPosition") }
        }
    }
    @Published var alignment = UserDefaults.standard.string(forKey: "lyricAlignment") ?? "center" {
        didSet { UserDefaults.standard.set(alignment, forKey: "lyricAlignment") }
    }
    var onPosition: ((LyricPosition) -> Void)?
    var onAppearance: (() -> Void)?
    var onHidden: (() -> Void)?
    var onLock: (() -> Void)?
    var onTransport: ((String) -> Void)?
    var onQuit: (() -> Void)?
    @Published var families = ["Satoshi"]
    @Published var fontsReady = false
    var fontCandidates: [String] {
        let sample = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789".utf16)
        return ["Satoshi"] + NSFontManager.shared.availableFontFamilies.filter { family in
            guard family != "Satoshi", !family.hasPrefix("."),
                  let font = NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: 32) else { return false }
            let ct = CTFontCreateWithName(font.fontName as CFString, 32, nil)
            var glyphs = [CGGlyph](repeating: 0, count: sample.count)
            return CTFontGetGlyphsForCharacters(ct, sample, &glyphs, sample.count)
        }.sorted()
    }
    func acceptFonts(_ supported: [String]) {
        let allowed = Set(fontCandidates)
        let verified = supported.filter { allowed.contains($0) }
        families = ["Satoshi"] + verified.filter { $0 != "Satoshi" }.sorted()
        fontsReady = true
        if !families.contains(appearance.family) { appearance.family = "Satoshi" }
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: "overlayAppearance"),
           let stored = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
           let defaultsData = try? JSONEncoder().encode(Appearance()),
           var merged = (try? JSONSerialization.jsonObject(with: defaultsData)) as? [String: Any] {
            merged.merge(stored) { _, saved in saved }
            if stored["effect"] == nil {
                merged["effect"] = (stored["outline"] as? Bool == true ? LyricEffect.outline :
                    stored["glow"] as? Bool == true ? .glow :
                    stored["shadow"] as? Bool == true ? .shadow : .none).rawValue
            }
            let mergedData = try? JSONSerialization.data(withJSONObject: merged)
            var saved = mergedData.flatMap { try? JSONDecoder().decode(Appearance.self, from: $0) } ?? Appearance()
            saved.size = min(64, max(16, saved.size))
            saved.opacity = min(1, max(0.35, saved.opacity))
            saved.spacing = min(4, max(-1, saved.spacing))
            saved.glowOpacity = min(1, max(0, saved.glowOpacity))
            saved.glowRadius = min(40, max(0, saved.glowRadius))
            saved.glowDuration = min(3, max(0.25, saved.glowDuration))
            saved.upcomingOpacity = min(1, max(0, saved.upcomingOpacity))
            saved.outlineOpacity = min(1, max(0, saved.outlineOpacity))
            saved.outlineWidth = min(6, max(0.5, saved.outlineWidth))
            saved.shadowOpacity = min(1, max(0, saved.shadowOpacity))
            saved.shadowBlur = min(30, max(0, saved.shadowBlur))
            saved.shadowX = min(20, max(-20, saved.shadowX))
            saved.shadowY = min(20, max(-20, saved.shadowY))
            appearance = saved
        } else {
            var initial = Appearance()
            let size = UserDefaults.standard.double(forKey: "fontSize")
            if (16...64).contains(size) { initial.size = size }
            appearance = initial
        }
    }
    func update(_ frame: [String: Any]) {
        if frame["clear"] as? Bool == true { connected = false; playing = false; title = "YouTube Music"; artist = "Waiting for a song…"; return }
        title = (frame["title"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "YouTube Music"
        artist = frame["artist"] as? String ?? "Refresh YouTube Music to connect controls"
        connected = frame["title"] != nil
        playing = frame["playing"] as? Bool ?? false
        elapsed = frame["currentTime"] as? Double ?? 0
        duration = frame["duration"] as? Double ?? 0
    }
}

private let accent = Color(red: 1, green: 0.48, blue: 0.40)

private enum ControlLayout {
    static let width: CGFloat = 392
    static let padding: CGFloat = 16
    static let cardPadding: CGFloat = 12
    static let settingsWidth = width - 2 * (padding + cardPadding)
}

private struct SettingsTabs: View {
    @Binding var selection: Int
    @State private var hovered: Int?
    private let titles = ["Layout", "Text", "Karaoke", "Outline", "Glow", "Shadow"]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(titles.indices, id: \.self) { index in
                Button { selection = index } label: {
                    Text(titles[index]).font(.system(size: 11, weight: .medium))
                        .frame(maxWidth: .infinity).frame(height: 24)
                        .foregroundStyle(selection == index ? Color.white : Color.white.opacity(0.7))
                        .background(selection == index ? accent.opacity(0.24) : hovered == index ? Color.white.opacity(0.08) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .onHover { inside in hovered = inside ? index : hovered == index ? nil : hovered }
                    .accessibilityLabel("\(titles[index]) settings")
                    .accessibilityAddTraits(selection == index ? .isSelected : [])
            }
        }.background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 6))
            .transaction { transaction in
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
    }
}

struct LyricoControls: View {
    @ObservedObject var model: ControlModel
    @State private var styleTab = 0

    private var selectedTab: Binding<Int> {
        Binding(get: { styleTab }, set: { tab in
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { styleTab = tab }
        })
    }
    private func field<T>(_ key: WritableKeyPath<Appearance, T>) -> Binding<T> {
        Binding(get: { model.appearance[keyPath: key] }, set: { model.appearance[keyPath: key] = $0 })
    }
    private var previewWeight: Font.Weight {
        switch model.appearance.weight {
        case 400: return .regular
        case 500: return .medium
        case 600: return .semibold
        default: return .bold
        }
    }
    private var color: Binding<Color> { colorField(\.color) }
    private func colorField(_ key: WritableKeyPath<Appearance, String>) -> Binding<Color> {
        Binding(get: { Appearance.parseColor(model.appearance[keyPath: key]) }, set: { value in
            guard let rgb = NSColor(value).usingColorSpace(.deviceRGB) else { return }
            model.appearance[keyPath: key] = String(format: "#%02X%02X%02X", Int(rgb.redComponent * 255), Int(rgb.greenComponent * 255), Int(rgb.blueComponent * 255))
        })
    }
    private func time(_ seconds: Double) -> String {
        let value = Int(max(0, seconds.isFinite ? seconds : 0))
        return String(format: "%d:%02d", value / 60, value % 60)
    }
    private func transport(_ symbol: String, _ action: String, _ label: String) -> some View {
        Button { model.onTransport?(action) } label: {
            Image(systemName: symbol).font(.system(size: action == "play-pause" ? 19 : 15, weight: .semibold))
                .frame(width: 44, height: 34)
        }.buttonStyle(.plain).help(label).accessibilityLabel(label).disabled(!model.connected)
    }
    private func toggleCard(_ title: String, _ symbol: String, _ value: Binding<Bool>, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 13, weight: .medium))
                Text(title).font(.system(size: 12, weight: .semibold))
                Spacer(minLength: 0)
                Toggle(title, isOn: value).labelsHidden().toggleStyle(.switch).controlSize(.mini).tint(accent)
            }
            HStack {
                Text(detail).font(.system(size: 9)).foregroundStyle(.white.opacity(0.55))
                Spacer(minLength: 2)
                Text(value.wrappedValue ? "On" : "Off").font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(value.wrappedValue ? accent : Color.white.opacity(0.5))
            }
        }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
            .background(value.wrappedValue ? accent.opacity(0.14) : Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 11))
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(value.wrappedValue ? accent.opacity(0.3) : Color.white.opacity(0.08)))
    }
    private var layoutSettings: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Screen position").font(.system(size: 12, weight: .semibold))
                Spacer()
                Text(model.position?.label ?? "Custom").font(.system(size: 11)).foregroundStyle(accent)
            }
            VStack(spacing: 6) {
                ForEach(0..<3) { row in
                    HStack(spacing: 6) {
                        ForEach(0..<3) { column in
                            let position = LyricPosition(rawValue: row * 3 + column)!
                            Button { model.onPosition?(position) } label: {
                                VStack(alignment: column == 0 ? .leading : column == 1 ? .center : .trailing, spacing: 3) {
                                    Capsule().frame(width: 25, height: 3)
                                    Capsule().frame(width: 16, height: 3)
                                }.foregroundStyle(model.position == position ? accent : Color.white.opacity(0.5))
                                    .frame(maxWidth: .infinity, maxHeight: .infinity,
                                           alignment: Alignment(horizontal: column == 0 ? .leading : column == 1 ? .center : .trailing,
                                                                vertical: row == 0 ? .top : row == 1 ? .center : .bottom))
                                    .padding(10).frame(height: 40)
                                    .background(model.position == position ? accent.opacity(0.18) : Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
                                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(model.position == position ? accent.opacity(0.7) : Color.white.opacity(0.07)))
                            }.buttonStyle(.plain).help(position.label).accessibilityLabel(position.label)
                                .accessibilityValue(model.position == position ? "Selected" : "Not selected")
                        }
                    }
                }
            }.padding(8).background(Color.black.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
            Text("Left, center and right positions also align the text. Drag switches to a custom position.")
                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.55)).fixedSize(horizontal: false, vertical: true)
            HStack {
                Image(systemName: "text.alignleft")
                Text("Maximum 2 lines")
                Spacer()
                Text("Auto-fit").foregroundStyle(accent)
            }.font(.system(size: 11, weight: .medium))
            Text("Long lyrics shrink to fit. Overlapping vocals share the two lines.")
                .font(.system(size: 10)).foregroundStyle(.white.opacity(0.45)).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func slider(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ label: String) -> some View {
        HStack(spacing: 12) {
            Text(title).frame(width: 58, alignment: .leading).foregroundStyle(.white.opacity(0.65))
            Slider(value: value, in: range).tint(accent).accessibilityLabel(title)
            Text(label).monospacedDigit().frame(width: 36, alignment: .trailing)
        }.font(.system(size: 12))
    }
    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Image(systemName: "waveform").font(.system(size: 16, weight: .semibold)).foregroundStyle(accent)
                Text("Lyrico").font(.system(size: 16, weight: .semibold))
                Spacer()
                Circle().fill(model.connected ? Color.green : Color.orange).frame(width: 6, height: 6)
                Text(model.connected ? "Connected" : "Waiting for Chrome").font(.system(size: 10)).foregroundStyle(.white.opacity(0.55))
            }
            nowPlaying
            HStack(spacing: 8) {
                toggleCard("Lyrics", "eye", Binding(get: { !model.hidden }, set: { if $0 == model.hidden { model.onHidden?() } }), model.hidden ? "Hidden from screen" : "Visible on screen")
                toggleCard("Drag", "hand.draw", Binding(get: { !model.locked }, set: { if $0 == model.locked { model.onLock?() } }), model.locked ? "Position locked" : "Drag lyrics to move")
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Overlay settings").font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Button("Reset style") { model.appearance = Appearance() }.buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(accent)
                }
                SettingsTabs(selection: selectedTab)
                VStack(alignment: .leading, spacing: styleTab == 1 ? 10 : 14) {
                    if styleTab == 0 {
                        layoutSettings
                    } else if styleTab == 1 {
                Text("A little closer to the music")
                    .font(model.appearance.family == "Satoshi" ? .system(size: min(28, max(16, model.appearance.size * 0.7)), weight: previewWeight) : .custom(model.appearance.family, size: min(28, max(16, model.appearance.size * 0.7))).weight(previewWeight))
                    .tracking(model.appearance.spacing).foregroundStyle(model.appearance.swiftColor.opacity(model.appearance.opacity))
                    .lineLimit(1).minimumScaleFactor(0.5).frame(maxWidth: .infinity).frame(height: 28)
                    .background(Color.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 11))
                        HStack {
                            Text("Font").font(.system(size: 12)).foregroundStyle(.white.opacity(0.65)).frame(width: 58, alignment: .leading)
                            if model.fontsReady {
                                Picker("Font", selection: field(\.family)) {
                                    ForEach(model.families, id: \.self) { Text($0).tag($0) }
                                }.labelsHidden().frame(maxWidth: .infinity)
                            } else {
                                Text("Checking fonts…").font(.system(size: 12)).foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        Picker("Weight", selection: field(\.weight)) {
                            Text("Regular").tag(400)
                            Text("Medium").tag(500)
                            Text("Semibold").tag(600)
                            Text("Bold").tag(700)
                        }.pickerStyle(.segmented).labelsHidden().tint(accent)
                        slider("Size", field(\.size), 16...64, "\(Int(model.appearance.size))")
                        slider("Opacity", field(\.opacity), 0.35...1, "\(Int(model.appearance.opacity * 100))%")
                        HStack(spacing: 12) {
                            Text("Color").font(.system(size: 12)).foregroundStyle(.white.opacity(0.65)).frame(width: 46, alignment: .leading)
                            ForEach(["#FFFFFF", "#FFD7AD", "#FF9285", "#D1C2FF", "#A9E5D0"], id: \.self) { hex in
                                Button { model.appearance.color = hex } label: {
                                    Circle().fill(Appearance(color: hex).swiftColor).frame(width: 21, height: 21)
                                        .overlay(Circle().stroke(Color.white.opacity(model.appearance.color == hex ? 1 : 0), lineWidth: 2).padding(-3))
                                }.buttonStyle(.plain).accessibilityLabel("Text color \(hex)")
                            }
                            Spacer(minLength: 0)
                            ColorPicker("Custom color", selection: color, supportsOpacity: false).labelsHidden().help("Custom text color")
                        }
                        slider("Spacing", field(\.spacing), -1...4, String(format: "%.1f", model.appearance.spacing))
                        HStack {
                            Text(model.fontsReady ? "Verified for this Mac" : "Checking fonts…")
                                .font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
                            Spacer()
                            Toggle("Motion", isOn: field(\.animated)).toggleStyle(.switch).controlSize(.small).font(.system(size: 11))
                        }
                    } else if styleTab == 2 {
                        HStack {
                            Text("Karaoke fade").fontWeight(.medium)
                            Spacer()
                            Text(model.appearance.karaoke ? "On" : "Off").foregroundStyle(.secondary)
                            Toggle("Karaoke fade", isOn: field(\.karaoke)).labelsHidden().toggleStyle(.switch).controlSize(.small)
                        }.font(.system(size: 12))
                        slider("Upcoming", field(\.upcomingOpacity), 0...1, "\(Int((model.appearance.upcomingOpacity * 100).rounded()))%")
                            .disabled(!model.appearance.karaoke)
                        Text("Opacity before singing. Lower values make upcoming lyrics dimmer; they brighten when sung. Text and outline follow together.")
                            .font(.system(size: 11)).foregroundStyle(.white.opacity(0.55)).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 6) {
                            Circle().fill(model.timing == "richsync" ? Color.green : Color.orange).frame(width: 6, height: 6)
                            Text(model.timing == "richsync" ? "Word timing available" : model.timing == "synced" ? "Line timing only" : "Waiting for synced lyrics")
                                .font(.system(size: 11, weight: .medium))
                        }
                        Text(model.timing == "richsync" ? "Words brighten individually using the source’s timestamps." : "Word-by-word highlighting needs word timings. Choose a word-synced source in YouTube Music when available.")
                            .font(.system(size: 11)).foregroundStyle(.white.opacity(0.55)).fixedSize(horizontal: false, vertical: true)
                        Button("Restore original fade · 35%") {
                            var style = model.appearance
                            style.karaoke = true
                            style.upcomingOpacity = 0.35
                            model.appearance = style
                        }.buttonStyle(.plain).font(.system(size: 11, weight: .medium)).foregroundStyle(accent)
                    } else if styleTab == 3 {
                        HStack {
                            Text("Text outline").fontWeight(.medium)
                            Spacer()
                            Text(model.appearance.outline ? "On" : "Off").foregroundStyle(.secondary)
                            Toggle("Text outline", isOn: field(\.outline)).labelsHidden().toggleStyle(.switch).controlSize(.small)
                        }.font(.system(size: 12))
                        VStack(spacing: 14) {
                            HStack {
                                Text("Color").foregroundStyle(.white.opacity(0.65))
                                Spacer()
                                ForEach(["#000000", "#FFFFFF", "#2C1644", "#6B1827"], id: \.self) { hex in
                                    Button { model.appearance.outlineColor = hex } label: {
                                        Circle().fill(Appearance.parseColor(hex)).frame(width: 20, height: 20)
                                            .overlay(Circle().stroke(Color.white.opacity(model.appearance.outlineColor == hex ? 1 : 0.2), lineWidth: 1.5))
                                    }.buttonStyle(.plain).accessibilityLabel("Outline color \(hex)")
                                }
                                ColorPicker("Outline color", selection: colorField(\.outlineColor), supportsOpacity: false).labelsHidden()
                            }.font(.system(size: 12))
                            slider("Width", field(\.outlineWidth), 0.5...6, String(format: "%.1fpx", model.appearance.outlineWidth))
                            slider("Opacity", field(\.outlineOpacity), 0...1, "\(Int(model.appearance.outlineOpacity * 100))%")
                        }.disabled(!model.appearance.outline)
                        Text("Turning on Outline switches off Glow and Shadow. Karaoke stays independent.")
                            .font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).fixedSize(horizontal: false, vertical: true)
                        Button("Classic subtitle") {
                            var style = model.appearance
                            style.outline = true
                            style.outlineColor = "#000000"
                            style.outlineWidth = 2
                            style.outlineOpacity = 1
                            style.color = "#FFFFFF"
                            style.glow = false
                            model.appearance = style
                        }.buttonStyle(.plain).font(.system(size: 11, weight: .medium)).foregroundStyle(accent)
                            .help("White text, 2px black outline; glow and shadow off")
                    } else if styleTab == 4 {
                        HStack {
                            Toggle("Word glow", isOn: field(\.glow)).toggleStyle(.switch).controlSize(.small)
                            Spacer()
                            Text(model.appearance.glow ? "On" : "Off").foregroundStyle(.secondary)
                            ColorPicker("Glow color", selection: colorField(\.glowColor), supportsOpacity: false).labelsHidden().help("Glow color")
                                .disabled(!model.appearance.glow)
                        }.font(.system(size: 12))
                        VStack(spacing: 16) {
                            slider("Opacity", field(\.glowOpacity), 0...1, "\(Int(model.appearance.glowOpacity * 100))%")
                            slider("Radius", field(\.glowRadius), 0...40, "\(Int(model.appearance.glowRadius))px")
                            slider("Duration", field(\.glowDuration), 0.25...3, String(format: "%.2g×", model.appearance.glowDuration))
                        }.disabled(!model.appearance.glow)
                        Text("Radius controls the halo size. Duration sets how quickly it fades: 1× is the original timing; higher lasts longer.")
                            .font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).fixedSize(horizontal: false, vertical: true)
                        Text("Turning on Glow switches off Outline and Shadow.")
                            .font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
                    } else {
                        HStack {
                            Toggle("Text shadow", isOn: field(\.shadow)).toggleStyle(.switch).controlSize(.small)
                            Spacer()
                            Text(model.appearance.shadow ? "On" : "Off").foregroundStyle(.secondary)
                            ColorPicker("Shadow color", selection: colorField(\.shadowColor), supportsOpacity: false).labelsHidden().help("Shadow color")
                                .disabled(!model.appearance.shadow)
                        }.font(.system(size: 12))
                        VStack(spacing: 16) {
                            slider("Opacity", field(\.shadowOpacity), 0...1, "\(Int(model.appearance.shadowOpacity * 100))%")
                            slider("Blur", field(\.shadowBlur), 0...30, "\(Int(model.appearance.shadowBlur))px")
                            slider("Offset X", field(\.shadowX), -20...20, "\(Int(model.appearance.shadowX))px")
                            slider("Offset Y", field(\.shadowY), -20...20, "\(Int(model.appearance.shadowY))px")
                        }.disabled(!model.appearance.shadow)
                        Text("Turning on Shadow switches off Outline and Glow. Offset moves the shadow behind the lyrics.")
                            .font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }.frame(width: ControlLayout.settingsWidth, height: 260, alignment: .topLeading)
            }.frame(width: ControlLayout.settingsWidth, alignment: .leading).padding(ControlLayout.cardPadding).background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 16))
            HStack {
                Text(model.locked ? "Changes save automatically" : "Turn Drag off to lock position")
                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
                Spacer()
                Button("Quit") { model.onQuit?() }.buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.7))
            }
        }.padding(ControlLayout.padding).frame(width: ControlLayout.width)
            .background(LinearGradient(colors: [Color(red: 0.23, green: 0.105, blue: 0.13), Color(red: 0.075, green: 0.075, blue: 0.09)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .preferredColorScheme(.dark)
    }
    private var nowPlaying: some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: "music.note.list").font(.system(size: 20, weight: .medium))
                    .frame(width: 44, height: 44)
                    .background(LinearGradient(colors: [accent.opacity(0.7), Color(red: 0.55, green: 0.22, blue: 0.36)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Text(model.artist).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                }.frame(maxWidth: .infinity, alignment: .leading)
                transport(model.playing ? "pause.fill" : "play.fill", "play-pause", "Play or pause")
            }
            HStack(spacing: 8) {
                transport("backward.fill", "previous", "Previous track")
                VStack(spacing: 4) {
                    ProgressView(value: min(model.elapsed, max(1, model.duration)), total: max(1, model.duration)).tint(accent)
                    HStack { Text(time(model.elapsed)); Spacer(); Text(time(model.duration)) }
                        .font(.system(size: 9)).monospacedDigit().foregroundStyle(.white.opacity(0.5))
                }
                transport("forward.fill", "next", "Next track")
            }
        }.padding(12).background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
    }
}
