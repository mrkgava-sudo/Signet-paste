import Foundation

enum SignetStorage {
    static let root: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("SignetFolder", isDirectory: true)

    static let signetApps = "Signet Apps"
    static let unsignedApps = "Unsigned Apps"
    static let signedApps = "Signed Apps"
    static let certificates = "Certificates"
    static let profiles = "Profiles"
    static let tweaks = "Tweaks"
    static let archives = "Archives"
    static let ipaWorkspace = "IPA"
    static let appleAuth = "AppleAuth"

    static func folder(_ name: String) -> URL {
        root.appendingPathComponent(name, isDirectory: true)
    }

    static func ensureStructure() throws {
        for name in [signetApps, unsignedApps, signedApps, certificates, profiles, tweaks, archives, ipaWorkspace, appleAuth] {
            try FileManager.default.createDirectory(at: folder(name), withIntermediateDirectories: true)
        }
    }

    static func contents(of folderName: String) -> [URL] {
        let folder = folder(folderName)
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
        return files.sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
    }

    static func storedFile(named name: String, in folderName: String) -> URL {
        let modern = folder(folderName).appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: modern.path) { return modern }
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(name)
    }
}
