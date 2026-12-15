import SwiftUI

enum MenuStyleOption: String, CaseIterable, Identifiable {
    case liquidGlass = "liquid_glass"
    case classicBar = "classic_bar"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .liquidGlass: return "Жидкое стекло (iOS 26+)"
        case .classicBar: return "Обычная панель (iOS 16+)"
        }
    }
}

extension Color {
    // MARK: - Telegram Color Tokens (from DESIGN-swiftui.md)
    static let tgAccent             = Color(red: 0.000, green: 0.533, blue: 0.800) // #0088CC
    static let tgAccentLight        = Color(red: 0.251, green: 0.655, blue: 0.890) // #40A7E3
    static let tgBubbleOutgoing     = Color(red: 0.169, green: 0.525, blue: 0.992) // #2B86FD
    static let tgBubbleOutgoingTop  = Color(red: 0.169, green: 0.525, blue: 0.992) // #2B86FD
    static let tgBubbleOutgoingBot  = Color(red: 0.380, green: 0.702, blue: 1.000) // #61B3FF
    static let tgBubbleIncomingDark = Color(red: 0.165, green: 0.165, blue: 0.165) // #2A2A2A

    static let tgCanvasDark         = Color(red: 0.129, green: 0.129, blue: 0.129) // #212121
    static let tgSurface1Dark       = Color(red: 0.110, green: 0.110, blue: 0.110) // #1C1C1C
    static let tgSurface2Dark       = Color(red: 0.173, green: 0.173, blue: 0.180) // #2C2C2E
    static let tgDividerDark        = Color(red: 0.220, green: 0.220, blue: 0.220) // #383838

    static let tgTextPrimaryDark    = Color.white
    static let tgTextSecondaryDark  = Color(red: 0.553, green: 0.557, blue: 0.576) // #8D8E93

    static let tgOnlineGreen        = Color(red: 0.302, green: 0.827, blue: 0.392) // #4DD364
    static let tgDestructive        = Color(red: 0.890, green: 0.333, blue: 0.380) // #E35561
}

enum TgSenderColor: Int, CaseIterable {
    case red, orange, purple, green, teal, blue, pink
    var color: Color {
        switch self {
        case .red:    return Color(red: 0.988, green: 0.361, blue: 0.318)
        case .orange: return Color(red: 0.980, green: 0.475, blue: 0.059)
        case .purple: return Color(red: 0.537, green: 0.365, blue: 0.835)
        case .green:  return Color(red: 0.059, green: 0.698, blue: 0.592)
        case .teal:   return Color(red: 0.000, green: 0.757, blue: 0.651)
        case .blue:   return Color(red: 0.235, green: 0.647, blue: 0.925)
        case .pink:   return Color(red: 1.000, green: 0.322, blue: 0.455)
        }
    }
    static func forSender(_ seed: String) -> Color {
        let hash = seed.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return allCases[abs(hash) % allCases.count].color
    }
}

extension Font {
    static let tgLargeTitle      = Font.system(size: 34, weight: .bold)
    static let tgNavTitle        = Font.system(size: 17, weight: .semibold)
    static let tgContactName     = Font.system(size: 17, weight: .semibold)
    static let tgBubbleBody      = Font.system(size: 17, weight: .regular)
    static let tgGroupSender     = Font.system(size: 14, weight: .semibold)
    static let tgMessagePreview  = Font.system(size: 15, weight: .regular)
    static let tgTimestampList   = Font.system(size: 13, weight: .regular)
    static let tgTimestampBubble = Font.system(size: 11, weight: .regular)
    static let tgTabLabel        = Font.system(size: 10, weight: .medium)
}
