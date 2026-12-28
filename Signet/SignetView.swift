import SwiftUI
import UniformTypeIdentifiers
import UIKit
import Security
import RorkSign

enum SignetStyle {
    static var background: Color { SignetTheme.canvas }
    static var surface: Color { SignetTheme.surface }
    static var surface2: Color { SignetTheme.surface2 }
    static var line: Color { SignetTheme.line }
    static var text: Color { SignetTheme.text }
    static var muted: Color { SignetTheme.muted }
    static var purple: Color { SignetTheme.accent }
    static var pink: Color { SignetTheme.accent2 }
    static var green: Color { SignetTheme.green }
    static var amber: Color { SignetTheme.amber }
    static var red: Color { SignetTheme.warning }
    static var accentGradient: LinearGradient { SignetTheme.accentGradient }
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
            .background(SignetCardBackground())
            .overlay(
                RoundedRectangle(cornerRadius: SignetTheme.corner, style: .continuous)
                    .strokeBorder(SignetTheme.line, lineWidth: 0.8)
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
            .font(.system(.body, design: .rounded, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(
                SignetTheme.accentGradient,
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.35), Color.white.opacity(0.04)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.9
                    )
            )
            .shadow(color: SignetTheme.glow ? SignetStyle.purple.opacity(configuration.isPressed ? 0.15 : 0.4) : .clear, radius: 9, y: 4)
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.easeOut(duration: 0.18), value: configuration.isPressed)
    }
}

struct SignetSoftButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.footnote, design: .rounded, weight: .semibold))
            .foregroundStyle(SignetStyle.text)
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .background(Color.white.opacity(0.06), in: Capsule())
            .overlay(Capsule().strokeBorder(SignetStyle.line, lineWidth: 0.8))
            .opacity(configuration.isPressed ? 0.65 : 1)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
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
                    .font(.system(size: 18, weight: .bold, design: .rounded))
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
                RoundedRectangle(cornerRadius: SignetTheme.corner, style: .continuous)
                    .fill(SignetStyle.surface)
                RoundedRectangle(cornerRadius: SignetTheme.corner, style: .continuous)
                    .fill(SignetTheme.accentWash)
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [SignetStyle.purple.opacity(0.42), .clear],
                            center: .center,
                            startRadius: 0,
                            endRadius: 80
                        )
                    )
                    .frame(width: 160, height: 160)
                    .offset(x: 44, y: -70)
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: SignetTheme.corner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: SignetTheme.corner, style: .continuous)
                .strokeBorder(SignetStyle.purple.opacity(0.30), lineWidth: 0.9)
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
    @StateObject private var appearance = SignetAppearance.shared

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { Sources().withSignetTabBar($tab) }
                .toolbar(.hidden, for: .tabBar)
                .tabItem { Label("Каталог", systemImage: "square.grid.2x2.fill") }
                .tag(0)
            NavigationStack { SignerScreen().withSignetTabBar($tab) }
                .toolbar(.hidden, for: .tabBar)
                .tabItem { Label("Подпись", systemImage: "signature") }
                .tag(1)
            NavigationStack { Certs().withSignetTabBar($tab) }
                .toolbar(.hidden, for: .tabBar)
                .tabItem { Label("Сертификаты", systemImage: "checkmark.seal.fill") }
                .tag(2)
            NavigationStack { FileManagerScreen().withSignetTabBar($tab) }
                .toolbar(.hidden, for: .tabBar)
                .tabItem { Label("Файлы", systemImage: "folder.fill") }
                .tag(3)
            NavigationStack { Library().withSignetTabBar($tab) }
                .toolbar(.hidden, for: .tabBar)
                .tabItem { Label("Библиотека", systemImage: "square.stack.3d.up.fill") }
                .tag(4)
        }
        .tint(SignetStyle.purple)
        .preferredColorScheme(.dark)
    }
}

