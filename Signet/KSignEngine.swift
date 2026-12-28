import Foundation
import RorkSign
import UIKit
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

    /// Returns PNG bytes of the app icon inside an IPA, when present.
    static func iconData(_ source: URL) -> Data? {
        guard let archive = Archive(url: source, accessMode: .read) else { return nil }
        var bestPath = ""
        var bestScore = -1
        for entry in archive {
            let parts = entry.path.split(separator: "/")
            guard parts.count == 3, parts[0] == "Payload", parts[1].lowercased().hasSuffix(".app") else { continue }
            let name = String(parts[2])
            let lower = name.lowercased()
            guard lower.hasSuffix(".png"), lower.contains("appicon") || lower.contains("icon") else { continue }
            var score = lower.contains("appicon") ? 100 : 10
            if lower.contains("@3x") { score += 30 } else if lower.contains("@2x") { score += 20 }
            if lower.contains("60x60") { score += 10 }
            if lower.contains("76x76") { score += 8 }
            if lower.contains("1024") { score += 5 }
            if score > bestScore {
                bestScore = score
                bestPath = entry.path
            }
        }
        guard !bestPath.isEmpty else { return nil }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("SignetIcon-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: temp) }
        for entry in archive where entry.path == bestPath {
            guard (try? archive.extract(entry, to: temp)) != nil else { return nil }
            return try? Data(contentsOf: temp)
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
        if let name = options.displayName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            plist["CFBundleDisplayName"] = name
            plist["CFBundleName"] = name
        }
        if let version = options.bundleVersion?.trimmingCharacters(in: .whitespacesAndNewlines), !version.isEmpty {
            plist["CFBundleShortVersionString"] = version
            plist["CFBundleVersion"] = version
        }
        if let iconData = options.customIconPNG, !iconData.isEmpty, let image = UIImage(data: iconData) {
            try applyCustomIcon(image, to: app, plist: &plist)
        }
        let output = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try output.write(to: plistURL, options: .atomic)
    }

    private static func applyCustomIcon(_ image: UIImage, to app: URL, plist: inout [String: Any]) throws {
        let fm = FileManager.default
        let assets: [(name: String, size: CGFloat)] = [
            ("SignetIcon60x60@2x.png", 120),
            ("SignetIcon60x60@3x.png", 180),
            ("SignetIcon76x76@2x~ipad.png", 152),
            ("SignetIcon40x40@3x.png", 120),
            ("SignetIcon29x29@3x.png", 87)
        ]
        for asset in assets {
            guard let data = scaledPNGData(image, size: asset.size) else { continue }
            try data.write(to: app.appendingPathComponent(asset.name), options: .atomic)
        }
        plist["CFBundleIcons"] = [
            "CFBundlePrimaryIcon": [
                "CFBundleIconFiles": ["SignetIcon60x60"]
            ]
        ]
        plist["CFBundleIcons~ipad"] = [
            "CFBundlePrimaryIcon": [
                "CFBundleIconFiles": ["SignetIcon76x76"]
            ]
        ]
        plist["CFBundleIconFiles"] = ["SignetIcon60x60"]
        plist.removeValue(forKey: "CFBundleIconName")
        _ = fm
    }

    private static func scaledPNGData(_ image: UIImage, size: CGFloat) -> Data? {
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: format)
        return renderer.pngData { _ in
            image.draw(in: CGRect(x: 0, y: 0, width: size, height: size))
        }
    }
}

/// KSign-style inside-out signing on top of the RorkSign primitives.
enum KSignSigner {
    static func signAll(
        in ipa: KSignIPA,
        bundleIdentifier: String,
        profileData: Data,
        profile: ProvisioningProfile,
        identity: SigningIdentity,
        tweakURLs: [URL],
        weakTweaks: Bool,
        rootEntitlementsXML: String? = nil
    ) throws {
        let rootApp = try ipa.primaryApp()
        let originalIdentifier = try readBundleIdentifier(at: rootApp)
        if originalIdentifier != bundleIdentifier {
            try rewriteIdentifiers(root: rootApp, oldRoot: originalIdentifier, newRoot: bundleIdentifier)
        }
        try injectTweaks(tweakURLs, weakTweaks: weakTweaks, into: rootApp)
        try ensureExtensionsMatchProfile(rootApp: rootApp, profile: profile)
        try signBundle(
            at: rootApp,
            isRoot: true,
            identity: identity,
            profile: profile,
            profileData: profileData,
            rootEntitlementsXML: rootEntitlementsXML
        )
    }

