import SwiftUI

/// Colors taken from the Sonar86 logo.
enum Theme {
    /// Espresso: the logo's disc
    static let background = Color(hex: 0x231915)
    /// A step lighter, for the sidebar, player bar and cards
    static let surface = Color(hex: 0x2E221D)
    /// Cream: the logo's lettering and rings
    static let cream = Color(hex: 0xF8EFDF)
    /// Burnt orange: the logo's accent arc
    static let accent = Color(hex: 0xD75229)
    /// Darker orange from the arc's shading
    static let accentDark = Color(hex: 0x7D351F)

    static let coverGradient = LinearGradient(
        colors: [accent, accentDark],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

extension View {
    /// Espresso background for a list or table instead of the system one.
    func themedList() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(Theme.background)
    }
}

/// Speaker icon next to the song that's playing.
/// Kept still on purpose: an animated icon redraws every frame and made scrolling the song list lag.
struct NowPlayingIndicator: View {
    let isPlaying: Bool

    var body: some View {
        Image(systemName: isPlaying ? "speaker.wave.2.fill" : "speaker.fill")
            .foregroundStyle(Theme.accent)
            .help(isPlaying ? "Playing" : "Paused")
    }
}
