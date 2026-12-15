package com.pulsebt.android

import java.util.UUID

enum class TTLOption(val seconds: Int, val label: String) {
    OFF(0, "Выкл"),
    TEN_SEC(10, "10 сек"),
    ONE_MIN(60, "1 мин"),
    FIVE_MIN(300, "5 мин")
}

data class PeerDevice(
    val id: String,
    val name: String,
    val username: String = "",
    val bio: String = "",
    val avatar: String = "📱",
    val isConnected: Boolean = false,
    val transportLabel: String = "BLE",
    val hasPulseApp: Boolean = true
)

data class ChatMessage(
    val id: String = UUID.randomUUID().toString(),
    val chatId: String,
    val senderId: String,
    val senderName: String,
    val text: String,
    val timestamp: Long = System.currentTimeMillis(),
    val isFromMe: Boolean,
    val isDelivered: Boolean = false,
    val ttlSeconds: Int = 0,
    val expiresAt: Long? = null
)

data class ChatRoom(
    val id: String,
    val title: String,
    val avatar: String,
    val isGroup: Boolean = false,
    val memberIds: List<String> = emptyList(),
    val lastMessageText: String = "Начните общение"
)
