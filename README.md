<div align="center">

<img src="Support/logo.png" alt="Sonar86 logo" width="150">

# Sonar86

**A native macOS music player for your own library, with YouTube saving, playlists, listening history and Discord Rich Presence.**

<img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-231915?logo=apple&logoColor=F8EFDF">
<img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-D75229?logo=swift&logoColor=white">
<img alt="SwiftUI" src="https://img.shields.io/badge/UI-SwiftUI-7D351F">
<img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-F8EFDF">

<br><br>

<img src="docs/screenshots/songs.png" alt="Sonar86 song library" width="900">

</div>

## Why Sonar86?

Sonar86 plays music you keep on your own Mac. There is no account, no subscription and no streaming: songs are ordinary audio files in `~/Music/Sonar86`, so they stay yours. Paste a YouTube link to save a song, organize everything into playlists, and see what you listen to most.

It's a small, fast, fully native app (Swift, SwiftUI and AVFoundation, under 4 MB) that fits in with macOS: media keys, Control Center and a dark espresso-and-orange look of its own.

## Screenshots

| Playlists | A playlist |
|---|---|
| ![Playlists](docs/screenshots/playlists.png) | ![Playlist page](docs/screenshots/playlist.png) |
| **Now Playing** | **Listening history** |
| ![Now Playing](docs/screenshots/nowplaying.jpg) | ![History](docs/screenshots/history.png) |

<sub>Screenshots use a demo library of made-up songs.</sub>

## Features

**🎵 Library**
- Plays m4a, mp3, aac, wav, aiff, flac and caf files from `~/Music/Sonar86`
- Add songs with the **+** button or by dragging files into the window
- Search, rename songs (updates the title inside the file too), Show in Finder

**▶️ Playback**
- Shuffle, repeat all / repeat one, and an **Up Next** queue (Play Next, Add to Queue)
- **Now Playing** view: a big cover over a blurred background
- Picks up where you left off: last song, position and queue
- Media keys, Control Center and keyboard shortcuts

**⬇️ Save from YouTube**
- Paste one or more links; they download one after another in a queue
- Saved as m4a with title, artist and cover art
- Shows each video's license and warns about content that isn't Creative Commons

**📂 Playlists**
- A home page of playlist cards with covers
- Your own cover picture, or an automatic 2×2 grid of the songs' art
- Reorder by dragging, play or shuffle a whole playlist

**🕘 Listening history**
- **Recently Played**, grouped by day
- **Most Played** for all time, the last 30 days or the last 7 days
- A song counts after 30 seconds of listening

**🧩 Extensions**
- Optional add-ons that run separately from the player
- **Discord Rich Presence**: "Listening to Sonar86" with the song, artist, progress and cover

## Keyboard shortcuts

| Shortcut | Action |
|---|---|
| `Space` | Play / pause |
| `⌘ →` / `⌘ ←` | Next / previous song |
| `⌘ ↑` / `⌘ ↓` | Volume up / down |
| `Esc` | Close Now Playing |
| `⌘ ,` | Settings |
| Double-click a song | Play it |
| `Delete` (in a playlist) | Remove the selected songs from the playlist |

## Installation

There are no prebuilt releases: you build Sonar86 yourself, which takes a couple of minutes.

