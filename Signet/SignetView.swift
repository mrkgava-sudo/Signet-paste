import SwiftUI
import UniformTypeIdentifiers
import UIKit
import Security

enum SignetStyle {
    // Native grouped iOS colors adapt to the user's light/dark appearance.
    static let background = Color(uiColor: .systemGroupedBackground)
    static let surface = Color(uiColor: .secondarySystemGroupedBackground)
    static let surface2 = Color(uiColor: .tertiarySystemGroupedBackground)
    static let line = Color(uiColor: .separator)
    static let text = Color(uiColor: .label)
    static let muted = Color(uiColor: .secondaryLabel)
    static let purple = Color(uiColor: .systemBlue)
    static let pink = Color(uiColor: .systemBlue)
    static let green = Color(uiColor: .systemGreen)
    static let amber = Color(uiColor: .systemOrange)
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
    @AppStorage("signet.animationSpeed") private var animationSpeed = 1.0
    @State private var tab = 1
    @State private var navigationDirection: CGFloat = 1
    @State private var navigationHistory: [Int] = []
    @State private var showSettings = false

    var body: some View {
        ZStack {
            SignetStyle.background.ignoresSafeArea()
            VStack(spacing: 0) {
                header
                Group {
                    switch tab {
                    case 0: Sources()
                    case 1: SignerScreen()
                    case 2: Certs()
                    default: FileManagerScreen()
                    }
                }
                .id(tab)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 18)
                        .onEnded { value in
                            let horizontal = value.translation.width
                            let vertical = value.translation.height
                            guard value.startLocation.x <= 28,
                                  horizontal > 75,
                                  abs(horizontal) > abs(vertical) * 1.3 else { return }
                            navigateBack()
                        }
                )
                .transition(.asymmetric(
                    insertion: .offset(x: navigationDirection * 28)
                        .combined(with: .opacity)
                        .combined(with: .scale(scale: 0.985)),
                    removal: .offset(x: navigationDirection * -18)
                        .combined(with: .opacity)
                        .combined(with: .scale(scale: 0.992))
                ))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                bottomBar
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .sheet(isPresented: $showSettings) {
            SettingsPanel()
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
    }

    private func navigateBack() {
        guard let previousTab = navigationHistory.popLast() else { return }
        navigationDirection = -1
        withAnimation(.timingCurve(0.22, 0.8, 0.2, 1, duration: 0.3 / animationSpeed)) {
            tab = previousTab
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("Signet")
                .font(.system(size: 15.3, weight: .semibold))
                .foregroundStyle(SignetStyle.text)
            Spacer()
            Button { showSettings = true } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 16.2, weight: .regular))
                    .foregroundStyle(SignetStyle.purple)
                    .frame(width: 36, height: 36)
            }
            .accessibilityLabel("Настройки")
        }
        .padding(.horizontal, 16).padding(.top, 3).padding(.bottom, 4)
        .signetGlass(cornerRadius: 16)
    }

    private var bottomBar: some View {
        HStack(spacing: 0) {
            navItem("square.grid.3x1.folder", "Каталог", 0)
            navItem("signature", "Подпись", 1)
            navItem("checkmark.seal", "Сертификаты", 2)
            navItem("folder", "Файлы", 3)
        }
        .padding(.horizontal, 4).padding(.top, 7).padding(.bottom, 4)
        .padding(.horizontal, 7)
        .padding(.bottom, 3)
        .signetGlass(cornerRadius: 20)
        .overlay(alignment: .top) { Rectangle().fill(SignetStyle.line.opacity(0.45)).frame(height: 0.5) }
    }

    private func navItem(_ icon: String, _ title: String, _ index: Int) -> some View {
        Button {
            guard tab != index else { return }
            navigationHistory.append(tab)
            navigationDirection = index > tab ? 1 : -1
            let duration = 0.3 / animationSpeed
            withAnimation(.timingCurve(0.22, 0.8, 0.2, 1, duration: duration)) {
                tab = index
            }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 15.3, weight: .regular))
                Text(title).font(.system(size: 9, weight: .medium))
            }
            .foregroundStyle(tab == index ? SignetStyle.purple : SignetStyle.muted)
            .frame(maxWidth: .infinity).frame(height: 40)
        }
        .buttonStyle(SignetPressStyle())
    }
}

