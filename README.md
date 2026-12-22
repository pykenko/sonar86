<p align="center"><img src="Support/logo.png" alt="Sonar86 logo" width="160"></p>

# Sonar86

A small native macOS music player written in Swift / SwiftUI.
Paste a YouTube link and it saves the audio to your library using [yt-dlp](https://github.com/yt-dlp/yt-dlp).

## Features

- Plays local audio (m4a, mp3, aac, wav, aiff, flac) from `~/Music/Sonar86`
- Add songs from your Mac with the **+** button or by dragging files into the window (they are moved into `~/Music/Sonar86`)
- Save songs from YouTube links (downloaded as m4a with title, artist and cover art). Paste several links and they download one after another in a queue
- Playlists home page: a grid of your playlists with their cover and name
- Playlists with a name and cover picture: pick songs from your library, reorder by dragging, play or shuffle
- Rename songs (right-click → Rename…): updates the title inside the file and the file name
- Shuffle, repeat (all / one) and an Up Next queue (right-click → Play Next / Add to Queue)
- Keyboard shortcuts: Space play/pause, ⌘← / ⌘→ previous / next, ⌘↑ / ⌘↓ volume
- Remembers the last song and position when you reopen the app
- Now Playing view: click the cover in the player bar for a big cover over a blurred background (Esc to close)
- Listening history: Recently Played (by day) and Most Played (all time, 30 days, 7 days). A song counts as played after 30 seconds of listening
- Optional Discord Rich Presence extension ("Listening to Sonar86")
- Media keys and Control Center "Now Playing" support
- Search, double-click to play, next / previous, seeking

## Requirements

- macOS 14 (Sonoma) or later
- Swift 6 toolchain: Xcode **or** just the Command Line Tools (`xcode-select --install`)
- [Homebrew](https://brew.sh) packages for downloading:

```sh
brew install yt-dlp ffmpeg
```

## Build

There are no prebuilt releases — build it yourself:

```sh
git clone <this repo>
cd sonar86
./scripts/build-app.sh
open build/Sonar86.app
```

Drag `build/Sonar86.app` into `/Applications` to keep it.

For development you can also run it directly with `swift run`, or open `Package.swift` in Xcode and press ⌘R.

## Extensions

Extensions are optional add-ons that run as separate programs. Turn them on in **Sonar86 → Settings… → Extensions**.

### Discord Rich Presence

Shows the song you're playing on your Discord profile ("Listening to Sonar86", with the title, artist, a progress bar and the song's picture). Songs saved from YouTube show their video thumbnail; other songs show the Sonar86 logo. It clears when you pause.

Turn it on in **Settings → Extensions → Discord Rich Presence**. That's all: the Application ID is already set to Sonar86's own Discord app, so there's nothing to set up. The Discord app must be running.

To show a different name or picture, create your own application in the [Discord Developer Portal](https://discord.com/developers/applications) and paste its Application ID in **Settings → Extensions**. Upload the picture under **Rich Presence → Art Assets** with the name `logo`.

The extension's code is in `Extensions/DiscordPresence/`.

### Writing an extension

Sonar86 posts a macOS distributed notification named `io.github.sonar86.nowPlaying` whenever the song, play state or position changes. Its `userInfo` contains `title`, `artist`, `duration`, `position` (seconds), `isPlaying` and, for songs saved from YouTube, `artworkURL` (the video's public thumbnail); when nothing is playing it only contains `isPlaying: false`. Post `io.github.sonar86.requestNowPlaying` to get the current state right away.

## Notes

- Your music lives in `~/Music/Sonar86`. Any supported audio file you put there shows up in the library.
- Playlists, playlist covers and listening history are saved in `~/Library/Application Support/Sonar86`. Rebuilding or reinstalling the app keeps them.
- YouTube changes things often and yt-dlp breaks when it does. If downloads start failing, update it: `brew upgrade yt-dlp`.

## Copyright & responsible use

Sonar86 is a personal project and is not affiliated with YouTube or Google.

Most music on YouTube is copyrighted, and downloading it without permission can break copyright law and YouTube's Terms of Service. **Only save content you have the right to download**, for example:

- your own uploads and recordings
- videos marked **Creative Commons** on YouTube
- public domain music
- music whose creator clearly allows downloading

To help with this, the app shows a copyright notice before the first save. It also shows the license YouTube lists for each saved video and warns when a video isn't Creative Commons. It cannot verify who owns the rights, so you are responsible for what you download. Don't share or sell anything you save.

## License

MIT
