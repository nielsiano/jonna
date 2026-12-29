import SwiftUI

/// Soft pastel per power zone, cool to warm: recovery sky, endurance sage, tempo butter,
/// threshold apricot, then rose deepening towards red for the hardest efforts.
/// Pastels on dark backgrounds; slightly deeper tones on light ones so bars stay visible.
enum ZonePalette {
    private static let pastel: [UInt32] = [0xC4D9EE, 0xCBE1C4, 0xEDE2AE, 0xF4CDB3, 0xF1BDC1, 0xE9A3A6, 0xE08C8F]
    private static let deep: [UInt32] = [0x86A8CC, 0x8DB37F, 0xCDB255, 0xDC9064, 0xD46F78, 0xC4565C, 0xAF4045]

    /// `zone` is 1...7 (Coggan).
    static func color(zone: Int, dark: Bool) -> Color {
        let i = min(6, max(0, zone - 1))
        return Color(hex: dark ? pastel[i] : deep[i])
    }

    /// Colour for an intensity given as a fraction of FTP.
    static func color(intensity: Double, dark: Bool) -> Color {
        color(zone: PowerMath.zone(watts: Int((intensity * 1000).rounded()), ftp: 1000), dark: dark)
    }
}
