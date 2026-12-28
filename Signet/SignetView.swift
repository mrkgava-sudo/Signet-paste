import SwiftUI
import UniformTypeIdentifiers
import UIKit
import Security
import RorkSign

enum SignetStyle {
    static let background = SignetTheme.canvas
    static let surface = SignetTheme.surface
    static let surface2 = SignetTheme.surface2
    static let line = SignetTheme.line
    static let text = SignetTheme.text
    static let muted = SignetTheme.muted
    static let purple = SignetTheme.red
    static let pink = SignetTheme.crimson
    static let green = SignetTheme.green
    static let amber = SignetTheme.amber
    static let red = SignetTheme.warning
    static let accentGradient = SignetTheme.accentGradient
}

extension Color {
    init(hex: UInt) {
        self.init(.sRGB, red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255, opacity: 1)
    }
}

let signetGradient = SignetStyle.purple

extension UTType {
    static let ipaArchive = UTType(filenameExtension: "ipa") ?? .archive
    static let pkcs12Bundle = UTType(filenameExtension: "p12") ?? .data
    static let provisioningProfile = UTType(filenameExtension: "mobileprovision") ?? .data
    static let dylibLibrary = UTType(filenameExtension: "dylib") ?? .data
}

extension View {
    @ViewBuilder
    func signetGlass(cornerRadius: CGFloat = 18) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius))
        } else {
            self.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))
        }
        #else
        self.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))
        #endif
    }

    func signetCard(padding: CGFloat = 16, cornerRadius: CGFloat = 18) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SignetStyle.surface, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(SignetStyle.line.opacity(0.5), lineWidth: 0.5)
            )
    }
}

struct SignetPressStyle: ButtonStyle {
    @AppStorage("signet.animationSpeed") private var animationSpeed = 1.0
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.22 / animationSpeed), value: configuration.isPressed)
    }
}

struct SignetPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.body, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(
                LinearGradient(
                    colors: configuration.isPressed
                        ? [SignetStyle.purple.opacity(0.85), SignetStyle.pink.opacity(0.85)]
                        : [SignetStyle.purple, SignetStyle.pink],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8)
            )
            .shadow(color: SignetStyle.purple.opacity(configuration.isPressed ? 0.15 : 0.4), radius: 14, y: 6)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.18), value: configuration.isPressed)
    }
}

struct SignetHeroBanner: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 14) {
            SignetIconTile(symbol: icon, tint: SignetStyle.purple, size: 50, filled: true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(SignetStyle.text)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(SignetStyle.muted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            ZStack(alignment: .topTrailing) {
                LinearGradient(
                    colors: [Color(hex: 0xFFE6E7), SignetStyle.surface],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Circle()
                    .fill(SignetStyle.purple.opacity(0.28))
                    .frame(width: 140, height: 140)
                    .blur(radius: 42)
                    .offset(x: 44, y: -66)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(SignetStyle.purple.opacity(0.28), lineWidth: 0.8)
        )
        .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
        .listRowBackground(Color.clear)
    }
}

struct SignetRowIcon: View {
    let name: String
    let tint: Color
    var body: some View {
        SignetIconTile(symbol: name, tint: tint, size: 36)
    }
}

private func signetSize(_ url: URL) -> String {
    let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
    return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}

struct SignetView: View {
    @State private var tab = 1

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { Sources().withSignetTabBar($tab) }
                .toolbar(.hidden, for: .tabBar)
                .tabItem { Label("Каталог", systemImage: "square.grid.2x2") }
                .tag(0)
            NavigationStack { SignerScreen().withSignetTabBar($tab) }
                .toolbar(.hidden, for: .tabBar)
                .tabItem { Label("Подпись", systemImage: "signature") }
                .tag(1)
            NavigationStack { Certs().withSignetTabBar($tab) }
                .toolbar(.hidden, for: .tabBar)
                .tabItem { Label("Сертификаты", systemImage: "checkmark.seal") }
                .tag(2)
            NavigationStack { FileManagerScreen().withSignetTabBar($tab) }
                .toolbar(.hidden, for: .tabBar)
                .tabItem { Label("Файлы", systemImage: "folder") }
                .tag(3)
            NavigationStack { Library().withSignetTabBar($tab) }
                .toolbar(.hidden, for: .tabBar)
                .tabItem { Label("Библиотека", systemImage: "square.stack.3d.up") }
                .tag(4)
        }
        .tint(SignetStyle.purple)
        .preferredColorScheme(.light)
    }
}

