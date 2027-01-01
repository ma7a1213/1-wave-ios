# iPhone feature comparison

Baseline [279afd3](https://github.com/xskysharma/1-wave/tree/279afd366341b9064d1100ceb03839c309759a16) includes three commits after stable v2.0.25. Those commits touch phone lists, navigation, Android TV and desktop playback among 49 changed files. The source inventory covers 442 upstream tracked files, including 98 shared, 26 Android and 78 desktop Kotlin files. Screen names follow Bbm.kt and SettingsMap.kt. The status describes code coverage. Only the [test record](TESTING.md) establishes execution.

| Original surface or action | iPhone implementation | Status and differences |
|---|---|---|
| Home greeting, quick cards, playlists, artists, recently played, new releases | Browse.swift | Partial. Listening data drives shelves. Deezer charts, conditional releases and similar artists, Archive new posts and timed refresh. Different greeting face, artwork fallback and curation. |
| Explore, charts, country, moods and genres | OneWave.swift, Browse.swift | Partial. Live Deezer charts, related artists, Archive categories and search. Missing geographic charts and personalized mixes. |
| Home, Explore, Library navigation and floating search | OneWave.swift | Partial. Original three selected vectors, moving glass capsule and four destinations. Search is a page. Long-press navigation menus and page swipes differ. |
| Global search, suggestions, recent queries, voice | Discover | Partial. Search by song, album, artist, lyric text, source and radio. All searches library, connected server, Deezer and open Archive recordings. No query diary, custom voice model or cross-provider suggestions. |
| Opened, Listing and ArtistPage | Album, Groups, SongList | Partial. Album and artist track lists, local sorting and search. Paged Deezer albums, tracks, related artists and playlists. Remote biographies missing. |
| Mine, Mine2, folders, local media | CollectionView, Downloads | Partial. Files picker, imported copies, tags and embedded artwork. No automatic folder scan or system media-library indexing. |
| OwnList, saves, edit and transfer | PlaylistView, Transfer | Partial. Create, rename, reorder, add, remove, delete and JSON export. Custom GIF/photo covers, combined lists, undo and collaborative editing absent. |
| ImportPage, ImportSong and external service links | Library.swift, Storage.swift | Partial. 1-Wave JSON, Spotify-style JSON, Apple library XML, CSV and TSV. Exact title/artist matching only. Full Deezer links and YouTube shares supported. ZIP, manual rematch and live Spotify, Apple, Tidal, JioSaavn and Gaana link resolution absent. |
| Catalog Track playback | MusicLookup, Audio, LiveViews | Partial. Shared queue for local, server and iOS Music sources. Full subscription playback depends on device authorization. Separate Deezer preview widget. |
| YouTube Music, music video, skip talking, SponsorBlock | Catalog, LiveViews | Partial. Provider search inside Safari Services, visible video and playlist embeds with position, seek, play and pause controls, optional native Data API v3 search and charts. No private endpoints, audio extraction, SponsorBlock or offline YouTube. Main also removed the phone video switch. |
| Free albums, live concerts and classical recordings | Network.swift | Partial. Internet Archive netlabels, etree and open recordings plus Commons FLAC search. HTTPS, licence display and source links. Some items have no playable file or recognized save permission. |
| RadioPage, directory, presets, custom URLs, receiver | Stations | Partial. Radio Browser, upstream station database, favorite presets, FLAC filter and HTTPS additions. No analog tuner, playlist resolver or HTTP streams. |
| Navidrome and Subsonic | ServerView, ServerBrowser, Account | Partial. Ping, search, random, album lists, server playlists, raw stream, download, cover and structured lyrics. Legacy plain lyrics fallback. No remote edits. |
| Mini player, full player and menu | OneWave.swift, PlayerViews.swift | Partial. Artwork, favorites, elapsed and remaining times, seek, previous, next, options, volume and AirPlay. Original animated characters, overlay windows and all gesture transitions differ. |
| Up next, queued songs, repeat, shuffle, sleep, practice A–B | Player, UpNext | Implemented. Queue, reorder, delete, next, append, loop one/all, shuffle, timers and practice markers. |
| Lyrics, alternate scripts, translation, cards | LyricsView, WaveCore | Partial. LRC and plain text imports, LRCLIB, Lyrics.ovh, server lyrics, seek, find timed lines, transliteration, timing and size. System translation sheet on supported iOS versions via long press. No automatic bilingual feed, word karaoke or lyric image cards. |
| FLAC, MP3, AAC, ALAC, WAV, AIFF, other codecs | AVFoundation | Partial. Depends on OS decoder, container, stream and route. No bundled FFmpeg, exclusive hardware rate control or verified bit-perfect DAC path. |
| Studio, crossfade, gapless, automix | LocalDeck and AVQueuePlayer | Partial. Local ten-band EQ, upstream presets, preamp, pitch, reverb, speed and overlap. Next local track can preload without Studio effects. Sample continuity unmeasured. No beat alignment, AutoEQ catalogue, vocal isolation, silence removal or LUFS matching. |
| Background, interruptions, media keys and accessories | AVAudioSession, MPRemoteCommandCenter | Implemented in code. Physical testing pending. AirPlay via route picker. Google Cast, Android Auto, desktop media integrations and Android widgets absent. |
| Offline manager | Storage.swift | Partial. Progress, cancel, retry, removal, byte count, Wi-Fi restriction, auto-save liked tracks when permitted. Foreground tasks may stop on suspension. Missing resumable transfers, embedded tags and alternate download locations. |
| In numbers, Rotation, history and personalization | Numbers | Partial. Recent songs, plays and daily listening duration. No longer-period graphs, taste training, artist rankings, ListenBrainz or rotation recommendations. |
| Backup, handoff, sync and updates | Playlist export and releases | Partial. Library metadata and audio preference backup. No media backup, QR transfer, in-app binary updater or account sync. |
| About and Licences | About, repository, app bundle | Partial. Community credit, code and GPL links, bundled font notices. Bundled component notices. |
| Android TV remote, desktop shortcuts, window state, SMTC, MPRIS, Linux packages | Existing upstream targets | Platform-specific. Preserved in the fork. No changes to those targets. |

## Settings audit

Each row below corresponds to an entry in the upstream settings search map. Some Android, TV and desktop choices are conditional in that map.

| Category | Control | iOS coverage |
|---|---|---|
| Look | Theme | Implemented · Six original choices |
| Look | Font | Implemented · Bundled families plus device font |
| Look | Accent colour | Implemented · Original palette |
| Look | Keyboard shortcuts | Platform-specific |
| Look | Now playing panel | Platform-specific |
| Look | Compact sidebar | Platform-specific |
| Look | Frosted glass | Implemented · Raised cards |
| Look | Navigation glass | Implemented · Bottom bar |
| Look | 3D touch | Missing |
| Look | Animated reactions | Partial · Heart animation |
| Player | Player | Implemented · Cover, Vinyl, Orbit |
| Player | Living background | Partial · Artwork animation and blurred backdrop |
| Player | Small player when you leave | Platform-specific |
| Player | Shape of the small player | Platform-specific |
| Player | Stop when swiped away | Platform-specific |
| Player | Full-screen player | Partial · System Now Playing controls |
| Player | Optional display access | Platform-specific |
| Lyrics | Show lyrics in Player | Partial · Timed line inside player |
| Lyrics | Show lyrics in media controls | Partial · Album field where displayed |
| Lyrics | Songs in other scripts | Partial · System transliteration |
| Lyrics | Size | Implemented · Type size |
| Lyrics | Timing | Implemented · Timing offset |
| Lyrics | Translate lyrics | Partial · System sheet for a line |
| Lyrics | Translate into | Partial · System translation picker |
| Lyrics | Keep the screen on | Implemented · Lyrics screen only |
| Sound | Playback | Partial · System volume |
| Sound | Master preset | Partial · EQ presets |
| Sound | Studio | Partial · Local DSP |
| Sound | Streaming on Wi-Fi | Missing |
| Sound | Streaming on mobile data | Missing |
| Sound | Skip talking in music videos | Missing |
| Sound | Equaliser | Implemented · Local ten-band and parametric EQ with presets |
| Sound | Bass, clarity and warmth | Partial · EQ presets |
| Sound | Tune to my headphones | Missing |
| Sound | Same loudness for every song | Missing |
| Sound | Speed and pitch | Partial · Pitch on local files |
| Sound | Sing along | Missing |
| Sound | Crossfade | Partial · Local files only |
| Sound | Skip silence | Missing |
| Sound | Endless music | Missing |
| Sound | Endless after playlists too | Missing |
| Sound | Balance and mono | Partial · Local stereo balance |
| Sound | Leave lossless untouched | Partial · Bypass Studio for recognized lossless formats |
| Sound | Exact sound to a USB DAC | Partial · System audio route only |
| Car | Detect Bluetooth car audio | Missing |
| Car | Manual car mode | Missing |
| Car | Sound in the car | Missing |
| Car | Resume playback in the car | Missing |
| Music | Your music server | Partial · Subsonic token authentication |
| Music | Bring your music | Partial · Files and playlist exports |
| Music | Find missing covers | Missing |
| Music | Country | Missing |
| Music | Languages | Missing |
| Music | Learn what I love | Missing |
| Music | Leave out explicit songs | Missing |
| Music | Voice search | Missing |
| Music | ListenBrainz | Missing |
| Music | Music folders | Partial · User-selected files |
| Downloads | Quality of downloads | Partial · Source file only |
| Downloads | Only on Wi-Fi | Implemented · Cellular access disabled for downloads by default |
| Downloads | Download location | Partial · Application Support |
| Downloads | Simultaneous downloads | Missing |
| Downloads | Download liked songs | Implemented · Eligible songs only |
| Downloads | Playback cache size | Missing |
| Downloads | Clear playback cache | Partial · Artwork cache only |
| Network | DNS | Missing |
| Network | Proxy | Missing |
| Backup | Clear listening history | Implemented · History and statistics reset |
| Backup | Save a backup | Partial · Metadata and audio preferences |
| Backup | Restore a backup | Partial · Merge by title and artist |
| App | Check now | Partial · GitHub releases link |
| App | Check for updates automatically | Missing |
| App | Download in the background | Missing |
