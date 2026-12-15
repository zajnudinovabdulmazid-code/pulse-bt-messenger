import Foundation
import SwiftUI

enum TransportType: String, Codable {
    case multipeer = "iPhone • Multipeer"
    case ble = "Android / BLE"
    case nfc = "NFC"

    var icon: String {
        switch self {
        case .multipeer: return "iphone.radiowaves.left.and.right"
        case .ble: return "dot.radiowaves.left.and.right"
        case .nfc: return "wave.3.right"
        }
    }

    var badgeColor: Color {
        switch self {
        case .multipeer: return Color(red: 0.35, green: 0.65, blue: 1.0)
        case .ble: return Color(red: 0.40, green: 0.88, blue: 0.62)
        case .nfc: return Color(red: 0.85, green: 0.55, blue: 1.0)
        }
    }
}

enum DeliveryStatus: String, Codable {
    case sending
    case delivered
}

enum TTLOption: Int, CaseIterable, Identifiable, Codable {
    case off = 0
    case tenSeconds = 10
    case oneMinute = 60
    case fiveMinutes = 300

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .off: return "Выкл"
        case .tenSeconds: return "10 сек"
        case .oneMinute: return "1 мин"
        case .fiveMinutes: return "5 мин"
        }
    }
}

struct PeerDevice: Identifiable, Hashable, Codable {
    let id: String
    var name: String
    var username: String = ""
    var bio: String = ""
    var avatar: String
    var transport: TransportType
    var isConnected: Bool
    var lastSeen: Date
    var hasPulseApp: Bool = true
}

struct ChatMessage: Identifiable, Hashable, Codable {
    let id: String
    let chatId: String
    let senderId: String
    let senderName: String
    let text: String
    let imageData: Data?
    var audioData: Data? = nil
    let timestamp: Date
    let isFromMe: Bool
    var status: DeliveryStatus
    let ttlSeconds: Int
    var expiresAt: Date?
}

struct ChatRoom: Identifiable, Hashable, Codable {
    let id: String
    var title: String
    var avatar: String
    var isGroup: Bool
    var memberIds: [String]
    var lastMessageText: String
    var lastMessageDate: Date
    var supportsPhotos: Bool
}

struct PulseStory: Identifiable, Hashable, Codable {
    let id: String
    let authorId: String
    let authorName: String
    let authorAvatar: String
    let text: String
    let imageData: Data?
    let createdAt: Date
}

struct WirePacket: Codable {
    let t: String          // "msg", "ack", "group", "photo", "voice", "kx", "story"
    let id: String
    let from: String
    let name: String
    let chat: String       // "global", peerId, or groupId
    let body: String
    let ttl: Int
    let groupTitle: String?
    let members: [String]?
    let imageBase64: String?
    var audioBase64: String? = nil
    var pubKey: String? = nil
    var username: String? = nil
    var bio: String? = nil
    var avatar: String? = nil
}
