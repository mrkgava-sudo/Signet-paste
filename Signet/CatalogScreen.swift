import SwiftUI

struct CatalogScreen: View {
    @StateObject private var catalog = GitHubCatalog()
    @State private var input = ""

    var body: some View {
        SignetScreen {
            SignetMasthead(title: "Каталог", subtitle: "GitHub-источники приложений")
            addPanel
            if !catalog.sources.isEmpty { sourcesPanel }
            if !catalog.message.isEmpty {
                SignetNotice(icon: "info.circle", tint: SignetTheme.muted, text: catalog.message)
            }
            if !catalog.apps.isEmpty { appsPanel }
            if !catalog.downloaded.isEmpty { downloadedPanel }
        }
        .tint(SignetTheme.accent)
        .onAppear { catalog.refreshDownloads() }
    }

    private var addPanel: some View {
        SignetPanel {
            VStack(alignment: .leading, spacing: 12) {
                SignetPanelTitle(title: "Новый источник", trailing: "GitHub")
                SignetInput(placeholder: "https://github.com/owner/repo", text: $input, mono: true, icon: "link")
                HStack(spacing: 8) {
                    Button {
                        catalog.add(input)
                        input = ""
                    } label: {
                        Label("Добавить", systemImage: "plus")
                    }
                    .buttonStyle(SignetChipButtonStyle())
                    Button {
                        Task { await catalog.loadAll() }
                    } label: {
                        Label(catalog.isLoading ? "Загрузка…" : "Обновить каталоги", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(SignetChipButtonStyle())
                    .disabled(catalog.isLoading)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var sourcesPanel: some View {
        SignetPanel {
            VStack(alignment: .leading, spacing: 12) {
                SignetPanelTitle(title: "Мои источники", trailing: "\(catalog.sources.count)")
                ForEach(Array(catalog.sources.enumerated()), id: \.offset) { index, source in
                    HStack(spacing: 12) {
                        Text(String(format: "%02d", index + 1))
                            .font(.signetDisplay(15, weight: .bold))
                            .foregroundStyle(SignetTheme.accent.opacity(0.85))
                        Text(source)
                            .font(.signetMono(11, weight: .medium))
                            .foregroundStyle(SignetTheme.text)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Button {
                            catalog.remove(source)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(SignetTheme.muted)
                                .frame(width: 30, height: 30)
                        }
                        .buttonStyle(SignetPressStyle())
                    }
                    if index < catalog.sources.count - 1 {
                        SignetDivider()
                    }
                }
            }
        }
    }

    private var appsPanel: some View {
        SignetPanel {
            VStack(alignment: .leading, spacing: 12) {
                SignetPanelTitle(title: "Приложения", trailing: "\(catalog.apps.count)", tint: SignetTheme.accent2)
                ForEach(Array(catalog.apps.enumerated()), id: \.offset) { index, app in
                    HStack(spacing: 12) {
                        SignetGlyph(symbol: "app.dashed", tint: SignetTheme.accent2, size: 38)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(app.name)
                                .font(.signetBody(14, weight: .semibold))
                                .foregroundStyle(SignetTheme.text)
                                .lineLimit(1)
                            Text("v\(app.version)\(app.description.isEmpty ? "" : " · \(app.description)")")
                                .font(.signetMono(10, weight: .medium))
                                .foregroundStyle(SignetTheme.muted)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        Button("Скачать") {
                            Task { await catalog.download(app) }
                        }
                        .buttonStyle(SignetChipButtonStyle())
                    }
                    if index < catalog.apps.count - 1 {
                        SignetDivider()
                    }
                }
            }
        }
    }

    private var downloadedPanel: some View {
        SignetPanel(tone: SignetTheme.green) {
            VStack(alignment: .leading, spacing: 10) {
                SignetPanelTitle(title: "Скачано", trailing: "\(catalog.downloaded.count)", tint: SignetTheme.green)
                ForEach(catalog.downloaded, id: \.self) { name in
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(SignetTheme.green)
                        Text(name)
                            .font(.signetMono(11, weight: .medium))
                            .foregroundStyle(SignetTheme.text)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }
}
