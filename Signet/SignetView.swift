import SwiftUI
import UniformTypeIdentifiers
import UIKit
import Security
import RorkSign

enum SignetStyle {
    static let background = Color(hex: 0x0B1016)
    static let surface = Color(hex: 0x131B24)
    static let surface2 = Color(hex: 0x1A2530)
    static let line = Color(hex: 0x293744)
    static let text = Color(hex: 0xF1F5F7)
    static let muted = Color(hex: 0x8B9AA7)
    static let purple = Color(hex: 0x63E6BE)
    static let pink = Color(hex: 0x63E6BE)
    static let green = Color(hex: 0x63E6BE)
    static let amber = Color(hex: 0xF5B85B)
}
extension Color {
    init(hex: UInt) {
        self.init(.sRGB, red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255, opacity: 1)
    }
}
let signetGradient = SignetStyle.purple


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
}



private struct SignetPressStyle: ButtonStyle {
    @AppStorage("signet.animationSpeed") private var animationSpeed = 1.0

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.3 / animationSpeed, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

struct SignetView: View {
    @State private var tab = 1
    @State private var showSettings = false

    private let tabs: [(title: String, icon: String)] = [
        ("Каталог", "square.grid.2x2"),
        ("Подпись", "signature"),
        ("Ключи", "key.horizontal"),
        ("Файлы", "folder")
    ]

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ZStack {
                SignetStyle.background
                Group {
                    switch tab {
                    case 0: Sources()
                    case 1: SignerScreen()
                    case 2: Certs()
                    default: FileManagerScreen()
                    }
                }
                .id(tab)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            bottomNavigation
        }
        .background(SignetStyle.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showSettings) {
            SettingsPanel()
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
                .preferredColorScheme(.dark)
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(SignetStyle.purple)
                    .frame(width: 38, height: 38)
                Image(systemName: "signature")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Color(hex: 0x07130F))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("SIGNET")
                    .font(.system(size: 14, weight: .black, design: .rounded))
                    .tracking(2.2)
                    .foregroundStyle(SignetStyle.text)
                Text("LOCAL IPA WORKSPACE")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .tracking(1.1)
                    .foregroundStyle(SignetStyle.muted)
            }
            Spacer()
            HStack(spacing: 5) {
                Circle().fill(SignetStyle.green).frame(width: 6, height: 6)
                Text("ON DEVICE")
                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                    .tracking(0.5)
                    .foregroundStyle(SignetStyle.green)
            }
            .padding(.horizontal, 9).padding(.vertical, 7)
            .background(SignetStyle.green.opacity(0.09), in: Capsule())
            Button { showSettings = true } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(SignetStyle.text)
                    .frame(width: 36, height: 36)
                    .background(SignetStyle.surface2, in: RoundedRectangle(cornerRadius: 11))
            }
            .accessibilityLabel("Настройки")
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(SignetStyle.background)
        .overlay(alignment: .bottom) {
            Rectangle().fill(SignetStyle.line).frame(height: 1)
        }
    }

    private var bottomNavigation: some View {
        HStack(spacing: 5) {
            ForEach(Array(tabs.enumerated()), id: \.offset) { index, item in
                Button {
                    guard tab != index else { return }
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                        tab = index
                    }
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: item.icon)
                            .font(.system(size: 16, weight: .semibold))
                        Text(item.title)
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundStyle(tab == index ? SignetStyle.purple : SignetStyle.muted)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background {
                        if tab == index {
                            RoundedRectangle(cornerRadius: 13)
                                .fill(SignetStyle.purple.opacity(0.11))
                                .overlay(alignment: .top) {
                                    Capsule().fill(SignetStyle.purple).frame(width: 20, height: 2)
                                }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 5)
        .background(SignetStyle.surface)
        .overlay(alignment: .top) {
            Rectangle().fill(SignetStyle.line).frame(height: 1)
        }
    }
}

private struct SettingsPanel: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("signet.animationSpeed") private var animationSpeed = 1.0

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Настройки")
                        .font(.system(size: 23, weight: .bold))
                        .foregroundStyle(SignetStyle.text)
                    Text("Параметры Signet")
                        .font(.system(size: 12))
                        .foregroundStyle(SignetStyle.muted)
                }
                Spacer()
                Button("Готово") { dismiss() }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SignetStyle.purple)
            }
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Скорость анимаций")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(SignetStyle.text)
                    Spacer()
                    Text(String(format: "%.1f×", animationSpeed))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(SignetStyle.purple)
                }
                Slider(value: $animationSpeed, in: 0.3...2.0, step: 0.1)
                    .tint(SignetStyle.purple)
            }
            .padding(16)
            .background(SignetStyle.surface2, in: RoundedRectangle(cornerRadius: 16))
            settingsLine("Обработка файлов", value: "Локально")
            settingsLine("Приватный ключ", value: "Остаётся на устройстве")
            settingsLine("Минимальная iOS", value: "iOS 16")
            Spacer()
            Text("Подпись требует совместимых сертификата, provisioning profile и исходного IPA.")
                .font(.system(size: 11))
                .foregroundStyle(SignetStyle.muted)
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(SignetStyle.background.ignoresSafeArea())
    }

    private func settingsLine(_ title: String, value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(SignetStyle.muted)
            Spacer()
            Text(value).foregroundStyle(SignetStyle.text)
        }
        .font(.system(size: 12, weight: .medium))
        .padding(14)
        .background(SignetStyle.surface, in: RoundedRectangle(cornerRadius: 13))
    }
}



