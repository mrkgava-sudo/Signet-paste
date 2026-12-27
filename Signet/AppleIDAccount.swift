import SwiftUI
import AppleAuth

struct AppleTeam: Identifiable, Hashable {
    let id: String
    let name: String
}

/// On-device Apple ID sign-in powered by the AppleAuth SDK (GrandSlam + 2FA).
@MainActor
final class AppleIDManager: ObservableObject {
    @Published var isSignedIn = false
    @Published var email = UserDefaults.standard.string(forKey: "signet.appleEmail") ?? ""
    @Published var password = ""
    @Published var code = ""
    @Published var waitingForCode = false
    @Published var busy = false
    @Published var status = "Войди в Apple ID — аккаунт хранится только на устройстве."
    @Published var error = false
    @Published var accountID = ""
    @Published var teams: [AppleTeam] = []
    @Published var selectedTeamID = UserDefaults.standard.string(forKey: "signet.appleTeam") ?? ""

    private var device: Device?
    private var accountSession: AccountSession?
    private var developerSession: DeveloperSession?
    private var codeContinuation: CheckedContinuation<String, Error>?

    private var stateDirectory: URL {
        SignetStorage.folder(SignetStorage.appleAuth)
    }

    func load() async {
        try? SignetStorage.ensureStructure()
        guard FileManager.default.fileExists(atPath: stateDirectory.appendingPathComponent("identity.json").path) else { return }
        do {
            let saved = try Device.open(directory: stateDirectory)
            device = saved
            if let account = try await saved.loadSession() {
                accountSession = account
                accountID = account.accountID
                developerSession = try? await saved.developerSession(account: account)
                isSignedIn = true
                status = "Вход выполнен: \(account.accountID)"
                error = false
            }
        } catch {
            status = "Не удалось восстановить сессию: \(error.localizedDescription)"
            self.error = true
        }
    }

    func signIn() async {
        let loginEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !loginEmail.isEmpty, !password.isEmpty else {
            status = "Введи Apple ID и пароль."
            error = true
            return
        }
        busy = true
        error = false
        status = "Вход в Apple ID (локальный Anisette)…"
        let passwordValue = password
        do {
            resetDeviceState()
            try await performSignIn(email: loginEmail, password: passwordValue)
        } catch {
            // Apple can reject a stale/corrupt local anisette identity
            // (-80045/-80046). Reset it and retry once with a fresh one.
            status = "Apple отклонил запрос, сбрасываю локальный Anisette и пробую снова…"
            resetDeviceState()
            do {
                try await performSignIn(email: loginEmail, password: passwordValue)
            } catch {
                waitingForCode = false
                status = "Ошибка входа: \(error.localizedDescription)"
                self.error = true
            }
        }
        busy = false
    }

    private func performSignIn(email loginEmail: String, password passwordValue: String) async throws {
        try SignetStorage.ensureStructure()
        if FileManager.default.fileExists(atPath: stateDirectory.appendingPathComponent("identity.json").path) == false {
            try? FileManager.default.createDirectory(at: stateDirectory, withIntermediateDirectories: true)
        }
        let dev = try Device(directory: stateDirectory, platform: .mac)
        device = dev
        let verification = Verification(method: .automatic) { [weak self] in
            guard let self else { return "" }
            return try await self.awaitCode()
        }
        let account = try await dev.login(email: loginEmail, password: passwordValue, verification: verification)
        let session = try await dev.developerSession(account: account)
        accountSession = account
        developerSession = session
        accountID = account.accountID
        isSignedIn = true
        password = ""
        waitingForCode = false
        UserDefaults.standard.set(loginEmail, forKey: "signet.appleEmail")
        status = "Вход выполнен: \(account.accountID)"
        error = false
    }

    func resetAnisette() {
        resetDeviceState()
        status = "Локальный Anisette сброшен. Войди в Apple ID заново."
        error = false
    }

    private func resetDeviceState() {
        if let continuation = codeContinuation {
            codeContinuation = nil
            continuation.resume(throwing: NSError(domain: "AppleID", code: 1, userInfo: [NSLocalizedDescriptionKey: "Сброс Anisette"]))
        }
        if let device { Task { try? await device.close() } }
        device = nil
        accountSession = nil
        developerSession = nil
        isSignedIn = false
        accountID = ""
        teams = []
        waitingForCode = false
        try? FileManager.default.removeItem(at: stateDirectory)
    }

