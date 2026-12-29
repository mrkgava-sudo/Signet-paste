import SwiftUI

@main
struct SignetApp: App {
    var body: some Scene {
        WindowGroup {
            SignetView()
        }
    }
}

// MARK: - Appearance: accent palettes, background and card styles

/// Every accent shipped with Signet: a two-colour gradient that drives
/// buttons, selection, icons and the ambient glow.
struct AccentPalette: Identifiable, Equatable {
    let id: String
    let name: String
    let primaryHex: UInt
    let secondaryHex: UInt

    var primary: Color { Color(hex: primaryHex) }
    var secondary: Color { Color(hex: secondaryHex) }

    var gradient: LinearGradient {
        LinearGradient(colors: [primary, secondary], startPoint: .topLeading, endPoint: .bottomTrailing)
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

    @Published var accentID: String { didSet { defaults.set(accentID, forKey: Keys.accent) } }
    @Published var backgroundStyle: SignetBackgroundStyle { didSet { defaults.set(backgroundStyle.rawValue, forKey: Keys.background) } }
    @Published var cardStyle: SignetCardStyle { didSet { defaults.set(cardStyle.rawValue, forKey: Keys.card) } }
    @Published var glowEnabled: Bool { didSet { defaults.set(glowEnabled, forKey: Keys.glow) } }
    @Published var cornerRadius: Double { didSet { defaults.set(cornerRadius, forKey: Keys.corner) } }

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
        accentID = stored.string(forKey: Keys.accent) ?? AccentPalette.fallback.id
        backgroundStyle = SignetBackgroundStyle(rawValue: stored.string(forKey: Keys.background) ?? "") ?? .aurora
        cardStyle = SignetCardStyle(rawValue: stored.string(forKey: Keys.card) ?? "") ?? .glass
        glowEnabled = stored.object(forKey: Keys.glow) as? Bool ?? true
        let radius = stored.object(forKey: Keys.corner) as? Double ?? 24
        cornerRadius = min(max(radius, 12), 32)
    }

    var palette: AccentPalette { AccentPalette.palette(id: accentID) }
}

// MARK: - Theme

enum SignetTheme {
    static var appearance: SignetAppearance { SignetAppearance.shared }
    static var palette: AccentPalette { appearance.palette }

    static var accent: Color { palette.primary }
    static var accent2: Color { palette.secondary }

    /// Brand names from earlier versions, now pointing at the chosen accent.
    static var red: Color { accent }
    static var crimson: Color { accent2 }

    static var canvas: Color {
        appearance.backgroundStyle == .minimal ? Color(hex: 0x04050A) : Color(hex: 0x06070C)
    }
    static var surface: Color { Color(hex: 0x0F1118) }
    static var surface2: Color { Color(hex: 0x191C26) }
    static var text: Color { .white }
    static var muted: Color { Color(white: 0.64) }
    static var faint: Color { Color(white: 0.40) }
    static var green: Color { Color(hex: 0x34D97B) }
    static var amber: Color { Color(hex: 0xFFB340) }
    static var warning: Color { Color(hex: 0xFF5A4D) }
    static var line: Color { Color.white.opacity(0.08) }

    static var corner: CGFloat { CGFloat(appearance.cornerRadius) }
    static var cornerSmall: CGFloat { max(10, CGFloat(appearance.cornerRadius) - 9) }
    static var glow: Bool { appearance.glowEnabled }

    static var accentGradient: LinearGradient {
        LinearGradient(colors: [accent, accent2], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static var accentSoft: Color { accent.opacity(0.16) }
    static var accentBorder: Color { accent.opacity(0.38) }
    static var accentWash: LinearGradient {
        LinearGradient(
            colors: [accent.opacity(0.22), accent2.opacity(0.07), .clear],
            startPoint: .topTrailing,
            endPoint: .bottomLeading
        )
    }
}

// MARK: - Backdrop

struct SignetBackdrop: View {
    @StateObject private var appearance = SignetAppearance.shared

    var body: some View {
        ZStack {
            SignetTheme.canvas
            switch SignetTheme.appearance.backgroundStyle {
            case .aurora, .grid:
                GeometryReader { proxy in
                    ZStack {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [SignetTheme.accent.opacity(0.34), SignetTheme.accent.opacity(0.10), .clear],
                                    center: .center,
                                    startRadius: 0,
                                    endRadius: 190
                                )
                            )
                            .frame(width: 460, height: 460)
                            .position(x: proxy.size.width * 0.86, y: 10)
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [SignetTheme.accent2.opacity(0.24), .clear],
                                    center: .center,
                                    startRadius: 0,
                                    endRadius: 200
                                )
                            )
                            .frame(width: 420, height: 420)
                            .position(x: proxy.size.width * 0.06, y: proxy.size.height * 0.54)
                    }
                }
                .allowsHitTesting(false)
                if SignetTheme.appearance.backgroundStyle == .grid {
                    SignetDotGrid().opacity(0.6)
                }
            case .minimal:
                LinearGradient(
                    colors: [Color.white.opacity(0.035), .clear],
                    startPoint: .top,
                    endPoint: .init(x: 0.5, y: 0.3)
                )
            }
        }
        .ignoresSafeArea()
    }
}

