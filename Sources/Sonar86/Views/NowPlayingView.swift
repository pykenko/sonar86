import SwiftUI

/// Full-window view of the current song: big cover over a blurred copy of it.
struct NowPlayingView: View {
    var onClose: () -> Void

    @Environment(Player.self) private var player

    var body: some View {
        GeometryReader { geometry in
            // Most windows: cover on the left, details on the right. Very tall windows: stacked.
            // (Stacked needs the cover plus ~420 pt for the header, titles and controls.)
            let sideBySide = geometry.size.height < 820
            let coverSize = sideBySide
                ? min(geometry.size.height - 150, geometry.size.width * 0.38, 340)
                : min(geometry.size.width * 0.42, geometry.size.height - 420, 380)

            ZStack {
                background

                VStack(spacing: 0) {
                    header

                    Spacer(minLength: 12)

                    if sideBySide {
                        HStack(spacing: 44) {
                            if let track = player.current {
                                cover(track, size: max(coverSize, 120))
                            }
                            VStack(alignment: .leading, spacing: 0) {
                                titles(alignment: .leading)
                                controls
                                    .padding(.top, 24)
                            }
                            .frame(maxWidth: 420)
                        }
                        .padding(.horizontal, 40)
                    } else {
                        if let track = player.current {
                            cover(track, size: max(coverSize, 120))
                        }
                        titles(alignment: .center)
                            .padding(.top, 28)
                            .padding(.horizontal, 40)
                        controls
                            .frame(maxWidth: 460)
                            .padding(.top, 22)
                            .padding(.horizontal, 40)
                    }

                    Spacer(minLength: 24)
                }
            }
            .animation(.easeInOut(duration: 0.35), value: player.current?.id)
        }
    }

    private var header: some View {
        HStack {
            Button("Close", systemImage: "chevron.down", action: onClose)
                .labelStyle(.iconOnly)
                .font(.title2)
                .buttonStyle(.borderless)
                .keyboardShortcut(.cancelAction)   // Esc
                .help("Close (Esc)")
            Spacer()
            Text("NOW PLAYING")
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            Spacer()
            Color.clear.frame(width: 24, height: 24)   // balances the close button
        }
        .padding(.horizontal, 24)
        .padding(.top, 34)   // below the window's traffic-light buttons
    }

    @ViewBuilder
    private func titles(alignment: HorizontalAlignment) -> some View {
        if let track = player.current {
            VStack(alignment: alignment, spacing: 6) {
                Text(track.title)
                    .font(.title.bold())
                    .lineLimit(2)
                    .multilineTextAlignment(alignment == .center ? .center : .leading)
                Text(track.artist)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .id("title-\(track.id)")
            .transition(.opacity)
        }
    }

    private var controls: some View {
        VStack(spacing: 18) {
            SeekBar()
            TransportControls(large: true)
            VolumeControl()
        }
    }

    private func cover(_ track: Track, size: CGFloat) -> some View {
        Group {
            if let image = ArtworkCache.shared.image(for: track, points: size) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Theme.coverGradient
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.35))
                        .foregroundStyle(Theme.cream.opacity(0.9))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .id(track.id)
        .transition(.opacity)
        .shadow(color: .black.opacity(0.5), radius: 30, y: 14)
        // Shrinks a little while paused, like Apple Music
        .scaleEffect(player.isPlaying ? 1 : 0.88)
        .animation(.spring(response: 0.45, dampingFraction: 0.7), value: player.isPlaying)
    }

    /// The blurred cover fills the window as an overlay, so it never changes the layout.
    /// (As a sibling in a ZStack, a square cover set to .fill grew taller than the window
    /// and pushed the content off the bottom.)
    private var background: some View {
        Theme.background
            .overlay {
                if let track = player.current, let image = ArtworkCache.shared.image(for: track, points: 128) {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .blur(radius: 70)
                        .opacity(0.75)
                        .id(track.id)
                        .transition(.opacity)
                } else {
                    Theme.coverGradient.opacity(0.35)
                }
            }
            .overlay {
                // Darken with the theme color so text stays readable
                LinearGradient(
                    colors: [Theme.background.opacity(0.35), Theme.background.opacity(0.85)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .clipped()
            .ignoresSafeArea()
    }
}
