import Foundation
import Security
import UIKit
import SwiftUI
import UniformTypeIdentifiers
import Darwin
import RorkSign
import ZIPFoundation


struct IPAEditOptions {
    var removeAppPlugins = false
    var removeWatchPlugins = false
    var lowerMinimumIOS = false
    var removeSupportedDevices = false
    var removeURLSchemes = false
    var enableFileAccess = false

    var requiresNormalization: Bool {
        removeAppPlugins || removeWatchPlugins || lowerMinimumIOS ||
        removeSupportedDevices || removeURLSchemes || enableFileAccess
    }
}

struct IPAApplicationInfo {
    let bundleIdentifier: String
    let displayName: String
    let version: String
}

struct MobileProvisionAudit {
    let teamID: String
    let appIdentifier: String
    let expiresAt: Date?
    let isExpired: Bool
    let allowsGetTask: Bool
    let keychainGroups: [String]
    let iCloudContainers: [String]
    let ubiquityContainers: [String]
    let iCloudServices: [String]
    let hasICloudKeyValueStore: Bool

    static func read(_ profile: ProvisioningProfile) throws -> MobileProvisionAudit {
        guard let data = profile.entitlementsXML.data(using: .utf8),
              let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else {
            throw RorkSignError.invalidProvisioningProfile("Не удалось прочитать Entitlements из mobileprovision.")
        }
        func strings(_ key: String) -> [String] {
            if let values = plist[key] as? [String] { return values }
            if let value = plist[key] as? String { return [value] }
            return []
        }
        let services = strings("com.apple.developer.icloud-services")
        return MobileProvisionAudit(
            teamID: profile.teamIdentifier,
            appIdentifier: profile.applicationIdentifier ?? "Не указан",
            expiresAt: profile.expirationDate,
            isExpired: profile.isExpired(),
            allowsGetTask: (plist["get-task-allow"] as? Bool) ?? false,
            keychainGroups: strings("keychain-access-groups"),
            iCloudContainers: strings("com.apple.developer.icloud-container-identifiers"),
            ubiquityContainers: strings("com.apple.developer.ubiquity-container-identifiers"),
            iCloudServices: services,
            hasICloudKeyValueStore: plist["com.apple.developer.ubiquity-kvstore-identifier"] != nil
        )
    }

    var hasAnyICloudAccess: Bool {
        !iCloudContainers.isEmpty || !ubiquityContainers.isEmpty || !iCloudServices.isEmpty || hasICloudKeyValueStore
    }
}

extension Notification.Name {
    static let signetSigningLog = Notification.Name("SignetSigningLog")
}

enum SignetSigningEngine {
    static func inspectIPA(at url: URL) throws -> IPAApplicationInfo {
        guard let archive = Archive(url: url, accessMode: .read) else {
            throw RorkSignError.invalidArchive("Не удалось открыть IPA как ZIP-архив.")
        }
        guard let entry = archive.first(where: { item in
            let parts = item.path.split(separator: "/")
            return parts.count == 3 &&
                parts[0] == "Payload" &&
                parts[1].hasSuffix(".app") &&
                parts[2] == "Info.plist"
        }) else {
            throw RorkSignError.invalidArchive("В IPA не найден Payload/*.app/Info.plist.")
        }
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("SignetInspect-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let plistURL = folder.appendingPathComponent("Info.plist")
        _ = try archive.extract(entry, to: plistURL)
        let data = try Data(contentsOf: plistURL)
        guard let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let identifier = plist["CFBundleIdentifier"] as? String,
              !identifier.isEmpty else {
            throw RorkSignError.invalidArchive("В Info.plist отсутствует CFBundleIdentifier.")
        }
        let name = (plist["CFBundleDisplayName"] as? String)
            ?? (plist["CFBundleName"] as? String)
            ?? entry.path.split(separator: "/").dropLast().last.map(String.init)
            ?? "Приложение"
        let version = (plist["CFBundleShortVersionString"] as? String) ?? "—"
        return IPAApplicationInfo(bundleIdentifier: identifier, displayName: name, version: version)
    }

    static func validatePKCS12(_ data: Data, password: String) throws -> SigningIdentity {
        try SigningIdentity(pkcs12Data: data, password: password)
    }

    static func validateSigningAssets(p12Data: Data, password: String, profileData: Data) throws -> String {
        let profile = try RorkSigner.decodeProvisioningProfile(profileData)
        guard !profile.isExpired() else {
            throw RorkSignError.invalidProvisioningProfile("Срок действия provisioning profile истёк.")
        }
        let identity = try SigningIdentity(
            provisioningProfile: profile,
            credentialData: p12Data,
            password: password
        )
        guard identity.certificateExpirationDate > Date() else {
            throw RorkSignError.invalidSigningIdentity("Срок действия сертификата истёк.")
        }
        return identity.subjectCommonName
    }

    static func sign(
        ipaURL: URL,
        p12Data: Data,
        password: String,
        profileData: Data,
        bundleIdentifier: String,
        outputURL: URL,
        tweakURLs: [URL] = [],
        weakTweaks: Bool = false,
        editOptions: IPAEditOptions = IPAEditOptions(),
        progress: ((Double, String) -> Void)? = nil
    ) throws -> IPAArchiveSigningReport {
        let profile = try RorkSigner.decodeProvisioningProfile(profileData)
        guard !profile.isExpired() else {
            throw RorkSignError.invalidProvisioningProfile("Срок действия provisioning profile истёк.")
        }
        let identity = try SigningIdentity(
            provisioningProfile: profile,
            credentialData: p12Data,
            password: password
        )
        guard identity.certificateExpirationDate > Date() else {
            throw RorkSignError.invalidSigningIdentity("Срок действия сертификата истёк.")
        }
        guard profile.supportsBundleIdentifier(bundleIdentifier) else {
            throw RorkSignError.invalidProvisioningProfile(
                "Профиль не разрешает Bundle ID \(bundleIdentifier). В профиле: \(profile.authorizedBundleIdentifier ?? "не указан")."
            )
        }
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }
        progress?(0.02, "Проверка сертификата и provisioning profile…")
        let signingInputURL: URL
        if editOptions.requiresNormalization {
            progress?(0.03, "Подготовка IPA: применяю выбранные изменения…")
            signingInputURL = try normalizeIPA(ipaURL, options: editOptions) { fraction, stage in
                progress?(0.02 + fraction * 0.58, stage)
            }
        } else {
            // RorkSign already reads and rebuilds IPA archives. Avoid a redundant
            // unzip/re-zip pass when the user has not requested metadata edits.
            signingInputURL = ipaURL
            progress?(0.60, "Оптимизация: пропускаю лишнюю распаковку IPA…")
        }
        let temporaryWorkspace = editOptions.requiresNormalization
            ? signingInputURL.deletingLastPathComponent()
            : nil
        defer {
            if let temporaryWorkspace {
                try? FileManager.default.removeItem(at: temporaryWorkspace)
            }
        }

        progress?(0.65, "Подпись: запускаю криптографическую обработку…")
        let report = try RorkSigner.signIPA(
            at: signingInputURL,
            outputURL: outputURL,
            identity: identity,
            options: AppSigningOptions(
                bundleIdentifier: bundleIdentifier,
                rootProvisioningProfile: profileData,
                dylibInjections: tweakURLs.map { BundleDylibInjection(sourceURL: $0, installName: "@executable_path/\($0.lastPathComponent)", weak: weakTweaks) },
                codeDirectoryHashingMode: .compatible,
                signingCache: SigningCacheOptions(
                    directoryURL: SignetStorage.folder(SignetStorage.signingCache),
                    readExistingEntries: true
                ),
                diagnostics: SigningDiagnostics(eventHandler: { level, message in
                    let prefix = level == .info ? "INFO" : "DEBUG"
                    progress?(0.65, "Подпись: \(message)")
                    DispatchQueue.main.async {
                        NotificationCenter.default.post(
                            name: .signetSigningLog,
                            object: nil,
                            userInfo: ["line": "[\(prefix)] \(message)"]
                        )
                    }
                })
            )
        )
        progress?(0.94, "Подпись завершена: \(report.signedCodePaths.count) Mach-O, \(report.sealedBundlePaths.count) sealed bundles…")
        progress?(0.97, "Проверяю структуру и Bundle ID выходного IPA…")
        let outputValues = try outputURL.resourceValues(forKeys: [.fileSizeKey])
        guard FileManager.default.fileExists(atPath: outputURL.path),
              let outputSize = outputValues.fileSize, outputSize > 0 else {
            throw RorkSignError.invalidArchive("Подписывающий движок не создал корректный выходной IPA.")
        }
        guard !report.signedCodePaths.isEmpty || !report.cachedCodePaths.isEmpty else {
            throw RorkSignError.invalidArchive("RorkSign не сообщил ни одного обработанного исполняемого файла.")
        }
        let verifiedApp = try inspectIPA(at: outputURL)
        guard verifiedApp.bundleIdentifier == bundleIdentifier else {
            throw RorkSignError.invalidArchive(
                "Bundle ID в готовом IPA не совпадает с запрошенным. Ожидался \(bundleIdentifier), получен \(verifiedApp.bundleIdentifier)."
            )
        }
        guard let outputArchive = Archive(url: outputURL, accessMode: .read),
              outputArchive.contains(where: { entry in
                  let parts = entry.path.split(separator: "/")
                  return parts.count == 3 &&
                      parts[0] == "Payload" &&
                      parts[1].hasSuffix(".app") &&
                      parts[2] == "embedded.mobileprovision"
              }) else {
            throw RorkSignError.invalidArchive("В готовом IPA отсутствует встроенный provisioning profile.")
        }
        progress?(0.99, "Проверка завершена: Bundle ID и provisioning profile на месте.")
        return report
    }