    /// Signet signs every nested app extension with the one profile picked in
    /// the UI. When that profile was issued for the app's own bundle id and
    /// the IPA carries extensions (SignetStore's SignetVPN, for example), the
    /// install would fail on the device, so say so up front.
    private static func ensureExtensionsMatchProfile(rootApp: URL, profile: ProvisioningProfile) throws {
        let pattern = profile.authorizedBundleIdentifier ?? "*"
        guard pattern != "*" else { return }
        for bundle in try nestedBundles(in: rootApp) where bundle.pathExtension.lowercased() == "appex" {
            let identifier = (try? readBundleIdentifier(at: bundle)) ?? bundle.deletingPathExtension().lastPathComponent
            let matches: Bool
            if let explicit = profile.explicitAuthorizedBundleIdentifier, !explicit.isEmpty {
                matches = explicit == identifier
            } else if pattern.hasSuffix("*") {
                matches = identifier.hasPrefix(String(pattern.dropLast()))
            } else {
                matches = identifier == pattern
            }
            if !matches {
                throw RorkSignError.invalidProvisioningProfile("В IPA есть расширение \(identifier), а профиль выдан для \(pattern). Расширению нужен свой профиль — подпиши эту сборку через SignetStore (вкладка «Подпись» или Side by Side) или другим подписчиком, который создаёт профили для расширений.")
            }
        }
    }

