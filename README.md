<h1 align="center">betterPod</h1>

<p align="center">
  <b>An iPod-style music player for Anbernic handhelds running Knulli.</b><br>
  The iPod classic interface, rebuilt natively from <a href="https://github.com/tvillarete/ipod-classic-js">iPod.js</a>.<br>
  Split-screen menus, Cover Flow, a 3D Now Playing screen, wheel-keyboard search, games and apps.<br>
  Your own music, from your own card: lossless and hi-res, played at its native sample rate.
</p>

<p align="center">
  <a href="https://github.com/stefanobuttarelli/betterPod/releases/latest"><img src="https://img.shields.io/badge/Download-for%20Knulli-2f7fd0?style=for-the-badge" alt="Download for Knulli" height="36"></a>
  &nbsp;
  <a href="https://betterpod.xyz/mac/"><img src="https://img.shields.io/badge/Download-macOS-1d1f23?style=for-the-badge" alt="Download betterPod for Mac" height="36"></a>
</p>

<p align="center">
  <a href="#installation"><b>Download</b></a> ·
  <a href="#betterpod-share-for-mac">Mac app</a> ·
  <a href="#supported-systems">Systems</a> ·
  <a href="#installation">Install</a> ·
  <a href="#controls">Controls</a> ·
  <a href="#building-from-source">Build</a> ·
  <a href="CHANGELOG.md">Changelog</a>
</p>

<p align="center">
  <img src="docs/images/hero.png" alt="betterPod: main menu, Cover Flow and Now Playing" width="100%">
</p>

---

## Supported systems

