import SwiftUI

/// Launch screen: the logo spinning on the espresso background.
struct SplashView: View {
    @State private var angle: Double = 0

    private let size: CGFloat = 150

    var body: some View {
        VStack(spacing: 20) {
            LogoMark(size: size)
                .rotationEffect(.degrees(angle))
                .shadow(color: .black.opacity(0.5), radius: 16, y: 6)
            Text("Sonar86")
                .font(.title.bold())
                .foregroundStyle(Theme.cream)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
        .onAppear {
            withAnimation(.linear(duration: 1.5).repeatForever(autoreverses: false)) {
                angle = 360
            }
        }
    }
}

/// The round Sonar86 logo.
struct LogoMark: View {
    let size: CGFloat

    var body: some View {
        if let logo = Self.logo {
            // The logo file is wider than the circle (transparent sides), so crop to the circle
            Image(nsImage: logo)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: size, height: size)
                .clipShape(Circle())
        }
    }

    /// From the .app bundle, or from Support/ when running with `swift run`.
    private static let logo: NSImage? = {
        if let url = Bundle.main.url(forResource: "logo", withExtension: "png") {
            return NSImage(contentsOf: url)
        }
        let source = URL(fileURLWithPath: #filePath)   // …/Sources/Sonar86/Views/SplashView.swift
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Support/logo.png")
        return NSImage(contentsOf: source)
    }()
}
