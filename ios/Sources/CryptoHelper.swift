import Foundation
import CryptoKit

enum CryptoHelper {
    private static func deriveKey(passphrase: String) -> SymmetricKey {
        let seed = passphrase.isEmpty ? "PulseBT-Default-E2E-Key-2026" : "PulseBT:\(passphrase)"
        let hash = SHA256.hash(data: Data(seed.utf8))
        return SymmetricKey(data: hash)
    }

    /// Returns: 12-byte nonce + ciphertext + 16-byte GCM tag
    static func encrypt(_ plaintext: Data, passphrase: String) -> Data? {
        let key = deriveKey(passphrase: passphrase)
        guard let sealed = try? AES.GCM.seal(plaintext, using: key) else { return nil }
        return sealed.combined
    }

    static func decrypt(_ combined: Data, passphrase: String) -> Data? {
        let key = deriveKey(passphrase: passphrase)
        guard let box = try? AES.GCM.SealedBox(combined: combined),
              let plaintext = try? AES.GCM.open(box, using: key) else { return nil }
        return plaintext
    }
}
