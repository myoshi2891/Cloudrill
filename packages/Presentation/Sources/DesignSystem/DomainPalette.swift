import SwiftUI

/// sRGB values shared by rendering and contrast verification.
public struct PaletteRGB: Hashable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    init(hex: UInt32) {
        red = Double((hex >> 16) & 255) / 255
        green = Double((hex >> 8) & 255) / 255
        blue = Double(hex & 255) / 255
    }

    public var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: 1) }
}

public struct DomainStyle: Hashable, Sendable {
    public let light: PaletteRGB
    public let dark: PaletteRGB
    public let symbol: String

    public func foreground(for scheme: ColorScheme) -> Color {
        (scheme == .dark ? dark : light).color
    }
}

public enum DomainPalette {
    private static let light: [UInt32] = [0x164E9C, 0x006653, 0x713AA6, 0x923818, 0x9D2457, 0x505900]
    private static let dark: [UInt32] = [0x9EC5FF, 0x76DCC2, 0xD6B3FF, 0xFFB699, 0xFFA8CC, 0xD8DE86]
    private static let symbols = ["●", "▲", "■", "◆", "★", "⬟"]

    /// Uses definition order, not a hard-coded exam domain ID. Negative input maps to the first domain.
    public static func style(forDomainAt index: Int) -> DomainStyle {
        let index = max(0, index), cycle = index / light.count
        let symbol = cycle < symbols.count ? symbols[cycle] : "\(cycle + 1)"
        return DomainStyle(light: PaletteRGB(hex: light[index % light.count]),
                           dark: PaletteRGB(hex: dark[index % dark.count]), symbol: symbol)
    }

    public static func color(forDomainAt index: Int, scheme: ColorScheme) -> Color {
        style(forDomainAt: index).foreground(for: scheme)
    }
}

/// ライトとダークで別の値を持つ色。値はコントラストの検証にも使う。
public struct SchemeColor: Hashable, Sendable {
    public let light: PaletteRGB
    public let dark: PaletteRGB

    public func color(for scheme: ColorScheme) -> Color { (scheme == .dark ? dark : light).color }
}

public enum StudyColors {
    // Domain badges use these opaque surfaces so their contrast is independent of the parent view.
    public static func surface(for scheme: ColorScheme) -> Color { scheme == .dark ? .black : .white }
    public static func result(isCorrect: Bool, scheme: ColorScheme) -> Color {
        DomainPalette.color(forDomainAt: isCorrect ? 1 : 4, scheme: scheme)
    }
    /// ボタン・リンクの色(.tint)。システム標準の青は白い背景で 4.5:1 に届かない(P4-S18 の監査)。
    public static let accent = SchemeColor(light: PaletteRGB(hex: 0x005EC2), dark: PaletteRGB(hex: 0x4DA3FF))
    /// アクセントカラーで塗ったボタン(.borderedProminent)の文字。ダークの明るい塗りには白ではなく黒を使う。
    public static let onAccent = SchemeColor(light: PaletteRGB(hex: 0xFFFFFF), dark: PaletteRGB(hex: 0x000000))
    /// 補助的な文字とセクション見出し。システムの .secondary と見出しの灰色は 4.5:1 に届かない。
    public static let secondaryText = SchemeColor(light: PaletteRGB(hex: 0x6C6C70), dark: PaletteRGB(hex: 0xA1A1A6))
}

public extension View {
    /// アプリ全体のアクセントカラー。アプリのルートと、画面を単独で表示するスナップショットで使う。
    func studyTint() -> some View { modifier(StudyTint()) }
    /// 配色(ライト／ダーク)に合わせて文字の色を決める。
    func studyForeground(_ color: SchemeColor) -> some View { modifier(StudyForeground(color: color)) }
    /// アクセントカラーで塗ったボタン(.borderedProminent)の文字。無効のときはシステムの表示に任せる。
    func studyOnAccentLabel() -> some View { modifier(StudyOnAccentLabel()) }
}

private struct StudyOnAccentLabel: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled
    func body(content: Content) -> some View {
        if isEnabled { content.foregroundStyle(StudyColors.onAccent.color(for: scheme)) } else { content }
    }
}

private struct StudyTint: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View { content.tint(StudyColors.accent.color(for: scheme)) }
}

private struct StudyForeground: ViewModifier {
    let color: SchemeColor
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View { content.foregroundStyle(color.color(for: scheme)) }
}
