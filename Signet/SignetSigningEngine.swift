import Foundation
import Security
import UIKit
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
