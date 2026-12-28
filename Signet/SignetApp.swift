import SwiftUI

@main
struct SignetApp: App {
    var body: some Scene {
        WindowGroup {
            SignetView()
        }
    }
}

// MARK: - Signet 2.1 dark redesign

/// Deep canvas with a red glow, glossy cards, the brand red gradient for
/// actions and a floating glass tab bar.
enum SignetTheme {
    static let canvas = Color(hex: 0x07080C)
    static let surface = Color(hex: 0x14161D)
    static let surface2 = Color(hex: 0x1D2029)
    static let text = Color.white
    static let muted = Color(white: 0.62)
    static let red = Color(hex: 0xFF2E42)
    static let crimson = Color(hex: 0xE11450)
    static let green = Color(hex: 0x32D74B)
    static let amber = Color(hex: 0xFFB020)
    static let warning = Color(hex: 0xFF453A)
    static let line = Color.white.opacity(0.08)
    static let accentGradient = LinearGradient(colors: [red, crimson], startPoint: .topLeading, endPoint: .bottomTrailing)
}

struct SignetBackdrop: View {
    var body: some View {
        ZStack {
            SignetTheme.canvas
            RadialGradient(
                colors: [SignetTheme.red.opacity(0.22), SignetTheme.crimson.opacity(0.08), .clear],
                center: .init(x: 0.5, y: -0.05),
                startRadius: 0,
                endRadius: 360
            )
            .frame(height: 420)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .ignoresSafeArea()
    }
}

struct SignetIconTile: View {
    let symbol: String
    var tint: Color = SignetTheme.red
    var size: CGFloat = 36
    var filled: Bool = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                .fill(filled ? AnyShapeStyle(SignetTheme.accentGradient) : AnyShapeStyle(tint.opacity(0.15)))
                .frame(width: size, height: size)
            Image(systemName: symbol)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(filled ? Color.white : tint)
        }
    }
}

struct SignetPill: View {
    let text: String
    var color: Color = SignetTheme.red

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(color.opacity(0.14), in: Capsule())
            .overlay(Capsule().strokeBorder(color.opacity(0.28), lineWidth: 0.6))
    }
}

struct SignetTabBar: View {
    @Binding var selection: Int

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
                Button {
                    withAnimation(.snappy(duration: 0.2)) { selection = index }
                } label: {
                    VStack(spacing: 4) {
                        ZStack {
                            if selection == index {
                                Capsule()
                                    .fill(SignetTheme.accentGradient)
                                    .frame(width: 46, height: 28)
                                    .shadow(color: SignetTheme.red.opacity(0.45), radius: 8, y: 3)
                            }
                            Image(systemName: Self.items[index].icon)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(selection == index ? Color.white : SignetTheme.muted)
                        }
                        .frame(height: 28)
                        Text(Self.items[index].title)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(selection == index ? Color.white : SignetTheme.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(SignetTheme.surface.opacity(0.72)))
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(SignetTheme.line, lineWidth: 0.8))
        )
        .shadow(color: Color.black.opacity(0.55), radius: 18, y: 8)
        .padding(.horizontal, 14)
        .padding(.top, 4)
        .padding(.bottom, 2)
    }
}

extension View {
    func withSignetTabBar(_ selection: Binding<Int>) -> some View {
        self.overlay(alignment: .bottom) {
            SignetTabBar(selection: selection)
        }
    }
}
