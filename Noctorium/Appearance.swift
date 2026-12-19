import SwiftUI

/// One of Noctorium's themes: the colours this app draws with.
struct NoctoriumTheme: Identifiable, Equatable {
    let key: String
    let name: String
    let page: Int
    let card: Int
    let text: Int
    let accent: Int
    let light: Bool
    var id: String { key }

    /// This app's own, as it has always been.
    static let own = NoctoriumTheme(key: "", name: "Noctorium", page: 0x0B0A10, card: 0x17151F, text: 0xFFFFFF, accent: 0xB47CFF, light: false)

    /// Every theme the other Noctoriums have, as Base's Themes.kt has them.
    static let all: [NoctoriumTheme] = [own] + data.split(separator: "\n").compactMap { line in
        let parts = line.split(separator: "|").map(String.init)
        guard parts.count >= 7, let page = Int(parts[2], radix: 16), let card = Int(parts[3], radix: 16),
              let text = Int(parts[4], radix: 16), let accent = Int(parts[6], radix: 16) else { return nil }
        return NoctoriumTheme(key: parts[0], name: parts[1], page: page, card: card, text: text, accent: accent, light: parts.count > 7)
    }

    static let accents: [(name: String, rgb: Int?)] = [
        ("Theme's own", nil), ("Violet", 0xB47CFF), ("Magenta", 0xFF6EC7), ("Ember", 0xFF9757), ("Azure", 0x5AB2FF), ("Mint", 0x5FE3B0),
    ]

    /// Key, name, page, card, writing, quieter writing, accent, and L for a light one.
    private static let data = """
    NOCTORIUM_NIGHT|Night|000000|15101C|F8F4FF|CFC5DA|B47CFF
    NOCTORIUM_DUSK|Dusk|0D0B12|1D1826|F3F1F8|C9C2D6|B47CFF
    NOCTORIUM_DAY|Day|FAF7FF|ECE6F6|1A1425|5B5470|7C3AED|L
    NOCTORIUM_OCEAN|Ocean|04101A|0E2436|EAF6FF|A9C6DA|3FB6F0
    NOCTORIUM_FOREST|Forest|07110B|14261A|EEF7EF|B0C8B5|5FCB7E
    NOCTORIUM_SUNSET|Sunset|160A12|2E1622|FFF1E8|DDB8B0|FF8A4C
    NOCTORIUM_AMBER|Amber|0A0700|1C1405|FFE2B0|C79A4B|FF9F1A
    NOCTORIUM_SAKURA|Sakura|FFF6F8|FBE3EA|3A1E28|7E5765|C2255C|L
    NOCTORIUM_PAPER|Paper|F7F3EA|E9E2D2|2B2620|6B6156|8A4B2A|L
    NOCTORIUM_CONTRAST|High contrast|000000|1A1A1A|FFFFFF|E6E6E6|FFC800
    CRIMSON|Crimson|000000|170609|FFF1F3|D6B4BA|E0243F
    CRIMSON_SCARLET|Scarlet (Crimson)|000000|230A0B|FFF4F1|E0BBB5|FF3B36
    CRIMSON_GARNET|Garnet (Crimson)|000000|2A0B15|FAEAEE|CFA7B1|C81E45
    CATPPUCCIN_LATTE|Latte (Catppuccin)|EFF1F5|CCD0DA|4C4F69|6C6F85|8839EF|L
    CATPPUCCIN_FRAPPE|Frappé (Catppuccin)|303446|414559|C6D0F5|A5ADCE|CA9EE6
    CATPPUCCIN_MACCHIATO|Macchiato (Catppuccin)|24273A|363A4F|CAD3F5|A5ADCB|C6A0F6
    CATPPUCCIN_MOCHA|Mocha (Catppuccin)|1E1E2E|313244|CDD6F4|A6ADC8|CBA6F7
    NORD|Nord|2E3440|434C5E|ECEFF4|D8DEE9|88C0D0
    DRACULA|Dracula|282A36|44475A|F8F8F2|BFBFBF|BD93F9
    GRUVBOX|Gruvbox|282828|3C3836|EBDBB2|A89984|FE8019
    ROSE_PINE|Rosé Pine|191724|26233A|E0DEF4|908CAA|C4A7E7
    TOKYO_NIGHT|Tokyo Night|1A1B26|24283B|C0CAF5|A9B1D6|7AA2F7
    EVERFOREST_DARK|Everforest Dark|2D353B|3D484D|D3C6AA|9DA9A0|E69875
    EVERFOREST_LIGHT|Everforest Light|FDF6E3|E6E2CC|4D5960|5F6C74|5E7A13|L
    KANAGAWA|Kanagawa|1F1F28|2A2A37|DCD7BA|C8C093|7E9CD8
    MONOKAI|Monokai|272822|3E3D32|F8F8F2|B5B19F|A6E22E
    ONE_DARK|One Dark|282C34|3A3F4B|BCC3CF|9199A8|61AFEF
    NIGHT_OWL|Night Owl|011627|1D3B53|D6DEEB|8FA9BF|82AAFF
    AYU_DARK|Ayu Dark|0B0E14|1C212B|E6E1CF|8A9199|E6B450
    AYU_LIGHT|Ayu Light|F8F9FA|EBEEF0|50565B|6E7378|A85400|L
    SYNTHWAVE|Synthwave|262335|34294F|F4EEFF|B6A9D6|FF7EDB
    SOLARIZED_DARK|Solarized Dark|002B36|0D3D49|EEE8D5|93A1A1|268BD2
    SOLARIZED_LIGHT|Solarized Light|FDF6E3|E7E0C9|073642|586E75|268BD2|L
    AFTERGLOW|Afterglow (Glow)|0B0A0A|1A1A1A|F6F2F1|A8A2A0|FFF7F4
    CINDER|Cinder (Glow)|0B0A0A|1A1A1A|F6F2F1|A8A2A0|D93826
    VELVET|Velvet (Glow)|0A0A0A|141414|F7F7F7|A7A7A7|FFFFFF
    SMOKE|Smoke (Glow)|0A0A0A|141414|F7F7F7|A7A7A7|FFFFFF
    AURORA|Aurora (Glow)|080B0B|151A1A|F2F7F6|A3ADAB|5FE0B7
    EMBER|Ember (Glow)|0B0908|1B1613|F7F2EE|ADA39C|FF9A52
    LAGOON|Lagoon (Glow)|070A0C|141A1F|F1F6F9|A1ABB3|57C7E8
    NEBULA|Nebula (Glow)|0A080D|19151F|F5F1FA|A9A1B5|D29BFF
    WINDOWS_98|98 (Windows)|C0C0C0|FFFFFF|000000|3A3A3A|000080|L
    WINDOWS_98_NOCTORIUM|Noctorium 98 (Windows)|231B2E|0B0810|F8F4FF|CFC5DA|B47CFF
    WINDOWS_XP|XP (Windows)|ECE9D8|FFFFFF|000000|4D4D4D|245EDC|L
    """
}

