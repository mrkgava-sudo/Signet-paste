import SwiftUI
import UIKit

struct SignetView: View {
    @State private var tab = 1

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { CatalogScreen().withSignetTabDeck($tab) }
                .toolbar(.hidden, for: .tabBar)
                .tabItem { Label("Каталог", systemImage: "square.grid.2x2.fill") }
                .tag(0)
            NavigationStack { SignerScreen().withSignetTabDeck($tab) }
                .toolbar(.hidden, for: .tabBar)
                .tabItem { Label("Подпись", systemImage: "signature") }
                .tag(1)
            NavigationStack { CertificatesScreen().withSignetTabDeck($tab) }
                .toolbar(.hidden, for: .tabBar)
                .tabItem { Label("Сертификаты", systemImage: "checkmark.seal.fill") }
                .tag(2)
            NavigationStack { FileManagerScreen().withSignetTabDeck($tab) }
                .toolbar(.hidden, for: .tabBar)
                .tabItem { Label("Файлы", systemImage: "folder.fill") }
                .tag(3)
            NavigationStack { Library().withSignetTabDeck($tab) }
                .toolbar(.hidden, for: .tabBar)
                .tabItem { Label("Библиотека", systemImage: "square.stack.3d.up.fill") }
                .tag(4)
        }
        .tint(SignetTheme.accent)
        .preferredColorScheme(.dark)
    }
}

// MARK: - Tab deck

extension View {
    func withSignetTabDeck(_ selection: Binding<Int>) -> some View {
        self.overlay(alignment: .bottom) {
            SignetTabDeck(selection: selection)
        }
    }
}

struct SignetTabDeck: View {
    @Binding var selection: Int

    private static let items: [(title: String, icon: String, activeIcon: String)] = [
        ("Каталог", "square.grid.2x2", "square.grid.2x2.fill"),
        ("Подпись", "signature", "signature"),
        ("Сертификаты", "checkmark.seal", "checkmark.seal.fill"),
        ("Файлы", "folder", "folder.fill"),
        ("Библиотека", "square.stack.3d.up", "square.stack.3d.up.fill")
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Self.items.indices, id: \.self) { index in
                let selected = selection == index
                let item = Self.items[index]
                Button {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                        selection = index
                    }
                } label: {
                    VStack(spacing: 4) {
                        ZStack {
                            if selected {
                                Capsule()
                                    .fill(SignetTheme.accent.opacity(0.16))
                                    .frame(width: 44, height: 27)
                                    .overlay(
                                        Capsule().strokeBorder(SignetTheme.accent.opacity(0.45), lineWidth: 0.8)
                                    )
                            }
                            Image(systemName: selected ? item.activeIcon : item.icon)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(selected ? SignetTheme.accent : SignetTheme.faint)
                        }
                        .frame(height: 27)
                        Text(item.title)
                            .font(.signetMono(8.5, weight: selected ? .bold : .medium))
                            .foregroundStyle(selected ? SignetTheme.text : SignetTheme.faint)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 7)
        .padding(.bottom, 6)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(SignetTheme.panelDark.opacity(0.97))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(SignetTheme.lineStrong, lineWidth: 0.8)
                )
        )
        .padding(.horizontal, 14)
        .padding(.bottom, 4)
    }
}

// MARK: - Settings