// MARK: - GitHub IPA catalog
struct Sources: View {
    @StateObject private var catalog = GitHubCatalog()
    @State private var sourceURL = ""

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("ИСТОЧНИКИ").font(.system(size: 10, weight: .semibold)).tracking(2).foregroundStyle(SignetStyle.purple)
                    Text("Каталог IPA").font(.system(size: 23, weight: .bold)).foregroundStyle(SignetStyle.text)
                    Text("Добавляй GitHub-репозитории с JSON-каталогом приложений.")
                        .font(.system(size: 11)).foregroundStyle(SignetStyle.muted)
                }
                VStack(alignment: .leading, spacing: 10) {
                    TextField("https://github.com/owner/repository", text: $sourceURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(SignetStyle.text)
                        .padding(13)
                        .background(SignetStyle.surface2, in: RoundedRectangle(cornerRadius: 12))
                    HStack(spacing: 9) {
                        Button {
                            catalog.add(sourceURL)
                            sourceURL = ""
                        } label: {
                            Label("Добавить", systemImage: "plus")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color(hex: 0x07130F))
                                .frame(maxWidth: .infinity).padding(12)
                                .background(SignetStyle.purple, in: RoundedRectangle(cornerRadius: 11))
                        }
                        .buttonStyle(.plain)
                        .disabled(sourceURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        Button {
                            Task { await catalog.loadAll() }
                        } label: {
                            Label(catalog.isLoading ? "Загрузка…" : "Обновить", systemImage: "arrow.clockwise")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(SignetStyle.text)
                                .frame(maxWidth: .infinity).padding(12)
                                .background(SignetStyle.surface2, in: RoundedRectangle(cornerRadius: 11))
                        }
                        .buttonStyle(.plain)
                        .disabled(catalog.isLoading || catalog.sources.isEmpty)
                    }
                    Text(catalog.message)
                        .font(.system(size: 10))
                        .foregroundStyle(SignetStyle.muted)
                }
                .padding(13).signetGlass(cornerRadius: 16)

                if !catalog.sources.isEmpty {
                    VStack(alignment: .leading, spacing: 9) {
                        Text("СОХРАНЁННЫЕ ИСТОЧНИКИ")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .tracking(1).foregroundStyle(SignetStyle.muted)
                        ForEach(catalog.sources, id: \.self) { source in
                            HStack(spacing: 8) {
                                Image(systemName: "link").foregroundStyle(SignetStyle.purple)
                                Text(source).font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(SignetStyle.text).lineLimit(2)
                                Spacer(minLength: 4)
                                Button {
                                    catalog.sources = catalog.sources.filter { $0 != source }
                                } label: {
                                    Image(systemName: "xmark.circle.fill").foregroundStyle(SignetStyle.muted)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(11).background(SignetStyle.surface2, in: RoundedRectangle(cornerRadius: 11))
                        }
                    }
                }

                if catalog.isLoading {
                    ProgressView().progressViewStyle(.linear).tint(SignetStyle.purple)
                }

                if !catalog.apps.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("ПРИЛОЖЕНИЯ · \(catalog.apps.count)")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .tracking(1).foregroundStyle(SignetStyle.muted)
                        ForEach(catalog.apps) { app in
                            HStack(spacing: 11) {
                                Image(systemName: "app.fill")
                                    .font(.system(size: 18))
                                    .foregroundStyle(SignetStyle.purple)
                                    .frame(width: 42, height: 42)
                                    .background(SignetStyle.purple.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(app.name).font(.system(size: 12, weight: .semibold)).foregroundStyle(SignetStyle.text)
                                    Text("v\(app.version) · \(app.id)")
                                        .font(.system(size: 9, design: .monospaced)).foregroundStyle(SignetStyle.muted).lineLimit(1)
                                    if !app.description.isEmpty {
                                        Text(app.description).font(.system(size: 9)).foregroundStyle(SignetStyle.muted).lineLimit(2)
                                    }
                                }
                                Spacer(minLength: 3)
                                Button {
                                    Task { await catalog.download(app) }
                                } label: {
                                    Image(systemName: "arrow.down.circle.fill")
                                        .font(.system(size: 22)).foregroundStyle(SignetStyle.purple)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(11).signetGlass(cornerRadius: 13)
                        }
                    }
                }
            }
            .padding(17)
        }
        .background(SignetStyle.background)
    }
}

