import Foundation
import RorkSign
import ZIPFoundation

enum KSignSigningError: LocalizedError {
    case missingApp
    case invalidBundle(String)
    case archive(String)

    var errorDescription: String? {
        switch self {
        case .missingApp: return "В архиве не найден Payload/*.app."
        case .invalidBundle(let message): return message
        case .archive(let message): return message
        }
    }
}

/// Extracted IPA workspace. Mirrors the KSign/ZSign flow: unpack once, edit
/// and sign in place, then repack once.
struct KSignIPA {
    let workspace: URL
    let root: URL

    func appBundles() throws -> [URL] {
        let payload = root.appendingPathComponent("Payload", isDirectory: true)
        let entries = (try? FileManager.default.contentsOfDirectory(at: payload, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
        return entries.filter { $0.pathExtension.lowercased() == "app" }
    }

    func primaryApp() throws -> URL {
        guard let app = try appBundles().first else { throw KSignSigningError.missingApp }
        return app
    }

    /// Reads the root app Info.plist of an IPA without unpacking the whole file.
    static func inspect(_ source: URL) -> (identifier: String, name: String, version: String)? {
        guard let archive = Archive(url: source, accessMode: .read) else { return nil }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("SignetInspect-\(UUID().uuidString).plist")
        defer { try? FileManager.default.removeItem(at: temp) }
        for entry in archive {
            let parts = entry.path.split(separator: "/")
            guard parts.count == 3, parts[0] == "Payload", parts[1].lowercased().hasSuffix(".app"), parts[2] == "Info.plist" else { continue }
            guard (try? archive.extract(entry, to: temp)) != nil,
                  let data = try? Data(contentsOf: temp),
                  let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else { return nil }
            let identifier = (plist["CFBundleIdentifier"] as? String) ?? ""
            let name = (plist["CFBundleDisplayName"] as? String) ?? (plist["CFBundleName"] as? String) ?? ""
            let version = (plist["CFBundleShortVersionString"] as? String) ?? (plist["CFBundleVersion"] as? String) ?? ""
            return (identifier, name, version)
        }
        return nil
    }

    static func prepare(
        _ source: URL,
        options: IPAEditOptions,
        progress: (Double, String) -> Void = { _, _ in }
    ) throws -> KSignIPA {
        let fm = FileManager.default
        let workspace = fm.temporaryDirectory.appendingPathComponent("SignetIPA-\(UUID().uuidString)", isDirectory: true)
        let root = workspace.appendingPathComponent("ArchiveRoot", isDirectory: true)
        do {
            try fm.createDirectory(at: root, withIntermediateDirectories: true)
            guard let input = Archive(url: source, accessMode: .read) else {
                throw KSignSigningError.archive("Не удалось открыть исходный IPA как ZIP-архив.")
            }

            let entries = Array(input)
            var directoryPaths = Set<String>()
            var validated: [(index: Int, path: String, components: [String])] = []
            for (index, entry) in entries.enumerated() {
                let rawPath = entry.path
                let components = rawPath.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
                guard !rawPath.hasPrefix("/"),
                      !rawPath.contains("\\"),
                      !rawPath.contains("\0"),
                      !components.isEmpty,
                      components.allSatisfy({ $0 != "." && $0 != ".." }) else {
                    throw KSignSigningError.archive("В IPA найден небезопасный путь: \(rawPath)")
                }
                let path = components.joined(separator: "/")
                validated.append((index, path, components))
                if entry.type == .directory { directoryPaths.insert(path) }
                if components.count > 1 {
                    for length in 1..<components.count {
                        directoryPaths.insert(components.prefix(length).joined(separator: "/"))
                    }
                }
            }

            for path in directoryPaths.sorted(by: { $0.split(separator: "/").count < $1.split(separator: "/").count }) {
                let destination = path.split(separator: "/").reduce(root) { $0.appendingPathComponent(String($1), isDirectory: true) }
                try fm.createDirectory(at: destination, withIntermediateDirectories: true)
            }

            progress(0.02, "Распаковка IPA…")
            var extracted = Set<String>()
            let filesToExtract = validated.filter { entries[$0.index].type != .directory }
            let totalFiles = max(filesToExtract.count, 1)
            for (position, item) in filesToExtract.enumerated() {
                guard !directoryPaths.contains(item.path) else { continue }
                let destination = item.components.reduce(root) { $0.appendingPathComponent($1) }
                try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
                _ = try input.extract(entries[item.index], to: destination)
                extracted.insert(item.path)
                if position % 16 == 0 || position == filesToExtract.count - 1 {
                    progress(0.02 + 0.9 * Double(position + 1) / Double(totalFiles), "Распаковка IPA…")
                }
            }

            progress(0.94, "Проверяю структуру IPA…")
            let ipa = KSignIPA(workspace: workspace, root: root)
            let app = try ipa.primaryApp()
            try removeStaleSignatures(in: app)
            try applyEdits(to: app, options: options)
            progress(1.0, "IPA распакован")
            return ipa
        } catch {
            try? fm.removeItem(at: workspace)
            throw error
        }
    }

    /// Removes signatures and profiles left over from the original IPA so
    /// they cannot be sealed as plain resources by the new signing pass.
    private static func removeStaleSignatures(in bundleRoot: URL) throws {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: bundleRoot, includingPropertiesForKeys: [.isDirectoryKey], options: []) else { return }
        var stale: [URL] = []
        for case let url as URL in enumerator {
            let name = url.lastPathComponent
            if name == "_CodeSignature" {
                stale.append(url)
                enumerator.skipDescendants()
            } else if name == "embedded.mobileprovision" || name == "SignedByEsign" || name == "com.apple.WatchPlaceholder" {
                stale.append(url)
            }
        }
        for url in stale {
            if fm.fileExists(atPath: url.path) { try? fm.removeItem(at: url) }
        }
    }

    static func pack(_ ipa: KSignIPA, to output: URL, progress: (Double, String) -> Void = { _, _ in }) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: output.path) { try fm.removeItem(at: output) }
        guard let archive = Archive(url: output, accessMode: .create) else {
            throw KSignSigningError.archive("Не удалось создать выходной IPA.")
        }
        guard let enumerator = fm.enumerator(at: ipa.root, includingPropertiesForKeys: [.isDirectoryKey], options: []) else {
            throw KSignSigningError.archive("Не удалось прочитать распакованный IPA.")
        }
        let basePath = ipa.root.path + "/"
        var files: [URL] = []
        for case let fileURL as URL in enumerator {
            let values = try fileURL.resourceValues(forKeys: [.isDirectoryKey])
            if values.isDirectory == true { continue }
            let path = fileURL.path
            guard path.hasPrefix(basePath) else { continue }
            let relative = String(path.dropFirst(basePath.count))
            guard relative.hasPrefix("Payload/"), !relative.isEmpty else { continue }
            files.append(fileURL)
        }
        let total = max(files.count, 1)
        for (position, fileURL) in files.enumerated() {
            let relative = String(fileURL.path.dropFirst(basePath.count))
            try archive.addEntry(with: relative, fileURL: fileURL, compressionMethod: .deflate)
            if position % 8 == 0 || position == files.count - 1 {
                progress(Double(position + 1) / Double(total), "Сборка IPA…")
            }
        }
    }

    private static func applyEdits(to app: URL, options: IPAEditOptions) throws {
        let fm = FileManager.default
        if options.removeAppPlugins {
            let plugins = app.appendingPathComponent("PlugIns", isDirectory: true)
            if fm.fileExists(atPath: plugins.path) { try fm.removeItem(at: plugins) }
        }
        if options.removeWatchPlugins {
            let watch = app.appendingPathComponent("Watch", isDirectory: true)
            if fm.fileExists(atPath: watch.path) { try fm.removeItem(at: watch) }
            let placeholder = app.appendingPathComponent("com.apple.WatchPlaceholder", isDirectory: true)
            if fm.fileExists(atPath: placeholder.path) { try fm.removeItem(at: placeholder) }
        }
        let plistURL = app.appendingPathComponent("Info.plist")
        guard let data = try? Data(contentsOf: plistURL),
              var plist = (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? [String: Any] else { return }
        if options.lowerMinimumIOS { plist["MinimumOSVersion"] = "10.0" }
        if options.removeSupportedDevices { plist.removeValue(forKey: "UISupportedDevices") }
        if options.removeURLSchemes { plist.removeValue(forKey: "CFBundleURLTypes") }
        if options.enableFileAccess {
            plist["UIFileSharingEnabled"] = true
            plist["LSSupportsOpeningDocumentsInPlace"] = true
        }
        let output = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try output.write(to: plistURL, options: .atomic)
    }
}

