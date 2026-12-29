import SwiftUI
import UIKit
import UniformTypeIdentifiers
import PhotosUI
import RorkSign

struct SignerScreen: View {
    @State private var showIPA = false
    @State private var showP12 = false
    @State private var showProfile = false
    @State private var showTweaks = false
    @State private var tweaks: [SignetTweakPackage] = []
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
    @State private var unpackingTweak = false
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

    var body: some View {
        SignetScreen(bottomInset: 200) {
            SignetMasthead(title: "Подпись", subtitle: "IPA · сертификат · профиль") {
                SignetIconButton(symbol: "gearshape") { showSettings = true }
            }
            dossierPanel
            appPanel
            certificatePanel
            profilePanel
            advancedPanel
            if let outputURL { resultPanel(outputURL) }
            if !signedHistory.isEmpty { historyPanel }
        }
        .tint(SignetTheme.accent)
        .overlay(alignment: .bottom) { signingConsole }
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
        .background {
            SignetDocumentPicker(isPresented: $showIPA, allowedContentTypes: [.ipaArchive, .archive, .item], allowsMultipleSelection: false) { urls in
                if let url = urls.first {
                    guard url.pathExtension.lowercased() == "ipa" else {
                        status = "Выбери файл .ipa."
                        error = true
                        return
                    }
                    if let local = copyIntoSignetFolder(url, subfolder: SignetStorage.unsignedApps) {
                        selectIPA(local)
                    }
                }
            }
            SignetDocumentPicker(isPresented: $showP12, allowedContentTypes: [.pkcs12Bundle, .data, .item], allowsMultipleSelection: false) { urls in
                if let url = urls.first {
                    guard url.pathExtension.lowercased() == "p12" else {
                        status = "Выбери сертификат .p12."
                        error = true
                        return
                    }
                    if let local = copyIntoSignetFolder(url, subfolder: SignetStorage.certificates) {
                        selectP12(local)
                    }
                }
            }
            SignetDocumentPicker(isPresented: $showProfile, allowedContentTypes: [.provisioningProfile, .data, .item], allowsMultipleSelection: false) { urls in
                if let url = urls.first {
                    guard url.pathExtension.lowercased() == "mobileprovision" else {
                        status = "Выбери файл .mobileprovision."
                        error = true
                        return
                    }
                    if let local = copyIntoSignetFolder(url, subfolder: SignetStorage.profiles) {
                        selectProfile(local)
                    }
                }
            }
            SignetDocumentPicker(isPresented: $showTweaks, allowedContentTypes: [.dylibLibrary, .debArchive, .data, .item], allowsMultipleSelection: true) { urls in
                guard !urls.isEmpty else { return }
                addTweakFiles(urls)
            }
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

    // MARK: - Dossier

    private var dossierPanel: some View {
        SignetPanel(padding: 16) {
            VStack(spacing: 14) {
                HStack(spacing: 14) {
                    if let heroIcon = customIconPreview ?? ipaIcon {
                        Image(uiImage: heroIcon)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 62, height: 62)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(SignetTheme.lineStrong, lineWidth: 0.8)
                            )
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(SignetTheme.accentSoft)
                                .frame(width: 62, height: 62)
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(SignetTheme.accentBorder, lineWidth: 0.9)
                                .frame(width: 62, height: 62)
                            Image(systemName: "app.dashed")
                                .font(.system(size: 24, weight: .semibold))
                                .foregroundStyle(SignetTheme.accent)
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(heroTitle)
                            .font(.signetDisplay(21, weight: .bold))
                            .foregroundStyle(SignetTheme.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Text(bundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Bundle ID не определён" : bundleID)
                            .font(.signetMono(10.5, weight: .medium))
                            .foregroundStyle(SignetTheme.muted)
                            .lineLimit(1)
                        if !ipaVersion.isEmpty {
                            Text("Версия \(ipaVersion)")
                                .font(.signetMono(10, weight: .medium))
                                .foregroundStyle(SignetTheme.faint)
                        }
                    }
                    Spacer(minLength: 6)
                    if !busy, !error, outputURL != nil {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(SignetTheme.green)
                    }
                }
                SignetDivider()
                HStack(spacing: 10) {
                    readinessPip("IPA", ready: ipaURL != nil)
                    readinessPip("P12", ready: p12URL != nil && !password.isEmpty)
                    readinessPip("PROFILE", ready: profileURL != nil)
                    Spacer(minLength: 0)
                    if let last = tweaks.first, tweaks.count == 1 {
                        SignetTag(text: "1 твик", tint: SignetTheme.accent2)
                    } else if tweaks.count > 1 {
                        SignetTag(text: "\(tweaks.count) твика", tint: SignetTheme.accent2)
                    }
                }
            }
        }
    }

    private func readinessPip(_ label: String, ready: Bool) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(ready ? SignetTheme.green : SignetTheme.faint.opacity(0.5))
                .frame(width: 6, height: 6)
            Text(label)
                .font(.signetMono(8.5, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(ready ? SignetTheme.muted : SignetTheme.faint)
        }
    }

    // MARK: - Step panels

    private var appPanel: some View {
        SignetPanel {
            VStack(alignment: .leading, spacing: 12) {
                SignetPanelTitle(index: "01", title: "Приложение", trailing: ipaURL == nil || ipaVersion.isEmpty ? nil : "v\(ipaVersion)")
                SignetFileSlot(
                    icon: "shippingbox",
                    tint: SignetTheme.accent,
                    title: "Исходный IPA",
                    subtitle: ipaURL == nil ? "Выбери .ipa из «Файлов» или библиотеки" : (ipaDetails.isEmpty ? (ipaURL?.lastPathComponent ?? "") : ipaDetails),
                    ready: ipaURL != nil
                ) { showIPA = true }
                if !savedIPAs.isEmpty {
                    SignetFileRail(files: savedIPAs) { selectIPA($0) }
                }
                if ipaURL != nil {
                    SignetDivider()
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { showAppEdits.toggle() }
                    } label: {
                        HStack(spacing: 12) {
                            SignetGlyph(symbol: "paintbrush", tint: SignetTheme.accent2, size: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Оформление приложения")
                                    .font(.signetBody(13, weight: .semibold))
                                    .foregroundStyle(SignetTheme.text)
                                Text("Название, версия и иконка")
                                    .font(.signetBody(11))
                                    .foregroundStyle(SignetTheme.muted)
                            }
                            Spacer(minLength: 6)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(SignetTheme.faint)
                                .rotationEffect(.degrees(showAppEdits ? 180 : 0))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SignetPressStyle())
                    if showAppEdits {
                        HStack(spacing: 12) {
                            if let customIconPreview {
                                Image(uiImage: customIconPreview)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: 42, height: 42)
                                    .clipped()
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            } else {
                                SignetGlyph(symbol: "photo", tint: SignetTheme.accent2, size: 38)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Иконка приложения")
                                    .font(.signetBody(13, weight: .semibold))
                                    .foregroundStyle(SignetTheme.text)
                                Text(customIconData == nil ? "По умолчанию из IPA" : "Своя иконка")
                                    .font(.signetBody(11))
                                    .foregroundStyle(SignetTheme.muted)
                            }
                            Spacer(minLength: 8)
                            Button("Выбрать") { showIconPicker = true }
                                .buttonStyle(SignetChipButtonStyle())
                            if customIconData != nil {
                                Button {
                                    customIconData = nil
                                    customIconPreview = nil
                                    photoItem = nil
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 17))
                                        .foregroundStyle(SignetTheme.faint)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        SignetInput(placeholder: "Название приложения", text: $customName)
                        SignetInput(placeholder: "Версия", text: $customVersion)
                    }
                }
            }
        }
    }

    private var certificatePanel: some View {
        SignetPanel {
            VStack(alignment: .leading, spacing: 12) {
                SignetPanelTitle(index: "02", title: "Сертификат", tint: SignetTheme.amber)
                SignetFileSlot(
                    icon: "key.horizontal",
                    tint: SignetTheme.amber,
                    title: "Сертификат P12",
                    subtitle: p12URL?.lastPathComponent ?? "Сертификат с приватным ключом",
                    ready: p12URL != nil
                ) { showP12 = true }
                if !savedP12s.isEmpty {
                    SignetFileRail(files: savedP12s) { selectP12($0) }
                }
                if p12URL != nil {
                    SignetSecretInput(placeholder: "Пароль сертификата", text: $password)
                }
                Text("Пароль P12 хранится в Keychain и не покидает устройство.")
                    .font(.signetBody(11))
                    .foregroundStyle(SignetTheme.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var profilePanel: some View {
        SignetPanel {
            VStack(alignment: .leading, spacing: 12) {
                SignetPanelTitle(index: "03", title: "Профиль и Bundle ID", tint: SignetTheme.green)
                SignetFileSlot(
                    icon: "doc.badge.gearshape",
                    tint: SignetTheme.green,
                    title: "Provisioning profile",
                    subtitle: profileURL?.lastPathComponent ?? "Выбери .mobileprovision",
                    ready: profileURL != nil
                ) { showProfile = true }
                if !savedProfiles.isEmpty {
                    SignetFileRail(files: savedProfiles) { selectProfile($0) }
                }
                if let line = profilePatternLine {
                    Text(line)
                        .font(.signetMono(10, weight: .medium))
                        .foregroundStyle(SignetTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                SignetInput(placeholder: "com.example.application", text: $bundleID, mono: true, icon: "number")
                HStack(spacing: 8) {
                    Button { showEntitlements = true } label: {
                        Label(
                            entitlementsOverride == nil ? "Entitlements" : "Entitlements изменены",
                            systemImage: "checklist"
                        )
                    }
                    .buttonStyle(SignetChipButtonStyle())
                    .disabled(profileURL == nil)
                    .opacity(profileURL == nil ? 0.5 : 1)
                    if entitlementsOverride != nil {
                        Button(role: .destructive) {
                            entitlementsOverride = nil
                        } label: {
                            Label("Сбросить", systemImage: "arrow.uturn.backward")
                        }
                        .buttonStyle(SignetChipButtonStyle())
                    }
                    Spacer(minLength: 0)
                }
                Text("Bundle ID берётся из IPA, его можно изменить. Entitlements по умолчанию — из профиля.")
                    .font(.signetBody(11))
                    .foregroundStyle(SignetTheme.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var profilePatternLine: String? {
        guard !profilePattern.isEmpty else { return nil }
        if let explicit = profileExplicitID {
            return "App ID профиля: \(explicit) (фиксированный)"
        }
        if profilePattern == "*" {
            return "Wildcard App ID (*) — подходит для любого Bundle ID"
        }
        return "Wildcard App ID: \(profilePattern)"
    }

    private var advancedPanel: some View {
        SignetPanel {
            VStack(alignment: .leading, spacing: 12) {
                SignetPanelTitle(
                    index: "04",
                    title: "Твики и правки",
                    trailing: tweaks.isEmpty ? nil : "\(tweaks.count)",
                    tint: SignetTheme.accent2
                )
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showAdvanced.toggle() }
                } label: {
                    HStack(spacing: 12) {
                        SignetGlyph(symbol: "slider.horizontal.3", tint: SignetTheme.accent2, size: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Твики, правки IPA и установка")
                                .font(.signetBody(13, weight: .semibold))
                                .foregroundStyle(SignetTheme.text)
                            Text(".deb и .dylib, плагины, совместимость")
                                .font(.signetBody(11))
                                .foregroundStyle(SignetTheme.muted)
                        }
                        Spacer(minLength: 6)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(SignetTheme.faint)
                            .rotationEffect(.degrees(showAdvanced ? 180 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(SignetPressStyle())
                if showAdvanced {
                    SignetDivider()
                    Button { showTweaks = true } label: {
                        HStack(spacing: 12) {
                            SignetGlyph(symbol: "puzzlepiece.extension", tint: SignetTheme.accent2, size: 38)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Добавить .deb или .dylib")
                                    .font(.signetBody(13.5, weight: .semibold))
                                    .foregroundStyle(SignetTheme.text)
                                Text(unpackingTweak ? "Распаковка пакета…" : "Твики, библиотеки и preference bundles")
                                    .font(.signetMono(10.5, weight: .medium))
                                    .foregroundStyle(SignetTheme.muted)
                            }
                            Spacer(minLength: 8)
                            if unpackingTweak {
                                ProgressView().tint(SignetTheme.accent2)
                            } else {
                                Image(systemName: "plus.circle")
                                    .font(.system(size: 20, weight: .medium))
                                    .foregroundStyle(SignetTheme.faint)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SignetPressStyle())
                    .disabled(unpackingTweak)
                    ForEach(tweaks, id: \.self) { package in
                        HStack(spacing: 12) {
                            SignetGlyph(symbol: package.title.lowercased().hasSuffix(".dylib") ? "shippingbox" : "archivebox", tint: SignetTheme.accent2, size: 32)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(package.title)
                                    .font(.signetMono(11, weight: .semibold))
                                    .foregroundStyle(SignetTheme.text)
                                    .lineLimit(2)
                                Text(package.summary)
                                    .font(.signetBody(11))
                                    .foregroundStyle(SignetTheme.muted)
                            }
                            Spacer(minLength: 8)
                            Button {
                                tweaks.removeAll { $0 == package }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 17))
                                    .foregroundStyle(SignetTheme.faint)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    SignetDivider()
                    VStack(alignment: .leading, spacing: 8) {
                        SignetToggleRow(title: "Слабая загрузка (weak)", isOn: $weakTweaks)
                        SignetToggleRow(title: "Удалить все плагины приложения", isOn: $removeAppPlugins)
                        SignetToggleRow(title: "Удалить плагины для часов", isOn: $removeWatchPlugins)
                        SignetToggleRow(title: "Понизить требуемую версию iOS до 10.0", isOn: $lowerMinimumIOS)
                        SignetToggleRow(title: "Удалить UISupportedDevices", isOn: $removeSupportedDevices)
                        SignetToggleRow(title: "Удалить URL-схемы", isOn: $removeURLSchemes)
                        SignetToggleRow(title: "Включить доступ к файлам", isOn: $enableFileAccess)
                        SignetToggleRow(title: "Устанавливать сразу после подписи", detail: "Открывает системное окно iOS (itms-services)", isOn: $autoInstall)
                    }
                    Text("Твики из .deb распаковываются на устройстве: .lzma, .gz и .xz. Dylib добавляются в приложение и подписываются вместе с ним.")
                        .font(.signetBody(11))
                        .foregroundStyle(SignetTheme.faint)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - Result & history

    private func resultPanel(_ url: URL) -> some View {
        SignetPanel(tone: SignetTheme.green) {
            VStack(alignment: .leading, spacing: 12) {
                SignetPanelTitle(title: "Результат", trailing: "Готово", tint: SignetTheme.green)
                HStack(spacing: 12) {
                    SignetGlyph(symbol: "checkmark.seal.fill", tint: SignetTheme.green, size: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(url.lastPathComponent)
                            .font(.signetMono(11, weight: .semibold))
                            .foregroundStyle(SignetTheme.text)
                            .lineLimit(2)
                        Text(signedFileMeta(url))
                            .font(.signetBody(11))
                            .foregroundStyle(SignetTheme.muted)
                    }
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
                    .buttonStyle(SignetChipButtonStyle())
                    if localInstallServer != nil {
                        Button(role: .destructive) {
                            stopInstall()
                        } label: {
                            Label("Остановить установку", systemImage: "stop.circle")
                        }
                        .buttonStyle(SignetChipButtonStyle())
                    }
                    Spacer(minLength: 0)
                }
                Text("IPA остаётся на iPhone. Для Ad Hoc установки профиль должен содержать UDID этого iPhone. Не закрывай Signet, пока iOS не начнёт загрузку.")
                    .font(.signetBody(11))
                    .foregroundStyle(SignetTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var historyPanel: some View {
        SignetPanel {
            VStack(alignment: .leading, spacing: 12) {
                SignetPanelTitle(
                    title: "История подписей",
                    trailing: "\(min(signedHistory.count, 12))",
                    tint: SignetTheme.green
                )
                ForEach(Array(signedHistory.prefix(12)), id: \.path) { url in
                    VStack(alignment: .leading, spacing: 9) {
                        HStack(spacing: 12) {
                            SignetGlyph(symbol: "checkmark.seal.fill", tint: SignetTheme.green, size: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(url.lastPathComponent)
                                    .font(.signetMono(11, weight: .semibold))
                                    .foregroundStyle(SignetTheme.text)
                                    .lineLimit(1)
                                Text(signedFileMeta(url))
                                    .font(.signetBody(11))
                                    .foregroundStyle(SignetTheme.muted)
                            }
                            Spacer(minLength: 8)
                        }
                        HStack(spacing: 8) {
                            Button {
                                Task { await startDirectInstall(fileURL: url) }
                            } label: {
                                Label("Установить", systemImage: "arrow.down.to.line")
                            }
                            .buttonStyle(SignetChipButtonStyle())
                            ShareLink(item: url) {
                                Label("Экспорт", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(SignetChipButtonStyle())
                            Spacer(minLength: 0)
                        }
                    }
                    if url.path != signedHistory.prefix(12).last?.path {
                        SignetDivider()
                    }
                }
                Text("Последние подписанные IPA из SignetFolder. Нажми «Установить», чтобы отправить файл в системный установщик iOS.")
                    .font(.signetBody(11))
                    .foregroundStyle(SignetTheme.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Bottom signing console (progress ring lives here)

    private var signingConsole: some View {
        HStack(spacing: 12) {
            statusRing
            VStack(alignment: .leading, spacing: 2) {
                Text(stateLabel.uppercased())
                    .font(.signetMono(9, weight: .bold))
                    .tracking(1.5)
                    .foregroundStyle(stateColor == SignetTheme.muted ? SignetTheme.muted : stateColor)
                Text(status)
                    .font(.signetBody(12, weight: .medium))
                    .foregroundStyle(error ? SignetTheme.red : SignetTheme.text.opacity(0.86))
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            Button(action: startSigning) {
                Group {
                    if busy {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 17, weight: .bold))
                    }
                }
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(Circle().fill(canSign && !busy ? SignetTheme.accent : SignetTheme.raised))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8))
                .shadow(color: SignetTheme.glow && canSign && !busy ? SignetTheme.accent.opacity(0.4) : .clear, radius: 12, x: 0, y: 4)
            }
            .buttonStyle(SignetPressStyle())
            .disabled(!canSign || busy)
            .accessibilityLabel("Подписать IPA")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(SignetTheme.panelDark.opacity(0.97))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(SignetTheme.lineStrong, lineWidth: 0.8)
                )
        )
        .padding(.horizontal, 14)
        .padding(.bottom, 72)
    }

    private var stateColor: Color {
        if busy { return SignetTheme.accent }
        if error { return SignetTheme.red }
        if outputURL != nil { return SignetTheme.green }
        return SignetTheme.muted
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
            Circle().stroke(SignetTheme.line, lineWidth: 3.5)
            if busy && indeterminate {
                TimelineView(.animation) { context in
                    let seconds = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.2)
                    Circle()
                        .trim(from: 0, to: 0.28)
                        .stroke(SignetTheme.accent, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                        .rotationEffect(.degrees(seconds / 1.2 * 360))
                }
            } else {
                Circle()
                    .trim(from: 0, to: ringFraction)
                    .stroke(stateColor, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.2), value: ringFraction)
            }
            if busy && indeterminate {
                Image(systemName: "signature")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SignetTheme.accent)
            } else if error {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(stateColor)
            } else if !busy && outputURL != nil {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(stateColor)
            } else {
                Text("\(Int(ringFraction * 100))%")
                    .font(.signetMono(10, weight: .bold))
                    .foregroundStyle(stateColor)
            }
        }
        .frame(width: 44, height: 44)
    }

    // MARK: - Helpers

    private var canSign: Bool {
        ipaURL != nil && p12URL != nil && profileURL != nil && !password.isEmpty && !bundleID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var heroTitle: String {
        let name = customName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { return name }
        if !ipaName.isEmpty { return ipaName }
        return ipaURL == nil ? "Приложение не выбрано" : "IPA"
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

    private func stopInstall() {
        localInstallServer?.stop()
        localInstallServer = nil
        if installBackgroundTask != .invalid {
            UIApplication.shared.endBackgroundTask(installBackgroundTask)
            installBackgroundTask = .invalid
        }
        status = "Локальная раздача IPA остановлена."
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
                    refreshSaved()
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

// MARK: - Entitlements editor

struct EntitlementsEditorSheet: View {
    let profileURL: URL?
    let bundleID: String
    @Binding var customXML: String?
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                if let errorText {
                    Text(errorText)
                        .font(.signetBody(12))
                        .foregroundStyle(SignetTheme.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 18)
                        .padding(.top, 8)
                }
                TextEditor(text: $text)
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .background(SignetTheme.panelFill, in: RoundedRectangle(cornerRadius: SignetTheme.cornerSmall, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: SignetTheme.cornerSmall, style: .continuous)
                            .strokeBorder(SignetTheme.line, lineWidth: 0.8)
                    )
                    .padding(.horizontal, 18)
                    .padding(.bottom, 12)
            }
            .background(SignetBackdrop())
            .navigationTitle("Entitlements")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Сбросить") { reset() }
                        .foregroundStyle(SignetTheme.muted)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Сохранить") { save() }
                        .font(.signetBody(14, weight: .bold))
                        .foregroundStyle(SignetTheme.accent)
                }
            }
            .onAppear {
                if text.isEmpty {
                    text = customXML ?? defaultXML() ?? Self.emptyPlist
                }
            }
        }
        .preferredColorScheme(.dark)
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
