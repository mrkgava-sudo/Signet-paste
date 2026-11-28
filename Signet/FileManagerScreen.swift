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

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if directory.standardizedFileURL != root.standardizedFileURL {
                    Button { navigateToParent() } label: {
                        Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold)).foregroundStyle(Color.cyan)
                    }
                }
                Spacer()
                Text("Список файлов").font(.system(size: 21, weight: .bold)).foregroundStyle(.white)
                Spacer()
                Menu {
                    Button { showNewFolder = true } label: { Label("Новая папка", systemImage: "folder.badge.plus") }
                    Button { showImport = true } label: { Label("Импортировать", systemImage: "square.and.arrow.down") }
                    Button { zipCurrentFolder() } label: { Label("Упаковать текущую папку", systemImage: "archivebox") }
                    Button { navigateToRoot() } label: { Label("На главную", systemImage: "house") }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 19, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 46, height: 46).background(Color.white.opacity(0.12), in: Circle())
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 16)
            .background(Color(red: 0.07, green: 0.07, blue: 0.07))

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.white)
                TextField("Поиск", text: $search).foregroundStyle(.white).textInputAutocapitalization(.never)
            }
            .padding(.horizontal, 14).frame(height: 48)
            .background(Color(white: 0.18), in: RoundedRectangle(cornerRadius: 7))
            .padding(.horizontal, 14).padding(.vertical, 14)

            HStack {
                Text(directory.standardizedFileURL == root.standardizedFileURL ? "SIGNET FOLDER" : directory.lastPathComponent.uppercased())
                    .font(.system(size: 10, weight: .bold, design: .monospaced)).tracking(1)
                    .foregroundStyle(.white.opacity(0.55))
                Spacer()
                Text("\(visibleEntries.count) объектов").font(.system(size: 10)).foregroundStyle(.white.opacity(0.55))
            }.padding(.horizontal, 18).padding(.bottom, 7)

            if visibleEntries.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "folder").font(.system(size: 38)).foregroundStyle(.cyan)
                    Text(search.isEmpty ? "Папка пуста" : "Ничего не найдено").foregroundStyle(.white.opacity(0.7))
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(visibleEntries, id: \.standardizedFileURL) { url in
                        fileRow(url)
                            .listRowInsets(EdgeInsets(top: 0, leading: 18, bottom: 0, trailing: 18))
                            .listRowSeparatorTint(Color.white.opacity(0.2))
                            .listRowBackground(Color.black)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) { remove(url) } label: { Label("Удалить", systemImage: "trash") }
                                Button {
                                    selected = url
                                    prepareMove()
                                    showMove = true
                                } label: { Label("Переместить", systemImage: "folder") }.tint(.purple)
                                Button { selected = url; renameName = url.lastPathComponent; showRename = true } label: { Label("Переименовать", systemImage: "pencil") }.tint(.blue)
                            }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(Color.black)
            }
        }
        .background(Color.black.ignoresSafeArea())
        .animation(.easeInOut(duration: 0.3 / animationSpeed), value: directory)
        .simultaneousGesture(
            DragGesture(minimumDistance: 18, coordinateSpace: .local)
                .onEnded { value in
                    let horizontal = value.translation.width
                    let vertical = value.translation.height
                    guard value.startLocation.x <= 32,
                          horizontal >= 85,
                          abs(horizontal) > abs(vertical) * 1.35,
                          directory.standardizedFileURL != root.standardizedFileURL
                    else { return }
                    navigateToParent()
                }
        )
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
            Button("Отмена", role: .cancel) {}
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
        .sheet(isPresented: $showMove) {
            NavigationStack {
                List(folders, id: \.standardizedFileURL) { folder in
                    let title = folder.standardizedFileURL == root.standardizedFileURL
                        ? "SignetFolder / Корень"
                        : folder.path.replacingOccurrences(of: root.path + "/", with: "")
                    Button(title) { moveSelected(to: folder); showMove = false }
                }
                .navigationTitle("Переместить в")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { showMove = false } } }
            }
            .presentationDetents([.medium, .large])
        }
    }

    @ViewBuilder private func fileRow(_ url: URL) -> some View {
        let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
        HStack(spacing: 12) {
            Image(systemName: icon(for: url, isDirectory: isDirectory))
                .font(.system(size: 35, weight: .regular))
                .foregroundStyle(isDirectory ? Color.blue : iconColor(for: url))
                .frame(width: 54, height: 58)
            VStack(alignment: .leading, spacing: 4) {
                Text(url.lastPathComponent).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                Text(isDirectory ? "\(childCount(url)) Объект(ов)" : "\(fileSize(url))  \(modifiedDate(url))")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
            }
            Spacer(minLength: 4)
            Button { showInfoFor(url) } label: {
                Image(systemName: "info.circle").font(.system(size: 24)).foregroundStyle(.cyan)
            }.buttonStyle(.plain)
        }
        .frame(minHeight: 58).contentShape(Rectangle())
        .onTapGesture {
            if isDirectory { navigateInto(url) }
            else if url.pathExtension.lowercased() == "zip" { selected = url; unzipSelected() }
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
        guard directory.standardizedFileURL != root.standardizedFileURL else { return }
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
        // Keep a root archive inside SignetFolder so it remains visible in this file manager.
        // Subfolder archives stay beside the selected folder, as before.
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
                // The root ZIP is created inside the folder being archived; never add it to itself.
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
            guard let archive = Archive(url: selected, accessMode: .read) else { throw NSError(domain: "SignetArchive", code: 3, userInfo: [NSLocalizedDescriptionKey: "Некорректный ZIP-архив."]) }
            let target = uniqueURL(directory.appendingPathComponent(selected.deletingPathExtension().lastPathComponent, isDirectory: true))
            try fm.createDirectory(at: target, withIntermediateDirectories: true)
            let rootPath = target.standardizedFileURL.path + "/"
            for entry in archive {
                let destination = target.appendingPathComponent(entry.path).standardizedFileURL
                guard destination.path.hasPrefix(rootPath) else { throw NSError(domain: "SignetArchive", code: 4, userInfo: [NSLocalizedDescriptionKey: "В архиве обнаружен недопустимый путь."]) }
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
        let f = DateFormatter(); f.dateFormat = "dd/MM/yyyy"; return f.string(from: d)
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
        if isDirectory { return "folder.fill" }
        switch url.pathExtension.lowercased() {
        case "ipa": return "app.dashed"
        case "zip", "7z", "rar", "deb": return "archivebox.fill"
        case "dylib", "framework": return "shippingbox.fill"
        case "plist", "mobileprovision": return "doc.text.fill"
        default: return "doc.fill"
        }
    }
    private func iconColor(for url: URL) -> Color {
        switch url.pathExtension.lowercased() {
        case "ipa": return .white
        case "zip", "deb": return .orange
        default: return .cyan
        }
    }
    private func notify(_ text: String) { message = text; showMessage = true }
}