/// KSign-style inside-out signing on top of the RorkSign engine.
enum KSignSigner {
    static func signAll(
        in ipa: KSignIPA,
        bundleIdentifier: String,
        p12Data: Data,
        password: String,
        profileData: Data,
        profile: ProvisioningProfile,
        tweakURLs: [URL],
        weakTweaks: Bool
    ) throws {
        let rootApp = try ipa.primaryApp()
        let originalIdentifier = try readBundleIdentifier(at: rootApp)
        if originalIdentifier != bundleIdentifier {
            try rewriteIdentifiers(root: rootApp, oldRoot: originalIdentifier, newRoot: bundleIdentifier)
        }

        let injections = tweakURLs.map {
            BundleDylibInjection(sourceURL: $0, installName: "@executable_path/\($0.lastPathComponent)", weak: weakTweaks)
        }

        // Nested extensions and Watch apps get the same profile only when it
        // actually authorizes their (rebased) identifier; otherwise they are
        // signed as plain code instead of failing the whole pass.
        var nestedProfiles: [String: Data] = [:]
        for bundle in try nestedBundles(in: rootApp) {
            let ext = bundle.pathExtension.lowercased()
            guard ext == "app" || ext == "appex" else { continue }
            guard let identifier = try? readBundleIdentifier(at: bundle), profile.supportsBundleIdentifier(identifier) else { continue }
            nestedProfiles[identifier] = profileData
        }

        let options = BundleSigningOptions(
            defaultEntitlementsXML: "",
            rootProvisioningProfile: profileData,
            entitlementsByBundleIdentifier: [:],
            provisioningProfilesByBundleIdentifier: nestedProfiles,
            embedProvisioningProfiles: true,
            codeDirectoryHashingMode: .compatible,
            dylibInjections: injections
        )
        _ = try RorkSigner.signBundleWithCredential(
            at: rootApp,
            provisioningProfileData: profileData,
            credentialData: p12Data,
            password: password,
            options: options
        )
    }

