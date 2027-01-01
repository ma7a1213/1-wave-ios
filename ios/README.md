# 1-Wave for iPhone

An unofficial community port of [Aakash Sharma’s 1-Wave](https://github.com/xskysharma/1-wave), based on 2.0.27 at `279afd3`. The latest stable release at the time of the fork was v2.0.25. This is a prerelease with partial feature coverage. See [parity](PARITY.md) and [testing](TESTING.md).

## Online music

See [catalog sources and access requirements](CATALOG.md). Search → All combines live metadata with your own tracks and open recordings. Choose a track and tap Full song → Play for a matching imported track, personal server recording, Music library item or eligible Apple Music stream. The YouTube and Preview tabs use provider players. Type a title, tap Search YouTube Music or Search YouTube videos, then select a result and press Play inside 1-Wave. The official pages require no API key. Shared video and playlist links use the embedded YouTube player. Native results and charts require a YouTube Data API key. Home reloads trends, releases and related artists without installing an update.

## Install an unsigned build

1. Download `1-Wave-iOS.ipa` and its matching `.sha256` from [community releases](https://github.com/ma7a1213/1-wave-ios/releases). On Windows run `Get-FileHash .\1-Wave-iOS.ipa -Algorithm SHA256`. Compare the whole value before signing.
2. Use an iPhone running iOS 16 or later. In AltStore Classic use My Apps → + to choose the IPA. With Sideloadly select the connected device and open the IPA. With KSign or SideStore use its IPA import and signing flow. The signer must have a valid Apple identity and a compatible profile for your device. Use only credentials you control.
3. Sign the app and install it. Allow your tool to provision its own unique bundle ID if needed. Keep the signing team and installed identifier consistent across updates to retain your library. Enable Developer Mode and trust your developer identity if iOS requests it.
4. Open Library → Import music or playlist and select files. To use a server, open the gear on Home → Your music server. The server must accept HTTPS and Subsonic token authentication. Use Explore for radio, concerts, Creative Commons albums and Wikimedia Commons. Tap a song, then the mini player to open Player, Lyrics or Up next.

Apple Personal Team provisioning lasts seven days. Refresh or re-sign before expiry. A paid or managed identity is subject to its actual certificate and profile expiry and revocation. iOS checks both. Keep originals in Files before removing an app. See [Apple’s account guidance](https://developer.apple.com/help/account/basics/about-your-developer-account) and [AltStore Classic](https://faq.altstore.io/altstore-classic/your-altstore).

## Build the corresponding source

Use the source archive attached by GitHub to the same release, or check out its tag. A Mac with Apple silicon, Xcode 26.6, an installed iPhone simulator, JDK 21 and XcodeGen matches the build setup. Run these commands at the repository root.

```sh
brew install xcodegen
bash ios/prepare.sh
bash gradlew -p ios/core jvmTest linkReleaseFrameworkIosArm64 linkDebugFrameworkIosSimulatorArm64
open ios/OneWave.xcodeproj
bash ios/package.sh
```

The build uses Gradle’s checked-in wrapper, Kotlin Multiplatform 2.4.21 and Apple SDK frameworks. The static WaveCore framework compiles the original Kotlin preset and licence rules along with the timed lyric parser. Native extraction checks for the expected upstream declarations before writing build output. The original shared source set imports JVM-specific file, network, serialization and concurrency APIs. Android Media3, desktop FFmpeg, Android storage, Compose and JVM network clients are outside the iOS target. SwiftUI, AVFoundation, MediaPlayer, Files, Keychain and URLSession handle their respective platform functions. The Swift dependency resolution step currently has no external packages.

On an Intel runner with the pinned Kotlin version, substitute linkDebugFrameworkIosX64 for the simulator task. The iPhone target always uses iosArm64.

The preparation step expands the upstream radio database and regenerates the checked-in project. The package script builds Release for generic iOS and validates the unsigned Payload before hashing. The app declares audio background mode in Info.plist. Ordinary playback uses no special signed capability. For a development-signed install, choose your team and bundle ID under Signing & Capabilities in Xcode, select your iPhone and run. Use Archive and Xcode distribution for a signed export with a suitable profile. Keep signing material out of Git.

[Build iOS](https://github.com/ma7a1213/1-wave-ios/actions/workflows/build-ios.yml) accepts manual runs. Download the 1-Wave-iOS artifact from a successful run. On main, selecting publish creates a prerelease after both test jobs pass. The app and checksum are inside the artifact ZIP.

## Data, rights and dependencies

The app stores its JSON library and imported audio in Application Support. Files imports make private copies. Album artwork can be evicted. The app keeps the server account in Keychain and generates fresh Subsonic tokens. The library stores server song identifiers. Playlist exports contain titles, artists and durations. Custom station addresses are saved as supplied, so use public stream addresses. Home requests metadata from Deezer and Internet Archive. Searches and lyric requests can send song information to the selected services. See the [provider list](CATALOG.md). Browsing and playback contact the selected provider, artwork host or radio broadcaster directly. Each service receives ordinary network request data. There are no advertising or analytics SDKs.

Use the source link in each track menu to review author and licence information. Saving is available for supported open licences and authorized server downloads. The app does not extract protected streams. Local imports and their lyrics are the user's responsibility.

The source and modifications are distributed under [GPL-3.0](../LICENSE). Original project and artwork by Aakash Sharma. The inherited [component notices](../licences/LICENCES.txt) include Kotlin and upstream-only dependencies. Original font families retain the [SIL Open Font Licence notices](../licences). The bundled station list is credited by upstream to [verified-radio-streams](https://github.com/eyalev/verified-radio-streams), public domain. Broadcast and recording rights remain with their respective rights holders.
