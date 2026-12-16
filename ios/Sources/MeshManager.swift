import Foundation
import SwiftUI
import MultipeerConnectivity
import CoreBluetooth

final class MeshManager: NSObject, ObservableObject {
    static let serviceType = "pulse-bt"
    static let bleServiceUUID = CBUUID(string: "A1B2C3D4-E5F6-47A8-9B0C-1D2E3F4A5B6C")
    static let bleCharUUID = CBUUID(string: "A1B2C3D4-E5F6-47A8-9B0C-1D2E3F4A5B6D")

    @Published var myId: String
    @Published var myName: String {
        didSet { UserDefaults.standard.set(myName, forKey: "pulse_name") }
    }
    @Published var myUsername: String {
        didSet { UserDefaults.standard.set(myUsername, forKey: "pulse_username") }
    }
    @Published var extraUsernames: [String] {
        didSet { UserDefaults.standard.set(extraUsernames, forKey: "pulse_extra_usernames") }
    }
    @Published var myBio: String {
        didSet { UserDefaults.standard.set(myBio, forKey: "pulse_bio") }
    }
    @Published var myAvatar: String {
        didSet { UserDefaults.standard.set(myAvatar, forKey: "pulse_avatar") }
    }
    @Published var myAvatarPhotoData: Data? {
        didSet { UserDefaults.standard.set(myAvatarPhotoData, forKey: "pulse_avatar_photo") }
    }
    @Published var defaultTTL: TTLOption = .off
    @Published var soundEnabled: Bool {
        didSet { UserDefaults.standard.set(soundEnabled, forKey: "pulse_sound") }
    }
    @Published var hapticsEnabled: Bool {
        didSet { UserDefaults.standard.set(hapticsEnabled, forKey: "pulse_haptics") }
    }
    @Published var photoQuality: Int { // 0 = Эконом (BLE), 1 = Стандарт, 2 = Высокое
        didSet { UserDefaults.standard.set(photoQuality, forKey: "pulse_photo_quality") }
    }
    @Published var encryptionKey: String {
        didSet { UserDefaults.standard.set(encryptionKey, forKey: "pulse_enc_key") }
    }
    @Published var isDiscoverable: Bool = true {
        didSet { updateDiscoveryState() }
    }

    @Published var nearbyPeers: [PeerDevice] = []
    @Published var rooms: [ChatRoom] = []
    @Published var messagesByChat: [String: [ChatMessage]] = [:]
    @Published var stories: [PulseStory] = []
    @Published var ecdhPeerIds: Set<String> = []

    let crypto = CryptoHelper()
    let voiceAndNotify = VoiceAndNotifyManager()
    let onlineRelay = OnlineRelayManager()
    private let bleChunker = BLEChunker()

    private struct PersistedStore: Codable {
        let rooms: [ChatRoom]
        let messages: [String: [ChatMessage]]
    }