struct SettingsPanel: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("signet.animationSpeed") private var animationSpeed = 1.0
    var body: some View {
        NavigationStack {
            List {
                Section("Анимации") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Скорость").foregroundStyle(SignetStyle.muted)
                            Spacer()
                            Text(String(format: "%.1f×", animationSpeed)).font(.subheadline.weight(.semibold)).foregroundStyle(SignetStyle.purple)
                        }
                        Slider(value: $animationSpeed, in: 0.3...5.0, step: 0.1).tint(SignetStyle.purple)
                    }
                }
                Section("О приложении") {
                    LabeledContent("Версия интерфейса", value: "Signet 2.1")
                    LabeledContent("Обработка", value: "На устройстве")
                    LabeledContent("Минимальная iOS", value: "16.0")
                    LabeledContent("Приватный ключ", value: "Не отправляется на сервер")
                }
                Section {
                    Text("Подпись зависит от совместимости сертификата, provisioning profile и исходного IPA.")
                        .font(.footnote).foregroundStyle(SignetStyle.muted)
                }
            }
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Готово") { dismiss() }.fontWeight(.semibold) } }
        }
    }
}

struct Certs: View {
    @AppStorage("signet.activeP12") private var activeP12 = ""
    @AppStorage("signet.activeProfile") private var activeProfile = ""
    @State private var p12Files: [URL] = []
    @State private var profileFiles: [URL] = []
    @State private var showImport = false
    @State private var prompt: P12Prompt?
    @State private var note = "Добавь сертификат .p12 и профиль .mobileprovision."
    @State private var isError = false
    @State private var details: [String: String] = [:]

