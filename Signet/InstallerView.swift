import SwiftUI

private enum PasteTheme {
    static let background = Color(red: 0.055, green: 0.055, blue: 0.075)
    static let panel = Color(red: 0.12, green: 0.075, blue: 0.17)
    static let purple = Color(red: 0.72, green: 0.24, blue: 0.98)
    static let pink = Color(red: 0.98, green: 0.22, blue: 0.72)
    static let muted = Color.white.opacity(0.62)
}

private struct PasteApp: Identifiable {
    let id: String
    let name: String
    let subtitle: String
    let symbol: String
    let url: URL
}

struct InstallerView: View {
    @Environment(\.openURL) private var openURL
    @State private var selectedTab = 0

    private let apps: [PasteApp] = [
        .init(id: "sidestore", name: "SideStore", subtitle: "Подпись и обновление приложений", symbol: "arrow.triangle.2.circlepath", url: URL(string: "https://github.com/SideStore/SideStore/releases")!),
        .init(id: "livecontainer", name: "LiveContainer", subtitle: "Запуск приложений в контейнере", symbol: "square.stack.3d.up", url: URL(string: "https://github.com/LiveContainer/LiveContainer/releases")!),
        .init(id: "signet", name: "Signet", subtitle: "Наш IPA-сигнер", symbol: "signature", url: URL(string: "https://github.com/mrkgava-sudo/iOS-signer/releases")!)
    ]