    /// Mirrors Ksign's ZIPFoundation extraction flow: extract into an isolated
    /// work directory, then rebuild a clean IPA for the signing engine.
    /// Directory paths are collected before extraction so a conflicting ZIP
    /// record such as a file named META-INF cannot block META-INF/ contents.
    private static func normalizeIPA(_ sourceURL: URL, options: IPAEditOptions, progress: ((Double, String) -> Void)? = nil) throws -> URL {
        let fileManager = FileManager.default
        let workspace = fileManager.temporaryDirectory
            .appendingPathComponent("SignetIPA-\(UUID().uuidString)", isDirectory: true)
        let root = workspace.appendingPathComponent("ArchiveRoot", isDirectory: true)
        let normalizedURL = workspace.appendingPathComponent("normalized.ipa")

        do {
            try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
            guard let input = Archive(url: sourceURL, accessMode: .read) else {
                throw RorkSignError.invalidArchive("Не удалось открыть исходный IPA как ZIP-архив.")
            }

            let entries = Array(input)
            progress?(0.02, "Анализирую структуру IPA…")
            var directoryPaths = Set<String>()
            var validatedPaths: [(index: Int, path: String, components: [String])] = []
            for (entryIndex, entry) in entries.enumerated() {
                let rawPath = entry.path
                let components = rawPath.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
                guard !rawPath.hasPrefix("/"),
                      !rawPath.contains("\\"),
                      !rawPath.contains("\0"),
                      !components.isEmpty,
                      components.allSatisfy({ $0 != "." && $0 != ".." }) else {
                    throw RorkSignError.invalidArchive("В IPA найден небезопасный путь: \(rawPath)")
                }

                let path = components.joined(separator: "/")
                validatedPaths.append((entryIndex, path, components))

                if entry.type == .directory {
                    directoryPaths.insert(path)
                }
                if components.count > 1 {
                    for length in 1..<components.count {
                        directoryPaths.insert(components.prefix(length).joined(separator: "/"))
                    }
                }
            }

            // Create every directory before extracting files, independent of
            // the order in which ZIP records happen to be stored.
            for path in directoryPaths.sorted(by: { $0.filter({ $0 == "/" }).count < $1.filter({ $0 == "/" }).count }) {
                let destination = path.split(separator: "/").reduce(root) {
                    $0.appendingPathComponent(String($1), isDirectory: true)
                }
                let values = try? fileManager.attributesOfItem(atPath: destination.path)
                if (values?[.type] as? FileAttributeType) == .typeSymbolicLink {
                    try fileManager.removeItem(at: destination)
                } else if values != nil &&
                           (values?[.type] as? FileAttributeType) != .typeDirectory {
                    try fileManager.removeItem(at: destination)
                }
                try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)
            }

            var extractedFiles = Set<String>()
            let filesToExtract = validatedPaths.filter { entries[$0.index].type != .directory && !directoryPaths.contains($0.path) }
            let extractionCount = max(filesToExtract.count, 1)
            var extractionIndex = 0
            for item in filesToExtract {
                // A directory wins if the same ZIP path is also recorded as a
                // file (for example META-INF plus META-INF/manifest).
                guard !directoryPaths.contains(item.path) else { continue }

                var ancestor = root
                for component in item.components.dropLast() {
                    ancestor.appendPathComponent(component, isDirectory: true)
                    let values = try? fileManager.attributesOfItem(atPath: ancestor.path)
                    if (values?[.type] as? FileAttributeType) == .typeSymbolicLink {
                        throw RorkSignError.invalidArchive("Путь IPA проходит через символическую ссылку: \(item.path)")
                    }
                }

                let destination = item.components.reduce(root) {
                    $0.appendingPathComponent($1)
                }
                if extractedFiles.contains(item.path),
                   fileManager.fileExists(atPath: destination.path) {
                    try fileManager.removeItem(at: destination)
                }
                try input.extract(entries[item.index], to: destination)
                extractedFiles.insert(item.path)
                extractionIndex += 1
                progress?(0.05 + 0.55 * Double(extractionIndex) / Double(extractionCount), "Распаковка IPA: \(extractionIndex) из \(extractionCount) файлов")
            }

            progress?(0.62, "Применяю параметры подготовки IPA…")
            try applyEdits(to: root, options: options)

            guard let output = Archive(url: normalizedURL, accessMode: .create) else {
                throw RorkSignError.invalidArchive("Не удалось создать нормализованный IPA.")
            }
            guard let enumerator = fileManager.enumerator(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: []
            ) else {
                throw RorkSignError.invalidArchive("Не удалось прочитать распакованный IPA.")
            }

            var packedURLs: [URL] = []
            for case let fileURL as URL in enumerator {
                let values = try fileURL.resourceValues(forKeys: [.isDirectoryKey])
                if values.isDirectory != true { packedURLs.append(fileURL) }
            }
            let packedCount = max(packedURLs.count, 1)
            for (index, fileURL) in packedURLs.enumerated() {
                let relativePath = String(fileURL.path.dropFirst(root.path.count + 1))
                guard !relativePath.isEmpty else { continue }
                try output.addEntry(
                    with: relativePath,
                    fileURL: fileURL,
                    compressionMethod: .deflate
                )
                progress?(0.65 + 0.35 * Double(index + 1) / Double(packedCount), "Собираю IPA: \(index + 1) из \(packedURLs.count) файлов")
            }
            return normalizedURL
        } catch {
            try? fileManager.removeItem(at: workspace)
            throw error
        }
    }

    private static func applyEdits(to root: URL, options: IPAEditOptions) throws {
        let fm = FileManager.default
        let payload = root.appendingPathComponent("Payload", isDirectory: true)
        guard let apps = try? fm.contentsOfDirectory(at: payload, includingPropertiesForKeys: [.isDirectoryKey]) else { return }
        for app in apps where app.pathExtension.lowercased() == "app" {
            if options.removeAppPlugins {
                let plugins = app.appendingPathComponent("PlugIns", isDirectory: true)
                if fm.fileExists(atPath: plugins.path) { try fm.removeItem(at: plugins) }
            }
            if options.removeWatchPlugins {
                let watch = app.appendingPathComponent("Watch", isDirectory: true)
                if fm.fileExists(atPath: watch.path) { try fm.removeItem(at: watch) }
            }
            let plistURL = app.appendingPathComponent("Info.plist")
            guard let plistData = try? Data(contentsOf: plistURL),
                  var plist = (try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil)) as? [String: Any] else { continue }
            if options.lowerMinimumIOS { plist["MinimumOSVersion"] = "10.0" }
            if options.removeSupportedDevices { plist.removeValue(forKey: "UISupportedDevices") }
            if options.removeURLSchemes { plist.removeValue(forKey: "CFBundleURLTypes") }
            if options.enableFileAccess {
                plist["UIFileSharingEnabled"] = true
                plist["LSSupportsOpeningDocumentsInPlace"] = true
            }
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
            try data.write(to: plistURL, options: .atomic)
        }
    }

}


