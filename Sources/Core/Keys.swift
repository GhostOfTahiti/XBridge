import CryptoKit
import Foundation
import Security

/// How this Mac proves itself to its address: a key made inside its security chip, which it can never leave.
/// The file only holds a wrapped copy that's useless on any other computer.
public enum Proof {
    private static let lock = NSLock()
    private static func key(_ folder: String) -> SecureEnclave.P256.Signing.PrivateKey? {
        lock.withLock {
            let file = folder + "/address.key"
            if let d = FileManager.default.contents(atPath: file) { return try? .init(dataRepresentation: d) }
            try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            // It has to work while the screen is locked, so it's ready from the first login on.
            guard let when = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, .privateKeyUsage, nil), let k = try? SecureEnclave.P256.Signing.PrivateKey(accessControl: when),
                  FileManager.default.createFile(atPath: file, contents: k.dataRepresentation, attributes: [.posixPermissions: 0o600]) else { return nil }
            return k
        }
    }
    static func sign(_ words: String, _ folder: String = Settings.home) -> String? { try? key(folder)?.signature(for: Data(words.utf8)).rawRepresentation.base64EncodedString() }
    /// The public half. The address uses it to recognise this Mac. It isn't a secret.
    public static func publicKey(_ folder: String = Settings.home) -> String? { key(folder)?.publicKey.x963Representation.base64EncodedString() }
}

/// Keeps a secret, such as the owner's Google key, in a file that only this Mac's security chip can open.
/// It never touches the login keychain. That ties an item to one exact build, so macOS would ask for the password after every update.
public struct Vault: Sendable {
    private let folder: String
    private static let suite = HPKE.Ciphersuite.P256_SHA256_AES_GCM_256, label = Data("XBridge".utf8), lock = NSLock()
    public init(folder: String = Settings.home) { self.folder = folder }

    public func read(_ name: String) -> String? {
        guard let d = FileManager.default.contents(atPath: path(name)), d.count > 65, let k = chip(), var r = try? HPKE.Recipient(privateKey: k, ciphersuite: Self.suite, info: Self.label, encapsulatedKey: Data(d.prefix(65))),
              let open = try? r.open(Data(d.dropFirst(65)), authenticating: Data(name.utf8)) else { return nil }
        return String(data: open, encoding: .utf8)
    }
    /// An empty secret removes the file. False means nothing was saved, so say that to the owner.
    @discardableResult public func write(_ name: String, _ secret: String) -> Bool {
        let s = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { try? FileManager.default.removeItem(atPath: path(name)); return !FileManager.default.fileExists(atPath: path(name)) }
        guard let k = chip(), var to = try? HPKE.Sender(recipientKey: k.publicKey, ciphersuite: Self.suite, info: Self.label), let shut = try? to.seal(Data(s.utf8), authenticating: Data(name.utf8)) else { return false }
        return save(to.encapsulatedKey + shut, path(name)) && read(name) == s
    }
    private func path(_ name: String) -> String { "\(folder)/\(name).sealed" }
    /// Made inside the chip, which it never leaves. The file only holds a wrapped copy that's useless on another Mac.
    private func chip() -> SecureEnclave.P256.KeyAgreement.PrivateKey? {
        Self.lock.withLock {
            let file = folder + "/vault.key"
            if let d = FileManager.default.contents(atPath: file) { return try? .init(dataRepresentation: d) }
            try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            guard let when = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, .privateKeyUsage, nil), let k = try? SecureEnclave.P256.KeyAgreement.PrivateKey(accessControl: when), save(k.dataRepresentation, file) else { return nil }
            return k
        }
    }
    private func save(_ d: Data, _ file: String) -> Bool { FileManager.default.createFile(atPath: file + ".new", contents: d, attributes: [.posixPermissions: 0o600]) && rename(file + ".new", file) == 0 }
}

extension Data {
    /// The web's own spelling of base64.
    var web: String { base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
    init?(web s: String?) {
        guard let s, s.count < 20_000 else { return nil }
        let t = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/"); self.init(base64Encoded: t + String(repeating: "=", count: (4 - t.count % 4) % 4))
    }
}
