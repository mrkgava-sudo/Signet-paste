import SwiftUI
import UIKit
import UniformTypeIdentifiers
import ZIPFoundation

/// Unpacks an IPA into SignetFolder, lets the user customize Info.plist and
/// bundle contents, then repacks it as a new IPA ready for signing.
struct IPAToolsScreen: View {
    let ipaURL: URL

    @State private var workspace: URL?
    @State private var appBundle: URL?
    @State private var entries: [URL] = []
    @State private var bundleID = ""
    @State private var appName = ""
    @State private var appVersion = ""
    @State private var minOS = ""
    @State private var removePlugIns = false
    @State private var removeWatch = false
    @State private var stripSupportedDevices = false
    @State private var stripURLSchemes = false
    @State private var enableFileSharing = false
    @State private var busy = false
    @State private var status = "Распакуй IPA, чтобы изменить Info.plist и файлы приложения."
    @State private var isError = false
    @State private var packedURL: URL?
    @State private var showAddFiles = false
    @State private var appIcon: UIImage?

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    if let appIcon {
                        Image(uiImage: appIcon)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 54, height: 54)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .strokeBorder(SignetStyle.line.opacity(0.4), lineWidth: 0.5)
                            )
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .fill(LinearGradient(colors: [SignetStyle.purple, SignetStyle.pink], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 54, height: 54)
                            Image(systemName: "shippingbox.and.arrow.backward.fill")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(.white)
                        }
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(ipaURL.lastPathComponent).font(.headline).foregroundStyle(SignetStyle.text).lineLimit(2)
                        Text(fileSizeText(ipaURL)).font(.caption).foregroundStyle(SignetStyle.muted)
                    }
                    Spacer(minLength: 8)
                    if let packedURL {
                        Image(systemName: "checkmark.seal.fill").foregroundStyle(SignetStyle.green)
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                if appBundle == nil {
                    Button {
                        unpack()
                    } label: {
                        Label(busy ? "Распаковка…" : "Распаковать IPA", systemImage: "arrow.down.bin")
                    }
                    .disabled(busy)
                } else {
                    Button {
                        pack()
                    } label: {
                        Label(busy ? "Упаковка…" : "Упаковать в IPA", systemImage: "archivebox.fill")
                    }
                    .disabled(busy)
                    if let packedURL {
                        HStack(spacing: 10) {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(SignetStyle.green)
                            Text(packedURL.lastPathComponent).font(.footnote.weight(.semibold)).lineLimit(2)
                        }
                        ShareLink(item: packedURL) {
                            Label("Поделиться IPA", systemImage: "square.and.arrow.up")
                        }
                    }
                }
                HStack(spacing: 8) {
                    if busy { ProgressView() }
                    Text(status)
                        .font(.footnote)
                        .foregroundStyle(isError ? SignetStyle.red : SignetStyle.muted)
                }
            } header: {
                Text("Распаковка и упаковка")
            } footer: {
                Text("После упаковки файл попадёт в «Unsigned Apps» и его можно выбрать на вкладке «Подпись».")
            }

            if appBundle != nil {
                Section {
                    TextField("Bundle ID", text: $bundleID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(.subheadline, design: .monospaced))
                    TextField("Название приложения", text: $appName)
                    TextField("Версия", text: $appVersion)
                    TextField("Минимальная iOS", text: $minOS)
                } header: {
                    Text("Info.plist")
                }

                Section {
                    Toggle("Удалить плагины приложения (PlugIns)", isOn: $removePlugIns)
                    Toggle("Удалить приложение часов (Watch)", isOn: $removeWatch)
                    Toggle("Удалить UISupportedDevices", isOn: $stripSupportedDevices)
                    Toggle("Удалить URL-схемы", isOn: $stripURLSchemes)
                    Toggle("Доступ к файлам (Files)", isOn: $enableFileSharing)
                    Button {
                        applyChanges()
                    } label: {
                        Label(busy ? "Применяю…" : "Применить изменения", systemImage: "checkmark.circle.fill")
                    }
                    .disabled(busy)
                } header: {
                    Text("Кастомизация")
                } footer: {
                    Text("Изменения применяются к распакованному приложению. После этого упакуй IPA заново.")
                }

                Section {
                    Button { showAddFiles = true } label: {
                        Label("Добавить файлы в бандл", systemImage: "plus.circle.fill")
                    }
                    .disabled(busy)
                    if entries.isEmpty {
                        Text("Содержимое бандла не найдено").foregroundStyle(SignetStyle.muted)
                    } else {
                        ForEach(entries, id: \.path) { url in bundleRow(url) }
                    }
                } header: {
                    Text("Файлы приложения")
                } footer: {
                    Text("Файлы копируются в корень .app. Свайпом можно удалить лишнее.")
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(SignetStyle.background)
        .tint(SignetStyle.purple)
        .navigationTitle("IPA редактор")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: loadIcon)
        .fileImporter(isPresented: $showAddFiles, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                addFiles(urls)
            }
        }
    }

    private func bundleRow(_ url: URL) -> some View {
        let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
        let ext = url.pathExtension.lowercased()
        let icon: String = isDirectory ? "folder.fill" : (ext == "dylib" ? "shippingbox.fill" : (ext == "plist" ? "doc.text.fill" : "doc.fill"))
        return HStack(spacing: 12) {
            SignetRowIcon(name: icon, tint: isDirectory ? SignetStyle.purple : SignetStyle.pink)
            VStack(alignment: .leading, spacing: 2) {
                Text(url.lastPathComponent).font(.subheadline.weight(.semibold)).foregroundStyle(SignetStyle.text).lineLimit(1)
                Text(isDirectory ? "\(childCount(url)) объектов" : fileSizeText(url))
                    .font(.caption).foregroundStyle(SignetStyle.muted)
            }
            Spacer(minLength: 8)
            Button(role: .destructive) {
                delete(url)
            } label: {
                Image(systemName: "trash").foregroundStyle(SignetStyle.red)
            }
            .buttonStyle(.borderless)
        }
    }

    private func unpack() {
        busy = true
        isError = false
        packedURL = nil
        status = "Распаковка IPA…"
        let source = ipaURL
        Task.detached(priority: .userInitiated) {
            do {
                try SignetStorage.ensureStructure()
                let folderName = source.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "/", with: "-")
                let workspace = SignetStorage.folder(SignetStorage.ipaWorkspace).appendingPathComponent(folderName, isDirectory: true)
                let fm = FileManager.default
                if fm.fileExists(atPath: workspace.path) { try fm.removeItem(at: workspace) }
                try fm.createDirectory(at: workspace, withIntermediateDirectories: true)
                try Self.extract(source, to: workspace)
                let payload = workspace.appendingPathComponent("Payload", isDirectory: true)
                let apps = ((try? fm.contentsOfDirectory(at: payload, includingPropertiesForKeys: [.isDirectoryKey])) ?? [])
                    .filter { $0.pathExtension.lowercased() == "app" }
                guard let app = apps.first else {
                    throw NSError(domain: "IPATools", code: 1, userInfo: [NSLocalizedDescriptionKey: "В архиве не найден Payload/*.app."])
                }
                guard let plist = Self.readPlist(app.appendingPathComponent("Info.plist")) else {
                    throw NSError(domain: "IPATools", code: 2, userInfo: [NSLocalizedDescriptionKey: "Не удалось прочитать Info.plist приложения."])
                }
                let fields = (
                    bundleID: (plist["CFBundleIdentifier"] as? String) ?? "",
                    name: (plist["CFBundleDisplayName"] as? String) ?? (plist["CFBundleName"] as? String) ?? "",
                    version: (plist["CFBundleShortVersionString"] as? String) ?? (plist["CFBundleVersion"] as? String) ?? "",
                    minOS: (plist["MinimumOSVersion"] as? String) ?? ""
                )
                let rootEntries = Self.sortedEntries(app)
                DispatchQueue.main.async {
                    self.workspace = workspace
                    self.appBundle = app
                    self.bundleID = fields.bundleID
                    self.appName = fields.name
                    self.appVersion = fields.version
                    self.minOS = fields.minOS
                    self.entries = rootEntries
                    self.busy = false
                    self.status = "IPA распакован: \(fields.bundleID.isEmpty ? app.lastPathComponent : fields.bundleID)"
                    self.isError = false
                }
            } catch {
                DispatchQueue.main.async {
                    self.busy = false
                    self.isError = true
                    self.status = "Ошибка распаковки: \(error.localizedDescription)"
                }
            }
        }
    }

    private func applyChanges() {
        guard let appBundle else { return }
        busy = true
        isError = false
        let newID = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        let newName = appName.trimmingCharacters(in: .whitespacesAndNewlines)
        let newVersion = appVersion.trimmingCharacters(in: .whitespacesAndNewlines)
        let newMinOS = minOS.trimmingCharacters(in: .whitespacesAndNewlines)
        let shouldRemovePlugIns = removePlugIns
        let shouldRemoveWatch = removeWatch
        let shouldStripSupportedDevices = stripSupportedDevices
        let shouldStripURLSchemes = stripURLSchemes
        let shouldEnableFileSharing = enableFileSharing
        Task.detached(priority: .userInitiated) {
            do {
                let fm = FileManager.default
                let plistURL = appBundle.appendingPathComponent("Info.plist")
                guard let data = try? Data(contentsOf: plistURL),
                      var plist = (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? [String: Any] else {
                    throw NSError(domain: "IPATools", code: 3, userInfo: [NSLocalizedDescriptionKey: "Info.plist не читается."])
                }
                let oldID = (plist["CFBundleIdentifier"] as? String) ?? ""
                if !newID.isEmpty, newID != oldID {
                    plist["CFBundleIdentifier"] = newID
                    try Self.rebaseNestedIdentifiers(in: appBundle, oldRoot: oldID, newRoot: newID)
                }
                if !newName.isEmpty {
                    plist["CFBundleDisplayName"] = newName
                    plist["CFBundleName"] = newName
                }
                if !newVersion.isEmpty {
                    plist["CFBundleShortVersionString"] = newVersion
                    plist["CFBundleVersion"] = newVersion
                }
                if !newMinOS.isEmpty { plist["MinimumOSVersion"] = newMinOS }
                if shouldStripSupportedDevices { plist.removeValue(forKey: "UISupportedDevices") }
                if shouldStripURLSchemes { plist.removeValue(forKey: "CFBundleURLTypes") }
                if shouldEnableFileSharing {
                    plist["UIFileSharingEnabled"] = true
                    plist["LSSupportsOpeningDocumentsInPlace"] = true
                }
                let output = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
                try output.write(to: plistURL, options: .atomic)
                if shouldRemovePlugIns {
                    let plugins = appBundle.appendingPathComponent("PlugIns", isDirectory: true)
                    if fm.fileExists(atPath: plugins.path) { try fm.removeItem(at: plugins) }
                }
                if shouldRemoveWatch {
                    let watch = appBundle.appendingPathComponent("Watch", isDirectory: true)
                    if fm.fileExists(atPath: watch.path) { try fm.removeItem(at: watch) }
                    let placeholder = appBundle.appendingPathComponent("com.apple.WatchPlaceholder", isDirectory: true)
                    if fm.fileExists(atPath: placeholder.path) { try fm.removeItem(at: placeholder) }
                }
                let rootEntries = Self.sortedEntries(appBundle)
                DispatchQueue.main.async {
                    self.entries = rootEntries
                    self.removePlugIns = false
                    self.removeWatch = false
                    self.stripSupportedDevices = false
                    self.stripURLSchemes = false
                    self.enableFileSharing = false
                    self.busy = false
                    self.isError = false
                    self.status = "Изменения применены к \(newID.isEmpty ? appBundle.lastPathComponent : newID)."
                }
            } catch {
                DispatchQueue.main.async {
                    self.busy = false
                    self.isError = true
                    self.status = "Ошибка применения: \(error.localizedDescription)"
                }
            }
        }
    }

    private func addFiles(_ urls: [URL]) {
        guard let appBundle, !urls.isEmpty else { return }
        let fm = FileManager.default
        var added = 0
        for source in urls {
            let access = source.startAccessingSecurityScopedResource()
            defer { if access { source.stopAccessingSecurityScopedResource() } }
            let destination = appBundle.appendingPathComponent(source.lastPathComponent)
            do {
                if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
                try fm.copyItem(at: source, to: destination)
                added += 1
            } catch {
                isError = true
                status = "Не удалось добавить \(source.lastPathComponent): \(error.localizedDescription)"
            }
        }
        entries = Self.sortedEntries(appBundle)
        if added > 0, !isError {
            status = "Добавлено файлов: \(added)."
        }
    }

    private func delete(_ url: URL) {
        guard let appBundle else { return }
        do {
            try FileManager.default.removeItem(at: url)
            entries = Self.sortedEntries(appBundle)
            status = "Удалено: \(url.lastPathComponent)."
            isError = false
        } catch {
            isError = true
            status = "Не удалось удалить: \(error.localizedDescription)"
        }
    }

    private func pack() {
        guard let workspace else { return }
        busy = true
        isError = false
        status = "Упаковка IPA…"
        let baseName = ipaURL.deletingPathExtension().lastPathComponent
        Task.detached(priority: .userInitiated) {
            do {
                let fm = FileManager.default
                let outputFolder = SignetStorage.folder(SignetStorage.unsignedApps)
                try fm.createDirectory(at: outputFolder, withIntermediateDirectories: true)
                let output = outputFolder.appendingPathComponent(baseName + "-custom.ipa")
                if fm.fileExists(atPath: output.path) { try fm.removeItem(at: output) }
                guard let archive = Archive(url: output, accessMode: .create) else {
                    throw NSError(domain: "IPATools", code: 4, userInfo: [NSLocalizedDescriptionKey: "Не удалось создать IPA."])
                }
                let basePath = workspace.path + "/"
                guard let enumerator = fm.enumerator(at: workspace, includingPropertiesForKeys: [.isDirectoryKey], options: []) else {
                    throw NSError(domain: "IPATools", code: 5, userInfo: [NSLocalizedDescriptionKey: "Не удалось прочитать распакованный IPA."])
                }
                for case let fileURL as URL in enumerator {
                    let values = try fileURL.resourceValues(forKeys: [.isDirectoryKey])
                    if values.isDirectory == true { continue }
                    let path = fileURL.path
                    guard path.hasPrefix(basePath) else { continue }
                    let relative = String(path.dropFirst(basePath.count))
                    guard relative.hasPrefix("Payload/"), !relative.isEmpty else { continue }
                    try archive.addEntry(with: relative, fileURL: fileURL, compressionMethod: .deflate)
                }
                DispatchQueue.main.async {
                    self.busy = false
                    self.packedURL = output
                    self.isError = false
                    self.status = "IPA упакован: \(output.lastPathComponent)"
                }
            } catch {
                DispatchQueue.main.async {
                    self.busy = false
                    self.isError = true
                    self.status = "Ошибка упаковки: \(error.localizedDescription)"
                }
            }
        }
    }

    private func childCount(_ url: URL) -> Int {
        (try? FileManager.default.contentsOfDirectory(atPath: url.path).count) ?? 0
    }

    private func loadIcon() {
        let url = ipaURL
        Task.detached(priority: .utility) {
            let data = KSignIPA.iconData(url)
            guard let data, let image = UIImage(data: data) else { return }
            DispatchQueue.main.async {
                self.appIcon = image
            }
        }
    }

    private func fileSizeText(_ url: URL) -> String {
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private static func sortedEntries(_ app: URL) -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: app, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
        return urls.sorted {
            let a = (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            let b = (try? $1.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if a != b { return a }
            return $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending
        }
    }

    private static func extract(_ source: URL, to root: URL) throws {
        let fm = FileManager.default
        guard let input = Archive(url: source, accessMode: .read) else {
            throw NSError(domain: "IPATools", code: 6, userInfo: [NSLocalizedDescriptionKey: "Не удалось открыть IPA как ZIP-архив."])
        }
        let entries = Array(input)
        var directoryPaths = Set<String>()
        var validated: [(index: Int, components: [String])] = []
        for (index, entry) in entries.enumerated() {
            let rawPath = entry.path
            let components = rawPath.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
            guard !rawPath.hasPrefix("/"),
                  !rawPath.contains("\\"),
                  !rawPath.contains("\0"),
                  !components.isEmpty,
                  components.allSatisfy({ $0 != "." && $0 != ".." }) else {
                throw NSError(domain: "IPATools", code: 7, userInfo: [NSLocalizedDescriptionKey: "В IPA найден небезопасный путь: \(rawPath)"])
            }
            validated.append((index, components))
            if entry.type == .directory {
                directoryPaths.insert(components.joined(separator: "/"))
            }
            if components.count > 1 {
                for length in 1..<components.count {
                    directoryPaths.insert(components.prefix(length).joined(separator: "/"))
                }
            }
        }
        for path in directoryPaths.sorted(by: { $0.split(separator: "/").count < $1.split(separator: "/").count }) {
            let destination = path.split(separator: "/").reduce(root) { $0.appendingPathComponent(String($1), isDirectory: true) }
            try fm.createDirectory(at: destination, withIntermediateDirectories: true)
        }
        for item in validated where entries[item.index].type != .directory {
            let path = item.components.joined(separator: "/")
            guard !directoryPaths.contains(path) else { continue }
            let destination = item.components.reduce(root) { $0.appendingPathComponent($1) }
            try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
            _ = try input.extract(entries[item.index], to: destination)
        }
    }

    private static func readPlist(_ url: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? [String: Any]
    }

    private static func rebaseNestedIdentifiers(in app: URL, oldRoot: String, newRoot: String) throws {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: app, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else { return }
        for case let url as URL in enumerator {
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey])
            guard values?.isDirectory == true else { continue }
            let name = url.lastPathComponent
            if name == "_CodeSignature" {
                enumerator.skipDescendants()
                continue
            }
            let ext = url.pathExtension.lowercased()
            guard ext == "app" || ext == "appex" else { continue }
            enumerator.skipDescendants()
            if url.standardizedFileURL == app.standardizedFileURL { continue }
            let plistURL = url.appendingPathComponent("Info.plist")
            guard let data = try? Data(contentsOf: plistURL),
                  var plist = (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? [String: Any] else { continue }
            if let identifier = plist["CFBundleIdentifier"] as? String {
                if identifier == oldRoot {
                    plist["CFBundleIdentifier"] = newRoot
                } else if identifier.hasPrefix(oldRoot + ".") {
                    plist["CFBundleIdentifier"] = newRoot + String(identifier.dropFirst(oldRoot.count))
                }
            }
            if let companion = plist["WKCompanionAppBundleIdentifier"] as? String,
               companion == oldRoot || companion.hasPrefix(oldRoot + ".") {
                plist["WKCompanionAppBundleIdentifier"] = companion.replacingOccurrences(of: oldRoot, with: newRoot)
            }
            if var extensionDict = plist["NSExtension"] as? [String: Any] {
                if var attributes = extensionDict["NSExtensionAttributes"] as? [String: Any],
                   let companion = attributes["WKAppBundleIdentifier"] as? String {
                    attributes["WKAppBundleIdentifier"] = companion.replacingOccurrences(of: oldRoot, with: newRoot)
                    extensionDict["NSExtensionAttributes"] = attributes
                    plist["NSExtension"] = extensionDict
                }
            }
            let output = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try output.write(to: plistURL, options: .atomic)
        }
    }
}
