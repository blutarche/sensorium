import Foundation

/// One colour from `docs/design-system.md`: the dark `#RRGGBB` and the light
/// `#RRGGBB`. This file is the only code that writes those pairs. The host,
/// the viewer and the Linux host read them from here, and
/// `Scripts/check-design-tokens.py` fails when a palette types a hex of its
/// own or a pair here disagrees with the doc.
public struct DesignTokenPair: Equatable, Sendable {
    public let dark: UInt32
    public let light: UInt32

    public init(dark: UInt32, light: UInt32) {
        self.dark = dark
        self.light = light
    }
}

/// Every opaque token in `docs/design-system.md`, in the doc's own order.
public enum DesignTokens {
    public static let bg = DesignTokenPair(dark: 0x0A0A0C, light: 0xF4F4F6)
    public static let bg2 = DesignTokenPair(dark: 0x121216, light: 0xFFFFFF)
    public static let bg3 = DesignTokenPair(dark: 0x1A1A20, light: 0xEAEAED)
    public static let bg4 = DesignTokenPair(dark: 0x24242C, light: 0xDCDCE0)

    public static let chromeBg = DesignTokenPair(dark: 0x07070A, light: 0xEDEDF0)
    public static let chromeBg2 = DesignTokenPair(dark: 0x0E0E14, light: 0xE4E4E8)
    public static let chromeBgHover = DesignTokenPair(dark: 0x14141A, light: 0xDDDDE2)
    public static let chromeBorder = DesignTokenPair(dark: 0x18181E, light: 0xD4D4D9)
    public static let chromeBorder2 = DesignTokenPair(dark: 0x1F1F26, light: 0xDDDDE2)
    public static let chromeInk = DesignTokenPair(dark: 0xE8E5DE, light: 0x0A0A0C)
    public static let chromeInk2 = DesignTokenPair(dark: 0xC8C5BD, light: 0x18181D)
    public static let chromeMuted = DesignTokenPair(dark: 0x8A8A92, light: 0x5E5E66)
    public static let chromeMuted2 = DesignTokenPair(dark: 0x5A5A63, light: 0x8C8C94)

    public static let line = DesignTokenPair(dark: 0x24242C, light: 0xDDDDE2)
    public static let line2 = DesignTokenPair(dark: 0x34343F, light: 0xBFBFC6)
    public static let lineHi = DesignTokenPair(dark: 0x43434F, light: 0x8E8E96)

    public static let ink = DesignTokenPair(dark: 0xF2EFEA, light: 0x0A0A0C)
    public static let ink2 = DesignTokenPair(dark: 0xC8C5BD, light: 0x18181D)
    public static let muted = DesignTokenPair(dark: 0x8C8C94, light: 0x4A4A52)
    public static let muted2 = DesignTokenPair(dark: 0x5A5A63, light: 0x6C6C74)
    public static let muted3 = DesignTokenPair(dark: 0x3A3A44, light: 0x9C9CA4)

    public static let accent = DesignTokenPair(dark: 0x7C70F5, light: 0x5C51D0)
    public static let accentHi = DesignTokenPair(dark: 0x9088F8, light: 0x5047B8)
    public static let accentDeep = DesignTokenPair(dark: 0x5A4FC0, light: 0x3F356E)

    public static let accent2 = DesignTokenPair(dark: 0xF0A8D0, light: 0xC87AAA)
    public static let accent2Hi = DesignTokenPair(dark: 0xF5BFE0, light: 0xD48FBA)
    public static let accent2Deep = DesignTokenPair(dark: 0xC87AAA, light: 0xA05E88)

    public static let ok = DesignTokenPair(dark: 0x6FBE83, light: 0x267340)
    public static let bad = DesignTokenPair(dark: 0xE26F5C, light: 0xB93A26)
    public static let info = DesignTokenPair(dark: 0x8EE0E8, light: 0x157383)
    public static let warn = DesignTokenPair(dark: 0xE0B85D, light: 0x8F6000)
}