// MARK: - Certificate and provisioning management
struct Certs: View {
    @State private var showP12Picker = false
    @State private var showProfilePicker = false
    @State private var p12URL: URL?
    @State private var profileURL: URL?
    @State private var password = ""
    @State private var showPassword = false
    @State private var certificateName = ""
    @State private var profileAudit: MobileProvisionAudit?
    @State private var status = "Импортируй P12 и provisioning profile."
    @State private var statusIsError = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 13) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("ПОДПИСЫВАЮЩИЕ ДАННЫЕ")
                        .font(.system(size: 10, weight: .semibold)).tracking(2).foregroundStyle(SignetStyle.purple)
                    Text("Сертификаты").font(.system(size: 23, weight: .bold)).foregroundStyle(SignetStyle.text)
                    Text("Ключ и профиль хранятся локально на устройстве.")
                        .font(.system(size: 11)).foregroundStyle(SignetStyle.muted)
                }

                VStack(alignment: .leading, spacing: 11) {
                    Text("P12 · ПРИВАТНЫЙ КЛЮЧ")
                        .font(.system(size: 9, weight: .bold, design: .monospaced)).tracking(1).foregroundStyle(SignetStyle.muted)
                    Button { showP12Picker = true } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "key.horizontal.fill").foregroundStyle(SignetStyle.purple)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(p12URL?.lastPathComponent ?? "Выбрать сертификат .p12")
                                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(SignetStyle.text)
                                Text(certificateName.isEmpty ? "Выбери файл с сертификатом и приватным ключом" : certificateName)
                                    .font(.system(size: 9)).foregroundStyle(SignetStyle.muted).lineLimit(2)
                            }
                            Spacer()
                            Image(systemName: "folder").foregroundStyle(SignetStyle.muted)
                        }
                        .padding(12).background(SignetStyle.surface2, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)

                    HStack(spacing: 8) {
                        Group {
                            if showPassword {
                                TextField("Пароль P12", text: $password)
                            } else {
                                SecureField("Пароль P12", text: $password)
                            }
                        }
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(size: 11))
                        Button { showPassword.toggle() } label: {
                            Image(systemName: showPassword ? "eye.slash" : "eye")
                                .foregroundStyle(SignetStyle.muted)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(12).background(SignetStyle.surface2, in: RoundedRectangle(cornerRadius: 12))

                    Button(action: saveCertificate) {
                        Label("Проверить и сохранить P12", systemImage: "checkmark.shield")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color(hex: 0x07130F))
                            .frame(maxWidth: .infinity).padding(13)
                            .background(SignetStyle.purple, in: RoundedRectangle(cornerRadius: 11))
                    }
                    .buttonStyle(.plain)
                    .disabled(p12URL == nil || password.isEmpty)
                    .opacity(p12URL == nil || password.isEmpty ? 0.45 : 1)
                }
                .padding(13).signetGlass(cornerRadius: 16)

                VStack(alignment: .leading, spacing: 11) {
                    Text("MOBILEPROVISION · ENTITLEMENTS")
                        .font(.system(size: 9, weight: .bold, design: .monospaced)).tracking(1).foregroundStyle(SignetStyle.muted)
                    Button { showProfilePicker = true } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "doc.badge.gearshape").foregroundStyle(SignetStyle.purple)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(profileURL?.lastPathComponent ?? "Выбрать provisioning profile")
                                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(SignetStyle.text)
                                Text(profileAudit.map { "Team ID: \($0.teamID)" } ?? "Файл .mobileprovision")
                                    .font(.system(size: 9, design: .monospaced)).foregroundStyle(SignetStyle.muted)
                            }
                            Spacer()
                            Image(systemName: "folder").foregroundStyle(SignetStyle.muted)
                        }
                        .padding(12).background(SignetStyle.surface2, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)

                    if let audit = profileAudit {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("App ID: \(audit.appIdentifier)")
                                .font(.system(size: 10, design: .monospaced)).foregroundStyle(SignetStyle.text)
                                .textSelection(.enabled)
                            Text("Истекает: \(audit.expiresAt.map { DateFormatter.localizedString(from: $0, dateStyle: .medium, timeStyle: .none) } ?? "неизвестно")")
                                .font(.system(size: 10)).foregroundStyle(audit.isExpired ? SignetStyle.amber : SignetStyle.muted)
                            Text(audit.hasAnyICloudAccess ? "iCloud entitlements присутствуют" : "iCloud entitlements отсутствуют")
                                .font(.system(size: 10)).foregroundStyle(SignetStyle.muted)
                        }
                        .padding(11).background(SignetStyle.surface2, in: RoundedRectangle(cornerRadius: 11))
                    }
                    Text("Профиль не расширяет права приложения: доступны только entitlements, разрешённые самим профилем.")
                        .font(.system(size: 9.5)).foregroundStyle(SignetStyle.muted)
                }
                .padding(13).signetGlass(cornerRadius: 16)

                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: statusIsError ? "exclamationmark.triangle.fill" : "info.circle.fill")
                        .foregroundStyle(statusIsError ? SignetStyle.amber : SignetStyle.green)
                    Text(status).font(.system(size: 10)).foregroundStyle(SignetStyle.text)
                }
                .padding(12).signetGlass(cornerRadius: 13)
            }
            .padding(17)
        }
        .background(SignetStyle.background)
        .fileImporter(
            isPresented: $showP12Picker,
            allowedContentTypes: [.data],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else {
                    status = "Файл P12 не выбран."
                    statusIsError = true
                    return
                }
                let importedURL = copyAsset(url, folder: SignetStorage.certificates)
                p12URL = importedURL
                if importedURL != nil {
                    certificateName = ""
                    password = ""
                    status = "P12 импортирован. Введи пароль и проверь сертификат."
                    statusIsError = false
                } else {
                    status = "Не удалось скопировать P12. Проверь доступ к файлу."
                    statusIsError = true
                }
            case .failure(let error):
                status = "Ошибка выбора P12: \(error.localizedDescription)"
                statusIsError = true
            }
        }
        .fileImporter(
            isPresented: $showProfilePicker,
            allowedContentTypes: [.data],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else {
                    status = "Provisioning profile не выбран."
                    statusIsError = true
                    return
                }
                profileURL = copyAsset(url, folder: SignetStorage.profiles)
                guard let profileURL,
                      let data = try? Data(contentsOf: profileURL) else {
                    status = "Не удалось импортировать provisioning profile."
                    statusIsError = true
                    return
                }
                do {
                    let profile = try RorkSigner.decodeProvisioningProfile(data)
                    guard !profile.isExpired() else {
                        throw RorkSignError.invalidProvisioningProfile("Срок действия provisioning profile истёк.")
                    }
                    profileAudit = try MobileProvisionAudit.read(profile)
                    UserDefaults.standard.set(profileURL.lastPathComponent, forKey: "signet.activeProfile")
                    status = "Профиль сохранён. Team ID: \(profile.teamIdentifier)."
                    statusIsError = false
                    validatePairIfPossible()
                } catch {
                    status = error.localizedDescription
                    statusIsError = true
                }
            case .failure(let error):
                status = "Ошибка выбора профиля: \(error.localizedDescription)"
                statusIsError = true
            }
        }
        .onAppear(perform: loadSavedAssets)
    }

    private func saveCertificate() {
        guard let p12URL else { return }
        do {
            let data = try Data(contentsOf: p12URL)
            let identity = try SignetSigningEngine.validatePKCS12(data, password: password)
            guard identity.certificateExpirationDate > Date() else {
                throw RorkSignError.invalidSigningIdentity("Срок действия сертификата истёк.")
            }
            guard P12PasswordVault.save(password, for: p12URL.lastPathComponent) else {
                throw NSError(domain: "SignetKeychain", code: 1, userInfo: [NSLocalizedDescriptionKey: "Не удалось сохранить пароль в Keychain."])
            }
            UserDefaults.standard.set(p12URL.lastPathComponent, forKey: "signet.activeP12")
            certificateName = identity.subjectCommonName
            status = "P12 проверен и сохранён. Сертификат: \(identity.subjectCommonName)."
            statusIsError = false
            validatePairIfPossible()
        } catch {
            status = error.localizedDescription
            statusIsError = true
        }
    }

    private func validatePairIfPossible() {
        guard let p12URL, let profileURL, !password.isEmpty,
              let p12 = try? Data(contentsOf: p12URL),
              let profile = try? Data(contentsOf: profileURL) else { return }
        do {
            let subject = try SignetSigningEngine.validateSigningAssets(p12Data: p12, password: password, profileData: profile)
            status = "Комплект совместим. Сертификат: \(subject)."
            statusIsError = false
        } catch {
            status = "P12 и профиль не совпадают: \(error.localizedDescription)"
            statusIsError = true
        }
    }

    private func loadSavedAssets() {
        try? SignetStorage.ensureStructure()
        let defaults = UserDefaults.standard
        if let name = defaults.string(forKey: "signet.activeP12") {
            let url = SignetStorage.storedFile(named: name, in: SignetStorage.certificates)
            if FileManager.default.fileExists(atPath: url.path) {
                p12URL = url
                password = P12PasswordVault.password(for: name) ?? ""
                if let data = try? Data(contentsOf: url),
                   let identity = try? SignetSigningEngine.validatePKCS12(data, password: password) {
                    certificateName = identity.subjectCommonName
                }
            }
        }
        if let name = defaults.string(forKey: "signet.activeProfile") {
            let url = SignetStorage.storedFile(named: name, in: SignetStorage.profiles)
            if FileManager.default.fileExists(atPath: url.path),
               let data = try? Data(contentsOf: url),
               let profile = try? RorkSigner.decodeProvisioningProfile(data) {
                profileURL = url
                profileAudit = try? MobileProvisionAudit.read(profile)
            }
        }
        validatePairIfPossible()
    }

    private func copyAsset(_ source: URL, folder: String) -> URL? {
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        do {
            try SignetStorage.ensureStructure()
            let destination = SignetStorage.folder(folder).appendingPathComponent(source.lastPathComponent)
            if source.standardizedFileURL != destination.standardizedFileURL {
                if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
                try FileManager.default.copyItem(at: source, to: destination)
            }
            return destination
        } catch {
            status = error.localizedDescription
            statusIsError = true
            return nil
        }
    }
}

// MARK: - Shared file picker and Keychain password storage
struct SignetDocumentPicker: View {
    @Binding var isPresented: Bool
    let allowedContentTypes: [UTType]
    let allowsMultipleSelection: Bool
    let onDocumentsPicked: ([URL]) -> Void

    var body: some View {
        Color.clear
            .fileImporter(
                isPresented: $isPresented,
                allowedContentTypes: allowedContentTypes,
                allowsMultipleSelection: allowsMultipleSelection
            ) { result in
                if case .success(let urls) = result {
                    onDocumentsPicked(urls)
                }
            }
    }
}

enum P12PasswordVault {
    private static let service = "com.signet.ios.p12-password"

    static func save(_ password: String, for name: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: name
        ]
        SecItemDelete(query as CFDictionary)
        var item = query
        item[kSecValueData as String] = Data(password.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func password(for name: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: name,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(for name: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: name
        ]
        SecItemDelete(query as CFDictionary)
    }
}
