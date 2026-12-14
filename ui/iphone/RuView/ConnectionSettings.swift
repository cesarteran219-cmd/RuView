import Combine
import Foundation
import Security

/// Remembers the selected server. Bearer tokens stay in the device Keychain,
/// scoped to the canonical server URL; UserDefaults contains only the address.
@MainActor
final class ConnectionSettings: ObservableObject {
    @Published private(set) var serverURL: String = ""
    @Published private(set) var token: String = ""
    @Published private(set) var storageWarning: String? = nil

    private let defaults: UserDefaults
    private static let serverKey = "ruview.iphone.serverURL"
    private static let keychainService = "com.cesarteran.ruview.connection"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        guard let savedAddress = defaults.string(forKey: Self.serverKey),
              let canonical = try? Self.canonicalURL(savedAddress) else {
            return
        }
        serverURL = canonical.absoluteString
        do {
            token = try Self.readToken(for: serverURL) ?? ""
        } catch {
            storageWarning = error.localizedDescription
        }
    }

    func save(serverURL input: String, token inputToken: String) throws {
        let canonical = try Self.canonicalURL(input).absoluteString
        let cleanToken = inputToken.trimmingCharacters(in: .whitespacesAndNewlines)
        // Tokens are used in a Bearer header. Reject embedded controls,
        // whitespace and excessive input before saving or creating a request.
        guard cleanToken.utf8.count <= 4096,
              cleanToken.unicodeScalars.allSatisfy({ $0.value >= 33 && $0.value <= 126 }) else {
            throw SettingsError.invalidToken
        }

        // Commit secure storage first. A Keychain error must not make the UI
        // report that a new server/token pair was saved successfully.
        if cleanToken.isEmpty {
            try Self.deleteToken(for: canonical)
        } else {
            try Self.writeToken(cleanToken, for: canonical)
        }
        defaults.set(canonical, forKey: Self.serverKey)
        serverURL = canonical
        token = cleanToken
        storageWarning = nil
    }

    func clear() throws {
        if !serverURL.isEmpty {
            try Self.deleteToken(for: serverURL)
        }
        defaults.removeObject(forKey: Self.serverKey)
        serverURL = ""
        token = ""
        storageWarning = nil
    }

    /// One canonicalizer is shared by credential storage and the HTTP client.
    /// A reverse-proxy base path is supported; credentials, query strings,
    /// fragments and malformed ports are deliberately not accepted.
    static func canonicalURL(_ input: String) throws -> URL {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              trimmed.utf8.count <= 2048,
              !trimmed.contains("\\"),
              !trimmed.unicodeScalars.contains(where: {
                  CharacterSet.whitespacesAndNewlines.contains($0) || CharacterSet.controlCharacters.contains($0)
              }),
              var components = URLComponents(string: trimmed) else {
            throw SettingsError.invalidAddress
        }

        guard let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            throw SettingsError.unsupportedScheme
        }
        guard components.user == nil, components.password == nil else {
            throw SettingsError.embeddedCredentials
        }
        guard components.query == nil, components.fragment == nil else {
            throw SettingsError.addressSuffix
        }
        guard let host = components.host, !host.isEmpty,
              !host.unicodeScalars.contains(where: {
                  CharacterSet.whitespacesAndNewlines.contains($0) || CharacterSet.controlCharacters.contains($0)
              }) else {
            throw SettingsError.invalidAddress
        }
        if let port = components.port, !(1...65535).contains(port) {
            throw SettingsError.invalidPort
        }

        components.scheme = scheme
        components.host = host.lowercased()
        if (scheme == "http" && components.port == 80) ||
            (scheme == "https" && components.port == 443) {
            components.port = nil
        }
        var path = components.percentEncodedPath
        while path.hasSuffix("/") { path.removeLast() }
        components.percentEncodedPath = path
        guard let url = components.url, url.host != nil else {
            throw SettingsError.invalidAddress
        }
        return url
    }

    private static func query(for account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: false
        ]
    }

    private static func readToken(for account: String) throws -> String? {
        var request = query(for: account)
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        request[kSecReturnData as String] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw SettingsError.keychain(status) }
        guard let data = item as? Data,
              let value = String(data: data, encoding: .utf8),
              value.utf8.count <= 4096,
              value.unicodeScalars.allSatisfy({ $0.value >= 33 && $0.value <= 126 }) else {
            throw SettingsError.unreadableToken
        }
        return value
    }

    private static func writeToken(_ value: String, for account: String) throws {
        let attributes: [String: Any] = [
            kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        var item = query(for: account)
        attributes.forEach { item[$0.key] = $0.value }
        let status = SecItemAdd(item as CFDictionary, nil)
        if status == errSecDuplicateItem {
            let updated = SecItemUpdate(query(for: account) as CFDictionary, attributes as CFDictionary)
            guard updated == errSecSuccess else { throw SettingsError.keychain(updated) }
        } else if status != errSecSuccess {
            throw SettingsError.keychain(status)
        }
    }

    private static func deleteToken(for account: String) throws {
        let status = SecItemDelete(query(for: account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw SettingsError.keychain(status)
        }
    }
}

private enum SettingsError: LocalizedError {
    case invalidAddress
    case unsupportedScheme
    case embeddedCredentials
    case addressSuffix
    case invalidPort
    case invalidToken
    case keychain(OSStatus)
    case unreadableToken

    var errorDescription: String? {
        switch self {
        case .invalidAddress:
            return "Enter a valid server address, such as http://ruview.local:3000."
        case .unsupportedScheme:
            return "Start the server address with http:// or https://."
        case .embeddedCredentials:
            return "Keep the server address separate from your API token. Do not include a username or password in the address."
        case .addressSuffix:
            return "Enter the server's base address without a query string or # fragment."
        case .invalidPort:
            return "Use a server port between 1 and 65535."
        case .invalidToken:
            return "Enter an API token of up to 4096 characters, without spaces or line breaks."
        case .keychain(let status):
            if status == errSecInteractionNotAllowed {
                return "Secure storage is locked. Unlock your iPhone and try again."
            }
            return "The API token could not be read or saved securely. Try again after unlocking your iPhone."
        case .unreadableToken:
            return "The saved API token could not be read. Enter it again in Settings."
        }
    }
}