    private func awaitCode() async throws -> String {
        waitingForCode = true
        code = ""
        status = "Введи код двухфакторной аутентификации из доверенного устройства или SMS."
        error = false
        return try await withCheckedThrowingContinuation { continuation in
            codeContinuation = continuation
        }
    }

    func submitCode() {
        let value = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, let continuation = codeContinuation else { return }
        codeContinuation = nil
        waitingForCode = false
        status = "Проверка кода…"
        continuation.resume(returning: value)
    }

    func cancelCode() {
        guard let continuation = codeContinuation else { return }
        codeContinuation = nil
        waitingForCode = false
        continuation.resume(throwing: NSError(domain: "AppleID", code: 1, userInfo: [NSLocalizedDescriptionKey: "Ввод кода отменён"]))
    }

    func fetchTeams() async {
        guard let device, let account = accountSession, let session = developerSession else { return }
        busy = true
        error = false
        status = "Загружаю команды разработчика…"
        do {
            _ = account
            let headers = try await device.developerHeaders(session: session)
            guard let url = URL(string: "https://developerservices2.apple.com/services/v1/QH65b2/listTeams.action?clientId=XABBG44499") else {
                throw NSError(domain: "AppleID", code: 2, userInfo: [NSLocalizedDescriptionKey: "Некорректный адрес Apple Developer Services."])
            }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.httpBody = Data()
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            for (name, value) in headers {
                request.setValue(value, forHTTPHeaderField: name)
            }
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw NSError(domain: "AppleID", code: 3, userInfo: [NSLocalizedDescriptionKey: "Apple Developer Services вернул ошибку."])
            }
            let parsed = try Self.parseTeams(from: data)
            teams = parsed
            if parsed.isEmpty {
                status = "Команды не найдены в ответе Apple."
            } else {
                if selectedTeamID.isEmpty, let first = parsed.first {
                    selectedTeamID = first.id
                    persistTeam()
                }
                status = "Команд разработчика: \(parsed.count)."
            }
            error = false
        } catch {
            status = "Не удалось получить команды: \(error.localizedDescription)"
            self.error = true
        }
        busy = false
    }

    private static func parseTeams(from data: Data) throws -> [AppleTeam] {
        func decode(_ raw: [[String: Any]]) -> [AppleTeam] {
            raw.compactMap { item in
                guard let id = (item["teamId"] as? String) ?? (item["teamId"] as? NSNumber)?.stringValue,
                      let name = item["name"] as? String else { return nil }
                return AppleTeam(id: id, name: name)
            }
        }
        if let plist = (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? [String: Any],
           let raw = plist["teams"] as? [[String: Any]] {
            return decode(raw)
        }
        if let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
           let raw = json["teams"] as? [[String: Any]] {
            return decode(raw)
        }
        return []
    }

    func selectTeam(_ team: AppleTeam) {
        selectedTeamID = team.id
        persistTeam()
    }

    private func persistTeam() {
        UserDefaults.standard.set(selectedTeamID, forKey: "signet.appleTeam")
    }

    func signOut() {
        if let continuation = codeContinuation {
            codeContinuation = nil
            continuation.resume(throwing: NSError(domain: "AppleID", code: 1, userInfo: [NSLocalizedDescriptionKey: "Выход из аккаунта"]))
        }
        if let device { Task { try? await device.close() } }
        device = nil
        accountSession = nil
        developerSession = nil
        isSignedIn = false
        accountID = ""
        teams = []
        password = ""
        code = ""
        waitingForCode = false
        try? FileManager.default.removeItem(at: stateDirectory)
        status = "Выход из Apple ID выполнен."
        error = false
    }
}

