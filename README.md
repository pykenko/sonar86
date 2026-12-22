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

## Notes

- Your music lives in `~/Music/Sonar86`. Any supported audio file you put there shows up in the library.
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
