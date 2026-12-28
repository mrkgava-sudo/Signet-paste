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
    static let canvas = Color(hex: 0xFFF4F4)
    static let surface = Color(hex: 0xFFFFFF)
    static let surface2 = Color(hex: 0xFFE9EA)
    static let text = Color(hex: 0x241416)
    static let muted = Color(hex: 0x8A6B6E)
    static let red = Color(hex: 0xFF6B70)
    static let crimson = Color(hex: 0xF0454E)
    static let green = Color(hex: 0x2EAD55)
    static let amber = Color(hex: 0xE08A00)
    static let warning = Color(hex: 0xE5484D)
    static let line = Color(hex: 0xF4D5D7)
    static let accentGradient = LinearGradient(colors: [Color(hex: 0xFF7F84), crimson], startPoint: .topLeading, endPoint: .bottomTrailing)
}

struct SignetBackdrop: View {
    var body: some View {
        ZStack {
            SignetTheme.canvas
            RadialGradient(
                colors: [Color(hex: 0xFFB9BC).opacity(0.55), Color(hex: 0xFFE6E7).opacity(0.6), .clear],
                center: .init(x: 0.5, y: -0.05),
                startRadius: 0,
                endRadius: 380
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
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(SignetTheme.surface.opacity(0.9)))
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(SignetTheme.line, lineWidth: 0.9))
        )
        .shadow(color: Color(hex: 0xF0454E).opacity(0.12), radius: 16, y: 6)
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