struct SignerScreen: View {
    @State private var showIPA = false
    @State private var showP12 = false
    @State private var showProfile = false
    @State private var showTweaks = false
    @State private var tweakURLs: [URL] = []
    @State private var weakTweaks = false
    @State private var removeAppPlugins = false
    @State private var removeWatchPlugins = false
    @State private var lowerMinimumIOS = false
    @State private var removeSupportedDevices = false
    @State private var removeURLSchemes = false
    @State private var enableFileAccess = false
    @State private var ipaURL: URL?
    @State private var p12URL: URL?
    @State private var profileURL: URL?
    @State private var profileAudit: MobileProvisionAudit?
    @State private var password = ""
    @State private var showPassword = false
    @State private var bundleID = ""
    @State private var signedBundleID: String?
    @State private var signingProgress = 0.0
    @State private var signingStageIndeterminate = false
    @State private var signingStage = "Подготовка…"
    @State private var signingLogs: [String] = []
    @State private var showSigningLogs = false
    @State private var busy = false
    @State private var status = "Добавь IPA, сертификат и профиль, чтобы начать."
    @State private var error = false
    @State private var outputURL: URL?
    @State private var installing = false
    @State private var localInstallServer: SignetLocalInstallServer?
    @State private var installBackgroundTask: UIBackgroundTaskIdentifier = .invalid

