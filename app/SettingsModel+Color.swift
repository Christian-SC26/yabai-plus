import SwiftUI

extension SettingsModel {
    /// A colour that is written as 0xAARRGGBB.
    subscript(color key: String) -> Color {
        get {
            let argb = UInt32(self[text: key].dropFirst(2), radix: 16) ?? 0
            let part = { (shift: UInt32) in Double((argb >> shift) & 0xff) / 255 }
            return Color(.sRGB, red: part(16), green: part(8), blue: part(0), opacity: part(24))
        }
        set {
            let color = newValue.resolve(in: EnvironmentValues())
            let argb = [color.opacity, color.red, color.green, color.blue].reduce(UInt32(0)) { result, part in
                result << 8 | UInt32((min(max(part, 0), 1) * 255).rounded())
            }
            let digits = String(argb, radix: 16)
            self[text: key] = "0x" + String(repeating: "0", count: 8 - digits.count) + digits
        }
    }
}
