import SwiftUI

@main
struct SignetApp: App {
    var body: some Scene {
        WindowGroup {
            SignetView()
        }
    }
}

// MARK: - Appearance

/// Every accent shipped with Signet: a pair of colours driving buttons,
/// selection, icons and the ambient glow.
struct AccentPalette: Identifiable, Equatable {
    let id: String
    let name: String
    let primary: Color
    let secondary: Color

    init(id: String, name: String, primaryHex: UInt, secondaryHex: UInt) {
        self.id = id
        self.name = name
        self.primary = Color(hex: primaryHex)
        self.secondary = Color(hex: secondaryHex)
    }

    static let all: [AccentPalette] = [
        .init(id: "scarlet", name: "Алый", primaryHex: 0xFF3550, secondaryHex: 0xE0124E),
        .init(id: "sunset", name: "Закат", primaryHex: 0xFF7A45, secondaryHex: 0xFF3D71),
        .init(id: "gold", name: "Золото", primaryHex: 0xFFB020, secondaryHex: 0xFF6A00),
        .init(id: "lime", name: "Лайм", primaryHex: 0xA8F03A, secondaryHex: 0x22C55E),
        .init(id: "emerald", name: "Изумруд", primaryHex: 0x2EE6A8, secondaryHex: 0x0EA5A5),
        .init(id: "ocean", name: "Океан", primaryHex: 0x38CFFF, secondaryHex: 0x2E6BFF),
        .init(id: "indigo", name: "Индиго", primaryHex: 0x7C8CFF, secondaryHex: 0x4B3DFF),
        .init(id: "violet", name: "Фиалка", primaryHex: 0xB06CFF, secondaryHex: 0x7A3DFF),
        .init(id: "rose", name: "Роза", primaryHex: 0xFF5FA2, secondaryHex: 0xD6338C)
    ]

    static let fallback = all[0]

    static func palette(id: String) -> AccentPalette {
        all.first { $0.id == id } ?? fallback
    }
}

enum SignetBackgroundStyle: String, CaseIterable, Identifiable {
    case aurora, grid, minimal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .aurora: return "Аврора"
        case .grid: return "Сетка"
        case .minimal: return "Минимал"
        }
    }

    var icon: String {
        switch self {
        case .aurora: return "sparkles"
        case .grid: return "square.grid.3x3"
        case .minimal: return "minus"
        }
    }
}

enum SignetCardStyle: String, CaseIterable, Identifiable {
    case glass, solid

    var id: String { rawValue }

    var title: String { self == .glass ? "Стекло" : "Плотные" }
    var icon: String { self == .glass ? "square.on.square" : "square.fill" }
}

/// User-tunable look of Signet, persisted in UserDefaults.
final class SignetAppearance: ObservableObject {
    static let shared = SignetAppearance()

    @Published var accentID: String {
        didSet {
            defaults.set(accentID, forKey: Keys.accent)
            palette = AccentPalette.palette(id: accentID)
        }
    }
    @Published var backgroundStyle: SignetBackgroundStyle { didSet { defaults.set(backgroundStyle.rawValue, forKey: Keys.background) } }
    @Published var cardStyle: SignetCardStyle { didSet { defaults.set(cardStyle.rawValue, forKey: Keys.card) } }
    @Published var glowEnabled: Bool { didSet { defaults.set(glowEnabled, forKey: Keys.glow) } }
    @Published var cornerRadius: Double { didSet { defaults.set(cornerRadius, forKey: Keys.corner) } }

    private(set) var palette: AccentPalette

    private let defaults = UserDefaults.standard

    private enum Keys {
        static let accent = "signet.accent"
        static let background = "signet.backgroundStyle"
        static let card = "signet.cardStyle"
        static let glow = "signet.glow"
        static let corner = "signet.cornerRadius"
    }

    private init() {
        let stored = UserDefaults.standard
        let storedAccent = stored.string(forKey: Keys.accent) ?? AccentPalette.fallback.id
        accentID = storedAccent
        palette = AccentPalette.palette(id: storedAccent)
        backgroundStyle = SignetBackgroundStyle(rawValue: stored.string(forKey: Keys.background) ?? "") ?? .aurora
        cardStyle = SignetCardStyle(rawValue: stored.string(forKey: Keys.card) ?? "") ?? .glass
        glowEnabled = stored.object(forKey: Keys.glow) as? Bool ?? true
        let radius = stored.object(forKey: Keys.corner) as? Double ?? 24
        cornerRadius = min(max(radius, 12), 32)
    }
}