**Requirements**
- macOS 14 (Sonoma) or later
- Swift 6: Xcode, or just the Command Line Tools (`xcode-select --install`)
- [Homebrew](https://brew.sh), for the YouTube downloader

**Steps**

1. Install the tools Sonar86 uses to save from YouTube:
   ```sh
   brew install yt-dlp ffmpeg
   ```
2. Clone and build:
   ```sh
   git clone <this repo>
   cd sonar86
   ./scripts/build-app.sh
   ```
3. Install it:
   ```sh
   cp -R build/Sonar86.app /Applications/
   ```

To update later, pull the latest code, run `./scripts/build-app.sh` again and replace the app in Applications. Your songs, playlists and history are kept.

For development, run it with `swift run`, or open `Package.swift` in Xcode and press ⌘R.

## Where your data lives

| What | Where |
|---|---|
| Songs | `~/Music/Sonar86` (any supported audio file you put there shows up) |
| Playlists, playlist covers, listening history | `~/Library/Application Support/Sonar86` |
| Settings (volume, shuffle, repeat, last song) | the app's preferences (`io.github.sonar86`) |

Nothing is uploaded anywhere. The only exception is the optional Discord extension, which sends the song's title, artist and YouTube thumbnail address to your Discord app while it's on. Deleting or reinstalling Sonar86 doesn't touch your data.

## Extensions

Extensions are optional add-ons that run as separate programs. Turn them on in **Sonar86 → Settings… → Extensions**.

### Discord Rich Presence

Shows what you're playing on your Discord profile: **Listening to Sonar86**, with the title, artist, a progress bar and the song's picture. Songs saved from YouTube show their video thumbnail; other songs show the Sonar86 logo. It clears when you pause.

Turn it on in **Settings → Extensions → Discord Rich Presence**. That's all: the Application ID is already set to Sonar86's own Discord app. The Discord app must be running.

To show a different name or picture, create your own application in the [Discord Developer Portal](https://discord.com/developers/applications) and paste its Application ID in **Settings → Extensions**. Upload the picture under **Rich Presence → Art Assets** with the name `logo`.

The extension's code is in `Extensions/DiscordPresence/`.

### Writing an extension

Sonar86 posts a macOS distributed notification named `io.github.sonar86.nowPlaying` whenever the song, play state or position changes. Its `userInfo` contains `title`, `artist`, `duration`, `position` (seconds), `isPlaying` and, for songs saved from YouTube, `artworkURL` (the video's public thumbnail). When nothing is playing it only contains `isPlaying: false`. Post `io.github.sonar86.requestNowPlaying` to get the current state right away.

## Troubleshooting

**Downloads from YouTube suddenly fail.** YouTube changes often and yt-dlp needs to keep up. Update it with `brew upgrade yt-dlp`.

**"yt-dlp not found" or "ffmpeg not found".** Install them with `brew install yt-dlp ffmpeg`. Sonar86 looks in `/opt/homebrew/bin`, `/usr/local/bin` and `~/.local/bin`.

**Discord doesn't show what I'm playing.** Make sure the Discord desktop app is open, the extension is on in Settings (its status should say *Connected to Discord*), and Discord's **Settings → Activity Privacy → Share your detected activities with others** is enabled.

**A song I added doesn't appear.** Check that it's a supported format (m4a, mp3, aac, wav, aiff, flac, caf), then click **Reload** on the Songs page.

## Project structure

```
Sources/Sonar86/
  Sonar86App.swift        app entry point, window and Settings
  Player.swift            playback, queue, shuffle/repeat, media keys, history counting
  Library.swift           reads ~/Music/Sonar86, adding and renaming songs
  Downloader.swift        YouTube download queue (yt-dlp)
  Playlists.swift         playlists and their covers
  History.swift           listening history
  ArtworkCache.swift      decodes cover art once, at the size it's shown
  Extensions.swift        starts and stops extensions
  Theme.swift             colors taken from the logo
  Views/                  SwiftUI screens (Songs, Playlists, History, Now Playing…)
Extensions/DiscordPresence/  the Discord Rich Presence extension
Support/                  Info.plist, app icon and logo
scripts/build-app.sh      builds Sonar86.app
```

## Contributing

Issues and pull requests are welcome. Build with `swift build` (or `./scripts/build-app.sh` for the full app) and keep changes focused: one feature or fix per pull request.

<details>
<summary><strong>Copyright & responsible use</strong></summary>

<br>

Sonar86 is a personal project and is not affiliated with YouTube or Google.

Most music on YouTube is copyrighted, and downloading it without permission can break copyright law and YouTube's Terms of Service. **Only save content you have the right to download**, for example:

- your own uploads and recordings
- videos marked **Creative Commons** on YouTube
- public domain music
- music whose creator clearly allows downloading

To help with this, the app shows a copyright notice before the first save. It also shows the license YouTube lists for each saved video and warns when a video isn't Creative Commons. It cannot verify who owns the rights, so you are responsible for what you download. Don't share or sell anything you save.

</details>

## License

MIT. See [LICENSE](LICENSE).
