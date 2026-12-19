import AppKit

/// Resolves the font family and weight from project.json. Missing fonts fall back to the system font,
/// monospaced for mono families, so a Mac without Geist still shows evenly spaced digits.
enum BlockFont {
    static func resolve(family: String?, weight: String?, size: CGFloat) -> NSFont {
        let nsWeight = Self.weight(weight)
        if let family, !family.isEmpty {
            // Matching by face name first: matching by weight trait alone picks e.g. ExtraLight for Light.
            let byFace = NSFontDescriptor(fontAttributes: [.family: family, .face: face(weight)])
            let byWeight = NSFontDescriptor(fontAttributes: [
                .family: family,
                .traits: [NSFontDescriptor.TraitKey.weight: nsWeight],
            ])
            for descriptor in [byFace, byWeight] {
                // NSFont(descriptor:) substitutes another family when the requested one is missing.
                if let font = NSFont(descriptor: descriptor, size: size), font.familyName == family {
                    return font
                }
            }
            if family.localizedCaseInsensitiveContains("mono") {
                return .monospacedSystemFont(ofSize: size, weight: nsWeight)
            }
        }
        return .systemFont(ofSize: size, weight: nsWeight)
    }

    private static func face(_ name: String?) -> String {
        switch name?.lowercased() {
        case "light": "Light"
        case "medium": "Medium"
        case "semibold": "SemiBold"
        case "bold": "Bold"
        default: "Regular"
        }
    }

    private static func weight(_ name: String?) -> NSFont.Weight {
        switch name?.lowercased() {
        case "light": .light
        case "medium": .medium
        case "semibold": .semibold
        case "bold": .bold
        default: .regular
        }
    }
}
