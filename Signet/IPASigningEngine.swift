import Foundation
import ZSign
import ZIPFoundation

enum IPASigningError: LocalizedError {
    case invalidIPA, missingApp, signingFailed(Int32), outputMissing
    var errorDescription: String? {
        switch self {
        case .invalidIPA: return "Выбранный файл не является корректным IPA."
        case .missingApp: return "В архиве не найден Payload/*.app."
        case .signingFailed(let code): return "ZSign завершился с кодом \(code). Проверь сертификат, пароль и профиль."
        case .outputMissing: return "ZSign не создал исполняемый файл результата."
        }
    }
}

enum IPASigningEngine {
    static func sign(ipa: URL, p12: URL, password: String, profile: URL,
                     output: URL) throws {
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent("Signet-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: work) }

        let archiveURL = work.appendingPathComponent("input.zip")
        try fm.copyItem(at: ipa, to: archiveURL)
        guard let archive = Archive(url: archiveURL, accessMode: .read) else {
            throw IPASigningError.invalidIPA
        }
        let payload = work.appendingPathComponent("Payload", isDirectory: true)
        try fm.createDirectory(at: payload, withIntermediateDirectories: true)
        for entry in archive {
            let destination = work.appendingPathComponent(entry.path)
            try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            _ = try archive.extract(entry, to: destination)
        }
        let apps = (try? fm.contentsOfDirectory(at: payload, includingPropertiesForKeys: nil))?
            .filter { $0.pathExtension == "app" } ?? []
        guard !apps.isEmpty else { throw IPASigningError.missingApp }

        let result = apps[0].path.withCString { appPath in
            p12.path.withCString { p12Path in
                profile.path.withCString { profilePath in
                    password.withCString { pass in
                        zsign(appPath, p12Path, p12Path, profilePath, pass, nil, nil)
                    }
                }
            }
        }
        guard result == 0 else { throw IPASigningError.signingFailed(Int32(result)) }

        if fm.fileExists(atPath: output.path) { try fm.removeItem(at: output) }
        guard let signedArchive = Archive(url: output, accessMode: .create) else {
            throw IPASigningError.outputMissing
        }
        guard let enumerator = fm.enumerator(at: work, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else {
            throw IPASigningError.outputMissing
        }
        for file in enumerator {
            guard let url = file as? URL else { continue }
            let relative = url.path.replacingOccurrences(of: work.path + "/", with: "")
            guard relative == "Payload" || relative.hasPrefix("Payload/") else { continue }
            let values = try url.resourceValues(forKeys: [.isDirectoryKey])
            if values.isDirectory == true { continue }
            try signedArchive.addEntry(with: relative, fileURL: url, compressionMethod: .deflate)
        }
    }
}
