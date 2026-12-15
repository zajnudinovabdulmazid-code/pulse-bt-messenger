package com.pulsebt.android

import android.annotation.SuppressLint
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
import org.json.JSONArray
import org.json.JSONObject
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
    val myAvatar = mutableStateOf(prefs.getString("avatar", "🤖") ?: "🤖")
    val useMaterialYou = mutableStateOf(prefs.getBoolean("material_you", false))
    val encryptionKey = mutableStateOf(prefs.getString("enc_key", "") ?: "")
    val defaultTTL = mutableStateOf(TTLOption.OFF)
    val isDiscoverable = mutableStateOf(true)

    val nearbyPeers = mutableStateListOf<PeerDevice>()
    val rooms = mutableStateListOf<ChatRoom>()
    val messagesByChat = mutableStateMapOf<String, List<ChatMessage>>()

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
        syncNfcProfile()
        mainHandler.post(cleanupRunnable)
    }

    fun updateProfile(name: String, avatar: String) {
        myName.value = name
        myAvatar.value = avatar
        prefs.edit().putString("name", name).putString("avatar", avatar).apply()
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
        }

        override fun onCharacteristicChanged(gatt: BluetoothGatt, characteristic: BluetoothGattCharacteristic) {
            characteristic.value?.let { handleIncomingBytes(it) }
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
                handleIncomingBytes(value)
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

    private fun broadcastBytes(bytes: ByteArray) {
        val payload = CryptoHelper.encrypt(bytes, encryptionKey.value) ?: bytes
        connectedGatts.forEach { (addr, gatt) ->
            remoteChars[addr]?.let { char ->
                char.value = payload
                gatt.writeCharacteristic(char)
            }
        }
        messageChar?.let { char ->
            char.value = payload
            subscribedDevices.forEach { dev ->
                gattServer?.notifyCharacteristicChanged(dev, char, false)
            }
        }
    }

    private fun handleIncomingBytes(bytes: ByteArray) {
        val decrypted = CryptoHelper.decrypt(bytes, encryptionKey.value) ?: bytes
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
                "msg" -> {
                    val targetChat = if (chat == "global" || chat.startsWith("grp_")) chat else from
                    if (targetChat != "global" && rooms.none { it.id == targetChat }) {
                        rooms.add(0, ChatRoom(id = targetChat, title = name, avatar = "💬", isGroup = targetChat.startsWith("grp_"), lastMessageText = body))
                    }
                    val exp = if (ttl > 0) System.currentTimeMillis() + ttl * 1000L else null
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
                            expiresAt = exp
                        )
                    )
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