    private var storeURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("pulse_history.json")
    }

    // Multipeer
    private var mcPeerID: MCPeerID!
    private var mcSession: MCSession!
    private var mcAdvertiser: MCNearbyServiceAdvertiser!
    private var mcBrowser: MCNearbyServiceBrowser!
    private var mcPeersById: [String: MCPeerID] = [:]

    // CoreBluetooth
    private var centralManager: CBCentralManager!
    private var peripheralManager: CBPeripheralManager!
    private var bleCharacteristic: CBMutableCharacteristic?
    private var discoveredPeripherals: [UUID: CBPeripheral] = [:]
    private var connectedBLEChars: [UUID: CBCharacteristic] = [:]
    private var subscribedCentrals: [CBCentral] = []

    private var cleanupTimer: Timer?

    override init() {
        let savedId = UserDefaults.standard.string(forKey: "pulse_id") ?? UUID().uuidString.prefix(8).lowercased()
        UserDefaults.standard.set(savedId, forKey: "pulse_id")
        self.myId = String(savedId)
        self.myName = UserDefaults.standard.string(forKey: "pulse_name") ?? UIDevice.current.name
        self.myUsername = UserDefaults.standard.string(forKey: "pulse_username") ?? ""
        self.extraUsernames = UserDefaults.standard.stringArray(forKey: "pulse_extra_usernames") ?? []
        self.myBio = UserDefaults.standard.string(forKey: "pulse_bio") ?? ""
        self.myAvatar = UserDefaults.standard.string(forKey: "pulse_avatar") ?? "⚡️"
        self.myAvatarPhotoData = UserDefaults.standard.data(forKey: "pulse_avatar_photo")
        self.soundEnabled = UserDefaults.standard.object(forKey: "pulse_sound") as? Bool ?? true
        self.hapticsEnabled = UserDefaults.standard.object(forKey: "pulse_haptics") as? Bool ?? true
        self.photoQuality = UserDefaults.standard.object(forKey: "pulse_photo_quality") as? Int ?? 1
        self.encryptionKey = UserDefaults.standard.string(forKey: "pulse_enc_key") ?? ""

        super.init()

        loadHistory()
        setupOnlineRelay()
        setupMultipeer()
        setupBLE()
        startCleanupTimer()
    }

    private func setupOnlineRelay() {
        onlineRelay.onMessageReceived = { [weak self] id, fromUser, body in
            guard let self = self else { return }
            let deliverMessage: (String, Data?, Data?) -> Void = { plainText, imgData, audData in
                let chatId = "online_\(fromUser)"
                if !self.rooms.contains(where: { $0.id == chatId }) {
                    self.rooms.insert(
                        ChatRoom(id: chatId, title: "@\(fromUser)", avatar: "🌐", isGroup: false, memberIds: [chatId], lastMessageText: plainText, lastMessageDate: Date(), supportsPhotos: true),
                        at: 0
                    )
                }
                let msg = ChatMessage(
                    id: id,
                    chatId: chatId,
                    senderId: chatId,
                    senderName: "@\(fromUser)",
                    text: plainText,
                    imageData: imgData,
                    audioData: audData,
                    timestamp: Date(),
                    isFromMe: false,
                    status: .delivered,
                    ttlSeconds: 0,
                    expiresAt: nil
                )
                self.appendMessage(msg)
                self.voiceAndNotify.sendLocalNotification(title: "@\(fromUser)", body: plainText)
            }

            let withPeerKey: (@escaping () -> Void) -> Void = { done in
                if self.crypto.hasECDHKey(for: fromUser) {
                    done()
                } else {
                    self.onlineRelay.fetchUserProfile(username: fromUser) { prof in
                        if let pk = prof?.public_key, !pk.isEmpty {
                            _ = self.crypto.deriveSharedKey(peerId: fromUser, remotePublicKeyBase64: pk)
                        }
                        done()
                    }
                }
            }

            if body.hasPrefix("E2E_VOICE:") {
                let b64 = String(body.dropFirst("E2E_VOICE:".count))
                withPeerKey {
                    if let cipher = Data(base64Encoded: b64),
                       let rawAudio = self.crypto.decrypt(cipher, peerId: fromUser, passphrase: "") {
                        deliverMessage("Голосовое сообщение", nil, rawAudio)
                    } else {
                        deliverMessage("🔒 Зашифрованное голосовое", nil, nil)
                    }
                }
            } else if body.hasPrefix("E2E_PHOTO:") {
                let b64 = String(body.dropFirst("E2E_PHOTO:".count))
                withPeerKey {
                    if let cipher = Data(base64Encoded: b64),
                       let rawImg = self.crypto.decrypt(cipher, peerId: fromUser, passphrase: "") {
                        deliverMessage("Фото", rawImg, nil)
                    } else {
                        deliverMessage("🔒 Зашифрованное фото", nil, nil)
                    }
                }
            } else if body.hasPrefix("E2E:") {
                let b64 = String(body.dropFirst(4))
                withPeerKey {
                    if let cipher = Data(base64Encoded: b64),
                       let plain = self.crypto.decrypt(cipher, peerId: fromUser, passphrase: ""),
                       let str = String(data: plain, encoding: .utf8) {
                        deliverMessage(str, nil, nil)
                    } else {
                        deliverMessage("🔒 Зашифрованное сообщение", nil, nil)
                    }
                }
            } else {
                deliverMessage(body, nil, nil)
            }
        }
        onlineRelay.onAckReceived = { [weak self] id, delivered in
            if delivered {
                self?.markDelivered(messageId: id, chatId: "")
            }
        }
        if !myUsername.isEmpty {
            onlineRelay.connect(username: myUsername)
        }
    }

    func openOnlineChat(username: String) -> ChatRoom {
        let clean = username.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).lowercased()
        let chatId = "online_\(clean)"
        if let existing = rooms.first(where: { $0.id == chatId }) {
            return existing
        }
        let room = ChatRoom(
            id: chatId,
            title: "@\(clean)",
            avatar: "🌐",
            isGroup: false,
            memberIds: [chatId],
            lastMessageText: "Онлайн-чат через сервер Pulse",
            lastMessageDate: Date(),
            supportsPhotos: false
        )
        rooms.insert(room, at: 0)
        saveHistory()
        return room
    }

    private func loadHistory() {
        guard let data = try? Data(contentsOf: storeURL),
              let store = try? JSONDecoder().decode(PersistedStore.self, from: data) else { return }
        self.rooms = store.rooms
        self.messagesByChat = store.messages
    }

    private func saveHistory() {
        let store = PersistedStore(rooms: rooms, messages: messagesByChat)
        if let data = try? JSONEncoder().encode(store) {
            try? data.write(to: storeURL, options: .atomic)
        }
    }

    func sendKeyExchange() {
        let kx = WirePacket(
            t: "kx",
            id: UUID().uuidString,
            from: myId,
            name: myName,
            chat: "global",
            body: "",
            ttl: 0,
            groupTitle: nil,
            members: nil,
            imageBase64: nil,
            audioBase64: nil,
            pubKey: crypto.publicKeyBase64,
            username: myUsername,
            bio: myBio,
            avatar: myAvatar
        )
        // Key exchange packet is sent unencrypted so peers can derive the ECDH key
        guard let raw = try? JSONEncoder().encode(kx) else { return }
        if !mcSession.connectedPeers.isEmpty {
            try? mcSession.send(raw, toPeers: mcSession.connectedPeers, with: .reliable)
        }
        sendRawOverBLE(raw)
    }

    private func setupMultipeer() {
        mcPeerID = MCPeerID(displayName: "\(myName)|\(myId)")
        mcSession = MCSession(peer: mcPeerID, securityIdentity: nil, encryptionPreference: .required)
        mcSession.delegate = self

        mcAdvertiser = MCNearbyServiceAdvertiser(
            peer: mcPeerID,
            discoveryInfo: ["id": myId, "avatar": myAvatar],
            serviceType: Self.serviceType
        )
        mcAdvertiser.delegate = self

        mcBrowser = MCNearbyServiceBrowser(peer: mcPeerID, serviceType: Self.serviceType)
        mcBrowser.delegate = self

        if isDiscoverable {
            mcAdvertiser.startAdvertisingPeer()
            mcBrowser.startBrowsingForPeers()
        }
    }

    private func setupBLE() {
        centralManager = CBCentralManager(delegate: self, queue: .main)
        peripheralManager = CBPeripheralManager(delegate: self, queue: .main)
    }

    private func updateDiscoveryState() {
        if isDiscoverable {
            mcAdvertiser.startAdvertisingPeer()
            mcBrowser.startBrowsingForPeers()
            if centralManager.state == .poweredOn {
                centralManager.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
            }
            if peripheralManager.state == .poweredOn {
                startBLEAdvertising()
            }
        } else {
            mcAdvertiser.stopAdvertisingPeer()
            mcBrowser.stopBrowsingForPeers()
            centralManager.stopScan()
            peripheralManager.stopAdvertising()
        }
    }

    private func startBLEAdvertising() {
        peripheralManager.startAdvertising([
            CBAdvertisementDataServiceUUIDsKey: [Self.bleServiceUUID],
            CBAdvertisementDataLocalNameKey: myName
        ])
    }

    private func startCleanupTimer() {
        cleanupTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.purgeExpiredMessages()
        }
    }

    private func purgeExpiredMessages() {
        let now = Date()
        for (chatId, list) in messagesByChat {
            let filtered = list.filter { msg in
                if let exp = msg.expiresAt {
                    return exp > now
                }
                return true
            }
            if filtered.count != list.count {
                messagesByChat[chatId] = filtered
            }
        }
    }

    // MARK: - Rooms & Peers

    func openDirectChat(with peer: PeerDevice) -> ChatRoom {
        if let existing = rooms.first(where: { $0.id == peer.id }) {
            return existing
        }
        let room = ChatRoom(
            id: peer.id,
            title: peer.name,
            avatar: peer.avatar,
            isGroup: false,
            memberIds: [peer.id],
            lastMessageText: "Начните общение",
            lastMessageDate: Date(),
            supportsPhotos: true
        )
        rooms.insert(room, at: 0)
        return room
    }

    func addNFCPeer(id: String, name: String, avatar: String) {
        if !nearbyPeers.contains(where: { $0.id == id }) {
            nearbyPeers.insert(
                PeerDevice(id: id, name: name, avatar: avatar, transport: .nfc, isConnected: false, lastSeen: Date()),
                at: 0
            )
        }
        _ = openDirectChat(with: PeerDevice(id: id, name: name, avatar: avatar, transport: .nfc, isConnected: false, lastSeen: Date()))
    }

    func createGroup(title: String, members: [PeerDevice]) -> ChatRoom {
        let groupId = "grp_\(UUID().uuidString.prefix(6).lowercased())"
        let memberIds = members.map { $0.id } + [myId]
        let room = ChatRoom(
            id: groupId,
            title: title,
            avatar: "👥",
            isGroup: true,
            memberIds: memberIds,
            lastMessageText: "Группа создана",
            lastMessageDate: Date(),
            supportsPhotos: members.allSatisfy { $0.transport == .multipeer }
        )
        rooms.insert(room, at: 0)

        let packet = WirePacket(
            t: "group",
            id: UUID().uuidString,
            from: myId,
            name: myName,
            chat: groupId,
            body: "Группа «\(title)» создана",
            ttl: 0,
            groupTitle: title,
            members: memberIds,
            imageBase64: nil
        )
        broadcastPacket(packet)
        return room
    }

    func clearChat(chatId: String) {
        messagesByChat[chatId] = []
        if let idx = rooms.firstIndex(where: { $0.id == chatId }) {
            rooms[idx].lastMessageText = "Чат очищен"
        }
        saveHistory()
    }

    func deliverOfficialAnnouncement(id: String, text: String) {
        let displayName = myUsername.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).isEmpty
            ? myName
            : "@\(myUsername.trimmingCharacters(in: CharacterSet(charactersIn: "@ ")))"
        let personalized = text.replacingOccurrences(of: "{name}", with: displayName)
        let chatId = "pulse_official"
        if !rooms.contains(where: { $0.id == chatId }) {
            rooms.insert(
                ChatRoom(id: chatId, title: "Pulse ✓", avatar: "💠", isGroup: false, memberIds: [], lastMessageText: personalized, lastMessageDate: Date(), supportsPhotos: false),
                at: 0
            )
        }
        let msg = ChatMessage(
            id: "ann_\(id)",
            chatId: chatId,
            senderId: chatId,
            senderName: "Pulse ✓",
            text: personalized,
            imageData: nil,
            timestamp: Date(),
            isFromMe: false,
            status: .delivered,
            ttlSeconds: 0,
            expiresAt: nil
        )
        appendMessage(msg)
        voiceAndNotify.sendLocalNotification(title: "Pulse ✓", body: personalized)
    }

    func deleteRoom(chatId: String) {
        rooms.removeAll { $0.id == chatId }
        messagesByChat.removeValue(forKey: chatId)
        saveHistory()
    }

    func sendVoice(_ audioData: Data, in chatId: String, ttl: TTLOption? = nil) {
        let activeTTL = (ttl ?? defaultTTL).rawValue
        let msgId = UUID().uuidString
        let expiresAt = activeTTL > 0 ? Date().addingTimeInterval(TimeInterval(activeTTL)) : nil

        let msg = ChatMessage(
            id: msgId,
            chatId: chatId,
            senderId: myId,
            senderName: myName,
            text: "🎤 Голосовое сообщение",
            imageData: nil,
            audioData: audioData,
            timestamp: Date(),
            isFromMe: true,
            status: .sending,
            ttlSeconds: activeTTL,
            expiresAt: expiresAt
        )
        appendMessage(msg)

        if chatId.hasPrefix("online_") {
            let targetUser = String(chatId.dropFirst("online_".count))
            let sendEncVoice: () -> Void = {
                if self.crypto.hasECDHKey(for: targetUser),
                   let cipher = self.crypto.encrypt(audioData, peerId: targetUser, passphrase: "") {
                    self.onlineRelay.sendMessage(id: msgId, toUsername: targetUser, text: "E2E_VOICE:" + cipher.base64EncodedString())
                } else if let cipher = self.crypto.encrypt(audioData, peerId: nil, passphrase: "") {
                    self.onlineRelay.sendMessage(id: msgId, toUsername: targetUser, text: "E2E_VOICE:" + cipher.base64EncodedString())
                }
            }
            if crypto.hasECDHKey(for: targetUser) {
                sendEncVoice()
            } else {
                onlineRelay.fetchUserProfile(username: targetUser) { [weak self] prof in
                    if let pk = prof?.public_key, !pk.isEmpty {
                        _ = self?.crypto.deriveSharedKey(peerId: targetUser, remotePublicKeyBase64: pk)
                    }
                    sendEncVoice()
                }
            }
            return
        }

        let packet = WirePacket(
            t: "voice",
            id: msgId,
            from: myId,
            name: myName,
            chat: chatId,
            body: "🎤 Голосовое сообщение",
            ttl: activeTTL,
            groupTitle: nil,
            members: nil,
            imageBase64: nil,
            audioBase64: audioData.base64EncodedString()
        )
        sendOverMultipeer(packet)
        if audioData.count <= 26000 {
            sendOverBLE(packet)
        }
    }

    // MARK: - Sending Messages

    func sendText(_ text: String, in chatId: String, ttl: TTLOption? = nil) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let activeTTL = (ttl ?? defaultTTL).rawValue
        let msgId = UUID().uuidString
        let expiresAt = activeTTL > 0 ? Date().addingTimeInterval(TimeInterval(activeTTL)) : nil

        let msg = ChatMessage(
            id: msgId,
            chatId: chatId,
            senderId: myId,
            senderName: myName,
            text: trimmed,
            imageData: nil,
            timestamp: Date(),
            isFromMe: true,
            status: .sending,
            ttlSeconds: activeTTL,
            expiresAt: expiresAt
        )
        appendMessage(msg)

        if chatId.hasPrefix("online_") {
            let targetUser = String(chatId.dropFirst("online_".count))
            let sendEncrypted: () -> Void = {
                if self.crypto.hasECDHKey(for: targetUser),
                   let cipher = self.crypto.encrypt(Data(trimmed.utf8), peerId: targetUser, passphrase: "") {
                    self.onlineRelay.sendMessage(id: msgId, toUsername: targetUser, text: "E2E:" + cipher.base64EncodedString())
                } else {
                    self.onlineRelay.sendMessage(id: msgId, toUsername: targetUser, text: trimmed)
                }
            }
            if crypto.hasECDHKey(for: targetUser) {
                sendEncrypted()
            } else {
                onlineRelay.fetchUserProfile(username: targetUser) { [weak self] prof in
                    if let pk = prof?.public_key, !pk.isEmpty {
                        _ = self?.crypto.deriveSharedKey(peerId: targetUser, remotePublicKeyBase64: pk)
                    }
                    sendEncrypted()
                }
            }
            return
        }

        let packet = WirePacket(
            t: "msg",
            id: msgId,
            from: myId,
            name: myName,
            chat: chatId,
            body: trimmed,
            ttl: activeTTL,
            groupTitle: nil,
            members: nil,
            imageBase64: nil
        )
        broadcastPacket(packet)
    }

    func exportHistoryData() -> Data? {
        let store = PersistedStore(rooms: rooms, messages: messagesByChat)
        return try? JSONEncoder().encode(store)
    }

    func importHistoryData(_ data: Data) {
        guard let store = try? JSONDecoder().decode(PersistedStore.self, from: data) else { return }
        self.rooms = store.rooms
        self.messagesByChat = store.messages
        saveHistory()
    }

    func clearAllHistory() {
        rooms.removeAll()
        messagesByChat.removeAll()
        saveHistory()
    }

    func compressImage(_ data: Data, forBLE: Bool = false) -> Data {
        guard let img = UIImage(data: data) else { return data }
        let maxDim: CGFloat = forBLE ? 320 : (photoQuality == 0 ? 480 : (photoQuality == 1 ? 800 : 1280))
        let quality: CGFloat = forBLE ? 0.35 : (photoQuality == 0 ? 0.45 : (photoQuality == 1 ? 0.65 : 0.85))
        let scale = min(1.0, maxDim / max(img.size.width, img.size.height))
        let newSize = CGSize(width: img.size.width * scale, height: img.size.height * scale)
        UIGraphicsBeginImageContextWithOptions(newSize, true, 1.0)
        img.draw(in: CGRect(origin: .zero, size: newSize))
        let resized = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return resized?.jpegData(compressionQuality: quality) ?? data
    }

    func postStory(text: String, imageData: Data? = nil) {
        let compressed = imageData.map { compressImage($0, forBLE: false) }
        let story = PulseStory(
            id: UUID().uuidString,
            authorId: myId,
            authorName: myName,
            authorAvatar: myAvatar,
            text: text,
            imageData: compressed,
            createdAt: Date()
        )
        stories.insert(story, at: 0)

        let packet = WirePacket(
            t: "story",
            id: story.id,
            from: myId,
            name: myName,
            chat: "global",
            body: text,
            ttl: 86400,
            groupTitle: nil,
            members: nil,
            imageBase64: compressed?.base64EncodedString(),
            audioBase64: nil,
            pubKey: nil,
            username: myUsername,
            bio: nil,
            avatar: myAvatar
        )
        sendOverMultipeer(packet)
        if compressed == nil {
            sendOverBLE(packet)
        }
    }

    func sendPhoto(_ imageData: Data, in chatId: String, ttl: TTLOption? = nil) {
        let compressed = compressImage(imageData, forBLE: false)
        let activeTTL = (ttl ?? defaultTTL).rawValue
        let msgId = UUID().uuidString
        let expiresAt = activeTTL > 0 ? Date().addingTimeInterval(TimeInterval(activeTTL)) : nil

        let msg = ChatMessage(
            id: msgId,
            chatId: chatId,
            senderId: myId,
            senderName: myName,
            text: "📷 Фото",
            imageData: compressed,
            timestamp: Date(),
            isFromMe: true,
            status: .sending,
            ttlSeconds: activeTTL,
            expiresAt: expiresAt
        )
        appendMessage(msg)

        if chatId.hasPrefix("online_") {
            let targetUser = String(chatId.dropFirst("online_".count))
            let sendEncPhoto: () -> Void = {
                if self.crypto.hasECDHKey(for: targetUser),
                   let cipher = self.crypto.encrypt(compressed, peerId: targetUser, passphrase: "") {
                    self.onlineRelay.sendMessage(id: msgId, toUsername: targetUser, text: "E2E_PHOTO:" + cipher.base64EncodedString())
                } else if let cipher = self.crypto.encrypt(compressed, peerId: nil, passphrase: "") {
                    self.onlineRelay.sendMessage(id: msgId, toUsername: targetUser, text: "E2E_PHOTO:" + cipher.base64EncodedString())
                }
            }
            if crypto.hasECDHKey(for: targetUser) {
                sendEncPhoto()
            } else {
                onlineRelay.fetchUserProfile(username: targetUser) { [weak self] prof in
                    if let pk = prof?.public_key, !pk.isEmpty {
                        _ = self?.crypto.deriveSharedKey(peerId: targetUser, remotePublicKeyBase64: pk)
                    }
                    sendEncPhoto()
                }
            }
            return
        }

        let packet = WirePacket(
            t: "photo",
            id: msgId,
            from: myId,
            name: myName,
            chat: chatId,
            body: "📷 Фото",
            ttl: activeTTL,
            groupTitle: nil,
            members: nil,
            imageBase64: compressed.base64EncodedString()
        )
        sendOverMultipeer(packet)

        // Also send ultra-compressed thumbnail over BLE for iPhone <-> Android
        let bleCompressed = compressImage(imageData, forBLE: true)
        if bleCompressed.count <= 28000 {
            let blePacket = WirePacket(
                t: "photo",
                id: msgId,
                from: myId,
                name: myName,
                chat: chatId,
                body: "📷 Фото",
                ttl: activeTTL,
                groupTitle: nil,
                members: nil,
                imageBase64: bleCompressed.base64EncodedString()
            )
            sendOverBLE(blePacket)
        }
    }

    private func broadcastPacket(_ packet: WirePacket) {
        sendOverMultipeer(packet)
        sendOverBLE(packet)
    }

    private func sendOverMultipeer(_ packet: WirePacket) {
        guard !mcSession.connectedPeers.isEmpty,
              let raw = try? JSONEncoder().encode(packet),
              let encrypted = crypto.encrypt(raw, peerId: packet.chat, passphrase: encryptionKey) else { return }
        try? mcSession.send(encrypted, toPeers: mcSession.connectedPeers, with: .reliable)
    }

    private func sendOverBLE(_ packet: WirePacket) {
        guard let raw = try? JSONEncoder().encode(packet),
              raw.count <= 36000,
              let encrypted = crypto.encrypt(raw, peerId: packet.chat, passphrase: encryptionKey) else { return }
        sendRawOverBLE(encrypted)
    }

    private func sendRawOverBLE(_ payload: Data) {
        let chunks = bleChunker.split(payload)
        for chunk in chunks {
            for (uuid, char) in connectedBLEChars {
                if let peripheral = discoveredPeripherals[uuid], peripheral.state == .connected {
                    peripheral.writeValue(chunk, for: char, type: .withoutResponse)
                }
            }
            if let char = bleCharacteristic, !subscribedCentrals.isEmpty {
                peripheralManager.updateValue(chunk, for: char, onSubscribedCentrals: subscribedCentrals)
            }
        }
    }

    private func handleIncomingData(_ data: Data, fromPeerKey: String = "peer") {
        let decrypted = crypto.decrypt(data, peerId: fromPeerKey, passphrase: encryptionKey) ?? data
        guard let packet = try? JSONDecoder().decode(WirePacket.self, from: decrypted) else { return }
        DispatchQueue.main.async {
            switch packet.t {
            case "kx":
                if let pub = packet.pubKey, self.crypto.deriveSharedKey(peerId: packet.from, remotePublicKeyBase64: pub) {
                    let isNew = !self.ecdhPeerIds.contains(packet.from)
                    self.ecdhPeerIds.insert(packet.from)
                    if let idx = self.nearbyPeers.firstIndex(where: { $0.id == packet.from }) {
                        if let u = packet.username, !u.isEmpty { self.nearbyPeers[idx].username = u }
                        if let b = packet.bio, !b.isEmpty { self.nearbyPeers[idx].bio = b }
                        if let a = packet.avatar, !a.isEmpty { self.nearbyPeers[idx].avatar = a }
                    }
                    if isNew { self.sendKeyExchange() }
                }
            case "story":
                if !self.stories.contains(where: { $0.id == packet.id }) {
                    let imgData = packet.imageBase64.flatMap { Data(base64Encoded: $0) }
                    let s = PulseStory(
                        id: packet.id,
                        authorId: packet.from,
                        authorName: packet.name,
                        authorAvatar: packet.avatar ?? "⚡️",
                        text: packet.body,
                        imageData: imgData,
                        createdAt: Date()
                    )
                    self.stories.insert(s, at: 0)
                }
            case "ack":
                self.markDelivered(messageId: packet.id, chatId: packet.chat)
            case "group":
                if !self.rooms.contains(where: { $0.id == packet.chat }) {
                    let room = ChatRoom(
                        id: packet.chat,
                        title: packet.groupTitle ?? "Группа",
                        avatar: "👥",
                        isGroup: true,
                        memberIds: packet.members ?? [],
                        lastMessageText: packet.body,
                        lastMessageDate: Date(),
                        supportsPhotos: true
                    )
                    self.rooms.insert(room, at: 0)
                    self.saveHistory()
                }
            case "msg", "photo", "voice":
                let targetChatId: String
                if packet.chat == "global" || packet.chat.hasPrefix("grp_") {
                    targetChatId = packet.chat
                } else {
                    targetChatId = packet.from
                }

                if targetChatId != "global" && !self.rooms.contains(where: { $0.id == targetChatId }) {
                    let room = ChatRoom(
                        id: targetChatId,
                        title: packet.name,
                        avatar: "💬",
                        isGroup: targetChatId.hasPrefix("grp_"),
                        memberIds: [packet.from],
                        lastMessageText: packet.body,
                        lastMessageDate: Date(),
                        supportsPhotos: packet.t == "photo" || packet.t == "voice"
                    )
                    self.rooms.insert(room, at: 0)
                }

                let imgData = packet.imageBase64.flatMap { Data(base64Encoded: $0) }
                let audData = packet.audioBase64.flatMap { Data(base64Encoded: $0) }
                let expiresAt = packet.ttl > 0 ? Date().addingTimeInterval(TimeInterval(packet.ttl)) : nil
                let msg = ChatMessage(
                    id: packet.id,
                    chatId: targetChatId,
                    senderId: packet.from,
                    senderName: packet.name,
                    text: packet.body,
                    imageData: imgData,
                    audioData: audData,
                    timestamp: Date(),
                    isFromMe: false,
                    status: .delivered,
                    ttlSeconds: packet.ttl,
                    expiresAt: expiresAt
                )
                self.appendMessage(msg)
                self.voiceAndNotify.sendLocalNotification(title: packet.name, body: packet.body)

                // Send delivery receipt
                let ack = WirePacket(
                    t: "ack",
                    id: packet.id,
                    from: self.myId,
                    name: self.myName,
                    chat: packet.chat == "global" ? "global" : self.myId,
                    body: "",
                    ttl: 0,
                    groupTitle: nil,
                    members: nil,
                    imageBase64: nil
                )
                self.broadcastPacket(ack)
            default:
                break
            }
        }
    }

    private func appendMessage(_ msg: ChatMessage) {
        var list = messagesByChat[msg.chatId] ?? []
        if !list.contains(where: { $0.id == msg.id }) {
            list.append(msg)
            messagesByChat[msg.chatId] = list
        }
        if let idx = rooms.firstIndex(where: { $0.id == msg.chatId }) {
            rooms[idx].lastMessageText = msg.text
            rooms[idx].lastMessageDate = msg.timestamp
        }
        saveHistory()
    }

    private func markDelivered(messageId: String, chatId: String) {
        for key in messagesByChat.keys {
            if let idx = messagesByChat[key]?.firstIndex(where: { $0.id == messageId }) {
                messagesByChat[key]?[idx].status = .delivered
            }
        }
    }

    private func upsertPeer(id: String, name: String, avatar: String, transport: TransportType, connected: Bool, hasPulseApp: Bool = true) {
        DispatchQueue.main.async {
            if let idx = self.nearbyPeers.firstIndex(where: { $0.id == id }) {
                self.nearbyPeers[idx].name = name
                self.nearbyPeers[idx].isConnected = connected
                self.nearbyPeers[idx].lastSeen = Date()
                if hasPulseApp { self.nearbyPeers[idx].hasPulseApp = true }
            } else {
                self.nearbyPeers.append(
                    PeerDevice(id: id, name: name, avatar: avatar, transport: transport, isConnected: connected, lastSeen: Date(), hasPulseApp: hasPulseApp)
                )
            }
        }
    }
}