struct AppleIDScreen: View {
    @StateObject private var manager = AppleIDManager()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                SignetHeroBanner(icon: "person.crop.circle.fill", title: "Apple ID", subtitle: "Вход в аккаунт разработчика как в SideStore и Sideloadly")
            }

            if manager.isSignedIn {
                Section {
                    HStack(spacing: 12) {
                        SignetRowIcon(name: "checkmark.seal.fill", tint: SignetStyle.green)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Выполнен вход").font(.subheadline.weight(.semibold)).foregroundStyle(SignetStyle.text)
                            Text(manager.accountID).font(.system(.caption, design: .monospaced)).foregroundStyle(SignetStyle.muted).lineLimit(1)
                        }
                    }
                    if !manager.email.isEmpty {
                        LabeledContent("Apple ID", value: manager.email)
                    }
                    Button {
                        Task { await manager.fetchTeams() }
                    } label: {
                        Label(manager.busy ? "Загрузка…" : "Загрузить команды разработчика", systemImage: "person.2.fill")
                    }
                    .disabled(manager.busy)
                } header: {
                    Text("Аккаунт")
                }

                if !manager.teams.isEmpty {
                    Section {
                        ForEach(manager.teams) { team in
                            Button {
                                manager.selectTeam(team)
                            } label: {
                                HStack(spacing: 12) {
                                    SignetRowIcon(name: "person.3.fill", tint: SignetStyle.purple)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(team.name).font(.subheadline.weight(.semibold)).foregroundStyle(SignetStyle.text)
                                        Text(team.id).font(.system(.caption, design: .monospaced)).foregroundStyle(SignetStyle.muted)
                                    }
                                    Spacer(minLength: 8)
                                    if manager.selectedTeamID == team.id {
                                        Image(systemName: "checkmark.circle.fill").foregroundStyle(SignetStyle.green)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        Text("Команды разработчика")
                    } footer: {
                        Text("Выбранная команда сохраняется для дальнейшей работы с сертификатами.")
                    }
                }

                Section {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "wifi.slash")
                            .foregroundStyle(SignetStyle.muted)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Anisette: локальный").font(.footnote.weight(.semibold)).foregroundStyle(SignetStyle.text)
                            Text("Данные генерируются на устройстве (AppleAuth ADI), внешние серверы не используются. Если Apple отклоняет вход (-80045/-80046), сбрось локальный Anisette и попробуй снова.")
                                .font(.caption).foregroundStyle(SignetStyle.muted)
                        }
                    }
                    Button(role: .destructive) {
                        manager.resetAnisette()
                    } label: {
                        Label("Сбросить локальный Anisette", systemImage: "arrow.counterclockwise")
                    }
                } header: {
                    Text("Anisette")
                }

                Section {
                    Button(role: .destructive) {
                        manager.signOut()
                    } label: {
                        Label("Выйти из Apple ID", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                }
            } else {
                Section {
                    TextField("Apple ID (email)", text: $manager.email)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.emailAddress)
                    SecureField("Пароль", text: $manager.password)
                    Button {
                        Task { await manager.signIn() }
                    } label: {
                        Label(manager.busy ? "Вход…" : "Войти в Apple ID", systemImage: "person.crop.circle.badge.checkmark")
                    }
                    .disabled(manager.busy || manager.email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || manager.password.isEmpty)
                } header: {
                    Text("Вход")
                } footer: {
                    Text("Пароль проверяется напрямую Apple (GrandSlam) и не сохраняется в приложении.")
                }

                if manager.waitingForCode {
                    Section {
                        TextField("Код из 6 цифр", text: $manager.code)
                            .keyboardType(.numberPad)
                        Button {
                            manager.submitCode()
                        } label: {
                            Label("Подтвердить код", systemImage: "checkmark.circle.fill")
                        }
                        .disabled(manager.code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        Button(role: .cancel) {
                            manager.cancelCode()
                        } label: {
                            Label("Отмена", systemImage: "xmark.circle")
                        }
                    } header: {
                        Text("Двухфакторная аутентификация")
                    } footer: {
                        Text("Код придёт на доверенные устройства Apple или по SMS.")
                    }
                }

                Section {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "wifi.slash")
                            .foregroundStyle(SignetStyle.muted)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Anisette: локальный").font(.footnote.weight(.semibold)).foregroundStyle(SignetStyle.text)
                            Text("Данные генерируются на устройстве (AppleAuth ADI), внешние серверы не используются. Если Apple отклоняет вход (-80045/-80046), сбрось локальный Anisette и попробуй снова.")
                                .font(.caption).foregroundStyle(SignetStyle.muted)
                        }
                    }
                    Button(role: .destructive) {
                        manager.resetAnisette()
                    } label: {
                        Label("Сбросить локальный Anisette", systemImage: "arrow.counterclockwise")
                    }
                } header: {
                    Text("Anisette")
                }
            }

            Section {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: manager.error ? "exclamationmark.triangle.fill" : "info.circle.fill")
                        .foregroundStyle(manager.error ? SignetStyle.red : SignetStyle.muted)
                    Text(manager.status).font(.footnote).foregroundStyle(manager.error ? SignetStyle.red : SignetStyle.muted)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(SignetStyle.background)
        .tint(SignetStyle.purple)
        .navigationTitle("Apple ID")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Готово") { dismiss() }
            }
        }
        .task { await manager.load() }
    }
}
