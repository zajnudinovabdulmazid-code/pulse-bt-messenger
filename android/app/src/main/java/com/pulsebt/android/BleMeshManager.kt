package com.pulsebt.android

import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.NotificationManager
import android.bluetooth.*
import android.bluetooth.le.*
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.core.app.NotificationCompat
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID

@SuppressLint("MissingPermission")
class BleMeshManager(private val context: Context) {

    companion object {
        val SERVICE_UUID: UUID = UUID.fromString("A1B2C3D4-E5F6-47A8-9B0C-1D2E3F4A5B6C")
        val CHAR_UUID: UUID = UUID.fromString("A1B2C3D4-E5F6-47A8-9B0C-1D2E3F4A5B6D")
        val CCCD_UUID: UUID = UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")
    }

    private val prefs = context.getSharedPreferences("pulse_prefs", Context.MODE_PRIVATE)
    val myId: String = prefs.getString("id", null) ?: UUID.randomUUID().toString().take(8).also {
        prefs.edit().putString("id", it).apply()
    }
    val myName = mutableStateOf(prefs.getString("name", Build.MODEL) ?: "Android")
    val myUsername = mutableStateOf(prefs.getString("username", "") ?: "")
    val myBio = mutableStateOf(prefs.getString("bio", "") ?: "")
    val myAvatar = mutableStateOf(prefs.getString("avatar", "🤖") ?: "🤖")
    val useMaterialYou = mutableStateOf(prefs.getBoolean("material_you", false))
    val encryptionKey = mutableStateOf(prefs.getString("enc_key", "") ?: "")
    val defaultTTL = mutableStateOf(TTLOption.OFF)
    val isDiscoverable = mutableStateOf(true)

    val nearbyPeers = mutableStateListOf<PeerDevice>()
    val rooms = mutableStateListOf<ChatRoom>()
    val messagesByChat = mutableStateMapOf<String, List<ChatMessage>>()
    val stories = mutableStateListOf<PulseStory>()
    val soundEnabled = mutableStateOf(prefs.getBoolean("sound", true))

    val crypto = CryptoHelper()
    private val bleChunker = BLEChunker()
    private val ecdhPeers = mutableSetOf<String>()
    private val historyFile = File(context.filesDir, "pulse_history.json")
    private val notifManager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    private val bluetoothManager = context.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
    private val adapter: BluetoothAdapter? = bluetoothManager.adapter
    private var gattServer: BluetoothGattServer? = null
    private var messageChar: BluetoothGattCharacteristic? = null
    private val subscribedDevices = mutableSetOf<BluetoothDevice>()
    private val connectedGatts = mutableMapOf<String, BluetoothGatt>()
    private val remoteChars = mutableMapOf<String, BluetoothGattCharacteristic>()

    private val mainHandler = Handler(Looper.getMainLooper())
    private val cleanupRunnable = object : Runnable {
        override fun run() {
            purgeExpiredMessages()
            mainHandler.postDelayed(this, 1000)
        }
    }

