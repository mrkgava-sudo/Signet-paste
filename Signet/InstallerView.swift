import SwiftUI

private struct InstallerApp: Identifiable {
    let id: String
    let name: String
    let detail: String
    let iconURL: URL?
    let symbol: String
    let tint: Color
    let url: URL
}

struct InstallerView: View {
    @Environment(\\.openURL) private var openURL
    @State private var selectedTab = 0

    private let apps: [InstallerApp] = [
        InstallerApp(
            id: "sidestore",
            name: "SideStore",
            detail: "Подпись и обновление приложений",
            iconURL: URL(string: "https://raw.githubusercontent.com/SideStore/SideStore/main/AltStore/Resources/Icons.xcassets/AppIcon.appiconset/1024.png"),
            symbol: "arrow.triangle.2.circlepath",
            tint: .blue,
            url: URL(string: "https://github.com/SideStore/SideStore/releases")!
        ),
        InstallerApp(
            id: "livecontainer",
            name: "LiveContainer",
            detail: "Запуск приложений в контейнере",
            iconURL: URL(string: "https://raw.githubusercontent.com/LiveContainer/LiveContainer/main/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon1024.png"),
            symbol: "square.stack.3d.up.fill",
            tint: .indigo,
            url: URL(string: "https://github.com/LiveContainer/LiveContainer/releases")!
        ),
        InstallerApp(
            id: "signet",
            name: "Signet",
            detail: "IPA-сигнер",
            iconURL: nil,
            symbol: "signature",
            tint: .blue,
            url: URL(string: "https://github.com/mrkgava-sudo/iOS-signer/releases")!
        )
    ]

    var body: some View {
        TabView(selection: $selectedTab) {
            home
                .tabItem { Label("Главная", systemImage: "house") }
                .tag(0)
            pairing
                .tabItem { Label("Pairing", systemImage: "iphone.gen3.radiowaves.left.and.right") }
                .tag(1)
            projects
                .tabItem { Label("Проекты", systemImage: "square.grid.2x2") }
                .tag(2)
        }
        .tint(.blue)
        .preferredColorScheme(.light)
    }

    private var home: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("SIGNET PASTE", systemImage: "shippingbox")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text("Установщик приложений")
                            .font(.title2.weight(.bold))
                        Text("SideStore, LiveContainer и Signet в одном месте.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 8)
                }

                Section("Приложения") {
                    ForEach(apps) { app in
                        Button {
                            openURL(app.url)
                        } label: {
                            HStack(spacing: 12) {
                                AppIconView(app: app)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(app.name)
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(app.detail)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "arrow.up.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }

                Section {
                    NavigationLink {
                        pairing
                    } label: {
                        Label("Настроить pairing", systemImage: "iphone.gen3.radiowaves.left.and.right")
                    }
                }

                Section {
                    Label("Стандартные ограничения Apple ID сохраняются.", systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Installer")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Image(systemName: "shippingbox.fill")
                        .foregroundStyle(.blue)
                        .accessibilityLabel("Signet Paste Installer")
                }
            }
        }
    }

    private var pairing: some View {
        NavigationStack {
            List {
                Section {
                    Label {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Pairing устройства")
                                .font(.headline)
                            Text("Нужен для поддерживаемых сценариев установки и обновления.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "iphone.gen3.radiowaves.left.and.right")
                            .foregroundStyle(.blue)
                    }
                    .padding(.vertical, 4)
                }

                Section("Совместимость") {
                    LabeledContent("iOS 27+", value: "Self-pairing в поддерживаемом workflow")
                    LabeledContent("iOS 17.4–26.x", value: "Может потребоваться pairing-файл")
                }

                Section("Официальные инструкции") {
                    Link(destination: URL(string: "https://github.com/FrizzleM/SideInstaller")!) {
                        Label("SideInstaller", systemImage: "arrow.up.right")
                    }
                    Link(destination: URL(string: "https://sidestore.io/#getting-started")!) {
                        Label("SideStore", systemImage: "book")
                    }
                }

                Section {
                    Text("Импорт и создание pairing-файла ещё не подключены к этому приложению. Этот экран не выполняет pairing.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Pairing")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var projects: some View {
        NavigationStack {
            List {
                Section("Исходные проекты") {
                    ForEach(apps) { app in
                        Button {
                            openURL(app.url)
                        } label: {
                            HStack {
                                AppIconView(app: app)
                                Text(app.name).foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: "arrow.up.right").foregroundStyle(.tertiary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    Link("SideInstaller by FrizzleM", destination: URL(string: "https://github.com/FrizzleM/SideInstaller")!)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Проекты")
        }
    }
}

private struct AppIconView: View {
    let app: InstallerApp

    var body: some View {
        Group {
            if let url = app.iconURL {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        fallback
                    }
                }
            } else {
                fallback
            }
        }
        .frame(width: 48, height: 48)
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 0.7)
        }
    }

    private var fallback: some View {
        RoundedRectangle(cornerRadius: 11, style: .continuous)
            .fill(app.tint.opacity(0.12))
            .overlay {
                Image(systemName: app.symbol)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(app.tint)
            }
    }
}