struct SettingsPanel: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var appearance = SignetAppearance.shared
    @AppStorage("signet.animationSpeed") private var animationSpeed = 1.0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    appearanceCard
                    previewCard
                    animationCard
                    aboutCard
                    SignetNotice(
                        icon: "lock.shield.fill",
                        tint: SignetStyle.muted,
                        text: "Подпись зависит от совместимости сертификата, provisioning profile и исходного IPA."
                    )
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .background(SignetBackdrop())
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Готово") { dismiss() }.fontWeight(.semibold)
                }
            }
        }
    }

    private var appearanceCard: some View {
        SignetCard {
            VStack(alignment: .leading, spacing: 14) {
                SignetCardHeader(title: "Оформление", icon: "paintpalette.fill")

                Text("Акцент")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(SignetStyle.muted)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 70), spacing: 10)], spacing: 12) {
                    ForEach(AccentPalette.all) { palette in
                        accentSwatch(palette)
                    }
                }

                SignetDivider()

                Text("Фон")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(SignetStyle.muted)
                SignetSegmentedControl(
                    items: SignetBackgroundStyle.allCases.map {
                        SignetSegmentedItem(value: $0, title: $0.title, icon: $0.icon)
                    },
                    selection: $appearance.backgroundStyle
                )

                Text("Карточки")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(SignetStyle.muted)
                SignetSegmentedControl(
                    items: SignetCardStyle.allCases.map {
                        SignetSegmentedItem(value: $0, title: $0.title, icon: $0.icon)
                    },
                    selection: $appearance.cardStyle
                )

                SignetDivider()

                Toggle(isOn: $appearance.glowEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Свечение акцента")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(SignetStyle.text)
                        Text("Подсветка кнопок, вкладок и карточек")
                            .font(.caption2)
                            .foregroundStyle(SignetStyle.muted)
                    }
                }
                .tint(SignetStyle.purple)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Скругление")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(SignetStyle.text)
                        Spacer()
                        Text("\(Int(appearance.cornerRadius)) pt")
                            .font(.system(.footnote, design: .monospaced).weight(.semibold))
                            .foregroundStyle(SignetStyle.purple)
                    }
                    Slider(value: $appearance.cornerRadius, in: 12...32, step: 1)
                        .tint(SignetStyle.purple)
                }
            }
        }
    }

    private func accentSwatch(_ palette: AccentPalette) -> some View {
        let selected = appearance.accentID == palette.id
        return Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                appearance.accentID = palette.id
            }
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(palette.gradient)
                        .frame(width: 42, height: 42)
                        .shadow(color: SignetTheme.glow ? palette.primary.opacity(selected ? 0.55 : 0.2) : .clear, radius: 8, y: 3)
                    if selected {
                        Circle()
                            .strokeBorder(Color.white.opacity(0.9), lineWidth: 2)
                            .frame(width: 42, height: 42)
                        Image(systemName: "checkmark")
                            .font(.system(size: 14, weight: .heavy))
                            .foregroundStyle(.white)
                    }
                }
                Text(palette.name)
                    .font(.system(size: 11, weight: selected ? .bold : .medium, design: .rounded))
                    .foregroundStyle(selected ? SignetStyle.text : SignetStyle.muted)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var previewCard: some View {
        SignetCard {
            VStack(alignment: .leading, spacing: 12) {
                SignetCardHeader(title: "Предпросмотр")
                HStack(spacing: 12) {
                    SignetIconTile(symbol: "signature", tint: SignetStyle.purple, size: 44, filled: true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Signet")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(SignetStyle.text)
                        Text("Акцент · \(appearance.palette.name)")
                            .font(.caption)
                            .foregroundStyle(SignetStyle.muted)
                    }
                    Spacer(minLength: 6)
                    SignetPill(text: "Готово", color: SignetStyle.green)
                }
                SignetProgressBar(value: 0.62)
                HStack(spacing: 8) {
                    Button("Подписать") {}
                        .buttonStyle(SignetPrimaryButtonStyle())
                    Button("Ещё") {}
                        .buttonStyle(SignetSoftButtonStyle())
                }
            }
        }
    }

    private var animationCard: some View {
        SignetCard {
            VStack(alignment: .leading, spacing: 10) {
                SignetCardHeader(title: "Анимации", icon: "speedometer")
                HStack {
                    Text("Скорость")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(SignetStyle.text)
                    Spacer()
                    Text(String(format: "%.1f×", animationSpeed))
                        .font(.system(.footnote, design: .monospaced).weight(.semibold))
                        .foregroundStyle(SignetStyle.purple)
                }
                Slider(value: $animationSpeed, in: 0.3...5.0, step: 0.1)
                    .tint(SignetStyle.purple)
            }
        }
    }

    private var aboutCard: some View {
        SignetCard {
            VStack(alignment: .leading, spacing: 10) {
                SignetCardHeader(title: "О приложении", icon: "info.circle.fill")
                aboutRow("Версия интерфейса", "Signet 2.1")
                SignetDivider()
                aboutRow("Обработка", "На устройстве")
                SignetDivider()
                aboutRow("Минимальная iOS", "16.0")
                SignetDivider()
                aboutRow("Приватный ключ", "Не отправляется на сервер")
            }
        }
    }

    private func aboutRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(SignetStyle.muted)
            Spacer()
            Text(value)
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .foregroundStyle(SignetStyle.text)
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
    @StateObject private var appearance = SignetAppearance.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                SignetScreenHeader(title: "Сертификаты", subtitle: "P12 и .mobileprovision на устройстве", eyebrow: "Signet")
                importCard
                certCard
                profileCard
                SignetNotice(
                    icon: isError ? "exclamationmark.triangle.fill" : "lock.shield.fill",
                    tint: isError ? SignetStyle.red : SignetStyle.green,
                    text: note
                )
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 112)
        }
        .scrollIndicators(.hidden)
        .background(SignetBackdrop())
        .toolbar(.hidden, for: .navigationBar)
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

    private var importCard: some View {
        SignetCard {
            VStack(spacing: 12) {
                SignetCardHeader(title: "Импорт", icon: "square.and.arrow.down", tint: SignetStyle.green)
                Button { showImport = true } label: {
                    SignetLineRow(
                        icon: "plus.circle.fill",
                        tint: SignetStyle.green,
                        title: "Импортировать .p12 или .mobileprovision",
                        subtitle: "Из приложения «Файлы»"
                    ) {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(SignetStyle.muted)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var certCard: some View {
        SignetCard {
            VStack(spacing: 12) {
                SignetCardHeader(title: "Сертификаты (.p12)", icon: "key.horizontal.fill", tint: SignetStyle.amber, trailing: "\(p12Files.count)")
                if p12Files.isEmpty {
                    Text("Пока нет сертификатов")
                        .font(.caption)
                        .foregroundStyle(SignetStyle.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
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

    private var profileCard: some View {
        SignetCard {
            VStack(spacing: 12) {
                SignetCardHeader(title: "Профили (.mobileprovision)", icon: "doc.badge.gearshape", tint: SignetStyle.green, trailing: "\(profileFiles.count)")
                if profileFiles.isEmpty {
                    Text("Пока нет профилей")
                        .font(.caption)
                        .foregroundStyle(SignetStyle.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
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

    private func certificateRow(_ url: URL) -> some View {
        HStack(spacing: 10) {
            Button { selectCertificate(url) } label: {
                SignetLineRow(
                    icon: activeP12 == url.lastPathComponent ? "checkmark.seal.fill" : "key.horizontal.fill",
                    tint: activeP12 == url.lastPathComponent ? SignetStyle.green : SignetStyle.amber,
                    title: url.lastPathComponent,
                    subtitle: details[url.lastPathComponent] ?? "Нажми, чтобы выбрать или ввести пароль"
                ) {
                    EmptyView()
                }
            }
            .buttonStyle(.plain)
            Button(role: .destructive) { delete(url, isCertificate: true) } label: {
                Image(systemName: "trash").foregroundStyle(SignetStyle.muted)
            }
            .buttonStyle(.plain)
        }
    }

    private func profileRow(_ url: URL) -> some View {
        HStack(spacing: 10) {
            Button {
                activeProfile = url.lastPathComponent
                note = "Профиль выбран: \(url.lastPathComponent)."
                isError = false
            } label: {
                SignetLineRow(
                    icon: activeProfile == url.lastPathComponent ? "checkmark.seal.fill" : "doc.badge.gearshape",
                    tint: activeProfile == url.lastPathComponent ? SignetStyle.green : SignetStyle.green,
                    title: url.lastPathComponent,
                    subtitle: details[url.lastPathComponent] ?? "Provisioning profile"
                ) {
                    EmptyView()
                }
            }
            .buttonStyle(.plain)
            Button(role: .destructive) { delete(url, isCertificate: false) } label: {
                Image(systemName: "trash").foregroundStyle(SignetStyle.muted)
            }
            .buttonStyle(.plain)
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
            ScrollView {
                VStack(spacing: 14) {
                    SignetCard {
                        HStack(spacing: 12) {
                            SignetIconTile(symbol: "lock.shield.fill", tint: SignetStyle.purple, size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Пароль сертификата")
                                    .font(.system(size: 16, weight: .bold, design: .rounded))
                                    .foregroundStyle(SignetStyle.text)
                                Text(filename)
                                    .font(.caption)
                                    .foregroundStyle(SignetStyle.muted)
                                    .lineLimit(2)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    SignetCard {
                        VStack(spacing: 12) {
                            HStack(spacing: 10) {
                                Image(systemName: "key.fill").foregroundStyle(SignetStyle.amber)
                                Group {
                                    if reveal { TextField("Пароль .p12", text: $password) }
                                    else { SecureField("Пароль .p12", text: $password) }
                                }
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .font(.system(.subheadline, design: .monospaced))
                                .foregroundStyle(SignetStyle.text)
                                Button { reveal.toggle() } label: {
                                    Image(systemName: reveal ? "eye.slash" : "eye").foregroundStyle(SignetStyle.muted)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(
                                SignetStyle.surface2.opacity(0.8),
                                in: RoundedRectangle(cornerRadius: SignetTheme.cornerSmall, style: .continuous)
                            )
                            if let errorText {
                                Text(errorText)
                                    .font(.footnote)
                                    .foregroundStyle(SignetStyle.red)
                                    .frame(maxWidth: .infinity, alignment: .leading)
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
                                .font(.caption2)
                                .foregroundStyle(SignetStyle.muted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(16)
            }
            .scrollIndicators(.hidden)
            .background(SignetBackdrop())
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
    @StateObject private var appearance = SignetAppearance.shared
    @State private var input = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                SignetScreenHeader(title: "Каталог", subtitle: "GitHub-источники приложений", eyebrow: "Signet")
                addCard
                if !catalog.sources.isEmpty { sourcesCard }
                if !catalog.message.isEmpty {
                    SignetNotice(icon: "info.circle.fill", tint: SignetStyle.muted, text: catalog.message)
                }
                if !catalog.apps.isEmpty { appsCard }
                if !catalog.downloaded.isEmpty { downloadedCard }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 112)
        }
        .scrollIndicators(.hidden)
        .background(SignetBackdrop())
        .toolbar(.hidden, for: .navigationBar)
        .tint(SignetStyle.purple)
        .onAppear { catalog.refreshDownloads() }
    }

    private var addCard: some View {
        SignetCard {
            VStack(spacing: 12) {
                SignetCardHeader(title: "Добавить источник", icon: "plus.circle.fill")
                TextField("https://github.com/owner/repo", text: $input)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(SignetStyle.text)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        SignetStyle.surface2.opacity(0.8),
                        in: RoundedRectangle(cornerRadius: SignetTheme.cornerSmall, style: .continuous)
                    )
                HStack(spacing: 8) {
                    Button {
                        catalog.add(input)
                        input = ""
                    } label: {
                        Label("Добавить источник", systemImage: "plus.circle.fill")
                    }
                    .buttonStyle(SignetSoftButtonStyle())
                    Button {
                        Task { await catalog.loadAll() }
                    } label: {
                        Label(catalog.isLoading ? "Загрузка…" : "Обновить каталоги", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(SignetSoftButtonStyle())
                    .disabled(catalog.isLoading)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var sourcesCard: some View {
        SignetCard {
            VStack(spacing: 12) {
                SignetCardHeader(title: "Мои источники", icon: "shippingbox.fill", trailing: "\(catalog.sources.count)")
                ForEach(Array(catalog.sources.enumerated()), id: \.offset) { index, source in
                    HStack(spacing: 10) {
                        SignetLineRow(
                            icon: "shippingbox.fill",
                            tint: SignetStyle.purple,
                            title: source
                        ) { EmptyView() }
                        Button {
                            catalog.remove(source)
                        } label: {
                            Image(systemName: "trash").foregroundStyle(SignetStyle.red)
                        }
                        .buttonStyle(.plain)
                    }
                    if index < catalog.sources.count - 1 {
                        SignetDivider()
                    }
                }
            }
        }
    }

    private var appsCard: some View {
        SignetCard {
            VStack(spacing: 12) {
                SignetCardHeader(title: "Приложения", icon: "app.dashed", tint: SignetStyle.pink, trailing: "\(catalog.apps.count)")
                ForEach(Array(catalog.apps.enumerated()), id: \.offset) { index, app in
                    HStack(spacing: 10) {
                        SignetLineRow(
                            icon: "app.dashed",
                            tint: SignetStyle.pink,
                            title: app.name,
                            subtitle: "Версия \(app.version)\(app.description.isEmpty ? "" : " · \(app.description)")"
                        ) { EmptyView() }
                        Button("Скачать") { Task { await catalog.download(app) } }
                            .buttonStyle(SignetSoftButtonStyle())
                    }
                    if index < catalog.apps.count - 1 {
                        SignetDivider()
                    }
                }
            }
        }
    }

    private var downloadedCard: some View {
        SignetCard {
            VStack(spacing: 12) {
                SignetCardHeader(title: "Скачано", icon: "checkmark.circle.fill", tint: SignetStyle.green, trailing: "\(catalog.downloaded.count)")
                ForEach(catalog.downloaded, id: \.self) { name in
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(SignetStyle.green)
                        Text(name)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(SignetStyle.text)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }
}

struct Library: View {
    @State private var files: [URL] = []
    @State private var showImport = false
    @StateObject private var appearance = SignetAppearance.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                SignetScreenHeader(title: "Библиотека", subtitle: "Импорт IPA и редактор приложений", eyebrow: "Signet")
                SignetCard {
                    Button { showImport = true } label: {
                        SignetLineRow(
                            icon: "plus.circle.fill",
                            title: "Добавить IPA",
                            subtitle: "Импорт .ipa из приложения «Файлы»"
                        ) {
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(SignetStyle.muted)
                        }
                    }
                    .buttonStyle(.plain)
                }
                if files.isEmpty {
                    SignetCard {
                        VStack(spacing: 8) {
                            SignetIconTile(symbol: "square.stack.3d.up", tint: SignetStyle.purple, size: 54)
                            Text("Библиотека пока пуста")
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .foregroundStyle(SignetStyle.text)
                            Text("Импортированные IPA появятся здесь.")
                                .font(.footnote)
                                .foregroundStyle(SignetStyle.muted)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                    }
                } else {
                    SignetCard {
                        VStack(spacing: 12) {
                            SignetCardHeader(title: "Мои IPA", icon: "app.dashed", trailing: "\(files.count)")
                            ForEach(files, id: \.path) { file in
                                NavigationLink(value: file) {
                                    SignetLineRow(
                                        icon: "app.dashed",
                                        tint: SignetStyle.purple,
                                        title: file.lastPathComponent,
                                        subtitle: signetSize(file)
                                    ) {
                                        Image(systemName: "chevron.right")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(SignetStyle.muted)
                                    }
                                }
                                .buttonStyle(.plain)
                                if file.path != files.last?.path {
                                    SignetDivider()
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 112)
        }
        .scrollIndicators(.hidden)
        .background(SignetBackdrop())
        .toolbar(.hidden, for: .navigationBar)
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
