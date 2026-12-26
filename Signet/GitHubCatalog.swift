import Foundation
import SwiftUI

struct CatalogApp: Identifiable, Hashable {
    let id: String
    let name: String
    let version: String
    let downloadURL: URL
    let description: String
}

@MainActor
final class GitHubCatalog: ObservableObject {
    @Published var apps: [CatalogApp] = []
    @Published var isLoading = false
    @Published var message = "Добавь GitHub-репозиторий с apps.json или AltStore source."
    @Published var downloaded: [String] = []

    private let defaultsKey = "signet.sources.v2"
    var sources: [String] {
        get { UserDefaults.standard.stringArray(forKey: defaultsKey) ?? [] }
        set { UserDefaults.standard.set(newValue, forKey: defaultsKey) }
    }

    func add(_ raw: String) {
        guard let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = url.host, host == "github.com" || host == "raw.githubusercontent.com" else {
            message = "Введи ссылку на github.com/owner/repo или raw JSON."
            return
        }
        if !sources.contains(url.absoluteString) {
            objectWillChange.send()
            sources.append(url.absoluteString)
        }
        message = "Источник сохранён. Нажми «Обновить каталоги»."
    }

    func remove(_ source: String) {
        objectWillChange.send()
        sources = sources.filter { $0 != source }
    }

    func loadAll() async {
        isLoading = true
        defer { isLoading = false }
        apps = []
        var failures: [String] = []
        for source in sources {
            do {
                let manifest = try await loadManifest(source)
                let parsed = try parse(manifest)
                apps.append(contentsOf: parsed)
            } catch {
                failures.append(error.localizedDescription)
            }
        }
        message = apps.isEmpty
            ? (failures.first ?? "Каталог пуст. Поддерживаются apps.json, altstore.json и repo.json.")
            : "Найдено приложений: \(apps.count)"
    }

    private func loadManifest(_ source: String) async throws -> Data {
        guard let url = URL(string: source) else { throw CatalogError.badURL }
        let candidates: [URL]
        if url.host == "raw.githubusercontent.com" || url.pathExtension.lowercased() == "json" {
            candidates = [url]
        } else {
            let parts = url.pathComponents.filter { $0 != "/" }
            guard parts.count >= 2 else { throw CatalogError.badRepository }
            let owner = parts[0], repo = parts[1]
            let branch = parts.count >= 4 && parts[2] == "tree" ? parts[3] : "main"
            let root = "https://raw.githubusercontent.com/\(owner)/\(repo)/\(branch)/"
            candidates = ["apps.json", "altstore.json", "repo.json", "source.json"].compactMap { URL(string: root + $0) }
        }
        for candidate in candidates {
            var request = URLRequest(url: candidate)
            request.timeoutInterval = 20
            let (data, response) = try await URLSession.shared.data(for: request)
            if (response as? HTTPURLResponse)?.statusCode == 200,
               (try? JSONSerialization.jsonObject(with: data)) != nil { return data }
        }
        throw CatalogError.manifestNotFound
    }

    private func parse(_ data: Data) throws -> [CatalogApp] {
        let root = try JSONSerialization.jsonObject(with: data)
        let entries = (root as? [String: Any])?["apps"] as? [[String: Any]]
            ?? (root as? [[String: Any]])
            ?? []
        return entries.compactMap { item in
            guard let name = item["name"] as? String,
                  let link = (item["downloadURL"] as? String) ?? (item["download_url"] as? String) ?? (item["url"] as? String),
                  let url = URL(string: link), url.scheme == "https" else { return nil }
            return CatalogApp(
                id: (item["bundleIdentifier"] as? String) ?? (item["bundle_id"] as? String) ?? link,
                name: name,
                version: (item["version"] as? String) ?? "—",
                downloadURL: url,
                description: (item["localizedDescription"] as? String) ?? (item["description"] as? String) ?? ""
            )
        }
    }

    func download(_ app: CatalogApp) async {
        do {
            var request = URLRequest(url: app.downloadURL)
            request.timeoutInterval = 120
            let (temporary, response) = try await URLSession.shared.download(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw CatalogError.downloadFailed }
            let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let safe = app.name.replacingOccurrences(of: "/", with: "-")
            let destination = folder.appendingPathComponent(safe + ".ipa")
            if FileManager.default.fileExists(atPath: destination.path) { try FileManager.default.removeItem(at: destination) }
            try FileManager.default.moveItem(at: temporary, to: destination)
            downloaded = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))?
                .filter { $0.pathExtension.lowercased() == "ipa" }.map { $0.lastPathComponent }.sorted() ?? []
            message = "Скачано: \(safe).ipa"
        } catch { message = "Ошибка загрузки: \(error.localizedDescription)" }
    }

    func refreshDownloads() {
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        downloaded = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))?
            .filter { $0.pathExtension.lowercased() == "ipa" }.map { $0.lastPathComponent }.sorted() ?? []
    }
}

enum CatalogError: LocalizedError {
    case badURL, badRepository, manifestNotFound, downloadFailed
    var errorDescription: String? {
        switch self {
        case .badURL: return "Некорректная ссылка."
        case .badRepository: return "Ссылка должна содержать владельца и репозиторий."
        case .manifestNotFound: return "Не найден JSON-каталог apps.json / altstore.json / repo.json / source.json."
        case .downloadFailed: return "Сервер не отдал IPA (HTTP не 200)."
        }
    }
}