struct SignetDotGrid: View {
    var body: some View {
        Canvas { context, size in
            let spacing: CGFloat = 28
            let dot = Path(ellipseIn: CGRect(x: 0, y: 0, width: 1.8, height: 1.8))
            var y: CGFloat = 14
            while y < size.height {
                var x: CGFloat = 14
                while x < size.width {
                    context.fill(dot.offsetBy(dx: x, dy: y), with: .color(SignetTheme.accent.opacity(0.18)))
                    x += spacing
                }
                y += spacing
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Cards

struct SignetCardBackground: View {
    var tint: Color? = nil

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: SignetTheme.corner, style: .continuous)
        ZStack {
            if SignetTheme.appearance.cardStyle == .glass {
                shape.fill(SignetTheme.surface.opacity(0.86))
                shape.fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.075), Color.white.opacity(0.015)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            } else {
                shape.fill(SignetTheme.surface)
                shape.fill(
                    LinearGradient(colors: [Color.white.opacity(0.05), .clear], startPoint: .top, endPoint: .bottom)
                )
            }
        }
        .overlay {
            if let tint {
                shape.fill(
                    LinearGradient(colors: [tint.opacity(0.22), .clear], startPoint: .topTrailing, endPoint: .center)
                )
            } else if SignetTheme.glow {
                shape.fill(
                    LinearGradient(colors: [SignetTheme.accent.opacity(0.07), .clear], startPoint: .topLeading, endPoint: .center)
                )
            }
        }
    }
}

struct SignetCard<Content: View>: View {
    var padding: CGFloat = 16
    var tint: Color? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SignetCardBackground(tint: tint))
            .overlay(
                RoundedRectangle(cornerRadius: SignetTheme.corner, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                tint?.opacity(0.6) ?? Color.white.opacity(0.16),
                                Color.white.opacity(0.04)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.9
                    )
            )
            .shadow(color: Color.black.opacity(0.28), radius: 7, y: 4)
    }
}

struct SignetCardHeader: View {
    let title: String
    var icon: String? = nil
    var tint: Color = SignetTheme.accent
    var trailing: String? = nil

    var body: some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(tint)
                .frame(width: 3, height: 12)
            Text(title.uppercased())
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .tracking(1.3)
                .foregroundStyle(SignetTheme.muted)
            Spacer(minLength: 0)
            if let trailing {
                Text(trailing.uppercased())
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(0.6)
                    .foregroundStyle(tint)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(tint.opacity(0.12), in: Capsule())
            }
        }
        .padding(.horizontal, 2)
    }
}

struct SignetPill: View {
    let text: String
    var color: Color = SignetTheme.accent

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(color.opacity(0.14), in: Capsule())
            .overlay(Capsule().strokeBorder(color.opacity(0.3), lineWidth: 0.7))
    }
}

struct SignetIconTile: View {
    let symbol: String
    var tint: Color = SignetTheme.accent
    var size: CGFloat = 36
    var filled: Bool = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                .fill(filled ? AnyShapeStyle(SignetTheme.accentGradient) : AnyShapeStyle(tint.opacity(0.13)))
            if !filled {
                RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
                    .strokeBorder(tint.opacity(0.28), lineWidth: 0.8)
            }
            Image(systemName: symbol)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(filled ? Color.white : tint)
        }
        .frame(width: size, height: size)
        .shadow(color: filled && SignetTheme.glow ? tint.opacity(0.35) : .clear, radius: 8, y: 3)
    }
}

struct SignetLineRow<Trailing: View>: View {
    let icon: String
    var tint: Color = SignetTheme.accent
    let title: String
    var subtitle: String? = nil
    var subtitleColor: Color = SignetTheme.muted
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            SignetIconTile(symbol: icon, tint: tint, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(SignetTheme.text)
                    .lineLimit(2)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(subtitleColor)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            trailing()
        }
    }
}

struct SignetDivider: View {
    var body: some View {
        Rectangle()
            .fill(SignetTheme.line)
            .frame(height: 0.7)
    }
}

struct SignetProgressBar: View {
    let value: Double
    var tint: Color = SignetTheme.accent

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.07))
                Capsule()
                    .fill(LinearGradient(colors: [tint, SignetTheme.accent2], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(6, proxy.size.width * CGFloat(min(max(value, 0), 1))))
                    .shadow(color: SignetTheme.glow ? tint.opacity(0.5) : .clear, radius: 6, y: 0)
            }
        }
        .frame(height: 6)
    }
}

struct SignetNotice: View {
    var icon: String = "info.circle.fill"
    var tint: Color = SignetTheme.muted
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(.footnote)
                .foregroundStyle(tint)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: SignetTheme.cornerSmall, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SignetTheme.cornerSmall, style: .continuous)
                .strokeBorder(tint.opacity(0.22), lineWidth: 0.7)
        )
    }
}

// MARK: - Chrome

