//
// File: DigiScope/PairingStore.swift
// Description: The pairings this device keeps (PairingHandshake.swift makes them): one Keychain item per paired device,
//              holding its name, the shared key and when it was paired. Kept on this device only (never in iCloud
//              Keychain or backups to another device: "this device only", readable after the first unlock so a
//              locked phone on a scope still reconnects). Any thread.
//              Test runs (-diagCapture YES) use a separate Keychain service, so a test never sees, changes or removes
//              the user's own pairings; -diagPairingForgetTests YES empties it at launch (device tests, before and
//              after). -diagPairWithAny (default YES in a test run; NO for a pairing test) makes every device count as
//              paired with one fixed test key, for the two-device tests that are not about pairing (such a launch keeps
//              nothing).
//              Logged: kept, forgotten, and Keychain failures with their status; names only (no device IDs, no keys;
//              a 6-character key label shows that both sides hold the same key).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-17)
// Created: 2026-12-18
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/pairgroups): -diagPairGroup <token>, the test key per test run's group (PairGroup.swift)
//

import CryptoKit
import Foundation
import Security

struct Pairing: Codable, Equatable, Identifiable {
    /// The other device's link ID (a remote's install ID, or a camera phone's camera ID).
    var id: String
    var name: String
    /// The other device's role: "camera" (this device is a remote) or "remote".
    var role: String
    var key: Data
    var pairedAt: Date
}

enum PairingStore {
    private static let service = "justScope pairing"
    private static let testService = "justScope pairing (tests)"
    private static var activeService: String { CaptureDiagnostics.isEnabled ? testService : service }

    /// Test runs only: every device counts as paired with this key (two-device tests not about pairing). On by default in
    /// a test run (-diagCapture YES), so the device and UI tests, which all launch with diagnostics, connect as before
    /// pairing, and only with other test devices (2026-12-27); -diagPairWithAny NO turns real pairing on for a pairing test.
    static var pairsWithAnyForTests: Bool {
        guard CaptureDiagnostics.isEnabled else { return false }
        return UserDefaults.standard.object(forKey: "diagPairWithAny") == nil || UserDefaults.standard.bool(forKey: "diagPairWithAny")
    }
    /// Test runs only (-diagPairGroup <token>, PairGroup.swift): the run's group, so two runs at once never connect
    /// with each other's devices. nil: no group (today's behaviour).
    /// The UI tests launch the app themselves, without the scripts' arguments: for them the scripts also copy the token
    /// into Documents/Diagnostics/test-pair-group.txt (lib.sh install_app; an empty file at the hand-back). Read once.
    static var testGroupToken: String? {
        guard CaptureDiagnostics.isEnabled else { return nil }
        if let token = UserDefaults.standard.string(forKey: "diagPairGroup"), !token.isEmpty { return token }
        return groupTokenFile
    }
    private static let groupTokenFile: String? = {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first,
              let text = try? String(contentsOf: docs.appendingPathComponent("Diagnostics/\(TestLogFiles.pairGroupFileName)"), encoding: .utf8)
        else { return nil }
        let token = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return token.isEmpty ? nil : token
    }()
    /// The run's group tag (6 hex characters; the only form of the group that is logged or advertised).
    static var testGroupTag: String? { testGroupToken.map(PairGroup.tag) }

    /// The kept key for a device, if paired.
    static func key(for id: String) -> SymmetricKey? {
        if pairsWithAnyForTests { return PairGroup.testKey(token: testGroupToken) }
        return pairing(id).map { SymmetricKey(data: $0.key) }
    }

    static func pairing(_ id: String) -> Pairing? {
        var query = base(account: id)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &out)
        guard status == errSecSuccess, let data = out as? Data else {
            if status != errSecItemNotFound { CaptureDiagnostics.mark("pairing: reading a pairing FAILED (Keychain status \(status))", level: .error) }
            return nil
        }
        guard let p = try? JSONDecoder().decode(Pairing.self, from: data) else {
            CaptureDiagnostics.mark("pairing: a kept pairing is unreadable; it counts as not paired", level: .error)
            return nil
        }
        return p
    }

    /// Every kept pairing, newest first.
    static func all() -> [Pairing] {
        var query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: activeService,
                                    kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitAll]
        query[kSecUseDataProtectionKeychain as String] = true
        var out: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &out)
        guard status == errSecSuccess, let items = out as? [Data] else {
            if status != errSecItemNotFound { CaptureDiagnostics.mark("pairing: listing pairings FAILED (Keychain status \(status))", level: .error) }
            return []
        }
        return items.compactMap { try? JSONDecoder().decode(Pairing.self, from: $0) }.sorted { $0.pairedAt > $1.pairedAt }
    }

    /// Keeps a new pairing (replacing an older one with the same device). Returns false if the Keychain refused it.
    @discardableResult
    static func keep(_ p: Pairing) -> Bool {
        guard !pairsWithAnyForTests else {
            CaptureDiagnostics.mark("pairing: \(p.name) paired (test run paired with any device: nothing kept)")
            return true
        }
        guard let data = try? JSONEncoder().encode(p) else { return false }
        SecItemDelete(base(account: p.id) as CFDictionary)
        var item = base(account: p.id)
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        item[kSecAttrLabel as String] = "justScope: \(p.name)"
        let status = SecItemAdd(item as CFDictionary, nil)
        if status == errSecSuccess {
            CaptureDiagnostics.mark("pairing: kept \(p.role) \(p.name) (key \(PairingCrypto.keyLabel(SymmetricKey(data: p.key))))\(CaptureDiagnostics.isEnabled ? " in the tests' Keychain" : "")")
            return true
        }
        CaptureDiagnostics.mark("pairing: keeping \(p.name) FAILED (Keychain status \(status)); not paired", level: .error)
        return false
    }

    static func forget(_ id: String) {
        let name = pairing(id)?.name ?? "a device"
        let status = SecItemDelete(base(account: id) as CFDictionary)
        CaptureDiagnostics.mark(status == errSecSuccess || status == errSecItemNotFound
                                ? "pairing: forgot \(name)" : "pairing: forgetting \(name) FAILED (Keychain status \(status))",
                                level: status == errSecSuccess || status == errSecItemNotFound ? nil : .error)
    }

    /// Test runs only (-diagPairingForgetTests YES at launch): empties the tests' Keychain service. Never the user's.
    static func forgetTestPairingsIfRequested() {
        guard CaptureDiagnostics.isEnabled, UserDefaults.standard.bool(forKey: "diagPairingForgetTests") else { return }
        var query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: testService]
        query[kSecUseDataProtectionKeychain as String] = true
        let status = SecItemDelete(query as CFDictionary)
        CaptureDiagnostics.mark("pairing: tests' pairings emptied (Keychain status \(status == errSecItemNotFound ? "none there" : "\(status)"))")
    }

    private static func base(account: String) -> [String: Any] {
        var q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: activeService,
                                kSecAttrAccount as String: account]
        q[kSecUseDataProtectionKeychain as String] = true
        return q
    }
}