struct SettingsPanel: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var appearance = SignetAppearance.shared
    @AppStorage("signet.animationSpeed") private var animationSpeed = 1.0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    appearancePanel
                    previewPanel
                    motionPanel
                    aboutPanel
                    SignetNotice(
                        icon: "lock.shield",
                        tint: SignetTheme.muted,
                        text: "Подпись зависит от совместимости сертификата, provisioning profile и исходного IPA."
                    )
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .background(SignetBackdrop())
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Готово") { dismiss() }
                        .font(.signetBody(14, weight: .bold))
                        .foregroundStyle(SignetTheme.accent)
                }
            }
        }
    }

    private var appearancePanel: some View {
        SignetPanel {
            VStack(alignment: .leading, spacing: 14) {
                SignetPanelTitle(title: "Оформление", tint: SignetTheme.accent)

                Text("АКЦЕНТ")
                    .font(.signetMono(9.5, weight: .bold))
                    .tracking(1.3)
                    .foregroundStyle(SignetTheme.faint)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 62), spacing: 10)], spacing: 12) {
                    ForEach(AccentPalette.all) { palette in
                        accentSwatch(palette)
                    }
                }

                SignetDivider()

                Text("ФОН")
                    .font(.signetMono(9.5, weight: .bold))
                    .tracking(1.3)
                    .foregroundStyle(SignetTheme.faint)
                SignetSelector(
                    items: SignetBackgroundStyle.allCases.map {
                        SignetSelector.Item(value: $0, title: $0.title, icon: $0.icon)
                    },
                    selection: $appearance.backgroundStyle
                )

                Text("ПАНЕЛИ")
                    .font(.signetMono(9.5, weight: .bold))
                    .tracking(1.3)
                    .foregroundStyle(SignetTheme.faint)
                SignetSelector(
                    items: SignetCardStyle.allCases.map {
                        SignetSelector.Item(value: $0, title: $0.title, icon: $0.icon)
                    },
                    selection: $appearance.cardStyle
                )

                SignetDivider()

                SignetToggleRow(
                    title: "Свечение акцента",
                    detail: "Подсветка кнопок, вкладок и плавающих панелей",
                    isOn: $appearance.glowEnabled
                )

                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("Скругление")
                            .font(.signetBody(13.5, weight: .semibold))
                            .foregroundStyle(SignetTheme.text)
                        Spacer()
                        Text("\(Int(appearance.cornerRadius)) pt")
                            .font(.signetMono(11, weight: .semibold))
                            .foregroundStyle(SignetTheme.accent)
                    }
                    Slider(value: $appearance.cornerRadius, in: 12...32, step: 1)
                        .tint(SignetTheme.accent)
                }
            }
        }
    }

    private func accentSwatch(_ palette: AccentPalette) -> some View {
        let selected = appearance.accentID == palette.id
        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.84)) {
                appearance.accentID = palette.id
            }
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(palette.primary)
                        .frame(width: 36, height: 36)
                    Circle()
                        .fill(palette.secondary.opacity(0.55))
                        .frame(width: 16, height: 16)
                        .blur(radius: 4)
                    if selected {
                        Circle()
                            .strokeBorder(Color.white.opacity(0.92), lineWidth: 2)
                            .frame(width: 42, height: 42)
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .heavy))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 44, height: 44)
                Text(palette.name)
                    .font(.signetBody(10.5, weight: selected ? .bold : .medium))
                    .foregroundStyle(selected ? SignetTheme.text : SignetTheme.faint)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var previewPanel: some View {
        SignetPanel {
            VStack(alignment: .leading, spacing: 12) {
                SignetPanelTitle(title: "Предпросмотр")
                HStack(spacing: 12) {
                    SignetGlyph(symbol: "signature", tint: SignetTheme.accent, size: 44, solid: true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Signet")
                            .font(.signetDisplay(17, weight: .bold))
                            .foregroundStyle(SignetTheme.text)
                        Text("Акцент · \(appearance.palette.name)")
                            .font(.signetMono(10, weight: .medium))
                            .foregroundStyle(SignetTheme.muted)
                    }
                    Spacer(minLength: 6)
                    SignetTag(text: "Готово", tint: SignetTheme.green)
                }
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(SignetTheme.inset)
                        Capsule()
                            .fill(SignetTheme.accent)
                            .frame(width: max(8, proxy.size.width * 0.62))
                    }
                }
                .frame(height: 5)
                HStack(spacing: 10) {
                    Button("Подписать") {}
                        .buttonStyle(SignetPrimaryButtonStyle())
                    Button("Ещё") {}
                        .buttonStyle(SignetChipButtonStyle())
                }
            }
        }
    }

    private var motionPanel: some View {
        SignetPanel {
            VStack(alignment: .leading, spacing: 10) {
                SignetPanelTitle(title: "Анимации", trailing: String(format: "%.1f×", animationSpeed))
                HStack {
                    Text("Скорость переходов")
                        .font(.signetBody(13.5, weight: .semibold))
                        .foregroundStyle(SignetTheme.text)
                    Spacer()
                    Text(String(format: "%.1f×", animationSpeed))
                        .font(.signetMono(11, weight: .semibold))
                        .foregroundStyle(SignetTheme.accent)
                }
                Slider(value: $animationSpeed, in: 0.3...5.0, step: 0.1)
                    .tint(SignetTheme.accent)
            }
        }
    }

    private var aboutPanel: some View {
        SignetPanel {
            VStack(alignment: .leading, spacing: 10) {
                SignetPanelTitle(title: "О приложении")
                aboutRow("Версия интерфейса", "Signet 2.1")
                SignetDivider()
                aboutRow("Обработка", "На устройстве")
                SignetDivider()
                aboutRow("Минимальная iOS", "16.0")
                SignetDivider()
                aboutRow("Приватный ключ", "Не отправляется на сервер")
            }
        }
    }

    private func aboutRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.signetBody(12.5))
                .foregroundStyle(SignetTheme.muted)
            Spacer(minLength: 8)
            Text(value)
                .font(.signetMono(11, weight: .semibold))
                .foregroundStyle(SignetTheme.text)
        }
    }
}

// MARK: - Credits

/// First-run credits popup with a link to the author's Telegram profile.
struct CreditsSheet: View {
    @Environment(\.dismiss) private var dismiss
    private let telegramURL = URL(string: "https://t.me/xldzo")

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .stroke(SignetTheme.accent.opacity(0.22), lineWidth: 1)
                    .frame(width: 98, height: 98)
                Circle()
                    .strokeBorder(SignetTheme.accent.opacity(0.9), lineWidth: 1.6)
                    .frame(width: 82, height: 82)
                SignetMark(tint: SignetTheme.accent, size: 34)
            }
            .padding(.top, 18)

            VStack(spacing: 5) {
                Text("SIGNET")
                    .font(.signetMono(10, weight: .bold))
                    .tracking(3)
                    .foregroundStyle(SignetTheme.accent)
                Text("Signet")
                    .font(.signetDisplay(32))
                    .foregroundStyle(SignetTheme.text)
            }

            Text("Подпись и кастомизация IPA прямо на устройстве.\nАвтор: @xldzo")
                .font(.signetBody(13))
                .foregroundStyle(SignetTheme.muted)
                .multilineTextAlignment(.center)

            Button {
                if let telegramURL {
                    UIApplication.shared.open(telegramURL)
                }
            } label: {
                Label("Telegram: @xldzo", systemImage: "paperplane.fill")
            }
            .buttonStyle(SignetPrimaryButtonStyle())

            Button("Закрыть") { dismiss() }
                .font(.signetBody(13, weight: .semibold))
                .foregroundStyle(SignetTheme.muted)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SignetBackdrop())
    }
}
