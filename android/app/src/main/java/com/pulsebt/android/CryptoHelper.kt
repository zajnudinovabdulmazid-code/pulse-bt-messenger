package com.pulsebt.android

import java.security.MessageDigest
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

object CryptoHelper {
    private const val NONCE_SIZE = 12
    private const val TAG_BITS = 128

    private fun deriveKey(passphrase: String): SecretKeySpec {
        val seed = if (passphrase.isEmpty()) "PulseBT-Default-E2E-Key-2026" else "PulseBT:$passphrase"
        val hash = MessageDigest.getInstance("SHA-256").digest(seed.toByteArray(Charsets.UTF_8))
        return SecretKeySpec(hash, "AES")
    }

    /** Returns: 12-byte nonce + ciphertext + 16-byte GCM tag (matches iOS CryptoKit AES.GCM.SealedBox.combined) */
    fun encrypt(plaintext: ByteArray, passphrase: String): ByteArray? {
        return try {
            val nonce = ByteArray(NONCE_SIZE)
            SecureRandom().nextBytes(nonce)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, deriveKey(passphrase), GCMParameterSpec(TAG_BITS, nonce))
            val cipherAndTag = cipher.doFinal(plaintext)
            nonce + cipherAndTag
        } catch (_: Exception) {
            null
        }
    }

    fun decrypt(combined: ByteArray, passphrase: String): ByteArray? {
        if (combined.size <= NONCE_SIZE + 16) return null
        return try {
            val nonce = combined.copyOfRange(0, NONCE_SIZE)
            val cipherAndTag = combined.copyOfRange(NONCE_SIZE, combined.size)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, deriveKey(passphrase), GCMParameterSpec(TAG_BITS, nonce))
            cipher.doFinal(cipherAndTag)
        } catch (_: Exception) {
            null
        }
    }
}