    static func readBundleIdentifier(at bundle: URL) throws -> String {
        let data = try Data(contentsOf: bundle.appendingPathComponent("Info.plist"))
        guard let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let identifier = plist["CFBundleIdentifier"] as? String,
              !identifier.isEmpty else {
            throw KSignSigningError.invalidBundle("В Info.plist нет CFBundleIdentifier: \(bundle.lastPathComponent)")
        }
        return identifier
    }

    private static func nestedBundles(in rootApp: URL) throws -> [URL] {
        var result: [URL] = []
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: rootApp, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else {
            return result
        }
        let rootPath = rootApp.standardizedFileURL.path
        for case let url as URL in enumerator {
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey])
            guard values?.isDirectory == true else { continue }
            let name = url.lastPathComponent
            if name == "_CodeSignature" {
                enumerator.skipDescendants()
                continue
            }
            if url.standardizedFileURL.path == rootPath { continue }
            let ext = url.pathExtension.lowercased()
            if ["app", "appex", "framework", "bundle", "xpc"].contains(ext) {
                result.append(url)
                enumerator.skipDescendants()
            }
        }
        return result
    }

    private static func rewriteIdentifiers(root: URL, oldRoot: String, newRoot: String) throws {
        try rewriteInfoPlist(at: root) { dictionary in
            var updated = dictionary
            updated["CFBundleIdentifier"] = newRoot
            return updated
        }
        let nested = try nestedBundles(in: root)
        for bundle in nested where bundle.pathExtension.lowercased() == "app" || bundle.pathExtension.lowercased() == "appex" {
            try rewriteInfoPlist(at: bundle) { dictionary in
                var updated = dictionary
                if let identifier = updated["CFBundleIdentifier"] as? String {
                    if identifier == oldRoot {
                        updated["CFBundleIdentifier"] = newRoot
                    } else if identifier.hasPrefix(oldRoot + ".") {
                        updated["CFBundleIdentifier"] = newRoot + String(identifier.dropFirst(oldRoot.count))
                    }
                }
                if let companion = updated["WKCompanionAppBundleIdentifier"] as? String,
                   companion == oldRoot || companion.hasPrefix(oldRoot + ".") {
                    updated["WKCompanionAppBundleIdentifier"] = companion.replacingOccurrences(of: oldRoot, with: newRoot)
                }
                if var extensionDict = updated["NSExtension"] as? [String: Any] {
                    if var attributes = extensionDict["NSExtensionAttributes"] as? [String: Any],
                       let companion = attributes["WKAppBundleIdentifier"] as? String {
                        attributes["WKAppBundleIdentifier"] = companion.replacingOccurrences(of: oldRoot, with: newRoot)
                        extensionDict["NSExtensionAttributes"] = attributes
                        updated["NSExtension"] = extensionDict
                    }
                }
                return updated
            }
        }
    }

    private static func rewriteInfoPlist(at bundle: URL, transform: ([String: Any]) -> [String: Any]) throws {
        let plistURL = bundle.appendingPathComponent("Info.plist")
        let data = try Data(contentsOf: plistURL)
        guard let dictionary = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else { return }
        let updated = transform(dictionary)
        let output = try PropertyListSerialization.data(fromPropertyList: updated, format: .xml, options: 0)
        try output.write(to: plistURL, options: .atomic)
    }
}