extension Color {
    init(rgb: Int) {
        self.init(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}

/// The theme and the accent chosen, kept on this phone. Everything is drawn again when one changes.
final class Appearance: ObservableObject {
    @Published var theme: String { didSet { UserDefaults.standard.set(theme, forKey: "theme") } }
    /// The Appearance screen is open: over everything, so that it stays while what is under it is drawn again.
    @Published var showing = false
    @Published var accent: String { didSet { UserDefaults.standard.set(accent, forKey: "accent") } }
    /// Liquid Glass on the app's own bars, panels and buttons, where iOS has it (26 and later).
    @Published var glass: Bool { didSet { UserDefaults.standard.set(glass, forKey: "glass") } }

    init() {
        theme = UserDefaults.standard.string(forKey: "theme") ?? ""
        accent = UserDefaults.standard.string(forKey: "accent") ?? ""
        glass = UserDefaults.standard.bool(forKey: "glass")
    }
}

/// The colours in force, from what is kept.
enum Theme {
    static var current: NoctoriumTheme {
        let key = UserDefaults.standard.string(forKey: "theme") ?? ""
        return NoctoriumTheme.all.first { $0.key == key } ?? .own
    }
    static var accentRGB: Int {
        let name = UserDefaults.standard.string(forKey: "accent") ?? ""
        return NoctoriumTheme.accents.first { $0.name == name }?.rgb ?? current.accent
    }
    static var accent: Color { Color(rgb: accentRGB) }
    static var background: Color { Color(rgb: current.page) }
    static var card: Color { Color(rgb: current.card) }
    static var scheme: ColorScheme { current.light ? .light : .dark }
    /// Liquid Glass is chosen and this iOS, and the SDK the app was built with, can draw it.
    static var glass: Bool { glassAvailable && UserDefaults.standard.bool(forKey: "glass") }
    static var glassAvailable: Bool {
        #if compiler(>=6.2)
        if #available(iOS 26, *) { return true }
        #endif
        return false
    }
    /// What is drawn on the accent: dark on a pale one, white on a deep one.
    static var onAccent: Color { luminance(accentRGB) > 0.18 ? .black : .white }

    static func luminance(_ rgb: Int) -> Double {
        func part(_ shift: Int) -> Double {
            let c = Double((rgb >> shift) & 255) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * part(16) + 0.7152 * part(8) + 0.0722 * part(0)
    }
}

/// The themes and the accents, each shown in its own colours.
struct AppearanceView: View {
    @EnvironmentObject private var appearance: Appearance
    @Environment(\.dismiss) private var dismiss
    @State private var keepSongs = SongCache.shared.on
    @State private var keptMegabytes = 0
    @State private var iconName = UIApplication.shared.alternateIconName

    var body: some View {
        NavigationStack {
            List {
                Section("Accent") {
                    ForEach(NoctoriumTheme.accents, id: \.name) { accent in
                        let on = (appearance.accent.isEmpty ? NoctoriumTheme.accents[0].name : appearance.accent) == accent.name
                        row(accent.name, dot: accent.rgb ?? Theme.current.accent, ink: .primary, on: on) {
                            appearance.accent = accent.rgb == nil ? "" : accent.name
                        }
                    }
                }
                Section {
                    Toggle("Liquid Glass", isOn: $appearance.glass)
                        .accessibilityIdentifier("liquid-glass")
                        .disabled(!Theme.glassAvailable)
                } header: {
                    Text("Look")
                } footer: {
                    Text(Theme.glassAvailable
                         ? "The player bar, buttons and Now playing's controls of see-through glass that bends what is under it. Off, they look as they always have."
                         : "Liquid Glass needs iOS 26 or later.")
                }
                Section("Theme") {
                    ForEach(NoctoriumTheme.all) { theme in
                        row(theme.name, dot: theme.accent, ink: Color(rgb: theme.text), on: appearance.theme == theme.key) { appearance.theme = theme.key }
                            .listRowBackground(Color(rgb: theme.page))
                            .accessibilityIdentifier("theme-\(theme.key)")
                    }
                }
                // The home screen's icon: the new drawing, or the classic one (AppIconClassic, an alternate icon).
                Section {
                    iconRow("New", alternate: nil)
                    iconRow("Classic", alternate: "AppIconClassic")
                } header: {
                    Text("App icon")
                } footer: {
                    Text("The new purple drawing, or the classic winged picture Noctorium had before.")
                }
                // Here, as the app's one page of choices.
                Section {
                    Toggle("Keep songs as they play, on Wi-Fi", isOn: $keepSongs)
                        .onChange(of: keepSongs) { on in SongCache.shared.on = on }
                    Button("Empty the cache (\(keptMegabytes) MB of 512 MB)", role: .destructive) {
                        SongCache.shared.clear()
                        keptMegabytes = 0
                    }
                } header: {
                    Text("Song cache")
                } footer: {
                    Text("A song kept plays again at once and with no signal. The songs played longest ago make room first.")
                }
            }
            .onAppear { keptMegabytes = Int(SongCache.shared.bytes / (1024 * 1024)) }
            .navigationTitle("Appearance")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .preferredColorScheme(Theme.scheme)
        .tint(Theme.accent)
    }

    /// One of the home screen's icons: nil is the app's own, the new one.
    private func iconRow(_ name: String, alternate: String?) -> some View {
        Button {
            UIApplication.shared.setAlternateIconName(alternate) { _ in
                DispatchQueue.main.async { iconName = UIApplication.shared.alternateIconName }
            }
        } label: {
            HStack {
                Text(name).foregroundStyle(.primary)
                Spacer()
                if iconName == alternate { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
            }
        }
        .accessibilityIdentifier("app-icon-\(name)")
    }

    private func row(_ name: String, dot: Int, ink: Color, on: Bool, choose: @escaping () -> Void) -> some View {
        Button(action: choose) {
            HStack(spacing: 12) {
                Circle().fill(Color(rgb: dot)).frame(width: 18, height: 18)
                Text(name).foregroundStyle(ink)
                Spacer()
                if on { Image(systemName: "checkmark").foregroundStyle(Color(rgb: dot)) }
            }
        }
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

extension View {
    /// The app's own bars and panels: Liquid Glass in this shape when it is chosen, else as they have always been.
    @ViewBuilder func panel<S: Shape, F: View>(_ shape: S, otherwise: (Self) -> F) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            if Theme.glass { glassEffect(.regular, in: shape) } else { otherwise(self) }
        } else { otherwise(self) }
        #else
        otherwise(self)
        #endif
    }

    /// A button in glass when Liquid Glass is chosen, else the bordered style it always had.
    @ViewBuilder func noctoriumButton(prominent: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            if !Theme.glass { bordered(prominent) } else if prominent { buttonStyle(.glassProminent) } else { buttonStyle(.glass) }
        } else { bordered(prominent) }
        #else
        bordered(prominent)
        #endif
    }

    @ViewBuilder private func bordered(_ prominent: Bool) -> some View {
        if prominent { buttonStyle(.borderedProminent) } else { buttonStyle(.bordered) }
    }
}