// MARK: - MultipeerConnectivity Delegates
extension MeshManager: MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        let parts = peerID.displayName.split(separator: "|")
        let name = parts.first.map(String.init) ?? peerID.displayName
        let id = parts.count > 1 ? String(parts[1]) : peerID.displayName
        upsertPeer(id: id, name: name, avatar: "📱", transport: .multipeer, connected: state == .connected)
        if state == .connected {
            sendKeyExchange()
        }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        let parts = peerID.displayName.split(separator: "|")
        let id = parts.count > 1 ? String(parts[1]) : peerID.displayName
        handleIncomingData(data, fromPeerKey: id)
    }

    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        invitationHandler(true, mcSession)
    }

    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        let id = info?["id"] ?? peerID.displayName
        let avatar = info?["avatar"] ?? "📱"
        let name = peerID.displayName.split(separator: "|").first.map(String.init) ?? peerID.displayName
        mcPeersById[id] = peerID
        upsertPeer(id: id, name: name, avatar: avatar, transport: .multipeer, connected: false)
        browser.invitePeer(peerID, to: mcSession, withContext: nil, timeout: 10)
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}
}

// MARK: - CoreBluetooth Delegates
extension MeshManager: CBCentralManagerDelegate, CBPeripheralDelegate, CBPeripheralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn && isDiscoverable {
            central.scanForPeripherals(withServices: nil, options: nil)
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let advertisedServices = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []
        let hasPulse = advertisedServices.contains(Self.bleServiceUUID)
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name
        guard let displayName = name, !displayName.isEmpty else { return }