    var body: some View {
        List {
            Section {
                SignetHeroBanner(icon: "checkmark.seal.fill", title: "Сертификаты и профили", subtitle: "P12 и .mobileprovision хранятся на устройстве")
            }
            Section {
                Button { showImport = true } label: {
                    Label("Импортировать .p12 или .mobileprovision", systemImage: "plus.circle.fill")
                }
            }

            Section("Сертификаты (.p12)") {
                if p12Files.isEmpty {
                    Text("Пока нет сертификатов").foregroundStyle(SignetStyle.muted)
                } else {
                    ForEach(p12Files, id: \.path) { url in certificateRow(url) }
                }
            }

            Section("Профили (.mobileprovision)") {
                if profileFiles.isEmpty {
                    Text("Пока нет профилей").foregroundStyle(SignetStyle.muted)
                } else {
                    ForEach(profileFiles, id: \.path) { url in profileRow(url) }
                }
            }

            Section {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: isError ? "exclamationmark.triangle.fill" : "lock.shield.fill")
                        .foregroundStyle(isError ? SignetStyle.red : SignetStyle.green)
                    Text(note).font(.footnote).foregroundStyle(isError ? SignetStyle.red : SignetStyle.muted)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(SignetStyle.background)
        .navigationTitle("Сертификаты")
        .tint(SignetStyle.purple)
        .onAppear(perform: reload)
        .background {
            SignetDocumentPicker(isPresented: $showImport, allowedContentTypes: [.item], allowsMultipleSelection: true) { urls in
                importCertificates(urls)
            }
        }
        .sheet(item: $prompt) { item in
            P12PasswordSheet(filename: item.id, fileURL: SignetStorage.storedFile(named: item.id, in: SignetStorage.certificates)) { result in
                activeP12 = item.id
                note = result
                isError = false
                reload()
            }
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
        }
    }

    private func certificateRow(_ url: URL) -> some View {
        Button { selectCertificate(url) } label: {
            HStack(spacing: 12) {
                SignetRowIcon(name: "key.horizontal.fill", tint: SignetStyle.amber)
                VStack(alignment: .leading, spacing: 2) {
                    Text(url.lastPathComponent).font(.subheadline.weight(.semibold)).foregroundStyle(SignetStyle.text).lineLimit(2)
                    Text(details[url.lastPathComponent] ?? "Нажми, чтобы выбрать или ввести пароль").font(.caption).foregroundStyle(SignetStyle.muted)
                }
                Spacer(minLength: 8)
                if activeP12 == url.lastPathComponent {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(SignetStyle.green)
                }
            }
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { delete(url, isCertificate: true) } label: { Label("Удалить", systemImage: "trash") }
        }
    }

    private func profileRow(_ url: URL) -> some View {
        Button {
            activeProfile = url.lastPathComponent
            note = "Профиль выбран: \(url.lastPathComponent)."
            isError = false
        } label: {
            HStack(spacing: 12) {
                SignetRowIcon(name: "doc.badge.gearshape", tint: SignetStyle.green)
                VStack(alignment: .leading, spacing: 2) {
                    Text(url.lastPathComponent).font(.subheadline.weight(.semibold)).foregroundStyle(SignetStyle.text).lineLimit(2)
                    Text(details[url.lastPathComponent] ?? "Provisioning profile").font(.caption).foregroundStyle(SignetStyle.muted)
                }
                Spacer(minLength: 8)
                if activeProfile == url.lastPathComponent {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(SignetStyle.green)
                }
            }
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { delete(url, isCertificate: false) } label: { Label("Удалить", systemImage: "trash") }
        }
    }

    private func reload() {
        try? SignetStorage.ensureStructure()
        p12Files = SignetStorage.contents(of: SignetStorage.certificates).filter { $0.pathExtension.lowercased() == "p12" }
        profileFiles = SignetStorage.contents(of: SignetStorage.profiles).filter { $0.pathExtension.lowercased() == "mobileprovision" }
        if !activeP12.isEmpty, !p12Files.contains(where: { $0.lastPathComponent == activeP12 }) { activeP12 = "" }
        if !activeProfile.isEmpty, !profileFiles.contains(where: { $0.lastPathComponent == activeProfile }) { activeProfile = "" }
        details = [:]
        for url in p12Files {
            let name = url.lastPathComponent
            guard let saved = P12PasswordVault.password(for: name),
                  let data = try? Data(contentsOf: url),
                  let identity = try? SignetSigningEngine.validatePKCS12(data, password: saved) else { continue }
            if identity.certificateExpirationDate > Date() {
                details[name] = "Пароль сохранён · до \(certificateDate(identity.certificateExpirationDate))"
            } else {
                details[name] = "Срок действия истёк"
            }
        }
        for url in profileFiles {
            guard let data = try? Data(contentsOf: url),
                  let profile = try? RorkSigner.decodeProvisioningProfile(data) else { continue }
            let suffix = profile.isExpired() ? "истёк" : "до \(certificateDate(profile.expirationDate ?? Date()))"
            details[url.lastPathComponent] = "Team \(profile.teamIdentifier) · \(suffix)"
        }
        if !activeP12.isEmpty && !activeProfile.isEmpty {
            note = "Готово: сертификат и профиль выбраны. Они подставятся на экране подписи."
            isError = false
        }
    }

    private func certificateDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd.MM.yyyy"
        return formatter.string(from: date)
    }

    private func selectCertificate(_ url: URL) {
        let name = url.lastPathComponent
        guard let saved = P12PasswordVault.password(for: name),
              let data = try? Data(contentsOf: url),
              let identity = try? SignetSigningEngine.validatePKCS12(data, password: saved) else {
            prompt = P12Prompt(id: name)
            return
        }
        guard identity.certificateExpirationDate > Date() else {
            note = "Срок действия сертификата истёк."
            isError = true
            return
        }
        activeP12 = name
        note = "Сертификат выбран: \(identity.subjectCommonName)."
        isError = false
    }