struct SignetScreenHeader<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    var eyebrow: String? = nil
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                if let eyebrow, !eyebrow.isEmpty {
                    Text(eyebrow.uppercased())
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .tracking(2)
                        .foregroundStyle(SignetTheme.accent)
                }
                Text(title)
                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                    .foregroundStyle(SignetTheme.text)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(SignetTheme.muted)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                trailing()
            }
        }
        .padding(.horizontal, 2)
        .padding(.top, 4)
    }
}

extension SignetScreenHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil, eyebrow: String? = nil) {
        self.init(title: title, subtitle: subtitle, eyebrow: eyebrow) { EmptyView() }
    }
}

struct SignetIconButton: View {
    let symbol: String
    var tint: Color = SignetTheme.text
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 40, height: 40)
                .background(SignetTheme.surface2.opacity(0.9), in: Circle())
                .overlay(Circle().strokeBorder(SignetTheme.line, lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Interactive controls

struct SignetSegmentedItem<Value: Hashable>: Identifiable {
    let value: Value
    let title: String
    var icon: String? = nil
    var id: Value { value }
}

struct SignetSegmentedControl<Value: Hashable>: View {
    let items: [SignetSegmentedItem<Value>]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items) { item in
                let active = item.value == selection
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                        selection = item.value
                    }
                } label: {
                    HStack(spacing: 5) {
                        if let icon = item.icon {
                            Image(systemName: icon)
                                .font(.system(size: 11, weight: .bold))
                        }
                        Text(item.title)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                    }
                    .foregroundStyle(active ? Color.white : SignetTheme.muted)
                    .frame(maxWidth: .infinity)
                    .frame(height: 34)
                    .background {
                        if active {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(SignetTheme.accentGradient)
                                .shadow(color: SignetTheme.glow ? SignetTheme.accent.opacity(0.32) : .clear, radius: 8, y: 3)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(SignetTheme.line, lineWidth: 0.7))
    }
}

struct SignetActionTile: View {
    let icon: String
    var tint: Color = SignetTheme.accent
    let title: String
    var subtitle: String = ""
    var badge: String? = nil
    var active: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    SignetIconTile(symbol: icon, tint: tint, size: 34, filled: active)
                    Spacer(minLength: 4)
                    if let badge {
                        SignetPill(text: badge, color: tint)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(SignetTheme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.caption2)
                            .foregroundStyle(SignetTheme.muted)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 108, alignment: .topLeading)
            .background(SignetCardBackground(tint: active ? tint : nil))
            .overlay(
                RoundedRectangle(cornerRadius: SignetTheme.corner, style: .continuous)
                    .strokeBorder(active ? tint.opacity(0.5) : Color.white.opacity(0.08), lineWidth: 0.8)
            )
            .contentShape(RoundedRectangle(cornerRadius: SignetTheme.corner, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct SignetStatTile: View {
    let icon: String
    let label: String
    let value: String
    var tint: Color = SignetTheme.accent

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tint)
                Text(label.uppercased())
                    .font(.system(size: 9, weight: .heavy, design: .rounded))
                    .tracking(1.1)
                    .foregroundStyle(SignetTheme.muted)
                    .lineLimit(1)
            }
            Text(value)
                .font(.system(size: 15, weight: .bold, design: .monospaced))
                .foregroundStyle(SignetTheme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SignetCardBackground())
        .overlay(
            RoundedRectangle(cornerRadius: SignetTheme.corner, style: .continuous)
                .strokeBorder(SignetTheme.line, lineWidth: 0.8)
        )
    }
}

// MARK: - Tab dock

extension View {
    func withSignetTabBar(_ selection: Binding<Int>) -> some View {
        self.overlay(alignment: .bottom) {
            SignetTabBar(selection: selection)
        }
    }
}

struct SignetTabBar: View {
    @Binding var selection: Int
    @Namespace private var dock
    @StateObject private var appearance = SignetAppearance.shared

    private static let items: [(title: String, icon: String)] = [
        ("Каталог", "square.grid.2x2.fill"),
        ("Подпись", "signature"),
        ("Сертификаты", "checkmark.seal.fill"),
        ("Файлы", "folder.fill"),
        ("Библиотека", "square.stack.3d.up.fill")
    ]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Self.items.indices, id: \.self) { index in
                let selected = selection == index
                Button {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                        selection = index
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: Self.items[index].icon)
                            .font(.system(size: 15, weight: .semibold))
                        if selected {
                            Text(Self.items[index].title)
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .lineLimit(1)
                                .fixedSize()
                        }
                    }
                    .foregroundStyle(selected ? Color.white : SignetTheme.muted)
                    .padding(.horizontal, selected ? 14 : 0)
                    .frame(width: selected ? nil : 42, height: 40)
                    .background {
                        if selected {
                            Capsule()
                                .fill(SignetTheme.accentGradient)
                                .matchedGeometryEffect(id: "dock.selection", in: dock)
                                .shadow(color: SignetTheme.glow ? SignetTheme.accent.opacity(0.45) : .clear, radius: 10, y: 4)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Self.items[index].title)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(SignetTheme.surface.opacity(0.94))
                .overlay(Capsule().strokeBorder(SignetTheme.line, lineWidth: 0.8))
        )
        .shadow(color: Color.black.opacity(0.45), radius: 10, y: 5)
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 2)
    }
}
