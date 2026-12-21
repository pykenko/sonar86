import SwiftUI

/// Shown once, before the Save page can be used, and again from the "Learn more" link.
struct CopyrightNotice: View {
    var onAccept: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Respect copyright", systemImage: "c.circle")
                .font(.title2.bold())

            Text("Most music on YouTube is copyrighted. Downloading it without permission can break copyright law and YouTube's Terms of Service. You are responsible for what you save.")
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 8) {
                Text("Generally OK to save:").font(.headline)
                Point(ok: true, "Your own uploads and recordings")
                Point(ok: true, "Videos marked Creative Commons on YouTube")
                Point(ok: true, "Public domain music")
                Point(ok: true, "Music whose creator clearly allows downloading")
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Not OK:").font(.headline)
                Point(ok: false, "Official songs and music videos from artists or labels")
                Point(ok: false, "Re-uploads of copyrighted music")
                Point(ok: false, "Sharing or selling anything you saved")
            }

            Text("Sonar86 shows the license YouTube lists for each video it saves, but it can't verify who owns the rights.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let onAccept {
                HStack {
                    Spacer()
                    Button("I understand", action: onAccept)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                }
            }
        }
        .padding(24)
        .frame(maxWidth: 520)
    }

    private struct Point: View {
        let ok: Bool
        let text: String

        init(ok: Bool, _ text: String) {
            self.ok = ok
            self.text = text
        }

        var body: some View {
            Label {
                Text(text)
            } icon: {
                Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .foregroundStyle(ok ? .green : .red)
            }
        }
    }
}

/// Small badge showing what license a saved video had.
struct LicenseBadge: View {
    let item: Downloader.SavedItem

    var body: some View {
        if item.isCreativeCommons {
            Label("Creative Commons", systemImage: "checkmark.seal.fill")
                .foregroundStyle(.green)
                .help(item.license ?? "")
        } else {
            Label("Standard license", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .help("YouTube lists this video under its standard license. Make sure you have permission to keep it.")
        }
    }
}