    var body: some View {
        ZStack {
            PasteTheme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                header
                Group {
                    if selectedTab == 0 { home }
                    else if selectedTab == 1 { pairing }
                    else { library }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                tabBar
            }
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 5) {
                Text("SIGNET PASTE").font(.system(size: 12, weight: .heavy, design: .rounded)).tracking(2.4).foregroundStyle(PasteTheme.pink)
                Text(selectedTab == 0 ? "Твой sideload." : selectedTab == 1 ? "Pairing" : "Приложения")
                    .font(.system(size: 32, weight: .bold, design: .rounded)).foregroundStyle(.white)
            }
            Spacer()
            InstallerAvatar()
        }
        .padding(.horizontal, 22).padding(.top, 18).padding(.bottom, 20)
    }

    private var home: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                ZStack(alignment: .bottomLeading) {
                    RoundedRectangle(cornerRadius: 28).fill(LinearGradient(colors: [PasteTheme.purple.opacity(0.85), PasteTheme.panel, .black], startPoint: .topLeading, endPoint: .bottomTrailing))
                    VStack(alignment: .leading, spacing: 10) {
                        Text("SIDELOAD PARTY").font(.system(size: 11, weight: .black, design: .rounded)).tracking(2).foregroundStyle(.white.opacity(0.75))
                        Text("Без ПК.\nБез паники.").font(.system(size: 32, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                        Text("SideStore • LiveContainer • Signet").font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.8))
                    }.padding(22)
                }.frame(height: 190)

                HStack {
                    Text("ТВОИ ИНСТРУМЕНТЫ").font(.system(size: 11, weight: .bold, design: .rounded)).tracking(1.5).foregroundStyle(PasteTheme.muted)
                    Spacer()
                    Text("3 APP").font(.system(size: 10, weight: .bold)).foregroundStyle(PasteTheme.pink)
                }
                ForEach(apps) { app in appCard(app) }
                Button { selectedTab = 1 } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "dot.radiowaves.left.and.right")
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Настроить pairing").font(.system(size: 16, weight: .bold))
                            Text("Подготовка устройства и подписи").font(.system(size: 12)).foregroundStyle(PasteTheme.muted)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                    }.foregroundStyle(.white).padding(18).background(PasteTheme.panel, in: RoundedRectangle(cornerRadius: 20))
                }.buttonStyle(.plain)
                Text("Бесплатный Apple ID сохраняет стандартные лимиты Apple. Signet Paste их не обходит.")
                    .font(.system(size: 11)).foregroundStyle(PasteTheme.muted).padding(.horizontal, 4)
            }.padding(.horizontal, 18).padding(.bottom, 24)
        }
    }

    private func appCard(_ app: PasteApp) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 17).fill(LinearGradient(colors: [PasteTheme.purple, PasteTheme.pink.opacity(0.8)], startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: app.symbol).font(.system(size: 25, weight: .semibold)).foregroundStyle(.white)
            }.frame(width: 58, height: 58)
            VStack(alignment: .leading, spacing: 4) {
                Text(app.name).font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                Text(app.subtitle).font(.system(size: 11)).foregroundStyle(PasteTheme.muted)
            }
            Spacer(minLength: 4)
            Button("Открыть") { openURL(app.url) }.font(.system(size: 12, weight: .bold)).foregroundStyle(.white).padding(.horizontal, 13).padding(.vertical, 9).background(PasteTheme.purple, in: Capsule())
        }.padding(13).background(PasteTheme.panel.opacity(0.9), in: RoundedRectangle(cornerRadius: 22))
    }

    private var pairing: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Сопряжение устройства").font(.system(size: 23, weight: .bold, design: .rounded)).foregroundStyle(.white)
                Text("Pairing нужен SideStore для обновления подписи. Способ зависит от версии iOS и поддерживаемого метода.").font(.system(size: 14)).foregroundStyle(PasteTheme.muted)
                infoCard("iOS 27+", "Самостоятельное pairing доступно через поддерживаемую процедуру SideInstaller.", "checkmark.iphone")
                infoCard("iOS 17.4–26.x", "Для ряда версий нужен pairing-файл, подготовленный отдельно. Не обещаем установку без ПК там, где она не поддерживается.", "laptopcomputer")
                Button { openURL(URL(string: "https://github.com/FrizzleM/SideInstaller")!) } label: {
                    Label("Официальный SideInstaller", systemImage: "arrow.up.right").font(.system(size: 15, weight: .bold)).frame(maxWidth: .infinity).padding(16).background(PasteTheme.purple, in: RoundedRectangle(cornerRadius: 18))
                }.buttonStyle(.plain)
                Button { openURL(URL(string: "https://sidestore.io/#getting-started")!) } label: {
                    Label("Документация SideStore", systemImage: "book").font(.system(size: 15, weight: .semibold)).frame(maxWidth: .infinity).padding(16).background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 18))
                }.buttonStyle(.plain)
                Text("Pairing-движок пока не встроен: экран ведёт к официальным процедурам и не имитирует авторизацию Apple ID.").font(.system(size: 11)).foregroundStyle(PasteTheme.muted)
            }.padding(20)
        }
    }

    private func infoCard(_ title: String, _ detail: String, _ symbol: String) -> some View {
        HStack(alignment: .top, spacing: 13) {
            Image(systemName: symbol).font(.system(size: 22)).foregroundStyle(PasteTheme.pink).frame(width: 30)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
                Text(detail).font(.system(size: 12)).foregroundStyle(PasteTheme.muted)
            }
            Spacer()
        }.padding(17).background(PasteTheme.panel, in: RoundedRectangle(cornerRadius: 20))
    }

    private var library: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Открытые проекты").font(.system(size: 23, weight: .bold, design: .rounded)).foregroundStyle(.white)
                Text("Signet Paste объединяет оригинальные open-source проекты с сохранением авторства и лицензий.").font(.system(size: 13)).foregroundStyle(PasteTheme.muted)
                ForEach(apps) { app in
                    Button { openURL(app.url) } label: {
                        HStack { Text(app.name).font(.system(size: 16, weight: .semibold)); Spacer(); Image(systemName: "arrow.up.right") }
                            .foregroundStyle(.white).padding(17).background(PasteTheme.panel, in: RoundedRectangle(cornerRadius: 17))
                    }.buttonStyle(.plain)
                }
            }.padding(20)
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            tab("square.grid.2x2.fill", "Главная", 0)
            tab("dot.radiowaves.left.and.right", "Pairing", 1)
            tab("shippingbox.fill", "Проекты", 2)
        }.padding(8).background(.ultraThinMaterial, in: Capsule()).overlay(Capsule().stroke(.white.opacity(0.12), lineWidth: 1)).padding(.horizontal, 22).padding(.top, 8).padding(.bottom, 8)
    }

    private func tab(_ icon: String, _ title: String, _ index: Int) -> some View {
        Button { selectedTab = index } label: {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 17, weight: .semibold))
                Text(title).font(.system(size: 10, weight: .semibold))
            }.foregroundStyle(selectedTab == index ? PasteTheme.pink : PasteTheme.muted).frame(maxWidth: .infinity).padding(.vertical, 8).background { if selectedTab == index { Capsule().fill(.white.opacity(0.08)) } }
        }.buttonStyle(.plain)
    }
}


private struct InstallerAvatar: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(LinearGradient(colors: [PasteTheme.purple, PasteTheme.panel, .black], startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(.white.opacity(0.18), lineWidth: 1)
            Image(systemName: "arrow.down.to.line.compact")
                .font(.system(size: 23, weight: .black))
                .foregroundStyle(.white)
                .shadow(color: PasteTheme.pink.opacity(0.65), radius: 9)
            Image(systemName: "sparkle")
                .font(.system(size: 10, weight: .black))
                .foregroundStyle(PasteTheme.pink)
                .offset(x: 14, y: -14)
        }
        .frame(width: 48, height: 48)
        .accessibilityLabel("Signet Paste Installer")
    }
}