    private var documents: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 11) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Подпись приложения").font(.system(size: 10, weight: .semibold)).tracking(2).foregroundStyle(SignetStyle.pink)
                        Text("Подпись IPA").font(.system(size: 22.5, weight: .bold)).foregroundStyle(SignetStyle.text)
                        Text("Собери комплект и запусти переподпись.").font(.system(size: 10.8)).foregroundStyle(SignetStyle.muted)
                    }
                    Spacer()
                    VStack(spacing: 5) {
                        Image(systemName: "bolt.shield.fill").font(.system(size: 17.1, weight: .bold)).foregroundStyle(SignetStyle.purple)
                        Text("Локально").font(.system(size: 9, weight: .semibold)).tracking(1).foregroundStyle(SignetStyle.green)
                    }
                    .frame(width: 58, height: 58)
                    .signetGlass(cornerRadius: 16)
                    
                }
                HStack(spacing: 8) {
                    signingStatusChip("IPA", ready: ipaURL != nil)
                    signingStatusChip("P12", ready: p12URL != nil)
                    signingStatusChip("PROFILE", ready: profileURL != nil)
                }
                VStack(alignment: .leading, spacing: 13) {
                    HStack {
                        sectionLabel("Приложение")
                        Spacer()
                        Text("Обязательно").font(.system(size: 9, weight: .medium)).foregroundStyle(SignetStyle.muted)
                    }
                    signingFileCard(title: "Исходное приложение", subtitle: ipaURL?.lastPathComponent ?? "Выбери файл .ipa", icon: "app.dashed", ready: ipaURL != nil) { showIPA = true }
                    Rectangle().fill(SignetStyle.line).frame(height: 1)
                    HStack {
                        sectionLabel("Сертификат")
                        Spacer()
                        Text("P12").font(.system(size: 8, weight: .heavy, design: .monospaced)).foregroundStyle(SignetStyle.muted)
                    }
                    signingFileCard(title: "Сертификат P12", subtitle: p12URL?.lastPathComponent ?? "Сертификат с приватным ключом", icon: "key.horizontal.fill", ready: p12URL != nil) { showP12 = true }
                    HStack(spacing: 9) {
                        Image(systemName: "lock.fill").foregroundStyle(SignetStyle.pink)
                        Group {
                            if showPassword { TextField("Пароль сертификата", text: $password) }
                            else { SecureField("Пароль сертификата", text: $password) }
                        }
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        Button { showPassword.toggle() } label: {
                            Image(systemName: showPassword ? "eye.slash" : "eye").foregroundStyle(SignetStyle.muted)
                        }
                    }
                    .font(.system(size: 11.7))
                    .foregroundStyle(SignetStyle.text)
                    .padding(14).signetGlass(cornerRadius: 13)
                    Rectangle().fill(SignetStyle.line).frame(height: 1)
                    HStack {
                        sectionLabel("Профиль подписи")
                        Spacer()
                        Text("Профиль").font(.system(size: 8, weight: .heavy, design: .monospaced)).foregroundStyle(SignetStyle.muted)
                    }
                    signingFileCard(title: "Provisioning profile", subtitle: profileURL?.lastPathComponent ?? "Выбери .mobileprovision", icon: "doc.badge.gearshape", ready: profileURL != nil) { showProfile = true }
                    if let audit = profileAudit {
                        VStack(alignment: .leading, spacing: 10) {
                            sectionLabel("ПРОВЕРКА MOBILEPROVISION")
                            auditRow("Team ID", value: audit.teamID, ok: true)
                            auditRow("App ID", value: audit.appIdentifier, ok: !audit.appIdentifier.isEmpty)
                            auditRow("Срок действия", value: audit.expiresAt.map { DateFormatter.localizedString(from: $0, dateStyle: .medium, timeStyle: .none) } ?? "Не указан", ok: !audit.isExpired)
                            auditRow("Debug entitlement", value: audit.allowsGetTask ? "Разрешён" : "Не разрешён", ok: true)
                            auditRow("Keychain groups", value: audit.keychainGroups.isEmpty ? "Нет" : "\(audit.keychainGroups.count) групп", ok: true)
                            auditRow("iCloud Containers", value: audit.iCloudContainers.isEmpty ? "Нет доступа" : audit.iCloudContainers.joined(separator: ", "), ok: !audit.iCloudContainers.isEmpty)
                            auditRow("Ubiquity Containers", value: audit.ubiquityContainers.isEmpty ? "Нет доступа" : audit.ubiquityContainers.joined(separator: ", "), ok: !audit.ubiquityContainers.isEmpty)
                            auditRow("iCloud Services", value: audit.iCloudServices.isEmpty ? "Не заявлены" : audit.iCloudServices.joined(separator: ", "), ok: !audit.iCloudServices.isEmpty)
                            auditRow("iCloud Key-Value Store", value: audit.hasICloudKeyValueStore ? "Доступ заявлен" : "Нет доступа", ok: audit.hasICloudKeyValueStore)
                            Text(audit.hasAnyICloudAccess ? "Профиль содержит iCloud entitlements. Реальная работа сервиса также зависит от App ID и настроек Apple Developer." : "В профиле не найдены iCloud entitlements. Signet не может добавить права, которых нет в профиле.")
                                .font(.system(size: 9.5)).foregroundStyle(SignetStyle.muted)
                        }
                        .padding(12)
                        .background(SignetStyle.surface2, in: RoundedRectangle(cornerRadius: 13))
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        sectionLabel("TWEAK INJECTION")
                        Button { showTweaks = true } label: {
                            HStack {
                                Image(systemName: "puzzlepiece.extension.fill").foregroundStyle(SignetStyle.pink)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Добавить .dylib твики").font(.system(size: 11.7, weight: .semibold)).foregroundStyle(SignetStyle.text)
                                    Text(tweakURLs.isEmpty ? "Не выбраны · можно пропустить" : "Выбрано: \(tweakURLs.count)").font(.system(size: 10)).foregroundStyle(SignetStyle.muted)
                                }
                                Spacer()
                                Image(systemName: "plus.circle").foregroundStyle(SignetStyle.purple)
                            }.padding(12).background(SignetStyle.surface2).clipShape(RoundedRectangle(cornerRadius: 13))
                        }.buttonStyle(.plain)
                        ForEach(tweakURLs, id: \.standardizedFileURL) { tweak in
                            HStack {
                                Image(systemName: "shippingbox.fill").foregroundStyle(SignetStyle.pink)
                                Text(tweak.lastPathComponent).font(.system(size: 10)).foregroundStyle(SignetStyle.text).lineLimit(1)
                                Spacer()
                                Button { tweakURLs.removeAll { $0 == tweak } } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(SignetStyle.muted) }
                            }
                        }
                        Toggle("Слабая загрузка (weak)", isOn: $weakTweaks)
                            .font(.system(size: 10.5)).tint(SignetStyle.purple)
                        Text("Твики будут добавлены в приложение и подписаны вместе с IPA. Совместимость и разрешения зависят от самого твика и целевого приложения.")
                            .font(.system(size: 9.5)).foregroundStyle(SignetStyle.muted)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        sectionLabel("Модификации IPA")
                        Toggle("Удалить все плагины приложения", isOn: $removeAppPlugins)
                        Toggle("Удалить плагины для часов", isOn: $removeWatchPlugins)
                        Toggle("Понизить требуемую версию iOS до 10.0", isOn: $lowerMinimumIOS)
                        Toggle("Удалить UISupportedDevices", isOn: $removeSupportedDevices)
                        Toggle("Удалить URL-схемы", isOn: $removeURLSchemes)
                        Toggle("Включить доступ к файлам", isOn: $enableFileAccess)
                    }
                    .font(.system(size: 10.5))
                    .tint(SignetStyle.purple)

                    VStack(alignment: .leading, spacing: 8) {
                        sectionLabel("Идентификатор приложения")
                        TextField("com.example.application", text: $bundleID)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .font(.system(size: 11.7, weight: .medium, design: .monospaced))
                            .foregroundStyle(SignetStyle.text)
                            .padding(14).signetGlass(cornerRadius: 13)
                        Text("Bundle ID должен соответствовать разрешениям профиля.")
                            .font(.system(size: 10)).foregroundStyle(SignetStyle.muted)
                    }
                }
                .padding(12).signetGlass(cornerRadius: 18)
                

                Button(action: startSigning) {
                    HStack(spacing: 10) {
                        if busy { ProgressView().tint(Color(hex: 0x08100B)) }
                        Image(systemName: busy ? "gearshape.2.fill" : "bolt.fill")
                        Text(busy ? "Подписываю…" : "Подписать IPA")
                            .tracking(0.7)
                    }
                    .font(.system(size: 11.7, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x08100B))
                    .frame(maxWidth: .infinity).padding(18)
                    .background(SignetStyle.purple, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .disabled(busy || ipaURL == nil || p12URL == nil || profileURL == nil || password.isEmpty || bundleID.isEmpty)
                .opacity((busy || ipaURL == nil || p12URL == nil || profileURL == nil || password.isEmpty || bundleID.isEmpty) ? 0.42 : 1)

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Circle().fill(error ? Color(hex: 0xFF7777) : (busy ? SignetStyle.amber : SignetStyle.green)).frame(width: 7, height: 7)
                        Text(error ? "Ошибка" : (busy ? "Выполняется" : "Состояние")).font(.system(size: 9, weight: .heavy, design: .monospaced)).tracking(1)
                            .foregroundStyle(error ? Color(hex: 0xFF7777) : SignetStyle.muted)
                        Spacer()
                        Text(busy ? "Работаю" : (error ? "Проверка" : "Готово")).font(.system(size: 8, weight: .black, design: .monospaced)).foregroundStyle(busy ? SignetStyle.amber : SignetStyle.muted)
                    }
                    Text(status).font(.system(size: 10.8)).foregroundStyle(SignetStyle.text)
                    if busy {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 8) {
                                Text(signingStage)
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundStyle(SignetStyle.muted)
                                    .lineLimit(2)
                                Spacer(minLength: 4)
                                if signingStageIndeterminate {
                                    Text("В ПРОЦЕССЕ")
                                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                                        .foregroundStyle(SignetStyle.amber)
                                } else {
                                    Text("\(Int(signingProgress * 100))%")
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .foregroundStyle(SignetStyle.text)
                                }
                            }
                            if signingStageIndeterminate {
                                ProgressView().progressViewStyle(.linear).tint(SignetStyle.purple)
                            } else {
                                ProgressView(value: signingProgress).progressViewStyle(.linear).tint(SignetStyle.purple)
                            }
                            Button {
                                showSigningLogs = true
                            } label: {
                                Label("Открыть журнал подписи", systemImage: "doc.text.magnifyingglass")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(SignetStyle.purple)
                            }
                            .buttonStyle(.plain)
                        }
                    } else if !signingLogs.isEmpty {
                        Button {
                            showSigningLogs = true
                        } label: {
                            Label("Открыть журнал подписи", systemImage: "doc.text.magnifyingglass")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(SignetStyle.purple)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(12).signetGlass(cornerRadius: 15)
                

                if let outputURL {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 9) {
                            Image(systemName: "checkmark.seal.fill").foregroundStyle(SignetStyle.green)
                            Text("IPA готова").font(.system(size: 10, weight: .black, design: .monospaced)).tracking(1).foregroundStyle(SignetStyle.green)
                        }
                        Text(outputURL.lastPathComponent).font(.system(size: 10.8, weight: .semibold)).foregroundStyle(SignetStyle.text).lineLimit(2)
                        Button {
                            Task { await startDirectInstall() }
                        } label: {
                            Label(installing ? "Подготовка установки…" : "Установить", systemImage: "arrow.down.to.line")
                                .font(.system(size: 12.6, weight: .semibold)).foregroundStyle(.white)
                                .frame(maxWidth: .infinity).padding(13).background(SignetStyle.purple, in: RoundedRectangle(cornerRadius: 12))
                        }
                        .disabled(installing)
                        ShareLink(item: outputURL) {
                            Label("Экспортировать IPA", systemImage: "square.and.arrow.down")
                                .font(.system(size: 10.8, weight: .medium)).foregroundStyle(SignetStyle.purple)
                                .frame(maxWidth: .infinity).padding(10)
                        }
                        Text("IPA остаётся на iPhone. HTTPS-манифест получает Bundle ID, название, версию и временную localhost-ссылку; сам IPA не загружается.")
                            .font(.system(size: 10)).foregroundStyle(SignetStyle.muted)
                        if localInstallServer != nil {
                            Button {
                                localInstallServer?.stop()
                                localInstallServer = nil
                                if installBackgroundTask != .invalid {
                                    UIApplication.shared.endBackgroundTask(installBackgroundTask)
                                    installBackgroundTask = .invalid
                                }
                                status = "Локальная раздача IPA остановлена."
                            } label: {
                                Label("Остановить установку", systemImage: "stop.circle")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(SignetStyle.muted)
                                    .frame(maxWidth: .infinity).padding(8)
                            }
                        }
                    }
                    .padding(12).signetGlass(cornerRadius: 17)
                    
                }

                Text("Для Ad Hoc установки профиль должен содержать UDID этого iPhone. Не закрывай Signet, пока iOS не начнёт загрузку.")
                    .font(.system(size: 10)).foregroundStyle(SignetStyle.muted).padding(.horizontal, 2)
            }
            .padding(.horizontal, 18).padding(.top, 9).padding(.bottom, 28)
        }
        .background {
            SignetDocumentPicker(isPresented: $showIPA, allowedContentTypes: [.item], allowsMultipleSelection: false) { urls in
                guard let url = urls.first,
                      let localURL = copyIntoSignetFolder(url, subfolder: SignetStorage.unsignedApps) else { return }
                ipaURL = localURL
                outputURL = nil
                do {
                    let app = try SignetSigningEngine.inspectIPA(at: localURL)
                    bundleID = app.bundleIdentifier
                    status = "IPA прочитан: \(app.displayName) · \(app.bundleIdentifier) · v\(app.version)"
                    error = false
                    if let profileURL,
                       let profileData = try? Data(contentsOf: profileURL),
                       let profile = try? RorkSigner.decodeProvisioningProfile(profileData),
                       !profile.supportsBundleIdentifier(app.bundleIdentifier) {
                        status = "Bundle ID IPA не разрешён выбранным профилем. Нужен профиль для \(app.bundleIdentifier)."
                        error = true
                    }
                } catch {
                    status = "Не удалось прочитать IPA: \(error.localizedDescription)"
                    self.error = true
                }
            }
            SignetDocumentPicker(isPresented: $showP12, allowedContentTypes: [.item], allowsMultipleSelection: false) { urls in
                if let url = urls.first { p12URL = copyIntoSignetFolder(url, subfolder: SignetStorage.certificates); outputURL = nil }
            }
            SignetDocumentPicker(isPresented: $showProfile, allowedContentTypes: [.item], allowsMultipleSelection: false) { urls in
                if let url = urls.first {
                    profileURL = copyIntoSignetFolder(url, subfolder: SignetStorage.profiles)
                    if let localURL = profileURL, let data = try? Data(contentsOf: localURL), let profile = try? RorkSigner.decodeProvisioningProfile(data) {
                        if let authorized = profile.explicitAuthorizedBundleIdentifier { bundleID = authorized }
                        profileAudit = try? MobileProvisionAudit.read(profile)

                        status = "Профиль прочитан · Team ID: \(profile.teamIdentifier) · Entitlements проверены"
                        error = false
                    }
                }
            }
            SignetDocumentPicker(isPresented: $showTweaks, allowedContentTypes: [.item], allowsMultipleSelection: true) { urls in
                for url in urls where url.pathExtension.lowercased() == "dylib" {
                    if let local = copyIntoSignetFolder(url, subfolder: SignetStorage.tweaks), !tweakURLs.contains(local) { tweakURLs.append(local) }
                }
                if urls.contains(where: { $0.pathExtension.lowercased() != "dylib" }) {
                    status = "Пока поддерживаются отдельные .dylib файлы. .deb-пакеты требуют отдельной распаковки."
                }
            }
        }
        .onAppear(perform: loadSavedSigningAssets)
        .onReceive(NotificationCenter.default.publisher(for: .signetSigningLog)) { notification in
            guard let line = notification.userInfo?["line"] as? String else { return }
            signingLogs.append(line)
            if signingLogs.count > 600 { signingLogs.removeFirst(signingLogs.count - 600) }
        }
        .sheet(isPresented: $showSigningLogs) {
            SigningLogSheet(logs: signingLogs)
                .preferredColorScheme(.dark)
        }
    }

    private func auditRow(_ title: String, value: String, ok: Bool) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: ok ? "checkmark.circle.fill" : "minus.circle")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(ok ? SignetStyle.green : SignetStyle.amber)
            Text(title).font(.system(size: 10, weight: .medium)).foregroundStyle(SignetStyle.muted)
            Spacer(minLength: 8)
            Text(value).font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(SignetStyle.text).multilineTextAlignment(.trailing).textSelection(.enabled)
        }
    }

    private func startDirectInstall() async {
        guard let outputURL else { return }
        installing = true
        error = false
        status = "Запускаю локальную раздачу IPA…"
        localInstallServer?.stop()
        localInstallServer = nil
        let server = SignetLocalInstallServer()
        do {
            let packageURL = try server.start(ipa: outputURL)
            localInstallServer = server
            installBackgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Signet OTA install") {
                server.stop()
                if installBackgroundTask != .invalid {
                    UIApplication.shared.endBackgroundTask(installBackgroundTask)
                    installBackgroundTask = .invalid
                }
            }
            guard var components = URLComponents(string: "https://api.palera.in/genPlist") else {
                throw NSError(domain: "SignetInstall", code: 1, userInfo: [NSLocalizedDescriptionKey: "Не удалось подготовить HTTPS-манифест."])
            }
            components.queryItems = [
                URLQueryItem(name: "bundleid", value: signedBundleID ?? bundleID),
                URLQueryItem(name: "name", value: outputURL.deletingPathExtension().lastPathComponent),
                URLQueryItem(name: "version", value: "1.0"),
                URLQueryItem(name: "fetchurl", value: packageURL)
            ]
            guard let manifestURL = components.url else {
                throw NSError(domain: "SignetInstall", code: 2, userInfo: [NSLocalizedDescriptionKey: "Некорректная ссылка манифеста."])
            }
            status = "Проверяю HTTPS-манифест установки…"
            let (_, response) = try await URLSession.shared.data(from: manifestURL)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                throw NSError(domain: "SignetInstall", code: 3, userInfo: [NSLocalizedDescriptionKey: "Сервис манифеста недоступен. Проверь интернет и повтори."])
            }
            var allowed = CharacterSet.alphanumerics
            allowed.insert(charactersIn: "-._~")
            let encodedManifest = manifestURL.absoluteString.addingPercentEncoding(withAllowedCharacters: allowed) ?? manifestURL.absoluteString
            guard let installURL = URL(string: "itms-services://?action=download-manifest&url=\(encodedManifest)") else {
                throw NSError(domain: "SignetInstall", code: 4, userInfo: [NSLocalizedDescriptionKey: "Не удалось сформировать ссылку iOS Installer."])
            }
            status = "Открываю системную установку iOS…"
            installing = false
            UIApplication.shared.open(installURL) { opened in
                if opened {
                    status = "Запрос отправлен iOS. Дождись системного окна установки."
                } else {
                    status = "iOS не приняла ссылку установки. Проверь совместимость сертификата и профиля."
                    error = true
                }
            }
        } catch {
            server.stop()
            localInstallServer = nil
            installing = false
            status = "Ошибка прямой установки: \(error.localizedDescription)"
            self.error = true
            if installBackgroundTask != .invalid {
                UIApplication.shared.endBackgroundTask(installBackgroundTask)
                installBackgroundTask = .invalid
            }
        }
    }

    private func loadSavedSigningAssets() {
        let defaults = UserDefaults.standard
        p12URL = nil
        profileURL = nil
        password = ""
        var issues: [String] = []

        if let name = defaults.string(forKey: "signet.activeP12") {
            let url = SignetStorage.storedFile(named: name, in: SignetStorage.certificates)
            if FileManager.default.fileExists(atPath: url.path),
               let savedPassword = P12PasswordVault.password(for: name),
               let data = try? Data(contentsOf: url),
               let identity = try? SignetSigningEngine.validatePKCS12(data, password: savedPassword),
               identity.certificateExpirationDate > Date() {
                p12URL = url
                password = savedPassword
            } else {
                issues.append("Сохранённый P12 отсутствует, пароль недоступен или сертификат истёк")
            }
        }

        if let name = defaults.string(forKey: "signet.activeProfile") {
            let url = SignetStorage.storedFile(named: name, in: SignetStorage.profiles)
            if FileManager.default.fileExists(atPath: url.path),
               let data = try? Data(contentsOf: url),
               let profile = try? RorkSigner.decodeProvisioningProfile(data),
               !profile.isExpired() {
                profileURL = url
                profileAudit = try? MobileProvisionAudit.read(profile)
                if let authorized = profile.explicitAuthorizedBundleIdentifier {
                    bundleID = authorized
                }
            } else {
                issues.append("Сохранённый provisioning profile отсутствует или истёк")
            }
        }

        if p12URL != nil && profileURL != nil {
            status = "Сохранённые сертификат и профиль автоматически подключены. Перед подписью Signet проверит их совместимость."
            error = false
        } else if !issues.isEmpty {
            status = issues.joined(separator: ". ") + "."
            error = true
        } else {
            status = "Сохрани P12 с проверенным паролем и provisioning profile в разделе «Сертификаты»."
            error = false
        }
    }

    private func signingStatusChip(_ title: String, ready: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: ready ? "checkmark.circle.fill" : "circle.dashed")
            Text(title)
        }
        .font(.system(size: 9, weight: .heavy, design: .monospaced))
        .foregroundStyle(ready ? SignetStyle.green : SignetStyle.muted)
        .frame(maxWidth: .infinity).padding(.vertical, 10)
        .signetGlass(cornerRadius: 11)
        
    }

    private func signingFileCard(title: String, subtitle: String, icon: String, ready: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 15.3, weight: .semibold))
                    .foregroundStyle(ready ? SignetStyle.green : SignetStyle.pink)
                    .frame(width: 43, height: 43)
                    .background((ready ? SignetStyle.green : SignetStyle.pink).opacity(0.11), in: RoundedRectangle(cornerRadius: 13))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 10.8, weight: .bold)).foregroundStyle(SignetStyle.text)
                    Text(subtitle).font(.system(size: 10)).foregroundStyle(SignetStyle.muted).lineLimit(2)
                }
                Spacer(minLength: 0)
                Image(systemName: ready ? "checkmark.circle.fill" : "plus.circle.fill")
                    .font(.system(size: 16.2)).foregroundStyle(ready ? SignetStyle.green : SignetStyle.muted)
            }
            .padding(11).signetGlass(cornerRadius: 14)
        }
        .buttonStyle(.plain)
    }

    private func sectionLabel(_ value: String) -> some View {
        Text(value).font(.system(size: 10, weight: .semibold)).tracking(1.1).foregroundStyle(SignetStyle.muted)
    }

    private func filePickerRow(title: String, subtitle: String, icon: String, ready: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 16.2, weight: .semibold))
                    .foregroundStyle(ready ? SignetStyle.green : SignetStyle.purple)
                    .frame(width: 43, height: 43).background((ready ? SignetStyle.green : SignetStyle.purple).opacity(0.13)).clipShape(RoundedRectangle(cornerRadius: 13))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 11.7, weight: .semibold)).foregroundStyle(SignetStyle.text)
                    Text(subtitle).font(.system(size: 10)).foregroundStyle(SignetStyle.muted).lineLimit(2)
                }
                Spacer(minLength: 0)
                Image(systemName: ready ? "checkmark.circle.fill" : "plus.circle")
                    .font(.system(size: 17.1)).foregroundStyle(ready ? SignetStyle.green : SignetStyle.muted)
            }.padding(12).background(SignetStyle.surface2).clipShape(RoundedRectangle(cornerRadius: 15))
        }.buttonStyle(.plain)
    }

    private func copyIntoSignetFolder(_ source: URL, subfolder: String) -> URL? {
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        do {
            try SignetStorage.ensureStructure()
            let folder = SignetStorage.folder(subfolder)
            let destination = folder.appendingPathComponent(source.lastPathComponent)
            if source.standardizedFileURL == destination.standardizedFileURL { return destination }
            if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
            try FileManager.default.copyItem(at: source, to: destination)
            return destination
        } catch {
            status = "Не удалось сохранить файл в SignetFolder: \(error.localizedDescription)"
            self.error = true
            return nil
        }
    }

    private func startSigning() {
        guard let ipaURL, let p12URL, let profileURL else { return }
        busy = true
        error = false
        signingLogs.removeAll(keepingCapacity: true)
        outputURL = nil
        signedBundleID = nil
        signingProgress = 0.01
        signingStageIndeterminate = false
        signingStage = "Проверка входных данных"
        status = "Проверяю сертификат, пароль и provisioning profile…"
        let passwordValue = password
        let requestedBundleValue = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        let selectedTweaks = tweakURLs
        let weakMode = weakTweaks
        let editOptions = IPAEditOptions(removeAppPlugins: removeAppPlugins, removeWatchPlugins: removeWatchPlugins, lowerMinimumIOS: lowerMinimumIOS, removeSupportedDevices: removeSupportedDevices, removeURLSchemes: removeURLSchemes, enableFileAccess: enableFileAccess)
        let outputFolder = SignetStorage.folder(SignetStorage.signedApps)
        let output = outputFolder.appendingPathComponent(ipaURL.deletingPathExtension().lastPathComponent + "-signed.ipa")
        Task.detached(priority: .userInitiated) {
            do {
                try SignetStorage.ensureStructure()
                try FileManager.default.createDirectory(at: outputFolder, withIntermediateDirectories: true)
                let p12 = try Data(contentsOf: p12URL)
                let profileData = try Data(contentsOf: profileURL)
                let profile = try RorkSigner.decodeProvisioningProfile(profileData)
                let finalBundleValue = requestedBundleValue
                guard !finalBundleValue.isEmpty,
                      profile.supportsBundleIdentifier(finalBundleValue) else {
                    throw RorkSignError.invalidProvisioningProfile(
                        "Provisioning profile не разрешает Bundle ID \(finalBundleValue). Signet сохраняет исходный идентификатор и не подменяет его случайным."
                    )
                }
                DispatchQueue.main.async {
                    signingProgress = 0.02
                    signingStage = "Подготовка IPA"
                    status = editOptions.requiresNormalization
                        ? "Применяю изменения к IPA…"
                        : "Использую прямой путь подписи без лишней распаковки…"
                    signedBundleID = finalBundleValue
                }
                let signingReport = try SignetSigningEngine.sign(
                    ipaURL: ipaURL,
                    p12Data: p12,
                    password: passwordValue,
                    profileData: profileData,
                    bundleIdentifier: finalBundleValue,
                    outputURL: output,
                    tweakURLs: selectedTweaks,
                    weakTweaks: weakMode,
                    editOptions: editOptions,
                    progress: { fraction, stage in
                        DispatchQueue.main.async {
                            signingProgress = fraction
                            signingStage = stage
                            signingStageIndeterminate = stage.hasPrefix("Подпись:") || stage.contains("криптографическую подпись") || stage.contains("подписывает приложение")
                            status = stage
                        }
                    }
                )
                DispatchQueue.main.async {
                    signingLogs.append("[INFO] Готово: \(signingReport.signedCodePaths.count) Mach-O подписано, \(signingReport.cachedCodePaths.count) взято из cache, \(signingReport.sealedBundlePaths.count) bundle sealed.")
                    signingProgress = 1
                    signingStageIndeterminate = false
                    signingStage = "Готово"
                    busy = false
                    outputURL = output
                    status = "Подпись завершена. IPA готова. Bundle ID: \(finalBundleValue)"
                    error = false
                }
            } catch {
                DispatchQueue.main.async {
                    busy = false
                    signingProgress = 0
                    signingStageIndeterminate = false
                    signingStage = "Ошибка"
                    status = error.localizedDescription
                    self.error = true
                }
            }
        }
    }
}