        if hasPulse {
            discoveredPeripherals[peripheral.identifier] = peripheral
            upsertPeer(id: peripheral.identifier.uuidString, name: displayName, avatar: "🤖", transport: .ble, connected: false, hasPulseApp: true)
            peripheral.delegate = self
            central.connect(peripheral, options: nil)
        } else {
            upsertPeer(id: peripheral.identifier.uuidString, name: displayName, avatar: "📶", transport: .ble, connected: false, hasPulseApp: false)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        upsertPeer(id: peripheral.identifier.uuidString, name: peripheral.name ?? "Android BLE", avatar: "🤖", transport: .ble, connected: true)
        peripheral.discoverServices([Self.bleServiceUUID])
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = peripheral.services else { return }
        for service in services where service.uuid == Self.bleServiceUUID {
            peripheral.discoverCharacteristics([Self.bleCharUUID], for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let chars = service.characteristics else { return }
        for char in chars where char.uuid == Self.bleCharUUID {
            connectedBLEChars[peripheral.identifier] = char
            peripheral.setNotifyValue(true, for: char)
            sendKeyExchange()
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        if let data = characteristic.value,
           let assembled = bleChunker.receive(data, from: peripheral.identifier.uuidString) {
            handleIncomingData(assembled, fromPeerKey: peripheral.identifier.uuidString)
        }
    }

    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        guard peripheral.state == .poweredOn else { return }
        let char = CBMutableCharacteristic(
            type: Self.bleCharUUID,
            properties: [.write, .writeWithoutResponse, .notify],
            value: nil,
            permissions: [.writeable]
        )
        let service = CBMutableService(type: Self.bleServiceUUID, primary: true)
        service.characteristics = [char]
        bleCharacteristic = char
        peripheral.add(service)
        if isDiscoverable {
            startBLEAdvertising()
        }
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didSubscribeTo characteristic: CBCharacteristic) {
        if !subscribedCentrals.contains(where: { $0.identifier == central.identifier }) {
            subscribedCentrals.append(central)
        }
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        for req in requests {
            if let data = req.value,
               let assembled = bleChunker.receive(data, from: req.central.identifier.uuidString) {
                handleIncomingData(assembled, fromPeerKey: req.central.identifier.uuidString)
            }
            peripheral.respond(to: req, withResult: .success)
        }
    }
}