| System | Consoles | Inside | Where it starts |
|---|---|---|---|
| [Knulli](https://knulli.org) | Anbernic handhelds with the Allwinner H700 | 4 × Cortex-A53, 1 GB, aarch64 | Ports |

## Features

- **The iPod classic interface, faithfully.** betterPod redraws iPod.js natively at 640×480:
  - split-screen menus with live previews and a Ken Burns pan over the album art;
  - the list styles and the slide transitions.

  Sizes, colours, icons and animation timings come from the original code.
- **Cover Flow.** Flick through your albums in 3D with reflections. Flip a cover to see its tracks, with their lengths and a scrollbar, and play one straight from the back.
- **Now Playing while you browse.** While music plays, the menus show the cover, song, artist and album at the bottom, like on an iPod nano. Long lines scroll, a pause dims the cover, and changing song slides to the next one.
- **Now Playing.** The tilted 3D cover, a scrubber for seeking and a volume bar. Small icons show shuffle and repeat. Lossless files get a LOSSLESS badge with a small animated level meter.<br><img src="docs/images/lossless.gif" width="240" alt="Lossless badge">
- **Japanese titles too.** Latin, Greek and Cyrillic come from Inter, kana and kanji from Noto Sans JP.
- **Search** with the iPod's wheel keyboard, across artists, albums, songs and playlists.
- **Playlists:** Music → Playlists → New Playlist… (a name with the keyboard), and **Add to Playlist…** in a song's or an album's options (Y, or holding A), to one there is or a new one. In a playlist, a song's options remove it; a playlist's options delete it. They are plain M3U files in `<music>/Playlists`, so a computer's player reads them too, and any .m3u in the music folder shows up.
- **YouTube (optional):** turn it on in Settings → YouTube and search in Music → Search → YouTube (or watch: Videos, below). The search bar's gear chooses Videos or Playlists & Albums. On a video's or playlist's page, **Listen** plays it right there (A plays and pauses), without keeping it. A video with chapters becomes an album with a track per chapter, a playlist an album with a track per video. Tracks are tagged M4A with a square cover made from the video's picture. The tools (yt-dlp and Deno, or QuickJS) are downloaded from their official GitHub releases when you turn it on, checked (SHA-256 where published, CPU, a test run) and not shipped. YouTube's terms don't allow downloading: use it for your own or freely licensed videos.
- **Videos (optional, on the Anbernic):** with YouTube turned on, Videos in the main menu searches YouTube and streams the video in an iPod-style player over the whole screen (360p for a wide video); the title and the time show over the picture for a moment after a key. Pause, 10 s back or on, the volume, the next video of the list. **Recently Watched** goes on where you left off; a video's page in Music → Search → YouTube has **Watch Video** under Listen, and a playlist's **Watch the Videos**. **Download → As Video** (Y) keeps one to watch offline, in **Videos → Downloaded**. Knulli's own ffmpeg decodes the picture; the streams come through betterPod in 10 MB pieces, as yt-dlp fetches them.
- **Share:** send an album or a song to a friend's betterPod with an 8-digit code (an album's or a song's options → Share; on the other one Music → Receive). It works over the internet or the same Wi-Fi, encrypted from one console to the other, through [magic-wormhole](https://magic-wormhole.readthedocs.io)'s public servers; the songs land in `downloads/Shared/` in the active database. The cover stands on a pedestal while a laser sends it, and is built line by line on the other. The first time, betterPod asks for its name (the one friends see; Settings → Sharing changes it).
- **betterPod on macOS:** edit a music library, connect to a player over Wi-Fi, or use Share to send songs and albums with an eight-digit code. [Download it](https://betterpod.xyz/mac/) (see [betterPod on macOS](#betterpod-on-macos)).
- **Apps:** Brick and Solitaire, the classic iPod games (Solitaire saves your game); **2048** (after Gabriele Cirulli's game, MIT; your game is kept); **Five Letters**, guess a five-letter word in six tries with an on-screen keyboard (words from SCOWL and ENABLE); **Guess the Song**, a quiz on your own music (a clip plays, pick its title among four, ten rounds); **Puzzles**, twelve from [Simon Tatham's Portable Puzzle Collection](https://www.chiark.greenend.org.uk/~sgtatham/puzzles/) (MIT): Mines, Sudoku, Net, Flood, Same Game, Fifteen, Light Up, Unruly, Towers, Keen, Pattern and Tents, played with the arrows and kept when you leave; and **Weather**: search for a place and see 10 days of forecast, with glossy animated icons in the spirit of the mid-2000s (data by [Open-Meteo](https://open-meteo.com), free, no account).
- **Audio quality:**
  - every track plays at its own sample rate (44.1, 48, 96, 192 kHz…), with 32-bit float mixing;
  - 24-bit FLAC and ALAC reach the system mixer untouched;
  - formats: FLAC, ALAC, AAC/HE-AAC (`.m4a`), WAV, AIFF, MP3 and OGG.
- **A library that handles real-world folders:**
  - albums stay whole across mixed artists, and CD1/CD2 subfolders count as one album;
  - untagged files get artist, album and track number from their folders and file names;
  - cover art comes from the file (JPEG, PNG, WebP) or from `cover.jpg` / `folder.jpg` next to it.
- **Headphones:**
  - wired and Bluetooth media buttons work, even in Hold;
  - unplugging pauses the music, like on an iPod;
  - a Bluetooth icon shows in the status bar.
- **Playback through idle on Knulli.** Music, Listen and videos keep the system's idle battery saver from muting or suspending playback. Its automatic idle settings apply again when playback is paused or stopped. MENU can still turn the screen off while music plays.
- **Steady UI pacing with audio headroom.** Animations target 60 fps with display-synchronized rendering. Artwork loads in background workers, preference changes are saved in batches, and hidden Cover Flow layers are skipped. Audio keeps its native sample rate, float mixing and existing buffers. [Console measurements](rust/CONSOLE_QA.md).
- **The time in the header while you play:** Show the Time in a game's START menu.
- **Hold switch.** SELECT locks the controls and dims the screen while the music keeps playing.
- **Light, dark or automatic theme**, with dark from 20:00 to 7:00.
- **Missing covers found online.** Settings → Library → Missing Covers lists the albums without one: choose one to see what MusicBrainz, iTunes, Deezer and Wikipedia find (with thumbnails and the source) and pick, or search by hand; Search All Automatically fetches them from the Cover Art Archive (MusicBrainz), or else from iTunes, Deezer or Wikipedia, with the same checks. For a soundtrack ripped from a game, which has no album cover of its own, Wikipedia gives the game's box.
- **Internet Archive.** Search archive.org, see each item's license, listen to it, and download albums (FLAC, ALAC, WAV, AIFF or MP3) straight into your library.
- **Genius,** in the main menu when nothing is playing, and in Music under Cover Flow: 50 songs of your library at random start at once, replacing what plays. (Random, despite the name.)
- **End of the Queue.** When the last song in the queue ends, or you press NEXT on it, a card says so and offers Genius, Go to Music or Not Now (B). After NEXT, the last song plays on under the card.
- **Album Info.** Hold A (or press Y) on an album, in the lists or in Cover Flow, and choose **Edit** (Album Info, where Delete Album is too); Settings → Library → **Missing Info** lists the albums without an artist or track numbers. **Find Info Online** asks MusicBrainz, iTunes, Deezer and Wikipedia; choosing a result replaces every field it supplies, including existing album, artist, year, genre, song titles and numbers. Complete tracklists with the same song count use numbered order before old titles and lengths. YouTube downloads can recover their original order from their filenames, even after a previous correction saved wrong numbers. Partial matches or different song counts are reported for review; fields absent from the source are kept. For a game rip, Wikipedia gives the composer or the game's developer. Every field can also be typed. **Save Changes** writes the tags into MP3, FLAC, Ogg Vorbis and M4A (AAC / ALAC) files and rereads the album. Only edited fields change; audio, embedded covers and other tags are kept. WAV and AIFF tags can't be saved. **Cover** searches for another cover for any album (the one you choose stays, through rescans). **Add to Another Album** (on the album, or on one song in Songs) merges it into an album the library sees as another one (another folder, another spelling, a bonus disc tagged apart): the files stay as they are, any format, and the database remembers where the songs belong; when their numbers are taken they come after it as the next disc. **Separate Added Songs** sends them back.
- **Podcasts,** in the main menu under Music, as on the iPod. Search Apple's podcast directory, see a podcast's newest episodes and download them into `downloads/Podcasts/<podcast>/` in the active database, tagged, with the podcast's artwork, so each podcast is an album. A downloaded episode plays when chosen; Y on an episode or a podcast deletes what was downloaded (asking first). The podcasts you download from stay listed under the search field. Only the files betterPod downloaded count as downloaded and get deleted. The search goes to Apple; feeds and episodes come from each podcast's own servers, which see the console's IP address, like any podcast app.
- **Bluetooth headphones** connect from Settings → Bluetooth (paired ones with A, new ones with Find New Devices), without going back to Knulli.
- **Now Playing:** START turns the cover over to the album's songs (like Cover Flow); A, A again shows Shuffle and Repeat buttons.
- **L2 / R2 set the brightness** anywhere, shown in the header.
- **Screensaver — Visualizer:** bars, waves, tunnel, stars and a spectrogram that move with the music (Settings → Screensaver → Style; LEFT / RIGHT change the effect, A the colours, START a big clock, UP / DOWN the song).
- **Screensaver:** a mosaic of album covers that turn over, the album playing big; pick one with the arrows and A to see its songs (Settings → Screensaver, or SELECT + Y).
- **Move the music to another card** (Settings → Library → Move Music to Another Card): copied, checked file by file, then the originals deleted; a card taken out only pauses it.
- **Updates over Wi-Fi.** betterPod checks this repository once a day and shows **Update Available** in the main menu; Software Update installs the new version in place.
- **betterPod, or iPod.** The main menu says betterPod; Settings → **Turn it Apple** makes it say iPod.
- **Settings in two columns.** The right side shows the menu of the row the cursor is on (Shuffle's choices, the Screensaver's options…), under its own header. A or RIGHT move into it, B or LEFT come back; pages of their own (About, Bluetooth, Software Update) show a summary there.
- **Your data where you want it.** Settings → Database moves the library, artwork and settings to another folder, such as an SD card shared between consoles.

<p align="center">
  <img src="docs/images/coverflow.gif" alt="Cover Flow animation" width="480">
</p>

## Screenshots

| | | |
|:-:|:-:|:-:|
| <img src="docs/images/albums.png" width="260" alt="Albums"><br>Albums | <img src="docs/images/coverflow-back.png" width="260" alt="Cover Flow, flipped"><br>Cover Flow track list | <img src="docs/images/np-volume.png" width="260" alt="Now Playing volume"><br>Now Playing, volume |
| <img src="docs/images/search.png" width="260" alt="Search"><br>Search | <img src="docs/images/brick.png" width="260" alt="Brick"><br>Brick | <img src="docs/images/solitaire.png" width="260" alt="Solitaire"><br>Solitaire |
| <img src="docs/images/weather.png" width="260" alt="Weather"><br>Weather | | |
| <img src="docs/images/albums-dark.png" width="260" alt="Albums, dark theme"><br>Dark theme | <img src="docs/images/coverflow-dark.png" width="260" alt="Cover Flow, dark theme"><br>Cover Flow, dark | <img src="docs/images/settings.png" width="260" alt="Settings in two columns"><br>Settings, two columns |

<sub>Screenshots are real frames from the app. The albums, artists and covers are made up for the demo.</sub>

## Requirements

- **Knulli:** an Anbernic handheld with the Allwinner H700 (aarch64) running [Knulli](https://knulli.org), with PortMaster-style ports enabled: betterPod is launched from **Ports**.
- Your music on the console (or a card), in FLAC, ALAC, AAC, WAV, AIFF, MP3 or Ogg format.

## Installation

### Knulli (Anbernic)

1. Download the newest `betterpod-v…-knulli.zip` from the [release folder](https://github.com/stefanobuttarelli/betterPod/tree/main/release) and unzip it.
2. Copy `betterPod.sh` and the `betterpod` folder to `/userdata/roms/ports/`.
3. Put your music in `/userdata/music`, the `music` share on the network.
   - `Artist/Album/` folders with tagged files work best.
   - DRM-protected `.m4a` files, such as old iTunes purchases, can't be played.
4. In EmulationStation, update the game lists and start **betterPod** from Ports.

The first start scans the music folder. Later starts load the saved library instantly. Settings → Library → **Rescan now** picks up new music.

#### Upgrading to Rust

- **From betterPod 1.1 or 1.2-beta.1:** install 1.2.0 from Settings → Software Update, or extract the release ZIP over the existing installation. Start **betterPod** from Ports. The player reads the existing music folder and imports the library index, compatible preferences and last queue into a fresh Rust database. The old database stays on disk, including old offline videos and game saves.
- **From the separate betterPod Rust preview:** extract the same ZIP into Ports and launch **betterPod**. It reuses `betterpod-rust/conf`, including its music and database pointers and preview downloads. You can move the old `betterPod Rust.sh` out of Ports and refresh the games list to hide its entry. Keep the `betterpod-rust` folder for your data.

#### Coming from KnulliPod

betterPod was called KnulliPod. An installation of KnulliPod gets betterPod through Software Update as usual:

1. the update installs betterPod and restarts it;
2. the next time it is started from Ports, it moves itself to its new name, once: `ports/knullipod` becomes `ports/betterpod` and `KnulliPod.sh` becomes `betterPod.sh`. The database goes with it, and a database folder chosen in Settings → Database (`.knullipod` in the music folder, `knullipod` on a card) takes the new name too;
3. in EmulationStation, update the game lists once: Ports then shows **betterPod**.

Installing by hand over KnulliPod instead: copy `betterPod.sh` and `betterpod` as above, move `knullipod/conf` to `betterpod/conf` (your library and settings), then delete `KnulliPod.sh` and the `knullipod` folder.

### betterPod on macOS

The Mac app edits local music and can browse, play and edit the library of a compatible betterPod over Wi-Fi. In **Share**, drop songs or albums onto the window, then enter the eight-digit code on the receiving betterPod under **Music → Receive**. See the [Mac app guide](mac/README.md) for Wi-Fi pairing and playback.

**[Download betterPod for Mac](https://betterpod.xyz/mac/)**: macOS 13 or later, Apple silicon or Intel. It isn't signed by Apple yet, so the first time macOS stops it: open it, then System Settings → Privacy & Security → Open Anyway (on macOS 13 and 14: right-click it → Open). Keep it in Applications: it updates itself.

## Controls

| Button | On the iPod | Action |
|---|---|---|
| D-pad or either stick | Click wheel | Down/right = forward, up/left = back; hold to keep scrolling |
| A, or a stick click | Centre button | Select; hold 0.5 s for options (Play Next / Add to End of Queue) |
| B | MENU | Back; hold 0.5 s to return to the main menu |
| START or X | Play/Pause | Play/Pause |
| L / R | ⏮ / ⏭ | Previous / next track |
| Y | | Queue the selected song or album: Play Next or Add to End of Queue (in Cover Flow too) |
| SELECT | Hold switch | Lock/unlock the controls and dim the screen; the music keeps playing |
| MENU (function key) | | Tap: screen off/on. Hold 5 s: quit |
| SELECT + START | | Quit |

- **Now Playing:**
  - Y (or holding A) opens **Up Next** (also in the Music menu), the songs that will play next: A plays one at once; Y on a song offers Play Next and Remove from Up Next; Clear Up Next empties it; **Clear Now Playing**, at its end, stops the music and empties the queue (also: hold A on Now Playing in the menus);
  - up/right raise the volume and down/left lower it (in Cover Flow's Now Playing too);
  - the centre button switches to the scrubber, and then the same keys seek.
- **Videos:**
  - the title and the time show for 2.5 s after a key, then hide; A brings them back;
  - with them shown, A pauses (START and X always do); at the end A plays it again, and after an error tries again;
  - left/right go 10 s back or on (held, 5 s a step); up/down set the volume;
  - L / R go to the previous or next video of the list it came from;
  - Y (or holding A) offers Watch from the Start and Download: As Video or As Audio Only (or As an Album, with chapters); Delete Download once it is downloaded;
  - B stops it, and Recently Watched keeps the place.
- **Search keyboard:** a QWERTY grid. The keys with a shortcut show its button: X space, B delete, Y 123, START search (the magnifying glass).
  - the d-pad moves between the keys;
  - A types the selected key, B deletes, holding B closes the keyboard;
  - X types a space, Y switches to 123 (digits and symbols);
  - L / R move the cursor in the text, START searches.
- **Hold:**
  - up/down set the brightness, and betterPod remembers it;
  - after 5 seconds the Now Playing screen comes up, with the clock in the status bar.
- **Games:** START opens the game's menu, with its options (New Game…) and Quit.
- **Solitaire:**
  - the wheel moves the hand, and A picks up or drops cards;
  - holding A undoes a move, and B (or START) opens the pause menu.
- **Brick:** left/right move the paddle, and A launches the ball; START pauses it, with its menu.
- **Five Letters:** A types the key under the cursor, as on a keyboard; with the row full, A sends it, and Y sends it too. B deletes a letter. The letters found in place (green) are already in the next row. START → New Word gives another word at any time (the one left counts as missed), START → History lists the words played, found or not.
- **Weather:**
  - in the list, Search for a Place opens the keyboard; choosing a result saves the place;
  - in a forecast, the wheel or d-pad picks the day, A updates the forecast and B goes back;
  - holding A on a place removes it; Units switches between °C and °F.

## Settings

| Setting | What it does |
|---|---|
| Shuffle, Repeat | Submenus with the options; the active one is ticked |
| Theme | Light (as iPod.js), dark, or automatic (dark from 20:00 to 7:00) |
| Effects | Full, or Light: the covers beside the menus and the Weather icons stand still and option sheets appear at once, so a screen nobody touches isn't redrawn |
| About, Software Update | betterPod's version and credits; checking for a new version over Wi-Fi and installing it |
| Library | Music folder, songs/albums/artists, formats found and unsupported files, disk space, last scan, **Rescan now**, **Missing Covers** (each album's search results with thumbnails, search by hand, or all automatically), **Browse Files** (see and delete files and folders), **Scanned Folders** (every folder of the last scan with its song count, and the skipped ones with why) |
| Database | Folder for the library, artwork, settings, statistics and game saves |
| Screensaver | Start Now, its style, dimming the screen, and after how long it starts |
| Quit betterPod | Quit Now: the music stops and the system's menu comes back. Quicker: Y (or A held) on Settings in the main menu, then Quit betterPod |

A setting with a few choices shows them in the right column; one with more opens a page, summed up in the right column.

### Database folder

By default everything is kept in `betterpod/conf`. Settings → Database offers:

- **Port folder:** the default, `betterpod/conf`.
- **Music folder:** `/userdata/music/.betterpod`, which is hidden so the library scan skips it.
- **A `betterpod` folder** on each card or drive mounted under `/media`.
- **Choose a folder…:** browse to any folder, or create a new `betterpod` folder.

What happens depends on the folder:

- **No database there:** betterPod moves the current one ("Move database here").
- **A database already there**, for example from another console:
  - **Use database there** loads it as it is;
  - **Replace with current** overwrites it with this console's database.

The choice is stored in `betterpod/conf/datadir.txt`. If the folder is missing at start-up, for example because the card was removed, betterPod falls back to the port folder and says so on the Database screen.

### Internet Archive

<img src="docs/images/internet-archive.png" width="320" align="right" alt="Internet Archive search">

Music → Internet Archive searches [archive.org](https://archive.org) over Wi-Fi.

- **Results:** each one shows its title, creator, year and license, as archive.org records it (Creative Commons, public domain, or "No license stated"). They come 50 at a time; **More results…** loads the next page.
- **An item:** **Listen** first: A plays it right there on its row (A again pauses), song after song; A on a track plays that one, Y downloads just it. Nothing is kept (the MP3s are used when there are some). Then a download button for each format it has (FLAC, ALAC, WAV, AIFF, MP3) with its size, and the tracks; selecting a track downloads just that one.
- **Where it goes:** downloads go to `downloads/Internet Archive/<creator>/<title>/` in the active database with the item's cover. The library is rescanned when they finish.

To open an item you know, type its identifier (the part of the link after `/details/`) and choose **Open item**. This also works for items that archive.org's search doesn't list. The search is not filtered: check the license before you download, and download only what you have the right to.

### Software Update

<img src="docs/images/update.png" width="320" align="right" alt="Software Update">

Settings → Software Update opens a full-screen page with a download bar. **Check for Updates** reads [`release/latest-knulli.json`](release/latest-knulli.json) from this repository over Wi-Fi. When a newer version is listed, the page shows what's new, and **Download and Install** does the following:

1. downloads the release zip and checks its size and SHA-256;
2. stages the files and keeps a rollback journal while it installs them, with the binary last;
3. closes the app when it finishes. Start **betterPod** from Ports.

**Beta Versions** (in Settings → Software Update's right column, off by default) also offers betas: versions like `1.1-beta.1`, listed in `release/beta-knulli.json`, to try what comes next before it's out. A beta comes before its version, so the final `1.1` follows `1.1-beta.2`. Turning Beta Versions off doesn't go back: a beta stays until a newer version is out. On GitHub, betas are pre-releases.

betterPod also checks by itself once a day (30 s after start-up, when a day has passed since the last check). When a new version is out, the main menu shows **Update Available**, a shortcut to this page. Nothing is downloaded without asking.

The Rust database defaults to `betterpod/rust-conf`, or to the earlier preview’s database if present. You can also update by extracting the release ZIP over the existing installation.

## Options

The launcher documents the common `BETTERPOD_RUST_*` environment variables. The [player reference](rust/README.md#runtime-options) covers the other options. The log is written to `betterpod/betterpod-rust.log`.

## Building from source

    rust/tools/build.sh test
    rust/tools/build.sh knulli
    rust/tools/package.sh      # dist/betterpod-knulli.zip

Docker provides the Rust compiler, the AArch64 SDL2 sysroot and the glibc 2.28 linker. [Build details](rust/README.md#build-and-test-locally).

| Path | Contents |
|---|---|
| `rust/src/` | Knulli player, UI, audio, library, data and updates |
| `src/puzzles/`, `src/words/` | Upstream puzzle engines and word lists used by Rust |
| `port/` | Knulli launcher, assets, fonts and native libraries |
| `mac/` | betterPod for macOS |
| `tools/` | Release tooling and historical recovery utilities |

## How this repository came to be

The v0.20 source tree was lost. It was rebuilt from the surviving release binary and build cache, file by file. Each function was recompiled and its machine code compared with the original v0.20 object until they matched: 978 functions identical, 53 equivalent. [docs/recovery](docs/recovery) describes the method and the result. Versions 0.21 and later build on the recovered code.

## Credits

- **[iPod.js](https://github.com/tvillarete/ipod-classic-js)** by Tanner Villarete: the interface design, layouts and assets betterPod recreates (MIT).
- **Danilo Fragoso:** the original player engine and library scan (MIT; see the third-party licenses).
- **[Simon Tatham's Portable Puzzle Collection](https://www.chiark.greenend.org.uk/~sgtatham/puzzles/)** by Simon Tatham and contributors: the puzzles in Apps → Puzzles (MIT, `src/puzzles/LICENCE`).
- **[Inter](https://rsms.me/inter/)** by Rasmus Andersson and **[Noto Sans JP](https://github.com/notofonts/noto-cjk)** (Google, Adobe): the fonts (SIL Open Font License).
- Apple's reference **[ALAC decoder](https://github.com/macosforge/alac)** (Apache 2.0), **[FFmpeg](https://ffmpeg.org)**'s AAC decoder (LGPL 2.1), **[SDL2 and SDL2_mixer](https://libsdl.org)** (zlib).

See [THIRD_PARTY_LICENSES.md](port/betterpod/THIRD_PARTY_LICENSES.md) for the full list.

## License

betterPod is released under the [MIT License](LICENSE).

iPod is a trademark of Apple Inc. This is an independent fan project, not affiliated with or endorsed by Apple, Anbernic or the Knulli project.
