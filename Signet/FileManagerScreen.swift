import SwiftUI
import UniformTypeIdentifiers
import ZIPFoundation

struct FileManagerScreen: View {
    @AppStorage("signet.animationSpeed") private var animationSpeed = 1.0
    @State private var directory: URL = SignetStorage.root
    @State private var entries: [URL] = []
    @State private var search = ""
    @State private var showImport = false
    @State private var showNewFolder = false
    @State private var folderName = ""
    @State private var selected: URL?
    @State private var renameName = ""
    @State private var showRename = false
    @State private var showInfo = false
    @State private var infoText = ""
    @State private var showMove = false
    @State private var folders: [URL] = []
    @State private var message = ""
    @State private var showMessage = false

    private var fm: FileManager { .default }
    private var visibleEntries: [URL] {
        entries.filter { search.isEmpty || $0.lastPathComponent.localizedCaseInsensitiveContains(search) }
    }
    private var root: URL { SignetStorage.root }
    private var isRoot: Bool { directory.standardizedFileURL == root.standardizedFileURL }
    private var relativePath: String {
        if isRoot { return "SignetFolder на устройстве" }
        let path = directory.path.replacingOccurrences(of: root.path + "/", with: "")
        return "SignetFolder / \(path)"
    }

    var body: some View {
        SignetScreen {
            SignetMasthead(
                title: isRoot ? "Файлы" : directory.lastPathComponent,
                subtitle: relativePath
            ) {
                Menu {
                    Button { showNewFolder = true } label: { Label("Новая папка", systemImage: "folder.badge.plus") }
                    Button { showImport = true } label: { Label("Импортировать", systemImage: "square.and.arrow.down") }
                    Button { zipCurrentFolder() } label: { Label("Упаковать в ZIP", systemImage: "archivebox") }
                    Button { navigateToRoot() } label: { Label("На главную", systemImage: "house") }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(SignetTheme.text)
                        .frame(width: 40, height: 40)
                        .background(SignetTheme.raised, in: Circle())
                        .overlay(Circle().strokeBorder(SignetTheme.line, lineWidth: 0.8))
                }
            }
            SignetInput(placeholder: "Поиск по папке", text: $search, icon: "magnifyingglass")
            if !isRoot {
                SignetPanel(padding: 12) {
                    Button { navigateToParent() } label: {
                        HStack(spacing: 12) {
                            SignetGlyph(symbol: "chevron.left", tint: SignetTheme.accent, size: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Наверх")
                                    .font(.signetBody(13.5, weight: .semibold))
                                    .foregroundStyle(SignetTheme.text)
                                Text(directory.deletingLastPathComponent().lastPathComponent)
                                    .font(.signetMono(10.5, weight: .medium))
                                    .foregroundStyle(SignetTheme.muted)
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SignetPressStyle())
                }
            }
            entriesPanel
        }
        .tint(SignetTheme.accent)
        .onAppear {
            try? SignetStorage.ensureStructure()
            directory = root
            refresh()
        }
        .background {
            SignetDocumentPicker(isPresented: $showImport, allowedContentTypes: [.item], allowsMultipleSelection: true) { urls in
                urls.forEach(importFile)
                refresh()
            }
        }
        .alert("Новая папка", isPresented: $showNewFolder) {
            TextField("Название", text: $folderName)
            Button("Создать") { createFolder() }
            Button("Отмена", role: .cancel) { folderName = "" }
        }
        .alert("Переименовать", isPresented: $showRename) {
            TextField("Новое имя", text: $renameName)
            Button("Сохранить") { renameSelected() }
            Button("Отмена", role: .cancel) {}
        }
        .alert("Информация", isPresented: $showInfo) {
            Button("ОК", role: .cancel) {}
        } message: { Text(infoText) }
        .alert("Signet", isPresented: $showMessage) {
            Button("ОК", role: .cancel) {}
        } message: { Text(message) }
        .sheet(isPresented: $showMove) { moveSheet }
    }

    private var entriesPanel: some View {
        SignetPanel {
            VStack(alignment: .leading, spacing: 12) {
                SignetPanelTitle(
                    title: isRoot ? "SignetFolder" : directory.lastPathComponent,
                    trailing: "\(visibleEntries.count)"
                )
                if visibleEntries.isEmpty {
                    VStack(spacing: 10) {
                        SignetGlyph(symbol: search.isEmpty ? "folder" : "magnifyingglass", tint: SignetTheme.accent, size: 50)
                        Text(search.isEmpty ? "Папка пуста" : "Ничего не найдено")
                            .font(.signetDisplay(17, weight: .bold))
                            .foregroundStyle(SignetTheme.text)
                        Text(search.isEmpty ? "Импортируй файлы или создай первую папку." : "Попробуй другой запрос.")
                            .font(.signetBody(12))
                            .foregroundStyle(SignetTheme.muted)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                } else {
                    ForEach(visibleEntries, id: \.standardizedFileURL) { url in
                        fileRow(url)
                        if url.standardizedFileURL != visibleEntries.last?.standardizedFileURL {
                            SignetDivider()
                        }
                    }
                }
            }
        }
    }

    private var moveSheet: some View {
        NavigationStack {
            SignetScreen(bottomInset: 24) {
                SignetPanel {
                    VStack(alignment: .leading, spacing: 12) {
                        SignetPanelTitle(title: "Куда переместить", trailing: "\(folders.count)")
                        ForEach(folders, id: \.standardizedFileURL) { folder in
                            let title = folder.standardizedFileURL == root.standardizedFileURL
                                ? "SignetFolder / Корень"
                                : folder.path.replacingOccurrences(of: root.path + "/", with: "")
                            Button {
                                moveSelected(to: folder)
                                showMove = false
                            } label: {
                                HStack(spacing: 12) {
                                    SignetGlyph(symbol: folder.standardizedFileURL == root.standardizedFileURL ? "house" : "folder", tint: SignetTheme.accent, size: 34)
                                    Text(title)
                                        .font(.signetMono(11, weight: .medium))
                                        .foregroundStyle(SignetTheme.text)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength: 0)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(SignetPressStyle())
                            if folder.standardizedFileURL != folders.last?.standardizedFileURL {
                                SignetDivider()
                            }
                        }
                    }
                }
            }
            .navigationTitle("Переместить в")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Отмена") { showMove = false }
                        .foregroundStyle(SignetTheme.muted)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark)
    }

    @ViewBuilder private func fileRow(_ url: URL) -> some View {
        let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
        HStack(spacing: 12) {
            SignetGlyph(symbol: icon(for: url, isDirectory: isDirectory), tint: iconColor(for: url, isDirectory: isDirectory), size: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text(url.lastPathComponent)
                    .font(.signetMono(11, weight: .semibold))
                    .foregroundStyle(SignetTheme.text)
                    .lineLimit(1)
                Text(isDirectory ? "\(childCount(url)) объектов" : "\(fileSize(url)) · \(modifiedDate(url))")
                    .font(.signetBody(11))
                    .foregroundStyle(SignetTheme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Button { showInfoFor(url) } label: {
                Image(systemName: "info.circle")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(SignetTheme.accent.opacity(0.85))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if isDirectory { navigateInto(url) }
            else if url.pathExtension.lowercased() == "zip" {
                selected = url
                unzipSelected()
            }
        }
        .contextMenu {
            if isDirectory {
                Button { navigateInto(url) } label: { Label("Открыть", systemImage: "folder") }
                Button { zip(url) } label: { Label("Упаковать в ZIP", systemImage: "archivebox") }
            } else if url.pathExtension.lowercased() == "zip" {
                Button { selected = url; unzipSelected() } label: { Label("Распаковать", systemImage: "archivebox") }
            }
            Button { selected = url; renameName = url.lastPathComponent; showRename = true } label: { Label("Переименовать", systemImage: "pencil") }
            Button { selected = url; prepareMove(); showMove = true } label: { Label("Переместить", systemImage: "folder") }
            ShareLink(item: url) { Label("Поделиться / экспортировать", systemImage: "square.and.arrow.up") }
            Button(role: .destructive) { remove(url) } label: { Label("Удалить", systemImage: "trash") }
        }
    }

    private func navigateInto(_ url: URL) {
        withAnimation(.easeInOut(duration: 0.3 / animationSpeed)) {
            directory = url
            refresh()
        }
    }

    private func navigateToParent() {
        guard !isRoot else { return }
        withAnimation(.easeInOut(duration: 0.3 / animationSpeed)) {
            directory = directory.deletingLastPathComponent()
            refresh()
        }
    }

    private func navigateToRoot() {
        withAnimation(.easeInOut(duration: 0.3 / animationSpeed)) {
            directory = root
            refresh()
        }
    }

    private func refresh() {
        entries = ((try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey], options: [.skipsHiddenFiles])) ?? [])
            .sorted {
                let a = (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                let b = (try? $1.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                if a != b { return a }
                return $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending
            }
    }

    private func importFile(_ source: URL) {
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        let destination = uniqueURL(directory.appendingPathComponent(source.lastPathComponent))
        do { try fm.copyItem(at: source, to: destination) } catch { notify(error.localizedDescription) }
    }

    private func createFolder() {
        let name = folderName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        do { try fm.createDirectory(at: directory.appendingPathComponent(name, isDirectory: true), withIntermediateDirectories: false); folderName = ""; refresh() }
        catch { notify(error.localizedDescription) }
    }

    private func renameSelected() {
        guard let selected else { return }
        let name = renameName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        do { try fm.moveItem(at: selected, to: uniqueURL(directory.appendingPathComponent(name))); refresh() }
        catch { notify(error.localizedDescription) }
    }

    private func prepareMove() {
        var destinations = [root]
        if let enumerator = fm.enumerator(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) {
            for case let url as URL in enumerator {
                let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                guard isDirectory else { continue }
                if let selected, selected.hasDirectoryPath,
                   url.standardizedFileURL.path.hasPrefix(selected.standardizedFileURL.path + "/") {
                    enumerator.skipDescendants()
                    continue
                }
                destinations.append(url)
            }
        }
        folders = destinations
    }

    private func moveSelected(to folder: URL) {
        guard let selected else { return }
        do { try fm.moveItem(at: selected, to: uniqueURL(folder.appendingPathComponent(selected.lastPathComponent))); refresh() }
        catch { notify(error.localizedDescription) }
    }

    private func remove(_ url: URL) {
        do { try fm.removeItem(at: url); refresh() } catch { notify(error.localizedDescription) }
    }

    private func zipCurrentFolder() { zip(directory) }

    private func zip(_ folder: URL) {
        let isRootFolder = folder.standardizedFileURL == root.standardizedFileURL
        let outputDirectory = isRootFolder ? folder : folder.deletingLastPathComponent()
        let output = uniqueURL(outputDirectory.appendingPathComponent(folder.lastPathComponent + ".zip"))
        do {
            guard let archive = Archive(url: output, accessMode: .create) else {
                throw NSError(domain: "SignetArchive", code: 1, userInfo: [NSLocalizedDescriptionKey: "Не удалось создать ZIP."])
            }
            let base = folder.deletingLastPathComponent().standardizedFileURL
            guard let enumerator = fm.enumerator(
                at: folder,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else {
                throw NSError(domain: "SignetArchive", code: 2, userInfo: [NSLocalizedDescriptionKey: "Не удалось прочитать папку."])
            }
            for case let file as URL in enumerator {
                if file.standardizedFileURL == output.standardizedFileURL { continue }
                let values = try file.resourceValues(forKeys: [.isDirectoryKey])
                if values.isDirectory == true { continue }
                let filePath = file.standardizedFileURL.path
                let basePath = base.path.hasSuffix("/") ? base.path : base.path + "/"
                guard filePath.hasPrefix(basePath) else { continue }
                let path = String(filePath.dropFirst(basePath.count))
                try archive.addEntry(with: path, fileURL: file, compressionMethod: .deflate)
            }
            notify("Архив создан: \(output.lastPathComponent)")
            refresh()
        } catch {
            try? fm.removeItem(at: output)
            notify(error.localizedDescription)
        }
    }

    private func unzipSelected() {
        guard let selected else { return }
        do {
            guard let archive = Archive(url: selected, accessMode: .read) else {
                throw NSError(domain: "SignetArchive", code: 3, userInfo: [NSLocalizedDescriptionKey: "Некорректный ZIP-архив."])
            }
            let target = uniqueURL(directory.appendingPathComponent(selected.deletingPathExtension().lastPathComponent, isDirectory: true))
            try fm.createDirectory(at: target, withIntermediateDirectories: true)
            let rootPath = target.standardizedFileURL.path + "/"
            for entry in archive {
                let destination = target.appendingPathComponent(entry.path).standardizedFileURL
                guard destination.path.hasPrefix(rootPath) else {
                    throw NSError(domain: "SignetArchive", code: 4, userInfo: [NSLocalizedDescriptionKey: "В архиве обнаружен недопустимый путь."])
                }
                try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                _ = try archive.extract(entry, to: destination)
            }
            notify("Распаковка завершена.")
            refresh()
        } catch { notify(error.localizedDescription) }
    }

    private func showInfoFor(_ url: URL) {
        let v = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey, .creationDateKey])
        infoText = "Имя: \(url.lastPathComponent)\nТип: \((v?.isDirectory ?? false) ? "Папка" : url.pathExtension.uppercased())\nРазмер: \(fileSize(url))\nИзменён: \(modifiedDate(url))\nПуть: \(url.path)"
        showInfo = true
    }

    private func childCount(_ url: URL) -> Int { (try? fm.contentsOfDirectory(atPath: url.path).count) ?? 0 }

    private func fileSize(_ url: URL) -> String {
        let n = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        return ByteCountFormatter.string(fromByteCount: n, countStyle: .file)
    }

    private func modifiedDate(_ url: URL) -> String {
        let d = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? nil
        guard let d else { return "—" }
        let f = DateFormatter(); f.dateFormat = "dd.MM.yyyy"; return f.string(from: d)
    }

    private func uniqueURL(_ url: URL) -> URL {
        guard fm.fileExists(atPath: url.path) else { return url }
        let ext = url.pathExtension
        let stem = url.deletingPathExtension().lastPathComponent
        for n in 2...999 {
            let name = ext.isEmpty ? "\(stem) (\(n))" : "\(stem) (\(n)).\(ext)"
            let candidate = url.deletingLastPathComponent().appendingPathComponent(name)
            if !fm.fileExists(atPath: candidate.path) { return candidate }
        }
        return url.appendingPathExtension(UUID().uuidString)
    }

    private func icon(for url: URL, isDirectory: Bool) -> String {
        if isDirectory { return "folder" }
        switch url.pathExtension.lowercased() {
        case "ipa": return "app.dashed"
        case "zip", "7z", "rar", "deb": return "archivebox"
        case "dylib", "framework": return "shippingbox"
        case "plist", "mobileprovision": return "doc.text"
        default: return "doc"
        }
    }

    private func iconColor(for url: URL, isDirectory: Bool) -> Color {
        if isDirectory { return SignetTheme.accent }
        switch url.pathExtension.lowercased() {
        case "ipa": return SignetTheme.accent2
        case "zip", "deb": return SignetTheme.amber
        default: return SignetTheme.green
        }
    }

    private func notify(_ text: String) { message = text; showMessage = true }
}