private struct SettingsPanel: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("signet.animationSpeed") private var animationSpeed = 1.0
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Настройки").font(.system(size: 20.7, weight: .bold)).foregroundStyle(SignetStyle.text)
                    Text("Параметры рабочего пространства").font(.system(size: 10.8)).foregroundStyle(SignetStyle.muted)
                }
                Spacer()
                Button("Готово") { dismiss() }.font(.system(size: 11.7, weight: .bold)).foregroundStyle(SignetStyle.purple)
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Скорость анимаций").font(.system(size: 11.7, weight: .medium)).foregroundStyle(SignetStyle.muted)
                    Spacer()
                    Text(String(format: "%.1f×", animationSpeed)).font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(SignetStyle.purple)
                }
                Slider(value: $animationSpeed, in: 0.3...5.0, step: 0.1).tint(SignetStyle.purple)
                HStack {
                    Text("0.3× · Медленно")
                    Spacer()
                    Text("5.0× · Быстро")
                }.font(.system(size: 9.5)).foregroundStyle(SignetStyle.muted)
            }
            .padding(14).signetGlass(cornerRadius: 13)
            settingsLine("Версия интерфейса", value: "SIGNET / 2.0")
            settingsLine("Обработка файлов", value: "Локально на устройстве")
            settingsLine("Минимальная iOS", value: "iOS 16")
            settingsLine("Приватный ключ", value: "Не отправляется на сервер")
            Spacer()
            Text("Подпись зависит от совместимости сертификата, provisioning profile и исходного IPA.").font(.system(size: 11)).foregroundStyle(SignetStyle.muted)
        }
        .padding(22).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(SignetStyle.background.ignoresSafeArea())
    }
    private func settingsLine(_ title: String, value: String) -> some View {
        HStack {
            Text(title).font(.system(size: 11.7, weight: .medium)).foregroundStyle(SignetStyle.muted)
            Spacer()
            Text(value).font(.system(size: 10.8, weight: .semibold)).foregroundStyle(SignetStyle.text)
        }
        .padding(14).signetGlass(cornerRadius: 13)
    }
}

struct Home: View {
    let onNavigate: (Int) -> Void
    @State private var picker = false
    @State private var fileName = "Пока нет IPA"
    @State private var info = "Импортируй приложение, чтобы начать работу."
    @State private var ipaCount = 0
    @State private var certCount = 0