    private func delete(_ url: URL, isCertificate: Bool) {
        let name = url.lastPathComponent
        try? FileManager.default.removeItem(at: url)
        if isCertificate {
            P12PasswordVault.delete(for: name)
            if activeP12 == name { activeP12 = "" }
        } else if activeProfile == name {
            activeProfile = ""
        }
        reload()
    }

    private func importCertificates(_ urls: [URL]) {
        guard !urls.isEmpty else { note = "Выбор отменён."; return }
        var importedP12: String?
        var importedProfile: String?
        var ignored = 0
        do {
            try SignetStorage.ensureStructure()
            for source in urls {
                let ext = source.pathExtension.lowercased()
                guard ext == "p12" || ext == "mobileprovision" else { ignored += 1; continue }
                let name = source.lastPathComponent
                let folder = ext == "p12" ? SignetStorage.folder(SignetStorage.certificates) : SignetStorage.folder(SignetStorage.profiles)
                let destination = folder.appendingPathComponent(name)
                let access = source.startAccessingSecurityScopedResource()
                defer { if access { source.stopAccessingSecurityScopedResource() } }
                if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
                try FileManager.default.copyItem(at: source, to: destination)
                if ext == "p12" {
                    P12PasswordVault.delete(for: name)
                    importedP12 = name
                } else {
                    importedProfile = name
                }
            }
            if let importedProfile { activeProfile = importedProfile }
            reload()
            if let importedP12 {
                note = importedProfile == nil ? "P12 импортирован. Введи пароль сертификата." : "Файлы импортированы. Введи пароль P12."
                isError = false
                prompt = P12Prompt(id: importedP12)
            } else if let importedProfile {
                note = "Профиль импортирован и выбран: \(importedProfile)."
                isError = false
            } else {
                note = "Не найдены файлы .p12 или .mobileprovision."
                isError = true
            }
            if ignored > 0 { note += " Пропущено файлов: \(ignored)." }
        } catch {
            note = "Ошибка импорта: \(error.localizedDescription)"
            isError = true
        }
    }
}

struct P12Prompt: Identifiable { let id: String }

struct P12PasswordSheet: View {
    let filename: String
    let fileURL: URL
    let onResult: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var reveal = false
    @State private var errorText: String?
    @State private var isChecking = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        SignetRowIcon(name: "lock.shield.fill", tint: SignetStyle.purple)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Пароль сертификата").font(.headline)
                            Text(filename).font(.caption).foregroundStyle(SignetStyle.muted).lineLimit(2)
                        }
                    }
                }
                Section {
                    HStack {
                        Group {
                            if reveal { TextField("Пароль .p12", text: $password) }
                            else { SecureField("Пароль .p12", text: $password) }
                        }
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        Button { reveal.toggle() } label: { Image(systemName: reveal ? "eye.slash" : "eye").foregroundStyle(SignetStyle.muted) }
                            .buttonStyle(.borderless)
                    }
                    if let errorText {
                        Text(errorText).font(.footnote).foregroundStyle(SignetStyle.red)
                    }
                    Button(action: validate) {
                        HStack(spacing: 8) {
                            if isChecking { ProgressView().tint(.white) }
                            Text(isChecking ? "Проверка…" : "Проверить и сохранить")
                        }
                    }
                    .buttonStyle(SignetPrimaryButtonStyle())
                    .disabled(password.isEmpty || isChecking)
                    .opacity(password.isEmpty ? 0.5 : 1)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                } footer: {
                    Text("Пароль хранится в Keychain и не покидает устройство.")
                }
            }
            .navigationTitle("Пароль P12")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarLeading) { Button("Отмена") { dismiss() } } }
        }
    }

    private func validate() {
        isChecking = true
        errorText = nil
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let data = try Data(contentsOf: fileURL)
                _ = try SignetSigningEngine.validatePKCS12(data, password: password)
                DispatchQueue.main.async {
                    isChecking = false
                    do {
                        try P12PasswordVault.save(password, for: filename)
                        onResult("P12 распознан Signet. Пароль проверен и сохранён в Keychain.")
                        dismiss()
                    } catch { errorText = "Не удалось сохранить пароль: \(error.localizedDescription)" }
                }
            } catch {
                DispatchQueue.main.async {
                    isChecking = false
                    errorText = "P12 не прошёл проверку: \(error.localizedDescription)"
                }
            }
        }
    }
}