    private static func signBundle(
        at bundle: URL,
        isRoot: Bool,
        identity: SigningIdentity,
        profile: ProvisioningProfile,
        profileData: Data,
        rootEntitlementsXML: String?
    ) throws {
        let fm = FileManager.default
        let ext = bundle.pathExtension.lowercased()
        let provisioned = ext == "app" || ext == "appex"
        let identifier = (try? readBundleIdentifier(at: bundle)) ?? bundle.deletingPathExtension().lastPathComponent

        for nested in try nestedBundles(in: bundle) {
            try signBundle(
                at: nested,
                isRoot: false,
                identity: identity,
                profile: profile,
                profileData: profileData,
                rootEntitlementsXML: rootEntitlementsXML
            )
        }

        let mainExecutable = executableURL(for: bundle)
        try signLooseCode(in: bundle, excluding: mainExecutable, identity: identity)

        if provisioned {
            let profileURL = bundle.appendingPathComponent("embedded.mobileprovision")
            try profileData.write(to: profileURL, options: .atomic)
        }

        let sealedURL = try RorkSigner.sealBundleResources(at: bundle)
        let codeResources = (try? Data(contentsOf: sealedURL)) ?? Data()

        guard let executable = mainExecutable, fm.fileExists(atPath: executable.path) else { return }
        let infoPlistData = (try? Data(contentsOf: bundle.appendingPathComponent("Info.plist"))) ?? Data()
        let executableData = try Data(contentsOf: executable)
        let entitlements: String
        if provisioned {
            if isRoot, let custom = rootEntitlementsXML?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
                entitlements = custom
            } else {
                entitlements = entitlementsXML(from: profile, bundleIdentifier: identifier)
            }
        } else {
            entitlements = ""
        }
        let signed = try RorkSigner.signMachOWithIdentity(
            executableData,
            bundleIdentifier: identifier,
            identity: identity,
            entitlementsXML: entitlements,
            infoPlist: infoPlistData,
            resourceDirectory: codeResources,
            codeDirectoryHashingMode: .compatible
        )
        try writeSigned(signed, to: executable)
    }

    private static func signLooseCode(in bundle: URL, excluding mainExecutable: URL?, identity: SigningIdentity) throws {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: bundle, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else { return }
        for case let url as URL in enumerator {
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey])
            if values?.isDirectory == true {
                let name = url.lastPathComponent
                let ext = url.pathExtension.lowercased()
                if name == "_CodeSignature" || name == "SC_Info" || name.hasSuffix(".dSYM") || ["app", "appex", "framework", "bundle", "xctest", "xpc"].contains(ext) {
                    enumerator.skipDescendants()
                }
                continue
            }
            if let mainExecutable, url.standardizedFileURL == mainExecutable.standardizedFileURL { continue }
            guard isMachO(url), let data = try? Data(contentsOf: url) else { continue }
            let signed = try RorkSigner.signMachOWithIdentity(
                data,
                bundleIdentifier: sanitizedIdentifier(url.lastPathComponent),
                identity: identity,
                entitlementsXML: "",
                infoPlist: Data(),
                resourceDirectory: Data(),
                codeDirectoryHashingMode: .compatible
            )
            try writeSigned(signed, to: url)
        }
    }

    private static func injectTweaks(_ tweaks: [URL], weakTweaks: Bool, into app: URL) throws {
        guard !tweaks.isEmpty, let executable = executableURL(for: app) else { return }
        let fm = FileManager.default
        var data = try Data(contentsOf: executable)
        for tweak in tweaks {
            let name = tweak.lastPathComponent
            guard tweak.pathExtension.lowercased() == "dylib", !name.isEmpty, !name.contains("/"), !name.contains("\\") else { continue }
            let destination = app.appendingPathComponent(name)
            if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
            try fm.copyItem(at: tweak, to: destination)
            data = try RorkSigner.injectDylibLoadCommand(into: data, path: "@executable_path/\(name)", weak: weakTweaks)
        }
        try writeSigned(data, to: executable)
    }

    private static func writeSigned(_ data: Data, to url: URL) throws {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        try data.write(to: url, options: .atomic)
        if let permissions = attributes?[.posixPermissions] {
            try? FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: url.path)
        }
    }

    private static func executableURL(for bundle: URL) -> URL? {
        let infoURL = bundle.appendingPathComponent("Info.plist")
        guard let data = try? Data(contentsOf: infoURL),
              let plist = (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? [String: Any],
              let name = plist["CFBundleExecutable"] as? String,
              !name.isEmpty, !name.contains("/"), !name.contains("\\") else { return nil }
        let url = bundle.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    private static func isMachO(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: 4), data.count == 4 else { return false }
        let bytes = [UInt8](data)
        return bytes == [0xce, 0xfa, 0xed, 0xfe]
            || bytes == [0xcf, 0xfa, 0xed, 0xfe]
            || bytes == [0xfe, 0xed, 0xfa, 0xce]
            || bytes == [0xfe, 0xed, 0xfa, 0xcf]
            || bytes == [0xca, 0xfe, 0xba, 0xbe]
            || bytes == [0xca, 0xfe, 0xba, 0xbf]
            || bytes == [0xbe, 0xba, 0xfe, 0xca]
            || bytes == [0xbf, 0xba, 0xfe, 0xca]
    }

    private static func sanitizedIdentifier(_ name: String) -> String {
        let scalars = name.unicodeScalars.map { scalar -> Character in
            if CharacterSet.alphanumerics.contains(scalar) || scalar == "." || scalar == "-" || scalar == "_" {
                return Character(scalar)
            }
            return "."
        }
        let cleaned = String(scalars).split(separator: ".", omittingEmptySubsequences: true).joined(separator: ".")
        return cleaned.isEmpty ? "code" : cleaned
    }

    static func entitlementsXML(from profile: ProvisioningProfile, bundleIdentifier: String) -> String {
        guard let data = profile.entitlementsXML.data(using: .utf8),
              let plist = (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? [String: Any] else {
            return ""
        }
        let expanded = replacingWildcards(plist, bundleIdentifier: bundleIdentifier)
        guard let output = try? PropertyListSerialization.data(fromPropertyList: expanded, format: .xml, options: 0),
              let xml = String(data: output, encoding: .utf8) else { return "" }
        return xml
    }

    private static func replacingWildcards(_ value: Any, bundleIdentifier: String) -> Any {
        if let string = value as? String {
            return string.replacingOccurrences(of: "*", with: bundleIdentifier)
        }
        if let array = value as? [Any] {
            return array.map { replacingWildcards($0, bundleIdentifier: bundleIdentifier) }
        }
        if let dictionary = value as? [String: Any] {
            return dictionary.mapValues { replacingWildcards($0, bundleIdentifier: bundleIdentifier) }
        }
        return value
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