private struct SigningLogSheet: View {
    @Environment(\.dismiss) private var dismiss
    let logs: [String]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 7) {
                    if logs.isEmpty {
                        Text("Журнал появится после начала обработки.")
                            .font(.system(size: 12))
                            .foregroundStyle(SignetStyle.muted)
                    } else {
                        ForEach(Array(logs.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(SignetStyle.text)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(14)
            }
            .background(SignetStyle.background)
            .navigationTitle("Журнал подписи")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Готово") { dismiss() }
                        .foregroundStyle(SignetStyle.purple)
                }
                ToolbarItem(placement: .navigationBarLeading) {
                    ShareLink(item: logs.joined(separator: "\n")) {
                        Image(systemName: "square.and.arrow.up")
                            .foregroundStyle(SignetStyle.purple)
                    }
                    .disabled(logs.isEmpty)
                }
            }
        }
    }
}

/// Streams a signed IPA from the app's loopback interface. The IPA itself is
/// never uploaded; only install metadata and this temporary localhost URL are
/// sent to the HTTPS manifest provider required by Apple's itms-services flow.
final class SignetLocalInstallServer: @unchecked Sendable {
    private let lock = NSLock()
    private var listener: Int32 = -1
    private var running = false
    private var port: UInt16 = 0
    private var ipaURL: URL?
    private let token = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    private let queue = DispatchQueue(label: "com.signet.local-ota", qos: .userInitiated, attributes: .concurrent)

