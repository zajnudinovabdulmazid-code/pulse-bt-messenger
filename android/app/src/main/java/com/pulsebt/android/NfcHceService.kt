package com.pulsebt.android

import android.nfc.NdefMessage
import android.nfc.NdefRecord
import android.nfc.cardemulation.HostApduService
import android.os.Bundle
import java.net.URLEncoder
import java.nio.ByteBuffer

/**
 * Emulates an NFC Forum Type 4 Tag containing a NDEF URI record:
 * pulsebt://add?id=<peerId>&name=<name>&avatar=<avatar>
 * Readable by both Android NFC Reader Mode and iOS CoreNFC!
 */
class NfcHceService : HostApduService() {

    companion object {
        @Volatile var currentPeerId: String = "android"
        @Volatile var currentPeerName: String = "Android"
        @Volatile var currentAvatar: String = "🤖"

        private val SELECT_AID = byteArrayOf(0x00, 0xA4.toByte(), 0x04, 0x00, 0x07, 0xD2.toByte(), 0x76, 0x00, 0x00, 0x85.toByte(), 0x01, 0x01, 0x00)
        private val SELECT_CC = byteArrayOf(0x00, 0xA4.toByte(), 0x00, 0x0C, 0x02, 0xE1.toByte(), 0x03)
        private val SELECT_NDEF = byteArrayOf(0x00, 0xA4.toByte(), 0x00, 0x0C, 0x02, 0xE1.toByte(), 0x04)
        private val OK = byteArrayOf(0x90.toByte(), 0x00)
        private val ERR = byteArrayOf(0x6A.toByte(), 0x82.toByte())

        private val CC_FILE = byteArrayOf(
            0x00, 0x0F, 0x20, 0x00, 0x3B, 0x00, 0x34,
            0x04, 0x06, 0xE1.toByte(), 0x04, 0x04, 0x00, 0x00, 0xFF.toByte()
        )
    }

    private var selectedFile = 0 // 1 = CC, 2 = NDEF

    private fun buildNdefFile(): ByteArray {
        val encName = URLEncoder.encode(currentPeerName, "UTF-8")
        val encAvatar = URLEncoder.encode(currentAvatar, "UTF-8")
        val uri = "pulsebt://add?id=$currentPeerId&name=$encName&avatar=$encAvatar"
        val ndefBytes = NdefMessage(arrayOf(NdefRecord.createUri(uri))).toByteArray()
        val buf = ByteBuffer.allocate(2 + ndefBytes.size)
        buf.putShort(ndefBytes.size.toShort())
        buf.put(ndefBytes)
        return buf.array()
    }

    override fun processCommandApdu(commandApdu: ByteArray?, extras: Bundle?): ByteArray {
        if (commandApdu == null) return ERR
        if (commandApdu.contentEquals(SELECT_AID)) {
            selectedFile = 0
            return OK
        }
        if (commandApdu.contentEquals(SELECT_CC)) {
            selectedFile = 1
            return OK
        }
        if (commandApdu.contentEquals(SELECT_NDEF)) {
            selectedFile = 2
            return OK
        }
        // READ BINARY (00 B0 P1 P2 Le)
        if (commandApdu.size >= 5 && commandApdu[0] == 0x00.toByte() && commandApdu[1] == 0xB0.toByte()) {
            val offset = ((commandApdu[2].toInt() and 0xFF) shl 8) or (commandApdu[3].toInt() and 0xFF)
            val length = commandApdu[4].toInt() and 0xFF
            val file = when (selectedFile) {
                1 -> CC_FILE
                2 -> buildNdefFile()
                else -> return ERR
            }
            if (offset >= file.size) return ERR
            val end = minOf(offset + length, file.size)
            val slice = file.copyOfRange(offset, end)
            return slice + OK
        }
        return ERR
    }

    override fun onDeactivated(reason: Int) {
        selectedFile = 0
    }
}
