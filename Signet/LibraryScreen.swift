import SwiftUI
import UIKit

struct Library: View {
    @State private var files: [URL] = []
    @State private var showImport = false
    @State private var icons: [String: UIImage] = [:]

    var body: some View {
        SignetScreen {
            SignetMasthead(title: "Библиотека", subtitle: "Импорт IPA и редактор приложений")
            importPanel
            if files.isEmpty {
                emptyPanel
            } else {
                filesPanel
            }
        }
        .tint(SignetTheme.accent)
        .navigationDestination(for: URL.self) { url in
            IPAToolsScreen(ipaURL: url)
        }
        .onAppear(perform: refresh)
        .background {
            SignetDocumentPicker(isPresented: $showImport, allowedContentTypes: [.ipaArchive, .archive, .item], allowsMultipleSelection: false) { urls in
                guard let url = urls.first else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                do {
                    try SignetStorage.ensureStructure()
                    let destination = SignetStorage.folder(SignetStorage.unsignedApps).appendingPathComponent(url.lastPathComponent)
                    if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
                    try FileManager.default.copyItem(at: url, to: destination)
                    refresh()
                } catch {
                    // Ignore failed imports; the list simply stays unchanged.
                }
            }
        }
    }

    private var importPanel: some View {
        SignetPanel {
            Button { showImport = true } label: {
                HStack(spacing: 12) {
                    SignetGlyph(symbol: "plus", tint: SignetTheme.accent, size: 40, solid: true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Добавить IPA")
                            .font(.signetBody(14, weight: .semibold))
                            .foregroundStyle(SignetTheme.text)
                        Text("Импорт .ipa из приложения «Файлы»")
                            .font(.signetMono(10.5, weight: .medium))
                            .foregroundStyle(SignetTheme.muted)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(SignetTheme.faint)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(SignetPressStyle())
        }
    }

    private var emptyPanel: some View {
        SignetPanel(padding: 22) {
            VStack(spacing: 10) {
                SignetGlyph(symbol: "square.stack.3d.up", tint: SignetTheme.accent, size: 54)
                Text("Библиотека пока пуста")
                    .font(.signetDisplay(19, weight: .bold))
                    .foregroundStyle(SignetTheme.text)
                Text("Импортированные IPA появятся здесь.")
                    .font(.signetBody(12.5))
                    .foregroundStyle(SignetTheme.muted)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var filesPanel: some View {
        SignetPanel {
            VStack(alignment: .leading, spacing: 12) {
                SignetPanelTitle(title: "Мои IPA", trailing: "\(files.count)")
                ForEach(files, id: \.path) { file in
                    NavigationLink(value: file) {
                        HStack(spacing: 12) {
                            iconView(for: file)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(file.lastPathComponent)
                                    .font(.signetMono(11, weight: .semibold))
                                    .foregroundStyle(SignetTheme.text)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                Text(Self.sizeText(file))
                                    .font(.signetBody(11.5))
                                    .foregroundStyle(SignetTheme.muted)
                            }
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(SignetTheme.faint)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SignetPressStyle())
                    if file.path != files.last?.path {
                        SignetDivider()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func iconView(for file: URL) -> some View {
        if let image = icons[file.path] {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(SignetTheme.line, lineWidth: 0.8))
        } else {
            SignetGlyph(symbol: "app.dashed", tint: SignetTheme.accent, size: 44)
        }
    }

    private func refresh() {
        try? SignetStorage.ensureStructure()
        files = (SignetStorage.contents(of: SignetStorage.unsignedApps) + SignetStorage.contents(of: SignetStorage.signedApps))
            .filter { $0.pathExtension.lowercased() == "ipa" }
        for file in files where icons[file.path] == nil {
            let url = file
            Task.detached(priority: .utility) {
                guard let data = KSignIPA.iconData(url), let image = UIImage(data: data) else { return }
                DispatchQueue.main.async {
                    icons[url.path] = image
                }
            }
        }
    }

    private static func sizeText(_ url: URL) -> String {
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