    private var documents: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 19) {
                HStack {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Рабочее пространство").font(.system(size: 10.8, weight: .medium)).foregroundStyle(SignetStyle.muted)
                        Text("Обзор").font(.system(size: 28.8, weight: .bold)).foregroundStyle(SignetStyle.text)
                        Text("Подготовь приложение к установке.").font(.system(size: 13.5)).foregroundStyle(SignetStyle.muted)
                    }
                    Spacer()
                    Image(systemName: "iphone")
                        .font(.system(size: 19.8, weight: .medium))
                        .foregroundStyle(SignetStyle.purple)
                        .frame(width: 52, height: 52)
                        .signetGlass(cornerRadius: 12)
                }
                .padding(.top, 9)

                HStack(spacing: 8) {
                    hudChip("Обработка", value: "На устройстве", icon: "cpu")
                    hudChip("Данные", value: "Локально", icon: "lock.fill")
                    hudChip("Режим", value: "Локальный", icon: "iphone")
                }

                Button { picker = true } label: {
                    ZStack(alignment: .topTrailing) {
                        RoundedRectangle(cornerRadius: 16).fill(SignetStyle.surface2)
                        VStack(alignment: .leading, spacing: 15) {
                            HStack {
                                Label("NEW PROJECT", systemImage: "plus").font(.system(size: 9, weight: .heavy, design: .monospaced)).tracking(1.3)
                                    .foregroundStyle(SignetStyle.purple).padding(.horizontal, 10).padding(.vertical, 7)
                                    .background(SignetStyle.purple.opacity(0.12), in: Capsule())
                                Spacer()
                                Image(systemName: "arrow.up.right").font(.system(size: 12.6, weight: .bold)).foregroundStyle(SignetStyle.text)
                            }
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Импортировать IPA").font(.system(size: 18, weight: .semibold)).foregroundStyle(SignetStyle.text)
                                Text("Выбери приложение из «Файлов»").font(.system(size: 10.8)).foregroundStyle(SignetStyle.muted)
                            }
                            HStack(spacing: 8) {
                                Image(systemName: "square.and.arrow.down.fill")
                                Text("Выбрать файл").font(.system(size: 10, weight: .black, design: .monospaced)).tracking(1.1)
                            }
                            .foregroundStyle(Color(hex: 0x101820)).padding(.horizontal, 15).padding(.vertical, 11)
                            .background(SignetStyle.purple, in: Capsule())
                        }
                        .padding(19)
                    }
                    .frame(height: 164)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    
                }
                .buttonStyle(SignetPressStyle())

                HStack(spacing: 10) {
                    metricCard("IPA FILES", value: "\(ipaCount)", icon: "square.stack.3d.up.fill", tint: SignetStyle.pink)
                    metricCard("CREDENTIALS", value: "\(certCount)", icon: "key.fill", tint: SignetStyle.purple)
                }

                VStack(alignment: .leading, spacing: 13) {
                    HStack {
                        sectionLabel("Недавний проект")
                        Spacer()
                        Button("Библиотека") { onNavigate(4) }.font(.system(size: 9, weight: .heavy, design: .monospaced)).tracking(0.7).foregroundStyle(SignetStyle.pink)
                    }
                    HStack(spacing: 13) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 14).fill(SignetStyle.pink.opacity(0.11)).frame(width: 48, height: 48)
                            Image(systemName: "app.dashed").font(.system(size: 18.9, weight: .medium)).foregroundStyle(SignetStyle.pink)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(fileName).font(.system(size: 11.7, weight: .bold)).foregroundStyle(SignetStyle.text).lineLimit(2)
                            Text(info).font(.system(size: 10)).foregroundStyle(SignetStyle.muted).lineLimit(2)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(SignetStyle.muted)
                    }
                }
                .padding(15).signetGlass(cornerRadius: 13)
                

                VStack(alignment: .leading, spacing: 13) {
                    sectionLabel("Разделы")
                    HStack(spacing: 10) {
                        dashboardAction("Подписать", detail: "IPA + P12 + профиль", icon: "bolt.fill", tint: SignetStyle.purple) { onNavigate(2) }
                        dashboardAction("Сертификаты", detail: "Подписи и профили", icon: "checkmark.seal", tint: SignetStyle.pink) { onNavigate(3) }
                    }
                    HStack(spacing: 10) {
                        dashboardAction("Каталоги", detail: "Источники IPA", icon: "shippingbox.fill", tint: SignetStyle.pink) { onNavigate(1) }
                        dashboardAction("Библиотека", detail: "Все приложения", icon: "square.stack.3d.up.fill", tint: SignetStyle.green) { onNavigate(4) }
                    }
                }
                .padding(16).signetGlass(cornerRadius: 10)
                

                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: "info.circle.fill").foregroundStyle(SignetStyle.amber)
                    Text("Для переподписи нужны действительный сертификат, пароль P12 и совместимый provisioning profile.").font(.system(size: 10)).foregroundStyle(SignetStyle.muted)
                }
                .padding(.horizontal, 3)
            }
            .padding(.horizontal, 18).padding(.bottom, 24)
        }
        .background {
            SignetDocumentPicker(isPresented: $picker, allowedContentTypes: [.item], allowsMultipleSelection: false) { urls in
                guard let url = urls.first else { info = "Выбор отменён."; return }
                importIPA(url)
            }
        }
        .onAppear { refresh() }
    }

    private func hudChip(_ title: String, value: String, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 9, weight: .bold))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 7, weight: .heavy, design: .monospaced)).tracking(0.7)
                Text(value).font(.system(size: 8, weight: .black, design: .monospaced)).lineLimit(1)
            }
        }
        .foregroundStyle(SignetStyle.text).frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9).padding(.vertical, 9)
        .signetGlass(cornerRadius: 11)
        
    }

    private func metricCard(_ title: String, value: String, icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Image(systemName: icon).font(.system(size: 11.7, weight: .semibold)).foregroundStyle(tint)
                Spacer()
                Circle().fill(tint).frame(width: 5, height: 5)
            }
            Text(value).font(.system(size: 21.6, weight: .bold)).foregroundStyle(SignetStyle.text)
            Text(title).font(.system(size: 8, weight: .heavy, design: .monospaced)).tracking(1).foregroundStyle(SignetStyle.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(14)
        .signetGlass(cornerRadius: 12)
        
    }

    private func dashboardAction(_ title: String, detail: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon).font(.system(size: 15.3, weight: .semibold)).foregroundStyle(tint)
                    .frame(width: 37, height: 37).background(tint.opacity(0.11), in: RoundedRectangle(cornerRadius: 11))
                Text(title).font(.system(size: 11.7, weight: .bold)).foregroundStyle(SignetStyle.text)
                Text(detail).font(.system(size: 9)).foregroundStyle(SignetStyle.muted).lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 105, alignment: .leading).padding(13)
            .signetGlass(cornerRadius: 12)
        }
        .buttonStyle(SignetPressStyle())
    }

    private func importIPA(_ source: URL) {
        do {
            guard source.pathExtension.lowercased() == "ipa" else {
                throw NSError(domain: "SignetImport", code: 1, userInfo: [NSLocalizedDescriptionKey: "Нужен файл .ipa."])
            }
            let access = source.startAccessingSecurityScopedResource()
            defer { if access { source.stopAccessingSecurityScopedResource() } }
            try SignetStorage.ensureStructure()
            let destination = SignetStorage.folder(SignetStorage.unsignedApps).appendingPathComponent(source.lastPathComponent)
            if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
            try FileManager.default.copyItem(at: source, to: destination)
            let bytes = (try? destination.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
            fileName = destination.lastPathComponent
            info = "Импортировано · " + ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
            refresh()
        } catch { info = "Ошибка: \(error.localizedDescription)" }
    }

    private func refresh() {
        try? SignetStorage.ensureStructure()
        let files = (try? FileManager.default.contentsOfDirectory(at: SignetStorage.folder(SignetStorage.unsignedApps), includingPropertiesForKeys: nil)) ?? []
        let ipaFiles = files.filter { $0.pathExtension.lowercased() == "ipa" }
        ipaCount = ipaFiles.count
        certCount = (UserDefaults.standard.stringArray(forKey: "certs") ?? []).count
        if let first = ipaFiles.sorted(by: { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }).first {
            fileName = first.lastPathComponent
            if info == "Импортируй приложение, чтобы начать работу." { info = "Файл уже находится в Signet." }
        }
    }
}


