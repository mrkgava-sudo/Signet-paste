import Foundation
import Security
import UIKit
import SwiftUI
import UniformTypeIdentifiers
import PhotosUI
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
    var displayName: String? = nil
    var bundleVersion: String? = nil
    var customIconPNG: Data? = nil
}

enum SignetSigningEngine {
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
        tweaks: [SignetTweakPackage] = [],
        weakTweaks: Bool = false,
        editOptions: IPAEditOptions = IPAEditOptions(),
        customEntitlementsXML: String? = nil,
        progress: (Double, String, Bool) -> Void = { _, _, _ in }
    ) throws {
        progress(0.02, "Проверяю сертификат и профиль…", false)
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
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }
        let ipa = try KSignIPA.prepare(ipaURL, options: editOptions) { fraction, message in
            progress(0.05 + 0.40 * fraction, message, false)
        }
        defer { try? FileManager.default.removeItem(at: ipa.workspace) }

        progress(0.47, "Подписываю приложение…", true)
        try KSignSigner.signAll(
            in: ipa,
            bundleIdentifier: bundleIdentifier,
            profileData: profileData,
            profile: profile,
            identity: identity,
            tweaks: tweaks,
            weakTweaks: weakTweaks,
            rootEntitlementsXML: customEntitlementsXML
        )
        progress(0.82, "Собираю IPA…", false)
        try KSignIPA.pack(ipa, to: outputURL) { fraction, message in
            progress(0.83 + 0.16 * fraction, message, false)
        }
        let outputValues = try outputURL.resourceValues(forKeys: [.fileSizeKey])
        guard FileManager.default.fileExists(atPath: outputURL.path),
              let outputSize = outputValues.fileSize, outputSize > 0 else {
            throw RorkSignError.invalidArchive("Подписывающий движок не создал корректный выходной IPA.")
        }
        progress(1.0, "Готово", false)
    }


}


struct SignerScreen: View {
    @State private var showIPA = false
    @State private var showP12 = false
    @State private var showProfile = false
    @State private var showTweaks = false
    @State private var tweaks: [SignetTweakPackage] = []
    @State private var unpackingTweak = false
    @State private var p12Prompt: P12Prompt?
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
    @State private var password = ""
    @State private var showPassword = false
    @State private var bundleID = ""
    @State private var signedBundleID: String?
    @State private var progress: Double = 0
    @State private var indeterminate = false
    @State private var ipaDetails = ""
    @State private var ipaBundleID = ""
    @State private var ipaIcon: UIImage?
    @State private var profilePattern = ""
    @State private var profileExplicitID: String?
    @State private var busy = false
    @State private var status = "Добавь IPA, сертификат и профиль, чтобы начать."
    @State private var error = false
    @State private var outputURL: URL?
    @State private var installing = false
    @State private var localInstallServer: SignetLocalInstallServer?
    @State private var installBackgroundTask: UIBackgroundTaskIdentifier = .invalid
    @State private var showSettings = false
    @State private var savedIPAs: [URL] = []
    @State private var savedP12s: [URL] = []
    @State private var savedProfiles: [URL] = []
    @State private var signedHistory: [URL] = []
    @AppStorage("signet.autoInstall") private var autoInstall = true
    @State private var showEntitlements = false
    @State private var entitlementsOverride: String?
    @State private var ipaName = ""
    @State private var ipaVersion = ""
    @State private var customName = ""
    @State private var customVersion = ""
    @AppStorage("signet.creditsShown") private var creditsShown = false
    @State private var showCredits = false
    @State private var showIconPicker = false
    @State private var showAppEdits = false
    @State private var showAdvanced = false
    @State private var photoItem: PhotosPickerItem?
    @State private var customIconData: Data?
    @State private var customIconPreview: UIImage?
    @StateObject private var appearance = SignetAppearance.shared

