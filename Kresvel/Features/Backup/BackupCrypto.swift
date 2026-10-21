import CommonCrypto
import CryptoKit
import Foundation

nonisolated enum BackupCrypto {
    static let fileExtension = "krvb"
    private static let magic = Data("KRVB1".utf8)
    private static let saltLength = 16
    private static let defaultRounds: UInt32 = 600_000

    enum CryptoError: LocalizedError {
        case wrongPassword, notEncrypted, keyDerivation
        var errorDescription: String? {
            switch self {
            case .wrongPassword: "Неправильний пароль або файл пошкоджено."
            case .notEncrypted: "Це не зашифрована копія Kresvel."
            case .keyDerivation: "Не вдалося підготувати ключ."
            }
        }
    }

    static func isEncrypted(_ data: Data) -> Bool { data.starts(with: magic) }

    static func encrypt(_ plain: Data, password: String) throws -> Data {
        var salt = Data(count: saltLength)
        let status = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, saltLength, $0.baseAddress!) }
        guard status == errSecSuccess else { throw CryptoError.keyDerivation }
        let key = try deriveKey(password: password, salt: salt, rounds: defaultRounds)
        guard let sealed = try AES.GCM.seal(plain, using: key).combined else { throw CryptoError.keyDerivation }
        var rounds = defaultRounds.bigEndian
        return magic + salt + Data(bytes: &rounds, count: 4) + sealed
    }

    static func decrypt(_ file: Data, password: String) throws -> Data {
        guard isEncrypted(file), file.count > magic.count + saltLength + 4 else { throw CryptoError.notEncrypted }
        var offset = file.startIndex + magic.count
        let salt = file[offset..<offset + saltLength]
        offset += saltLength
        let rounds = file[offset..<offset + 4].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        offset += 4
        let key = try deriveKey(password: password, salt: Data(salt), rounds: rounds)
        do {
            return try AES.GCM.open(AES.GCM.SealedBox(combined: file[offset...]), using: key)
        } catch {
            throw CryptoError.wrongPassword
        }
    }

    private static func deriveKey(password: String, salt: Data, rounds: UInt32) throws -> SymmetricKey {
        let passwordBytes = Array(password.utf8)
        var key = [UInt8](repeating: 0, count: 32)
        let status = salt.withUnsafeBytes { saltBytes in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), password, passwordBytes.count,
                                 saltBytes.bindMemory(to: UInt8.self).baseAddress, salt.count,
                                 CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), rounds, &key, key.count)
        }
        guard status == kCCSuccess else { throw CryptoError.keyDerivation }
        return SymmetricKey(data: key)
    }
}