    init {
        createNotificationChannel()
        loadHistory()
        syncNfcProfile()
        mainHandler.post(cleanupRunnable)
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel("pulse_messages", "Pulse Messages", NotificationManager.IMPORTANCE_HIGH)
            notifManager.createNotificationChannel(ch)
        }
    }

    private fun showNotification(title: String, body: String) {
        try {
            val notif = NotificationCompat.Builder(context, "pulse_messages")
                .setSmallIcon(android.R.drawable.ic_dialog_email)
                .setContentTitle(title)
                .setContentText(body)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setAutoCancel(true)
                .build()
            notifManager.notify((System.currentTimeMillis() % 10000).toInt(), notif)
        } catch (_: Exception) {}
    }

    private fun saveHistory() {
        try {
            val root = JSONObject()
            val roomsArr = JSONArray()
            rooms.forEach { r ->
                roomsArr.put(JSONObject().apply {
                    put("id", r.id)
                    put("title", r.title)
                    put("avatar", r.avatar)
                    put("isGroup", r.isGroup)
                    put("last", r.lastMessageText)
                })
            }
            root.put("rooms", roomsArr)

            val msgsObj = JSONObject()
            messagesByChat.forEach { (chatId, list) ->
                val arr = JSONArray()
                list.forEach { m ->
                    arr.put(JSONObject().apply {
                        put("id", m.id)
                        put("chatId", m.chatId)
                        put("senderId", m.senderId)
                        put("senderName", m.senderName)
                        put("text", m.text)
                        put("ts", m.timestamp)
                        put("me", m.isFromMe)
                        put("del", m.isDelivered)
                    })
                }
                msgsObj.put(chatId, arr)
            }
            root.put("messages", msgsObj)
            historyFile.writeText(root.toString())
        } catch (_: Exception) {}
    }

    private fun loadHistory() {
        if (!historyFile.exists()) return
        try {
            val root = JSONObject(historyFile.readText())
            val roomsArr = root.optJSONArray("rooms") ?: JSONArray()
            for (i in 0 until roomsArr.length()) {
                val r = roomsArr.getJSONObject(i)
                rooms.add(ChatRoom(r.getString("id"), r.getString("title"), r.optString("avatar", "💬"), r.optBoolean("isGroup"), emptyList(), r.optString("last", "")))
            }
            val msgsObj = root.optJSONObject("messages") ?: JSONObject()
            msgsObj.keys().forEach { chatId ->
                val arr = msgsObj.getJSONArray(chatId)
                val list = mutableListOf<ChatMessage>()
                for (i in 0 until arr.length()) {
                    val m = arr.getJSONObject(i)
                    list.add(ChatMessage(m.getString("id"), chatId, m.getString("senderId"), m.getString("senderName"), m.getString("text"), m.optLong("ts"), m.optBoolean("me"), m.optBoolean("del")))
                }
                messagesByChat[chatId] = list
            }
        } catch (_: Exception) {}
    }

    private fun sendKeyExchange() {
        val kx = JSONObject().apply {
            put("t", "kx")
            put("id", UUID.randomUUID().toString())
            put("from", myId)
            put("name", myName.value)
            put("chat", "global")
            put("body", "")
            put("ttl", 0)
            put("pubKey", crypto.publicKeyBase64)
            put("username", myUsername.value)
            put("bio", myBio.value)
            put("avatar", myAvatar.value)
        }
        sendRawChunked(kx.toString().toByteArray(Charsets.UTF_8))
    }

    fun updateProfile(name: String, avatar: String, username: String = myUsername.value, bio: String = myBio.value) {
        myName.value = name
        myAvatar.value = avatar
        myUsername.value = username
        myBio.value = bio
        prefs.edit().putString("name", name).putString("avatar", avatar).putString("username", username).putString("bio", bio).apply()
        syncNfcProfile()
    }

    fun setMaterialYou(enabled: Boolean) {
        useMaterialYou.value = enabled
        prefs.edit().putBoolean("material_you", enabled).apply()
    }

    fun setEncryptionKey(key: String) {
        encryptionKey.value = key
        prefs.edit().putString("enc_key", key).apply()
    }

    private fun syncNfcProfile() {
        NfcHceService.currentPeerId = myId
        NfcHceService.currentPeerName = myName.value
        NfcHceService.currentAvatar = myAvatar.value
    }

    fun startBle() {
        if (adapter == null || !adapter.isEnabled) return
        startGattServer()
        startAdvertising()
        startScanning()
    }

    fun stopBle() {
        try {
            adapter?.bluetoothLeScanner?.stopScan(scanCallback)
            adapter?.bluetoothLeAdvertiser?.stopAdvertising(advertiseCallback)
            gattServer?.close()
        } catch (_: Exception) {}
    }

    private fun startGattServer() {
        gattServer = bluetoothManager.openGattServer(context, gattServerCallback)
        val service = BluetoothGattService(SERVICE_UUID, BluetoothGattService.SERVICE_TYPE_PRIMARY)
        val char = BluetoothGattCharacteristic(
            CHAR_UUID,
            BluetoothGattCharacteristic.PROPERTY_WRITE or
                BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE or
                BluetoothGattCharacteristic.PROPERTY_NOTIFY,
            BluetoothGattCharacteristic.PERMISSION_WRITE
        )
        char.addDescriptor(
            BluetoothGattDescriptor(
                CCCD_UUID,
                BluetoothGattDescriptor.PERMISSION_READ or BluetoothGattDescriptor.PERMISSION_WRITE
            )
        )
        service.addCharacteristic(char)
        messageChar = char
        gattServer?.addService(service)
    }

    private fun startAdvertising() {
        val advertiser = adapter?.bluetoothLeAdvertiser ?: return
        val settings = AdvertiseSettings.Builder()
            .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
            .setConnectable(true)
            .build()
        val data = AdvertiseData.Builder()
            .setIncludeDeviceName(true)
            .addServiceUuid(ParcelUuid(SERVICE_UUID))
            .build()
        advertiser.startAdvertising(settings, data, advertiseCallback)
    }

    private fun startScanning() {
        val scanner = adapter?.bluetoothLeScanner ?: return
        val settings = ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY).build()
        scanner.startScan(null, settings, scanCallback)
    }

    private val advertiseCallback = object : AdvertiseCallback() {}

    private val scanCallback = object : ScanCallback() {
        override fun onScanResult(callbackType: Int, result: ScanResult) {
            val device = result.device ?: return
            val addr = device.address
            val uuids = result.scanRecord?.serviceUuids.orEmpty()
            val hasPulse = uuids.any { it.uuid == SERVICE_UUID }
            val name = result.scanRecord?.deviceName ?: device.name ?: return
            if (name.isBlank()) return

            mainHandler.post {
                val idx = nearbyPeers.indexOfFirst { it.id == addr }
                if (idx >= 0) {
                    if (hasPulse && !nearbyPeers[idx].hasPulseApp) {
                        nearbyPeers[idx] = nearbyPeers[idx].copy(hasPulseApp = true, avatar = "📱", transportLabel = "Pulse • BLE")
                    }
                } else {
                    nearbyPeers.add(
                        PeerDevice(
                            id = addr,
                            name = name,
                            avatar = if (hasPulse) "📱" else "📶",
                            isConnected = false,
                            transportLabel = if (hasPulse) "Pulse • BLE" else "Bluetooth",
                            hasPulseApp = hasPulse
                        )
                    )
                }
            }
            if (hasPulse && !connectedGatts.containsKey(addr)) {
                val gatt = device.connectGatt(context, false, gattClientCallback)
                connectedGatts[addr] = gatt
            }
        }
    }

    private val gattClientCallback = object : BluetoothGattCallback() {
        override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
            val addr = gatt.device.address
            if (newState == BluetoothProfile.STATE_CONNECTED) {
                gatt.requestMtu(512)
                gatt.discoverServices()
                mainHandler.post {
                    val idx = nearbyPeers.indexOfFirst { it.id == addr }
                    if (idx >= 0) nearbyPeers[idx] = nearbyPeers[idx].copy(isConnected = true)
                }
            } else if (newState == BluetoothProfile.STATE_DISCONNECTED) {
                connectedGatts.remove(addr)
                remoteChars.remove(addr)
                mainHandler.post {
                    val idx = nearbyPeers.indexOfFirst { it.id == addr }
                    if (idx >= 0) nearbyPeers[idx] = nearbyPeers[idx].copy(isConnected = false)
                }
            }
        }

        override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) {
            val service = gatt.getService(SERVICE_UUID) ?: return
            val char = service.getCharacteristic(CHAR_UUID) ?: return
            remoteChars[gatt.device.address] = char
            gatt.setCharacteristicNotification(char, true)
            char.getDescriptor(CCCD_UUID)?.let { desc ->
                desc.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
                gatt.writeDescriptor(desc)
            }
            mainHandler.postDelayed({ sendKeyExchange() }, 400)
        }

        override fun onCharacteristicChanged(gatt: BluetoothGatt, characteristic: BluetoothGattCharacteristic) {
            characteristic.value?.let { frame ->
                bleChunker.receive(frame, gatt.device.address)?.let { assembled ->
                    handleIncomingBytes(assembled, gatt.device.address)
                }
            }
        }
    }

    private val gattServerCallback = object : BluetoothGattServerCallback() {
        override fun onCharacteristicWriteRequest(
            device: BluetoothDevice,
            requestId: Int,
            characteristic: BluetoothGattCharacteristic,
            preparedWrite: Boolean,
            responseNeeded: Boolean,
            offset: Int,
            value: ByteArray?
        ) {
            if (value != null) {
                bleChunker.receive(value, device.address)?.let { assembled ->
                    handleIncomingBytes(assembled, device.address)
                }
            }
            if (responseNeeded) {
                gattServer?.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, 0, null)
            }
        }

        override fun onDescriptorWriteRequest(
            device: BluetoothDevice,
            requestId: Int,
            descriptor: BluetoothGattDescriptor,
            preparedWrite: Boolean,
            responseNeeded: Boolean,
            offset: Int,
            value: ByteArray?
        ) {
            subscribedDevices.add(device)
            if (responseNeeded) {
                gattServer?.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, 0, null)
            }
        }
    }

    // MARK: - Chat & Group Logic

    fun openDirectChat(peer: PeerDevice): ChatRoom {
        rooms.firstOrNull { it.id == peer.id }?.let { return it }
        val room = ChatRoom(id = peer.id, title = peer.name, avatar = peer.avatar)
        rooms.add(0, room)
        return room
    }

    fun addNfcPeer(id: String, name: String, avatar: String): ChatRoom {
        val peer = PeerDevice(id = id, name = name, avatar = avatar, isConnected = false, transportLabel = "NFC")
        if (nearbyPeers.none { it.id == id }) {
            nearbyPeers.add(0, peer)
        }
        return openDirectChat(peer)
    }

    fun createGroup(title: String, members: List<PeerDevice>): ChatRoom {
        val groupId = "grp_${UUID.randomUUID().toString().take(6)}"
        val memberIds = members.map { it.id } + myId
        val room = ChatRoom(
            id = groupId,
            title = title,
            avatar = "👥",
            isGroup = true,
            memberIds = memberIds,
            lastMessageText = "Группа создана"
        )
        rooms.add(0, room)

        val json = JSONObject().apply {
            put("t", "group")
            put("id", UUID.randomUUID().toString())
            put("from", myId)
            put("name", myName.value)
            put("chat", groupId)
            put("body", "Группа «$title» создана")
            put("ttl", 0)
            put("groupTitle", title)
            put("members", JSONArray(memberIds))
        }
        broadcastBytes(json.toString().toByteArray(Charsets.UTF_8))
        return room
    }

    fun deliverOfficialAnnouncement(id: String, text: String) {
        mainHandler.post {
            val cleanUser = myUsername.value.trim().trimStart('@')
            val displayName = if (cleanUser.isNotEmpty()) "@$cleanUser" else myName.value
            val personalized = text.replace("{name}", displayName)
            val chatId = "pulse_official"
            if (rooms.none { it.id == chatId }) {
                rooms.add(0, ChatRoom(id = chatId, title = "Pulse ✓", avatar = "💠", isGroup = false, lastMessageText = personalized))
            }
            appendMessage(
                ChatMessage(
                    id = "ann_$id",
                    chatId = chatId,
                    senderId = chatId,
                    senderName = "Pulse ✓",
                    text = personalized,
                    isFromMe = false,
                    isDelivered = true
                )
            )
            showNotification("Pulse ✓", personalized)
        }
    }

    fun clearAllHistory() {
        rooms.clear()
        messagesByChat.clear()
        saveHistory()
    }

    fun postStory(text: String) {
        val trimmed = text.trim()
        if (trimmed.isEmpty()) return
        val story = PulseStory(authorId = myId, authorName = myName.value, authorAvatar = myAvatar.value, text = trimmed)
        stories.add(0, story)
        val json = JSONObject().apply {
            put("t", "story")
            put("id", story.id)
            put("from", myId)
            put("name", myName.value)
            put("chat", "global")
            put("body", trimmed)
            put("ttl", 86400)
            put("avatar", myAvatar.value)
        }
        broadcastBytes(json.toString().toByteArray(Charsets.UTF_8))
    }

    fun sendPhotoBase64(base64: String, chatId: String) {
        val msgId = UUID.randomUUID().toString()
        appendMessage(ChatMessage(id = msgId, chatId = chatId, senderId = myId, senderName = myName.value, text = "📷 Фото", isFromMe = true, imageBase64 = base64))
        val json = JSONObject().apply {
            put("t", "photo")
            put("id", msgId)
            put("from", myId)
            put("name", myName.value)
            put("chat", chatId)
            put("body", "📷 Фото")
            put("ttl", 0)
            put("imageBase64", base64)
        }
        broadcastBytes(json.toString().toByteArray(Charsets.UTF_8))
    }

    fun clearChat(chatId: String) {
        messagesByChat[chatId] = emptyList()
        val idx = rooms.indexOfFirst { it.id == chatId }
        if (idx >= 0) rooms[idx] = rooms[idx].copy(lastMessageText = "Чат очищен")
    }

    fun sendText(text: String, chatId: String, ttl: TTLOption = defaultTTL.value) {
        val trimmed = text.trim()
        if (trimmed.isEmpty()) return

        val msgId = UUID.randomUUID().toString()
        val exp = if (ttl.seconds > 0) System.currentTimeMillis() + ttl.seconds * 1000L else null
        val msg = ChatMessage(
            id = msgId,
            chatId = chatId,
            senderId = myId,
            senderName = myName.value,
            text = trimmed,
            isFromMe = true,
            isDelivered = false,
            ttlSeconds = ttl.seconds,
            expiresAt = exp
        )
        appendMessage(msg)

        val json = JSONObject().apply {
            put("t", "msg")
            put("id", msgId)
            put("from", myId)
            put("name", myName.value)
            put("chat", chatId)
            put("body", trimmed)
            put("ttl", ttl.seconds)
        }
        broadcastBytes(json.toString().toByteArray(Charsets.UTF_8))
    }

    private fun broadcastBytes(bytes: ByteArray, peerId: String? = null) {
        val payload = crypto.encrypt(bytes, peerId, encryptionKey.value) ?: bytes
        sendRawChunked(payload)
    }

    private fun sendRawChunked(payload: ByteArray) {
        val chunks = bleChunker.split(payload)
        chunks.forEachIndexed { idx, chunk ->
            mainHandler.postDelayed({
                connectedGatts.forEach { (addr, gatt) ->
                    remoteChars[addr]?.let { char ->
                        char.writeType = BluetoothGattCharacteristic.WRITE_TYPE_NO_RESPONSE
                        char.value = chunk
                        gatt.writeCharacteristic(char)
                    }
                }
                messageChar?.let { char ->
                    char.value = chunk
                    subscribedDevices.forEach { dev ->
                        gattServer?.notifyCharacteristicChanged(dev, char, false)
                    }
                }
            }, idx * 25L)
        }
    }

    private fun handleIncomingBytes(bytes: ByteArray, senderKey: String = "peer") {
        val decrypted = crypto.decrypt(bytes, senderKey, encryptionKey.value) ?: bytes
        val str = String(decrypted, Charsets.UTF_8)
        val json = try { JSONObject(str) } catch (_: Exception) { return }
        val type = json.optString("t")
        val id = json.optString("id")
        val from = json.optString("from")
        val name = json.optString("name", "Собеседник")
        val chat = json.optString("chat", "global")
        val body = json.optString("body")
        val ttl = json.optInt("ttl", 0)

        mainHandler.post {
            when (type) {
                "kx" -> {
                    val pub = json.optString("pubKey", "")
                    if (pub.isNotEmpty() && crypto.deriveSharedKey(from, pub)) {
                        val isNew = ecdhPeers.add(from)
                        val idx = nearbyPeers.indexOfFirst { it.id == from }
                        if (idx >= 0) {
                            val u = json.optString("username", "")
                            val b = json.optString("bio", "")
                            val a = json.optString("avatar", "")
                            nearbyPeers[idx] = nearbyPeers[idx].copy(
                                username = if (u.isNotEmpty()) u else nearbyPeers[idx].username,
                                bio = if (b.isNotEmpty()) b else nearbyPeers[idx].bio,
                                avatar = if (a.isNotEmpty()) a else nearbyPeers[idx].avatar
                            )
                        }
                        if (isNew) sendKeyExchange()
                    }
                }
                "ack" -> {
                    messagesByChat.keys.forEach { key ->
                        val list = messagesByChat[key] ?: return@forEach
                        if (list.any { it.id == id }) {
                            messagesByChat[key] = list.map { if (it.id == id) it.copy(isDelivered = true) else it }
                        }
                    }
                }
                "group" -> {
                    if (rooms.none { it.id == chat }) {
                        val title = json.optString("groupTitle", "Группа")
                        rooms.add(0, ChatRoom(id = chat, title = title, avatar = "👥", isGroup = true, lastMessageText = body))
                    }
                }
                "story" -> {
                    if (stories.none { it.id == id }) {
                        stories.add(0, PulseStory(id = id, authorId = from, authorName = name, authorAvatar = json.optString("avatar", "⚡️"), text = body))
                    }
                }
                "msg", "photo", "voice" -> {
                    val targetChat = if (chat == "global" || chat.startsWith("grp_")) chat else from
                    if (targetChat != "global" && rooms.none { it.id == targetChat }) {
                        rooms.add(0, ChatRoom(id = targetChat, title = name, avatar = "💬", isGroup = targetChat.startsWith("grp_"), lastMessageText = body))
                    }
                    val exp = if (ttl > 0) System.currentTimeMillis() + ttl * 1000L else null
                    val imgB64 = json.optString("imageBase64", "").ifEmpty { null }
                    val audB64 = json.optString("audioBase64", "").ifEmpty { null }
                    appendMessage(
                        ChatMessage(
                            id = id,
                            chatId = targetChat,
                            senderId = from,
                            senderName = name,
                            text = body,
                            isFromMe = false,
                            isDelivered = true,
                            ttlSeconds = ttl,
                            expiresAt = exp,
                            imageBase64 = imgB64,
                            audioBase64 = audB64
                        )
                    )
                    if (soundEnabled.value) showNotification(name, body)
                    val ack = JSONObject().apply {
                        put("t", "ack")
                        put("id", id)
                        put("from", myId)
                        put("name", myName.value)
                        put("chat", if (chat == "global") "global" else myId)
                        put("body", "")
                        put("ttl", 0)
                    }
                    broadcastBytes(ack.toString().toByteArray(Charsets.UTF_8))
                }
            }
        }
    }

    private fun appendMessage(msg: ChatMessage) {
        val current = messagesByChat[msg.chatId].orEmpty()
        if (current.none { it.id == msg.id }) {
            messagesByChat[msg.chatId] = current + msg
        }
        val idx = rooms.indexOfFirst { it.id == msg.chatId }
        if (idx >= 0) rooms[idx] = rooms[idx].copy(lastMessageText = msg.text)
        saveHistory()
    }

    private fun purgeExpiredMessages() {
        val now = System.currentTimeMillis()
        messagesByChat.keys.toList().forEach { key ->
            val list = messagesByChat[key] ?: return@forEach
            val filtered = list.filter { it.expiresAt == null || it.expiresAt > now }
            if (filtered.size != list.size) {
                messagesByChat[key] = filtered
            }
        }
    }
}