struct Certs: View {
    @State private var picker = false
    @State private var names = UserDefaults.standard.stringArray(forKey: "certs") ?? []
    @State private var note = "Нажми на сертификат .p12, чтобы ввести пароль."
    @State private var activeP12: P12Prompt?
    @State private var savedP12 = UserDefaults.standard.string(forKey: "signet.activeP12")
    @State private var savedProfile = UserDefaults.standard.string(forKey: "signet.activeProfile")
    @State private var selectedP12 = UserDefaults.standard.string(forKey: "signet.activeP12")
    @State private var selectedProfile = UserDefaults.standard.string(forKey: "signet.activeProfile")
    private var documents: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("Сертификаты").font(.system(size: 25.2, weight: .bold)).foregroundStyle(SignetStyle.text)
                    Text("Управляй ключами и профилями подписи.").font(.system(size: 12.6)).foregroundStyle(SignetStyle.muted)
                }.padding(.top, 8)
                Button { picker = true } label: {
                    Label("Импортировать файлы", systemImage: "plus")
                        .font(.system(size: 13.5, weight: .bold)).frame(maxWidth: .infinity).padding(17)
                        .foregroundStyle(.white).background(SignetStyle.purple).clipShape(RoundedRectangle(cornerRadius: 17))
                }.buttonStyle(SignetPressStyle())
                VStack(alignment: .leading, spacing: 13) {
                    HStack {
                        sectionLabel("МОИ ФАЙЛЫ")
                        Spacer()
                        Text("\(names.count) ФАЙЛ(ОВ)").font(.system(size: 9, weight: .bold)).foregroundStyle(SignetStyle.muted)
                    }
                    if names.isEmpty {
                        VStack(spacing: 9) {
                            Image(systemName: "key.horizontal").font(.system(size: 25.2)).foregroundStyle(SignetStyle.muted)
                            Text("Пока нет сертификатов").font(.system(size: 12.6, weight: .semibold)).foregroundStyle(SignetStyle.text)
                            Text("Добавь .p12 и .mobileprovision").font(.system(size: 10.8)).foregroundStyle(SignetStyle.muted)
                        }.frame(maxWidth: .infinity).padding(.vertical, 25)
                    } else {
                        ForEach(names, id: \.self) { name in
                            let isP12 = name.lowercased().hasSuffix(".p12")
                            Button {
                                if isP12 {
                                    selectedP12 = name
                                    activeP12 = P12Prompt(id: name)
                                } else {
                                    selectedProfile = name
                                    note = "Выбран профиль: \(name). Теперь нажми общую кнопку сохранения."
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 12).fill((isP12 ? SignetStyle.purple : SignetStyle.green).opacity(0.14)).frame(width: 43, height: 43)
                                        Image(systemName: isP12 ? "lock.shield.fill" : "doc.badge.gearshape").font(.system(size: 16.2)).foregroundStyle(isP12 ? SignetStyle.purple : SignetStyle.green)
                                    }
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(name).font(.system(size: 10.8, weight: .semibold)).foregroundStyle(SignetStyle.text).multilineTextAlignment(.leading).lineLimit(3)
                                        Text(isP12 ? (P12PasswordVault.hasPassword(for: name) ? "Пароль проверен · Keychain" : "Нажми, чтобы проверить пароль") : "Provisioning profile")
                                            .font(.system(size: 10)).foregroundStyle(SignetStyle.muted)
                                    }
                                    Spacer(minLength: 0)
                                    if isP12 ? P12PasswordVault.hasPassword(for: name) : true {
                                        Image(systemName: (isP12 ? savedP12 == name : savedProfile == name) ? "checkmark.seal.fill" : "chevron.right")
                                            .font(.system(size: 14.4, weight: .semibold)).foregroundStyle((isP12 ? savedP12 == name : savedProfile == name) ? SignetStyle.green : SignetStyle.muted)
                                    } else {
                                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(SignetStyle.muted)
                                    }
                                }.padding(12).background(SignetStyle.surface2).clipShape(RoundedRectangle(cornerRadius: 12))
                            }.buttonStyle(SignetPressStyle())
                            HStack(spacing: 7) {
                                Image(systemName: isP12 ? (selectedP12 == name ? "checkmark.circle.fill" : "key.fill") : (selectedProfile == name ? "checkmark.circle.fill" : "doc.text"))
                                Text(isP12 ? (P12PasswordVault.hasPassword(for: name) ? "Пароль сохранён" : "Требуется пароль") : (selectedProfile == name ? "Профиль выбран" : "Нажми, чтобы выбрать профиль"))
                                Spacer()
                            }
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle((isP12 ? selectedP12 == name && P12PasswordVault.hasPassword(for: name) : selectedProfile == name) ? SignetStyle.green : SignetStyle.muted)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                        }
                    }
                }.padding(16).background(SignetStyle.surface).clipShape(RoundedRectangle(cornerRadius: 13))
                Button(action: saveSigningPair) {
                    HStack(spacing: 9) {
                        Image(systemName: "checkmark.shield.fill")
                        Text("СОХРАНИТЬ ДЛЯ ПОДПИСИ")
                        Spacer()
                        Image(systemName: "arrow.right")
                    }
                    .font(.system(size: 10.8, weight: .black, design: .monospaced))
                    .foregroundStyle(Color(hex: 0x101820))
                    .padding(17)
                    .background(SignetStyle.purple, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(SignetPressStyle())
                .disabled(selectedP12 == nil || selectedProfile == nil)
                .opacity(selectedP12 == nil || selectedProfile == nil ? 0.45 : 1)

                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: "lock.fill").foregroundStyle(SignetStyle.green)
                    Text(note).font(.system(size: 11)).foregroundStyle(SignetStyle.muted)
                }.padding(.horizontal, 3)
            }.padding(.horizontal, 20).padding(.bottom, 24)
        }
        .background {
            SignetDocumentPicker(isPresented: $picker, allowedContentTypes: [.item], allowsMultipleSelection: true) { urls in
                importCertificates(urls)
            }
        }
        .sheet(item: $activeP12) { item in
            P12PasswordSheet(filename: item.id, fileURL: SignetStorage.storedFile(named: item.id, in: SignetStorage.certificates)) { result in
                names = UserDefaults.standard.stringArray(forKey: "certs") ?? names
                note = result
                // Saving the P12 password completes the pair in one action
                // whenever a provisioning profile was imported/selected too.
                if selectedProfile != nil {
                    saveSigningPair()
                }
            }
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
        }
    }
    private func saveSigningPair() {
        guard let p12Name = selectedP12,
              let profileName = selectedProfile else {
            note = "Импортируй или выбери оба файла: P12 и provisioning profile."
            return
        }
        guard let password = P12PasswordVault.password(for: p12Name) else {
            note = "Введи пароль P12. После проверки профиль сохранится автоматически."
            activeP12 = P12Prompt(id: p12Name)
            return
        }
        do {
            let p12URL = SignetStorage.storedFile(named: p12Name, in: SignetStorage.certificates)
            let profileURL = SignetStorage.storedFile(named: profileName, in: SignetStorage.profiles)
            guard FileManager.default.fileExists(atPath: p12URL.path),
                  FileManager.default.fileExists(atPath: profileURL.path) else {
                throw NSError(domain: "SignetCredentials", code: 1, userInfo: [NSLocalizedDescriptionKey: "Один из файлов не найден. Импортируй сертификат и профиль заново."])
            }
            let p12Data = try Data(contentsOf: p12URL)
            let profileData = try Data(contentsOf: profileURL)
            let certificateName = try SignetSigningEngine.validateSigningAssets(
                p12Data: p12Data,
                password: password,
                profileData: profileData
            )

            // Commit both names together only after the pair passes validation.
            UserDefaults.standard.set(p12Name, forKey: "signet.activeP12")
            UserDefaults.standard.set(profileName, forKey: "signet.activeProfile")
            savedP12 = p12Name
            savedProfile = profileName
            note = "Готово: сертификат \(certificateName) и профиль сохранены. Оба файла будут подставляться автоматически."
        } catch {
            // Keep the previously saved working pair intact if a new pair is invalid.
            note = "Пара не сохранена: \(error.localizedDescription)"
        }
    }

    private func importCertificates(_ urls: [URL]) {
        guard !urls.isEmpty else { note = "Выбор отменён."; return }
        do {
            var importedP12: String?
            var importedProfile: String?
            var added = 0
            var ignored = 0

            for source in urls {
                let ext = source.pathExtension.lowercased()
                guard ext == "p12" || ext == "mobileprovision" else {
                    ignored += 1
                    continue
                }

                let name = source.lastPathComponent
                try SignetStorage.ensureStructure()
                let destinationFolder = ext == "p12" ? SignetStorage.folder(SignetStorage.certificates) : SignetStorage.folder(SignetStorage.profiles)
                let destination = destinationFolder.appendingPathComponent(name)
                let access = source.startAccessingSecurityScopedResource()
                defer { if access { source.stopAccessingSecurityScopedResource() } }
                if FileManager.default.fileExists(atPath: destination.path) {
                    try FileManager.default.removeItem(at: destination)
                }
                try FileManager.default.copyItem(at: source, to: destination)

                if !names.contains(name) { names.append(name) }
                added += 1
                if ext == "p12" {
                    importedP12 = name
                    // A replaced P12 must never reuse a password from the old file.
                    P12PasswordVault.delete(for: name)
                    if savedP12 == name {
                        savedP12 = nil
                        UserDefaults.standard.removeObject(forKey: "signet.activeP12")
                    }
                } else {
                    importedProfile = name
                    if savedProfile == name {
                        savedProfile = nil
                        UserDefaults.standard.removeObject(forKey: "signet.activeProfile")
                    }
                }
            }

            UserDefaults.standard.set(names, forKey: "certs")

            // Select both files from the same multi-selection. No second profile tap.
            if let importedP12 { selectedP12 = importedP12 }
            if let importedProfile { selectedProfile = importedProfile }

            if let p12Name = importedP12, importedProfile != nil {
                note = "Оба файла импортированы. Введи пароль P12 — после проверки сертификат и профиль сохранятся вместе."
                activeP12 = P12Prompt(id: p12Name)
            } else if let p12Name = importedP12 {
                note = "P12 импортирован. Выбери provisioning profile, затем введи пароль."
                activeP12 = P12Prompt(id: p12Name)
            } else if importedProfile != nil {
                note = "Профиль импортирован и выбран. Теперь добавь P12 и его пароль."
            } else {
                note = added > 0 ? "Импортировано файлов: \(added)." : "Не найдены .p12 или .mobileprovision."
            }
            if ignored > 0 { note += " Пропущено неподдерживаемых файлов: \(ignored)." }
        } catch {
            note = "Ошибка импорта: \(error.localizedDescription)"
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
        VStack(alignment: .leading, spacing: 17) {
            HStack(spacing: 12) {
                Image(systemName: "lock.shield.fill").font(.system(size: 19.8)).foregroundStyle(SignetStyle.purple)
                    .frame(width: 48, height: 48).background(SignetStyle.purple.opacity(0.14)).clipShape(RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 4) {
                    Text("Пароль сертификата").font(.system(size: 17.1, weight: .bold)).foregroundStyle(SignetStyle.text)
                    Text(filename).font(.system(size: 11)).foregroundStyle(SignetStyle.muted).lineLimit(2)
                }
            }
            Text("Введи пароль, который был задан при экспорте файла .p12.").font(.system(size: 11.7)).foregroundStyle(SignetStyle.muted)
            HStack {
                Group {
                    if reveal { TextField("Пароль .p12", text: $password) }
                    else { SecureField("Пароль .p12", text: $password) }
                }
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                Button { reveal.toggle() } label: { Image(systemName: reveal ? "eye.slash" : "eye").foregroundStyle(SignetStyle.muted) }
            }
            .padding(14).background(SignetStyle.surface).clipShape(RoundedRectangle(cornerRadius: 10))
            if let errorText { Text(errorText).font(.system(size: 11)).foregroundStyle(Color(hex: 0xFF7777)) }
            Button(action: validate) {
                HStack {
                    if isChecking { ProgressView().tint(.white) }
                    Text(isChecking ? "Проверка…" : "Проверить и сохранить")
                }
                .font(.system(size: 12.6, weight: .bold)).foregroundStyle(.white).frame(maxWidth: .infinity).padding(15).background(signetGradient).clipShape(RoundedRectangle(cornerRadius: 14))
            }.disabled(password.isEmpty || isChecking).opacity(password.isEmpty ? 0.55 : 1)
            Spacer(minLength: 0)
        }
        .padding(22).background(SignetStyle.background.ignoresSafeArea())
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
                    errorText = "P12 не прошёл проверку: \(error.localizedDescription). Проверь пароль и сам файл."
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
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                pageTitle("Источники", subtitle: "Подключай каталоги приложений из GitHub.")
                VStack(spacing: 11) {
                    TextField("https://github.com/owner/repo", text: $input)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().padding(14)
                        .background(SignetStyle.surface2).clipShape(RoundedRectangle(cornerRadius: 13))
                    Button { catalog.add(input); input = "" } label: {
                        Label("Добавить источник", systemImage: "plus").font(.system(size: 12.6, weight: .bold))
                            .frame(maxWidth: .infinity).padding(14).foregroundStyle(.white).background(signetGradient).clipShape(RoundedRectangle(cornerRadius: 14))
                    }.buttonStyle(SignetPressStyle())
                    Button { Task { await catalog.loadAll() } } label: {
                        Label(catalog.isLoading ? "Загрузка…" : "Обновить каталоги", systemImage: "arrow.clockwise")
                            .font(.system(size: 11.7, weight: .semibold)).foregroundStyle(SignetStyle.text).frame(maxWidth: .infinity).padding(13).background(SignetStyle.surface2).clipShape(RoundedRectangle(cornerRadius: 14))
                    }.disabled(catalog.isLoading).buttonStyle(SignetPressStyle())
                }.padding(15).background(SignetStyle.surface).clipShape(RoundedRectangle(cornerRadius: 18))
                Text(catalog.message).font(.system(size: 11)).foregroundStyle(SignetStyle.muted)
                ForEach(catalog.sources, id: \.self) { source in
                    HStack { Image(systemName: "shippingbox").foregroundStyle(SignetStyle.purple); Text(source).font(.system(size: 11)).foregroundStyle(SignetStyle.text).lineLimit(2); Spacer(); Button { catalog.sources = catalog.sources.filter { $0 != source } } label: { Image(systemName: "trash").foregroundStyle(SignetStyle.pink) } }
                        .padding(13).background(SignetStyle.surface).clipShape(RoundedRectangle(cornerRadius: 13))
                }
                if !catalog.apps.isEmpty {
                    sectionLabel("ПРИЛОЖЕНИЯ")
                    ForEach(catalog.apps) { app in
                        VStack(alignment: .leading, spacing: 9) {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) { Text(app.name).font(.system(size: 12.6, weight: .semibold)).foregroundStyle(SignetStyle.text); Text("Версия \(app.version)").font(.system(size: 11)).foregroundStyle(SignetStyle.muted) }
                                Spacer()
                                Button("Скачать") { Task { await catalog.download(app) } }.font(.system(size: 11, weight: .bold)).foregroundStyle(.white).padding(.horizontal, 13).padding(.vertical, 9).background(SignetStyle.purple).clipShape(Capsule())
                            }
                            if !app.description.isEmpty { Text(app.description).font(.system(size: 11)).foregroundStyle(SignetStyle.muted).lineLimit(3) }
                        }.padding(14).background(SignetStyle.surface).clipShape(RoundedRectangle(cornerRadius: 15))
                    }
                }
                if !catalog.downloaded.isEmpty {
                    sectionLabel("СКАЧАНО")
                    ForEach(catalog.downloaded, id: \.self) { name in Label(name, systemImage: "checkmark.circle.fill").font(.system(size: 11)).foregroundStyle(SignetStyle.green) }
                }
            }.padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
        }.onAppear { catalog.refreshDownloads() }
    }
}

