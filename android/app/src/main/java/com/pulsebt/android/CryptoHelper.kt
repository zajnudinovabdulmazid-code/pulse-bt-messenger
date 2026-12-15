package com.pulsebt.android

import android.util.Base64
import java.math.BigInteger
import java.security.*
import java.security.interfaces.ECPublicKey
import java.security.spec.ECGenParameterSpec
import java.security.spec.ECPoint
import java.security.spec.ECPublicKeySpec
import javax.crypto.Cipher
import javax.crypto.KeyAgreement
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

class CryptoHelper {
    companion object {
        private const val NONCE_SIZE = 12
        private const val TAG_BITS = 128
    }

    private val keyPair: KeyPair
    private val peerKeys = mutableMapOf<String, SecretKeySpec>()
    private val peerFingerprints = mutableMapOf<String, String>()
    private val fpEmojis = listOf("🦊","⚡️","🌊","🚀","🔐","🌙","🔥","🎧","👾","💎","🛰️","🛡️","🍀","🎯","🧩","⭐️")

    init {
        val kpg = KeyPairGenerator.getInstance("EC")
        kpg.initialize(ECGenParameterSpec("secp256r1"))
        keyPair = kpg.generateKeyPair()
    }

    /** 65-byte uncompressed X9.63 P-256 public key (0x04 || X || Y) — 100% compatible with iOS CryptoKit */
    val publicKeyBase64: String
        get() {
            val pub = keyPair.public as ECPublicKey
            val x = to32Bytes(pub.w.affineX)
            val y = to32Bytes(pub.w.affineY)
            val raw = ByteArray(65)
            raw[0] = 0x04
            System.arraycopy(x, 0, raw, 1, 32)
            System.arraycopy(y, 0, raw, 33, 32)
            return Base64.encodeToString(raw, Base64.NO_WRAP)
        }

    private fun to32Bytes(bi: BigInteger): ByteArray {
        val bytes = bi.toByteArray()
        return when {
            bytes.size == 32 -> bytes
            bytes.size > 32 -> bytes.copyOfRange(bytes.size - 32, bytes.size)
            else -> ByteArray(32 - bytes.size) + bytes
        }
    }

    fun deriveSharedKey(peerId: String, remotePublicKeyBase64: String): Boolean {
        return try {
            val raw = Base64.decode(remotePublicKeyBase64, Base64.DEFAULT)
            if (raw.size != 65 || raw[0] != 0x04.toByte()) return false
            val x = BigInteger(1, raw.copyOfRange(1, 33))
            val y = BigInteger(1, raw.copyOfRange(33, 65))
            val params = (keyPair.public as ECPublicKey).params
            val pubSpec = ECPublicKeySpec(ECPoint(x, y), params)
            val remotePub = KeyFactory.getInstance("EC").generatePublic(pubSpec)

            val ka = KeyAgreement.getInstance("ECDH")
            ka.init(keyPair.private)
            ka.doPhase(remotePub, true)
            val secret = ka.generateSecret()
            val hash = MessageDigest.getInstance("SHA-256").digest(secret)
            peerKeys[peerId] = SecretKeySpec(hash, "AES")
            peerFingerprints[peerId] = (0 until 4).joinToString("") { i -> fpEmojis[(hash[i].toInt() and 0xFF) % fpEmojis.size] }
            true
        } catch (_: Exception) {
            false
        }
    }

    fun fingerprint(peerId: String): String? = peerFingerprints[peerId]

    private fun resolveKey(peerId: String?, passphrase: String): SecretKeySpec {
        if (peerId != null && peerKeys.containsKey(peerId)) {
            return peerKeys[peerId]!!
        }
        val seed = if (passphrase.isEmpty()) "PulseBT-Default-E2E-Key-2026" else "PulseBT:$passphrase"
        val hash = MessageDigest.getInstance("SHA-256").digest(seed.toByteArray(Charsets.UTF_8))
        return SecretKeySpec(hash, "AES")
    }

    fun encrypt(plaintext: ByteArray, peerId: String? = null, passphrase: String): ByteArray? {
        return try {
            val nonce = ByteArray(NONCE_SIZE)
            SecureRandom().nextBytes(nonce)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, resolveKey(peerId, passphrase), GCMParameterSpec(TAG_BITS, nonce))
            nonce + cipher.doFinal(plaintext)
        } catch (_: Exception) {
            null
        }
    }

    fun decrypt(combined: ByteArray, peerId: String? = null, passphrase: String): ByteArray? {
        if (combined.size <= NONCE_SIZE + 16) return null
        val nonce = combined.copyOfRange(0, NONCE_SIZE)
        val body = combined.copyOfRange(NONCE_SIZE, combined.size)
        // Try ECDH key first
        if (peerId != null && peerKeys.containsKey(peerId)) {
            try {
                val cipher = Cipher.getInstance("AES/GCM/NoPadding")
                cipher.init(Cipher.DECRYPT_MODE, peerKeys[peerId]!!, GCMParameterSpec(TAG_BITS, nonce))
                return cipher.doFinal(body)
            } catch (_: Exception) {}
        }
        return try {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, resolveKey(null, passphrase), GCMParameterSpec(TAG_BITS, nonce))
            cipher.doFinal(body)
        } catch (_: Exception) {
            null
        }
    }
}

/** BLE Chunking: [0x50, msgId, chunkIdx, totalChunks, ...payload] — matches iOS BLEChunker */
class BLEChunker {
    companion object {
        private const val MAGIC: Byte = 0x50
        private const val MAX_PAYLOAD = 160
    }

    private var nextMsgId = 1
    private val buffers = mutableMapOf<String, MutableMap<Int, ByteArray>>()

    fun split(data: ByteArray): List<ByteArray> {
        val total = maxOf(1, (data.size + MAX_PAYLOAD - 1) / MAX_PAYLOAD)
        if (total > 255) return emptyList()
        val msgId = (nextMsgId++ and 0xFF).toByte()
        val out = mutableListOf<ByteArray>()
        for (i in 0 until total) {
            val start = i * MAX_PAYLOAD
            val end = minOf(start + MAX_PAYLOAD, data.size)
            val slice = data.copyOfRange(start, end)
            val frame = ByteArray(4 + slice.size)
            frame[0] = MAGIC
            frame[1] = msgId
            frame[2] = i.toByte()
            frame[3] = total.toByte()
            System.arraycopy(slice, 0, frame, 4, slice.size)
            out.add(frame)
        }
        return out
    }

    fun receive(frame: ByteArray, senderKey: String): ByteArray? {
        if (frame.size <= 4 || frame[0] != MAGIC) return frame
        val msgId = frame[1].toInt() and 0xFF
        val idx = frame[2].toInt() and 0xFF
        val total = frame[3].toInt() and 0xFF
        val payload = frame.copyOfRange(4, frame.size)
        val key = "${senderKey}_$msgId"

        val map = buffers.getOrPut(key) { mutableMapOf() }
        map[idx] = payload
        if (map.size == total) {
            buffers.remove(key)
            val totalLen = (0 until total).sumOf { map[it]?.size ?: 0 }
            val result = ByteArray(totalLen)
            var pos = 0
            for (i in 0 until total) {
                val part = map[i] ?: continue
                System.arraycopy(part, 0, result, pos, part.size)
                pos += part.size
            }
            return result
        }
        return null
    }
}