    private var documents: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }

    var body: some View {
        cardBody
    }

    private var cardBody: some View {
        ScrollView {
            VStack(spacing: 14) {
                SignetScreenHeader(title: "Подпись", subtitle: "IPA, сертификат и профиль", eyebrow: "Signet")
                heroCard
                appCard
                certCard
                profileCard
                advancedCard
                signButton
                if let outputURL { resultCard(outputURL) }
                if !signedHistory.isEmpty { historyCard }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 204)
        }
        .scrollIndicators(.hidden)
        .background(SignetBackdrop())
        .overlay(alignment: .bottom) { signingStatusBar }
        .navigationBarTitleDisplayMode(.inline)
        .tint(SignetStyle.purple)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape.fill").foregroundStyle(SignetStyle.text)
                }
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsPanel()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showEntitlements) {
            EntitlementsEditorSheet(profileURL: profileURL, bundleID: bundleID, customXML: $entitlementsOverride)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showCredits) {
            CreditsSheet()
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
        .photosPicker(isPresented: $showIconPicker, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { newItem in
            loadPhoto(newItem)
        }
        .fileImporter(isPresented: $showIPA, allowedContentTypes: [.ipaArchive, .archive, .item], allowsMultipleSelection: false) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            guard url.pathExtension.lowercased() == "ipa" else {
                status = "Выбери файл .ipa."
                error = true
                return
            }
            if let local = copyIntoSignetFolder(url, subfolder: SignetStorage.unsignedApps) {
                selectIPA(local)
            }
        }
        .fileImporter(isPresented: $showP12, allowedContentTypes: [.pkcs12Bundle, .data, .item], allowsMultipleSelection: false) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            guard url.pathExtension.lowercased() == "p12" else {
                status = "Выбери сертификат .p12."
                error = true
                return
            }
            if let local = copyIntoSignetFolder(url, subfolder: SignetStorage.certificates) {
                selectP12(local)
            }
        }
        .fileImporter(isPresented: $showProfile, allowedContentTypes: [.provisioningProfile, .data, .item], allowsMultipleSelection: false) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            guard url.pathExtension.lowercased() == "mobileprovision" else {
                status = "Выбери файл .mobileprovision."
                error = true
                return
            }
            if let local = copyIntoSignetFolder(url, subfolder: SignetStorage.profiles) {
                selectProfile(local)
            }
        }
        .fileImporter(isPresented: $showTweaks, allowedContentTypes: [.dylibLibrary, .data, .item], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                addTweakFiles(urls)
            }
        }
        .sheet(item: $p12Prompt) { item in
            P12PasswordSheet(filename: item.id, fileURL: SignetStorage.storedFile(named: item.id, in: SignetStorage.certificates)) { result in
                if let saved = P12PasswordVault.password(for: item.id) {
                    password = saved
                }
                outputURL = nil
                status = result
                error = false
            }
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
        }
        .onAppear {
            refreshSaved()
            loadSavedSigningAssets()
            if !creditsShown {
                creditsShown = true
                showCredits = true
            }
        }
    }

    private var legacyBody: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    if let heroIcon = customIconPreview ?? ipaIcon {
                        Image(uiImage: heroIcon)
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
                            Image(systemName: "app.dashed")
                                .font(.title2.weight(.semibold))
                                .foregroundStyle(.white)
                        }
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(heroTitle).font(.headline).foregroundStyle(SignetStyle.text).lineLimit(1)
                        Text(bundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Bundle ID не определён" : bundleID)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(SignetStyle.muted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    if !busy, !error, outputURL != nil {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.title3)
                            .foregroundStyle(SignetStyle.green)
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                fileRow(
                    title: "Исходный IPA",
                    subtitle: ipaURL == nil ? "Выбери .ipa из Файлов или библиотеки" : (ipaDetails.isEmpty ? (ipaURL?.lastPathComponent ?? "") : ipaDetails),
                    icon: "shippingbox.fill",
                    tint: SignetStyle.purple,
                    ready: ipaURL != nil,
                    saved: savedIPAs,
                    choose: { showIPA = true },
                    pick: { url in selectIPA(url) }
                )
                if ipaURL != nil {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { showAppEdits.toggle() }
                    } label: {
                        HStack {
                            Label("Название, версия и иконка", systemImage: "paintbrush")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(SignetStyle.text)
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(SignetStyle.muted)
                                .rotationEffect(.degrees(showAppEdits ? 180 : 0))
                        }
                    }
                    .buttonStyle(.plain)
                    if showAppEdits {
                        HStack(spacing: 12) {
                            if let customIconPreview {
                                Image(uiImage: customIconPreview)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: 40, height: 40)
                                    .clipped()
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            } else {
                                SignetRowIcon(name: "photo", tint: SignetStyle.pink)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Иконка приложения").font(.subheadline.weight(.semibold)).foregroundStyle(SignetStyle.text)
                                Text(customIconData == nil ? "По умолчанию из IPA" : "Своя иконка")
                                    .font(.caption).foregroundStyle(SignetStyle.muted)
                            }
                            Spacer(minLength: 8)
                            Button("Выбрать") { showIconPicker = true }
                                .buttonStyle(.borderless)
                                .font(.footnote.weight(.semibold))
                            if customIconData != nil {
                                Button(role: .destructive) {
                                    customIconData = nil
                                    customIconPreview = nil
                                    photoItem = nil
                                } label: {
                                    Image(systemName: "xmark.circle.fill").foregroundStyle(SignetStyle.muted)
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                        TextField("Название приложения", text: $customName)
                        TextField("Версия", text: $customVersion)
                    }
                }
            } header: {
                Text("Приложение")
            }

            Section {
                fileRow(
                    title: "Сертификат P12",
                    subtitle: p12URL?.lastPathComponent ?? "Сертификат с приватным ключом",
                    icon: "key.horizontal.fill",
                    tint: SignetStyle.amber,
                    ready: p12URL != nil,
                    saved: savedP12s,
                    choose: { showP12 = true },
                    pick: { url in selectP12(url) }
                )
                if p12URL != nil {
                    HStack(spacing: 10) {
                        Image(systemName: "lock.fill").foregroundStyle(SignetStyle.amber)
                        Group {
                            if showPassword { TextField("Пароль сертификата", text: $password) }
                            else { SecureField("Пароль сертификата", text: $password) }
                        }
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        Button { showPassword.toggle() } label: {
                            Image(systemName: showPassword ? "eye.slash" : "eye").foregroundStyle(SignetStyle.muted)
                        }
                        .buttonStyle(.borderless)
                    }
                }
            } header: {
                Text("Сертификат")
            } footer: {
                Text("Пароль P12 хранится в Keychain и не покидает устройство.")
            }

            Section {
                fileRow(
                    title: "Provisioning profile",
                    subtitle: profileURL?.lastPathComponent ?? "Выбери .mobileprovision",
                    icon: "doc.badge.gearshape",
                    tint: SignetStyle.green,
                    ready: profileURL != nil,
                    saved: savedProfiles,
                    choose: { showProfile = true },
                    pick: { url in selectProfile(url) }
                )
                if !profilePattern.isEmpty {
                    if let explicit = profileExplicitID {
                        Text("App ID профиля: \(explicit) (фиксированный).")
                            .font(.caption)
                            .foregroundStyle(SignetStyle.muted)
                    } else if profilePattern == "*" {
                        Text("Wildcard App ID (*) — подходит для любого Bundle ID.")
                            .font(.caption)
                            .foregroundStyle(SignetStyle.muted)
                    } else {
                        Text("Wildcard App ID: \(profilePattern)")
                            .font(.caption)
                            .foregroundStyle(SignetStyle.muted)
                    }
                }
                TextField("com.example.application", text: $bundleID)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(.subheadline, design: .monospaced))
                Button { showEntitlements = true } label: {
                    Label(
                        entitlementsOverride == nil ? "Entitlements" : "Entitlements изменены",
                        systemImage: "checklist"
                    )
                }
                .disabled(profileURL == nil)
                if entitlementsOverride != nil {
                    Button(role: .destructive) {
                        entitlementsOverride = nil
                    } label: {
                        Label("Сбросить к профилю", systemImage: "arrow.uturn.backward")
                    }
                }
            } header: {
                Text("Профиль и Bundle ID")
            } footer: {
                Text("Bundle ID берётся из IPA, его можно изменить. Entitlements по умолчанию — из профиля.")
            }

            Section {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showAdvanced.toggle() }
                } label: {
                    HStack {
                        Label("Твики, правки IPA и установка", systemImage: "slider.horizontal.3")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(SignetStyle.text)
                        Spacer()
                        if !tweaks.isEmpty {
                            Text("\(tweaks.count)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(SignetStyle.purple)
                        }
                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SignetStyle.muted)
                            .rotationEffect(.degrees(showAdvanced ? 180 : 0))
                    }
                }
                .buttonStyle(.plain)
                if showAdvanced {
                    Button { showTweaks = true } label: {
                        Label("Добавить .deb или .dylib", systemImage: "puzzlepiece.extension.fill")
                    }
                    ForEach(tweaks, id: \.self) { package in
                        HStack {
                            Image(systemName: "shippingbox.fill").foregroundStyle(SignetStyle.pink)
                            Text(package.title).font(.footnote).lineLimit(1)
                            Spacer()
                            Button { tweaks.removeAll { $0 == package } } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(SignetStyle.muted)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                    Toggle("Слабая загрузка (weak)", isOn: $weakTweaks)
                    Toggle("Удалить все плагины приложения", isOn: $removeAppPlugins)
                    Toggle("Удалить плагины для часов", isOn: $removeWatchPlugins)
                    Toggle("Понизить требуемую версию iOS до 10.0", isOn: $lowerMinimumIOS)
                    Toggle("Удалить UISupportedDevices", isOn: $removeSupportedDevices)
                    Toggle("Удалить URL-схемы", isOn: $removeURLSchemes)
                    Toggle("Включить доступ к файлам", isOn: $enableFileAccess)
                    Toggle("Устанавливать сразу после подписи", isOn: $autoInstall)
                        .tint(SignetStyle.purple)
                }
            } header: {
                Text("Дополнительно")
            } footer: {
                Text("Твики и правки IPA применяются при подписи. Установка сразу открывает системное окно iOS (itms-services).")
            }
            .font(.subheadline)

            Section {
                Button(action: startSigning) {
                    HStack(spacing: 8) {
                        if busy { ProgressView().tint(.white) }
                        else { Image(systemName: "bolt.fill") }
                        Text(busy ? "Подписываю…" : "Подписать IPA")
                    }
                }
                .buttonStyle(SignetPrimaryButtonStyle())
                .disabled(!canSign || busy)
                .opacity(canSign && !busy ? 1 : 0.45)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            Section {
                HStack(spacing: 14) {
                    statusRing
                    VStack(alignment: .leading, spacing: 3) {
                        Text(stateLabel)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(stateColor == SignetStyle.muted ? SignetStyle.text : stateColor)
                        Text(status)
                            .font(.caption)
                            .foregroundStyle(error ? SignetStyle.red : SignetStyle.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 4)
            }

            if let outputURL {
                Section {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.seal.fill").foregroundStyle(SignetStyle.green)
                        Text(outputURL.lastPathComponent).font(.footnote.weight(.semibold)).lineLimit(2)
                    }
                    Button {
                        Task { await startDirectInstall() }
                    } label: {
                        Label(installing ? "Подготовка установки…" : "Установить", systemImage: "arrow.down.to.line")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(installing)
                    ShareLink(item: outputURL) {
                        Label("Экспортировать IPA", systemImage: "square.and.arrow.down")
                    }
                    if localInstallServer != nil {
                        Button(role: .destructive) {
                            stopInstall()
                        } label: {
                            Label("Остановить установку", systemImage: "stop.circle")
                        }
                    }
                } header: {
                    Text("Результат")
                } footer: {
                    Text("IPA остаётся на iPhone. Для Ad Hoc установки профиль должен содержать UDID этого iPhone. Не закрывай Signet, пока iOS не начнёт загрузку.")
                }
            }
            if !signedHistory.isEmpty {
                Section {
                    ForEach(Array(signedHistory.prefix(12)), id: \.path) { url in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 12) {
                                SignetRowIcon(name: "checkmark.seal.fill", tint: SignetStyle.green)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(url.lastPathComponent)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(SignetStyle.text)
                                        .lineLimit(1)
                                    Text(signedFileMeta(url))
                                        .font(.caption)
                                        .foregroundStyle(SignetStyle.muted)
                                }
                                Spacer(minLength: 8)
                            }
                            HStack(spacing: 8) {
                                Button {
                                    Task { await startDirectInstall(fileURL: url) }
                                } label: {
                                    Label("Установить", systemImage: "arrow.down.to.line")
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                ShareLink(item: url) {
                                    Label("Экспорт", systemImage: "square.and.arrow.up")
                                }
                                .font(.footnote.weight(.semibold))
                                Spacer(minLength: 0)
                            }
                        }
                    }
                } header: {
                    Text("История подписей")
                } footer: {
                    Text("Последние подписанные IPA из SignetFolder. Нажми «Установить», чтобы отправить файл в системный установщик iOS.")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(SignetStyle.background)
        .tint(SignetStyle.purple)
        .navigationTitle("Подпись")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { showSettings = true } label: { Image(systemName: "gearshape") }
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsPanel()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showEntitlements) {
            EntitlementsEditorSheet(profileURL: profileURL, bundleID: bundleID, customXML: $entitlementsOverride)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showCredits) {
            CreditsSheet()
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
        .photosPicker(isPresented: $showIconPicker, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { newItem in
            loadPhoto(newItem)
        }
        .fileImporter(isPresented: $showIPA, allowedContentTypes: [.ipaArchive, .archive, .item], allowsMultipleSelection: false) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            guard url.pathExtension.lowercased() == "ipa" else {
                status = "Выбери файл .ipa."
                error = true
                return
            }
            if let local = copyIntoSignetFolder(url, subfolder: SignetStorage.unsignedApps) {
                selectIPA(local)
            }
        }
        .fileImporter(isPresented: $showP12, allowedContentTypes: [.pkcs12Bundle, .data, .item], allowsMultipleSelection: false) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            guard url.pathExtension.lowercased() == "p12" else {
                status = "Выбери сертификат .p12."
                error = true
                return
            }
            if let local = copyIntoSignetFolder(url, subfolder: SignetStorage.certificates) {
                selectP12(local)
            }
        }
        .fileImporter(isPresented: $showProfile, allowedContentTypes: [.provisioningProfile, .data, .item], allowsMultipleSelection: false) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            guard url.pathExtension.lowercased() == "mobileprovision" else {
                status = "Выбери файл .mobileprovision."
                error = true
                return
            }
            if let local = copyIntoSignetFolder(url, subfolder: SignetStorage.profiles) {
                selectProfile(local)
            }
        }
        .fileImporter(isPresented: $showTweaks, allowedContentTypes: [.dylibLibrary, .data, .item], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                addTweakFiles(urls)
            }
        }
        .sheet(item: $p12Prompt) { item in
            P12PasswordSheet(filename: item.id, fileURL: SignetStorage.storedFile(named: item.id, in: SignetStorage.certificates)) { result in
                if let saved = P12PasswordVault.password(for: item.id) {
                    password = saved
                }
                outputURL = nil
                status = result
                error = false
            }
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
        }
        .onAppear {
            refreshSaved()
            loadSavedSigningAssets()
            if !creditsShown {
                creditsShown = true
                showCredits = true
            }
        }
    }

    // MARK: - Card UI

    private var heroCard: some View {
        SignetCard(padding: 18) {
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    if let heroIcon = customIconPreview ?? ipaIcon {
                        Image(uiImage: heroIcon)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 54, height: 54)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .strokeBorder(SignetStyle.line, lineWidth: 0.8)
                            )
                    } else {
                        SignetIconTile(symbol: "app.dashed", tint: SignetStyle.purple, size: 54, filled: true)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(heroTitle)
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .foregroundStyle(SignetStyle.text)
                            .lineLimit(1)
                        Text(bundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Bundle ID не определён" : bundleID)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(SignetStyle.muted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    if !busy, !error, outputURL != nil {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.title3)
                            .foregroundStyle(SignetStyle.green)
                    }
                }
            }
        }
    }

    private var appCard: some View {
        SignetCard {
            VStack(spacing: 12) {
                SignetCardHeader(title: "Приложение", icon: "shippingbox.fill", trailing: ipaURL == nil ? nil : ipaVersion)
                fileRow(
                    title: "Исходный IPA",
                    subtitle: ipaURL == nil ? "Выбери .ipa из Файлов или библиотеки" : (ipaDetails.isEmpty ? (ipaURL?.lastPathComponent ?? "") : ipaDetails),
                    icon: "shippingbox.fill",
                    tint: SignetStyle.purple,
                    ready: ipaURL != nil,
                    saved: savedIPAs,
                    choose: { showIPA = true },
                    pick: { url in selectIPA(url) }
                )
                if ipaURL != nil {
                    SignetDivider()
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { showAppEdits.toggle() }
                    } label: {
                        HStack {
                            SignetIconTile(symbol: "paintbrush.fill", tint: SignetStyle.pink, size: 34)
                            Text("Название, версия и иконка")
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundStyle(SignetStyle.text)
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(SignetStyle.muted)
                                .rotationEffect(.degrees(showAppEdits ? 180 : 0))
                        }
                    }
                    .buttonStyle(.plain)
                    if showAppEdits {
                        HStack(spacing: 12) {
                            if let customIconPreview {
                                Image(uiImage: customIconPreview)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: 40, height: 40)
                                    .clipped()
                                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                            } else {
                                SignetIconTile(symbol: "photo", tint: SignetStyle.pink, size: 36)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Иконка приложения")
                                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                                    .foregroundStyle(SignetStyle.text)
                                Text(customIconData == nil ? "По умолчанию из IPA" : "Своя иконка")
                                    .font(.caption)
                                    .foregroundStyle(SignetStyle.muted)
                            }
                            Spacer(minLength: 8)
                            Button("Выбрать") { showIconPicker = true }
                                .buttonStyle(SignetSoftButtonStyle())
                            if customIconData != nil {
                                Button(role: .destructive) {
                                    customIconData = nil
                                    customIconPreview = nil
                                    photoItem = nil
                                } label: {
                                    Image(systemName: "xmark.circle.fill").foregroundStyle(SignetStyle.muted)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        signetField("Название приложения", text: $customName)
                        signetField("Версия", text: $customVersion)
                    }
                }
            }
        }
    }

    private var certCard: some View {
        SignetCard {
            VStack(spacing: 12) {
                SignetCardHeader(title: "Сертификат", icon: "key.horizontal.fill", tint: SignetStyle.amber)
                fileRow(
                    title: "Сертификат P12",
                    subtitle: p12URL?.lastPathComponent ?? "Сертификат с приватным ключом",
                    icon: "key.horizontal.fill",
                    tint: SignetStyle.amber,
                    ready: p12URL != nil,
                    saved: savedP12s,
                    choose: { showP12 = true },
                    pick: { url in selectP12(url) }
                )
                if p12URL != nil {
                    HStack(spacing: 10) {
                        Image(systemName: "lock.fill").foregroundStyle(SignetStyle.amber)
                        Group {
                            if showPassword { TextField("Пароль сертификата", text: $password) }
                            else { SecureField("Пароль сертификата", text: $password) }
                        }
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(.subheadline, design: .monospaced))
                        .foregroundStyle(SignetStyle.text)
                        Button { showPassword.toggle() } label: {
                            Image(systemName: showPassword ? "eye.slash" : "eye").foregroundStyle(SignetStyle.muted)
                        }
                        .buttonStyle(.borderless)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(
                        SignetStyle.surface2.opacity(0.8),
                        in: RoundedRectangle(cornerRadius: SignetTheme.cornerSmall, style: .continuous)
                    )
                }
                Text("Пароль P12 хранится в Keychain и не покидает устройство.")
                    .font(.caption2)
                    .foregroundStyle(SignetStyle.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var profileCard: some View {
        SignetCard {
            VStack(spacing: 12) {
                SignetCardHeader(title: "Профиль и Bundle ID", icon: "doc.badge.gearshape", tint: SignetStyle.green)
                fileRow(
                    title: "Provisioning profile",
                    subtitle: profileURL?.lastPathComponent ?? "Выбери .mobileprovision",
                    icon: "doc.badge.gearshape",
                    tint: SignetStyle.green,
                    ready: profileURL != nil,
                    saved: savedProfiles,
                    choose: { showProfile = true },
                    pick: { url in selectProfile(url) }
                )
                if let line = profilePatternLine {
                    Text(line)
                        .font(.caption)
                        .foregroundStyle(SignetStyle.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                signetField("com.example.application", text: $bundleID, mono: true)
                HStack(spacing: 8) {
                    Button { showEntitlements = true } label: {
                        Label(
                            entitlementsOverride == nil ? "Entitlements" : "Entitlements изменены",
                            systemImage: "checklist"
                        )
                    }
                    .buttonStyle(SignetSoftButtonStyle())
                    .disabled(profileURL == nil)
                    if entitlementsOverride != nil {
                        Button(role: .destructive) {
                            entitlementsOverride = nil
                        } label: {
                            Label("Сбросить к профилю", systemImage: "arrow.uturn.backward")
                        }
                        .buttonStyle(SignetSoftButtonStyle())
                    }
                    Spacer(minLength: 0)
                }
                Text("Bundle ID берётся из IPA, его можно изменить. Entitlements по умолчанию — из профиля.")
                    .font(.caption2)
                    .foregroundStyle(SignetStyle.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var profilePatternLine: String? {
        guard !profilePattern.isEmpty else { return nil }
        if let explicit = profileExplicitID {
            return "App ID профиля: \(explicit) (фиксированный)."
        }
        if profilePattern == "*" {
            return "Wildcard App ID (*) — подходит для любого Bundle ID."
        }
        return "Wildcard App ID: \(profilePattern)"
    }

    private var advancedCard: some View {
        SignetCard {
            VStack(spacing: 12) {
                SignetCardHeader(
                    title: "Дополнительно",
                    icon: "slider.horizontal.3",
                    tint: SignetStyle.amber,
                    trailing: tweaks.isEmpty ? nil : "\(tweaks.count)"
                )
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showAdvanced.toggle() }
                } label: {
                    HStack(spacing: 12) {
                        SignetIconTile(symbol: "slider.horizontal.3", tint: SignetStyle.amber, size: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Твики, правки IPA и установка")
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundStyle(SignetStyle.text)
                            Text("dylib, плагины, совместимость и автоустановка")
                                .font(.caption)
                                .foregroundStyle(SignetStyle.muted)
                        }
                        Spacer(minLength: 6)
                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SignetStyle.muted)
                            .rotationEffect(.degrees(showAdvanced ? 180 : 0))
                    }
                }
                .buttonStyle(.plain)
                if showAdvanced {
                    SignetDivider()
                    Button { showTweaks = true } label: {
                        SignetLineRow(icon: "plus.circle.fill", tint: SignetStyle.amber, title: "Добавить .deb или .dylib") {
                            if unpackingTweak {
                                ProgressView().controlSize(.small)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(unpackingTweak)
                    ForEach(tweaks, id: \.self) { package in
                        HStack(spacing: 12) {
                            SignetIconTile(symbol: package.title.lowercased().hasSuffix(".dylib") ? "shippingbox.fill" : "archivebox.fill", tint: SignetStyle.pink, size: 30)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(package.title)
                                    .font(.footnote)
                                    .foregroundStyle(SignetStyle.text)
                                    .lineLimit(2)
                                Text(package.summary)
                                    .font(.caption2)
                                    .foregroundStyle(SignetStyle.muted)
                            }
                            Spacer(minLength: 8)
                            Button { tweaks.removeAll { $0 == package } } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(SignetStyle.muted)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                    SignetDivider()
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle("Слабая загрузка (weak)", isOn: $weakTweaks)
                        Toggle("Удалить все плагины приложения", isOn: $removeAppPlugins)
                        Toggle("Удалить плагины для часов", isOn: $removeWatchPlugins)
                        Toggle("Понизить требуемую версию iOS до 10.0", isOn: $lowerMinimumIOS)
                        Toggle("Удалить UISupportedDevices", isOn: $removeSupportedDevices)
                        Toggle("Удалить URL-схемы", isOn: $removeURLSchemes)
                        Toggle("Включить доступ к файлам", isOn: $enableFileAccess)
                        Toggle("Устанавливать сразу после подписи", isOn: $autoInstall)
                    }
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(SignetStyle.text)
                    .tint(SignetStyle.purple)
                    Text("Твики и правки IPA применяются при подписи. Установка сразу открывает системное окно iOS (itms-services).")
                        .font(.caption2)
                        .foregroundStyle(SignetStyle.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var signButton: some View {
        Button(action: startSigning) {
            HStack(spacing: 8) {
                if busy { ProgressView().tint(.white) }
                else { Image(systemName: "bolt.fill") }
                Text(busy ? "Подписываю…" : "Подписать IPA")
            }
        }
        .buttonStyle(SignetPrimaryButtonStyle())
        .disabled(!canSign || busy)
        .opacity(canSign && !busy ? 1 : 0.45)
    }

    private func resultCard(_ url: URL) -> some View {
        SignetCard(tint: SignetStyle.green.opacity(0.5)) {
            VStack(spacing: 12) {
                SignetCardHeader(title: "Результат", icon: "checkmark.seal.fill", tint: SignetStyle.green)
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(SignetStyle.green)
                    Text(url.lastPathComponent)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(SignetStyle.text)
                        .lineLimit(2)
                    Spacer(minLength: 0)
                }
                Button {
                    Task { await startDirectInstall() }
                } label: {
                    Label(installing ? "Подготовка установки…" : "Установить", systemImage: "arrow.down.to.line")
                }
                .buttonStyle(SignetPrimaryButtonStyle())
                .disabled(installing)
                HStack(spacing: 8) {
                    ShareLink(item: url) {
                        Label("Экспортировать IPA", systemImage: "square.and.arrow.down")
                    }
                    .font(.footnote.weight(.semibold))
                    Spacer(minLength: 0)
                    if localInstallServer != nil {
                        Button(role: .destructive) {
                            stopInstall()
                        } label: {
                            Label("Остановить установку", systemImage: "stop.circle")
                        }
                        .font(.footnote.weight(.semibold))
                    }
                }
                Text("IPA остаётся на iPhone. Для Ad Hoc установки профиль должен содержать UDID этого iPhone. Не закрывай Signet, пока iOS не начнёт загрузку.")
                    .font(.caption2)
                    .foregroundStyle(SignetStyle.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var historyCard: some View {
        SignetCard {
            VStack(spacing: 12) {
                SignetCardHeader(
                    title: "История подписей",
                    icon: "clock.arrow.circlepath",
                    tint: SignetStyle.green,
                    trailing: "\(min(signedHistory.count, 12))"
                )
                ForEach(Array(signedHistory.prefix(12)), id: \.path) { url in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 12) {
                            SignetIconTile(symbol: "checkmark.seal.fill", tint: SignetStyle.green, size: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(url.lastPathComponent)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(SignetStyle.text)
                                    .lineLimit(1)
                                Text(signedFileMeta(url))
                                    .font(.caption)
                                    .foregroundStyle(SignetStyle.muted)
                            }
                            Spacer(minLength: 8)
                        }
                        HStack(spacing: 8) {
                            Button {
                                Task { await startDirectInstall(fileURL: url) }
                            } label: {
                                Label("Установить", systemImage: "arrow.down.to.line")
                            }
                            .buttonStyle(SignetSoftButtonStyle())
                            ShareLink(item: url) {
                                Label("Экспорт", systemImage: "square.and.arrow.up")
                            }
                            .font(.footnote.weight(.semibold))
                            Spacer(minLength: 0)
                        }
                    }
                    if url.path != signedHistory.prefix(12).last?.path {
                        SignetDivider()
                    }
                }
                Text("Последние подписанные IPA из SignetFolder. Нажми «Установить», чтобы отправить файл в системный установщик iOS.")
                    .font(.caption2)
                    .foregroundStyle(SignetStyle.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func signetField(_ title: String, text: Binding<String>, mono: Bool = false) -> some View {
        TextField(title, text: text)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .font(mono ? .system(.subheadline, design: .monospaced) : .system(.subheadline, design: .rounded))
            .foregroundStyle(SignetStyle.text)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                SignetStyle.surface2.opacity(0.8),
                in: RoundedRectangle(cornerRadius: SignetTheme.cornerSmall, style: .continuous)
            )
    }

    private func loadPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                DispatchQueue.main.async {
                    customIconData = data
                    customIconPreview = image
                }
            }
        }
    }

    private var canSign: Bool {
        ipaURL != nil && p12URL != nil && profileURL != nil && !password.isEmpty && !bundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var heroTitle: String {
        let name = customName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { return name }
        if !ipaName.isEmpty { return ipaName }
        return ipaURL == nil ? "Приложение не выбрано" : "IPA"
    }

    private var stateColor: Color {
        if busy { return SignetStyle.purple }
        if error { return SignetStyle.red }
        if outputURL != nil { return SignetStyle.green }
        return SignetStyle.muted
    }

    private var stateLabel: String {
        if busy { return indeterminate ? "Подпись" : "Прогресс" }
        if error { return "Ошибка" }
        if outputURL != nil { return "Готово" }
        return canSign ? "Готов к подписи" : "Ожидание"
    }

    private var ringFraction: CGFloat {
        if !busy && (error || outputURL != nil) { return 1 }
        return CGFloat(min(max(progress, 0), 1))
    }

    @ViewBuilder
    private var statusRing: some View {
        ZStack {
            Circle().stroke(SignetStyle.line.opacity(0.35), lineWidth: 5)
            if busy && indeterminate {
                TimelineView(.animation) { context in
                    let seconds = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.2)
                    Circle()
                        .trim(from: 0, to: 0.28)
                        .stroke(stateColor, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(seconds / 1.2 * 360))
                }
            } else {
                Circle()
                    .trim(from: 0, to: ringFraction)
                    .stroke(stateColor, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.2), value: ringFraction)
            }
            if busy && indeterminate {
                Image(systemName: "signature")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(stateColor)
            } else if error {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(stateColor)
            } else if !busy && outputURL != nil {
                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(stateColor)
            } else {
                Text("\(Int(ringFraction * 100))%")
                    .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(stateColor)
            }
        }
        .frame(width: 46, height: 46)
    }

    private func refreshSaved() {
        try? SignetStorage.ensureStructure()
        savedIPAs = SignetStorage.contents(of: SignetStorage.unsignedApps).filter { $0.pathExtension.lowercased() == "ipa" }
        savedP12s = SignetStorage.contents(of: SignetStorage.certificates).filter { $0.pathExtension.lowercased() == "p12" }
        savedProfiles = SignetStorage.contents(of: SignetStorage.profiles).filter { $0.pathExtension.lowercased() == "mobileprovision" }
        signedHistory = SignetStorage.contents(of: SignetStorage.signedApps)
            .filter { $0.pathExtension.lowercased() == "ipa" }
            .sorted { a, b in
                let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return da > db
            }
    }

    private func signedFileMeta(_ url: URL) -> String {
        let size = ((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0)
        let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return "\(ByteCountFormatter.string(fromByteCount: size, countStyle: .file)) · \(formatter.string(from: date))"
    }

    private func updateIcon(for url: URL) {
        ipaIcon = nil
        Task.detached(priority: .utility) {
            let data = KSignIPA.iconData(url)
            guard let data, let image = UIImage(data: data) else { return }
            DispatchQueue.main.async {
                if ipaURL == url { ipaIcon = image }
            }
        }
    }

    private func selectIPA(_ url: URL) {
        ipaURL = url
        outputURL = nil
        error = false
        updateIcon(for: url)
        UserDefaults.standard.set(url.lastPathComponent, forKey: "signet.activeIPA")
        guard let info = KSignIPA.inspect(url) else {
            ipaDetails = url.lastPathComponent
            status = "IPA выбран: \(url.lastPathComponent)"
            return
        }
        let title = info.name.isEmpty ? url.deletingPathExtension().lastPathComponent : info.name
        let version = info.version.isEmpty ? "" : " · v\(info.version)"
        ipaName = title
        ipaVersion = info.version
        customName = title
        customVersion = info.version
        entitlementsOverride = nil
        ipaDetails = "\(title)\(version)" + (info.identifier.isEmpty ? "" : " · \(info.identifier)")
        if !info.identifier.isEmpty {
            ipaBundleID = info.identifier
            bundleID = info.identifier
        }
        status = "IPA: \(title)\(version) · \(info.identifier.isEmpty ? "Bundle ID не найден" : info.identifier)"
    }

    private func selectP12(_ url: URL) {
        p12URL = url
        outputURL = nil
        UserDefaults.standard.set(url.lastPathComponent, forKey: "signet.activeP12")
        guard let saved = P12PasswordVault.password(for: url.lastPathComponent),
              let data = try? Data(contentsOf: url),
              let identity = try? SignetSigningEngine.validatePKCS12(data, password: saved) else {
            password = ""
            status = "Сертификат выбран. Введи пароль P12."
            error = false
            p12Prompt = P12Prompt(id: url.lastPathComponent)
            return
        }
        if identity.certificateExpirationDate <= Date() {
            status = "Срок действия сертификата истёк."
            error = true
            return
        }
        password = saved
        status = "Сертификат: \(identity.subjectCommonName)"
        error = false
    }

    private func selectProfile(_ url: URL) {
        profileURL = url
        outputURL = nil
        UserDefaults.standard.set(url.lastPathComponent, forKey: "signet.activeProfile")
        guard let data = try? Data(contentsOf: url) else {
            status = "Не удалось прочитать provisioning profile."
            error = true
            return
        }
        do {
            let profile = try RorkSigner.decodeProvisioningProfile(data)
            if profile.isExpired() {
                status = "Срок действия provisioning profile истёк."
                error = true
                return
            }
            if !profile.teamIdentifier.isEmpty {
                status = "Профиль прочитан · Team ID: \(profile.teamIdentifier)"
            } else {
                status = "Профиль прочитан."
            }
            profilePattern = profile.authorizedBundleIdentifier ?? ""
            profileExplicitID = profile.explicitAuthorizedBundleIdentifier
            entitlementsOverride = nil
            if bundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                bundleID = ipaBundleID.isEmpty ? (profileExplicitID ?? "") : ipaBundleID
            }
            error = false
        } catch {
            status = "Не удалось прочитать provisioning profile: \(error.localizedDescription)"
            self.error = true
        }
    }

    private func addTweakFiles(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        unpackingTweak = true
        error = false
        status = "Добавляю твики: \(urls.count)…"
        Task.detached(priority: .userInitiated) {
            var added: [SignetTweakPackage] = []
            var failures: [String] = []
            let fm = FileManager.default
            try? SignetStorage.ensureStructure()
            for source in urls {
                let access = source.startAccessingSecurityScopedResource()
                defer { if access { source.stopAccessingSecurityScopedResource() } }
                let ext = source.pathExtension.lowercased()
                if ext == "dylib" {
                    let destination = SignetStorage.folder(SignetStorage.tweaks).appendingPathComponent(source.lastPathComponent)
                    do {
                        if source.standardizedFileURL != destination.standardizedFileURL {
                            if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
                            try fm.copyItem(at: source, to: destination)
                        }
                        added.append(SignetTweakPackage(title: source.lastPathComponent, dylibs: [destination], resources: []))
                    } catch {
                        failures.append("\(source.lastPathComponent): \(error.localizedDescription)")
                    }
                } else if ext == "deb" {
                    let stem = source.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "/", with: "-")
                    let destination = SignetStorage.folder(SignetStorage.tweaks).appendingPathComponent("deb-\(stem)", isDirectory: true)
                    do {
                        let package = try DebPackage.unpack(debURL: source, into: destination)
                        added.append(package)
                    } catch {
                        failures.append("\(source.lastPathComponent): \(error.localizedDescription)")
                    }
                } else {
                    failures.append("\(source.lastPathComponent): нужен .deb или .dylib")
                }
            }
            DispatchQueue.main.async {
                unpackingTweak = false
                for package in added where !tweaks.contains(package) {
                    tweaks.append(package)
                }
                if added.isEmpty && !failures.isEmpty {
                    error = true
                    status = failures.joined(separator: ". ")
                } else if !failures.isEmpty {
                    error = false
                    status = "Добавлено: \(added.count). Ошибки: \(failures.joined(separator: ". "))"
                } else if !added.isEmpty {
                    error = false
                    let names = added.map { "\($0.title) (\($0.dylibs.count) dylib)" }.joined(separator: ", ")
                    status = "Твики добавлены: \(names)."
                }
            }
        }
    }

    private var signingStatusBar: some View {
        SignetCard(padding: 12) {
            HStack(spacing: 14) {
                statusRing
                VStack(alignment: .leading, spacing: 3) {
                    Text(stateLabel)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(stateColor == SignetStyle.muted ? SignetStyle.text : stateColor)
                    Text(status)
                        .font(.caption)
                        .foregroundStyle(error ? SignetStyle.red : SignetStyle.muted)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 72)
    }

    private func stopInstall() {
        localInstallServer?.stop()
        localInstallServer = nil
        if installBackgroundTask != .invalid {
            UIApplication.shared.endBackgroundTask(installBackgroundTask)
            installBackgroundTask = .invalid
        }
        status = "Локальная раздача IPA остановлена."
    }

    private func fileRow(
        title: String,
        subtitle: String,
        icon: String,
        tint: Color,
        ready: Bool,
        saved: [URL],
        choose: @escaping () -> Void,
        pick: @escaping (URL) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: choose) {
                HStack(spacing: 12) {
                    SignetRowIcon(name: icon, tint: tint)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(SignetStyle.text)
                        Text(subtitle).font(.caption).foregroundStyle(SignetStyle.muted).lineLimit(2)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: ready ? "checkmark.circle.fill" : "plus.circle.fill")
                        .font(.body)
                        .foregroundStyle(ready ? SignetStyle.green : SignetStyle.muted)
                }
            }
            .buttonStyle(.plain)
            if !saved.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(saved, id: \.path) { url in
                            Button { pick(url) } label: {
                                Text(url.lastPathComponent)
                                    .font(.caption)
                                    .lineLimit(1)
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(SignetStyle.surface2, in: Capsule())
                                    .foregroundStyle(SignetStyle.text)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func startDirectInstall(fileURL: URL? = nil) async {
        guard let target = fileURL ?? outputURL else { return }
        installing = true
        error = false
        status = "Запускаю локальную раздачу IPA…"
        localInstallServer?.stop()
        localInstallServer = nil
        let server = SignetLocalInstallServer()
        do {
            let packageURL = try server.start(ipa: target)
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
                URLQueryItem(name: "name", value: target.deletingPathExtension().lastPathComponent),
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
        profilePattern = ""
        profileExplicitID = nil
        ipaDetails = ""
        ipaBundleID = ""
        var issues: [String] = []

        if let name = defaults.string(forKey: "signet.activeIPA") {
            let url = SignetStorage.storedFile(named: name, in: SignetStorage.unsignedApps)
            if FileManager.default.fileExists(atPath: url.path) {
                ipaURL = url
                updateIcon(for: url)
                if let info = KSignIPA.inspect(url) {
                    let title = info.name.isEmpty ? url.deletingPathExtension().lastPathComponent : info.name
                    let version = info.version.isEmpty ? "" : " · v\(info.version)"
                    ipaName = title
                    ipaVersion = info.version
                    customName = title
                    customVersion = info.version
                    ipaDetails = "\(title)\(version)" + (info.identifier.isEmpty ? "" : " · \(info.identifier)")
                    if !info.identifier.isEmpty {
                        ipaBundleID = info.identifier
                        bundleID = info.identifier
                    }
                } else {
                    ipaDetails = url.lastPathComponent
                }
            }
        }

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
                profilePattern = profile.authorizedBundleIdentifier ?? ""
                profileExplicitID = profile.explicitAuthorizedBundleIdentifier
                if !ipaBundleID.isEmpty {
                    bundleID = ipaBundleID
                } else if bundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let explicit = profileExplicitID {
                    bundleID = explicit
                }
            } else {
                issues.append("Сохранённый provisioning profile отсутствует или истёк")
            }
        }

        if p12URL != nil && profileURL != nil {
            status = "Сохранённые сертификат и профиль подключены. Проверь IPA и Bundle ID перед подписью."
            error = false
        } else if !issues.isEmpty {
            status = issues.joined(separator: ". ") + "."
            error = true
        } else {
            status = "Выбери IPA, сертификат P12 и provisioning profile, чтобы начать."
            error = false
        }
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
        outputURL = nil
        signedBundleID = nil
        progress = 0
        indeterminate = false
        status = "Проверяю сертификат, пароль и provisioning profile…"
        let passwordValue = password
        let requestedBundleValue = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        let selectedTweaks = tweaks
        let weakMode = weakTweaks
        let nameValue = customName.trimmingCharacters(in: .whitespacesAndNewlines)
        let versionValue = customVersion.trimmingCharacters(in: .whitespacesAndNewlines)
        let editOptions = IPAEditOptions(
            removeAppPlugins: removeAppPlugins,
            removeWatchPlugins: removeWatchPlugins,
            lowerMinimumIOS: lowerMinimumIOS,
            removeSupportedDevices: removeSupportedDevices,
            removeURLSchemes: removeURLSchemes,
            enableFileAccess: enableFileAccess,
            displayName: nameValue.isEmpty || nameValue == ipaName ? nil : nameValue,
            bundleVersion: versionValue.isEmpty || versionValue == ipaVersion ? nil : versionValue,
            customIconPNG: customIconData
        )
        let customEntitlements = entitlementsOverride
        let shouldAutoInstall = autoInstall
        let outputFolder = SignetStorage.folder(SignetStorage.signedApps)
        let output = outputFolder.appendingPathComponent(ipaURL.deletingPathExtension().lastPathComponent + "-signed.ipa")
        Task.detached(priority: .userInitiated) {
            do {
                try SignetStorage.ensureStructure()
                try FileManager.default.createDirectory(at: outputFolder, withIntermediateDirectories: true)
                let p12 = try Data(contentsOf: p12URL)
                let profileData = try Data(contentsOf: profileURL)
                DispatchQueue.main.async {
                    signedBundleID = requestedBundleValue
                }
                try SignetSigningEngine.sign(
                    ipaURL: ipaURL,
                    p12Data: p12,
                    password: passwordValue,
                    profileData: profileData,
                    bundleIdentifier: requestedBundleValue,
                    outputURL: output,
                    tweaks: selectedTweaks,
                    weakTweaks: weakMode,
                    editOptions: editOptions,
                    customEntitlementsXML: customEntitlements,
                    progress: { fraction, message, isIndeterminate in
                        DispatchQueue.main.async {
                            progress = fraction
                            indeterminate = isIndeterminate
                            status = message
                        }
                    }
                )
                DispatchQueue.main.async {
                    try? P12PasswordVault.save(passwordValue, for: p12URL.lastPathComponent)
                    UserDefaults.standard.set(p12URL.lastPathComponent, forKey: "signet.activeP12")
                    UserDefaults.standard.set(profileURL.lastPathComponent, forKey: "signet.activeProfile")
                    progress = 1
                    indeterminate = false
                    busy = false
                    outputURL = output
                    status = "Подпись завершена. IPA готова к локальной OTA-установке. Bundle ID: \(requestedBundleValue)"
                    error = false
                    if shouldAutoInstall {
                        Task { await startDirectInstall(fileURL: output) }
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    busy = false
                    indeterminate = false
                    progress = 0
                    status = error.localizedDescription
                    self.error = true
                }
            }
        }
    }
}



/// Lets the user inspect and edit the entitlements that will be embedded into
/// the signed app. Defaults come from the selected provisioning profile.
struct EntitlementsEditorSheet: View {
    let profileURL: URL?
    let bundleID: String
    @Binding var customXML: String?
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                if let errorText {
                    Text(errorText)
                        .font(.footnote)
                        .foregroundStyle(SignetStyle.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                }
                TextEditor(text: $text)
                    .font(.system(.caption, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(SignetStyle.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.horizontal, 12)
            }
            .background(SignetStyle.background.ignoresSafeArea())
            .navigationTitle("Entitlements")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Сбросить") { reset() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Сохранить") { save() }.fontWeight(.semibold)
                }
            }
            .onAppear {
                if text.isEmpty {
                    text = customXML ?? defaultXML() ?? Self.emptyPlist
                }
            }
        }
    }

    private static let emptyPlist = """
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0">
    <dict/>
    </plist>
    """

    private func defaultXML() -> String? {
        guard let profileURL,
              let data = try? Data(contentsOf: profileURL),
              let profile = try? RorkSigner.decodeProvisioningProfile(data) else { return nil }
        let id = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        let xml = KSignSigner.entitlementsXML(from: profile, bundleIdentifier: id.isEmpty ? "com.example.app" : id)
        return xml.isEmpty ? nil : xml
    }

    private func reset() {
        customXML = nil
        errorText = nil
        text = defaultXML() ?? Self.emptyPlist
    }

    private func save() {
        guard let data = text.data(using: .utf8),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              (plist as? [String: Any]) != nil else {
            errorText = "Некорректный plist. Нужен словарь entitlements в формате XML."
            return
        }
        customXML = text
        errorText = nil
        dismiss()
    }
}

/// First-run credits popup with a link to the author's Telegram profile.
struct CreditsSheet: View {
    @Environment(\.dismiss) private var dismiss
    private let telegramURL = URL(string: "https://t.me/xldzo")

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(SignetTheme.accentGradient)
                    .frame(width: 86, height: 86)
                    .shadow(color: SignetStyle.purple.opacity(0.5), radius: 18, y: 8)
                Image(systemName: "signature")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .padding(.top, 16)
            VStack(spacing: 4) {
                Text("SIGNET")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .tracking(2.4)
                    .foregroundStyle(SignetStyle.purple)
                Text("Signet")
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .foregroundStyle(SignetStyle.text)
            }
            Text("Подпись и кастомизация IPA прямо на устройстве.\nАвтор: @xldzo")
                .font(.subheadline)
                .foregroundStyle(SignetStyle.muted)
                .multilineTextAlignment(.center)
            Button {
                if let telegramURL {
                    UIApplication.shared.open(telegramURL)
                }
            } label: {
                Label("Telegram: @xldzo", systemImage: "paperplane.fill")
            }
            .buttonStyle(SignetPrimaryButtonStyle())
            Button("Закрыть") { dismiss() }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(SignetStyle.muted)
            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SignetBackdrop())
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
