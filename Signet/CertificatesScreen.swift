import SwiftUI
import UIKit
import Security
import RorkSign

struct CertificatesScreen: View {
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
        SignetScreen {
            SignetMasthead(title: "Сертификаты", subtitle: "P12 и .mobileprovision на устройстве")
            importPanel
            certPanel
            profilePanel
            SignetNotice(
                icon: isError ? "exclamationmark.triangle" : "lock.shield",
                tint: isError ? SignetTheme.red : SignetTheme.green,
                text: note
            )
        }
        .tint(SignetTheme.accent)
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

    private var importPanel: some View {
        SignetPanel {
            Button { showImport = true } label: {
                HStack(spacing: 12) {
                    SignetGlyph(symbol: "square.and.arrow.down", tint: SignetTheme.green, size: 38)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Импортировать сертификат или профиль")
                            .font(.signetBody(13.5, weight: .semibold))
                            .foregroundStyle(SignetTheme.text)
                        Text("P12 или .mobileprovision из «Файлов»")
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

    private var certPanel: some View {
        SignetPanel {
            VStack(alignment: .leading, spacing: 12) {
                SignetPanelTitle(title: "Сертификаты .p12", trailing: "\(p12Files.count)", tint: SignetTheme.amber)
                if p12Files.isEmpty {
                    emptyLine("Пока нет сертификатов")
                } else {
                    ForEach(p12Files, id: \.path) { url in
                        certificateRow(url)
                        if url.path != p12Files.last?.path {
                            SignetDivider()
                        }
                    }
                }
            }
        }
    }

    private var profilePanel: some View {
        SignetPanel {
            VStack(alignment: .leading, spacing: 12) {
                SignetPanelTitle(title: "Профили .mobileprovision", trailing: "\(profileFiles.count)", tint: SignetTheme.green)
                if profileFiles.isEmpty {
                    emptyLine("Пока нет профилей")
                } else {
                    ForEach(profileFiles, id: \.path) { url in
                        profileRow(url)
                        if url.path != profileFiles.last?.path {
                            SignetDivider()
                        }
                    }
                }
            }
        }
    }

    private func emptyLine(_ text: String) -> some View {
        Text(text)
            .font(.signetMono(10.5, weight: .medium))
            .foregroundStyle(SignetTheme.faint)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func certificateRow(_ url: URL) -> some View {
        let name = url.lastPathComponent
        let active = activeP12 == name
        return HStack(spacing: 10) {
            Button { selectCertificate(url) } label: {
                HStack(spacing: 12) {
                    SignetGlyph(symbol: active ? "checkmark.seal.fill" : "key.horizontal.fill", tint: active ? SignetTheme.green : SignetTheme.amber, size: 36)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(name)
                            .font(.signetMono(11, weight: .semibold))
                            .foregroundStyle(SignetTheme.text)
                            .lineLimit(1)
                        Text(details[name] ?? "Нажми, чтобы выбрать или ввести пароль")
                            .font(.signetBody(11.5))
                            .foregroundStyle(SignetTheme.muted)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 6)
                    if active {
                        SignetTag(text: "Выбран", tint: SignetTheme.green)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(SignetPressStyle())
            Button(role: .destructive) { delete(url, isCertificate: true) } label: {
                Image(systemName: "trash")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(SignetTheme.faint)
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(SignetPressStyle())
        }
    }

    private func profileRow(_ url: URL) -> some View {
        let name = url.lastPathComponent
        let active = activeProfile == name
        return HStack(spacing: 10) {
            Button {
                activeProfile = name
                note = "Профиль выбран: \(name)."
                isError = false
            } label: {
                HStack(spacing: 12) {
                    SignetGlyph(symbol: active ? "checkmark.seal.fill" : "doc.badge.gearshape", tint: SignetTheme.green, size: 36)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(name)
                            .font(.signetMono(11, weight: .semibold))
                            .foregroundStyle(SignetTheme.text)
                            .lineLimit(1)
                        Text(details[name] ?? "Provisioning profile")
                            .font(.signetBody(11.5))
                            .foregroundStyle(SignetTheme.muted)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 6)
                    if active {
                        SignetTag(text: "Выбран", tint: SignetTheme.green)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(SignetPressStyle())
            Button(role: .destructive) { delete(url, isCertificate: false) } label: {
                Image(systemName: "trash")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(SignetTheme.faint)
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(SignetPressStyle())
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
    @State private var errorText: String?
    @State private var isChecking = false

    var body: some View {
        NavigationStack {
            SignetScreen(bottomInset: 24) {
                SignetPanel {
                    HStack(spacing: 12) {
                        SignetGlyph(symbol: "lock.shield", tint: SignetTheme.accent, size: 40)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Пароль сертификата")
                                .font(.signetBody(15, weight: .bold))
                                .foregroundStyle(SignetTheme.text)
                            Text(filename)
                                .font(.signetMono(10.5, weight: .medium))
                                .foregroundStyle(SignetTheme.muted)
                                .lineLimit(2)
                        }
                        Spacer(minLength: 0)
                    }
                }
                SignetPanel {
                    VStack(alignment: .leading, spacing: 12) {
                        SignetSecretInput(placeholder: "Пароль .p12", text: $password)
                        if let errorText {
                            Text(errorText)
                                .font(.signetBody(12))
                                .foregroundStyle(SignetTheme.red)
                                .fixedSize(horizontal: false, vertical: true)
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
                        Text("Пароль хранится в Keychain и не покидает устройство.")
                            .font(.signetBody(11))
                            .foregroundStyle(SignetTheme.faint)
                    }
                }
            }
            .navigationTitle("Пароль P12")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Отмена") { dismiss() }
                        .foregroundStyle(SignetTheme.muted)
                }
            }
        }
        .preferredColorScheme(.dark)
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
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: name,
            kSecReturnData as String: false,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        query[kSecUseAuthenticationUI as String] = kSecUseAuthenticationUIFail
        return SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess
    }

    static func save(_ password: String, for name: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: name
        ]
        SecItemDelete(query as CFDictionary)
        var item = query
        item[kSecValueData as String] = Data(password.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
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
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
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
