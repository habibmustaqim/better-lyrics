import AppKit
import SwiftUI

struct Appearance: Codable, Equatable {
    var family = "Satoshi"
    var size = 32.0
    var weight = 700
    var color = "#FFFFFF"
    var opacity = 1.0
    var spacing = 0.0
    var shadow = true
    var animated = true

    var payload: [String: Any] {
        ["family": family, "size": size, "weight": weight, "color": color,
         "opacity": opacity, "spacing": spacing, "shadow": shadow, "animated": animated]
    }
    var swiftColor: Color {
        let value = UInt32(color.dropFirst(), radix: 16) ?? 0xFFFFFF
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
    @Published var hidden = false
    @Published var locked = true
    var onAppearance: (() -> Void)?
    var onHidden: (() -> Void)?
    var onLock: (() -> Void)?
    var onResetPosition: (() -> Void)?
    var onTransport: ((String) -> Void)?
    var onQuit: (() -> Void)?
    let families = ["Satoshi"] + NSFontManager.shared.availableFontFamilies.filter { $0 != "Satoshi" && !$0.hasPrefix(".") }.sorted()

    init() {
        if let data = UserDefaults.standard.data(forKey: "overlayAppearance"),
           var saved = try? JSONDecoder().decode(Appearance.self, from: data) {
            saved.size = min(64, max(16, saved.size))
            saved.opacity = min(1, max(0.35, saved.opacity))
            saved.spacing = min(4, max(-1, saved.spacing))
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

struct LyricoControls: View {
    @ObservedObject var model: ControlModel
    @State private var advanced = false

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
    private var color: Binding<Color> {
        Binding(get: { model.appearance.swiftColor }, set: { value in
            guard let rgb = NSColor(value).usingColorSpace(.deviceRGB) else { return }
            model.appearance.color = String(format: "#%02X%02X%02X", Int(rgb.redComponent * 255), Int(rgb.greenComponent * 255), Int(rgb.blueComponent * 255))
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
    private func tile(_ title: String, _ symbol: String, _ active: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 17, weight: .medium))
                Text(title).font(.system(size: 11, weight: .medium))
            }.frame(maxWidth: .infinity).frame(height: 59)
                .foregroundStyle(active ? Color.white : Color.white.opacity(0.7))
                .background(active ? accent.opacity(0.24) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 13))
                .overlay(RoundedRectangle(cornerRadius: 13).stroke(active ? accent.opacity(0.35) : Color.white.opacity(0.07)))
        }.buttonStyle(.plain)
    }
    private func slider(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ label: String) -> some View {
        HStack(spacing: 12) {
            Text(title).frame(width: 58, alignment: .leading).foregroundStyle(.white.opacity(0.65))
            Slider(value: value, in: range).tint(accent).accessibilityLabel(title)
            Text(label).monospacedDigit().frame(width: 36, alignment: .trailing)
        }.font(.system(size: 12))
    }
    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Image(systemName: "waveform").font(.system(size: 16, weight: .semibold)).foregroundStyle(accent)
                Text("Lyrico").font(.system(size: 16, weight: .semibold))
                Spacer()
                Circle().fill(model.connected ? Color.green : Color.orange).frame(width: 6, height: 6)
                Text(model.connected ? "Connected" : "Waiting for Chrome").font(.system(size: 10)).foregroundStyle(.white.opacity(0.55))
            }
            nowPlaying
            HStack(spacing: 8) {
                tile(model.hidden ? "Show lyrics" : "Lyrics visible", model.hidden ? "eye.slash" : "eye", !model.hidden) { model.onHidden?() }
                tile(model.locked ? "Unlock & drag" : "Lock position", model.locked ? "lock" : "hand.draw", !model.locked) { model.onLock?() }
                tile("Recenter", "scope", false) { model.onResetPosition?() }
            }
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Make it yours").font(.system(size: 14, weight: .semibold))
                    Spacer()
                    Button("Reset style") { model.appearance = Appearance() }.buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(accent)
                }
                Text("A little closer to the music")
                    .font(model.appearance.family == "Satoshi" ? .system(size: min(28, max(16, model.appearance.size * 0.7)), weight: previewWeight) : .custom(model.appearance.family, size: min(28, max(16, model.appearance.size * 0.7))).weight(previewWeight))
                    .tracking(model.appearance.spacing).foregroundStyle(model.appearance.swiftColor.opacity(model.appearance.opacity))
                    .lineLimit(1).minimumScaleFactor(0.5).frame(maxWidth: .infinity).frame(height: 58)
                    .background(Color.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 11))
                HStack {
                    Text("Font").font(.system(size: 12)).foregroundStyle(.white.opacity(0.65)).frame(width: 58, alignment: .leading)
                    Picker("Font", selection: field(\.family)) {
                        ForEach(model.families, id: \.self) { Text($0).tag($0) }
                    }.labelsHidden().frame(maxWidth: .infinity)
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
                DisclosureGroup("More styling", isExpanded: $advanced) {
                    VStack(spacing: 12) {
                        slider("Spacing", field(\.spacing), -1...4, String(format: "%.1f", model.appearance.spacing))
                        HStack {
                            Toggle("Shadow", isOn: field(\.shadow))
                            Spacer()
                            Toggle("Animations", isOn: field(\.animated))
                        }.toggleStyle(.switch).controlSize(.small).font(.system(size: 11))
                    }.padding(.top, 10)
                }.font(.system(size: 12)).tint(accent)
            }.padding(16).background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 16))
            HStack {
                Text(model.locked ? "Changes save automatically" : "Drag the lyrics, then lock position")
                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
                Spacer()
                Button("Quit") { model.onQuit?() }.buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.7))
            }
        }.padding(20).frame(width: 392)
            .background(LinearGradient(colors: [Color(red: 0.23, green: 0.105, blue: 0.13), Color(red: 0.075, green: 0.075, blue: 0.09)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .preferredColorScheme(.dark)
    }
    private var nowPlaying: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                Image(systemName: "music.note.list").font(.system(size: 29, weight: .medium))
                    .frame(width: 72, height: 72)
                    .background(LinearGradient(colors: [accent.opacity(0.7), Color(red: 0.55, green: 0.22, blue: 0.36)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.title).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                    Text(model.artist).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                    HStack(spacing: 7) {
                        transport("backward.fill", "previous", "Previous track")
                        transport(model.playing ? "pause.fill" : "play.fill", "play-pause", "Play or pause")
                        transport("forward.fill", "next", "Next track")
                    }.padding(.leading, -10)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            ProgressView(value: min(model.elapsed, max(1, model.duration)), total: max(1, model.duration)).tint(accent)
            HStack { Text(time(model.elapsed)); Spacer(); Text(time(model.duration)) }
                .font(.system(size: 10)).monospacedDigit().foregroundStyle(.white.opacity(0.5))
        }.padding(16).background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16))
    }
}