enum P12PasswordVault {
    private static let service = "com.signet.ios.p12"
    static func hasPassword(for name: String) -> Bool {
        var query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: name, kSecReturnData as String: false, kSecMatchLimit as String: kSecMatchLimitOne]
        query[kSecUseAuthenticationUI as String] = kSecUseAuthenticationUIFail
        return SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess
    }
    static func save(_ password: String, for name: String) throws {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: name]
        SecItemDelete(query as CFDictionary)
        var item = query
        item[kSecValueData as String] = Data(password.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
    static func password(for name: String) -> String? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: name, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
    static func delete(for name: String) {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: name]
        SecItemDelete(query as CFDictionary)
    }
}

struct Sources: View {
    @StateObject private var catalog = GitHubCatalog()
    @State private var input = ""

    var body: some View {
        List {
            Section {
                SignetHeroBanner(icon: "square.grid.2x2.fill", title: "Каталог", subtitle: "GitHub-источники приложений")
            }
            Section("Добавить источник") {
                TextField("https://github.com/owner/repo", text: $input)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                Button {
                    catalog.add(input)
                    input = ""
                } label: { Label("Добавить источник", systemImage: "plus.circle.fill") }
                Button {
                    Task { await catalog.loadAll() }
                } label: {
                    Label(catalog.isLoading ? "Загрузка…" : "Обновить каталоги", systemImage: "arrow.clockwise")
                }
                .disabled(catalog.isLoading)
            }

            if !catalog.sources.isEmpty {
                Section("Мои источники") {
                    ForEach(catalog.sources, id: \.self) { source in
                        HStack(spacing: 12) {
                            SignetRowIcon(name: "shippingbox.fill", tint: SignetStyle.purple)
                            Text(source).font(.footnote).foregroundStyle(SignetStyle.text).lineLimit(2)
                            Spacer(minLength: 8)
                            Button {
                                catalog.remove(source)
                            } label: { Image(systemName: "trash").foregroundStyle(SignetStyle.red) }
                            .buttonStyle(.borderless)
                        }
                    }
                }
            }

            if !catalog.message.isEmpty {
                Section {
                    Text(catalog.message).font(.caption).foregroundStyle(SignetStyle.muted)
                }
            }

            if !catalog.apps.isEmpty {
                Section("Приложения") {
                    ForEach(catalog.apps) { app in
                        HStack(spacing: 12) {
                            SignetRowIcon(name: "app.dashed", tint: SignetStyle.pink)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(app.name).font(.subheadline.weight(.semibold)).foregroundStyle(SignetStyle.text).lineLimit(1)
                                Text("Версия \(app.version)").font(.caption).foregroundStyle(SignetStyle.muted)
                                if !app.description.isEmpty {
                                    Text(app.description).font(.caption2).foregroundStyle(SignetStyle.muted).lineLimit(2)
                                }
                            }
                            Spacer(minLength: 8)
                            Button("Скачать") { Task { await catalog.download(app) } }
                                .buttonStyle(.borderedProminent).controlSize(.small)
                        }
                    }
                }
            }

            if !catalog.downloaded.isEmpty {
                Section("Скачано") {
                    ForEach(catalog.downloaded, id: \.self) { name in
                        Label(name, systemImage: "checkmark.circle.fill")
                            .font(.footnote).foregroundStyle(SignetStyle.green)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(SignetStyle.background)
        .navigationTitle("Каталог")
        .tint(SignetStyle.purple)
        .onAppear { catalog.refreshDownloads() }
    }
}

struct Library: View {
    @State private var files: [URL] = []
    @State private var showImport = false

    var body: some View {
        List {
            Section {
                SignetHeroBanner(icon: "square.stack.3d.up.fill", title: "Библиотека", subtitle: "Импорт IPA и редактор приложений")
            }
            Section {
                Button { showImport = true } label: {
                    Label("Добавить IPA", systemImage: "plus.circle.fill")
                }
            }
            if files.isEmpty {
                Section {
                    VStack(spacing: 8) {
                        Image(systemName: "square.stack.3d.up").font(.largeTitle).foregroundStyle(SignetStyle.muted)
                        Text("Библиотека пока пуста").font(.headline)
                        Text("Импортированные IPA появятся здесь.").font(.footnote).foregroundStyle(SignetStyle.muted)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 24)
                }
            } else {
                Section("Мои IPA") {
                    ForEach(files, id: \.path) { file in
                        NavigationLink(value: file) {
                            HStack(spacing: 12) {
                                SignetRowIcon(name: "app.dashed", tint: SignetStyle.purple)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(file.lastPathComponent).font(.subheadline.weight(.semibold)).foregroundStyle(SignetStyle.text).lineLimit(2)
                                    Text(signetSize(file)).font(.caption).foregroundStyle(SignetStyle.muted)
                                }
                                Spacer(minLength: 8)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(SignetStyle.background)
        .navigationTitle("Библиотека")
        .navigationDestination(for: URL.self) { url in
            IPAToolsScreen(ipaURL: url)
        }
        .tint(SignetStyle.purple)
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

    private func refresh() {
        try? SignetStorage.ensureStructure()
        files = (SignetStorage.contents(of: SignetStorage.unsignedApps) + SignetStorage.contents(of: SignetStorage.signedApps))
            .filter { $0.pathExtension.lowercased() == "ipa" }
    }
}

struct SignetDocumentPicker: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let allowedContentTypes: [UTType]
    let allowsMultipleSelection: Bool
    let onPick: ([URL]) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }
    func makeUIViewController(context: Context) -> PickerPresenterController {
        let controller = PickerPresenterController()
        controller.view.backgroundColor = .clear
        return controller
    }
    func updateUIViewController(_ controller: PickerPresenterController, context: Context) {
        context.coordinator.parent = self
        context.coordinator.presenter = controller
        guard isPresented, !controller.isPickerPresented else { return }
        controller.isPickerPresented = true
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: allowedContentTypes, asCopy: true)
        picker.allowsMultipleSelection = allowsMultipleSelection
        picker.delegate = context.coordinator
        DispatchQueue.main.async { controller.presentDocumentPicker(picker) }
    }
    static func dismantleUIViewController(_ controller: PickerPresenterController, coordinator: Coordinator) {
        controller.dismiss(animated: false)
    }
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        var parent: SignetDocumentPicker
        weak var presenter: PickerPresenterController?
        init(parent: SignetDocumentPicker) { self.parent = parent }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            presenter?.isPickerPresented = false
            parent.isPresented = false
            parent.onPick(urls)
        }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            presenter?.isPickerPresented = false
            parent.isPresented = false
            parent.onPick([])
        }
    }
}

final class PickerPresenterController: UIViewController {
    var isPickerPresented = false
    private var pendingPicker: UIDocumentPickerViewController?
    func presentDocumentPicker(_ picker: UIDocumentPickerViewController) {
        pendingPicker = picker
        showPendingPickerIfPossible()
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        showPendingPickerIfPossible()
    }
    private func showPendingPickerIfPossible() {
        guard let picker = pendingPicker, view.window != nil, presentedViewController == nil else { return }
        pendingPicker = nil
        present(picker, animated: true)
    }
}
