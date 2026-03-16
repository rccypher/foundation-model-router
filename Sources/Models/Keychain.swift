//
//  Keychain.swift
//  Foundation Model Router
//
//  Secure storage for sensitive data using macOS Keychain.
//

import Foundation
import Security

/// Keychain storage utility for secure credential management
public enum Keychain {

    // MARK: - Errors

    public enum KeychainError: Error, LocalizedError {
        case itemNotFound
        case duplicateItem
        case invalidData
        case unexpectedStatus(OSStatus)
        case unableToStore
        case unableToRetrieve
        case unableToDelete

        public var errorDescription: String? {
            switch self {
            case .itemNotFound:
                return "Item not found in Keychain"
            case .duplicateItem:
                return "Item already exists in Keychain"
            case .invalidData:
                return "Invalid data format"
            case .unexpectedStatus(let status):
                return "Keychain error: \(status)"
            case .unableToStore:
                return "Unable to store item in Keychain"
            case .unableToRetrieve:
                return "Unable to retrieve item from Keychain"
            case .unableToDelete:
                return "Unable to delete item from Keychain"
            }
        }
    }

    // MARK: - Store

    /// Store a value in the Keychain
    /// - Parameters:
    ///   - key: The key to store the value under
    ///   - value: The value to store
    ///   - service: The service identifier (defaults to bundle ID)
    /// - Throws: KeychainError if storage fails
    public static func store(key: String, value: String, service: String? = nil) throws {
        guard let data = value.data(using: .utf8) else {
            throw KeychainError.invalidData
        }

        let serviceIdentifier = service ?? Bundle.main.bundleIdentifier ?? "com.foundationmodelrouter"

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceIdentifier,
            kSecAttrAccount as String: key,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlocked
        ]

        // Delete existing item if present
        SecItemDelete(query as CFDictionary)

        // Add new item
        let status = SecItemAdd(query as CFDictionary, nil)

        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    // MARK: - Retrieve

    /// Retrieve a value from the Keychain
    /// - Parameters:
    ///   - key: The key to retrieve
    ///   - service: The service identifier (defaults to bundle ID)
    /// - Returns: The stored value, or nil if not found
    /// - Throws: KeychainError if retrieval fails
    public static func retrieve(key: String, service: String? = nil) throws -> String? {
        let serviceIdentifier = service ?? Bundle.main.bundleIdentifier ?? "com.foundationmodelrouter"

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceIdentifier,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        if status == errSecItemNotFound {
            return nil
        }

        guard status == errSecSuccess else {
            throw KeychainError.unexpectedStatus(status)
        }

        guard let data = result as? Data,
              let string = String(data: data, encoding: .utf8) else {
            throw KeychainError.invalidData
        }

        return string
    }

    // MARK: - Delete

    /// Delete a value from the Keychain
    /// - Parameters:
    ///   - key: The key to delete
    ///   - service: The service identifier (defaults to bundle ID)
    /// - Throws: KeychainError if deletion fails
    public static func delete(key: String, service: String? = nil) throws {
        let serviceIdentifier = service ?? Bundle.main.bundleIdentifier ?? "com.foundationmodelrouter"

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceIdentifier,
            kSecAttrAccount as String: key
        ]

        let status = SecItemDelete(query as CFDictionary)

        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError.unexpectedStatus(status)
        }
    }

    // MARK: - Utilities

    /// Check if a key exists in the Keychain
    /// - Parameters:
    ///   - key: The key to check
    ///   - service: The service identifier (defaults to bundle ID)
    /// - Returns: True if the key exists
    public static func exists(key: String, service: String? = nil) -> Bool {
        return (try? retrieve(key: key, service: service)) != nil
    }

    /// Generate a random password
    /// - Parameter length: The desired password length (default: 32)
    /// - Returns: A cryptographically secure random string
    public static func generateRandomPassword(length: Int = 32) -> String {
        let characters = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!@#$%^&*()_+-=[]{}|;:,.<>?"
        var password = ""

        for _ in 0..<length {
            var randomByte: UInt8 = 0
            let result = SecRandomCopyBytes(kSecRandomDefault, 1, &randomByte)

            guard result == errSecSuccess else {
                // Fallback to less secure but functional random
                let randomIndex = Int.random(in: 0..<characters.count)
                let character = characters[characters.index(characters.startIndex, offsetBy: randomIndex)]
                password.append(character)
                continue
            }

            let index = Int(randomByte) % characters.count
            let character = characters[characters.index(characters.startIndex, offsetBy: index)]
            password.append(character)
        }

        return password
    }
}
