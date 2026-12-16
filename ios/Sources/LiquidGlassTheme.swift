import SwiftUI

// MARK: - Telegram iOS 26 (Liquid Glass OLED Black) Exact Palette
extension Color {
    // Primary Brand Accent (Telegram Blue #3390EC)
    static let tgAccent = Color(red: 0.200, green: 0.565, blue: 0.925)
    static let tgAccentLight = Color(red: 0.353, green: 0.678, blue: 0.980)

    // OLED Pure Black Canvas & Elevated Cards (#000000 / #1C1C1E / #2C2C2E)
    static let tgCanvasDark = Color.black
    static let tgSurface1Dark = Color(red: 0.110, green: 0.110, blue: 0.118) // #1C1C1E
    static let tgSurface2Dark = Color(red: 0.173, green: 0.173, blue: 0.180) // #2C2C2E
    static let tgGlassFill = Color(white: 0.16, opacity: 0.82)
    static let tgGlassStroke = Color.white.opacity(0.14)

    // Light Theme Fallbacks
    static let tgCanvasLight = Color(red: 0.949, green: 0.949, blue: 0.969)
    static let tgSurface1Light = Color.white
    static let tgSurface2Light = Color(red: 0.933, green: 0.933, blue: 0.941)

    // Text Hierarchy
    static let tgTextPrimaryDark = Color.white
    static let tgTextSecondaryDark = Color(red: 0.557, green: 0.557, blue: 0.576) // #8E8E93
    static let tgTextPrimaryLight = Color.black
    static let tgTextSecondaryLight = Color(red: 0.557, green: 0.557, blue: 0.576)

    // Semantic
    static let tgOnline = Color(red: 0.204, green: 0.780, blue: 0.349)
    static let tgDestructive = Color(red: 1.0, green: 0.271, blue: 0.227) // #FF453A
    static let tgDividerDark = Color(white: 0.22, opacity: 0.65)

    // Chat Bubbles (Telegram iOS Dark)
    static let tgBubbleOutgoing = Color(red: 0.169, green: 0.322, blue: 0.471) // #2B5278
    static let tgBubbleIncoming = Color(red: 0.110, green: 0.110, blue: 0.118) // #1C1C1E
}

// MARK: - Typography
extension Font {
    static let tgNavTitle = Font.system(size: 17, weight: .semibold)
    static let tgChatTitle = Font.system(size: 16, weight: .semibold)
    static let tgChatPreview = Font.system(size: 15, weight: .regular)
    static let tgBubbleBody = Font.system(size: 16, weight: .regular)
    static let tgTimestampList = Font.system(size: 13, weight: .regular)
    static let tgTimestampBubble = Font.system(size: 11, weight: .regular)
    static let tgTabLabel = Font.system(size: 10, weight: .medium)
}

// MARK: - Liquid Glass Pill & Circle Modifiers (iOS 26 Telegram Style)
struct TgGlassPill: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Color.tgGlassFill, in: Capsule())
            .overlay(Capsule().stroke(Color.tgGlassStroke, lineWidth: 0.6))
    }
}

struct TgGlassCircle: ViewModifier {
    var size: CGFloat = 40
    func body(content: Content) -> some View {
        content
            .frame(width: size, height: size)
            .background(Color.tgGlassFill, in: Circle())
            .overlay(Circle().stroke(Color.tgGlassStroke, lineWidth: 0.6))
    }
}

extension View {
    func tgGlassPill() -> some View { modifier(TgGlassPill()) }
    func tgGlassCircle(size: CGFloat = 40) -> some View { modifier(TgGlassCircle(size: size)) }
}

// MARK: - Menu Style Preference
enum MenuStyleOption: String, CaseIterable, Identifiable {
    case liquidGlass = "liquidGlass"
    case classic = "classic"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .liquidGlass: return "Liquid Glass (iOS 26)"
        case .classic: return "Классическая панель"
        }
    }
}

// MARK: - Pulse Background Helper
struct PulseBackground: View {
    var body: some View {
        Color.tgCanvasDark.ignoresSafeArea()
    }
}
