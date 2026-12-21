import SwiftUI

enum Page: String, Hashable, CaseIterable, Identifiable {
    case library = "Library"
    case save = "Save from YouTube"

    var id: Self { self }

    var icon: String {
        switch self {
        case .library: "music.note.list"
        case .save: "arrow.down.circle"
        }
    }
}

struct ContentView: View {
    @Environment(Downloader.self) private var downloader
    @State private var page: Page? = .library

    var body: some View {
        VStack(spacing: 0) {
            NavigationSplitView {
                List(Page.allCases, selection: $page) { page in
                    Label(page.rawValue, systemImage: page.icon)
                        .badge(page == .save && downloader.isBusy ? Text("…") : nil)
                }
                .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 240)
            } detail: {
                switch page ?? .library {
                case .library: LibraryView()
                case .save: SaveView()
                }
            }
            Divider()
            PlayerBar()
        }
    }
}