    func start(ipa: URL) throws -> String {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { throw posixError() }
        var reuse: Int32 = 1
        _ = setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))
        var noPipe: Int32 = 1
        _ = setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noPipe, socklen_t(MemoryLayout<Int32>.size))
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = 0
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        let bound = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
        }
        guard bound == 0, listen(fd, 8) == 0 else { let code = errno; close(fd); throw NSError(domain: NSPOSIXErrorDomain, code: Int(code)) }
        var actual = sockaddr_in()
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let named = withUnsafeMutablePointer(to: &actual) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &length) }
        }
        guard named == 0 else { let code = errno; close(fd); throw NSError(domain: NSPOSIXErrorDomain, code: Int(code)) }
        lock.lock()
        listener = fd
        port = UInt16(bigEndian: actual.sin_port)
        ipaURL = ipa
        running = true
        lock.unlock()
        queue.async { [weak self] in self?.acceptLoop(fd) }
        return "http://127.0.0.1:\(port)/\(token)/app.ipa"
    }

    func stop() {
        lock.lock()
        running = false
        let fd = listener
        listener = -1
        port = 0
        ipaURL = nil
        lock.unlock()
        if fd >= 0 { close(fd) }
    }

    private func acceptLoop(_ fd: Int32) {
        while true {
            lock.lock()
            let active = running && listener == fd
            lock.unlock()
            if !active { return }
            var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            guard poll(&p, 1, 500) > 0, p.revents & Int16(POLLIN) != 0 else { continue }
            let client = accept(fd, nil, nil)
            if client >= 0 {
                var noPipe: Int32 = 1
                _ = setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &noPipe, socklen_t(MemoryLayout<Int32>.size))
                queue.async { [weak self] in self?.serve(client) }
            }
        }
    }

    private func serve(_ fd: Int32) {
        defer { close(fd) }
        var data = Data()
        var bytes = [UInt8](repeating: 0, count: 4096)
        while data.count < 32768 {
            let count = recv(fd, &bytes, bytes.count, 0)
            if count <= 0 { return }
            data.append(contentsOf: bytes[0..<count])
            if data.range(of: Data("\r\n\r\n".utf8)) != nil { break }
        }
        guard let headerEnd = data.range(of: Data("\r\n\r\n".utf8)),
              let header = String(data: data[..<headerEnd.lowerBound], encoding: .utf8),
              let first = header.components(separatedBy: "\r\n").first else { return }
        let parts = first.split(separator: " ")
        guard parts.count >= 2, parts[1] == "/\(token)/app.ipa",
              parts[0] == "GET" || parts[0] == "HEAD" else {
            send(fd, text: "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
            return
        }
        lock.lock()
        let file = ipaURL
        let active = running
        lock.unlock()
        guard active, let file, let handle = try? FileHandle(forReadingFrom: file),
              let size = try? handle.seekToEnd() else {
            send(fd, text: "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
            return
        }
        let rangeLine = header.components(separatedBy: "\r\n").first { $0.lowercased().hasPrefix("range:") }
        var start: UInt64 = 0
        var end: UInt64 = size == 0 ? 0 : size - 1
        var status = "200 OK"
        var extra = ""
        if let rangeLine, let value = rangeLine.split(separator: ":", maxSplits: 1).last {
            let spec = value.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "bytes=", with: "")
            let bounds = spec.split(separator: "-", maxSplits: 1)
            if bounds.count == 2, let lower = UInt64(bounds[0]), lower < size {
                start = lower
                if let upper = UInt64(bounds[1]) { end = min(upper, size - 1) }
                status = "206 Partial Content"
                extra = "Content-Range: bytes \(start)-\(end)/\(size)\r\n"
            }
        }
        let length = size == 0 ? 0 : end - start + 1
        let response = "HTTP/1.1 \(status)\r\nContent-Type: application/octet-stream\r\nContent-Length: \(length)\r\nAccept-Ranges: bytes\r\n\(extra)Connection: close\r\n\r\n"
        guard send(fd, text: response) else { try? handle.close(); return }
        if parts[0] == "HEAD" { try? handle.close(); return }
        _ = try? handle.seek(toOffset: start)
        var remaining = length
        while remaining > 0 {
            lock.lock()
            let stillRunning = running
            lock.unlock()
            guard stillRunning else { break }
            let amount = Int(min(UInt64(1024 * 1024), remaining))
            guard let chunk = try? handle.read(upToCount: amount), !chunk.isEmpty, send(fd, data: chunk) else { break }
            remaining -= UInt64(chunk.count)
        }
        try? handle.close()
    }

    private func send(_ fd: Int32, text: String) -> Bool { send(fd, data: Data(text.utf8)) }
    private func send(_ fd: Int32, data: Data) -> Bool {
        var offset = 0
        return data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return true }
            while offset < data.count {
                let count = Darwin.send(fd, base.advanced(by: offset), data.count - offset, 0)
                if count < 0 && errno == EINTR { continue }
                if count <= 0 { return false }
                offset += count
            }
            return true
        }
    }
    private func posixError() -> NSError { NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
}
