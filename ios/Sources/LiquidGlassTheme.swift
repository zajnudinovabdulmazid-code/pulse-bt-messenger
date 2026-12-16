import SwiftUI
import UIKit

// MARK: - Dynamic Color Helper (Adapts Automatically to Dark / Light / System)
private func dynamicColor(dark: UIColor, light: UIColor) -> Color {
    Color(UIColor { trait in
        trait.userInterfaceStyle == .dark ? dark : light
    })
}

// MARK: - Telegram iOS 26 (Adaptive OLED Black + Crisp Light Mode)
extension Color {
    // Primary Brand Accent (Telegram Blue #3390EC)
    static let tgAccent = Color(red: 0.200, green: 0.565, blue: 0.925)
    static let tgAccentLight = dynamicColor(
        dark: UIColor(red: 0.353, green: 0.678, blue: 0.980, alpha: 1),
        light: UIColor(red: 0.000, green: 0.478, blue: 1.000, alpha: 1)
    )

    // Adaptive Canvas & Elevated Cards (Matches approved Figma Light Theme + OLED Dark)
    static let tgCanvasDark = dynamicColor(
        dark: .black,
        light: .white
    )
    static let tgSurface1Dark = dynamicColor(
        dark: UIColor(red: 0.110, green: 0.110, blue: 0.118, alpha: 1), // #1C1C1E
        light: UIColor(red: 0.940, green: 0.945, blue: 0.965, alpha: 1) // #F0F1F6
    )
    static let tgSurface2Dark = dynamicColor(
        dark: UIColor(red: 0.173, green: 0.173, blue: 0.180, alpha: 1), // #2C2C2E
        light: UIColor(red: 0.940, green: 0.945, blue: 0.965, alpha: 1) // #F0F1F6
    )
    static let tgGlassFill = dynamicColor(
        dark: UIColor(white: 0.16, alpha: 0.84),
        light: UIColor(red: 0.940, green: 0.945, blue: 0.965, alpha: 0.95)
    )
    static let tgGlassStroke = dynamicColor(
        dark: UIColor(white: 1.0, alpha: 0.14),
        light: UIColor(white: 0.0, alpha: 0.08)
    )

    // Adaptive Text Hierarchy
    static let tgTextPrimaryDark = dynamicColor(dark: .white, light: .black)
    static let tgTextSecondaryDark = dynamicColor(
        dark: UIColor(red: 0.557, green: 0.557, blue: 0.576, alpha: 1),
        light: UIColor(red: 0.427, green: 0.427, blue: 0.447, alpha: 1)
    )

    // Semantic
    static let tgOnline = Color(red: 0.204, green: 0.780, blue: 0.349)
    static let tgDestructive = Color(red: 1.0, green: 0.271, blue: 0.227)
    static let tgDividerDark = dynamicColor(
        dark: UIColor(white: 0.22, alpha: 0.65),
        light: UIColor(white: 0.0, alpha: 0.10)
    )

    // Chat Bubbles (Adaptive Dark & Light)
    static let tgBubbleOutgoing = dynamicColor(
        dark: UIColor(red: 0.169, green: 0.322, blue: 0.471, alpha: 1), // #2B5278
        light: UIColor(red: 0.200, green: 0.565, blue: 0.925, alpha: 1) // #3390EC
    )
    static let tgBubbleIncoming = dynamicColor(
        dark: UIColor(red: 0.110, green: 0.110, blue: 0.118, alpha: 1), // #1C1C1E
        light: UIColor(red: 0.940, green: 0.945, blue: 0.965, alpha: 1) // #F0F1F6
    )
    static let tgBubbleIncomingText = dynamicColor(dark: .white, light: .black)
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

// MARK: - Liquid Glass Pill & Circle Modifiers (Adaptive Dark & Light)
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