struct Library: View {
    @State private var files: [URL] = []
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                pageTitle("Библиотека", subtitle: "Все IPA, которые ты добавил в Signet.")
                if files.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "square.stack.3d.up").font(.system(size: 27)).foregroundStyle(SignetStyle.muted)
                        Text("Библиотека пока пуста").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(SignetStyle.text)
                        Text("Импортированные IPA появятся здесь.").font(.system(size: 10.8)).foregroundStyle(SignetStyle.muted)
                    }.frame(maxWidth: .infinity).padding(.vertical, 45).background(SignetStyle.surface).clipShape(RoundedRectangle(cornerRadius: 18))
                } else {
                    ForEach(files, id: \.lastPathComponent) { file in
                        HStack(spacing: 12) {
                            Image(systemName: "app.dashed").font(.system(size: 19.8)).foregroundStyle(SignetStyle.purple).frame(width: 44, height: 44).background(SignetStyle.purple.opacity(0.13)).clipShape(RoundedRectangle(cornerRadius: 12))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(file.lastPathComponent).font(.system(size: 10.8, weight: .semibold)).foregroundStyle(SignetStyle.text).lineLimit(2)
                                Text(fileSize(file)).font(.system(size: 10)).foregroundStyle(SignetStyle.muted)
                            }
                            Spacer()
                        }.padding(12).background(SignetStyle.surface).clipShape(RoundedRectangle(cornerRadius: 15))
                    }
                }
            }.padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
        }.onAppear(perform: refresh)
    }
    private func refresh() {
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        files = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []).filter { $0.pathExtension.lowercased() == "ipa" }.sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
    }
}

private func sectionLabel(_ value: String) -> some View {
    Text(value).font(.system(size: 10, weight: .semibold)).tracking(1.1).foregroundStyle(SignetStyle.muted)
}
private func pageTitle(_ title: String, subtitle: String) -> some View {
    VStack(alignment: .leading, spacing: 6) {
        Text(title).font(.system(size: 28.8, weight: .bold)).foregroundStyle(SignetStyle.text)
        Text(subtitle).font(.system(size: 11.7)).foregroundStyle(SignetStyle.muted)
    }
}
private func actionRow(_ title: String, _ subtitle: String, _ icon: String, color: Color, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 15.3, weight: .semibold)).foregroundStyle(color).frame(width: 34, height: 34).background(color.opacity(0.13)).clipShape(RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 3) { Text(title).font(.system(size: 11.7, weight: .semibold)).foregroundStyle(SignetStyle.text); Text(subtitle).font(.system(size: 10)).foregroundStyle(SignetStyle.muted) }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(SignetStyle.muted)
        }
    }.buttonStyle(SignetPressStyle())
}
private func fileSize(_ url: URL) -> String {
    let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
    return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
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
